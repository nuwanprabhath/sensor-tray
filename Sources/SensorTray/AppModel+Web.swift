import AppKit
import SensorTrayCore

/// What the web page shows, taken from the same state as the popover.
extension AppModel {
    func webData() -> WebData {
        var fits: [UUID: CalibrationFit] = [:]
        for id in calibrations.keys { fits[id] = correction(for: id) }
        return WebData(store: store, cards: sensors.map(webCard), fits: fits, now: Int.nowMinute(),
                       utcOffset: TimeZone.current.secondsFromGMT() / 60, icon: Self.iconPNG)
    }

    /// The cards as the household's widgets show them.
    func widgetCards() -> [WebCard] { WebSite.cards(webData()) }

    private func webCard(_ sensor: SensorConfig) -> WebCard {
        var card = WebCard(id: sensor.id.uuidString, name: sensor.name, color: color(for: sensor).hexString,
                           kind: sensor.model.isAirPurifier ? "air" : "climate")
        card.outdoor = sensor.isOutdoor
        card.main = sensor.id == mainSensor?.id
        if sensor.model.isAirPurifier {
            guard let live = air[sensor.id] else { return card }
            let reading = live.reading
            card.pm25 = reading.pm25
            card.allergen = reading.allergenIndex
            card.level = reading.pm25.map { AirQualityLevel(pm25: $0).title }
            card.state = live.status == .unreachable ? "Offline" : reading.isOn == false ? "Off" : reading.mode
            card.filterPercent = reading.filterPercentLeft
            card.warning = reading.filterNeedsReplacing ? "Replace the filter"
                : reading.preFilterNeedsCleaning ? "Clean the pre-filter" : nil
            card.at = live.updatedAt > .distantPast ? Int(live.updatedAt.timeIntervalSince1970) : nil
            card.stale = live.status != .reachable
        } else {
            card.calibrated = correction(for: sensor.id) != nil
            guard let live = displayReading(sensor.id) else { return card }
            card.temp = live.reading.tempC
            card.humidity = live.reading.humidity
            card.battery = live.reading.battery
            card.at = Int(live.at.timeIntervalSince1970)
            card.stale = live.isStale
        }
        return card
    }

    /// The app's own icon, for the phone's home screen.
    private static var icons: [Int: Data] = [:]

    private static func iconPNG(_ size: Int) -> Data? {
        if let cached = icons[size] { return cached }
        guard let image = NSApp.applicationIconImage,
              let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8,
                                            samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        image.draw(in: NSRect(x: 0, y: 0, width: size, height: size))
        NSGraphicsContext.restoreGraphicsState()
        icons[size] = bitmap.representation(using: .png, properties: [:])
        return icons[size]
    }
}
