import AppKit
import Carbon
import ServiceManagement

/// "Open at Login": macOS starts NepType quietly in the menu bar after
/// sign-in. This keeps the daily update check (and the keyboard refresh that
/// follows an update) running for people who only use the system keyboard
/// and never open the typing pad. The user can turn it off from the NepType
/// menu, the menu-bar icon or System Settings › General › Login Items.
enum LoginItem {
    /// Only a real app bundle can register; `swift run` builds cannot.
    static var isSupported: Bool { Bundle.main.bundleURL.pathExtension == "app" }

    static var isEnabled: Bool { SMAppService.mainApp.status == .enabled }

    /// Registered, but the user switched it off in Login Items settings.
    static var needsApproval: Bool { SMAppService.mainApp.status == .requiresApproval }

    static func set(_ enabled: Bool) throws {
        if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
    }

    /// True when macOS opened the app as a login item rather than the user.
    /// Only valid while the launch event is being handled.
    static var launchedAtLogin: Bool {
        guard let event = NSAppleEventManager.shared().currentAppleEvent,
              event.eventID == AEEventID(kAEOpenApplication) else { return false }
        return event.paramDescriptor(forKeyword: AEKeyword(keyAEPropData))?.enumCodeValue == OSType(keyAELaunchedAsLogInItem)
    }
}
