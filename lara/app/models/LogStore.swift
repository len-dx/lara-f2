import Combine
import Foundation

@MainActor
final class LogStore: ObservableObject {
    @Published private(set) var logs: [String] = []
    private let logger: Logger
    private var cancellable: AnyCancellable?
    init(logger: Logger = globallogger) {
        self.logger = logger
        logs = logger.logs
        cancellable = logger.$logs.receive(on: DispatchQueue.main).sink { [weak self] in self?.logs = $0 }
    }
    func log(_ message: String) { logger.log(message) }
    func clear() { logger.clear() }
    func export() -> String { logs.joined(separator: "\n") }
}
