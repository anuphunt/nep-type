import Foundation

/// The text the app shows before the caret. `whole`: nothing more is before it in the field.
struct FieldText: Equatable {
    let text: String
    let whole: Bool
    /// The text after the caret, where it is compared too. Android knows more of the text before it
    /// and does not need this.
    var after: String?
}

/// What Undo and Redo of typing know: the text right before the caret and the steps that made it.
/// Plain data with no UIKit types and no language rules. EditHistory.kt is the same class, and
/// both run shared/fixtures/phone-undo-redo.json. Kept in memory only, never stored or logged.
///
/// One edit is `prepare`, then the writes (`insert`, `mark`, `remove`, ...), then `close`.
///
/// Text is kept in UTF-16 units, as in Kotlin: a Swift `Character` can join text on both sides of
/// a caret, and then a count of characters no longer says what was deleted.
struct EditHistory {
    typealias Units = [UInt16]
    /// The text a step took away and the text it put there.
    private struct Step { let removed: Units, inserted: Units }
    /// What to delete before the caret and what to write there.
    struct Change: Equatable { let remove: String, insert: String }

    private enum Kind { case word, run, edit, delete }
    private struct Open { var kind: Kind, start: Units }

    /// The text known to be right before the caret, without `marked`; nil when there is no history.
    private(set) var tail: Units?
    /// Nothing is before `tail` in the field.
    private(set) var fromStart = false
    /// The text after the caret, as far as the app showed it when the history began. Only on iPhone.
    private var after: String?
    /// The word shown as marked text, and how much of it is after the caret.
    private(set) var marked: Units = []
    private var markedAfter = 0
    /// Marked text that already counts in `tail`: a correction by Space, which stays marked while
    /// it can be restored. Only on iPhone.
    private(set) var settled: Units = []
    private var steps: [Step] = []
    private var position = 0
    private var open: Open?
    /// Delete was pressed since the text was last known: what it took is read from the app.
    private(set) var deleting = false
    /// The next text goes on with the open step instead of ending it.
    private var continues = false
    private var finishing = false
    /// The latest step ended in a word or suggestion without a space, which the next space joins.
    private var takesSpace = false

    var known: Bool { tail != nil }
    /// A word is being typed, also where its letters go straight into the text.
    var wordOpen: Bool { !marked.isEmpty || open?.kind == .word }
    private var openChanged: Bool { open.map { deleting || $0.start != tail } == true }
    var canUndo: Bool { known && !wordOpen && (position > 0 || openChanged) }
    var canRedo: Bool { known && !wordOpen && position < steps.count && !openChanged }

    /// Forgets every step. The marked text is still in the field, so it stays known.
    mutating func forget() {
        tail = nil
        fromStart = false
        after = nil
        settled = []
        steps = []
        position = 0
        open = nil
        deleting = false
        continues = false
        finishing = false
        takesSpace = false
    }

    /// Another field: nothing of the old one is known.
    mutating func reset() {
        forget()
        marked = []
        markedAfter = 0
    }

    /// Begins a history with the text the app shows. Marked text would be counted twice, so not then.
    mutating func start(_ shown: FieldText) {
        guard !known, marked.isEmpty else { return }
        let text = Units(shown.text.utf16), from = max(0, text.count - Self.limit)
        let cut = from == 0 && shown.whole ? 0 : Self.firstWhole(text, from)
        tail = Units(text[cut...])
        fromStart = shown.whole && cut == 0
        after = shown.after
    }

    // MARK: - Where steps begin and end

    /// Called before each edit, after `settle` when `deleting`. `typed` is text that a key writes
    /// straight into the field: it decides whether a word or a run of marks goes on, ends or begins.
    mutating func prepare(typed: String? = nil, deletes: Bool = false) {
        guard known else { return }
        let kind = open?.kind
        if deletes {
            if kind == .run || kind == .edit { end() }
        } else if let typed, !typed.isEmpty, marked.isEmpty {
            if Self.isWordPart(typed, inWord: kind == .word) {
                if kind != .word { end(); begin(.word) }
                continues = true
            } else if Self.isSpace(typed) {
                if kind != .word, kind != .run {
                    end()
                    if typed == " ", takesSpace { join() }
                }
            } else if kind != .word {
                if kind != .run { end(); begin(.run) }
                continues = true
            }
        } else if kind == .run || kind == .delete { end() }
        if open == nil { begin(deletes ? .delete : .edit) }
    }

    /// Called after each edit.
    mutating func close() {
        guard let step = open else { return }
        if !marked.isEmpty || deleting { finishing = false; return }
        if finishing || step.kind == .edit { end() }
    }

    private mutating func begin(_ kind: Kind) { open = tail.map { Open(kind: kind, start: $0) } }

    /// Opens the last step again: a mark takes the place of its space, or its word is taken up again.
    mutating func join() {
        guard known else { return }
        end()
        guard let now = tail else { return }
        guard position > 0, case let last = steps[position - 1], !last.inserted.isEmpty, Self.ends(now, last.inserted) else { begin(.word); return }
        steps = Array(steps.prefix(position - 1))
        position = steps.count
        open = Open(kind: .word, start: now.dropLast(last.inserted.count) + last.removed)
    }

    /// Ends the open step. A step that changed nothing is not kept.
    mutating func end() {
        guard let step = open, let now = tail, marked.isEmpty else { return }
        if deleting { forget(); return } // what was deleted was never read
        open = nil
        continues = false
        finishing = false
        if step.start == now { return }
        let same = Self.sharedWhole(step.start, now)
        if same == 0, !fromStart, Self.joinsBefore(step.start) || Self.joinsBefore(now) { forget(); return }
        steps = Array((steps.prefix(position) + [Step(removed: Units(step.start[same...]), inserted: Units(now[same...]))]).suffix(Self.stepLimit))
        position = steps.count
        takesSpace = (step.kind == .word || step.kind == .edit) && now.last.map { !Self.isSpace([$0]) } == true
        cut()
    }

    /// Text pasted is a step of its own, and a space after it another.
    mutating func endPaste() { end(); takesSpace = false }

    private mutating func cut() {
        guard let now = tail, now.count > Self.limit else { return }
        let left = Units(now[Self.firstWhole(now, now.count - Self.limit)...])
        tail = left
        fromStart = false
        var before = left.count, keep = steps.count
        while keep > 0 {
            before -= steps[keep - 1].inserted.count
            if before < Self.clear { break }
            before += steps[keep - 1].removed.count
            keep -= 1
        }
        steps.removeFirst(keep)
        position = steps.count
    }

    // MARK: - Edits

    /// Takes the place of the marked text, or is added before the caret.
    mutating func insert(_ text: String) {
        let units = Units(text.utf16), over = settled
        marked = []
        markedAfter = 0
        settled = []
        // Delete shortens a correction by writing the rest of it: the run of Delete goes on.
        if !continues, over.isEmpty || open?.kind != .delete { finishing = true }
        continues = false
        if !over.isEmpty { drop(over) }
        add(units)
    }

    private mutating func add(_ text: Units) {
        guard let now = tail else { return }
        if now.isEmpty, !fromStart, Self.joinsBefore(text) { forget(); return }
        tail = now + text
    }

    private mutating func drop(_ text: Units) {
        guard let now = tail else { return }
        if Self.ends(now, text) { tail?.removeLast(text.count) } else { forget() }
    }

    /// `after` units of `text` are after the caret.
    mutating func mark(_ text: String, after: Int = 0) {
        if !settled.isEmpty { let over = settled; settled = []; drop(over) }
        marked = Units(text.utf16)
        markedAfter = after
        finishing = false
        continues = false
        if !text.isEmpty { open?.kind = .word }
    }

    /// Marked text that is final: it counts as written, though a chip can still take it back.
    mutating func correct(_ text: String) {
        insert(text)
        if known { settled = Units(text.utf16) } else { marked = Units(text.utf16) }
    }

    /// The marked text stays in the field as it is.
    mutating func unmark() {
        settled = []
        let word = marked, inside = markedAfter > 0
        marked = []
        markedAfter = 0
        if inside { forget(); return }
        if !word.isEmpty { add(word); finishing = true }
        // Every letter of the word is deleted: more Delete goes on with this step.
        else if open?.kind == .word { open?.kind = .delete }
    }

    /// Text after the caret that is about to be replaced with the word before it. Undo leaves the
    /// caret after that text, where no earlier step was made, so those are forgotten.
    mutating func include(_ text: String) {
        guard known, !text.isEmpty else { return }
        if let all = after?.unicodeScalars {
            guard all.starts(with: text.unicodeScalars) else { forget(); return }
            after = String(all.dropFirst(text.unicodeScalars.count))
        }
        steps = []
        position = 0
        tail?.append(contentsOf: text.utf16)
        open?.start.append(contentsOf: text.utf16)
    }

    mutating func remove(_ count: Int) {
        guard let now = tail else { return }
        guard count <= now.count, marked.isEmpty, settled.isEmpty else { forget(); return }
        tail?.removeLast(count)
    }

    /// A Delete was sent. What it takes is up to the app, so `settle` reads it.
    mutating func deleteKey() {
        guard known else { return }
        if !marked.isEmpty { forget(); return }
        settled = []
        guard let step = open else { return }
        if step.kind == .word, step.start == tail { open?.kind = .delete }
        if tail?.isEmpty == true, fromStart { return } // nothing is there to delete
        deleting = true
    }

    // MARK: - Comparing with the app's text

    /// Compares with the text the app shows, nil when it does not answer, and forgets when it does
    /// not agree. After Delete it finds how much is left. `pause`: typing paused, which ends a run
    /// of Delete.
    mutating func settle(_ shown: FieldText?, pause: Bool = false) {
        guard let now = tail else { return }
        guard let shown, fits(shown) else { forget(); return }
        if deleting, let left = place(now, shown) {
            deleting = false
            tail = Units(now.prefix(left))
            if let step = open, step.kind == .word, left <= step.start.count { open?.kind = .delete }
        }
        if pause, marked.isEmpty, open?.kind == .delete { end() }
    }

    /// Whether `settle` would keep the history.
    func fits(_ shown: FieldText) -> Bool {
        guard let now = tail, sameAfter(shown) else { return false }
        if deleting { return place(now, shown) != nil }
        // Apps report the marked word before the caret or leave it out, and some put the caret after it.
        return isHere(now, shown) || isHere(now + marked.dropLast(markedAfter), shown) || isHere(now + marked, shown)
            || !settled.isEmpty && isHere(Units(now.dropLast(settled.count)), shown)
    }

    /// Whether the text shown is the end of `known` and not as well the end of an earlier line of it.
    /// Safari shows nothing after the caret at the end of every line, so only the text before tells them apart.
    private func isHere(_ known: Units, _ shown: FieldText) -> Bool {
        guard agrees(known, shown) else { return false }
        let seen = shown.text.utf16.count
        guard seen > 0, seen < known.count, let after = shown.after, after.allSatisfy(\.isNewline) else { return true }
        func breaks(_ unit: UInt16) -> Bool { Unicode.Scalar(UInt32(unit)).map { Character($0).isNewline } == true }
        // Empty lines at the end all look the same, also right after Return: they are not counted.
        let last = known.lastIndex { !breaks($0) } ?? 0
        return !(0..<last).contains { $0 > 0 && breaks(known[$0]) && agrees(known.prefix($0), shown) }
    }

    /// Whether the text after the caret is still what it was: only a move of the caret or the app changes it.
    private func sameAfter(_ shown: FieldText) -> Bool {
        guard let after, let now = shown.after else { return true }
        // An app that shows nothing at all is judged when Undo is tapped.
        if shown.text.isEmpty, now.isEmpty, !shown.whole { return true }
        // Some apps count the end of the marked word, with the caret inside it, as after the caret.
        return Self.follows(after, now) || markedAfter > 0 && Self.follows(Self.string(marked.suffix(markedAfter)) + after, now)
    }

    /// Apps show more or less of the same text, and web editors change spaces and drop line breaks.
    private static func follows(_ known: String, _ shown: String) -> Bool {
        func plain(_ text: String) -> [Unicode.Scalar] {
            text.unicodeScalars.filter { !Character($0).isNewline }.map { $0 == "\u{A0}" ? " " : $0 }
        }
        let a = plain(known), b = plain(shown), both = min(a.count, b.count)
        guard a.prefix(both).elementsEqual(b.prefix(both)) else { return false }
        // The shorter one is also the end of the longer: the caret may as well have moved.
        return a.count == b.count || !a.suffix(both).elementsEqual(b.suffix(both))
    }

    /// The one place in `now` where the text shown ends, or nil.
    private func place(_ now: Units, _ shown: FieldText) -> Int? {
        let seen = shown.text.utf16.count
        if seen == 0 { return shown.whole && fromStart ? 0 : nil }
        let places = (0...now.count).filter { agrees(now.prefix($0), shown) }
        let clear = places.filter { $0 == seen || min($0, seen) >= Self.clear }
        // A few letters may be only the end of what is there, so they must fit nowhere else at all.
        if seen < Self.clear, !shown.whole, places.contains(where: { $0 > seen }) { return nil }
        return clear.count == 1 ? clear[0] : nil
    }

    private func agrees(_ known: some BidirectionalCollection<UInt16>, _ shown: FieldText) -> Bool {
        let text = shown.text.utf16, count = known.count, seen = text.count
        if shown.whole, seen < count { return false }
        if fromStart, seen > count { return false }
        let both = min(count, seen)
        return known.suffix(both).elementsEqual(text.suffix(both))
    }

    // MARK: - Undo and redo

    /// What Undo or Redo changes, or nil when the text shown does not prove that it is there.
    func plan(undo: Bool, _ shown: FieldText?) -> Change? {
        guard let now = tail, let shown, let step = step(undo) else { return nil }
        let remove = undo ? step.inserted : step.removed, insert = undo ? step.removed : step.inserted
        guard open == nil, marked.isEmpty, settled.isEmpty, Self.ends(now, remove), sameAfter(shown) else { return nil }
        let change = Change(remove: Self.string(remove), insert: Self.string(insert)), seen = shown.text.utf16.count
        if now.isEmpty { return fromStart && shown.whole && seen == 0 ? change : nil }
        if seen == 0 || !isHere(now, shown) { return nil }
        if seen < Self.clear, seen < remove.count, seen < now.count { return nil }
        // The end of the deletion must be seen, or the other half could be lost.
        let pastIt = seen > remove.count || seen == remove.count && (shown.whole || fromStart && now.count == seen)
        return insert.isEmpty || pastIt ? change : nil
    }

    private func step(_ undo: Bool) -> Step? {
        let index = undo ? position - 1 : position
        return steps.indices.contains(index) ? steps[index] : nil
    }

    /// The text before the change from `plan`.
    func lead(_ change: Change) -> String { Self.string((tail ?? []).dropLast(change.remove.utf16.count)) }

    /// The change from `plan` is in the field.
    mutating func done(undo: Bool) {
        guard let now = tail, let step = step(undo) else { return }
        tail = now.dropLast((undo ? step.inserted : step.removed).count) + (undo ? step.removed : step.inserted)
        position += undo ? -1 : 1
        takesSpace = false
    }

    // MARK: - Whole letters

    static let limit = 1000
    static let stepLimit = 20
    /// This many units that agree are taken as proof of the place in the text.
    static let clear = 8

    private static func string(_ units: some Collection<UInt16>) -> String { String(decoding: units, as: UTF16.self) }
    private static func ends(_ text: Units, _ end: Units) -> Bool { text.count >= end.count && text.suffix(end.count).elementsEqual(end) }

    private static let halanta: UInt32 = 0x94D, zwnj: UInt32 = 0x200C, zwj: UInt32 = 0x200D
    private static func low(_ unit: UInt16) -> Bool { UTF16.isTrailSurrogate(unit) }
    private static func high(_ unit: UInt16) -> Bool { UTF16.isLeadSurrogate(unit) }

    private static func scalar(_ text: Units, at index: Int) -> UInt32 {
        if high(text[index]), index + 1 < text.count, low(text[index + 1]) {
            return 0x10000 + (UInt32(text[index]) - 0xD800) << 10 + (UInt32(text[index + 1]) - 0xDC00)
        }
        return UInt32(text[index])
    }
    private static func scalar(_ text: Units, before index: Int) -> UInt32 {
        index > 1 && low(text[index - 1]) && high(text[index - 2]) ? scalar(text, at: index - 2) : UInt32(text[index - 1])
    }

    private static func isMark(_ value: UInt32) -> Bool {
        switch Unicode.Scalar(value)?.properties.generalCategory {
        case .nonspacingMark, .spacingMark, .enclosingMark: return true
        default: return false
        }
    }
    /// Belongs to the letter before it: a sign, a joiner, a skin tone or a flag's tag.
    private static func joins(_ value: UInt32) -> Bool {
        isMark(value) || value == zwj || value == zwnj || (0x1F3FB...0x1F3FF).contains(value) || (0xE0020...0xE007F).contains(value)
    }
    private static func joinsBefore(_ text: Units) -> Bool { !text.isEmpty && (low(text[0]) || joins(scalar(text, at: 0))) }
    private static func isRegion(_ value: UInt32) -> Bool { (0x1F1E6...0x1F1FF).contains(value) }

    /// Whether a whole letter begins at `index` or the text ends there.
    private static func isWhole(_ text: Units, _ index: Int) -> Bool {
        if index <= 0 || index >= text.count { return true }
        if low(text[index]), high(text[index - 1]) { return false }
        let next = scalar(text, at: index), previous = scalar(text, before: index)
        if joins(next) || previous == zwj || previous == halanta { return false }
        if previous == zwnj, index > 1, UInt32(text[index - 2]) == halanta { return false }
        if !isRegion(next) || !isRegion(previous) { return true }
        var flags = 0, at = index
        while at > 0, isRegion(scalar(text, before: at)) { flags += 1; at -= 2 }
        return flags % 2 == 0
    }
    private static func firstWhole(_ text: Units, _ from: Int) -> Int {
        var at = from
        if at == 0, !joinsBefore(text) { return 0 }
        if at == 0 { at = 1 }
        while !isWhole(text, at) { at += 1 }
        return min(at, text.count)
    }
    /// The length of the whole letters both texts begin with.
    private static func sharedWhole(_ a: Units, _ b: Units) -> Int {
        var at = 0
        while at < a.count, at < b.count, a[at] == b[at] { at += 1 }
        while !isWhole(a, at) || !isWhole(b, at) { at -= 1 }
        return at
    }

    private static func isSpace(_ units: Units) -> Bool { units.allSatisfy { Unicode.Scalar(UInt32($0))?.properties.isWhitespace == true } }
    private static func isSpace(_ text: String) -> Bool { isSpace(Units(text.utf16)) }
    /// A letter or sign, or a digit or apostrophe inside a word.
    private static func isWordPart(_ text: String, inWord: Bool) -> Bool {
        guard let first = text.unicodeScalars.first else { return false }
        switch first.properties.generalCategory {
        case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter: return true
        case .decimalNumber: return inWord
        default: return isMark(first.value) || first.value == zwj || first.value == zwnj || inWord && (first == "'" || first == "’")
        }
    }
}
