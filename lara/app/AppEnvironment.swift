import Combine
import SwiftUI

@MainActor
final class AppEnvironment: ObservableObject {
    let kernel: KernelSessionModel
    let post: PostExploitModel
    let files: FileBrowserModel
    let logs: LogStore
    @Published var settings: SettingsStore
    let catalog: FeatureCatalog
    let identity: DeviceIdentity
    @Published var showRespringOverlay = false
    private var isRespringPending = false

    init() {
        let post = PostExploitModel()
        self.post = post
        kernel = KernelSessionModel()
        files = FileBrowserModel(post: post)
        logs = LogStore()
        settings = SettingsStore()
        catalog = FeatureCatalog()
        identity = .current
        kernel.onTeardown = { [weak post] in post?.reset() }
        kernel.onTeardownComplete = { [weak self] in
            guard let self, self.isRespringPending else { return }
            self.showRespringOverlay = true
            self.isRespringPending = false
        }
    }
    func respring() {
        guard !showRespringOverlay, !isRespringPending else { return }
        isRespringPending = true
        logs.log("(respring) kernel and post-exploit state torn down")
        kernel.teardown()
    }
    func handleScenePhase(_ phase: ScenePhase) {
        switch phase {
        case .background: kernel.handleBackground()
        case .active: kernel.handleForeground(); showRespringOverlay = false
        case .inactive: break
        @unknown default: break
        }
    }
}
