import Foundation

/// The history of typing in the current field, and how the writes going on now count in it.
final class EditRecorder {
    var history = EditHistory()
    /// The field the history belongs to.
    var field: (editor: ObjectIdentifier, document: UUID)?
    func belongs(to editor: NepTypeDocumentEditing) -> Bool {
        field.map { $0.editor == ObjectIdentifier(editor) && $0.document == editor.documentIdentifier } == true
    }
    /// An edit can write through another one, as when a word is taken up again.
    var depth = 0
    var records = false
    /// The write is a press of Delete, and what it takes is up to the app.
    var deletes = false
    /// The marked text is a finished correction.
    var corrects = false
    /// `removeText` deletes in rounds, and says itself what is gone.
    var removing = false
}

/// Tells the history what each write does to the text, so no place that writes can forget to.
final class RecordingEditor: NepTypeDocumentEditing {
    let base: NepTypeDocumentEditing
    private let recorder: EditRecorder
    init(_ base: NepTypeDocumentEditing, _ recorder: EditRecorder) { self.base = base; self.recorder = recorder }

    var documentIdentifier: UUID? { base.documentIdentifier }
    var contextBefore: String? { base.contextBefore }
    var contextAfter: String? { base.contextAfter }
    var hasSelection: Bool { base.hasSelection }
    var hasText: Bool { base.hasText }
    var markedText: String? { base.markedText }
    var selectedText: String? { base.selectedText }

    func setMarkedText(_ text: String, selectedRange: NSRange) {
        if recorder.records {
            if recorder.corrects { recorder.history.correct(text) }
            else { recorder.history.mark(text, after: max(0, text.utf16.count - NSMaxRange(selectedRange))) }
        }
        base.setMarkedText(text, selectedRange: selectedRange)
    }
    func unmarkText() {
        if recorder.records { recorder.history.unmark() }
        base.unmarkText()
    }
    func insertText(_ text: String) {
        if recorder.records { recorder.history.insert(text) }
        base.insertText(text)
    }
    func deleteBackward() {
        if recorder.records, !recorder.removing {
            // Every other single delete takes a space or a full stop.
            if recorder.deletes { recorder.history.deleteKey() } else { recorder.history.remove(1) }
        }
        base.deleteBackward()
    }
    func adjustTextPosition(byCharacterOffset offset: Int) {
        if recorder.records, !recorder.removing { recorder.history.forget() }
        base.adjustTextPosition(byCharacterOffset: offset)
    }
}

/// Deletes the text right before the caret and nothing more. Undo of typing and of dictation use it.
@MainActor enum TextEraser {
    /// To compare only: web editors turn a no-break space, as before "।", into an ordinary one, or the other way.
    static func letters(_ text: String) -> [Unicode.Scalar] { text.unicodeScalars.map { $0 == "\u{A0}" ? " " : $0 } }

    /// The proxy removes Nepali letters in pieces and reports a guess right after an edit. So this
    /// deletes as many times as there are letters left, which cannot reach past `text`, waits until
    /// the app's text has changed and is steady, and sees how much is left.
    ///
    /// `leads` is the text before it, as far as it is known, in each way the app may show it, and
    /// `fromStart` says that this is all. `done(true)` only when the app shows that text and nothing
    /// of `text` after it.
    static func erase(_ text: String, leads: [String], fromStart: Bool = false, in editor: NepTypeDocumentEditing,
                      while isOurs: @escaping @MainActor () -> Bool, edit: @escaping @MainActor (() -> Void) -> Void,
                      after: @escaping @MainActor (Double, @escaping @MainActor @Sendable () -> Void) -> Void, done: @escaping @MainActor (Bool) -> Void) {
        let scalars = letters(text), leads = leads.map(letters)
        func fits(_ rest: Int, _ shown: [Unicode.Scalar]) -> Bool { leads.contains { agrees($0 + scalars.prefix(rest), shown) } }
        func agrees(_ known: [Unicode.Scalar], _ shown: [Unicode.Scalar]) -> Bool {
            if shown.isEmpty || known.isEmpty { return known.isEmpty && (shown.isEmpty || !fromStart) }
            if fromStart, shown.count > known.count { return false }
            let both = min(known.count, shown.count)
            return known.suffix(both).elementsEqual(shown.suffix(both))
        }
        func remove(_ left: Int, _ rounds: Int) {
            if left == 0 { done(true); return }
            guard rounds < 40 else { done(false); return }
            let old = editor.contextBefore
            // In parts, so that the app always shows some of the text to check against.
            let rest = String(String.UnicodeScalarView(scalars.prefix(left))), count = min(rest.count, 40)
            // One delete takes at least a scalar and at most a letter.
            let least = rest.dropLast(count).unicodeScalars.count
            edit { for _ in 0..<count { editor.deleteBackward() } }
            settle(old, nil, 0) { shown in
                let places = (least...max(least, left - count)).filter { fits($0, shown) }
                // Text that repeats can fit in two places: then nobody knows what is left.
                let clear = places.count > 1 && leads.contains([]) ? places.filter { $0 > 0 } : places
                if clear.count == 1 { remove(clear[0], rounds + 1) } else { done(false) }
            }
        }
        func settle(_ old: String?, _ last: String?, _ reads: Int, _ then: @escaping @MainActor ([Unicode.Scalar]) -> Void) {
            after(0.03) {
                guard isOurs(), reads < 16 else { done(false); return }
                let shown = editor.contextBefore ?? ""
                if shown == last, shown != old ?? "" { then(letters(shown)) } else { settle(old, shown, reads + 1, then) }
            }
        }
        remove(scalars.count, 0)
    }
}
