import Foundation

/// "Voice typing" in Typing Settings: one value for the app and the input method, on when absent.
public struct VoiceSwitch: @unchecked Sendable {
    public static let domain = "app.neptype.shared", key = "VoiceTyping"
    private let defaults: UserDefaults
    public init(_ defaults: UserDefaults) { self.defaults = defaults }
    public static func shared() -> VoiceSwitch? { UserDefaults(suiteName: domain).map(VoiceSwitch.init) }
    public var isOn: Bool {
        get { defaults.object(forKey: Self.key) as? Bool ?? true }
        nonmutating set { defaults.set(newValue, forKey: Self.key) }
    }
}

/// The two choices in the input menu. What they do to the words is the engine's business.
public struct VoiceSettings: @unchecked Sendable {
    private let defaults: UserDefaults
    public init(_ defaults: UserDefaults) { self.defaults = defaults }
    public var englishWords: Bool {
        get { defaults.object(forKey: "voiceEnglishWords") as? Bool ?? true }
        nonmutating set { defaults.set(newValue, forKey: "voiceEnglishWords") }
    }
    public var numbersAsDigits: Bool {
        get { defaults.object(forKey: "voiceNumbersAsDigits") as? Bool ?? true }
        nonmutating set { defaults.set(newValue, forKey: "voiceNumbersAsDigits") }
    }
    /// The engine's flag bits; `nepaliDigits` is the typing setting as it applies in the mode,
    /// `purnabiramSpace` the "Space before ।" setting.
    public func flags(nepaliDigits: Bool, purnabiramSpace: Bool) -> UInt32 {
        (englishWords ? 1 : 0) | (numbersAsDigits ? 2 : 0) | (nepaliDigits ? 4 : 0) | (purnabiramSpace ? 8 : 0)
    }
}
