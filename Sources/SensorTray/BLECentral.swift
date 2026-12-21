import CoreBluetooth
import Foundation
import SensorTrayCore

/// Owns the single CBCentralManager: passive advertisement scanning for the
/// live readings, plus the connect/disconnect plumbing HistoryDownloader uses.
/// Everything runs on the main queue.
@MainActor
final class BLECentral: NSObject, CBCentralManagerDelegate {
    enum ConnectError: LocalizedError {
        case bluetoothUnavailable, unknownPeripheral, failed(String), timedOut, disconnected

        var errorDescription: String? {
            switch self {
            case .bluetoothUnavailable: return "Bluetooth is off or not permitted"
            case .unknownPeripheral: return "Sensor not seen yet — keep it near the Mac"
            case .failed(let reason): return "Connection failed: \(reason)"
            case .timedOut: return "Sensor didn't respond"
            case .disconnected: return "Sensor disconnected"
            }
        }
    }

    var onAdvert: ((Advert) -> Void)?
    var onStateChange: ((CBManagerState) -> Void)?
    /// Called when a connected peripheral drops, so an in-flight download can fail fast.
    var onDisconnect: ((UUID) -> Void)?

    private(set) var central: CBCentralManager!
    private var wantsScan = false
    private(set) var scanStarted = Date()
    private var pendingConnects: [UUID: CheckedContinuation<Void, Error>] = [:]
    /// Tells a connect's timeout apart from that of an earlier attempt.
    private var connectAttempts: [UUID: Int] = [:]
    /// Peripheral objects as handed out by discovery; connecting through these
    /// is more reliable than a fresh `retrievePeripherals` lookup.
    private var discovered: [UUID: CBPeripheral] = [:]
    /// Names seen in earlier scan responses; passive scans often lack them.
    private var names: [UUID: String] = [:]
    /// Models of configured sensors, so they're recognised without a name.
    var knownModels: [UUID: SensorModel] = [:]

    /// `SENSORTRAY_DEBUG=1` prints every raw advertisement.
    nonisolated static let debug = ProcessInfo.processInfo.environment["SENSORTRAY_DEBUG"] != nil

    override init() {
        super.init()
        central = CBCentralManager(delegate: self, queue: .main)
    }

    var state: CBManagerState { central.state }

    func startScanning() {
        wantsScan = true
        guard central.state == .poweredOn else { return }
        scanStarted = Date()
        // Duplicates on: both brands re-advertise every few seconds and each
        // packet carries a fresh reading.
        central.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
    }

    /// Stops and starts the scan: CoreBluetooth can go on delivering some
    /// devices' advertisements while no longer delivering another's.
    func restartScan() {
        guard central.state == .poweredOn else { return }
        releaseIdleConnections()
        central.stopScan()
        startScanning()
    }

    /// Drops any connection to a configured sensor that no download is waiting
    /// on. A sensor that is connected stops advertising, so a leftover one
    /// (e.g. a connect request that outlived its timeout while Bluetooth was
    /// off, then completed later) makes it silent until released. Callers make
    /// sure no history download is running.
    func releaseIdleConnections() {
        for p in central.retrievePeripherals(withIdentifiers: Array(knownModels.keys))
        where p.state != .disconnected && pendingConnects[p.identifier] == nil {
            log.info("releasing a stale connection to \(p.name ?? p.identifier.uuidString, privacy: .public)")
            central.cancelPeripheralConnection(p)
        }
    }

    /// Configured sensors macOS has a connection to. They don't advertise while
    /// connected, and `CBPeripheral.state` still says "disconnected" when the
    /// link isn't this manager's, so only this list shows them. Connecting
    /// joins the link, which makes the sensor readable.
    func heldBySystem() -> Set<UUID> {
        guard central.state == .poweredOn else { return [] }
        let services = [GoveeProtocol.serviceUUID, ThermoProProtocol.serviceUUID].map { CBUUID(string: $0) }
        return Set(central.retrieveConnectedPeripherals(withServices: services).map(\.identifier))
            .intersection(knownModels.keys)
    }

    func stopScanning() {
        wantsScan = false
        central.stopScan()
    }

    func peripheral(id: UUID) -> CBPeripheral? {
        discovered[id] ?? central.retrievePeripherals(withIdentifiers: [id]).first
    }

    func connect(_ peripheral: CBPeripheral, timeout: TimeInterval) async throws {
        guard central.state == .poweredOn else { throw ConnectError.bluetoothUnavailable }
        let id = peripheral.identifier
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            pendingConnects[id] = continuation
            let attempt = (connectAttempts[id] ?? 0) + 1
            connectAttempts[id] = attempt
            central.connect(peripheral)
            DispatchQueue.main.asyncAfter(deadline: .now() + timeout) { [weak self] in
                guard let self, self.connectAttempts[id] == attempt,
                      let pending = self.pendingConnects.removeValue(forKey: id) else { return }
                self.central.cancelPeripheralConnection(peripheral)
                pending.resume(throwing: ConnectError.timedOut)
            }
        }
    }

    func disconnect(_ peripheral: CBPeripheral) {
        central.cancelPeripheralConnection(peripheral)
    }

    // MARK: CBCentralManagerDelegate

    nonisolated func centralManagerDidUpdateState(_ central: CBCentralManager) {
        MainActor.assumeIsolated {
            if central.state == .poweredOn {
                releaseIdleConnections()
                if wantsScan { startScanning() }
            }
            onStateChange?(central.state)
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                                    advertisementData: [String: Any], rssi RSSI: NSNumber) {
        let id = peripheral.identifier
        let advertisedName = (advertisementData[CBAdvertisementDataLocalNameKey] as? String) ?? peripheral.name
        let bytes = (advertisementData[CBAdvertisementDataManufacturerDataKey] as? Data).map { [UInt8]($0) } ?? []
        if BLECentral.debug {
            let hex = bytes.map { String(format: "%02x", $0) }.joined()
            let keys = advertisementData.keys.sorted().joined(separator: ",")
            print("[adv] \(id.uuidString.prefix(8)) \(advertisedName ?? "-") rssi \(RSSI) mfg \(hex) keys \(keys)")
        }
        MainActor.assumeIsolated {
            if let advertisedName, !advertisedName.isEmpty { names[id] = advertisedName }
            let name = names[id] ?? ""
            guard let model = SensorModel.from(advertisedName: name)
                    ?? GoveeProtocol.model(forManufacturerData: bytes)
                    ?? knownModels[id] else { return }
            let reading: Reading?
            switch model.brand {
            case .govee: reading = GoveeProtocol.parseAdvert(manufacturerData: bytes)
            case .thermopro: reading = ThermoProProtocol.parseAdvert(manufacturerData: bytes)
            case .philips: return   // not a Bluetooth device
            }
            // Name-less packets get a placeholder until the scan response shows up.
            let displayName = name.isEmpty ? "\(model.brand.displayName) \(model.displayName)" : name
            discovered[id] = peripheral
            onAdvert?(Advert(id: id, name: displayName, model: model, reading: reading, rssi: RSSI.intValue))
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        let id = peripheral.identifier
        MainActor.assumeIsolated {
            if let pending = pendingConnects.removeValue(forKey: id) {
                pending.resume()
            } else {
                // Nobody is waiting: a request that outlived its timeout.
                log.info("dropping an unexpected connection")
                central.cancelPeripheralConnection(peripheral)
            }
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        let id = peripheral.identifier
        let reason = error?.localizedDescription ?? "unknown error"
        MainActor.assumeIsolated {
            pendingConnects.removeValue(forKey: id)?.resume(throwing: ConnectError.failed(reason))
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        let id = peripheral.identifier
        MainActor.assumeIsolated {
            pendingConnects.removeValue(forKey: id)?.resume(throwing: ConnectError.disconnected)
            onDisconnect?(id)
        }
    }
}
