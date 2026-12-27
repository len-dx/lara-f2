import Combine
import Foundation
import SwiftUI

@MainActor
final class SettingsStore: ObservableObject {
    @AppStorage("selectedMethod") var selectedMethod = "hybrid"
    @AppStorage("logsdisplaymode") var logsdisplaymode = "tab"
    @AppStorage("loggerNoBS") var loggerNoBS = false
    @AppStorage("keepAlive") var keepAlive = false
    @AppStorage("showFMInTabs") var showFMInTabs = true
    @AppStorage("selectedFMAppsDisplayMode") var selectedFMAppsDisplayMode = "appName"
    @AppStorage("fmRecursiveSearch") var fmRecursiveSearch = false
    @AppStorage("appLanguage") var appLanguage = AppLanguage.system.rawValue
    @Published private(set) var kernelcacheURL: URL?

    var kernelcacheExists: Bool { kernelcacheURL.map { FileManager.default.fileExists(atPath: $0.path) } ?? false }
    func refreshKernelcacheStatus(profileID: String) {
        let url = cacheDirectory.appendingPathComponent("kernelcache.\(profileID).im4p")
        kernelcacheURL = FileManager.default.fileExists(atPath: url.path) ? url : nil
    }
    func importKernelcache(from source: URL, profileID: String) -> Bool {
        let destination = cacheDirectory.appendingPathComponent("kernelcache.\(profileID).im4p")
        do {
            try FileManager.default.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
            if FileManager.default.fileExists(atPath: destination.path) { try FileManager.default.removeItem(at: destination) }
            try FileManager.default.copyItem(at: source, to: destination)
            kernelcacheURL = destination
            return true
        } catch { return false }
    }
    func clearKernelcache(profileID: String) -> Bool {
        let destination = cacheDirectory.appendingPathComponent("kernelcache.\(profileID).im4p")
        do { if FileManager.default.fileExists(atPath: destination.path) { try FileManager.default.removeItem(at: destination) }; kernelcacheURL = nil; return true }
        catch { return false }
    }
    private var cacheDirectory: URL { FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("Kernelcaches", isDirectory: true) }
}
