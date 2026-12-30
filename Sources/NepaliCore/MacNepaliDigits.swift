import Foundation

/// "Nepali digits (१२३)" on the Mac: a saved value for each Nepali mode, shared by the typing
/// pad and the input method the way Windows shares its registry values. Neither app is sandboxed,
/// so both read and write the same preferences domain. nil means the person never picked it there.
public struct MacNepaliDigits: @unchecked Sendable {
    public static let domain = "app.neptype.shared"
    /// All Nepali keeps the key from when it was the only mode with the choice.
    static let keys: [TypingLanguage: String] = [.nepali: "NepaliDigitsMixed", .allNepali: "NepaliDigits"]
    private let defaults: UserDefaults
    /// Where this app kept the All Nepali choice before it was shared, read once so nobody loses it.
    private let legacy: (UserDefaults, String)?

    public init(_ defaults: UserDefaults, legacy: (UserDefaults, String)? = nil) {
        self.defaults = defaults
        self.legacy = legacy
    }

    /// The shared value, or nothing when the domain cannot be opened.
    public static func shared(legacyKey: String) -> MacNepaliDigits? {
        UserDefaults(suiteName: domain).map { MacNepaliDigits($0, legacy: (.standard, legacyKey)) }
    }

    /// The choice in `language`. English has none.
    public subscript(language: TypingLanguage) -> Bool? {
        get {
            guard let key = Self.keys[language] else { return nil }
            if let value = defaults.object(forKey: key) as? Bool { return value }
            guard language == .allNepali, let (old, oldKey) = legacy else { return nil }
            return old.object(forKey: oldKey) as? Bool
        }
        nonmutating set {
            guard let key = Self.keys[language] else { return }
            if let newValue { defaults.set(newValue, forKey: key) } else { defaults.removeObject(forKey: key) }
            if language == .allNepali, let (old, oldKey) = legacy { old.removeObject(forKey: oldKey) }
        }
    }

    /// Every choice made so far.
    public var saved: [TypingLanguage: Bool] {
        Self.keys.keys.reduce(into: [:]) { $0[$1] = self[$1] }
    }
}

/// "Space before ।" on the Mac, shared by the typing pad and the input method in the same
/// preferences domain. Off until the person turns it on.
public struct MacPurnabiramSpace: @unchecked Sendable {
    public static let key = "PurnabiramSpace"
    private let defaults: UserDefaults
    public init(_ defaults: UserDefaults) { self.defaults = defaults }
    public static func shared() -> MacPurnabiramSpace? { UserDefaults(suiteName: MacNepaliDigits.domain).map(MacPurnabiramSpace.init) }
    public var isOn: Bool {
        get { defaults.object(forKey: Self.key) as? Bool ?? false }
        nonmutating set { defaults.set(newValue, forKey: Self.key) }
    }
}
