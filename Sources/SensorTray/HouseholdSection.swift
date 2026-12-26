import AppKit
import CoreImage.CIFilterBuiltins
import SensorTrayCore
import SwiftUI

/// Sensors window: widgets away from home (off by default). The link is a
/// key, so it's never shown as text here.
struct HouseholdSection: View {
    @ObservedObject var household: HouseholdSender
    @StateObject private var showCode = ViewState(false)
    @StateObject private var confirmNew = ViewState(false)

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Toggle("Widgets away from home", isOn: Binding(get: { household.enabled }, set: { household.setEnabled($0) }))
                statusLabel
                Spacer()
            }
            if household.enabled {
                HStack(spacing: 6) {
                    Button("Copy link") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(household.link, forType: .string)
                    }
                    Button("QR code") { showCode.value = true }
                        .popover(isPresented: $showCode.value) {
                            if let code = Self.qrCode(household.link) {
                                Image(nsImage: code).interpolation(.none).resizable().frame(width: 220, height: 220).padding(16)
                                    .background(.white)
                            }
                        }
                    Button("New link…") { confirmNew.value = true }
                    Spacer()
                    Picker("Send every", selection: Binding(get: { household.interval }, set: { household.setInterval($0) })) {
                        ForEach(HouseholdSender.intervals, id: \.self) { Text("\($0) minutes").tag($0) }
                    }
                    .fixedSize()
                }
                .controlSize(.small)
            }
            Text("Sends readings, encrypted, through ntfy.sh for a web page that only your link can unlock. Share the link with your household only: anyone who has it can read them.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .alert("Make a new link?", isPresented: $confirmNew.value) {
            Button("New link", role: .destructive) { household.newLink() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Widgets set up with the old link stop updating. Send the new one to everyone who should keep access.")
        }
    }

    private static func qrCode(_ text: String) -> NSImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        guard let output = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 8, y: 8)),
              let image = CIContext().createCGImage(output, from: output.extent) else { return nil }
        return NSImage(cgImage: image, size: NSSize(width: output.extent.width, height: output.extent.height))
    }

    @ViewBuilder
    private var statusLabel: some View {
        switch household.status {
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
