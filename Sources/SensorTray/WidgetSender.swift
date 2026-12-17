import AppKit
import Foundation
import SensorTrayCore

/// Sends the latest readings to the iPhone widget through ntfy.sh, a public
/// relay: at a chosen interval (30 s to 15 min, 10 min by default) while the Mac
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
    static let intervals: [TimeInterval] = [30, 60, 5 * 60, 10 * 60, 15 * 60]
    static let defaultInterval: TimeInterval = 10 * 60

    @Published private(set) var enabled: Bool
    @Published private(set) var topic: String
    @Published private(set) var status: Status = .idle
    @Published private(set) var interval: TimeInterval

    /// Builds the message; nil when there are no readings yet.
    var provider: () -> String? = { nil }

    private var timer: Timer?
    private var inFlight = false
    private var listener: Task<Void, Never>?
    private var handledRequests: [String] = []
    private var lastRequestAnswer = Date.distantPast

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
        listener?.cancel()
        listener = nil
        guard enabled else { return }
        listenForRefreshRequests()
        timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.send() }
        }
    }

    /// The widget's refresh button posts to `<address>-r`. Watch that topic and
    /// answer with a fresh message at once, so a tap shows the current reading.
    /// Requests older than 15 seconds (ntfy replays recent ones on reconnect)
    /// and ones within 5 seconds of the last answer are ignored.
    private func listenForRefreshRequests() {
        let requestTopic = WidgetFeed.requestTopic(for: topic)
        listener = Task { @MainActor [weak self] in
            var delay: UInt64 = 5
            while !Task.isCancelled {
                guard let url = URL(string: "https://ntfy.sh/\(requestTopic)/json?since=15s") else { return }
                var request = URLRequest(url: url, timeoutInterval: 90)   // ntfy sends keepalives every 45 s
                request.setValue("no", forHTTPHeaderField: "Firebase")
                do {
                    let (bytes, response) = try await URLSession.shared.bytes(for: request)
                    guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
                    delay = 5
                    for try await line in bytes.lines {
                        self?.handle(line)
                    }
                } catch {
                    if Task.isCancelled { return }
                }
                try? await Task.sleep(nanoseconds: delay * 1_000_000_000)
                delay = min(delay * 2, 60)
            }
        }
    }

    private func handle(_ line: String) {
        guard let request = WidgetFeed.refreshRequest(fromStreamLine: line),
              !handledRequests.contains(request.id),
              Date().timeIntervalSince1970 - Double(request.time) <= 15 else { return }
        handledRequests = Array((handledRequests + [request.id]).suffix(20))
        guard Date().timeIntervalSince(lastRequestAnswer) >= 5 else { return }
        lastRequestAnswer = Date()
        send()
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
                status = (200..<300).contains(code) ? .sent(Date())
                    : .failed(code == 429 ? "ntfy.sh's daily limit is reached; it resets by itself" : "ntfy.sh answered \(code)")
            } catch {
                status = .failed(error.localizedDescription)
            }
            log.info("widget feed: \(self.status == .idle ? "idle" : "\(self.status)", privacy: .public)")
        }
    }
}
