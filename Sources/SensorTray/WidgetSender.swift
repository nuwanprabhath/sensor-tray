import AppKit
import Foundation
import SensorTrayCore

/// Sends the latest readings to the iPhone widget through ntfy.sh, a public
/// relay: at a chosen interval (30 s to 15 min, 5 min by default) while the Mac
/// is awake, and once when switched on.
/// Off by default. The address is the only secret (anyone who knows it can
/// read the messages), so it lives in this Mac's preferences, is never
/// logged, and isn't part of the source.
@MainActor
final class WidgetSender: ObservableObject {
    enum Status: Equatable {
        case idle, sending, sent(Date), failed(String)
    }

    static let enabledKey = "widgetEnabled"
    static let topicKey = "widgetTopic"
    static let intervalKey = "widgetInterval"
    /// Seconds between sends, as offered in the Sensors window.
    static let intervals: [TimeInterval] = [30, 60, 5 * 60, 15 * 60]
    static let defaultInterval: TimeInterval = 5 * 60

    @Published private(set) var enabled: Bool
    @Published private(set) var topic: String
    @Published private(set) var status: Status = .idle
    @Published private(set) var interval: TimeInterval

    /// Builds the message; nil when there are no readings yet.
    var provider: () -> String? = { nil }

    private var timer: Timer?
    private var inFlight = false

    init() {
        let defaults = UserDefaults.standard
        let saved = defaults.string(forKey: Self.topicKey) ?? ""
        topic = saved
        let stored = defaults.double(forKey: Self.intervalKey)
        interval = Self.intervals.contains(stored) ? stored : Self.defaultInterval
        enabled = defaults.bool(forKey: Self.enabledKey) && WidgetFeed.isValidTopic(saved)
    }

    var hasValidTopic: Bool { WidgetFeed.isValidTopic(topic) }

    /// Begins the schedule if it's switched on. Called once at launch.
    func start() {
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            // Give the network a moment to come back.
            DispatchQueue.main.asyncAfter(deadline: .now() + 20) { MainActor.assumeIsolated { self?.send() } }
        }
        schedule()
    }

    func setEnabled(_ on: Bool) {
        guard on != enabled, !on || hasValidTopic else { return }
        enabled = on
        UserDefaults.standard.set(on, forKey: Self.enabledKey)
        status = .idle
        schedule()
        if on { send() }
    }

    func setInterval(_ value: TimeInterval) {
        guard Self.intervals.contains(value), value != interval else { return }
        interval = value
        UserDefaults.standard.set(value, forKey: Self.intervalKey)
        schedule()
    }

    func setTopic(_ value: String) {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed != topic else { return }
        topic = trimmed
        UserDefaults.standard.set(trimmed, forKey: Self.topicKey)
        if enabled && !hasValidTopic { setEnabled(false) }
    }

    /// A new random address. The widget on the phone must be given it too.
    func generateTopic() {
        setTopic(WidgetFeed.randomTopic())
    }

    private func schedule() {
        timer?.invalidate()
        timer = nil
        guard enabled else { return }
        timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.send() }
        }
    }

    func send() {
        guard enabled, hasValidTopic, !inFlight else { return }
        guard let message = provider() else {
            status = .failed("No readings yet")
            return
        }
        // The topic is limited to URL-safe characters by `isValidTopic`.
        guard let url = URL(string: "https://ntfy.sh/\(topic)") else { return }
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.httpMethod = "POST"
        request.httpBody = Data(message.utf8)
        request.setValue("min", forHTTPHeaderField: "Priority")   // no phone notification
        request.setValue("no", forHTTPHeaderField: "Firebase")
        inFlight = true
        status = .sending
        Task { @MainActor in
            defer { inFlight = false }
            do {
                let (_, response) = try await URLSession.shared.data(for: request)
                let code = (response as? HTTPURLResponse)?.statusCode ?? 0
                status = (200..<300).contains(code) ? .sent(Date()) : .failed("ntfy.sh answered \(code)")
            } catch {
                status = .failed(error.localizedDescription)
            }
            log.info("widget feed: \(self.status == .idle ? "idle" : "\(self.status)", privacy: .public)")
        }
    }
}
