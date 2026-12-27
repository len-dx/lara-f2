import SwiftUI

struct ScreenTimeView: View {
    @EnvironmentObject private var app: AppEnvironment
    @AppStorage("lara.screentime.disabled") private var screenTimeDisabled = false
    @State private var killScreenTimeAgent = true
    @State private var killUsageTrackingAgent = true
    @State private var killHomed = false
    @State private var killFamilycircled = false
    @State private var isWorking = false
    @State private var lastResult: String?

    var body: some View {
        FeatureScaffold(feature: .init(id: "tweak.screen_time", title: "Screen Time", category: "tweaks", requirements: [.vfs, .sbx], screen: .screenTime)) {
            List {
                Section(header: HeaderLabel(text: "Status", icon: "hourglass")) {
                    LabeledContent("Screen Time", value: L(screenTimeDisabled ? "Disabled" : "Enabled"))
                }
                Section(header: HeaderLabel(text: "Daemons", icon: "gearshape.2"), footer: Text(L("Select optional daemons. ScreenTimeAgent and UsageTrackingAgent are the minimum required."))) {
                    Toggle("ScreenTimeAgent", isOn: $killScreenTimeAgent).disabled(isWorking || screenTimeDisabled)
                    Toggle("UsageTrackingAgent", isOn: $killUsageTrackingAgent).disabled(isWorking || screenTimeDisabled)
                    Toggle("Homed", isOn: $killHomed).disabled(isWorking || screenTimeDisabled)
                    Toggle("Familycircled", isOn: $killFamilycircled).disabled(isWorking || screenTimeDisabled)
                }
                Section(header: HeaderLabel(text: "Actions", icon: "wrench.and.screwdriver"), footer: Text("Updates disabled.plist through VFS. A reboot is required for changes to take effect.")) {
                    Button("Disable Screen Time") { applyDisable() }.disabled(isWorking || screenTimeDisabled)
                    Button("Enable Screen Time") { applyEnable() }.disabled(isWorking || !screenTimeDisabled)
                }
                if let lastResult { Text(L(lastResult)) }
            }
        }
        .environmentObject(app)
    }

    private func applyDisable() {
        guard app.post.isVFSReady, app.post.isSBXReady else { lastResult = "Operation failed. Check logs for details."; return }
        isWorking = true
        let result = (killScreenTimeAgent, killUsageTrackingAgent, killHomed, killFamilycircled)
        DispatchQueue.global(qos: .userInitiated).async {
            let ok = app.post.screenTimeDisable(killScreenTimeAgent: result.0, killUsageTrackingAgent: result.1, killHomed: result.2, killFamilycircled: result.3)
            DispatchQueue.main.async { isWorking = false; screenTimeDisabled = ok; lastResult = ok ? "Screen Time disabled. Reboot to apply." : app.post.launchdLastError }
        }
    }

    private func applyEnable() {
        guard app.post.isVFSReady, app.post.isSBXReady else { lastResult = "Operation failed. Check logs for details."; return }
        isWorking = true
        DispatchQueue.global(qos: .userInitiated).async {
            let ok = app.post.screenTimeEnable()
            DispatchQueue.main.async { isWorking = false; screenTimeDisabled = !ok; lastResult = ok ? "Screen Time enabled. Reboot to apply." : app.post.launchdLastError }
        }
    }
}
