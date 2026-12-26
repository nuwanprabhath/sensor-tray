import AppKit
import Foundation
import SensorTrayCore

/// Sends the encrypted household feed (see `HouseholdFeed`) through ntfy.sh
/// for widgets away from home. Off by default. The secret lives in this Mac's
/// preferences, and neither it nor the topic is ever logged.
@MainActor
final class HouseholdSender: ObservableObject {
    enum Status: Equatable {
        case idle, sending, sent(Date), failed(String)
    }

    static let enabledKey = "householdEnabled"
    static let secretKey = "householdSecret"
    static let intervalKey = "householdInterval"
    /// Minutes between sends. ntfy.sh's 250 a day are shared by everything
    /// publishing from this home, the iPhone widget feed included.
    static let intervals = [15, 20, 30, 60]
    static let defaultInterval = 20

    @Published private(set) var enabled: Bool
    @Published private(set) var secret: String
    @Published private(set) var status: Status = .idle
    @Published private(set) var interval: Int

    var provider: () -> [WebCard] = { [] }

    private var timer: Timer?
    private var inFlight = false
    private var sendAgain = false

    init() {
        let defaults = UserDefaults.standard
        secret = defaults.string(forKey: Self.secretKey) ?? ""
        let stored = defaults.integer(forKey: Self.intervalKey)
        interval = Self.intervals.contains(stored) ? stored : Self.defaultInterval
        enabled = defaults.bool(forKey: Self.enabledKey) && HouseholdFeed.isValidSecret(defaults.string(forKey: Self.secretKey) ?? "")
    }

    var link: String { HouseholdFeed.link(secret: secret) }

    /// Called once at launch.
    func start() {
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 25) { MainActor.assumeIsolated { self?.send() } }
        }
        schedule()
        // Give the sensors time to be heard first.
        DispatchQueue.main.asyncAfter(deadline: .now() + 30) { [weak self] in MainActor.assumeIsolated { self?.send() } }
    }

    func setEnabled(_ on: Bool) {
        guard on != enabled else { return }
        if on && !HouseholdFeed.isValidSecret(secret) { store(HouseholdFeed.randomSecret()) }
        enabled = on
        UserDefaults.standard.set(on, forKey: Self.enabledKey)
        status = .idle
        schedule()
        send()
    }

    func setInterval(_ minutes: Int) {
        guard Self.intervals.contains(minutes), minutes != interval else { return }
        interval = minutes
        UserDefaults.standard.set(minutes, forKey: Self.intervalKey)
        schedule()
        send()
    }

    /// A new secret: every link shared before stops getting readings.
    func newLink() {
        store(HouseholdFeed.randomSecret())
        send()
    }

    private func store(_ value: String) {
        secret = value
        UserDefaults.standard.set(value, forKey: Self.secretKey)
    }

    private func schedule() {
        timer?.invalidate()
        timer = nil
        guard enabled else { return }
        timer = Timer.scheduledTimer(withTimeInterval: Double(interval) * 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.send() }
        }
    }

    private func send() {
        guard enabled else { return }
        // A change made while sending (a new link) goes out right after.
        guard !inFlight else { sendAgain = true; return }
        guard let message = HouseholdFeed.message(cards: provider(), at: Int.nowMinute(), every: interval, secret: secret),
              let url = URL(string: "https://ntfy.sh/\(HouseholdFeed.topic(for: secret))") else {
            status = .failed("No readings yet")
            return
        }
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.httpMethod = "POST"
        request.httpBody = Data(message.utf8)
        request.setValue("min", forHTTPHeaderField: "Priority")
        request.setValue("no", forHTTPHeaderField: "Firebase")
        inFlight = true
        status = .sending
        Task { @MainActor in
            do {
                let (_, response) = try await URLSession.shared.data(for: request)
                let code = (response as? HTTPURLResponse)?.statusCode ?? 0
                status = (200..<300).contains(code) ? .sent(Date())
                    : .failed(code == 429 ? "ntfy.sh's daily limit is reached; it resets by itself" : "ntfy.sh answered \(code)")
                log.info("household feed: answered \(code, privacy: .public)")
            } catch {
                status = .failed(error.localizedDescription)
                log.info("household feed: not sent")
            }
            inFlight = false
            if sendAgain { sendAgain = false; send() }
        }
    }
}
