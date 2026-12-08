import AppKit
import Sparkle

/// In-app updates through Sparkle. Release builds carry `SUFeedURL` and
/// `SUPublicEDKey` (added by scripts/package-mac.sh); development and test
/// builds have neither, so the updater never starts there.
final class AppUpdater: NSObject {
    private let controller: SPUStandardUpdaterController?

    init(enabled: Bool) {
        let info = Bundle.main.infoDictionary ?? [:]
        let configured = info["SUFeedURL"] is String && info["SUPublicEDKey"] is String
        controller = enabled && configured
            ? SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil)
            : nil
        super.init()
    }

    var isAvailable: Bool { controller != nil }

    /// A "Check for Updates…" item, or nil when this build cannot update itself.
    func makeMenuItem() -> NSMenuItem? {
        guard let controller else { return nil }
        let item = NSMenuItem(title: "Check for Updates…", action: #selector(SPUStandardUpdaterController.checkForUpdates(_:)), keyEquivalent: "")
        item.target = controller
        return item
    }
}
