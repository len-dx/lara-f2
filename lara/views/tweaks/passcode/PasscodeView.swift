//
//  PasscodeView.swift
//  lara
//
//  Created by ruter on 29.03.26.
//

import SwiftUI
import UIKit
import PhotosUI
import UniformTypeIdentifiers
import Compression
import Combine

private let passcodeThemeStorageRoot = URL(
    fileURLWithPath: "/var/mobile/.DO-NOT-DELETE-lara/PasscodeThemes",
    isDirectory: true
)

private let passcodeBackupDir = passcodeThemeStorageRoot
    .appendingPathComponent("Originals", isDirectory: true)

struct PasscodeKey: Identifiable {
    let id: String
    let digit: String
    let displayName: String
    
    var sourceFilename: String { "\(id).png" }
}

@MainActor
final class PasscodeThemeManager: ObservableObject {
    static let shared = PasscodeThemeManager()

    @Published var isApplying = false
    @Published var progress: Double = 0
    @Published var message = ""

    private let fm = FileManager.default

    func createDirectoriesIfNeeded() throws {
        try fm.createDirectory(
            at: passcodeBackupDir,
            withIntermediateDirectories: true,
            attributes: nil
        )
    }

    func backupIfNeeded(targetPath: String, post: PostExploitModel) async throws {
        try createDirectoriesIfNeeded()
        let backupURL = backupURLFor(targetPath: targetPath)
        if !fm.fileExists(atPath: backupURL.path) {
            guard let data = await post.readFileAsync(path: targetPath, maxSize: 16 * 1024 * 1024) else {
                throw NSError(domain: "PasscodeTheme", code: 4, userInfo: [NSLocalizedDescriptionKey: L("Failed to read original passcode image")])
            }
            try data.write(to: backupURL, options: .atomic)
        }
    }

    func restoreBackup(targetPath: String, post: PostExploitModel) async throws {
        let backupURL = backupURLFor(targetPath: targetPath)
        guard fm.fileExists(atPath: backupURL.path) else { return }
        let data = try Data(contentsOf: backupURL)
        
        let overwrite = await post.overwriteFileAsync(target: targetPath, data: data)
        
        if !overwrite.ok {
            throw NSError(domain: "PasscodeTheme", code: 1, userInfo: [ NSLocalizedDescriptionKey: overwrite.message ]
            )
        }
    }
    
    func restoreAll(basePath: String, post: PostExploitModel, logmsg: ((String) -> Void)? = nil) async throws {
        guard await post.listDirectoryAsync(path: basePath) != nil else {
            throw NSError(domain: "PasscodeTheme", code: 3, userInfo: [NSLocalizedDescriptionKey: "Failed to enumerate cache"])
        }
        var allTargets: [String] = []
        await collectTargets(path: basePath, post: post, depth: 0, into: &allTargets)

        for path in allTargets {
            do {
                try await restoreBackup(targetPath: path, post: post)
                logmsg?("restored \(path)")
            } catch {
                logmsg?("failed to restore \(path): \(error.localizedDescription)")
            }
        }
    }

    private func collectTargets(path: String, post: PostExploitModel, depth: Int, into targets: inout [String]) async {
        guard depth < 8, targets.count < 4096,
              let entries = await post.listDirectoryAsync(path: path) else { return }
        for entry in entries.prefix(1024) {
            let target = path == "/" ? "/\(entry.name)" : "\(path)/\(entry.name)"
            if entry.isDirectory {
                await collectTargets(path: target, post: post, depth: depth + 1, into: &targets)
            } else {
                let lower = entry.name.lowercased()
                guard lower.hasSuffix(".png") else { continue }
                if (0...9).contains(where: { lower.contains("other-2-\($0)--dark") || lower.contains("-\($0)-") || lower.contains("_\($0)_") || lower.contains("_\($0)@") }) {
                    targets.append(target)
                }
            }
        }
    }

    func applyImage(data: Data, to targetPath: String, post: PostExploitModel) async throws {
        try await backupIfNeeded(targetPath: targetPath, post: post)
        let overwrite = await post.overwriteFileAsync(target: targetPath, data: data)

        if !overwrite.ok { throw NSError(domain: "PasscodeTheme", code: 2, userInfo: [NSLocalizedDescriptionKey: overwrite.message]) }
    }

    private func backupURLFor(targetPath: String) -> URL {
        let sanitized = targetPath
            .replacingOccurrences(of: "/", with: "_")
        return passcodeBackupDir
            .appendingPathComponent(sanitized)
    }
}

@MainActor
struct PasscodeView: View {
    @EnvironmentObject private var app: AppEnvironment
    
    @State private var selectedKeys: [String: Data] = [:]
    @State private var showImagePicker: String?
    @State private var showFilePicker = false
    @State private var processing = false
    @State private var statusMessage: String = ""
    
    @ObservedObject private var themeManager = IconThemeManager.shared
    @ObservedObject private var passcodeThemeManager = PasscodeThemeManager.shared
    
    let initialImportURL: URL?
    
    init(mgr: AnyObject, initialImportURL: URL? = nil) {
        self.initialImportURL = initialImportURL
    }
    
    let telephonyOptions = [
        "TelephonyUI-15",
        "TelephonyUI-14",
        "TelephonyUI-13",
        "TelephonyUI-12",
        "TelephonyUI-11",
        "TelephonyUI-10",
        "TelephonyUI-9",
        "TelephonyUI-8"
    ]
    
    let passcodeKeys: [PasscodeKey] = [
        PasscodeKey(id: "0", digit: "0", displayName: "0"),
        PasscodeKey(id: "1", digit: "1", displayName: "1"),
        PasscodeKey(id: "2", digit: "2", displayName: "2"),
        PasscodeKey(id: "3", digit: "3", displayName: "3"),
        PasscodeKey(id: "4", digit: "4", displayName: "4"),
        PasscodeKey(id: "5", digit: "5", displayName: "5"),
        PasscodeKey(id: "6", digit: "6", displayName: "6"),
        PasscodeKey(id: "7", digit: "7", displayName: "7"),
        PasscodeKey(id: "8", digit: "8", displayName: "8"),
        PasscodeKey(id: "9", digit: "9", displayName: "9"),
    ]

    private var passcodeKeyMap: [String: PasscodeKey] { Dictionary(uniqueKeysWithValues: passcodeKeys.map { ($0.id, $0) }) }

    private let passcodeKeyLayout: [String?] = [
        "1", "2", "3",
        "4", "5", "6",
        "7", "8", "9",
        nil, "0", nil
    ]
    
    var body: some View {
        FeatureScaffold(feature: .init(id: "tweak.passcode_theme", title: "Passcode Theme", category: "tweaks", requirements: [.vfs], screen: .passcodeTheme)) {
        NavigationStack {
            Form {
                Section(header: Text("Import Theme")) {
                    NavigationLink("Explore") {
                        PasscodeExploreView { url in
                            importPassthmFile(url: url)
                        }
                    }
                    Button { showFilePicker = true } label: {
                        Label("Import .passthm / .zip File", systemImage: "square.and.arrow.down")
                    }
                }
                Section {
                    if passcodeThemeManager.isApplying {
                        VStack(spacing: 10) {
                            ProgressView(value: passcodeThemeManager.progress, total: 1.0)
                            Text(L(passcodeThemeManager.message))
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 4)
                    }
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 0), GridItem(.flexible(), spacing: 0), GridItem(.flexible(), spacing: 0)], spacing: 0) {
                        ForEach(Array(passcodeKeyLayout.enumerated()), id: \.offset) { _, keyId in
                            if let keyId,
                               let key = passcodeKeyMap[keyId] {

                                PasscodeKeyButton(key: key, imageData: selectedKeys[key.id], onSelect: { showImagePicker = key.id })
                            } else {
                                Color.clear
                                    .aspectRatio(1, contentMode: .fit)
                                    .frame(maxWidth: .infinity)
                            }
                        }
                    }
                }
                
                Section(header: Text("Apply")) {
                    Button("Apply Passcode Theme") {
                        applyTheme()
                    }
                    .disabled(selectedKeys.isEmpty || processing || passcodeThemeManager.isApplying)
                    if !statusMessage.isEmpty {
                        Text(L(statusMessage))
                            .foregroundColor(statusMessage.contains("Error") ? .red : .green)
                            .font(.footnote)
                    }
                }
                
                Section(header: Text("Danger Zone")) {
                    Button("Clear All Keys", role: .destructive) {
                        selectedKeys.removeAll()
                    }
                    Button("Restore Original Icons", role: .destructive) { restoreTheme() }
                    .disabled(processing || passcodeThemeManager.isApplying)
                }
            }
            .headerProminence(.increased)
            .navigationTitle("Passcode Theme")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(item: $showImagePicker) { keyId in
                ImagePicker(imageData: $selectedKeys[keyId])
            }
            .fileImporter(
                isPresented: $showFilePicker,
                allowedContentTypes: [UTType(filenameExtension: "passthm") ?? .zip, .zip],
                allowsMultipleSelection: false
            ) { result in
                handleFileImport(result)
            }
        }
        }
        .task {
            if let url = initialImportURL {
                importPassthmFile(url: url)
            }
        }
    }
    
    func handleFileImport(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            importPassthmFile(url: url)
        case .failure(let error):
            statusMessage = LF("Error: %@", error.localizedDescription)
        }
    }
    
    func importPassthmFile(url: URL) {
        processing = true
        statusMessage = "Importing theme..."
        
        DispatchQueue.global(qos: .userInitiated).async {
            let accessing = url.startAccessingSecurityScopedResource()
            defer {
                if accessing {
                    url.stopAccessingSecurityScopedResource()
                }
            }
            
            do {
                let data = try Data(contentsOf: url)
                let tempDir =
                    FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
                try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
                defer {
                    try? FileManager.default.removeItem(at: tempDir)
                }
                
                let zipPath = tempDir.appendingPathComponent("theme.zip")
                try data.write(to: zipPath)
                try themeManager.unzipFile(at: zipPath, to: tempDir)
                
                let extractedKeys = try findAndExtractImages(from: tempDir)
                
                DispatchQueue.main.async {
                    for (keyId, imageData) in extractedKeys {
                        selectedKeys[keyId] = imageData
                    }
                    processing = false
                    statusMessage = LF("Imported %d key(s)", extractedKeys.count)
                }
            } catch {
                DispatchQueue.main.async {
                    processing = false
                    statusMessage = LF("Error: %@", error.localizedDescription)
                }
            }
        }
    }
    
    struct ZipEntry {
        let compressionMethod: UInt16
        let compressedSize: Int
        let uncompressedSize: Int
        let nameLength: Int
        let extraLength: Int
    }

    func readLocalFileEntry(
        data: Data,
        offset: Int
    ) -> ZipEntry? {
        guard offset + 30 <= data.count else { return nil }
        let compressionMethod = data.subdata(in: offset + 8..<offset + 10).withUnsafeBytes { $0.load(as: UInt16.self) }
        let compressedSize = Int(data.subdata(in: offset + 18..<offset + 22).withUnsafeBytes { $0.load(as: UInt32.self) })
        let uncompressedSize = Int(data.subdata(in: offset + 22..<offset + 26).withUnsafeBytes { $0.load(as: UInt32.self) })
        let nameLength = Int(data.subdata(in: offset + 26..<offset + 28).withUnsafeBytes { $0.load(as: UInt16.self) })
        let extraLength = Int(data.subdata(in: offset + 28..<offset + 30).withUnsafeBytes { $0.load(as: UInt16.self) })

        return ZipEntry(
            compressionMethod: compressionMethod,
            compressedSize: compressedSize,
            uncompressedSize: uncompressedSize,
            nameLength: nameLength,
            extraLength: extraLength
        )
    }
    
    func decompress(
        deflate data: Data,
        originalSize: Int
    ) -> Data? {
        guard originalSize > 0 else { return Data() }
        let destinationBuffer = UnsafeMutablePointer<UInt8>
            .allocate(capacity: originalSize)
        defer { destinationBuffer.deallocate() }
        
        let result = data.withUnsafeBytes { (sourceBuffer: UnsafeRawBufferPointer) -> Int in
            guard let baseAddress = sourceBuffer.baseAddress else { return 0 }
            return compression_decode_buffer(
                destinationBuffer,
                originalSize,
                baseAddress.assumingMemoryBound(to: UInt8.self),
                data.count,
                nil,
                COMPRESSION_ZLIB
            )
        }
        
        return result == originalSize ? Data(bytes: destinationBuffer, count: originalSize) : nil
    }
    
    func findAndExtractImages(from directory: URL) throws -> [String: Data] {
        var result: [String: Data] = [:]
        let fileManager = FileManager.default
        
        guard let enumerator = fileManager.enumerator(at: directory, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles]) else { return result }
        
        for case let fileURL as URL in enumerator {
            let ext = fileURL.pathExtension.lowercased()
            guard ext == "png" || ext == "jpg" || ext == "jpeg" else { continue }
            
            let filename = fileURL.lastPathComponent.lowercased()
            let fullPath = fileURL.path.lowercased()
            
            if let keyId =
                matchFilenameToKey(filename) ??
                matchFilenameToKey(fullPath) {
                if let imageData = try? Data(contentsOf: fileURL) {
                    result[keyId] = imageData
                }
            }
        }
        
        return result
    }
    
    func matchFilenameToKey(_ filename: String) -> String? {
        let lowercased = filename.lowercased()
        
        for i in 0...9 {
            if lowercased.contains("other-2-\(i)--dark") ||
                lowercased.contains("-\(i)-") ||
                lowercased.contains("-\(i)@") ||
                lowercased.contains("_\(i)_") ||
                lowercased.contains("_\(i)@") ||
                lowercased.contains("/\(i).png") ||
                lowercased.contains("/\(i).jpg") ||
                lowercased.contains("/\(i).jpeg") {
                return String(i)
            }
        }
        
        return nil
    }
    
    func applyTheme() {
        guard app.post.isVFSReady else {
            statusMessage = "Error: SBX not ready"
            return
        }
        processing = true
        statusMessage = ""
        passcodeThemeManager.isApplying = true
        passcodeThemeManager.progress = 0
        passcodeThemeManager.message = "preparing passcode theme..."

        Task { @MainActor in
            let post = app.post
            guard let basePath = await resolveTelephonyBasePath() else {
                statusMessage = "Error: TelephonyUI cache not found"
                passcodeThemeManager.isApplying = false
                processing = false
                return
            }
            let targets = await Task.detached(priority: .userInitiated) {
                await PasscodeThemeManager.matchingPasscodeImages(basePath: basePath, post: post)
            }.value
            let total = max(Double(selectedKeys.count), 1.0)
            var successCount = 0
            var failCount = 0
            var errors: [String] = []

            for (index, item) in selectedKeys.enumerated() {
                let keyId = item.key
                let imageData = item.value
                let matched = targets[keyId] ?? []
                passcodeThemeManager.progress = Double(index) / total
                passcodeThemeManager.message = LF("applying %@", keyId)

                if matched.isEmpty {
                    failCount += 1
                    errors.append("no target found for \(keyId)")
                    continue
                }

                for path in matched {
                    do {
                        try await passcodeThemeManager.applyImage(data: imageData, to: path, post: post)
                        successCount += 1
                        app.logs.log("applied \(keyId) -> \(path)")
                    } catch {
                        failCount += 1
                        errors.append("\(path): \(error.localizedDescription)")
                        app.logs.log("failed \(path): \(error.localizedDescription)")
                    }
                }
            }

            passcodeThemeManager.progress = 1.0

            if failCount == 0 {
                passcodeThemeManager.message = "Done"
                statusMessage = LF("applied %d file(s)", successCount)
            } else {
                passcodeThemeManager.message = L("Completed with errors")
                statusMessage = LF("applied %d, failed %d", successCount, failCount) + "\n\n" + errors.joined(separator: "\n")
            }
            passcodeThemeManager.isApplying = false
            processing = false
        }
    }

    func resolveTelephonyBasePath() async -> String? {
        guard let cacheEntries = await app.post.listDirectoryAsync(path: "/var/mobile/Library/Caches") else { return nil }
        for version in telephonyOptions {
            let path = "/var/mobile/Library/Caches/\(version)"

            if cacheEntries.contains(where: { $0.name == version && $0.isDirectory }) {
                app.logs.log("TelephonyUI cache: \(path)")
                return path
            }
        }
        
        return nil
    }

    func sbxdirExists(path: String) async -> Bool {
        await app.post.listDirectoryAsync(path: path) != nil
    }

    nonisolated static func matchingPasscodeImages(basePath: String, post: PostExploitModel) async -> [String: [String]] {
        var matches: [String: [String]] = [:]
        var visited = Set<String>()
        var inspected = 0
        func walk(_ path: String, depth: Int) async {
            guard depth < 8, inspected < 4096, visited.insert(path).inserted else { return }
            let entries = await post.listDirectoryAsync(path: path)
            guard let entries else { return }
            for entry in entries.prefix(1024) {
                inspected += 1
                let fullPath = path == "/" ? "/\(entry.name)" : "\(path)/\(entry.name)"
                if entry.isDirectory {
                    await walk(fullPath, depth: depth + 1)
                    continue
                }
                let lower = entry.name.lowercased()
                guard lower.hasSuffix(".png") else { continue }
                for digit in 0...9 where lower.contains("other-2-\(digit)--dark") || lower.contains("-\(digit)-") || lower.contains("_\(digit)_") || lower.contains("_\(digit)@") {
                    matches[String(digit), default: []].append(fullPath)
                }
            }
        }
        await walk(basePath, depth: 0)
        return matches
    }
    
    func restoreTheme() {
        guard app.post.isVFSReady else {
            statusMessage = "Error: SBX not ready"
            return
        }
        processing = true
        statusMessage = ""

        Task { @MainActor in
            guard let basePath = await resolveTelephonyBasePath() else {
                processing = false
                statusMessage = "Error: TelephonyUI cache not found"
                return
            }

            do {
                try await passcodeThemeManager.restoreAll(basePath: basePath, post: app.post) { msg in
                    app.logs.log(msg)
                }
                processing = false
                statusMessage = "Originals restored"
            } catch {
                processing = false
                statusMessage = LF("Error: %@", error.localizedDescription)
            }
        }
    }
}

struct PasscodeKeyButton: View {
    let key: PasscodeKey
    let imageData: Data?
    let onSelect: () -> Void
    
    var body: some View {
        Button(action: onSelect) {
            GeometryReader { geo in
                ZStack {
                    if let data = imageData,
                       let uiImage = UIImage(data: data) {
                        Image(uiImage: uiImage)
                            .resizable()
                            .scaledToFill()
                            .frame(
                                width: geo.size.width,
                                height: geo.size.width
                            )
                            .clipped()
                    } else {
                        Rectangle()
                            .fill(Color.gray.opacity(0.2))
                    }
                }
                .frame(
                    width: geo.size.width,
                    height: geo.size.width
                )
            }
            .aspectRatio(1, contentMode: .fit)
        }
        .buttonStyle(.plain)
    }
}

extension String: @retroactive Identifiable {
    public var id: String { self }
}

struct ImagePicker: UIViewControllerRepresentable {
    @Binding var imageData: Data?
    @Environment(\.dismiss) var dismiss

    func makeUIViewController(
        context: Context
    ) -> PHPickerViewController {
        var config = PHPickerConfiguration()
        config.filter = .images
        config.selectionLimit = 1
        
        let picker = PHPickerViewController(
            configuration: config
        )
        
        picker.delegate = context.coordinator
        return picker
    }
    
    func updateUIViewController(
        _ uiViewController: PHPickerViewController,
        context: Context
    ) {}
    
    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }
    
    class Coordinator: NSObject, PHPickerViewControllerDelegate {
        let parent: ImagePicker
        init(_ parent: ImagePicker) {
            self.parent = parent
        }
        
        func picker(
            _ picker: PHPickerViewController,
            didFinishPicking results: [PHPickerResult]
        ) {
            parent.dismiss()
            guard let result = results.first else { return }
            result.itemProvider.loadObject( ofClass: UIImage.self ) {
                [weak self] object, error in
                guard let image = object as? UIImage else { return }
                guard let self else { return }
                let resized = self.resizeImage(
                    image,
                    targetHeight: 202
                )
                if let pngData = resized.pngData() {
                    DispatchQueue.main.async {
                        self.parent.imageData = pngData
                    }
                }
            }
        }

        func resizeImage(
            _ image: UIImage,
            targetHeight: CGFloat
        ) -> UIImage {
            let scale = targetHeight / image.size.height
            let newWidth = image.size.width * scale
            let newSize = CGSize(
                width: newWidth,
                height: targetHeight
            )
            
            let renderer = UIGraphicsImageRenderer( size: newSize )
            return renderer.image { _ in
                image.draw(
                    in: CGRect(
                        origin: .zero,
                        size: newSize
                    )
                )
            }
        }
    }
}
