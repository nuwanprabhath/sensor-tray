import SensorTrayCore
import ServiceManagement
import SwiftUI

/// Manage sensors: rename, choose the menu bar and outdoor ones, reorder,
/// export, remove,
/// and add newly discovered ones.
struct SensorsView: View {
    @EnvironmentObject private var model: AppModel
    @StateObject private var launchAtLogin = ViewState(LoginItem.isEnabled)
    @StateObject private var confirmRemove = ViewState<SensorConfig?>(nil)
    @Environment(\.openWindow) private var openWindow
    @AppStorage(MenuBarLayout.key) private var layout: MenuBarLayout = .stacked

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            section("Your sensors") {
                if model.sensors.isEmpty {
                    Text("Nothing added yet — pick a sensor below.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .padding(.vertical, 6)
                } else {
                    ForEach(Array(model.sensors.enumerated()), id: \.element.id) { index, sensor in
                        if index > 0 { Divider() }
                        ConfiguredRow(sensor: sensor, index: index, onRemove: { confirmRemove.value = sensor })
                    }
                }
            }

            section("Nearby") {
                let nearby = model.unconfiguredNearby
                let purifiers = model.unconfiguredPurifiers
                ForEach(Array(purifiers.enumerated()), id: \.element.deviceID) { index, info in
                    if index > 0 { Divider() }
                    PurifierRow(info: info)
                }
                if !purifiers.isEmpty && !nearby.isEmpty { Divider() }
                if nearby.isEmpty && purifiers.isEmpty {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text("Looking for Govee and ThermoPro sensors…")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 6)
                } else {
                    ForEach(Array(nearby.enumerated()), id: \.element.id) { index, sensor in
                        if index > 0 { Divider() }
                        NearbyRow(sensor: sensor)
                    }
                }
            }

            SparkWindowPicker(charts: model.charts)

            HStack(spacing: 8) {
                Text("Calibration")
                Button("Calibrate sensors…") {
                    openWindow(id: "calibration")
                    NSApp.activate(ignoringOtherApps: true)
                }
                .controlSize(.small)
                .disabled(model.sensors.filter { !$0.model.isAirPurifier }.count < 2)
                Text(calibrationCaption)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            if model.outdoorSensor != nil {
                HStack(spacing: 8) {
                    Text("Menu bar")
                    Picker("Menu bar", selection: $layout) {
                        ForEach(MenuBarLayout.allCases) { Text($0.title).tag($0) }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .fixedSize()
                    Text(layout.caption)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            HStack(spacing: 6) {
                if model.isDiscoveringPurifiers {
                    ProgressView().controlSize(.small)
                    Text("Searching the network for air purifiers…")
                } else {
                    Button("Find air purifiers") { model.discoverPurifiers() }
                        .buttonStyle(.link)
                    Text("Philips Air+ purifiers on this Wi-Fi network")
                        .foregroundStyle(.tertiary)
                }
            }
            .font(.caption)

            WidgetSection(widget: model.widget)

            WebSection(web: model.web)

            HouseholdSection(household: model.household)

            HStack {
                Toggle("Launch at login", isOn: $launchAtLogin.value)
                    .onChange(of: launchAtLogin.value) { _, enabled in
                        launchAtLogin.value = LoginItem.set(enabled)
                    }
                Spacer()
                StorageNote(widget: model.widget, household: model.household)
            }
        }
        .padding(20)
        .frame(width: 480)
        .onAppear { model.discoverPurifiers() }
        .alert("Remove \(confirmRemove.value?.name ?? "sensor")?", isPresented: Binding(
            get: { confirmRemove.value != nil }, set: { if !$0 { confirmRemove.value = nil } }
        )) {
            Button("Remove", role: .destructive) {
                if let sensor = confirmRemove.value { model.remove(sensor.id) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Its stored history is deleted too.")
        }
    }

    private var calibrationCaption: String {
        let count = model.calibrations.values.filter { $0.fit != nil }.count
        return count == 0 ? "Match sensors of different brands" : count == 1 ? "1 sensor corrected" : "\(count) sensors corrected"
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.headline)
            VStack(alignment: .leading, spacing: 8) {
                content()
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
        }
    }
}

private struct ConfiguredRow: View {
    @EnvironmentObject private var model: AppModel
    let sensor: SensorConfig
    let index: Int
    let onRemove: () -> Void
    @StateObject private var name = ViewState("")

    var body: some View {
        HStack(spacing: 10) {
            ColorDot(sensor: sensor)

            VStack(alignment: .leading, spacing: 2) {
                TextField("Name", text: $name.value)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13, weight: .medium))
                    .onSubmit { model.rename(sensor.id, to: name.value) }
                    .onAppear { name.value = sensor.name }
                    .onChange(of: sensor.name) { _, newName in name.value = newName }
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            if sensor.model.isAirPurifier {
                // Keeps the columns aligned; purifiers can't be in the menu bar.
                Image(systemName: "tree").hidden()
                Image(systemName: "star").hidden()
            } else {
                Button {
                    model.setOutdoor(sensor.id, !sensor.isOutdoor)
                } label: {
                    Image(systemName: sensor.isOutdoor ? "tree.fill" : "tree")
                        .foregroundStyle(sensor.isOutdoor ? .green : .secondary)
                }
                .help(sensor.isOutdoor ? "Outdoor sensor, shown next to the indoor one in the menu bar. Click to make it indoor."
                                       : "Mark as the outdoor sensor")
                if sensor.isOutdoor {
                    // Already in the menu bar, in the outdoor slot.
                    Image(systemName: "star").hidden()
                } else {
                    Button {
                        model.setMain(sensor.id)
                    } label: {
                        Image(systemName: sensor.isMain ? "star.fill" : "star")
                            .foregroundStyle(sensor.isMain ? .yellow : .secondary)
                    }
                    .help(sensor.isMain ? "Shown in the menu bar" : "Show in the menu bar")
                }
            }

            Button { model.move(sensor.id, by: -1) } label: { Image(systemName: "chevron.up") }
                .disabled(index == 0)
                .help("Move up")
            Button { model.move(sensor.id, by: 1) } label: { Image(systemName: "chevron.down") }
                .disabled(index == model.sensors.count - 1)
                .help("Move down")
            Button { model.exportCSV(sensor.id) } label: { Image(systemName: "square.and.arrow.up") }
                .help("Export history as CSV")
            Button(action: onRemove) { Image(systemName: "trash") }
                .help("Remove sensor")
        }
        .buttonStyle(.borderless)
        .onDisappear { model.rename(sensor.id, to: name.value) }
        // Saves ~0.8s after typing stops, so renames stick without Return.
        .task(id: name.value) {
            try? await Task.sleep(nanoseconds: 800_000_000)
            if !Task.isCancelled { model.rename(sensor.id, to: name.value) }
        }
    }

    private var subtitle: String {
        if sensor.model.isAirPurifier {
            var parts = [model.discoveredPurifiers[sensor.id].map { "Philips \($0.model)" } ?? "Philips air purifier"]
            if let pm = model.air[sensor.id]?.reading.pm25 { parts.append("PM2.5 \(pm) µg/m³") }
            return parts.joined(separator: " · ")
        }
        // The advertised name (e.g. "GVH5075_8D84") tells identical units apart.
        var parts = [model.nearby[sensor.id]?.advert.name ?? "\(sensor.model.brand.displayName) \(sensor.model.displayName)"]
        if let live = model.displayReading(sensor.id) {
            parts.append(String(format: "%.1f°C · %.0f%%", live.reading.tempC, live.reading.humidity))
        }
        return parts.joined(separator: " · ")
    }
}

private struct NearbyRow: View {
    @EnvironmentObject private var model: AppModel
    let sensor: NearbySensor

    var body: some View {
        HStack(spacing: 10) {
            SignalBars(rssi: sensor.advert.rssi)

            VStack(alignment: .leading, spacing: 2) {
                Text(sensor.advert.name)
                    .font(.system(size: 13, weight: .medium))
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button("Add") { model.add(sensor) }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
        }
    }

    private var subtitle: String {
        var parts = ["\(sensor.advert.model.brand.displayName) \(sensor.advert.model.displayName)"]
        if let r = sensor.advert.reading {
            parts.append(String(format: "%.1f°C · %.0f%%", r.tempC, r.humidity))
        }
        return parts.joined(separator: " · ")
    }
}

private struct PurifierRow: View {
    @EnvironmentObject private var model: AppModel
    let info: PurifierInfo

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "wind")
                .foregroundStyle(.secondary)
                .frame(width: 20)
            VStack(alignment: .leading, spacing: 2) {
                Text(info.name)
                    .font(.system(size: 13, weight: .medium))
                Text("Philips \(info.model) · Wi-Fi \(info.host)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("Add") { model.addPurifier(info) }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
        }
    }
}

/// The sensor's color; click to pick another (palette swatches or any
/// color via the system picker). Used for its card, sparkline and chart line.
private struct ColorDot: View {
    @EnvironmentObject private var model: AppModel
    let sensor: SensorConfig
    @StateObject private var showPicker = ViewState(false)

    var body: some View {
        let current = model.color(for: sensor)
        Button {
            showPicker.value = true
        } label: {
            Circle()
                .fill(current)
                .frame(width: 14, height: 14)
                .overlay(Circle().strokeBorder(.primary.opacity(0.2)))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help("Change color")
        .popover(isPresented: $showPicker.value, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Color").font(.headline)
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(22), spacing: 8), count: 6), spacing: 8) {
                    ForEach(Array(ColorDot.swatches.enumerated()), id: \.offset) { _, swatch in
                        Button {
                            model.setColor(sensor.id, to: swatch)
                            showPicker.value = false
                        } label: {
                            Circle()
                                .fill(swatch)
                                .frame(width: 22, height: 22)
                                .overlay {
                                    if swatch.hexString == current.hexString {
                                        Image(systemName: "checkmark")
                                            .font(.system(size: 10, weight: .bold))
                                            .foregroundStyle(.white)
                                    }
                                }
                        }
                        .buttonStyle(.plain)
                    }
                }
                Divider()
                HStack {
                    ColorPicker("Custom…", selection: Binding(
                        get: { current },
                        set: { model.setColor(sensor.id, to: $0) }
                    ), supportsOpacity: false)
                    Spacer()
                    Button("Reset") {
                        model.setColor(sensor.id, to: nil)
                        showPicker.value = false
                    }
                    .disabled(sensor.colorHex == nil)
                }
                .font(.callout)
            }
            .padding(14)
            .frame(width: 220)
        }
    }

    static let swatches: [Color] = AppModel.palette + [.red, .blue, .brown, .cyan]
}

/// Four bars from RSSI so you can tell which sensor is the one next to you.
struct SignalBars: View {
    let rssi: Int

    private var level: Int {
        switch rssi {
        case (-60)...: return 4
        case (-70)...: return 3
        case (-80)...: return 2
        default: return 1
        }
    }

    var body: some View {
        HStack(alignment: .bottom, spacing: 2) {
            ForEach(1...4, id: \.self) { bar in
                RoundedRectangle(cornerRadius: 1)
                    .fill(bar <= level ? Color.accentColor : Color.secondary.opacity(0.25))
                    .frame(width: 3, height: CGFloat(3 + bar * 3))
            }
        }
        .frame(width: 20, height: 16, alignment: .bottom)
        .help("Signal \(rssi) dBm")
    }
}

/// How much time the popover's per-sensor sparklines cover.
private struct SparkWindowPicker: View {
    @ObservedObject var charts: ChartModel

    var body: some View {
        HStack(spacing: 8) {
            Text("Card charts")
            Picker("Card charts", selection: Binding(get: { charts.sparkWindow }, set: { charts.setSparkWindow($0) })) {
                ForEach(SparkWindow.allCases) { Text($0.title).tag($0) }
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .fixedSize()
        }
        .help("How much recent time each sensor's small chart in the popover shows")
    }
}
