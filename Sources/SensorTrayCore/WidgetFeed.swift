import Foundation

/// The message the iPhone widget reads: the latest readings, and small
/// series for its charts, as one compact JSON document of at most 4,000
/// bytes (ntfy's limit is 4,096).
///
///     {"v":1,"at":<now, unix minutes>,"s":[sensor, …]}
///
/// A sensor is `n` name, `k` kind ("in", "out" or "air"), `c` colour, `m`
/// minute of the newest reading, then for thermometers `t` °C×10, `h` %RH,
/// `d`/`e` temperature/humidity per hour for the last 24 h (25 slots),
/// `w`/`x` the same per 3 h for the last week (57 slots), and, on the first
/// sensor only, `y` the last 7 days' [min, max] °C×10. Air purifiers have
/// `p` PM2.5 with `d`/`w` series. Empty slots are `null`.
///
/// Temperatures and humidities have their calibration applied, the same as
/// on screen. The format is shared with the widget, so change it only by
/// bumping `v`.
public enum WidgetFeed {
    public static let maxBytes = 4000

    /// The ntfy address is the only secret: anyone who knows it can read the
    /// readings. Require enough length and a safe alphabet for a URL path.
    public static func isValidTopic(_ topic: String) -> Bool {
        topic.count >= 20 && topic.count <= 62
            && topic.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_" || $0 == "-") }
    }

    /// The topic the widget posts to when its refresh button is tapped: the
    /// feed's address with `-r` appended (the limit above leaves room for it).
    public static func requestTopic(for topic: String) -> String { topic + "-r" }

    /// A refresh request read from one line of ntfy's JSON stream: its id and
    /// time (unix seconds). Nil for anything else (open and keepalive events,
    /// malformed lines).
    public static func refreshRequest(fromStreamLine line: String) -> (id: String, time: Int)? {
        guard let data = line.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              object["event"] as? String == "message",
              let id = object["id"] as? String,
              let time = object["time"] as? Int else { return nil }
        return (id, time)
    }

    public static func randomTopic() -> String {
        let alphabet = Array("abcdefghijklmnopqrstuvwxyz0123456789")
        return "tray-" + String((0..<28).map { _ in alphabet.randomElement()! })
    }

    /// The message for the current database, or nil when nothing has been
    /// recorded yet. `fits` holds the corrections to apply, by sensor id.
    public static func message(store: Store, fits: [UUID: CalibrationFit]) -> String? {
        store.widgetRows().flatMap { message(rows: $0, fits: fits) }
    }

    public static func message(rows json: String, fits: [UUID: CalibrationFit]) -> String? {
        guard let data = json.data(using: .utf8),
              let q = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let now = q["now"] as? Int, let sensors = q["sensors"] as? [[String: Any]] else { return nil }

        func rows(_ key: String) -> [[Any]] { (q[key] as? [[Any]]) ?? [] }
        func int(_ v: Any?) -> Int? { (v as? NSNumber)?.intValue }
        func num(_ v: Any?) -> Double? { (v as? NSNumber)?.doubleValue }
        /// JavaScript's Math.round: halves go up, so −0.5 becomes 0.
        func round(_ x: Double) -> Int { Int((x + 0.5).rounded(.down)) }
        func series(_ source: [[Any]], _ key: Int, _ n: Int, _ column: Int, _ f: (Double) -> Int) -> [Int?] {
            var out = [Int?](repeating: nil, count: n)
            for r in source where int(r[0]) == key {
                if let i = int(r[1]), i >= 0, i < n, let v = num(r[column]) { out[i] = f(v) }
            }
            return out
        }

        var list: [Entry] = []
        for s in sensors {
            guard let key = int(s["key"]) else { continue }
            let isAir = (int(s["air"]) ?? 0) != 0
            let fit = UUID(uuidString: (s["id"] as? String) ?? "").flatMap { fits[$0] }
            let temp: (Double) -> Int = { round((fit?.temperature.apply($0 / 10) ?? $0 / 10) * 10) }
            let hum: (Double) -> Int = { round(min(max(fit?.humidity.apply($0 / 10) ?? $0 / 10, 0), 100)) }
            let plain: (Double) -> Int = { round($0) }

            var e = Entry(name: String(String.UnicodeScalarView((s["name"] as? String ?? "").unicodeScalars.prefix(24))),
                          kind: isAir ? "air" : (int(s["out"]) ?? 0) != 0 ? "out" : "in")
            if let c = s["color"] as? String, c.range(of: "^#[0-9a-fA-F]{6}$", options: .regularExpression) != nil { e.color = c }
            guard let last = rows(isAir ? "airLast" : "last").first(where: { int($0[0]) == key }), let m = int(last[1]) else { continue }
            e.minute = m
            if isAir {
                e.pm = int(last[2])
                e.day = series(rows("airDay"), key, 25, 2, plain)
                e.week = series(rows("airWeek"), key, 57, 2, plain)
            } else {
                guard let t = num(last[2]), let h = num(last[3]) else { continue }
                e.temp = temp(t); e.humidity = hum(h)
                e.day = series(rows("day"), key, 25, 2, temp)
                e.dayHumidity = series(rows("day"), key, 25, 3, hum)
                e.week = series(rows("week"), key, 57, 2, temp)
                e.weekHumidity = series(rows("week"), key, 57, 3, hum)
                if list.isEmpty {
                    var y = [[Int]?](repeating: nil, count: 7)
                    for r in rows("days") where int(r[0]) == key {
                        if let back = int(r[1]), (0..<7).contains(back), let lo = num(r[2]), let hi = num(r[3]) {
                            y[6 - back] = [temp(lo), temp(hi)]
                        }
                    }
                    e.days = y
                }
            }
            list.append(e)
        }

        func pack() -> String {
            J.object([("v", .int(1)), ("at", .int(now)), ("s", .array(list.map(\.json)))]).render()
        }
        // Many sensors: first a coarser week, then no week, then fewer sensors.
        if pack().utf8.count > maxBytes {
            for i in list.indices {
                list[i].week = list[i].week.map(everyOther)
                list[i].weekHumidity = list[i].weekHumidity.map(everyOther)
            }
        }
        if pack().utf8.count > maxBytes {
            for i in list.indices.dropFirst() { list[i].week = nil; list[i].weekHumidity = nil }
        }
        while pack().utf8.count > maxBytes && list.count > 1 { list.removeLast() }
        return list.isEmpty ? nil : pack()
    }

    private static func everyOther(_ a: [Int?]) -> [Int?] {
        a.enumerated().filter { $0.offset % 2 == 0 }.map(\.element)
    }

    private struct Entry {
        var name: String
        var kind: String
        var color: String?
        var minute = 0
        var temp: Int?
        var humidity: Int?
        var pm: Int?
        var day: [Int?] = []
        var dayHumidity: [Int?]?
        var week: [Int?]?
        var weekHumidity: [Int?]?
        var days: [[Int]?]?

        /// Same key order as the original script, so the bytes match.
        var json: J {
            func ints(_ a: [Int?]) -> J { .array(a.map { $0.map(J.int) ?? .null }) }
            var o: [(String, J)] = [("n", .string(name)), ("k", .string(kind))]
            if let color { o.append(("c", .string(color))) }
            o.append(("m", .int(minute)))
            if let pm { o.append(("p", .int(pm))) }
            if let temp { o.append(("t", .int(temp))) }
            if let humidity { o.append(("h", .int(humidity))) }
            o.append(("d", ints(day)))
            if let dayHumidity { o.append(("e", ints(dayHumidity))) }
            if let week { o.append(("w", ints(week))) }
            if let weekHumidity { o.append(("x", ints(weekHumidity))) }
            if let days { o.append(("y", .array(days.map { $0.map { .array($0.map(J.int)) } ?? .null }))) }
            return .object(o)
        }
    }

    /// Just enough JSON to write the message compactly and in order.
    private indirect enum J {
        case int(Int), string(String), null, array([J]), object([(String, J)])

        func render() -> String {
            switch self {
            case .int(let v): return String(v)
            case .null: return "null"
            case .string(let v): return Self.quote(v)
            case .array(let v): return "[" + v.map { $0.render() }.joined(separator: ",") + "]"
            case .object(let v): return "{" + v.map { Self.quote($0.0) + ":" + $0.1.render() }.joined(separator: ",") + "}"
            }
        }

        static func quote(_ s: String) -> String {
            var out = "\""
            for u in s.unicodeScalars {
                switch u {
                case "\"": out += "\\\""
                case "\\": out += "\\\\"
                case "\n": out += "\\n"
                case "\r": out += "\\r"
                case "\t": out += "\\t"
                default:
                    if u.value < 0x20 { out += String(format: "\\u%04x", u.value) } else { out.unicodeScalars.append(u) }
                }
            }
            return out + "\""
        }
    }
}
