import Combine
import Foundation

@MainActor
final class FileBrowserModel: ObservableObject {
    @Published var path = "/"
    @Published var entries: [DirectoryEntry] = []
    @Published var selectedEntry: DirectoryEntry?
    @Published var lastError: String?
    private let post: PostExploitModel
    init(post: PostExploitModel) { self.post = post }
    func listDirectory(path: String? = nil) -> [DirectoryEntry]? {
        let target = path ?? self.path
        guard let result = post.listDirectory(path: target) else { lastError = L("VFS is not ready or directory listing failed"); return nil }
        self.path = target; entries = result; lastError = nil; return result
    }
    func readFile(path: String, maxSize: Int) -> Data? { post.readFile(path: path, maxSize: maxSize) }
    func writeFile(path: String, data: Data) -> OperationResult { post.writeFile(path: path, data: data) }
    func overwriteFile(target: String, source: String, fallbackVFS: Bool = true) -> OperationResult { post.overwriteFile(target: target, source: source, fallbackVFS: fallbackVFS) }
    func overwriteFile(target: String, data: Data, fallbackVFS: Bool = true) -> OperationResult { post.overwriteFile(target: target, data: data, fallbackVFS: fallbackVFS) }
    func zeroFile(path: String) -> Bool { post.zeroFile(path: path) }
    func zeroPage(path: String, offset: Int64) -> Bool { post.zeroPage(path: path, offset: offset) }
}
