import Foundation

/// The `/widget` pages, for "website widget" apps on a phone. Those capture a
/// page as a picture, so each home screen size is one SVG drawn in that shape,
/// complete as sent, with no script. Bigger sizes show more.
enum WidgetPage {
    enum Size: String, CaseIterable {
        case small, strip, wide, large, max

        var title: String {
            switch self {
            case .small: return "Small 2×2"
            case .strip: return "Strip 4×1"
            case .wide: return "Wide 4×2"
            case .large: return "Large 4×3"
            case .max: return "Max 4×4"
            }
        }

        var width: Double { self == .small ? 360 : 400 }
        var height: Double {
            switch self {
            case .small: return 360
            case .strip: return 100
            case .wide: return 200
            case .large: return 300
            case .max: return 400
            }
        }

        /// The size one sensor's cell is designed at; it's scaled to fit.
        var cell: (width: Double, height: Double) {
            switch self {
            case .small: return (360, 86)
            case .strip: return (100, 84)
            case .wide: return (200, 92)
            case .large: return (200, 142)
            case .max: return (400, 96)
            }
        }

        /// Columns and rows for `count` sensors.
        func grid(_ count: Int) -> (columns: Int, rows: Int) {
            let n = Swift.max(count, 1)
            switch self {
            case .strip: return (n, 1)
            case .small, .max: return (1, n)
            case .wide, .large: return (2, (n + 1) / 2)
            }
        }
    }

    private static let footer = 16.0

    /// One size, filling the width of the screen.
    static func page(_ size: Size, cards: [WebCard], time: String, clock: (Int) -> String) -> String {
        document(body: "<main>\(svg(size, cards: cards, time: time, clock: clock))</main>")
    }

    /// Every size with its address, to choose from.
    static func chooser(host: String, cards: [WebCard], time: String, clock: (Int) -> String) -> String {
        let sizes = Size.allCases.map { size -> String in
            let path = "/widget?size=\(size.rawValue)"
            return """
                <section><h2>\(size.title)</h2><p>\(escape("http://" + host + path))</p>
                <a href="\(path)">\(svg(size, cards: cards, time: time, clock: clock))</a></section>
                """
        }
        return document(body: "<main class=\"choose\"><p>Pick the size of your widget, then give your widget app that address.</p>\n"
            + sizes.joined(separator: "\n") + "</main>")
    }

    private static func document(body: String) -> String {
        """
        <!doctype html>
        <html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
        <meta http-equiv="refresh" content="60"><title>Sensors</title><link rel="stylesheet" href="/widget.css"></head>
        <body>\(body)</body></html>
        """
    }

    static func svg(_ size: Size, cards: [WebCard], time: String, clock: (Int) -> String) -> String {
        let grid = size.grid(cards.count), design = size.cell
        let cellWidth = size.width / Double(grid.columns), cellHeight = (size.height - footer) / Double(grid.rows)
        let scale = min(cellWidth / design.width, cellHeight / design.height)
        let outdoor = cards.first { $0.outdoor && $0.kind == "climate" }
        let cells = cards.enumerated().map { index, card -> String in
            let column = index % grid.columns, row = index / grid.columns
            // Tiles stretch to their cell; the contents keep their shape.
            let x = Double(column) * cellWidth, y = Double(row) * cellHeight
            let width = cellWidth / scale, height = cellHeight / scale
            return """
                <g transform="translate(\(number(x)) \(number(y))) scale(\(String(format: "%.4f", scale)))">\
                <rect class="tile" x="3" y="3" width="\(number(width - 6))" height="\(number(height - 6))" rx="10"/>\
                <g transform="translate(\(number((width - design.width) / 2)) \(number((height - design.height) / 2)))">\
                \(contents(size, card: card, outdoor: outdoor, clock: clock))</g></g>
                """
        }
        return """
            <svg class="\(size.rawValue)" viewBox="0 0 \(number(size.width)) \(number(size.height))" role="img" aria-label="Sensor readings">
            \(cells.joined(separator: "\n"))
            \(text(size.width / 2, size.height - 4, 11, "As of \(time) · lines show 24 h", css: "dim", anchor: "middle"))
            </svg>
            """
    }

    private static func contents(_ size: Size, card: WebCard, outdoor: WebCard?, clock: (Int) -> String) -> String {
        let air = card.kind == "air"
        let value = air ? card.pm25.map(String.init) ?? "--" : card.temp.map { String(format: "%.1f°", $0) } ?? "--"
        let last = card.stale ? card.at.map { "Last " + clock($0 / 60) } ?? "No signal" : nil
        let short = air ? "PM2.5" : card.humidity.map { "\(Int($0.rounded()))%" } ?? "--"
        let detail = last ?? (air ? ["PM2.5", card.level].compactMap { $0 }.joined(separator: " · ") : short)
        let valueClass = card.stale ? "old" : "text"

        func name(_ x: Double, _ y: Double, _ points: Double, room: Double) -> String {
            let fits = Swift.max(Int((room - points) / (points * 0.52)), 3)
            // A cut-off purifier name can read like the room's thermometer.
            let label = card.name.count <= fits ? card.name : air ? "Purifier" : String(card.name.prefix(fits - 1)) + "…"
            return "<circle cx=\"\(number(x + points * 0.3))\" cy=\"\(number(y - points * 0.33))\" r=\"\(number(points * 0.3))\" "
                + "fill=\"\(safeColor(card.color))\"/>"
                + text(x + points * 0.9, y, points, label, css: "name")
        }
        let range: String
        if let low = card.low, let high = card.high {
            range = air ? "24 h \(Int(low)) to \(Int(high))" : String(format: "24 h %.1f° to %.1f°", low, high)
        } else {
            range = ""
        }

        switch size {
        case .small:
            return name(16, 34, 19, room: air ? 290 : 215)
                + text(16, 66, 16, last ?? short, css: "dim")
                + trend(card, x: 104, y: 46, width: 100, height: 30)
                + text(346, 62, 48, value, css: valueClass, anchor: "end")
        case .strip:
            return name(9, 20, 11, room: 84)
                + text(9, 51, 29, value, css: valueClass)
                + text(9, 65, 11, last ?? short, css: "dim")
                + trend(card, x: 9, y: 70, width: 82, height: 9)
        case .wide:
            return name(11, 23, 14, room: 186)
                + text(11, 57, 32, value, css: valueClass)
                + text(11, 77, 12, detail, css: "dim")
                + trend(card, x: 108, y: 36, width: 80, height: 42)
        case .large:
            return name(12, 24, 15, room: 184)
                + text(12, 66, 40, value, css: valueClass)
                + text(12, 85, 13, detail, css: "dim")
                + text(188, 85, 11, range, css: "dim", anchor: "end")
                + trend(card, x: 12, y: 94, width: 176, height: 38)
        case .max:
            var extra: [String] = [range]
            if air {
                extra += [card.level, card.state, card.allergen.map { "Allergens \($0)/12" }].compactMap { $0 }
                if let warning = card.warning { extra.append(warning) }
                else if let filter = card.filterPercent { extra.append("Filter \(filter)%") }
            } else {
                if let outdoor, !card.outdoor, !card.stale, !outdoor.stale, let t = card.temp, let out = outdoor.temp {
                    extra.append(String(format: "%+.1f° vs outside", t - out))
                }
                if let battery = card.battery { extra.append("Battery \(battery)%") }
            }
            return name(14, 24, 15, room: 372)
                + text(14, 65, 38, value, css: valueClass)
                + text(14, 85, 13, last ?? short, css: "dim")
                + trend(card, x: 148, y: 30, width: 238, height: 42)
                + text(386, 85, 11, extra.filter { !$0.isEmpty }.joined(separator: " · "), css: "dim", anchor: "end")
        }
    }

    private static func text(_ x: Double, _ y: Double, _ size: Double, _ content: String, css: String,
                             anchor: String = "start") -> String {
        "<text class=\"\(css)\" x=\"\(number(x))\" y=\"\(number(y))\" font-size=\"\(number(size))\" text-anchor=\"\(anchor)\">"
            + escape(content) + "</text>"
    }

    /// The last 24 hours as a line, broken where readings are missing.
    private static func trend(_ card: WebCard, x: Double, y: Double, width: Double, height: Double) -> String {
        let values = card.spark.map { $0[1] }
        guard let lowest = values.min(), let highest = values.max(), let newest = card.spark.last else { return "" }
        // A minimum span, so a steady reading doesn't look like a mountain range.
        let span = Swift.max(highest - lowest, card.kind == "air" ? 5 : 1), middle = (highest + lowest) / 2
        let end = newest[0], start = end - 1440
        var path = "", last: Double?
        for point in card.spark where point[0] >= start {
            let px = x + (point[0] - start) / 1440 * width, py = y + height / 2 - (point[1] - middle) / span * height
            let lifted = last.map { point[0] - $0 > 30 } ?? true
            path += String(format: "%@%.1f %.1f", lifted ? "M" : "L", px, py) + (lifted ? "h0.1" : "")
            last = point[0]
        }
        return "<path d=\"\(path)\" fill=\"none\" stroke=\"\(safeColor(card.color))\" stroke-width=\"2\" "
            + "stroke-linecap=\"round\" stroke-linejoin=\"round\"/>"
    }

    private static func number(_ value: Double) -> String {
        value == value.rounded() ? String(Int(value)) : String(format: "%.2f", value)
    }

    private static func escape(_ text: String) -> String {
        [("&", "&amp;"), ("<", "&lt;"), (">", "&gt;"), ("\"", "&quot;"), ("'", "&#39;")]
            .reduce(text) { $0.replacingOccurrences(of: $1.0, with: $1.1) }
    }

    /// The colour if it's a plain `#rrggbb`, else grey.
    private static func safeColor(_ color: String) -> String {
        color.count == 7 && color.hasPrefix("#") && color.dropFirst().allSatisfy(\.isHexDigit) ? color : "#888888"
    }
}
