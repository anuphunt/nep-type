import Foundation

/// My words: the person's own Roman spellings and what NepType writes for them, kept in one
/// file on the device. The shared engine owns the format, the limits and the matching: this
/// class only stores the text it returns. Nothing here is sent anywhere.
public final class MyWords {
    public struct Entry: Equatable, Hashable, Sendable {
        public let roman: String
        public let word: String
        public init(roman: String, word: String) { self.roman = roman; self.word = word }
    }
    /// Why the list was not changed.
    public enum Problem: Equatable, Sendable {
        case spelling, long, full, notSaved
        /// The spelling has another saved word, given here.
        case exists(String)
        /// The list was saved by a newer NepType, so it is left as it is.
        case newer
    }

    /// The saved words of this process, for `InputSession`, `LearnedChoices` and `Transliterator`.
    /// Empty where nothing loads a list. Read on conversion threads, set on the main one.
    public internal(set) static var current: [String:String] {
        get { lock.withLock { words } }
        set { lock.withLock { words = newValue } }
    }
    private static let lock = NSLock()
    nonisolated(unsafe) private static var words: [String:String] = [:]
    /// How long a spelling waits for the app to open.
    static let waitingTime: TimeInterval = 600

    private let folder: URL?
    private var file: URL? { folder?.appendingPathComponent("my-words.json") }
    /// A spelling the keyboard hands to the app. The link that opens the app carries none.
    private var waitingFile: URL? { folder?.appendingPathComponent("my-words-waiting.json") }
    private var table = ""
    /// In alphabetical order of their spellings.
    public private(set) var entries: [Entry] = []
    /// Why the list cannot be used, as of the last `load`.
    public private(set) var problem: Problem?

    /// `folder` is made when the first word is saved. Without one nothing can be saved.
    public init(folder: URL?) { self.folder = folder }

    /// Reads the list again and makes it the one this process types with. True when it changed.
    @discardableResult public func load() -> Bool {
        dropOldWaiting()
        let before = Self.current
        if let text = stored() {
            use(ask(["table": text]))
        } else {
            forget(.notSaved)
        }
        return Self.current != before
    }

    /// Removes the entry `removing` and saves `word` for `roman`, as one change. The stored list
    /// is read again first, so a word saved elsewhere in the meantime is kept. Nil when it is saved.
    public func change(removing: String? = nil, saving entry: Entry? = nil, replacing: Bool = false) -> Problem? {
        guard let text = stored() else { forget(.notSaved); return .notSaved }
        var request: [String:Any] = ["table": text]
        if let removing { request["remove"] = removing }
        if let entry { request["set"] = ["roman": entry.roman, "value": entry.word, "replace": replacing] }
        guard let reply = ask(request) else { use(nil); return .newer }
        if let error = reply["error"] as? String {
            use(reply)
            switch error {
            case "spelling": return .spelling
            case "long": return .long
            case "full": return .full
            case "exists": return .exists(reply["present"] as? String ?? "")
            default: return .notSaved
            }
        }
        guard write(reply["table"] as! String, to: file) else { return .notSaved }
        use(reply)
        return nil
    }

    /// The entry a word comes from: `roman` as typed, or `written` as it stands in the text.
    /// Either may be empty.
    public func entry(typed roman: String, written: String, language: TypingLanguage) -> Entry? {
        guard !entries.isEmpty,
              let found = ask(["table": table, "mode": RustEngine.mode(language), "find": ["roman": roman, "written": written]])?["found"] as? [String:Any] else { return nil }
        return Self.entry(found)
    }

    /// Keeps `roman` for the app to open in its form.
    @discardableResult public func wait(for roman: String, now: Date = Date()) -> Bool {
        write(String(decoding: RustEngine.encode(["roman": roman, "at": now.timeIntervalSince1970]), as: UTF8.self), to: waitingFile)
    }
    /// The spelling waiting for the app, once. Older than ten minutes it is only removed.
    public func takeWaiting(now: Date = Date()) -> String? {
        guard let waitingFile, FileManager.default.fileExists(atPath: waitingFile.path) else { return nil }
        defer { try? FileManager.default.removeItem(at: waitingFile) }
        return waiting(now: now)
    }
    /// The app may never have opened, so an old spelling also goes when the list is read.
    func dropOldWaiting(now: Date = Date()) {
        guard let waitingFile, FileManager.default.fileExists(atPath: waitingFile.path), waiting(now: now) == nil else { return }
        try? FileManager.default.removeItem(at: waitingFile)
    }
    private func waiting(now: Date) -> String? {
        guard let waitingFile, let data = try? Data(contentsOf: waitingFile) else { return nil }
        guard let value = (try? JSONSerialization.jsonObject(with: data)) as? [String:Any],
              let roman = value["roman"] as? String, let at = value["at"] as? Double,
              (0...Self.waitingTime).contains(now.timeIntervalSince1970 - at) else { return nil }
        return roman
    }

    private func ask(_ request: [String:Any]) -> [String:Any]? {
        RustEngine.query(request.merging(["op": "myWords"]) { first, _ in first }) as? [String:Any]
    }
    private static func entry(_ value: [String:Any]) -> Entry { Entry(roman: value["roman"] as! String, word: value["word"] as! String) }
    private func use(_ reply: [String:Any]?) {
        guard let reply else { forget(.newer); return }
        problem = nil
        table = reply["table"] as! String
        entries = (reply["entries"] as! [[String:Any]]).map(Self.entry)
        Self.current = reply["words"] as! [String:String]
    }
    private func forget(_ problem: Problem) {
        self.problem = problem
        table = ""
        entries = []
        Self.current = [:]
    }

    /// The stored text; empty when nothing was saved yet, nil when it is there but cannot be read.
    private func stored() -> String? {
        guard let file else { return nil }
        do { return String(decoding: try Data(contentsOf: file), as: UTF8.self) } catch {
            let code = (error as NSError).code
            return (error as NSError).domain == NSCocoaErrorDomain && [CocoaError.fileReadNoSuchFile.rawValue, CocoaError.fileNoSuchFile.rawValue].contains(code) ? "" : nil
        }
    }
    /// Whole or not at all, and never in a backup: neither the folder nor the file.
    private func write(_ text: String, to file: URL?) -> Bool {
        guard var folder, var file else { return false }
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            #if !os(Linux)
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try folder.setResourceValues(values)
            #endif
            #if os(iOS)
            // The keyboard types with it any time after the first unlock.
            try Data(text.utf8).write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            #else
            try Data(text.utf8).write(to: file, options: .atomic)
            #endif
            #if !os(Linux)
            // An atomic write makes a new file without the mark. The folder's mark covers it meanwhile.
            try? file.setResourceValues(values)
            #endif
            return true
        } catch { return false }
    }
}
