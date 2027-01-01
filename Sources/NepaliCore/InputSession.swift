import Foundation

/// Swift transport and value semantics; Rust owns composition and context state.
/// Each change crosses to Rust once. Reads come from the cached reply, so they
/// are free to use in loops and while drawing.
public struct InputSession: Sendable {
    private var payload = Data("{}".utf8)
    public private(set) var roman = ""
    public private(set) var context: [String] = []
    public private(set) var selection = 0
    public private(set) var language = TypingLanguage.nepali
    public private(set) var candidates: [String] = []
    public private(set) var markedText = ""
    /// What the editor shows for the word: the Roman typed, with Nepali digits
    /// while a number typed on Nepali digit keys stays a number.
    public private(set) var composingText = ""
    /// Roman letters after the caret; zero unless a finished word was taken up again.
    public private(set) var tail = 0
    /// True while the word continues a Nepali word that was already in the text.
    public private(set) var continuesNepali = false
    /// True inside `code` opened in an earlier word, where everything stays as typed.
    public private(set) var inCode = false
    public init(engine: Transliterator = Transliterator()) { _ = engine }
    /// The learned word that comes first for a Roman spelling (`LearnedChoices.preferences`),
    /// for every session in this process. It goes to the engine with each change and is not
    /// part of a session's own state, so a copy kept from before a pick orders by the words
    /// learned since. Read on conversion threads, set on the main one.
    public static var learned: [String:String] {
        get { learnedLock.withLock { learnedWords } }
        set { learnedLock.withLock { learnedWords = newValue } }
    }
    /// "Space before ।": a no-break space before each purnabiram a keyboard writes. Like
    /// `learned`, it is one value for the process and goes to the engine with each change.
    public static var purnabiramSpace: Bool {
        get { Transliterator.purnabiramSpace }
        set { Transliterator.purnabiramSpace = newValue }
    }
    private static let learnedLock = NSLock()
    nonisolated(unsafe) private static var learnedWords: [String:String] = [:]
    /// Suggestions for the word as it is, by the words learned and saved now. Call after `learned`
    /// or `MyWords.current` changes.
    public mutating func refreshLearned() { cycle(0) }
    public var isComposing: Bool { !roman.isEmpty }
    public var romanBeforeCaret: String { String(roman.dropLast(tail)) }
    private mutating func change(_ action: [String:Any]) -> [String:Any] {
        let r=RustEngine.query(["op":"session","state":RustEngine.decode(payload),"learned":Self.learned,"myWords":MyWords.current,"purnabiramSpace":Self.purnabiramSpace,"actions":[action]]) as! [String:Any]
        let state=r["state"] as! [String:Any]
        payload=RustEngine.encode(state)
        roman=state["roman"] as! String
        context=state["context"] as! [String]
        selection=state["selection"] as! Int
        tail=state["tail"] as! Int
        continuesNepali=state["original"] is [Any]
        inCode=state["code_before_token"] as! Bool
        language=RustEngine.language(state["mode"] as! Int)
        candidates=r["candidates"] as! [String]
        markedText=r["markedText"] as! String
        composingText=r["composingText"] as! String
        return (r["trace"] as! [[String:Any]]).first!
    }
    /// `localizeDigit`: the key showed a Nepali digit, and `text` is its 0–9.
    public mutating func append(_ text: String, localizeDigit: Bool = false) -> Bool { change(["op":"append","text":text,"localizeDigit":localizeDigit])["accepted"] as! Bool }
    /// What the 0–9 keys type here: "0123456789" or "०१२३४५६७८९". `enabled` is the
    /// saved choice; nil lets the typing mode decide.
    public func digitKeys(before: String, clippedBefore: Bool, enabled: Bool?) -> String {
        RustEngine.query(["op":"digitKeys","state":RustEngine.decode(payload),"before":before,"clippedBefore":clippedBefore,"enabled":enabled.map { $0 as Any } ?? NSNull()]) as! String
    }
    /// Whether 0–9 types Nepali digits in `language` before a choice is saved.
    public static func nepaliDigitsDefault(_ language: TypingLanguage) -> Bool {
        RustEngine.query(["op":"nepaliDigitsDefault","mode":RustEngine.mode(language)]) as! Bool
    }
    /// Continues a word already in the text, with the caret between `before` and `after`.
    /// `typed` is the Roman typed for it, if known.
    public mutating func resume(before: String, after: String, typed: String = "") -> Bool { change(["op":"resume","before":before,"after":after,"typed":typed])["accepted"] as! Bool }
    public mutating func backspace() -> Bool { change(["op":"backspace"])["accepted"] as! Bool }
    public mutating func cycle(_ delta: Int) { _ = change(["op":"cycle","delta":delta]) }
    public mutating func select(_ value: String) -> Bool { change(["op":"select","text":value])["accepted"] as! Bool }
    /// Accepts a tapped completion and keeps the sentence. False, with nothing changed, when it was not on offer.
    public mutating func complete(_ value: String) -> Bool { change(["op":"complete","text":value])["accepted"] as! Bool }
    public mutating func commit(keepContext: Bool = false, keepLiteralState: Bool = false) -> String? { change(["op":"commit","keepContext":keepContext,"keepLiteralState":keepLiteralState])["result"] as? String }
    /// What a swipe over the letter keys may mean here in Nepali + EN or All Nepali, the word to
    /// write first. A word still being typed counts as the word before. Empty when nothing fits.
    public func swipe(points: [[Double]], keys: [SwipeKey], letterCase: String) -> [SwipeChoice] {
        guard var request = Transliterator.swipeRequest(points: points, keys: keys, letterCase: letterCase) else { return [] }
        request["mode"] = RustEngine.mode(language)
        request["state"] = RustEngine.decode(payload)
        request["learned"] = Self.learned
        request["myWords"] = MyWords.current
        return Self.swipeChoices(RustEngine.queryIfAvailable(request))
    }
    static func swipeChoices(_ answer: Any?) -> [SwipeChoice] {
        guard let choices = (answer as? [String: Any])?["choices"] as? [[String: Any]] else { return [] }
        return choices.compactMap { choice in
            guard let text = choice["text"] as? String, let roman = choice["roman"] as? String else { return nil }
            return SwipeChoice(text: text, roman: roman)
        }
    }
    /// Keeps the sentence after a swipe wrote `choice`. False, with nothing changed, while a word is typed.
    public mutating func swiped(_ choice: SwipeChoice) -> Bool { change(["op":"swiped","text":choice.text,"roman":choice.roman])["accepted"] as! Bool }
    public mutating func cancel() -> String? { change(["op":"cancel"])["result"] as? String }
    public mutating func reset() { _ = change(["op":"reset"]) }
    public mutating func setLanguage(_ value: TypingLanguage) { _ = change(["op":"setMode","mode":RustEngine.mode(value)]) }
    public mutating func toggleLanguage() { setLanguage(language == .nepali ? .english : .nepali) }
}

/// The Roman or Nepali word the caret touches. Rust decides what belongs to it.
public struct TouchedWord: Equatable, Sendable {
    public let before: String
    public let after: String
    /// False inside emails, links, paths and code, where letters go in as typed.
    public let editable: Bool
    public var text: String { before + after }
    /// Nil between words and in mixed-script words.
    public init?(before: String?, after: String?) {
        guard let r=RustEngine.query(["op":"touchedWord","before":before ?? "","after":after ?? ""]) as? [String:Any] else { return nil }
        self.before=r["before"] as! String; self.after=r["after"] as! String; editable=r["editable"] as! Bool
    }
}
