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
    public init(engine: Transliterator = Transliterator()) { _ = engine }
    public var isComposing: Bool { !roman.isEmpty }
    private mutating func change(_ action: [String:Any]) -> [String:Any] {
        let r=RustEngine.query(["op":"session","state":RustEngine.decode(payload),"actions":[action]]) as! [String:Any]
        let state=r["state"] as! [String:Any]
        payload=RustEngine.encode(state)
        roman=state["roman"] as! String
        context=state["context"] as! [String]
        selection=state["selection"] as! Int
        language=RustEngine.language(state["mode"] as! Int)
        candidates=r["candidates"] as! [String]
        markedText=r["markedText"] as! String
        return (r["trace"] as! [[String:Any]]).first!
    }
    public mutating func append(_ text: String) -> Bool { change(["op":"append","text":text])["accepted"] as! Bool }
    public mutating func backspace() -> Bool { change(["op":"backspace"])["accepted"] as! Bool }
    public mutating func cycle(_ delta: Int) { _ = change(["op":"cycle","delta":delta]) }
    public mutating func select(_ value: String) -> Bool { change(["op":"select","text":value])["accepted"] as! Bool }
    public mutating func commit(keepContext: Bool = false, keepLiteralState: Bool = false) -> String? { change(["op":"commit","keepContext":keepContext,"keepLiteralState":keepLiteralState])["result"] as? String }
    public mutating func cancel() -> String? { change(["op":"cancel"])["result"] as? String }
    public mutating func reset() { _ = change(["op":"reset"]) }
    public mutating func setLanguage(_ value: TypingLanguage) { _ = change(["op":"setMode","mode":RustEngine.mode(value)]) }
    public mutating func toggleLanguage() { setLanguage(language == .nepali ? .english : .nepali) }
}
