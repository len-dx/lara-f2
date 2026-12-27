import Combine
import Foundation

@MainActor
final class KernelSessionModel: ObservableObject {
    @Published var stage: KernelStage = .idle
    @Published var progress: Double = 0
    @Published var status: String = ""
    @Published var kernelBase: UInt64 = 0
    @Published var kernelSlide: UInt64 = 0
    @Published var error: String?
    var onTeardown: (() -> Void)?
    var onTeardownComplete: (() -> Void)?
    private var active = true
    private var generation: UInt64 = 0
    private var shouldReinitializeOnForeground = false
    private var teardownInFlight = false
    private var pendingForegroundRun = false
    private let workQueue = DispatchQueue(label: "lara.kernel.session", qos: .userInitiated)
    var isReady: Bool { if case .ready = stage { return true }; return false }
    private var isRunning: Bool { if case .running = stage { return true }; return false }

    func run(completion: ((Bool) -> Void)? = nil) {
        guard active, !isRunning, !teardownInFlight else { completion?(false); return }
        stage = .running; progress = 0; status = "Starting exploit"; error = nil
        generation &+= 1
        let token = generation
        CFunctionCallbackRegistry.shared.installKernel(
            log: { message in globallogger.log("(ds) \(message)") },
            progress: { [weak self] value in self?.progress = value },
            status: { [weak self] value in self?.status = localizedStatus(value) }
        )
        ds_set_log_callback(kernelLogTrampoline)
        ds_set_progress_callback(kernelProgressTrampoline)
        ds_set_status_callback(kernelStatusTrampoline)
        workQueue.async { [weak self] in
            offsets_init()
            po_offsets_init_from_profile()
            let result = ds_run()
            let ready = result == 0 && ds_is_ready()
            let base = ds_get_kernel_base(), slide = ds_get_kernel_slide()
            DispatchQueue.main.async {
                guard let self, self.generation == token else { return }
                self.kernelBase = ready ? base : 0; self.kernelSlide = ready ? slide : 0
                self.progress = ready ? 1 : self.progress
                self.stage = ready ? .ready : .failed("Exploit failed (code \(result))")
                self.error = ready ? nil : "Exploit failed (code \(result))"
                self.status = ready ? "Kernel R/W ready" : (self.error ?? "Exploit failed")
                CFunctionCallbackRegistry.shared.clearKernelHandlers()
                completion?(ready)
            }
        }
    }
    func cancel() { ds_request_cancel() }
    func teardown() {
        guard !teardownInFlight else { return }
        teardownInFlight = true
        generation &+= 1
        let token = generation
        ds_request_cancel()
        onTeardown?() // Drain PostExploitModel work before ds_fini releases the kernel session.
        workQueue.async { [weak self] in
            ds_fini()
            DispatchQueue.main.async {
                guard let self, self.generation == token else { return }
                self.stage = .idle; self.progress = 0; self.status = ""
                self.kernelBase = 0; self.kernelSlide = 0; self.error = nil
                self.teardownInFlight = false
                CFunctionCallbackRegistry.shared.clearKernelHandlers()
                self.onTeardownComplete?()
                if self.pendingForegroundRun && self.active {
                    self.pendingForegroundRun = false
                    self.run()
                }
            }
        }
    }
    func handleBackground() {
        active = false
        shouldReinitializeOnForeground = isReady
        if stage != .idle { teardown() }
    }
    func handleForeground() {
        active = true
        guard shouldReinitializeOnForeground else { return }
        shouldReinitializeOnForeground = false
        if teardownInFlight { pendingForegroundRun = true } else { run() }
    }
}

enum KernelStage: Equatable { case idle, running, ready, failed(String) }
