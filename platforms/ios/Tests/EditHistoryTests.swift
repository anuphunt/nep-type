import Foundation

/// Runs the cases that the Android keyboard runs too; the file says what each step means.
func checkEditHistory(_ file: URL) {
    let root = try! JSONSerialization.jsonObject(with: Data(contentsOf: file)) as! [String: Any]
    let cases = root["cases"] as! [[String: Any]]
    var ran = 0
    for item in cases where (item["only"] as? String ?? "iphone") == "iphone" {
        var runner = HistoryRunner()
        for (index, op) in (item["ops"] as! [[Any]]).enumerated() { runner.step(op, "\(item["name"]!), step \(index + 1): \(op)") }
        ran += 1
    }
    require(ran > 60, "shared undo cases ran")
    print("PASS: \(ran) shared undo and redo cases")
}

private struct HistoryRunner {
    var history = EditHistory()
    /// What the app has before the caret, without the word being typed.
    var field = "", settled = "", known = true
    var after: String?

    private func text(_ value: Any) -> String {
        if let value = value as? [String: Any] { return String(repeating: value["repeat"] as! String, count: value["times"] as! Int) }
        return value as! String
    }
    private var marked: String { String(decoding: history.marked, as: UTF16.self) }
    private var now: FieldText { FieldText(text: field, whole: known, after: after) }
    private func shown(_ op: [Any], _ at: Int) -> FieldText? {
        if op.count <= at { return now }
        return op[at] is NSNull ? nil : FieldText(text: text(op[at]), whole: op[at + 1] as! Bool, after: after)
    }
    /// Units, not letters: a letter can go in pieces.
    private mutating func cut(_ count: Int) { field = String(decoding: Array(field.utf16).dropLast(count), as: UTF16.self) }
    private mutating func dropSettled() { cut(settled.utf16.count); settled = "" }
    private mutating func edit(typed: String? = nil, deletes: Bool = false, _ write: (inout EditHistory) -> Void) {
        if history.deleting, !deletes { history.settle(now) }
        history.prepare(typed: typed, deletes: deletes)
        write(&history)
        history.close()
    }
    private mutating func type(_ value: String) { edit(typed: value) { $0.insert(value) }; field += value }

    mutating func step(_ op: [Any], _ place: String) {
        switch op[0] as! String {
        case "field":
            field = text(op[1])
            known = op.count > 2 ? op[2] as! Bool : true
            history.start(now)
        case "after": after = (op[1] as! String)
        case "app": field = text(op[1])
        case "type": type(text(op[1]))
        case "mark": edit { $0.mark(op[1] as! String) }; dropSettled()
        case "correct":
            let value = op[1] as! String
            edit { $0.correct(value) }
            dropSettled(); field += value; settled = value
        case "unmark": field += marked; settled = ""; edit { $0.unmark() }
        case "write": let value = text(op[1]); edit { $0.insert(value) }; dropSettled(); field += value
        case "replace", "remark":
            let count = op[1] as! Int, taken = op[2] as! String, value = op[3] as! String
            edit {
                $0.include(taken)
                $0.remove(count + taken.utf16.count)
                if op[0] as! String == "remark" { $0.mark(value, after: op[4] as! Int) } else { $0.insert(value) }
            }
            cut(count)
            after = after.map { String($0.dropFirst(taken.count)) }
            if op[0] as! String == "replace" { field += value }
        case "swap":
            history.join()
            edit { $0.remove(1) }
            cut(1)
            type(op[1] as! String)
        case "takeup":
            history.join()
            edit { $0.remove(op[1] as! Int); $0.mark(op[2] as! String) }
            cut(op[1] as! Int)
        case "paste":
            let value = text(op[1])
            history.end()
            edit { $0.insert(value) }
            history.endPaste()
            field += value
        case "delete": edit(deletes: true) { $0.deleteKey() }; cut(op[1] as! Int)
        case "press": edit(deletes: true) { $0.deleteKey() }
        case "slide": edit(deletes: true) { $0.insert(""); $0.remove(op[1] as! Int) }; cut(op[1] as! Int)
        case "pause": history.settle(FieldText(text: field + (op.count > 1 ? marked : ""), whole: known, after: after), pause: true)
        case "show": history.settle(shown(op, 1), pause: true)
        case "undo", "redo":
            let undo = op[0] as! String == "undo"
            if history.deleting { history.settle(now) }
            history.end()
            require(undo ? history.canUndo : history.canRedo, place)
            guard let change = history.plan(undo: undo, shown(op, 1)) else { require(false, place + ": refused"); return }
            require(Array(field.utf16).suffix(change.remove.utf16.count).elementsEqual(change.remove.utf16), place)
            let lead = history.lead(change)
            cut(change.remove.utf16.count)
            require(field.hasSuffix(lead) || lead.count > field.count, place + ": lead")
            field += change.insert
            history.done(undo: undo)
        case "refuse":
            let undo = op[1] as! String == "undo"
            require(undo ? history.canUndo : history.canRedo, place)
            require(history.plan(undo: undo, shown(op, 2)) == nil, place)
        case "expect": require(Array(field.utf16) == Array(text(op[1]).utf16), "\(place) is '\(field)'")
        case "buttons":
            let shown = history.canUndo ? history.canRedo ? "both" : "undo" : history.canRedo ? "redo" : "none"
            require(shown == op[1] as! String, "\(place) is \(shown)")
        case "forgotten": require(!history.known && !history.canUndo && !history.canRedo, place)
        default: require(false, place)
        }
    }
}
