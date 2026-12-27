import SwiftUI

private enum TokenClass: String, CaseIterable, Identifiable {
    case read = "com.apple.app-sandbox.read"
    case write = "com.apple.app-sandbox.write"
    case readWrite = "com.apple.app-sandbox.read-write"
    var id: String { rawValue }
    var label: String { switch self { case .read: return "read"; case .write: return "write"; case .readWrite: return "read-write" } }
}

struct ToolsView: View {
    @EnvironmentObject private var app: AppEnvironment
    @AppStorage("lara.sbx.issuedToken") private var token = ""
    @State private var issueClass: TokenClass = .readWrite
    @State private var issuePath = "/"
    @State private var status: String?
    @State private var uid = getuid()
    @State private var pid = getpid()

    var body: some View {
        List {
            Section(L("Process Info")) {
                LabeledContent("UID", value: "\(uid)")
                LabeledContent("PID", value: "\(pid)")
                Button("Refresh") { uid = getuid(); pid = getpid() }
            }
            Section {
                Button("Respring") { app.respring() }
            } header: {
                Text(L("Respring"))
            }
            Section(L("Pocket Poster")) {
                Button("Pocket Poster Helper") {
                    let result = app.post.pocketPosterHelper()
                    status = result.message
                    app.logs.log("(pocket-poster) \(result.message)")
                }.disabled(!app.post.isVFSReady)
                Text("Get the needed hashes for Pocket Poster without a PC.").font(.footnote).foregroundStyle(.secondary)
            }
            Section(L("Sandbox Token Tools")) {
                if token.isEmpty { Text("No Saved Token.").foregroundStyle(.secondary) }
                else { Text(token).lineLimit(1).truncationMode(.middle) }
                if !token.isEmpty {
                    Button("Copy") { UIPasteboard.general.string = token }
                }
                Picker("Class", selection: $issueClass) {
                    ForEach(TokenClass.allCases) { item in Text(L(item.label)).tag(item) }
                }.pickerStyle(.menu)
                TextField("Path", text: $issuePath).textInputAutocapitalization(.never).autocorrectionDisabled()
                Button("Issue Token") {
                    guard let issued = app.post.sbxIssueToken(extClass: issueClass.rawValue, path: issuePath) else {
                        status = "Operation failed. Check logs for details."
                        return
                    }
                    token = issued
                    status = L("Token issued.")
                }.disabled(!app.post.isSBXReady)
            }
        }
        .navigationTitle("Tools")
        .alert("Status", isPresented: Binding(get: { status != nil }, set: { if !$0 { status = nil } })) {
            Button("OK") { status = nil }
        } message: { Text(L(status ?? "")) }
    }
}
