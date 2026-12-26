import AppKit
import SwiftUI

/// Sensors window: the iPhone widget feed (off by default).
struct WidgetSection: View {
    @ObservedObject var widget: WidgetSender

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Toggle("iPhone widget", isOn: Binding(get: { widget.enabled }, set: { widget.setEnabled($0) }))
                    .disabled(!widget.hasValidTopic)
                statusLabel
                Spacer()
            }
            HStack(spacing: 6) {
                Text("Send every").font(.caption)
                Picker("Send every", selection: Binding(get: { widget.interval }, set: { widget.setInterval($0) })) {
                    ForEach(WidgetSender.intervals, id: \.self) { Text(Self.every($0)).tag($0) }
                }
                .labelsHidden()
                .fixedSize()
                Spacer()
            }
            .controlSize(.small)
            HStack(spacing: 6) {
                SecureField("ntfy address", text: Binding(get: { widget.topic }, set: { widget.setTopic($0) }))
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 11, design: .monospaced))
                Button("Copy") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(widget.topic, forType: .string)
                }
                .disabled(!widget.hasValidTopic)
                Button("New") { widget.generateTopic() }
                    .help("Make a new random address. The widget on your iPhone needs the same one.")
            }
            .controlSize(.small)
            Text(caption)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// ntfy.sh allows 250 messages a day per network address.
    private var limitNote: String {
        86_400 / widget.interval > 250
            ? " At this rate ntfy.sh's limit of 250 messages a day is reached, and sending pauses until it resets."
            : ""
    }

    private static func every(_ interval: TimeInterval) -> String {
        interval < 60 ? "\(Int(interval)) seconds" : interval == 60 ? "minute" : "\(Int(interval / 60)) minutes"
    }

    private var caption: String {
        widget.hasValidTopic
            ? "Sends sensor names, colours, temperature, humidity and PM2.5 every \(Self.every(widget.interval)) while this Mac is awake, and when you tap refresh on the widget, through ntfy.sh, a public relay with no login. Anyone who knows the address can read them, so keep it private." + limitNote
            : "Paste the address your widget uses, or make a new one (then give it to the widget). At least 20 letters, digits, - or _."
    }

    @ViewBuilder
    private var statusLabel: some View {
        switch widget.status {
        case .idle: EmptyView()
        case .sending: ProgressView().controlSize(.mini)
        case .sent(let date):
            Text("Sent \(date, format: .relative(presentation: .named, unitsStyle: .abbreviated))")
                .font(.caption).foregroundStyle(.secondary)
        case .failed(let reason):
            Label(reason, systemImage: "exclamationmark.triangle.fill")
                .font(.caption).foregroundStyle(.orange).lineLimit(1)
        }
    }
}

/// "Readings are stored on this Mac only", unless a feed sends them out.
struct StorageNote: View {
    @ObservedObject var widget: WidgetSender
    @ObservedObject var household: HouseholdSender

    var body: some View {
        Text(widget.enabled || household.enabled ? "Stored on this Mac; a widget feed is on." : "Readings are stored on this Mac only.")
            .font(.caption)
            .foregroundStyle(.tertiary)
    }
}
