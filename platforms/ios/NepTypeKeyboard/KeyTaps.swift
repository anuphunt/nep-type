import UIKit

/// The haptic feedback choice, shared by the app and the keyboard through their App Group.
///
/// iOS plays haptics from a keyboard only while the person allows Full Access, and only the
/// keyboard can see whether they do. So the keyboard leaves a note here and the app reads it.
/// Nothing about typing is ever stored here.
struct KeyTapSettings {
    /// `waiting`: the person was sent to Settings and the keyboard has not run since.
    enum Access { case off, waiting, on }

    private static let enabledKey = "neptype.keyTaps.enabled"
    private static let accessKey = "neptype.keyTaps.fullAccessSeen"
    private static let askedKey = "neptype.keyTaps.settingsOpened"

    private let defaults: UserDefaults?
    init(defaults: UserDefaults? = KeyTapSettings.shared) { self.defaults = defaults }

    private static let shared: UserDefaults? = (Bundle.main.object(forInfoDictionaryKey: "NepTypeAppGroup") as? String)
        .flatMap { UserDefaults(suiteName: $0) }

    /// On unless turned off, so taps start as soon as Full Access is allowed.
    var isEnabled: Bool {
        get { defaults?.object(forKey: Self.enabledKey) as? Bool ?? true }
        nonmutating set { defaults?.set(newValue, forKey: Self.enabledKey) }
    }
    var access: Access {
        if defaults?.bool(forKey: Self.accessKey) == true { return .on }
        return defaults?.bool(forKey: Self.askedKey) == true ? .waiting : .off
    }
    /// The app opened Settings to allow Full Access.
    func askedForAccess() {
        defaults?.set(false, forKey: Self.accessKey)
        defaults?.set(true, forKey: Self.askedKey)
    }
    /// The app opened Settings for something else. Full Access may be turned off there, so an
    /// earlier note no longer proves anything.
    func settingsOpened() { if access == .on { askedForAccess() } }
    /// Called by the keyboard, only while it has Full Access.
    func noteFullAccess() { if access != .on { defaults?.set(true, forKey: Self.accessKey) } }
}

/// A light tap for each key press. Silent without Full Access or with the switch off.
final class KeyTaps {
    private var generator: UIImpactFeedbackGenerator?
    private var active = false
    /// Test hosts count taps here; the simulator cannot play them.
    var testPlay: (() -> Void)?

    /// Called each time the keyboard appears; a key press then reads no settings.
    func refresh(fullAccess: Bool, settings: KeyTapSettings = KeyTapSettings()) {
        if fullAccess { settings.noteFullAccess() }
        active = fullAccess && settings.isEnabled
        generator = active ? UIImpactFeedbackGenerator(style: .light) : nil
        generator?.prepare()
    }
    func tap() {
        guard active else { return }
        if let testPlay { testPlay(); return }
        generator?.impactOccurred()
        generator?.prepare()
    }
}
