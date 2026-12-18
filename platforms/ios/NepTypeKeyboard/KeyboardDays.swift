import Foundation

/// The days the keyboard was used, as UTC day numbers and nothing else.
///
/// The keyboard writes a day here on its first typed key and never sends anything. The app
/// sends the noted days as a usage count and removes them, unless the person turned that off.
/// What was typed, how much, at what time and in which app is never noted.
///
/// iOS lets a keyboard write to the storage it shares with its app only while the person
/// allows Full Access, so without it no day is noted and typing is the same.
final class KeyboardDays {
    private static let enabledKey = "neptype.keyboardDays.enabled"
    private static let waitingKey = "neptype.keyboardDays.waiting"
    private static let lastKey = "neptype.keyboardDays.last"
    /// Days kept until the app is next opened.
    static let limit = 60

    private let defaults: UserDefaults?
    private let now: () -> Date
    private var noted: Int?

    init(defaults: UserDefaults? = KeyboardDays.shared, now: @escaping () -> Date = Date.init) {
        self.defaults = defaults
        self.now = now
    }

    private static let shared: UserDefaults? = (Bundle.main.object(forInfoDictionaryKey: "NepTypeAppGroup") as? String)
        .flatMap { UserDefaults(suiteName: $0) }

    /// Called on every typed key, so all but the first each day cost one comparison.
    func note() {
        let today = Int(floor(now().timeIntervalSince1970 / 86_400))
        guard noted != today else { return }
        noted = today
        guard let defaults, defaults.object(forKey: Self.enabledKey) as? Bool ?? true,
              defaults.object(forKey: Self.lastKey) as? Int != today else { return }
        defaults.set(Array((waiting + [today]).suffix(Self.limit)), forKey: Self.waitingKey)
        defaults.set(today, forKey: Self.lastKey)
    }

    /// Noted days that have not been sent yet.
    var waiting: [Int] { defaults?.array(forKey: Self.waitingKey) as? [Int] ?? [] }

    func remove(_ days: [Int]) {
        defaults?.set(waiting.filter { !days.contains($0) }, forKey: Self.waitingKey)
    }

    /// Follows the app's usage switch. Off also deletes the days still waiting.
    func setEnabled(_ enabled: Bool) {
        defaults?.set(enabled, forKey: Self.enabledKey)
        if !enabled { defaults?.removeObject(forKey: Self.waitingKey) }
    }
}

/// A note that the keyboard has run, so the app can tell it is turned on.
///
/// iOS gives an app no way to ask whether its keyboard is on. A keyboard that runs is on,
/// so it leaves this flag in the storage it shares with the app, and the app takes it once.
/// Like the days above, it can be written only while the person allows Full Access.
struct KeyboardRan {
    private static let key = "neptype.keyboard.ran"
    private let defaults: UserDefaults?
    init(defaults: UserDefaults? = KeyboardRan.shared) { self.defaults = defaults }

    private static let shared: UserDefaults? = (Bundle.main.object(forInfoDictionaryKey: "NepTypeAppGroup") as? String)
        .flatMap { UserDefaults(suiteName: $0) }

    /// Called by the keyboard each time it appears.
    func note() { if defaults?.bool(forKey: Self.key) != true { defaults?.set(true, forKey: Self.key) } }
    /// Whether the keyboard ran since the last call; reading clears the note.
    func take() -> Bool {
        guard defaults?.bool(forKey: Self.key) == true else { return false }
        defaults?.removeObject(forKey: Self.key)
        return true
    }
}
