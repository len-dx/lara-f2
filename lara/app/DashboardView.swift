import SwiftUI

struct DashboardView: View {
    @EnvironmentObject private var app: AppEnvironment
    @Binding var showingSettings: Bool
    @State private var showingLogsSheet = false

    init(showingSettings: Binding<Bool> = .constant(false)) {
        _showingSettings = showingSettings
    }

    private var systemMode: SystemInitMode {
        SystemInitMode(rawValue: app.settings.selectedMethod.lowercased()) ?? .hybrid
    }

    var body: some View {
        List {
            Section {
                LabeledContent(L("Device"), value: app.identity.machine)
                LabeledContent(L("Build"), value: app.identity.build)
                LabeledContent(L("Profile"), value: app.identity.profileID)
            } header: {
                HeaderLabel(text: L("Device & Profile"), icon: "iphone")
            }

            Section {
                HStack {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(L("Kernel R/W"))
                            .font(.headline)
                        Text(kernelStatus)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if case .running = app.kernel.stage {
                        ProgressView(value: app.kernel.progress)
                            .frame(width: 72)
                    }
                }
                if app.kernel.kernelBase != 0 {
                    LabeledContent(L("Kernel Base"), value: String(format: "0x%llx", app.kernel.kernelBase))
                    LabeledContent(L("Kernel Slide"), value: String(format: "0x%llx", app.kernel.kernelSlide))
                }
                if !app.kernel.status.isEmpty {
                    Text(app.kernel.status)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                HStack {
                    if case .running = app.kernel.stage {
                        Button(L("Cancel")) { app.kernel.cancel() }
                    } else {
                        Button(app.kernel.isReady ? L("Retry Exploit") : L("Run Exploit")) {
                            app.kernel.run()
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
            } header: {
                HeaderLabel(text: L("Stage 1 - Kernel"), icon: "cpu")
            }

            Section {
                Picker(L("System Initialization Mode"), selection: $app.settings.selectedMethod) {
                    ForEach(SystemInitMode.allCases, id: \.rawValue) { mode in
                        Text(L(mode.rawValue.capitalized)).tag(mode.rawValue)
                    }
                }
                .pickerStyle(.segmented)
                Button(L("Initialize System")) {
                    guard app.kernel.isReady else {
                        app.logs.log(L("Run the exploit before initializing the system"))
                        return
                    }
                    app.post.initializeSystem(mode: systemMode)
                }
                .buttonStyle(.borderedProminent)
                readinessRow(L("VFS"), state: app.post.vfsState)
                readinessRow(L("SBX"), state: app.post.sbxState)
            } header: {
                HeaderLabel(text: L("Stage 2 - System"), icon: "gearshape.2")
            }

            Section {
                let ready = app.catalog.visibleFeatures(
                    profileID: app.identity.profileID,
                    capabilities: app.post.capabilities,
                    verification: FeatureVerificationStore()
                ).count
                LabeledContent(L("Verified & Ready Features"), value: "\(ready)")
                if let error = app.kernel.error {
                    Label(error, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.red)
                }
                Button(L("Respring"), role: .destructive) { app.respring() }
                    .disabled(!app.kernel.isReady)
            } header: {
                HeaderLabel(text: L("Health & Actions"), icon: "heart.text.square")
            }

            if app.settings.logsdisplaymode == "content" {
                Section(header: HeaderLabel(text: L("Recent Logs"), icon: "terminal")) {
                    if app.logs.logs.isEmpty {
                        Text(L("No Logs"))
                            .foregroundStyle(.secondary)
                    } else {
                        Text(app.logs.logs.suffix(5).joined(separator: "\n"))
                            .font(.system(size: 12, design: .monospaced))
                            .textSelection(.enabled)
                        NavigationLink(L("View All Logs")) {
                            AppLogsScreen()
                        }
                    }
                }
            }
        }
        .navigationTitle(L("Status"))
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button {
                    showingSettings = true
                } label: {
                    Label(L("Settings"), systemImage: "gearshape")
                }
            }
            if app.settings.logsdisplaymode == "toolbar" {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        showingLogsSheet = true
                    } label: {
                        Label(L("Logs"), systemImage: "terminal")
                    }
                }
            }
        }
        .sheet(isPresented: $showingLogsSheet) {
            NavigationStack {
                AppLogsScreen()
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button(L("Done")) { showingLogsSheet = false }
                        }
                    }
            }
            .environmentObject(app)
        }
    }

    private var kernelStatus: String {
        switch app.kernel.stage {
        case .idle: return L("Not Started")
        case .running: return L("Running")
        case .ready: return L("Ready")
        case .failed(let reason): return reason
        }
    }

    @ViewBuilder
    private func readinessRow(_ title: String, state: StageState) -> some View {
        HStack {
            Text(title)
            Spacer()
            switch state {
            case .notStarted: Text(L("Not Started")).foregroundStyle(.secondary)
            case .running(let progress): ProgressView(value: progress).frame(width: 72)
            case .ready: Label(L("Ready"), systemImage: "checkmark.circle.fill").foregroundStyle(.green)
            case .failed(let error): Text(error).foregroundStyle(.red).lineLimit(2)
            }
        }
    }
}
