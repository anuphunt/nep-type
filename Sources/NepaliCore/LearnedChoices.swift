import Foundation

/// The learned word choices of one keyboard or typing pad. The shared engine owns the
/// rule: this class only keeps the table text on the device and hands it to the engine
/// with the current time. Nothing here is sent anywhere.
public final class LearnedChoices {
    private let defaults: UserDefaults
    private let key: String
    private let legacyKeys: [String]
    private var table: String
    /// False when the stored table was saved by a newer NepType. It is then left as it
    /// is and nothing is learned.
    public private(set) var usable = true
    /// The learned word that comes first for a Roman spelling (lower case), for
    /// `InputSession.learned` and `Composer.setPreferredSpellings`.
    public private(set) var preferences: [String:String] = [:]

    /// `savedKey` and `pendingKey` name the maps an earlier version stored: spellings that
    /// came first, and a phone's spellings waiting for a second pick. They are handed to
    /// the engine once and removed after the new table is stored.
    public init(defaults: UserDefaults = .standard, key: String, savedKey: String? = nil, pendingKey: String? = nil, now: Date = Date()) {
        self.defaults = defaults
        self.key = key
        legacyKeys = [savedKey, pendingKey].compactMap { $0 }
        table = defaults.string(forKey: key) ?? ""
        let earlier = legacyKeys.filter { defaults.object(forKey: $0) != nil }
        // A new person has nothing stored: no engine call and nothing written.
        guard !table.isEmpty || !earlier.isEmpty else { return }
        var request: [String:Any] = [:]
        if !earlier.isEmpty {
            let map = { (key: String?) in key.flatMap { defaults.dictionary(forKey: $0) as? [String:String] } ?? [:] }
            request["import"] = ["saved": map(savedKey), "pending": map(pendingKey)]
        }
        if ask(request, now: now) { earlier.forEach(defaults.removeObject(forKey:)) }
    }

    private func ask(_ request: [String:Any], now: Date) -> Bool {
        var request = request
        request["op"] = "learned"
        request["table"] = table
        request["now"] = Int(now.timeIntervalSince1970)
        // A spelling whose saved word comes first learns nothing.
        request["myWords"] = MyWords.current
        guard let reply = RustEngine.query(request) as? [String:Any], let text = reply["table"] as? String else {
            usable = false
            preferences = [:]
            return false
        }
        preferences = reply["preferences"] as? [String:String] ?? [:]
        if text != table {
            table = text
            defaults.set(text, forKey: key)
        }
        return true
    }
    /// Whether a keyboard may report a pick or a use from the field it is typing in.
    public static func mayLearn(literal: Bool, secure: Bool) -> Bool { !literal && !secure }

    /// The person chose `value` from the suggestions for `roman` while typing in `language`.
    /// Never call this from a secure or literal field. A system keyboard passes
    /// `keyboard: true`: there a tap on the Roman word counts only against a learned word,
    /// so keeping one word as typed teaches nothing.
    public func pick(_ roman: String, value: String, language: TypingLanguage, keyboard: Bool = false, now: Date = Date()) {
        guard usable, language != .english else { return }
        if keyboard, value == roman, preferences[Self.spelling(roman)] == nil { return }
        _ = ask(["pick": ["roman": roman, "value": value, "mode": RustEngine.mode(language), "picked": true]], now: now)
    }
    /// The key a learned word is listed under: the letters of what was typed, without marks
    /// typed around them (`pani,`). A word with a capital after its first letter and at least
    /// one small letter (`guNa`) keeps those capitals; any other is lower case. The engine
    /// forms the same key for itself.
    static func spelling(_ roman: String) -> String {
        let word = roman.trimmingCharacters(in: CharacterSet.letters.inverted)
        guard word.dropFirst().contains(where: \.isUppercase), word.contains(where: \.isLowercase) else { return word.lowercased() }
        return word.prefix(1).lowercased() + word.dropFirst()
    }
    /// `value`, the first suggestion for `roman`, was written without a pick. Only a spelling
    /// with a learned word reaches the engine, which counts the use if that word was written,
    /// so ordinary typing costs no call and no write.
    public func use(_ roman: String, value: String, language: TypingLanguage, now: Date = Date()) {
        guard usable, language != .english, preferences[Self.spelling(roman)] != nil else { return }
        _ = ask(["pick": ["roman": roman, "value": value, "mode": RustEngine.mode(language), "picked": false]], now: now)
    }
    /// Forgets every learned word, including any left by an earlier version.
    public func reset() {
        ([key] + legacyKeys).forEach(defaults.removeObject(forKey:))
        table = ""
        preferences = [:]
        usable = true
    }
}
