import SwiftUI
import UniformTypeIdentifiers
import Darwin

var weonadebugbuild_pjbweouttahereexclamationmark = false
var gAutorunMode = false

@main
struct lara: App {
    @StateObject private var app = AppEnvironment()
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("keepAlive") private var keepAlive = false

    init() {
        #if DEBUG
        weonadebugbuild_pjbweouttahereexclamationmark = true
        #endif

        let fixMethod = class_getInstanceMethod(
            UIDocumentPickerViewController.self,
            #selector(UIDocumentPickerViewController.fix_init(forOpeningContentTypes:asCopy:))
        )!
        let origMethod = class_getInstanceMethod(
            UIDocumentPickerViewController.self,
            #selector(UIDocumentPickerViewController.init(forOpeningContentTypes:asCopy:))
        )!
        method_exchangeImplementations(origMethod, fixMethod)

        if keepAlive { toggleka() }
        if !CommandLine.arguments.contains("-lifetest")
            && !CommandLine.arguments.contains("-sysinit")
            && !CommandLine.arguments.contains("-sigtermtest") {
            globallogger.capture()
        }
    }

    var body: some Scene {
        WindowGroup {
            AppShellView()
                .environmentObject(app)
                .onAppear {
                    let isAutorun = CommandLine.arguments.contains("-autorun")
                    gAutorunMode = isAutorun
                    if isAutorun {
                        let documentsPath = FileManager.default
                            .urls(for: .documentDirectory, in: .userDomainMask)[0].path
                        let autorunLogPath = documentsPath + "/lara_autorun.log"
                        if let stdout = freopen(autorunLogPath, "w", stdout) {
                            setvbuf(stdout, nil, _IONBF, 0)
                        }
                        if let stderr = freopen(autorunLogPath, "a", stderr) {
                            setvbuf(stderr, nil, _IONBF, 0)
                        }
                        fflush(stdout)
                        fflush(stderr)
                    }
                }
                .onChange(of: scenePhase) { phase in
                    handleScenePhase(phase)
                }
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.willTerminateNotification)) { _ in
                    print("[lifecycle] willTerminate")
                    fflush(stdout)
                    app.kernel.teardown()
                }
        }
    }

    private func handleScenePhase(_ phase: ScenePhase) {
        switch phase {
        case .inactive:
            print("[lifecycle] scene inactive (state preserved)")
            fflush(stdout)
        case .background:
            print("[lifecycle] scene background")
            fflush(stdout)
            if !CommandLine.arguments.contains("-lifetest")
                && !CommandLine.arguments.contains("-sysinit")
                && !CommandLine.arguments.contains("-sigtermtest") {
                globallogger.stopcapture()
            }
            app.handleScenePhase(.background)
        case .active:
            print("[lifecycle] scene active")
            fflush(stdout)
            if !CommandLine.arguments.contains("-lifetest")
                && !CommandLine.arguments.contains("-sysinit")
                && !CommandLine.arguments.contains("-sigtermtest") {
                globallogger.capture()
            }
            app.handleScenePhase(.active)
        @unknown default:
            break
        }
    }
}

extension UIDocumentPickerViewController {
    @objc func fix_init(forOpeningContentTypes contentTypes: [UTType], asCopy: Bool) -> UIDocumentPickerViewController {
        fix_init(forOpeningContentTypes: contentTypes, asCopy: true)
    }
}

extension String: @retroactive Error {}
