import Foundation
import CNepTypeEngine

public struct CompositionSnapshot: Equatable, Sendable {
    public var source = ""
    public var language: TypingLanguage = .nepali
    public var overrides: [Int:String] = [:]
    public init() {}
}
/// Reference-counted foreign handle; Swift copies clone Rust state on mutation.
private final class RustComposerBox: @unchecked Sendable {
    let handle: UnsafeMutableRawPointer
    init(handle: UnsafeMutableRawPointer? = nil) { _ = RustEngine.ready; self.handle = handle ?? neptype_composer_create()! }
    func clone() -> RustComposerBox { RustComposerBox(handle: neptype_composer_clone(handle)) }
    deinit { neptype_engine_destroy(handle) }
}
/// Native editor history stays inside Rust and preserves Swift value semantics.
public struct Composer: Sendable {
    private var box = RustComposerBox()
    private var cached: Data?
    public let engine: Transliterator
    public init(engine: Transliterator = Transliterator()) { self.engine = engine }
    /// A copy with its own document in the engine, to read on another thread without either waiting for the other.
    public func detached() -> Composer { var copy = self; copy.box = box.clone(); return copy }
    private var response: [String:Any] { cached.map(RustEngine.decode) ?? RustEngine.query(["op":"composer"], composer:box.handle) as! [String:Any] }
    private var renderedResponse: [String:Any] {
        let current = response
        return current["rendered"] != nil ? current : RustEngine.query(["op":"composer"], composer:box.handle) as! [String:Any]
    }
    public var state: CompositionSnapshot {
        let current=(response["state"] as! [String:Any])["current"] as! [String:Any]
        var s=CompositionSnapshot();s.source=current["source"] as! String;s.language=RustEngine.language(current["mode"] as! Int)
        s.overrides=Dictionary(uniqueKeysWithValues:(current["overrides"] as! [String:String]).compactMap{key,value in Int(key).map{($0,value)}})
        return s
    }
    public var output: String { (renderedResponse["rendered"] as! [String:Any])["text"] as! String }
    public var renderedText: RenderedText {
        let rendered = renderedResponse["rendered"] as! [String:Any]
        let words = (rendered["words"] as! [[String:Any]]).map { value in
            RenderedWord(source: RustEngine.token(value), outputRange: NSRange(location: value["outputStart"] as! Int, length: (value["outputEnd"] as! Int) - (value["outputStart"] as! Int)))
        }
        return RenderedText(text: rendered["text"] as! String, words: words)
    }
    public var canUndo: Bool { response["canUndo"] as! Bool }
    public var canRedo: Bool { response["canRedo"] as! Bool }
    private mutating func change(_ action: [String:Any]) {
        if !isKnownUniquelyReferenced(&box) { box = box.clone() }
        let r=RustEngine.query(["op":"composer","actions":[action],"deferRender":true], composer:box.handle)
        cached=RustEngine.encode(r)
    }
    /// Where the engine moved the caret, when an edit moved it.
    private var movedCaret: Int? { response["caret"] as? Int }
    /// The text after a key. A mark typed right after the space a choice added
    /// takes that space's place, and the engine then gives the text and caret.
    @discardableResult
    public mutating func setSource(_ value: String, caret: Int? = nil) -> Int? {
        change(caret.map { ["op":"source","text":value,"caret":$0] } ?? ["op":"source","text":value])
        return movedCaret
    }
    public mutating func setLanguage(_ value: TypingLanguage) { change(["op":"mode","mode":RustEngine.mode(value)]) }
    /// A choice only adds a space when the caret is at the end of the word; the
    /// caret it returns goes after that space.
    @discardableResult
    public mutating func choose(_ candidate: String, for token: WordToken, caret: Int? = nil) -> Int? {
        change(caret.map { ["op":"choose","token":RustEngine.token(token),"value":candidate,"caret":$0] } ?? ["op":"choose","token":RustEngine.token(token),"value":candidate])
        return movedCaret
    }
    /// Writes numbers in the output with ०–९. A view setting: undo leaves it alone.
    public mutating func setNepaliDigits(_ on: Bool) { change(["op":"nepaliDigits","on":on]); nepaliDigits = on }
    public private(set) var nepaliDigits = false
    /// Writes a no-break space before the purnabiram in the output. A view setting too.
    public mutating func setPurnabiramSpace(_ on: Bool) { change(["op":"purnabiramSpace","on":on]); purnabiramSpace = on }
    public private(set) var purnabiramSpace = false
    public mutating func clear(caret: Int) {
        change(["op":"clear", "caret":caret])
    }

    @discardableResult
    public mutating func undo() -> Int? {
        change(["op":"undo"])
        return movedCaret
    }
    public mutating func redo() { change(["op":"redo"]) }
    public mutating func setPreferredSpellings(_ values: [String:String]) {
        change(["op":"preferences","values":values])
    }
    /// The person's own words, for words typed from now on. Those already in the text stay.
    public mutating func setMyWords(_ values: [String:String]) { change(["op":"myWords","values":values]) }
    /// The word at the caret and its suggestions in the order to show them, with learned and
    /// saved words in their places. Nil where the caret touches no word that can be changed.
    public func suggestions(at caret: Int) -> (word: WordToken, choices: [String])? {
        let r = RustEngine.query(["op":"composer","choicesFor":caret,"deferRender":true], composer:box.handle) as! [String:Any]
        return (r["word"] as? [String:Any]).map { (RustEngine.token($0), r["choices"] as! [String]) }
    }
    /// Picks made earlier for the words of this text, by where each starts.
    public mutating func restoreChoices(_ choices: [Int:String]) {
        if !isKnownUniquelyReferenced(&box) { box = box.clone() }
        let values = Dictionary(uniqueKeysWithValues: choices.map { (String($0.key), $0.value) })
        cached = RustEngine.encode(RustEngine.query(["op":"composer","restoreChoices":values,"deferRender":true], composer:box.handle))
    }
}
