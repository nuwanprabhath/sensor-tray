import Foundation

/// Decides when the Bluetooth scan should be restarted because a configured
/// thermometer has gone quiet. They advertise every few seconds.
public enum ScanWatchdog {
    public static let silence: TimeInterval = 180
    /// At most one restart per this long, so a sensor that really is out of
    /// range doesn't keep the scanner cycling.
    public static let cooldown: TimeInterval = 300

    /// `lastHeard` has one entry per configured thermometer (nil: not heard yet).
    public static func shouldRestart(lastHeard: [Date?], scanStarted: Date, now: Date) -> Bool {
        guard now.timeIntervalSince(scanStarted) >= cooldown else { return false }
        return lastHeard.contains { now.timeIntervalSince($0 ?? scanStarted) > silence }
    }
}
