import SwiftUI

struct DecryptApp: Identifiable {
    let id = UUID()
    let name: String
    let bundleID: String
    let bundlePath: String
    let executable: String
    let icon: UIImage?
    var isEncrypted: DecryptStatus = .unknown
}

enum DecryptStatus: Equatable { case encrypted, unencrypted, unknown }

struct DecryptView: View {
    @EnvironmentObject private var app: AppEnvironment
    @State private var query = ""
    @State private var apps: [DecryptApp] = []
    @State private var decryptingID: String?
    @State private var errorMessage: String?

    private let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].path
    private var filteredApps: [DecryptApp] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return q.isEmpty ? apps : apps.filter { $0.name.localizedCaseInsensitiveContains(q) || $0.bundleID.localizedCaseInsensitiveContains(q) }
    }

    var body: some View {
        FeatureScaffold(feature: .init(id: "files.decrypt", title: "App Decrypt", category: "files", requirements: [.vfs], screen: .decrypt)) {
            List {
                HStack {
                    TextField("Search", text: $query).textInputAutocapitalization(.never).autocorrectionDisabled()
                    Button(action: loadApps) { Image(systemName: "arrow.clockwise") }.disabled(decryptingID != nil)
                }
                if let errorMessage { Text(errorMessage).foregroundStyle(.red) }
                Section {
                    if filteredApps.isEmpty {
                        Text(L(query.isEmpty ? "Loading..." : "No matches.")).foregroundStyle(.secondary)
                    }
                    ForEach(filteredApps) { item in
                        AppRow(app: item, isdecrypting: decryptingID == item.bundleID) { decrypt(item) }
                    }
                } header: { HeaderLabel(text: "Installed Apps", icon: "app.badge") }
            }
        }
        .environmentObject(app)
        .onAppear(perform: loadApps)
    }

    private func loadApps() {
        guard app.post.isVFSReady else { apps = []; return }
        let root = "/private/var/containers/Bundle/Application"
        Task { @MainActor in
            let records = await Task.detached(priority: .userInitiated) { () -> [(name: String, bundleID: String, bundlePath: String, executable: String)] in
                var found: [(name: String, bundleID: String, bundlePath: String, executable: String)] = []
                for bundle in (try? FileManager.default.contentsOfDirectory(atPath: root)) ?? [] {
                    let bundlePath = root + "/" + bundle
                    for item in (try? FileManager.default.contentsOfDirectory(atPath: bundlePath)) ?? [] where item.hasSuffix(".app") {
                        let path = bundlePath + "/" + item
                        guard let info = NSDictionary(contentsOfFile: path + "/Info.plist"),
                              let executable = info["CFBundleExecutable"] as? String, !executable.isEmpty else { continue }
                        let name = (info["CFBundleDisplayName"] as? String) ?? (info["CFBundleName"] as? String) ?? (item as NSString).deletingPathExtension
                        found.append((name, info["CFBundleIdentifier"] as? String ?? "", path, executable))
                        break
                    }
                }
                return found.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
            }.value
            var loaded: [DecryptApp] = []
            for record in records {
                let status: DecryptStatus
                switch await app.post.isEncryptedAsync(bundlePath: record.bundlePath, executable: record.executable) {
                case 1?: status = .encrypted
                case 0?: status = .unencrypted
                default: status = .unknown
                }
                loaded.append(DecryptApp(name: record.name, bundleID: record.bundleID, bundlePath: record.bundlePath, executable: record.executable, icon: UIImage(named: "unknown"), isEncrypted: status))
            }
            apps = loaded
        }
    }

    private func decrypt(_ item: DecryptApp) {
        guard app.post.isVFSReady, decryptingID == nil else { return }
        decryptingID = item.bundleID
        errorMessage = nil
        Task { @MainActor in
            let bundlePath = item.bundlePath
            let executable = item.executable
            let outputDirectory = URL(fileURLWithPath: documentsPath).appendingPathComponent("Decrypted", isDirectory: true)
            let workDirectory = outputDirectory.appendingPathComponent(".tmp_" + UUID().uuidString, isDirectory: true)
            let bundleName = URL(fileURLWithPath: bundlePath).lastPathComponent
            let payloadApp = workDirectory.appendingPathComponent("Payload", isDirectory: true).appendingPathComponent(bundleName, isDirectory: true)
            let outputName = item.name.replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: ":", with: "_").replacingOccurrences(of: " ", with: "")
            let output = outputDirectory.appendingPathComponent(outputName + ".ipa")
            let setupError = await Task.detached(priority: .userInitiated) { () -> String? in
                do {
                    let fileManager = FileManager.default
                    try fileManager.createDirectory(at: payloadApp.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try fileManager.copyItem(atPath: bundlePath, toPath: payloadApp.path)
                    return nil
                } catch { return error.localizedDescription }
            }.value
            guard setupError == nil else {
                errorMessage = setupError
                decryptingID = nil
                return
            }

            let result = await app.post.decryptAppAsync(
                bundlePath: bundlePath,
                executable: executable,
                output: payloadApp.appendingPathComponent(executable).path
            )
            guard result.ok else {
                errorMessage = result.message
                try? FileManager.default.removeItem(at: workDirectory)
                decryptingID = nil
                return
            }

            let zipError = await Task.detached(priority: .userInitiated) { () -> String? in
                do {
                    let fileManager = FileManager.default
                    try fileManager.createDirectory(at: outputDirectory, withIntermediateDirectories: true)
                    try createZipArchive(fromDirectory: workDirectory, to: output)
                    try? fileManager.removeItem(at: workDirectory)
                    return nil
                } catch {
                    try? FileManager.default.removeItem(at: workDirectory)
                    return error.localizedDescription
                }
            }.value
            decryptingID = nil
            if let zipError {
                errorMessage = zipError
                app.logs.log("(decrypt) \(zipError)")
            } else {
                app.logs.log("(decrypt) \(result.message): \(output.path)")
                presentShareSheet(with: output)
            }
        }
    }
}

struct AppRow: View {
    let app: DecryptApp
    let isdecrypting: Bool
    let ondecrypt: () -> Void

    private var statusTitle: String {
        switch app.isEncrypted {
        case .encrypted: return "Encrypted"
        case .unencrypted: return "Unencrypted"
        case .unknown: return "Not eligible"
        }
    }

    var body: some View {
        HStack {
            Image(uiImage: app.icon ?? UIImage()).resizable().frame(width: 40, height: 40).clipShape(RoundedRectangle(cornerRadius: 9))
            VStack(alignment: .leading, spacing: 2) {
                Text(app.name).font(.headline)
                Text(app.bundleID).font(.caption).foregroundStyle(.secondary)
                Text(statusTitle).font(.caption2).foregroundStyle(app.isEncrypted == .encrypted ? .orange : .secondary)
            }
            Spacer()
            switch app.isEncrypted {
            case .encrypted:
                Button(action: ondecrypt) { if isdecrypting { ProgressView() } else { Text("Decrypt") } }.disabled(isdecrypting)
            case .unencrypted:
                Image(systemName: "checkmark.circle").foregroundStyle(.green)
            case .unknown:
                EmptyView()
            }
        }
    }
}
