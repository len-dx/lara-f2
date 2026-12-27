import Foundation

struct FeatureDescriptor: Identifiable {
    let id: String
    let title: String
    let category: String
    let requirements: Set<PostExploitCapability>
    let screen: FeatureScreen
}
enum FeatureScreen {
    case springBoardCustomizer, liquidGlass, passcodeTheme, cardOverwrite, appBypass, unblacklist, showHiddenIcons, mobileGestalt, fontOverwrite, systemColor, dirtyZero, varClean, customOverwrite, otaUpdates, screenTime, decrypt, sandboxTokens, pocketPoster, processInfo, kernelcache
}

final class FeatureCatalog {
    private let descriptors: [FeatureDescriptor] = [
        .init(id: "core.kernel", title: "Terminus Kernel R/W", category: "core", requirements: [], screen: .processInfo),
        .init(id: "core.vfs", title: "VFS Service", category: "core", requirements: [.vfs], screen: .processInfo),
        .init(id: "core.sbx", title: "Sandbox Escape", category: "core", requirements: [.sbx], screen: .sandboxTokens),
        .init(id: "core.system_init", title: "System Initialization", category: "core", requirements: [], screen: .processInfo),
        .init(id: "core.respring", title: "Respring", category: "core", requirements: [], screen: .processInfo),
        .init(id: "tool.process_info", title: "Process Info", category: "tools", requirements: [], screen: .processInfo),
        .init(id: "tool.sandbox_tokens", title: "Sandbox Token Tools", category: "tools", requirements: [.sbx, .sandboxTokens], screen: .sandboxTokens),
        .init(id: "tool.pocket_poster", title: "Pocket Poster Helper", category: "tools", requirements: [.vfs], screen: .pocketPoster),
        .init(id: "tool.kernelcache", title: "Kernelcache Management", category: "tools", requirements: [], screen: .kernelcache),
        .init(id: "files.namecache_manager", title: "Namecache File Manager", category: "files", requirements: [.vfs, .namecache], screen: .processInfo),
        .init(id: "files.apfs", title: "APFS Ownership and Mode", category: "files", requirements: [.vfs, .apfs], screen: .processInfo),
        .init(id: "files.decrypt", title: "App Decrypt", category: "files", requirements: [.vfs, .decrypt], screen: .decrypt),
        .init(id: "tweak.springboard_customizer", title: "SpringBoard Customizer", category: "tweaks", requirements: [.vfs], screen: .springBoardCustomizer),
        .init(id: "tweak.liquid_glass", title: "Liquid Glass", category: "tweaks", requirements: [.vfs], screen: .liquidGlass),
        .init(id: "tweak.passcode_theme", title: "Passcode Theme", category: "tweaks", requirements: [.vfs], screen: .passcodeTheme),
        .init(id: "tweak.card_overwrite", title: "Card Overwrite", category: "tweaks", requirements: [.vfs], screen: .cardOverwrite),
        .init(id: "tweak.app_bypass", title: "3 App Bypass", category: "tweaks", requirements: [.vfs], screen: .appBypass),
        .init(id: "tweak.unblacklist", title: "Unblacklist", category: "tweaks", requirements: [.vfs], screen: .unblacklist),
        .init(id: "tweak.show_hidden_icons", title: "Show Hidden Icons", category: "tweaks", requirements: [.vfs], screen: .showHiddenIcons),
        .init(id: "tweak.mobilegestalt", title: "MobileGestalt", category: "tweaks", requirements: [.vfs], screen: .mobileGestalt),
        .init(id: "tweak.font_overwrite", title: "Font Overwrite", category: "tweaks", requirements: [.vfs], screen: .fontOverwrite),
        .init(id: "tweak.systemcolor", title: "SystemColor Patcher", category: "tweaks", requirements: [.vfs], screen: .systemColor),
        .init(id: "tweak.dirtyzero", title: "dirtyZero", category: "tweaks", requirements: [.vfs], screen: .dirtyZero),
        .init(id: "tweak.varclean", title: "VarClean", category: "tweaks", requirements: [.vfs], screen: .varClean),
        .init(id: "tweak.custom_overwrite", title: "Custom Overwrite", category: "tweaks", requirements: [.vfs], screen: .customOverwrite),
        .init(id: "tweak.ota_updates", title: "OTA Updates", category: "tweaks", requirements: [.vfs, .launchdPlist], screen: .otaUpdates),
        .init(id: "tweak.screen_time", title: "Screen Time", category: "tweaks", requirements: [.vfs, .launchdPlist], screen: .screenTime),
    ]
    func visibleFeatures(profileID: String, capabilities: Set<PostExploitCapability>, verification: FeatureVerificationStore) -> [FeatureDescriptor] {
        guard !profileID.isEmpty else { return [] }
        return descriptors.filter { descriptor in
            verification.isVerified(featureID: descriptor.id, for: profileID) && descriptor.requirements.isSubset(of: capabilities)
        }
    }
}
import Foundation
import UIKit

struct DeviceIdentity {
    let machine: String
    let build: String
    var profileID: String { "\(machine.lowercased())-\(build)" }
    static var current: DeviceIdentity {
        let machine = String(cString: lara_profile_current_machine())
        let build = String(cString: lara_profile_current_build())
        return DeviceIdentity(machine: machine, build: build)
    }
}
