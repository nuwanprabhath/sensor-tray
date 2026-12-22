import AppKit
import Foundation
import Network
import SensorTrayCore

/// Serves the web page to the home network. Off by default, view-only, and
/// only for peers on the local link (see `WebSite` for what is served).
@MainActor
final class WebServer: ObservableObject {
    enum Status: Equatable {
        case off, starting, listening, failed(String)
    }

    static let enabledKey = "webEnabled"
    private static let maxConnections = 32
    private static let maxRequestBytes = 8192

    @Published private(set) var enabled = UserDefaults.standard.bool(forKey: enabledKey)
    @Published private(set) var status: Status = .off
    let port = WebSite.defaultPort

    /// Builds what one request needs; nil while the app is shutting down.
    var provider: () -> WebData? = { nil }

    private var listener: NWListener?
    private var connections: [ObjectIdentifier: NWConnection] = [:]

    func start() {
        if enabled { listen() }
    }

    func setEnabled(_ on: Bool) {
        guard on != enabled else { return }
        enabled = on
        UserDefaults.standard.set(on, forKey: Self.enabledKey)
        if on { listen() } else { stop() }
    }

    /// The addresses to type on a phone: the IP address first (Android
    /// doesn't always resolve .local names).
    var addresses: [String] {
        var hosts = Self.ipv4Addresses()
        let name = ProcessInfo.processInfo.hostName
        if name.hasSuffix(".local") { hosts.append(name) }
        return hosts.map { "http://\($0):\(port)" }
    }

    private func listen() {
        stop()
        status = .starting
        do {
            let parameters = NWParameters.tcp
            parameters.acceptLocalOnly = true
            parameters.allowLocalEndpointReuse = true
            let listener = try NWListener(using: parameters, on: NWEndpoint.Port(rawValue: port)!)
            listener.stateUpdateHandler = { [weak self, weak listener] state in
                MainActor.assumeIsolated {
                    guard let self, self.listener === listener else { return }
                    switch state {
                    case .ready:
                        self.status = .listening
                        log.notice("web page on port \(self.port, privacy: .public)")
                    case .failed(let error):
                        log.error("web page failed: \(error.localizedDescription, privacy: .public)")
                        self.stop()
                        self.status = .failed(error.localizedDescription)
                        DispatchQueue.main.asyncAfter(deadline: .now() + 30) { [weak self] in
                            MainActor.assumeIsolated {
                                if let self, self.enabled, self.listener == nil { self.listen() }
                            }
                        }
                    default: break
                    }
                }
            }
            listener.newConnectionHandler = { [weak self] connection in
                MainActor.assumeIsolated { self?.accept(connection) }
            }
            listener.start(queue: .main)
            self.listener = listener
        } catch {
            status = .failed(error.localizedDescription)
        }
    }

    private func stop() {
        listener?.cancel()
        listener = nil
        connections.values.forEach { $0.cancel() }
        connections = [:]
        status = .off
    }

    private func accept(_ connection: NWConnection) {
        guard connections.count < Self.maxConnections else { return connection.cancel() }
        let key = ObjectIdentifier(connection)
        connections[key] = connection
        connection.stateUpdateHandler = { [weak self] state in
            MainActor.assumeIsolated {
                switch state {
                case .failed: self?.close(key)
                case .cancelled: self?.connections[key] = nil
                default: break
                }
            }
        }
        connection.start(queue: .main)
        read(connection, key: key, buffer: Data())
        // A client that never finishes its request doesn't keep a slot.
        DispatchQueue.main.asyncAfter(deadline: .now() + 15) { [weak self] in
            MainActor.assumeIsolated { self?.close(key) }
        }
    }

    private func close(_ key: ObjectIdentifier) {
        connections.removeValue(forKey: key)?.cancel()
    }

    private func read(_ connection: NWConnection, key: ObjectIdentifier, buffer: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: Self.maxRequestBytes) { [weak self] data, _, isComplete, error in
            MainActor.assumeIsolated {
                guard let self else { return }
                let buffer = buffer + (data ?? Data())
                if let request = WebRequest.parse(buffer) {
                    self.answer(request, on: connection, key: key)
                } else if error != nil || isComplete || buffer.count >= Self.maxRequestBytes {
                    self.close(key)
                } else {
                    self.read(connection, key: key, buffer: buffer)
                }
            }
        }
    }

    private func answer(_ request: WebRequest, on connection: NWConnection, key: ObjectIdentifier) {
        guard let data = provider() else { return close(key) }
        let response = WebSite.respond(request, data: { data })
        connection.send(content: response.serialized(headOnly: request.method == "HEAD"), isComplete: true,
                        completion: .contentProcessed { [weak self] _ in
            MainActor.assumeIsolated { self?.close(key) }
        })
    }

    private static func ipv4Addresses() -> [String] {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0 else { return [] }
        defer { freeifaddrs(list) }
        var result: [String] = []
        for pointer in sequence(first: list, next: { $0?.pointee.ifa_next }) {
            guard let interface = pointer?.pointee, let address = interface.ifa_addr,
                  address.pointee.sa_family == UInt8(AF_INET),
                  String(cString: interface.ifa_name).hasPrefix("en") else { continue }
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            if getnameinfo(address, socklen_t(address.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 {
                let text = String(cString: host)
                if !text.hasPrefix("169.254.") { result.append(text) }
            }
        }
        return result
    }
}
