import SwiftUI
import UIKit

struct AppLogsScreen: View {
    @EnvironmentObject private var app: AppEnvironment
    @State private var query = ""

    private var filteredLogs: [String] {
        guard !query.isEmpty else { return app.logs.logs }
        return app.logs.logs.filter { $0.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        List {
            ForEach(Array(filteredLogs.enumerated()), id: \.offset) { _, line in
                VStack(alignment: .leading, spacing: 3) {
                    Text(sourceLabel(for: line))
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Text(line)
                        .font(.system(size: 13, design: .monospaced))
                        .textSelection(.enabled)
                }
                .padding(.vertical, 2)
            }
        }
        .overlay {
            if filteredLogs.isEmpty {
                Text(query.isEmpty ? L("No Logs") : L("No Matching Logs"))
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle(L("Logs"))
        .searchable(text: $query, prompt: L("Search Logs"))
        .toolbar {
            ToolbarItemGroup(placement: .navigationBarTrailing) {
                Button {
                    UIPasteboard.general.string = app.logs.export()
                } label: {
                    Label(L("Copy Logs"), systemImage: "doc.on.doc")
                }
                Button(role: .destructive) {
                    app.logs.clear()
                } label: {
                    Label(L("Clear Logs"), systemImage: "trash")
                }
                ShareLink(item: app.logs.export(), preview: SharePreview(L("lara logs"))) {
                    Image(systemName: "square.and.arrow.up")
                }
            }
        }
    }

    private func sourceLabel(for line: String) -> String {
        if line.localizedCaseInsensitiveContains("(ds)") || line.localizedCaseInsensitiveContains("kernel") {
            return L("Kernel")
        }
        if line.localizedCaseInsensitiveContains("vfs") || line.localizedCaseInsensitiveContains("sbx") {
            return L("Post-Exploit")
        }
        return L("App")
    }

}
