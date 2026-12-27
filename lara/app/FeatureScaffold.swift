import SwiftUI

struct FeatureScaffold<Content: View>: View {
    @EnvironmentObject private var app: AppEnvironment
    let feature: FeatureDescriptor
    @ViewBuilder let content: () -> Content
    @State private var status: String?

    init(feature: FeatureDescriptor, @ViewBuilder content: @escaping () -> Content) {
        self.feature = feature
        self.content = content
    }

    private var missingRequirements: [PostExploitCapability] {
        feature.requirements.filter { !app.post.capabilities.contains($0) }
            .sorted { $0.rawValue < $1.rawValue }
    }

    var body: some View {
        Group {
            if !missingRequirements.isEmpty {
                List {
                    Section {
                        requirementBadges
                        VStack(alignment: .leading, spacing: 12) {
                            Text(L("Prerequisite required"))
                                .font(.headline)
                            Text(missingRequirements.map { L($0.rawValue.uppercased()) }.joined(separator: ", "))
                                .foregroundStyle(.secondary)
                            Button(prerequisiteActionTitle) { runPrerequisiteAction() }
                                .buttonStyle(.borderedProminent)
                        }
                        .padding(.vertical, 8)
                        statusMessage
                    } header: {
                        HeaderLabel(text: L(feature.title), icon: "square.stack.3d.up")
                    }
                }
            } else {
                VStack(spacing: 0) {
                    requirementBadges
                        .padding(.horizontal)
                        .padding(.vertical, 8)
                    statusMessage
                    content()
                }
            }
        }
        .navigationTitle(L(feature.title))
        .navigationBarTitleDisplayMode(.inline)
    }

    private var requirementBadges: some View {
                HStack {
                    ForEach(feature.requirements.sorted(by: { $0.rawValue < $1.rawValue }), id: \.self) { requirement in
                        Label(L(requirement.rawValue.uppercased()), systemImage: state(for: requirement).isReady ? "checkmark.circle.fill" : "circle")
                            .font(.caption)
                    }
                }
    }

    @ViewBuilder
    private var statusMessage: some View {
        if let status {
            Text(status)
                .font(.footnote)
                .foregroundStyle(status.hasPrefix("✓") ? .green : .secondary)
        }
    }

    private var prerequisiteActionTitle: String {
        if missingRequirements.contains(.vfs) && missingRequirements.contains(.sbx) {
            return L("Initialize System")
        }
        if missingRequirements.contains(.vfs) { return L("Initialize VFS") }
        if missingRequirements.contains(.sbx) { return L("Initialize SBX") }
        return L("Retry")
    }

    private func state(for capability: PostExploitCapability) -> StageState {
        switch capability {
        case .vfs: return app.post.vfsState
        case .sbx: return app.post.sbxState
        default: return app.post.isReady(capability) ? .ready : .notStarted
        }
    }

    private func runPrerequisiteAction() {
        guard app.kernel.isReady else {
            status = L("Run the exploit before initializing the system")
            return
        }
        if missingRequirements.contains(.vfs) && missingRequirements.contains(.sbx) {
            let mode = SystemInitMode(rawValue: app.settings.selectedMethod.lowercased()) ?? .hybrid
            app.post.initializeSystem(mode: mode) { status = $0 ? "✓ \(L("Ready"))" : L("Initialization failed") }
        } else if missingRequirements.contains(.vfs) {
            app.post.initializeVFS { status = $0 ? "✓ \(L("Ready"))" : L("Initialization failed") }
        } else if missingRequirements.contains(.sbx) {
            app.post.escapeSandbox { status = $0 ? "✓ \(L("Ready"))" : L("Initialization failed") }
        }
    }
}

private extension StageState {
    var isReady: Bool {
        if case .ready = self { return true }
        return false
    }
}
