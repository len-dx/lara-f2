import SwiftUI

struct FeatureCatalogView: View {
    @EnvironmentObject private var app: AppEnvironment
    @State private var query = ""

    private var features: [FeatureDescriptor] {
        app.catalog.visibleFeatures(
            profileID: app.identity.profileID,
            capabilities: app.post.capabilities,
            verification: FeatureVerificationStore()
        ).filter { query.isEmpty || $0.title.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        List {
            if features.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "checkmark.shield")
                        .font(.largeTitle)
                    Text(L("No Verified Features"))
                        .font(.headline)
                    Text(L("Features appear after verification for this device profile and required capabilities are ready."))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, minHeight: 180)
            }
            ForEach(categoryOrder, id: \.self) { category in
                let entries = features.filter { $0.category == category }
                if !entries.isEmpty {
                    Section(L(category.capitalized)) {
                        ForEach(entries) { feature in
                            NavigationLink {
                                destination(for: feature)
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: icon(for: feature.screen))
                                        .frame(width: 28)
                                        .foregroundStyle(.tint)
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(L(feature.title))
                                        HStack {
                                            ForEach(feature.requirements.sorted(by: { $0.rawValue < $1.rawValue }), id: \.self) { capability in
                                                Text(L(capability.rawValue.uppercased()))
                                                    .font(.caption2.weight(.semibold))
                                                    .padding(.horizontal, 6)
                                                    .padding(.vertical, 3)
                                                    .background(.quaternary, in: Capsule())
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle(L("Features"))
        .searchable(text: $query, prompt: L("Search"))
    }

    @ViewBuilder
    private func destination(for feature: FeatureDescriptor) -> some View {
        FeatureScaffold(feature: feature) {
            Text(L("Unavailable"))
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, minHeight: 180)
        }
    }

    private let categoryOrder = ["core", "files", "tweaks", "tools"]

    private func icon(for screen: FeatureScreen) -> String {
        switch screen {
        case .decrypt: return "lock.open"
        case .sandboxTokens: return "key.horizontal"
        case .pocketPoster: return "rectangle.stack"
        case .kernelcache: return "internaldrive"
        case .processInfo: return "list.bullet.rectangle"
        default: return "slider.horizontal.3"
        }
    }
}
