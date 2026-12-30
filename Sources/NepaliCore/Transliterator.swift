import Foundation

public enum TypingLanguage: String, Sendable { case nepali, english, allNepali }
public struct WordToken: Equatable, Sendable { public let text: String; public let range: NSRange; public let isLiteral: Bool }
public struct RenderedWord: Equatable, Sendable { public let source: WordToken; public let outputRange: NSRange }
public struct RenderedText: Sendable { public let text: String; public let words: [RenderedWord] }
/// What a typed full stop is written as, and whether it takes the place of the space before it.
public struct FullStop: Equatable, Sendable { public let mark: String; public let replacesSpace: Bool }
public struct ContextChoice: Equatable, Sendable { public let token: WordToken; public let preferred: String; public let uncertain: Bool }
/// English mode: the word right before the caret and up to three words to replace it with, best first.
/// `correction` is the single replacement safe to apply automatically at a word boundary, or nil.
public struct EnglishWord: Equatable, Sendable {
    public let word: String
    public let suggestions: [String]
    public let correction: String?
    /// Nepali + EN only: the suggestions that belong in that mode's bar, best first.
    public let nepaliEnglish: [String]
    public init(word: String, suggestions: [String], correction: String? = nil, nepaliEnglish: [String] = []) {
        self.word = word
        self.suggestions = suggestions
        self.correction = correction
        self.nepaliEnglish = nepaliEnglish
    }
}

/// One letter key's frame in the same coordinate space as a swipe path.
public struct SwipeKey: Equatable, Sendable {
    public let letter: String
    public let x: Double, y: Double, width: Double, height: Double
    public init(letter: String, x: Double, y: Double, width: Double, height: Double) {
        self.letter = letter; self.x = x; self.y = y; self.width = width; self.height = height
    }
}

/// One word a swipe offers in Nepali + EN or All Nepali.
public struct SwipeChoice: Equatable, Sendable {
    public let text: String
    /// The Roman spelling the choice belongs to; for a word in Roman letters, the text itself.
    public let roman: String
    public init(text: String, roman: String) { self.text = text; self.roman = roman }
}

/// Backtick parity for the current line, tracked by the engine across keyboard edits.
public struct LineState: Equatable, Sendable {
    public let startKnown: Bool
    public let inside: Bool
    public init(startKnown: Bool = true, inside: Bool = false) {
        self.startKnown = startKnown
        self.inside = inside
    }
    var json: [String: Any] { ["startKnown": startKnown, "inside": inside] }
    init(json value: [String: Any]) {
        startKnown = value["startKnown"] as? Bool ?? true
        inside = value["inside"] as? Bool ?? false
    }
}

/// Swift value/type adapter only. Every language decision is made by Rust.
public struct Transliterator: Sendable {
    public init(dictionaries: EngineDictionaries = .bundled) { _ = dictionaries }
    private func call(_ op: String, _ source: String, _ values: [String:Any] = [:]) -> Any {
        RustEngine.query(values.merging(["op":op,"source":source]) { _,new in new })
    }
    public func isKnownEnglish(_ word: String) -> Bool { call("known",word) as! Bool }
    public func tokens(in source: String) -> [WordToken] { (call("tokens",source) as! [[String:Any]]).map(RustEngine.token) }
    public func activeToken(in source: String, caret: Int) -> WordToken? { tokens(in:source).first { !$0.isLiteral && caret >= $0.range.location && caret <= NSMaxRange($0.range) } }
    public func candidates(for input: String) -> [String] { call("candidates",input) as! [String] }
    /// Up to two whole Nepali words that start with the letters in `input`, best first.
    public func completions(for input: String, language: TypingLanguage) -> [String] { call("completions",input,["mode":RustEngine.mode(language)]) as! [String] }
    /// The flag, animal or greeting `word`, the word to be written, names; nil for none.
    public func emoji(for word: String) -> String? { call("emoji",word) as? String }
    private static func finite(_ keys: [SwipeKey]) -> Bool {
        keys.allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.width.isFinite && $0.height.isFinite }
    }

    static func swipeRequest(points: [[Double]], keys: [SwipeKey], letterCase: String) -> [String: Any]? {
        guard points.allSatisfy({ $0.count >= 2 && $0[0].isFinite && $0[1].isFinite }), finite(keys) else { return nil }
        return [
            "op": "swipe",
            "points": points,
            "keys": keys.map { ["letter": $0.letter, "x": $0.x, "y": $0.y, "width": $0.width, "height": $0.height] },
            "case": letterCase
        ]
    }

    /// Ranked English words for a swipe path over the given letter-key geometry.
    public func swipe(points: [[Double]], keys: [SwipeKey], letterCase: String) -> [String] {
        guard let request = Self.swipeRequest(points: points, keys: keys, letterCase: letterCase) else { return [] }
        return (RustEngine.queryIfAvailable(request) as? [String: Any])?["candidates"] as? [String] ?? []
    }

    /// Build or reuse the word lists of `mode` before the first swipe on this layout.
    @discardableResult
    public func swipeWarm(keys: [SwipeKey], mode: TypingLanguage = .english) -> Bool {
        guard Self.finite(keys) else { return false }
        let request: [String: Any] = [
            "op": "swipeWarm",
            "mode": RustEngine.mode(mode),
            "keys": keys.map { ["letter": $0.letter, "x": $0.x, "y": $0.y, "width": $0.width, "height": $0.height] }
        ]
        return (RustEngine.queryIfAvailable(request) as? [String: Any])?["ready"] as? Bool ?? false
    }

    /// The word that ends at the caret and English words for it; nil inside a word, a link, an email address or code.
    /// Legacy callers use English mode (1).
    public func englishSuggestions(before: String, after: String) -> EnglishWord? {
        englishSuggestions(before: before, after: after, mode: .english)
    }
    /// English suggestions and an optional automatic correction for `mode`
    /// (0 Nepali + EN, 1 English, 2 All Nepali), with clipping and tracked line parity.
    /// `written` is the first choice of the caller's Nepali + EN session for the word, which decides `nepaliEnglish`.
    public func englishSuggestions(before: String, after: String, mode: TypingLanguage, clippedBefore: Bool = false, lineState: LineState? = nil, written: String? = nil) -> EnglishWord? {
        var request: [String: Any] = [
            "op": "englishSuggestions", "before": before, "after": after,
            "mode": RustEngine.mode(mode), "clippedBefore": clippedBefore,
            "myWords": MyWords.current
        ]
        if let lineState { request["lineState"] = lineState.json }
        if let written { request["written"] = written }
        guard let value = RustEngine.query(request) as? [String: Any] else { return nil }
        return EnglishWord(word: value["word"] as! String,
                           suggestions: value["suggestions"] as! [String],
                           correction: value["correction"] as? String,
                           nepaliEnglish: value["nepaliEnglish"] as? [String] ?? [])
    }
    /// Seeds line parity from the available context; a clipped line start seeds from visible backticks.
    public func seedLineState(before: String, clippedBefore: Bool) -> LineState {
        let value = RustEngine.query(["op": "lineState", "action": "seed", "before": before, "clippedBefore": clippedBefore]) as! [String: Any]
        return LineState(json: value)
    }
    /// Updates tracked line parity after committed or composed characters.
    public func lineState(_ state: LineState, appending text: String) -> LineState {
        let value = RustEngine.query(["op": "lineState", "action": "append", "state": state.json, "text": text]) as! [String: Any]
        return LineState(json: value)
    }
    /// Updates tracked line parity after deleting a character.
    public func lineState(_ state: LineState, backspace removed: Character?) -> LineState {
        let value = RustEngine.query(["op": "lineState", "action": "backspace", "state": state.json, "removed": removed.map(String.init) ?? ""]) as! [String: Any]
        return LineState(json: value)
    }
    /// Resets line parity to a fresh field.
    public func resetLineState() -> LineState {
        LineState(json: RustEngine.query(["op": "lineState", "action": "reset"]) as! [String: Any])
    }
    public func experimentalCandidates(for input: String) -> [String] { call("experimental",input) as! [String] }
    public func dictionaryCandidates(for input: String) -> [String] { call("dictionaryCandidates",input) as! [String] }
    public func typoCandidates(for input: String) -> [String] { call("typoCandidates",input) as! [String] }
    public func aksharantarCandidates(for input: String) -> [String] { call("aksharantar",input) as! [String] }
    public func usesAksharantarAsDefault(for input: String) -> Bool { call("usesAksharantar",input) as! Bool }
    public func phonetic(_ input: String) -> String { call("phonetic",input) as! String }
    public func contextChoices(in source: String) -> [ContextChoice] { contextChoices(in:source,language:.nepali) }
    public func contextChoices(in source: String, language: TypingLanguage) -> [ContextChoice] {
        (call("context",source,["mode":RustEngine.mode(language)]) as! [[String:Any]]).map { ContextChoice(token:RustEngine.token($0["token"] as! [String:Any]), preferred:$0["preferred"] as! String, uncertain:$0["uncertain"] as! Bool) }
    }
    public func contextualCandidates(for choice: ContextChoice) -> [String] {
        RustEngine.query(["op":"contextualCandidates","choice":["token":RustEngine.token(choice.token),"preferred":choice.preferred,"uncertain":choice.uncertain]]) as! [String]
    }
    /// Kept here, not in `InputSession`, which the iPhone app does not build.
    static var purnabiramSpace: Bool {
        get { purnabiramLock.withLock { spacesPurnabiram } }
        set { purnabiramLock.withLock { spacesPurnabiram = newValue } }
    }
    private static let purnabiramLock = NSLock()
    nonisolated(unsafe) private static var spacesPurnabiram = false
    /// What a full stop typed after `text` becomes; nil when it does not follow a Nepali word.
    public func fullStop(after text: String, language: TypingLanguage) -> FullStop? {
        stop("fullStop",after:text,language:language)
    }
    /// What a `।` key or a double Space writes after `text`; nil when `।` goes in alone.
    public func purnabiram(after text: String, language: TypingLanguage) -> FullStop? {
        stop("purnabiram",after:text,language:language)
    }
    private func stop(_ op: String, after text: String, language: TypingLanguage) -> FullStop? {
        (call(op,text,["mode":RustEngine.mode(language),"purnabiramSpace":Self.purnabiramSpace]) as? [String:Any]).map { FullStop(mark:$0["mark"] as! String,replacesSpace:$0["replacesSpace"] as! Bool) }
    }
    /// The purnabiram and the full stop, the written one first, when `text` ends with either after a Nepali word.
    /// The purnabiram includes the space before it when "Space before ।" is on.
    public func fullStopChoices(after text: String, language: TypingLanguage) -> [String] {
        call("fullStopChoices",text,["mode":RustEngine.mode(language),"purnabiramSpace":Self.purnabiramSpace]) as! [String]
    }
    public func render(_ source: String, language: TypingLanguage = .nepali, overrides: [Int:String] = [:]) -> String { renderWithMapping(source,language:language,overrides:overrides).text }
    public func renderWithMapping(_ source: String, language: TypingLanguage = .nepali, overrides: [Int:String] = [:]) -> RenderedText {
        let values=Dictionary(uniqueKeysWithValues:overrides.map{(String($0.key),$0.value)})
        let r=call("render",source,["mode":RustEngine.mode(language),"overrides":values]) as! [String:Any]
        let words=(r["words"] as! [[String:Any]]).map { value in
            let start=value["outputStart"] as! Int, end=value["outputEnd"] as! Int
            return RenderedWord(source:RustEngine.token(value),outputRange:NSRange(location:start,length:end-start))
        }
        return RenderedText(text:r["text"] as! String,words:words)
    }
}
