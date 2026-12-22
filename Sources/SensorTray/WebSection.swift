import AppKit
import SwiftUI

/// Sensors window: the web page for the home network (off by default).
struct WebSection: View {
    @ObservedObject var web: WebServer

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Toggle("Web page on home network", isOn: Binding(get: { web.enabled }, set: { web.setEnabled($0) }))
                if case .failed(let reason) = web.status {
                    Label(reason, systemImage: "exclamationmark.triangle.fill")
                        .font(.caption).foregroundStyle(.orange).lineLimit(1)
                }
                Spacer()
            }
            if web.enabled {
                ForEach(web.addresses, id: \.self) { address in
                    HStack(spacing: 6) {
                        Text(address)
                            .font(.system(size: 11, design: .monospaced))
                            .textSelection(.enabled)
                        Button("Copy") {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(address, forType: .string)
                        }
                        Button("Open") {
                            if let url = URL(string: address) { NSWorkspace.shared.open(url) }
                        }
                    }
                    .controlSize(.small)
                }
            }
            Text("Anyone on the same network can see sensor names and readings, without a password. View only, and only while this Mac is awake. On Android: open the address in Chrome, then Add to Home screen.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
