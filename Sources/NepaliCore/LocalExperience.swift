import Foundation

/// Local, bounded product state. Nothing in this store is an analytics property.
public final class LocalExperience {
    public struct Draft: Codable {
        public var source: String
        public var mode: String
        public var choices: [Int:String]
    }
    private let defaults: UserDefaults
    private let draftURL: URL?
    private let key = "neptype.experience.v1."
    private let learned: LearnedChoices
    public init(defaults: UserDefaults = .standard, directory: URL? = nil, persistent: Bool = true) {
        self.defaults = defaults
        let root = directory ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent(Bundle.main.bundleIdentifier ?? "app.neptype.pad", isDirectory: true)
        draftURL = persistent ? root?.appendingPathComponent("draft-v1.json") : nil
        // Earlier versions kept one saved word for a spelling; the engine takes them over.
        learned = LearnedChoices(defaults: defaults, key: key + "learned", savedKey: key + "spellings")
    }
    /// The learned word that comes first for each Roman spelling.
    public var spellings: [String:String] { learned.preferences }
    /// Tells the engine that `value` was chosen for `roman` from `candidates` in `language`.
    public func remember(_ roman: String, value: String, candidates: [String], language: TypingLanguage = .nepali, now: Date = Date()) {
        guard candidates.contains(value) else { return }
        learned.pick(roman, value: value, language: language, now: now)
    }
    public func resetSpellings() { learned.reset() }
    public func loadDraft() -> Draft? {
        guard let url = draftURL, let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
              size <= 2_000_000, let data = try? Data(contentsOf: url),
              let draft = try? JSONDecoder().decode(Draft.self, from: data), draft.source.utf8.count <= 1_048_576,
              ["nepali", "allNepali", "english"].contains(draft.mode), draft.choices.count <= 2048 else { return nil }
        return draft
    }
    @discardableResult public func saveDraft(_ state: CompositionSnapshot) -> Bool {
        guard let url = draftURL else { return true }
        if state.source.isEmpty { return clearDraft() }
        guard state.source.utf8.count <= 1_048_576 else { return false }
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            let draft = Draft(source: state.source, mode: state.language.rawValue, choices: state.overrides)
            let data = try JSONEncoder().encode(draft)
            #if os(iOS)
            try data.write(to: url, options: [.atomic, .completeFileProtection])
            #else
            try data.write(to: url, options: .atomic)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
            #endif
            var protected = url
            var values = URLResourceValues(); values.isExcludedFromBackup = true
            try protected.setResourceValues(values)
            return true
        } catch { return false }
    }
    @discardableResult public func clearDraft() -> Bool {
        guard let url = draftURL, FileManager.default.fileExists(atPath: url.path) else { return true }
        do { try FileManager.default.removeItem(at: url); return true } catch { return false }
    }
    public func restore(into composer: inout Composer) -> Bool {
        composer.setPreferredSpellings(spellings)
        guard let draft = loadDraft() else { return false }
        composer.setLanguage(TypingLanguage(rawValue: draft.mode) ?? .nepali)
        composer.setSource(draft.source)
        for token in composer.engine.tokens(in: draft.source) where !token.isLiteral {
            if let choice = draft.choices[token.range.location] { composer.choose(choice, for: token) }
        }
        return true
    }
}
