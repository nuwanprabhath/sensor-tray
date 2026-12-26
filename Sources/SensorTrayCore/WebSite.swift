import Foundation

/// The web page anyone on the home network can open: request parsing,
/// routing and the data behind it. No sockets here (see `WebServer`), so all
/// of it is checked by `SensorTrayChecks`.
///
/// View-only. Every route is fixed, and nothing is read from disk.
public struct WebRequest: Equatable, Sendable {
    public let method: String
    public let path: String
    public let query: [String: String]
    public let host: String

    /// nil until the header block has arrived, or if it isn't HTTP.
    public static func parse(_ data: Data) -> WebRequest? {
        guard let end = data.range(of: Data("\r\n\r\n".utf8)),
              let head = String(data: data[data.startIndex..<end.lowerBound], encoding: .utf8) else { return nil }
        var lines = head.components(separatedBy: "\r\n")
        let first = lines.removeFirst().split(separator: " ").map(String.init)
        guard first.count == 3, first[2].hasPrefix("HTTP/") else { return nil }
        let target = first[1].split(separator: "?", maxSplits: 1).map(String.init)
        var query: [String: String] = [:]
        if target.count == 2 {
            for pair in target[1].split(separator: "&") {
                let kv = pair.split(separator: "=", maxSplits: 1).map(String.init)
                if kv.count == 2 { query[kv[0]] = kv[1].removingPercentEncoding ?? kv[1] }
            }
        }
        var host = ""
        for line in lines where line.lowercased().hasPrefix("host:") {
            host = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
        }
        return WebRequest(method: first[0], path: target.first ?? "/", query: query, host: host)
    }

    /// Whether a `Host` header names this Mac the way someone at home would.
    /// A public web page that points its own domain at this Mac (DNS
    /// rebinding) sends that domain, and is refused.
    public static func isLocalHost(_ header: String) -> Bool {
        var host = header.lowercased()
        if host.hasPrefix("[") { return host.contains("]") }   // IPv6 literal
        if let colon = host.firstIndex(of: ":") { host = String(host[..<colon]) }
        if host.hasSuffix(".") { host.removeLast() }
        guard !host.isEmpty else { return false }
        if !host.contains(".") { return true }                  // localhost, router names
        let parts = host.split(separator: ".", omittingEmptySubsequences: false)
        if parts.count == 4, parts.allSatisfy({ UInt8($0) != nil }) { return true }
        return [".local", ".lan", ".home.arpa"].contains { host.hasSuffix($0) }
    }
}

public struct WebResponse: Sendable {
    public let status: Int
    public let type: String
    public let body: Data

    public init(status: Int, type: String, body: Data) {
        self.status = status
        self.type = type
        self.body = body
    }

    static func text(_ status: Int, _ message: String) -> WebResponse {
        WebResponse(status: status, type: "text/plain; charset=utf-8", body: Data(message.utf8))
    }

    /// The bytes to send; `headOnly` leaves out the body (for HEAD).
    public func serialized(headOnly: Bool = false) -> Data {
        let reasons = [200: "OK", 403: "Forbidden", 404: "Not Found", 405: "Method Not Allowed"]
        let head = """
            HTTP/1.1 \(status) \(reasons[status] ?? "Error")\r
            Content-Type: \(type)\r
            Content-Length: \(body.count)\r
            Cache-Control: no-store\r
            X-Content-Type-Options: nosniff\r
            Content-Security-Policy: default-src 'self'\r
            Referrer-Policy: no-referrer\r
            Connection: close\r
            \r

            """
        return Data(head.utf8) + (headOnly ? Data() : body)
    }
}

/// One sensor or purifier as the page shows it. The app fills in the live
/// values (already calibrated); `low`, `high` and `spark` come from the store.
public struct WebCard: Encodable, Sendable {
    public var id: String
    public var name: String
    public var color: String
    /// "climate" or "air".
    public var kind: String
    public var outdoor = false
    public var main = false
    public var temp: Double?
    public var humidity: Double?
    public var battery: Int?
    /// Unix seconds of the reading (or the purifier's last report).
    public var at: Int?
    public var stale = false
    public var calibrated = false
    public var pm25: Int?
    public var allergen: Int?
    public var level: String?
    /// "Auto General", "Off", "Offline"…
    public var state: String?
    public var filterPercent: Int?
    public var warning: String?
    public var low: Double?
    public var high: Double?
    /// [minute, value] over the last 24 h.
    public var spark: [[Double]] = []

    public init(id: String, name: String, color: String, kind: String) {
        self.id = id
        self.name = name
        self.color = color
        self.kind = kind
    }
}

/// What the app hands the router for one request.
public struct WebData {
    public let store: Store
    public let cards: [WebCard]
    /// Calibrations to apply, by sensor (empty when the app's switch is off).
    public let fits: [UUID: CalibrationFit]
    public let now: Int
    /// Local UTC offset in minutes, so day buckets run midnight to midnight.
    public let utcOffset: Int
    /// PNG app icon at the given size.
    public let icon: (Int) -> Data?

    public init(store: Store, cards: [WebCard], fits: [UUID: CalibrationFit], now: Int, utcOffset: Int,
                icon: @escaping (Int) -> Data?) {
        self.store = store
        self.cards = cards
        self.fits = fits
        self.now = now
        self.utcOffset = utcOffset
        self.icon = icon
    }
}

public enum WebSite {
    public static let defaultPort: UInt16 = 8787

    /// The cards with their 24-hour trend and range filled in.
    public static func cards(_ data: WebData) -> [WebCard] { now(data).sensors }

    /// `data` is only asked for once a request is known to need it.
    public static func respond(_ request: WebRequest, data: () -> WebData) -> WebResponse {
        guard WebRequest.isLocalHost(request.host) else { return .text(403, "Open this page by the Mac's address or .local name.") }
        guard request.method == "GET" || request.method == "HEAD" else { return .text(405, "View only.") }
        func asset(_ type: String, _ text: String) -> WebResponse {
            WebResponse(status: 200, type: type + "; charset=utf-8", body: Data(text.utf8))
        }
        switch request.path {
        case "/": return asset("text/html", WebAssets.html)
        case "/app.js": return asset("text/javascript", WebAssets.script)
        case "/style.css": return asset("text/css", WebAssets.style)
        case "/widget": return asset("text/html", widgetPage(data(), size: request.query["size"], host: request.host))
        case "/widget.css": return asset("text/css", WebAssets.widgetStyle)
        case "/manifest.webmanifest": return asset("application/manifest+json", WebAssets.manifest)
        case "/icon-192.png", "/icon-512.png":
            guard let png = data().icon(request.path == "/icon-192.png" ? 192 : 512) else { break }
            return WebResponse(status: 200, type: "image/png", body: png)
        case "/api/now": return json(now(data()))
        case "/api/history": return json(history(data(), query: request.query))
        default: break
        }
        return .text(404, "Not found.")
    }

    private static func json<T: Encodable>(_ value: T) -> WebResponse {
        let body = (try? JSONEncoder().encode(value)) ?? Data("{}".utf8)
        return WebResponse(status: 200, type: "application/json; charset=utf-8", body: body)
    }

    // MARK: Widget page

    /// `/widget?size=…` is one home screen size; without a size, all of them.
    private static func widgetPage(_ data: WebData, size: String?, host: String) -> String {
        func clock(_ minute: Int) -> String {
            let local = ((minute + data.utcOffset) % 1440 + 1440) % 1440
            return String(format: "%02d:%02d", local / 60, local % 60)
        }
        let cards = now(data).sensors
        guard let size = size.flatMap(WidgetPage.Size.init(rawValue:)) else {
            return WidgetPage.chooser(host: host, cards: cards, time: clock(data.now), clock: clock)
        }
        return WidgetPage.page(size, cards: cards, time: clock(data.now), clock: clock)
    }

    // MARK: Data

    struct Now: Encodable {
        let time: Int
        let sensors: [WebCard]
    }

    static func now(_ data: WebData) -> Now {
        let cards = data.cards.map { card -> WebCard in
            var card = card
            guard let id = UUID(uuidString: card.id) else { return card }
            let day = points(data, id: id, air: card.kind == "air", metric: .temperature,
                             from: data.now - 1440, to: data.now, bucket: 10, offset: 0)
            card.spark = day.map { [Double($0.minute), round2($0.avg)] }
            card.low = day.map(\.low).min().map(round2)
            card.high = day.map(\.high).max().map(round2)
            return card
        }
        return Now(time: data.now * 60, sensors: cards)
    }

    private struct History: Encodable {
        struct Series: Encodable {
            let id: String
            /// [minute, average, low, high]
            let points: [[Double]]
        }
        struct Event: Encodable {
            let minute: Int
            let label: String
        }
        struct Change: Encodable {
            let id: String
            let from: Double
            let to: Double
        }
        struct Focus: Encodable {
            let minute: Int
            let label: String
            let changes: [Change]
        }
        let range: String
        let metric: String
        let from: Int
        let to: Int
        let bucket: Int
        let earliest: Int?
        let series: [Series]
        let events: [Event]
        let focus: Focus?
    }

    private enum Metric { case temperature, humidity, pm25 }

    private static func history(_ data: WebData, query: [String: String]) -> History {
        let range = query["range"].flatMap(ChartRange.init(rawValue:)) ?? .day
        let metric: Metric
        switch query["metric"] {
        case "hum": metric = .humidity
        case "pm25": metric = .pm25
        default: metric = .temperature
        }
        let earliest = data.store.earliestMinute()
        var window = ChartWindow(range: range)
        // Stepping back: clamped to the stored history, like the app's chart.
        if let end = query["end"].flatMap({ Int($0) }), end > 0, end < data.now {
            window = window.panned(by: end - data.now, now: data.now, earliest: earliest)
        }
        let span = window.span(now: data.now, earliest: earliest)
        let bucket = window.bucketMinutes(now: data.now, earliest: earliest)
        let charted = data.cards.compactMap { card -> (UUID, Bool)? in
            let air = card.kind == "air"
            guard air == (metric == .pm25), let id = UUID(uuidString: card.id) else { return nil }
            return (id, air)
        }
        func load(_ id: UUID, _ air: Bool, _ from: Int, _ to: Int, _ bucket: Int) -> [Point] {
            points(data, id: id, air: air, metric: metric, from: from, to: to, bucket: bucket, offset: data.utcOffset)
        }
        let series = charted.map { id, air in
            History.Series(id: id.uuidString, points: load(id, air, span.lowerBound, span.upperBound, bucket)
                .map { [Double($0.minute), round2($0.avg), round2($0.low), round2($0.high)] })
        }
        // As in the app: the reading at the newest marker against the latest.
        let focus = data.store.latestEvent().map { event in
            History.Focus(minute: event.minute, label: event.label, changes: charted.compactMap { id, air in
                let around = load(id, air, event.minute - 15, event.minute + 15, 1)
                let recent = load(id, air, data.now - 60, data.now, 1)
                guard let at = around.min(by: { abs($0.minute - event.minute) < abs($1.minute - event.minute) }),
                      let last = recent.last, last.minute >= at.minute else { return nil }
                return History.Change(id: id.uuidString, from: round2(at.avg), to: round2(last.avg))
            })
        }
        return History(range: range.rawValue, metric: query["metric"] ?? "temp", from: span.lowerBound, to: span.upperBound,
                       bucket: bucket, earliest: earliest, series: series,
                       events: data.store.events(from: span.lowerBound, to: span.upperBound)
                           .map { History.Event(minute: $0.minute, label: $0.label) },
                       focus: focus)
    }

    private struct Point {
        let minute: Int
        let avg, low, high: Double
    }

    private static func points(_ data: WebData, id: UUID, air: Bool, metric: Metric,
                               from: Int, to: Int, bucket: Int, offset: Int) -> [Point] {
        if air {
            return data.store.aggregateAir(id, from: from, to: to, bucketMinutes: bucket, alignOffset: offset)
                .map { Point(minute: $0.minute, avg: $0.pmAvg, low: $0.pmMin, high: $0.pmMax) }
        }
        let climate = data.store.aggregate(id, from: from, to: to, bucketMinutes: bucket, alignOffset: offset)
        if metric == .humidity {
            let c = data.fits[id]?.humidity ?? .identity
            return climate.map { Point(minute: $0.minute, avg: c.apply($0.humAvg), low: c.apply($0.humMin), high: c.apply($0.humMax)) }
        }
        let c = data.fits[id]?.temperature ?? .identity
        return climate.map { Point(minute: $0.minute, avg: c.apply($0.tempAvg), low: c.apply($0.tempMin), high: c.apply($0.tempMax)) }
    }

    private static func round2(_ v: Double) -> Double { (v * 100).rounded() / 100 }
}
