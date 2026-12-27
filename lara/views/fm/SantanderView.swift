import Combine
import SwiftUI

struct SantanderView: View {
    let startpath: String
    @EnvironmentObject private var app: AppEnvironment
    init(startPath: String = "/") { startpath = startPath.isEmpty ? "/" : startPath }

    private var browser: FileBrowserModel { app.files }

    private var requirements: Set<PostExploitCapability> {
        switch app.settings.selectedMethod.lowercased() {
        case "vfs": return [.vfs, .namecache]
        case "sbx": return [.sbx]
        default: return [.vfs, .namecache, .sbx]
        }
    }

    var body: some View {
        FeatureScaffold(feature: .init(id: "files.namecache_manager", title: "Namecache File Manager", category: "files", requirements: requirements, screen: .processInfo)) {
            santanderroot(startpath: startpath, readsbx: app.settings.selectedMethod.lowercased() != "vfs", writevfs: app.settings.selectedMethod.lowercased() != "sbx")
        }
        .environmentObject(app)
    }
}

private struct santanderroot: View {
    let startpath: String
    let readsbx: Bool
    let writevfs: Bool
    @EnvironmentObject private var app: AppEnvironment
    @StateObject private var nav: santandernav
    init(startpath: String, readsbx: Bool, writevfs: Bool) {
        self.startpath = startpath
        self.readsbx = readsbx
        self.writevfs = writevfs
        _nav = StateObject(wrappedValue: santandernav(root: santanderitem(path: startpath, isdir: true)))
    }
    var body: some View {
        NavigationStack(path: $nav.stack) {
            santanderdirview(item: nav.root, readsbx: readsbx, writevfs: writevfs, browser: app.files, post: app.post)
                .environmentObject(nav)
                .navigationDestination(for: santanderitem.self) { item in
                    if item.isdir { santanderdirview(item: item, readsbx: readsbx, writevfs: writevfs, browser: app.files, post: app.post).environmentObject(nav) }
                    else { santanderfileview(item: item, readsbx: readsbx, writevfs: writevfs) }
                }
        }
    }
}

final class santandernav: ObservableObject {
    @Published var root: santanderitem
    @Published var stack: [santanderitem] = []
    init(root: santanderitem) { self.root = root }
    func go(_ item: santanderitem) { root = item; stack.removeAll() }
}

extension UIViewController {
    func topMostViewController() -> UIViewController {
        if let presented = presentedViewController { return presented.topMostViewController() }
        return self
    }
}
