/// What the input method says about voice typing. Its interface is English only.
public enum VoiceWording {
    public static let beta = "Beta"
    public static let menuItem = "Voice typing (Beta, Option-V)"
    public static let menuDenied = "Allow microphone for voice typing (Beta)…"
    public static let menuEnglishWords = "Voice: English words in English"
    public static let menuNumbers = "Voice: numbers as digits"
    public static let keys = "⌥V Done · Esc Cancel"
    public static let listening = "Listening…"
    public static let writing = "Writing…"
    public static let asHeard = "Tab: as heard"

    public static let ready = "Voice typing (Beta) is ready. Press Option-V to start."
    public static let denied = "NepType can't use the microphone. Allow \"NepType Nepali\" in System Settings → Privacy & Security → Microphone."
    public static let nothingHeard = "Didn't hear anything"
    public static let off = "Voice typing off"
    public static let offAfterFiveMinutes = "Voice typing off after 5 minutes"
    public static let stopped = "Voice typing stopped"
    public static let couldNotFinish = "Voice typing couldn't finish"
    public static let stillStopping = "Voice typing is still stopping. Try again in a moment."
    public static let secure = "Voice typing is off while secure input is on"
    public static let noMicrophone = "No microphone found."
    public static let microphoneFailed = "Couldn't open the microphone. Check your Mac's sound settings, then try again."
    public static let reinstall = "Voice typing isn't available. Reinstall NepType."
    public static let keysNotApplied = "Some keys pressed during voice typing were not applied"
    public static let announceOn = "Voice typing on", announceOff = "Voice typing off"
}

/// Whether voice typing can be started, and what the menu says when it cannot.
public enum VoiceAvailability: Equatable, Sendable {
    case offered, notOnThisMac, needsSystem(String), reinstall, englishMode, switchedOff

    /// The disabled menu line; nil where voice typing is offered.
    public var menuLine: String? {
        switch self {
        case .offered: nil
        case .notOnThisMac: "Voice typing (Beta) isn't available on this Mac"
        case .needsSystem(let version): "Voice typing (Beta) needs macOS \(version) or later"
        case .reinstall: "Voice typing (Beta) isn't available. Reinstall NepType."
        case .englishMode: "Voice typing (Beta) works in the Nepali modes. For English, use macOS Dictation (a macOS feature)."
        case .switchedOff: "Voice typing (Beta) is off. Turn it on in NepType → Typing Settings."
        }
    }
}

/// What this build and this Mac allow, read once when the input method starts.
public struct VoiceInstallation: Sendable {
    /// The library is a real one, and voice typing is not turned off for this architecture.
    public var supported = true
    /// Oldest macOS for voice typing, such as "13.0", and the one in use.
    public var minimumSystem = "13.0", system = [13, 0]
    /// The model is in the bundle and the voice library took the path of its runtime library.
    public var filesPresent = true
    public init() {}

    public func availability(loadFailed: Bool, switchedOn: Bool, english: Bool) -> VoiceAvailability {
        let minimum = minimumSystem.split(separator: ".").map { Int($0) ?? 0 }
        if !supported { return .notOnThisMac }
        if system.lexicographicallyPrecedes(minimum) { return .needsSystem(minimumSystem) }
        if !filesPresent || loadFailed { return .reinstall }
        if english { return .englishMode }
        return switchedOn ? .offered : .switchedOff
    }
}
