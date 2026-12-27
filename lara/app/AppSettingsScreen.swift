import SwiftUI
import UniformTypeIdentifiers

struct AppSettingsScreen: View {
    @EnvironmentObject private var app: AppEnvironment
    @Environment(\.dismiss) private var dismiss
    @State private var importing = false
    @State private var message: String?

    var body: some View {
        List {
            Section(header: HeaderLabel(text: L("About"), icon: "info.circle")) {
                LabeledContent(L("Version"), value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—")
                NavigationLink(L("Credits")) { CreditsView() }
            }

            Section(header: HeaderLabel(text: L("Exploit"), icon: "cpu")) {
                LabeledContent(L("Profile"), value: app.identity.profileID)
                LabeledContent(L("Target"), value: "\(app.identity.machine) · \(app.identity.build)")
                Label(app.kernel.isReady ? L("Kernel R/W Ready") : L("Kernel R/W Not Ready"),
                      systemImage: app.kernel.isReady ? "checkmark.circle.fill" : "exclamationmark.circle")
                    .foregroundStyle(app.kernel.isReady ? Color.green : Color.secondary)
            }

            Section(header: HeaderLabel(text: L("Kernelcache"), icon: "internaldrive")) {
                LabeledContent(L("Status"), value: app.settings.kernelcacheExists ? L("Imported") : L("Not Imported"))
                if let url = app.settings.kernelcacheURL {
                    Text(url.lastPathComponent).font(.caption).foregroundStyle(.secondary)
                }
                Button(L("Import Kernelcache")) { importing = true }
                Button(L("Clear Kernelcache"), role: .destructive) {
                    message = app.settings.clearKernelcache(profileID: app.identity.profileID)
                        ? L("Kernelcache cleared") : L("Unable to clear kernelcache")
                }
                .disabled(!app.settings.kernelcacheExists)
                Text(L("Kernelcache is stored for the active Terminus profile; no offset parsing is performed."))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Section(header: HeaderLabel(text: L("System"), icon: "gearshape.2")) {
                Picker(L("System Initialization Mode"), selection: $app.settings.selectedMethod) {
                    ForEach(SystemInitMode.allCases, id: \.rawValue) { mode in
                        Text(L(mode.rawValue.capitalized)).tag(mode.rawValue)
                    }
                }
                .pickerStyle(.segmented)
            }

            Section(header: HeaderLabel(text: L("Language"), icon: "globe")) {
                Picker(L("Language"), selection: $app.settings.appLanguage) {
                    ForEach(AppLanguage.allCases) { language in
                        Text(language.displayName).tag(language.rawValue)
                    }
                }
                .pickerStyle(.menu)
                .onChange(of: app.settings.appLanguage) { value in
                    AppLanguage.apply(value)
                }
            }

            Section(header: HeaderLabel(text: L("App"), icon: "gearshape")) {
                Toggle(L("Keep Alive"), isOn: $app.settings.keepAlive)
                    .onChange(of: app.settings.keepAlive) { enabled in
                        if enabled != kaenabled { toggleka() }
                    }
                Toggle(L("Disable Log Dividers"), isOn: $app.settings.loggerNoBS)
                Picker(L("Logs Display"), selection: $app.settings.logsdisplaymode) {
                    Text(L("In Tabs")).tag("tab")
                    Text(L("In Toolbar")).tag("toolbar")
                    Text(L("Directly in ContentView")).tag("content")
                }
                .pickerStyle(.menu)
            }

            Section(header: HeaderLabel(text: L("File Manager"), icon: "folder")) {
                Picker(L("Display Mode"), selection: $app.settings.selectedFMAppsDisplayMode) {
                    Text(L("UUID")).tag("UUID")
                    Text(L("Bundle ID")).tag("bundleID")
                    Text(L("App Name")).tag("appName")
                }
                .pickerStyle(.menu)
                Toggle(L("Recursive Search in File Manager"), isOn: $app.settings.fmRecursiveSearch)
                Toggle(L("Show File Manager in Tabs"), isOn: $app.settings.showFMInTabs)
            }

            if let message {
                Section { Text(message).font(.footnote) }
            }
        }
        .navigationTitle(L("Settings"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button(L("Done")) { dismiss() }
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.data], allowsMultipleSelection: false) { result in
            guard case .success(let urls) = result, let url = urls.first else { return }
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            message = app.settings.importKernelcache(from: url, profileID: app.identity.profileID)
                ? L("Kernelcache imported") : L("Unable to import kernelcache")
        }
        .onAppear { app.settings.refreshKernelcacheStatus(profileID: app.identity.profileID) }
    }
}
