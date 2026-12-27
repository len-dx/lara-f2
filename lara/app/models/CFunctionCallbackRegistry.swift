import Foundation

typealias MainStringCallback = @MainActor @Sendable (String) -> Void
typealias MainProgressCallback = @MainActor @Sendable (Double) -> Void

/// C APIs keep only process-wide function pointers; this registry keeps app handlers weakly
/// tied to their models and hops every delivery back onto the main actor.
final class CFunctionCallbackRegistry: @unchecked Sendable {
    static let shared = CFunctionCallbackRegistry()
    private let lock = NSLock()
    private var kernelLog: MainStringCallback?
    private var kernelProgress: MainProgressCallback?
    private var kernelStatus: MainStringCallback?
    private var decryptLog: MainStringCallback?
    private var decryptProgress: MainProgressCallback?

    func installKernel(log: @escaping MainStringCallback,
                       progress: @escaping MainProgressCallback,
                       status: @escaping MainStringCallback) {
        lock.lock()
        kernelLog = log; kernelProgress = progress; kernelStatus = status
        lock.unlock()
    }
    func clearKernelHandlers() {
        lock.lock()
        kernelLog = nil; kernelProgress = nil; kernelStatus = nil
        lock.unlock()
    }
    func installDecrypt(log: @escaping MainStringCallback, progress: @escaping MainProgressCallback) {
        lock.lock()
        decryptLog = log; decryptProgress = progress
        lock.unlock()
    }
    func clearDecryptHandlers() {
        lock.lock()
        decryptLog = nil; decryptProgress = nil
        lock.unlock()
    }
    func emitKernelLog(_ value: String) { deliver(stringHandler: .kernelLog, value: value) }
    func emitKernelStatus(_ value: String) { deliver(stringHandler: .kernelStatus, value: value) }
    func emitKernelProgress(_ value: Double) { deliver(progressHandler: .kernelProgress, value: value) }
    func emitDecryptLog(_ value: String) { deliver(stringHandler: .decryptLog, value: value) }
    func emitDecryptProgress(_ value: Double) { deliver(progressHandler: .decryptProgress, value: value) }

    private enum StringHandler { case kernelLog, kernelStatus, decryptLog }
    private enum ProgressHandler { case kernelProgress, decryptProgress }
    private func deliver(stringHandler kind: StringHandler, value: String) {
        lock.lock()
        let handler: MainStringCallback?
        switch kind {
        case .kernelLog: handler = kernelLog
        case .kernelStatus: handler = kernelStatus
        case .decryptLog: handler = decryptLog
        }
        lock.unlock()
        guard let handler else { return }
        Task { @MainActor in handler(value) }
    }
    private func deliver(progressHandler kind: ProgressHandler, value: Double) {
        lock.lock()
        let handler: MainProgressCallback?
        switch kind {
        case .kernelProgress: handler = kernelProgress
        case .decryptProgress: handler = decryptProgress
        }
        lock.unlock()
        guard let handler else { return }
        Task { @MainActor in handler(value) }
    }
}

nonisolated func kernelLogTrampoline(_ message: UnsafePointer<CChar>?) {
    guard let message else { return }
    CFunctionCallbackRegistry.shared.emitKernelLog(String(cString: message))
}
nonisolated func kernelProgressTrampoline(_ progress: Double) {
    CFunctionCallbackRegistry.shared.emitKernelProgress(progress)
}
nonisolated func kernelStatusTrampoline(_ status: UnsafePointer<CChar>?) {
    guard let status else { return }
    CFunctionCallbackRegistry.shared.emitKernelStatus(String(cString: status))
}
nonisolated func decryptLogTrampoline(_ message: UnsafePointer<CChar>?) {
    guard let message else { return }
    CFunctionCallbackRegistry.shared.emitDecryptLog(String(cString: message))
}
nonisolated func decryptProgressTrampoline(_ progress: Double) {
    CFunctionCallbackRegistry.shared.emitDecryptProgress(progress)
}
