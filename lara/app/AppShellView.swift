import SwiftUI

struct AppShellView: View {
    @EnvironmentObject private var app: AppEnvironment
    @State private var showingSettings = false

    var body: some View {
        TabView {
            NavigationStack {
                DashboardView(showingSettings: $showingSettings)
            }
            .tabItem { Label(L("Status"), systemImage: "gauge.with.dots.needle.67percent") }

            NavigationStack {
                FeatureCatalogView()
            }
            .tabItem { Label(L("Features"), systemImage: "square.grid.2x2") }

            SantanderView(startPath: "/")
                .tabItem { Label(L("Files"), systemImage: "folder") }

            AppLogsScreen()
                .tabItem { Label(L("Logs"), systemImage: "terminal") }
        }
        .environmentObject(app)
        .sheet(isPresented: $showingSettings) {
            NavigationStack {
                AppSettingsScreen()
            }
            .environmentObject(app)
        }
        .overlay {
            if app.showRespringOverlay {
                ProgressView(L("Respringing"))
                    .padding(32)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(.black.opacity(0.35))
                    .ignoresSafeArea()
            }
        }
    }
}
