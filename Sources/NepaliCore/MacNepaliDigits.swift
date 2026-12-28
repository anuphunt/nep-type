import Foundation

/// "Nepali digits (१२३)" on the Mac: one saved value for the typing pad and the input method,
/// the way Windows keeps one registry value for both. Neither app is sandboxed, so both read
/// and write the same preferences domain. nil means the person never picked it.
public struct MacNepaliDigits: @unchecked Sendable {
    public static let domain = "app.neptype.shared"
    public static let key = "NepaliDigits"
    private let defaults: UserDefaults
    /// Where this app kept the choice before it was shared, read once so nobody loses it.
    private let legacy: (UserDefaults, String)?

    public init(_ defaults: UserDefaults, legacy: (UserDefaults, String)? = nil) {
        self.defaults = defaults
        self.legacy = legacy
    }

    /// The shared value, or nothing when the domain cannot be opened.
    public static func shared(legacyKey: String) -> MacNepaliDigits? {
        UserDefaults(suiteName: domain).map { MacNepaliDigits($0, legacy: (.standard, legacyKey)) }
    }

    public var saved: Bool? {
        get {
            if let value = defaults.object(forKey: Self.key) as? Bool { return value }
            guard let (old, key) = legacy else { return nil }
            return old.object(forKey: key) as? Bool
        }
        nonmutating set {
            if let newValue { defaults.set(newValue, forKey: Self.key) } else { defaults.removeObject(forKey: Self.key) }
            if let (old, key) = legacy { old.removeObject(forKey: key) }
        }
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
