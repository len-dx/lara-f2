import SwiftUI

struct OTAView: View {
    @EnvironmentObject private var app: AppEnvironment
    @AppStorage("lara.ota.disabled") private var otaDisabled = false
    @State private var isWorking = false
    @State private var lastResult: String?

    var body: some View {
        FeatureScaffold(feature: .init(id: "tweak.ota_updates", title: "OTA Updates", category: "tweaks", requirements: [.vfs, .sbx], screen: .otaUpdates)) {
            List {
                Section(header: HeaderLabel(text: "Status", icon: "antenna.radiowaves.left.and.right")) {
                    LabeledContent("OTA Updates", value: L(otaDisabled ? "Disabled" : "Enabled"))
                }
                Section(header: HeaderLabel(text: "Actions", icon: "wrench.and.screwdriver"), footer: Text(L("Updates the disabled.plist through VFS. A reboot is required for changes to take effect."))) {
                    Button("Disable OTA Updates") { apply(true) }.disabled(isWorking || otaDisabled)
                    Button("Enable OTA Updates") { apply(false) }.disabled(isWorking || !otaDisabled)
                }
                if let lastResult { Text(L(lastResult)) }
            }
        }
        .environmentObject(app)
    }

    private func apply(_ disabled: Bool) {
        guard app.post.isVFSReady, app.post.isSBXReady else { lastResult = "Operation failed. Check logs for details."; return }
        isWorking = true
        DispatchQueue.global(qos: .userInitiated).async {
            let ok = app.post.setOTADisabled(disabled)
            DispatchQueue.main.async {
                isWorking = false
                if ok { otaDisabled = disabled; lastResult = disabled ? "OTA updates disabled. Reboot to apply." : "OTA updates enabled. Reboot to apply." }
                else { lastResult = app.post.launchdLastError; app.logs.log("(ota) \(app.post.launchdLastError)") }
            }
        }
    }
}
