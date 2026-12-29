import SwiftUI

struct TrainerSheet: View {
    @EnvironmentObject private var trainer: TrainerManager
    @Environment(\.theme) private var theme
    @Environment(\.dismissSheet) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                HUDLabel(text: "Devices", size: 16, color: theme.primary)
                Spacer()
                if !trainer.isScanning {
                    Button("Search again") { trainer.startScan() }.buttonStyle(HUDButtonStyle())
                }
                Button("Close") { dismiss() }.buttonStyle(HUDButtonStyle())
            }

            #if os(macOS)
            section("ANT+ USB stick") {
                row(
                    title: trainer.antStickPresent ? "ANT+ stick detected" : "No ANT+ stick found",
                    detail: "Garmin ANT USB2 / ANT USB-m · FE-C trainer + HR strap",
                    enabled: trainer.antStickPresent
                ) {
                    trainer.connectANT()
                    dismiss()
                }
            }

            #endif

            section("Trainer · Bluetooth") {
                if trainer.discovered.isEmpty {
                    Text(scanText).font(theme.labelFont(13)).foregroundStyle(theme.dim).padding(.vertical, 6)
                }
                ForEach(trainer.discovered) { d in
                    row(title: d.name, detail: [d.protocols, "\(d.rssi) dBm"].filter { !$0.isEmpty }.joined(separator: " · ")) {
                        trainer.connect(d.id)
                        dismiss()
                    }
                }
            }

            section("Heart rate · Bluetooth") {
                if case .connected(let name) = trainer.hrStatus {
                    row(title: name, detail: "Connected", button: "Disconnect") { trainer.forgetHR() }
                } else {
                    if case .unavailable(let why) = trainer.hrStatus {
                        Text(why).font(theme.labelFont(13)).foregroundStyle(theme.dim).padding(.vertical, 6)
                    } else if case .connecting(let name) = trainer.hrStatus {
                        Text("Connecting · \(name)").font(theme.labelFont(13)).foregroundStyle(theme.dim).padding(.vertical, 6)
                    } else if trainer.discoveredHR.isEmpty {
                        Text(trainer.isScanning ? "Searching… put the strap on to wake it."
                                                : "No strap found · put it on, then search again.").font(theme.labelFont(13)).foregroundStyle(theme.dim).padding(.vertical, 6)
                    }
                    ForEach(trainer.discoveredHR) { d in
                        // Stays open after connecting, so the trainer can be picked too.
                        row(title: d.name, detail: "\(d.rssi) dBm") { trainer.connectHR(d.id) }
                    }
                }
            }

            section("No hardware") {
                row(title: "Demo trainer", detail: "Simulated power — follows ERG targets") {
                    trainer.connectDemo()
                    dismiss()
                }
            }
            Spacer(minLength: 0)
        }
        .padding(24)
        .sheetContainer(width: 560)
        .background(HUDBackground())
        .onAppear { trainer.startScan() }
        .onDisappear { trainer.stopScan() }
    }

    private var scanText: String {
        if case .unavailable(let why) = trainer.status { return why }
        return trainer.isScanning ? "Searching… pedal to wake the trainer."
                                  : "No trainer found · pedal to wake it, then search again."
    }

    private func section<C: View>(_ title: String, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HUDLabel(text: title)
            content()
        }
    }

    private func row(title: String, detail: String, button: String = "Connect", enabled: Bool = true,
                     action: @escaping () -> Void) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(theme.labelFont(14)).foregroundStyle(theme.primary)
                Text(detail).font(theme.labelFont(11)).foregroundStyle(theme.dim)
            }
            Spacer()
            Button(button, action: action).buttonStyle(HUDButtonStyle()).disabled(!enabled).opacity(enabled ? 1 : 0.4)
        }
        .hudPanel(padding: 12)
        .fixedSize(horizontal: false, vertical: true)
    }
}
