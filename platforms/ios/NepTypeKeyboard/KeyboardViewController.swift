import UIKit
import os

/// Small editing boundary; UIKit's proxy remains the production implementation.
protocol NepTypeDocumentEditing: AnyObject {
    var documentIdentifier: UUID? { get }
    var contextBefore: String? { get }
    var contextAfter: String? { get }
    var hasSelection: Bool { get }
    /// Whether the field has any text, also where the contexts show none.
    var hasText: Bool { get }
    /// The host's marked text, or nil when the host proxy cannot report it.
    var markedText: String? { get }
    /// What is selected, so that Undo can put it back.
    var selectedText: String? { get }
    func setMarkedText(_ text: String, selectedRange: NSRange)
    func unmarkText()
    func insertText(_ text: String)
    func deleteBackward()
    func adjustTextPosition(byCharacterOffset offset: Int)
}
extension NepTypeDocumentEditing {
    var selectedText: String? { nil }
    var hasText: Bool { true }
}

/// What the paste chip asks of the clipboard. `changeCount` and `hasStrings` are read without
/// iOS asking the user; `string` makes iOS ask, so it is read only when the chip is tapped.
protocol NepTypeClipboard: AnyObject {
    var changeCount: Int { get }
    var hasStrings: Bool { get }
    var string: String? { get }
}
extension UIPasteboard: NepTypeClipboard {}

private final class ProxyEditor: NepTypeDocumentEditing {
    private weak var owner: UIInputViewController?
    private var activeMark: String?
    private var markContext: (before: String, after: String)?
    init(_ owner: UIInputViewController) { self.owner = owner }
    /// UIKit declares this nonnull but returns nil while no document is attached,
    /// and bridging that nil to `UUID` traps. Read the object without bridging.
    var documentIdentifier: UUID? {
        let getter = #selector(getter: UITextDocumentProxy.documentIdentifier)
        guard let proxy = owner?.textDocumentProxy as? NSObject, proxy.responds(to: getter) else { return nil }
        return proxy.perform(getter)?.takeUnretainedValue() as? UUID
    }
    var contextBefore: String? { owner?.textDocumentProxy.documentContextBeforeInput }
    var contextAfter: String? { owner?.textDocumentProxy.documentContextAfterInput }
    var hasSelection: Bool { selectedText?.isEmpty == false }
    var hasText: Bool { owner?.textDocumentProxy.hasText ?? true }
    var selectedText: String? { owner?.textDocumentProxy.selectedText }
    /// UIKit's proxy exposes no marked-text query. Track the span we set and confirm the
    /// surrounding context has not changed since; nil means it is unconfirmed or lost.
    var markedText: String? {
        guard let text = activeMark, let proxy = owner?.textDocumentProxy else { return nil }
        if let snapshot = markContext {
            let before = proxy.documentContextBeforeInput ?? ""
            let after = proxy.documentContextAfterInput ?? ""
            if before != snapshot.before || after != snapshot.after { return nil }
        }
        return text
    }
    func setMarkedText(_ text: String, selectedRange: NSRange) {
        owner?.textDocumentProxy.setMarkedText(text, selectedRange: selectedRange)
        activeMark = text
        if let proxy = owner?.textDocumentProxy {
            markContext = (proxy.documentContextBeforeInput ?? "", proxy.documentContextAfterInput ?? "")
        } else { markContext = nil }
    }
    func unmarkText() {
        owner?.textDocumentProxy.unmarkText()
        activeMark = nil
        markContext = nil
    }
    func insertText(_ text: String) {
        owner?.textDocumentProxy.insertText(text)
        activeMark = nil
        markContext = nil
    }
    func deleteBackward() {
        owner?.textDocumentProxy.deleteBackward()
        activeMark = nil
        markContext = nil
    }
    func adjustTextPosition(byCharacterOffset offset: Int) {
        owner?.textDocumentProxy.adjustTextPosition(byCharacterOffset: offset)
        activeMark = nil
        markContext = nil
    }
}

/// Offline Nepali keyboard.
///
/// The keys are created once and kept on screen. A keystroke crosses into the
/// engine once, then updates only the labels that changed, so a finger already
/// down on a key never loses that key to a redraw.
final class KeyboardViewController: UIInputViewController {
    private enum Shift { case automatic, on, off, locked }
    private enum Page { case letters, symbols, moreSymbols, directPunctuation }

    /// Undo and Redo of typing. Off in a public release until the trial on a real iPhone has passed
    /// (openspec: phone-undo-redo). With it off no history is kept.
    static let undoRedoInBuild = (Bundle.main.object(forInfoDictionaryKey: "NepTypeUndoRedo") as? String) == "1"
    private var undoRedoOn: Bool { testUndoRedo ?? Self.undoRedoInBuild }

    // MARK: Test hooks. Test hosts inject an editor without enabling an IME.
    var testUndoRedo: Bool?
    /// Whether a history is kept, and what the bar could offer from it.
    var testHistory: (known: Bool, undo: Bool, redo: Bool) { (recorder.history.known, recorder.history.canUndo, recorder.history.canRedo) }
    var testEditor: NepTypeDocumentEditing?
    var testLiteralField: Bool?
    var testAutoCapitalization: UITextAutocapitalizationType?
    var testAutocorrection: UITextAutocorrectionType?
    var testHasComposition: Bool { session.isComposing }
    /// The height the keyboard asks iOS for, including the number row when it is on.
    var testPreferredHeight: CGFloat { preferredHeight?.constant ?? keyLayout.height }
    /// Test hosts make each background conversion take this long, as on a slow phone.
    var testConversionDelay: TimeInterval = 0
    var testConverting: Bool { !pendingLetters.isEmpty }
    /// Brings the suggestions up to date now, for checks that read them right after a key.
    func testFinishConversion() { showConversion() }
    /// Test hosts run through many fields at once; they opt out of the grace
    /// period in which a host callback is assumed to echo our own edit.
    var testOwnEditGrace: TimeInterval?
    var testFullAccess: Bool?
    var testKeyTapSettings: KeyTapSettings?
    var testKeyboardDays: KeyboardDays?
    var testUpdateNotice: UpdateNotice?
    /// Test hosts can slow, replace or fail swipe decoding to exercise stale and failure paths.
    var testSwipeDelay: TimeInterval = 0
    var testSwipeOverride: (([CGPoint], [SwipeKey], String) -> [String])?
    var testSwipeFails = false
    /// Set before the view loads: a list of words of its own.
    var testMyWords: MyWords?
    /// A list of shortcuts of its own.
    var testShortcuts: Shortcuts? { didSet { shortcuts = testShortcuts ?? .shared(); loadShortcuts(); updateKeyboard() } }
    var testShortcutsAllowed: Bool?
    /// The day the dates of shortcuts are for.
    var testNow: Date?
    private(set) var testSwipeWarmCount = 0
    private(set) var testSwipeDecodeCount = 0
    var testSwipedWord: String? { swiped?.choice.text }
    var testSwipeChoices: [SwipeChoice] { swiped.map { [$0.choice] + $0.others } ?? [] }
    /// What the learned words were told, as "roman value pick" or "roman value use".
    var testLearnReports: [String] = []
    var testSwipeEligible: Bool { swipeEligible }
    /// Takes the place of the mailbox, and says whether the report was saved.
    var testSaveReport: (([String: String]) -> Bool)?
    /// Only with Full Access; nil otherwise.
    private var keyboardDays: KeyboardDays?
    func testChangePage(by offset: Int) { changeCandidatePage(by: offset) }
    func testMoveCursor(_ direction: Int) { moveCursor(direction) }
    /// Reads the learned words again, as when the keyboard starts; `forget` clears them first.
    func testReloadLearned(forget: Bool = false) {
        if forget { learned.reset() }
        learned = LearnedChoices(key: Self.learnedKey, savedKey: Self.spellingsKey, pendingKey: Self.pendingSpellingsKey)
        InputSession.learned = learned.preferences
    }
    var testChangingHistory: Bool { replacingWord }
    func testReset() {
        recorder.history.reset()
        forgetComposition()
        correctionRestore = nil
        englishComposition = ""
        englishCompositionEditor = nil
        englishCompositionDocument = nil
        suppressedEnglishWords = []
        correctionDismissed = false
        tapped = nil
        englishWord = nil
        swiped = nil
        swipedUse = nil
        swipeRequest += 1
        invalidateLineState()
        stopCursor()
        shift = .automatic
        lastShiftTap = 0
        lastSpaceTap = 0
        updateKeyboard()
    }
    /// Set before the view loads: voice typing with a stand-in for the app.
    var testVoice: VoiceKeyboard?
    /// The field as voice typing sees it, for hosts without a real proxy.
    var testVoiceAllowed: Bool?
    var testVoiceTraits: String?
    /// Whether this iPhone has a home button, which decides how the voice panel says to come back.
    var testHomeButton: Bool?
    /// The size iOS gives for the whole screen, which does not turn with the phone.
    var testScreen: CGSize?
    var testOpenApp: ((URL, @escaping (Bool) -> Void) -> Void)?
    /// Setting either starts the paste offer afresh, as on a new install.
    var testClipboard: NepTypeClipboard? { didSet { pasteOffer = nil } }
    var testPasteDefaults: UserDefaults? { didSet { pasteOffer = nil } }
    /// Reads the clipboard's state again, as when the keyboard appears.
    func testRefreshPaste() { refreshPasteOffer(); updateKeyboard() }

    // MARK: Typing state
    /// The word being typed, with every letter converted. Reading it waits for letters still being
    /// converted, so Space or a suggestion never acts on an older word. Code that runs on every
    /// letter reads `isComposing`, `shownText` and `convertedSession` instead, which never wait.
    private var session: InputSession {
        get { finishConversion(); return convertedSession }
        set { finishConversion(); convertedSession = newValue }
    }
    /// The word as last converted, without `pendingLetters`.
    private var convertedSession: InputSession = {
        var session = InputSession()
        session.setLanguage(KeyboardViewController.savedMode.language)
        return session
    }()
    /// Letters already in the text field but not converted yet, in the order typed.
    private var pendingLetters = ""
    /// The lookup now running and the letters it converts. It always starts from `convertedSession`
    /// as it is now: whatever changes that word or clears the letters drops the lookup.
    private var conversion: (letters: String, work: DispatchWorkItem, result: Converted)?
    /// Written by the lookup before it ends, and read only after that.
    private final class Converted: @unchecked Sendable { var session: InputSession? }
    private static let conversionQueue = DispatchQueue(label: "app.neptype.conversion", qos: .userInteractive)
    private var isComposing: Bool { !pendingLetters.isEmpty || convertedSession.isComposing }
    /// What the text field shows for the word.
    private var shownText: String { pendingLetters.isEmpty ? convertedSession.composingText : convertedSession.roman + pendingLetters }
    private var shift = Shift.automatic
    private var lastShiftTap: TimeInterval = 0
    private var page = Page.letters
    private var mode = KeyboardViewController.savedMode
    /// The keys type Nepali letters themselves, with no Roman conversion.
    private var typesDirectly: Bool {
        mode == .traditional && !literalField
    }
    private var directPage: NepaliKeyLayout.Layer? {
        guard typesDirectly else { return nil }
        switch page {
        case .letters: return uppercase ? .shifted : .letters
        case .symbols: return .symbols
        case .directPunctuation: return .supplemental
        case .moreSymbols: return nil
        }
    }
    private var directRows: [NepaliKeyLayout.Layer: [[NativeKeyButton]]] = [:]
    private var shownDirectPage: NepaliKeyLayout.Layer?
    private var orderedCandidates: [String] = []
    /// Whole words for the unfinished letters. Only a tap writes one, never Space.
    private var completions: [String] = []
    private var completionLookup: DispatchWorkItem?
    /// Counts changes to the word being typed.
    private var completionRequest = 0
    private static let completionQueue = DispatchQueue(label: "app.neptype.completions", qos: .userInitiated)
    /// The last completion tapped, and the session before it, while the caret stays beside the word.
    /// `seen` once the host has reported the word: for a moment after an edit it reports older text.
    private var tapped: (word: TappedCompletion, session: InputSession, document: UUID?, seen: Bool)?
    private var candidatePage = 0
    /// A spelling picked by paging. Nil means the first suggestion is accepted.
    private var pagedChoice: String?
    /// A suggestion tap added the space after its word.
    private var automaticSpace = false
    private var lastSpaceTap: TimeInterval = 0
    /// A finished word the caret touches, with other spellings for it.
    private var caretWord: WordAtCaret?
    private var caretChoices: [String] = []
    /// "।", with any space before it, and "." while the caret is right after one of them, the written one first.
    private var fullStopChoices: [String] = []
    /// Set while the text before the caret ends with a shortcut just typed: that text stays as it was
    /// saved, so nothing takes a word of it back or offers another spelling for it.
    private struct ShortcutEnd {
        let tail: String
        let editor: NepTypeDocumentEditing
        let document: UUID?
        /// The text after the caret, once the host has reported the shortcut: for a moment after an edit
        /// it reports older text.
        var after: String?
    }
    private var shortcutEnd: ShortcutEnd?
    /// The word being typed began right at the end of a shortcut.
    private var wordFollowsShortcut = false
    /// English mode: the word right before the caret and words to replace it with.
    private var englishWord: EnglishWord?
    /// A word inserted by a swipe, with alternatives while the caret stays right after it.
    private struct SwipedWord {
        let choice: SwipeChoice
        let others: [SwipeChoice]
        let editor: NepTypeDocumentEditing
        let document: UUID
        /// The session right before the word, for another choice in its place. Nil in English mode.
        let before: InputSession?
        var seen: Bool
        var page: Int
    }
    private var swiped: SwipedWord?
    /// A word a swipe wrote by itself. Going on to the next key or swipe says it was right.
    private var swipedUse: (choice: SwipeChoice, editor: NepTypeDocumentEditing, document: UUID)?
    private var swipeRequest = 0
    private var swipeEligible = false
    private var selectionActive = false
    private var swipeWarmed: Set<TypingLanguage> = []
    private var swipeWarmPending: Set<TypingLanguage> = []
    private var touchEditor: NepTypeDocumentEditing?
    private var touchDocument: UUID?
    private var touchPage: Page?
    private var touchMode: TypingMode?
    private var observedFieldEditor: NepTypeDocumentEditing?
    private var observedFieldDocument: UUID?
    private static let swipeQueue = DispatchQueue(label: "app.neptype.swipe", qos: .userInteractive)
    private static let swipeLog = Logger(subsystem: "app.neptype.keyboard", category: "swipe")
    private var replacingWord = false
    /// A chevron tap made while a word was being replaced, run once the replacement ends (#223).
    private var toggleAfterReplacing = false
    /// Keys pressed while a finished word is being taken up, in order.
    private var heldKeys: [() -> Void]?
    /// The same keys once the word is taken up, to run when that edit is over.
    private var keysAfterReplacing: [() -> Void] = []
    /// The line break of a Return that finished a word, and keys pressed after it, in order.
    private var returnQueue: [() -> Void]?
    /// The field that Return was pressed in.
    private var returnField: (editor: NepTypeDocumentEditing, document: UUID?)?
    /// The word being typed continues one already in the text, and more text follows it.
    private var textFollowsWord = false
    /// A finished word right after the one being typed, and the two read as one word.
    private var joinedWord: (after: String, value: String)?
    private var pendingCursor = 0
    private var pendingLines = 0
    private var lineColumn: CGFloat?
    private var lineMove: LineMove?
    private var lineMoveText: (String, String)?
    private var lineMoveWaits = 0
    private var hostGivesText = false
    private var caretJump: CaretJump?
    private var countsLetters: (document: UUID?, value: Bool?) = (nil, nil)
    private var cursorRest = 0
    private var cursorEnding = false
    private var cursorStepper: Timer?
    /// Roman typed for words committed this session. Memory only, never stored.
    private var typedRoman: [String: String] = [:]
    /// Learned word choices. The engine owns the rule and the order; this only stores
    /// its table on the phone. The two older keys are imported once, then removed.
    private lazy var learned = LearnedChoices(key: Self.learnedKey, savedKey: Self.spellingsKey, pendingKey: Self.pendingSpellingsKey)
    /// The person's own words, read each time the keyboard appears.
    private lazy var myWords = testMyWords ?? MyWords.shared()
    private lazy var shortcuts = Shortcuts.shared()
    /// Counts changes to the list, so an English lookup from before one is not used after it.
    private var myWordsVersion = 0
    static let learnedKey = "neptype.keyboard.learned.v1"
    static let spellingsKey = "neptype.keyboard.spellings.v2"
    static let pendingSpellingsKey = "neptype.keyboard.spellings.pending"
    /// The last chosen mode other than English.
    static let nepaliModeKey = "neptype.keyboard.nepaliMode"
    /// Whether the person last chose English. iOS reloads the keyboard often, so a new keyboard
    /// starts in the mode last picked (issue #19). Literal fields never change it.
    static let englishKey = "neptype.keyboard.english"
    static var savedMode: TypingMode {
        if UserDefaults.standard.bool(forKey: englishKey) { return .english }
        return UserDefaults.standard.string(forKey: nepaliModeKey).flatMap(TypingMode.init(rawValue:)) ?? .nepali
    }
    /// Whether the enlarged letter shows above a pressed key. On until turned off (issue #88).
    static let keyPreviewKey = "neptype.keyboard.keyPreview"
    static var savedKeyPreview: Bool {
        (UserDefaults.standard.object(forKey: keyPreviewKey) as? Bool) ?? true
    }
    /// iOS's own Show Lowercase Keys, which keyboards cannot read. Off keeps capitals drawn on the
    /// letter keys (issue #316); what they type still follows Shift.
    static let showLowercaseKeysKey = "neptype.keyboard.showLowercaseKeys"
    static var savedShowLowercaseKeys: Bool {
        (UserDefaults.standard.object(forKey: showLowercaseKeysKey) as? Bool) ?? true
    }
    /// Automatic English correction in English and Nepali + EN; absent reads on.
    static let autoCorrectEnglishKey = "neptype.keyboard.autoCorrectEnglish"
    static var savedAutoCorrectEnglish: Bool {
        (UserDefaults.standard.object(forKey: autoCorrectEnglishKey) as? Bool) ?? true
    }
    /// Local glide-typing switch for every mode except Traditional, on by default.
    static let swipeTypingKey = "neptype.keyboard.swipeTyping"
    static var savedSwipeTyping: Bool {
        (UserDefaults.standard.object(forKey: swipeTypingKey) as? Bool) ?? true
    }
    /// "Space before ।", off until the person turns it on.
    static let purnabiramSpaceKey = "neptype.keyboard.purnabiramSpace"
    static var savedPurnabiramSpace: Bool { UserDefaults.standard.object(forKey: purnabiramSpaceKey) as? Bool ?? false }
    /// Digit keys above the letters, off until the person turns them on.
    static let numberRowKey = "neptype.keyboard.numberRow"
    static var savedNumberRow: Bool {
        (UserDefaults.standard.object(forKey: numberRowKey) as? Bool) ?? false
    }

    // MARK: Ownership of the marked word
    private var editingDocument = false
    private var lastOwnEdit: TimeInterval = -.infinity
    private var compositionDocumentID: UUID?
    private var compositionEditor: NepTypeDocumentEditing?
    /// Whether this host reports the marked word as text before the caret.
    private var contextShowsMark = false
    private lazy var proxyEditor: NepTypeDocumentEditing = ProxyEditor(self)
    private let recorder = EditRecorder()
    /// One for each editor, as the word being typed is compared by its editor. Only tests have more than one.
    private var recordingEditors: [RecordingEditor] = []
    private var editor: NepTypeDocumentEditing {
        let base = testEditor ?? proxyEditor
        guard undoRedoOn else { return base }
        if let known = recordingEditors.first(where: { $0.base === base }) { return known }
        let made = RecordingEditor(base, recorder)
        recordingEditors.append(made)
        return made
    }

    // MARK: English composition and automatic correction
    private struct CorrectionRestore {
        let original: String
        let corrected: String
        var boundary: String
        let editor: NepTypeDocumentEditing
        let document: UUID?
        /// Tapping the correction added its space, so the next Space is the person's first.
        var addedSpace = false
        var span: String { corrected + boundary }
    }
    private enum OwnedMarkState { case intact, lost, changed, selection, otherDocument }
    private enum BoundaryOutcome { case handled, blocked, literal }
    private struct PendingCorrection {
        let typed: String
        let correction: String
        let runnerUp: String?
        let bestNepali: String?
    }
    private struct EnglishLookupKey: Equatable {
        let before: String
        let after: String
        let mode: String
        let clipped: Bool
        let startKnown: Bool
        let inside: Bool
        let written: String?
        let myWords: Int
    }

    /// The Roman word English mode keeps as marked text until a boundary or choice.
    private var englishComposition = ""
    private var englishCompositionEditor: NepTypeDocumentEditing?
    private var englishCompositionDocument: UUID?
    /// The corrected word plus at most one trailing boundary kept marked while restore is offered.
    private var correctionRestore: CorrectionRestore?
    /// Typed words restored this session; automatic correction will not fire for them again.
    private var suppressedEnglishWords: Set<String> = []
    private var correctionDismissed = false
    /// Backtick parity for the current line, seeded on field/caret/context changes and tracked on edits.
    private var lineState = LineState()
    private var lineStateDirty = true
    private var lineStateEditor: NepTypeDocumentEditing?
    private var lineStateDocument: UUID?
    private var englishLookupCache: (key: EnglishLookupKey, result: EnglishWord?)?

    private var hostAutocorrectionOff: Bool { (testAutocorrection ?? textDocumentProxy.autocorrectionType) == .no }

    private func invalidateLineState() {
        lineStateDirty = true
        lineStateEditor = nil
        lineStateDocument = nil
        englishLookupCache = nil
    }

    /// The text before the caret with the keyboard's own uncommitted word included exactly once.
    private func contextBeforeIncludingOwned() -> String? {
        guard let host = editor.contextBefore else { return nil }
        var before = host
        if !englishComposition.isEmpty {
            if !before.hasSuffix(englishComposition) { before += englishComposition }
        } else if let restore = correctionRestore {
            let span = restore.span
            if !span.isEmpty, !before.hasSuffix(span) { before += span }
        } else if isComposing {
            let prefix = String(shownText.dropLast(convertedSession.tail))
            if !prefix.isEmpty, !before.hasSuffix(prefix) { before += prefix }
        }
        return before
    }

    /// The text after the caret with any uncommitted suffix included once.
    private func contextAfterIncludingOwned() -> String {
        var after = editor.contextAfter ?? ""
        if isComposing {
            let suffix = String(shownText.suffix(convertedSession.tail))
            if !suffix.isEmpty, !after.hasPrefix(suffix) { after = suffix + after }
        }
        return after
    }

    /// Seeds line parity from the available context; re-seeds on field/document/caret/external change.
    @discardableResult
    private func ensureLineState(before: String? = nil) -> LineState {
        if lineStateDirty || !lineState.startKnown || lineStateEditor !== editor || lineStateDocument != editor.documentIdentifier {
            let context = before ?? contextBeforeIncludingOwned() ?? ""
            lineState = Transliterator().seedLineState(before: context, clippedBefore: false)
            lineStateDirty = false
            lineStateEditor = editor
            lineStateDocument = editor.documentIdentifier
            englishLookupCache = nil
        }
        return lineState
    }

    /// Adds characters the keyboard itself is committing or composing to tracked line parity.
    /// Only backticks and line breaks change parity, so ordinary letters stay cheap.
    private func appendTrackedLine(_ text: String) {
        guard text.unicodeScalars.contains(where: { $0 == "`" || $0 == "\n" || $0 == "\r" }) else { return }
        let current = ensureLineState()
        lineState = Transliterator().lineState(current, appending: text)
    }

    /// Removes one character the keyboard itself deleted from tracked line parity.
    private func backspaceTrackedLine(_ removed: Character?) {
        guard let removed, removed == "`" || removed == "\n" || removed == "\r" else { return }
        let current = ensureLineState()
        lineState = Transliterator().lineState(current, backspace: removed)
    }

    private func ownedMarkState(expected: String, editor expectedEditor: NepTypeDocumentEditing?, document expectedDocument: UUID?) -> OwnedMarkState {
        if editor.hasSelection { return .selection }
        if expectedEditor !== editor || expectedDocument != editor.documentIdentifier { return .otherDocument }
        if let actual = editor.markedText {
            if actual == expected { return .intact }
            return actual.isEmpty ? .lost : .changed
        }
        // When the host cannot confirm the marked span (or its context changed), never
        // assume it is still ours: fail closed without rewriting host text.
        return .lost
    }
    private func englishMarkState() -> OwnedMarkState {
        ownedMarkState(expected: englishComposition, editor: englishCompositionEditor, document: englishCompositionDocument)
    }
    private func restoreMarkState() -> OwnedMarkState {
        guard let restore = correctionRestore else { return .lost }
        return ownedMarkState(expected: restore.span, editor: restore.editor, document: restore.document)
    }

    private func clearEnglishComposition() {
        englishComposition = ""
        englishCompositionEditor = nil
        englishCompositionDocument = nil
        correctionDismissed = false
    }
    /// Drops the restore offer; an intact marked span is released without rewriting text.
    private func clearRestore() {
        guard correctionRestore != nil else { return }
        switch restoreMarkState() {
        case .intact, .lost: edit { editor.unmarkText() }
        case .changed, .selection, .otherDocument: break
        }
        correctionRestore = nil
    }

    /// Keeps owned state honest without ever writing or deleting host text.
    private func reconcileOwnedState() {
        if correctionRestore != nil {
            if !Self.savedAutoCorrectEnglish || literalField || hostAutocorrectionOff || restoreMarkState() != .intact {
                clearRestore()
            }
        }
        if !englishComposition.isEmpty {
            let state = englishMarkState()
            if literalField || hostAutocorrectionOff || englishCompositionEditor !== editor
                || englishCompositionDocument != editor.documentIdentifier {
                clearEnglishComposition()
            } else if state == .lost {
                edit { editor.unmarkText() }
                clearEnglishComposition()
            } else if state != .intact {
                clearEnglishComposition()
            }
        }
    }

    private func refreshMarkedEnglish() {
        let text = englishComposition
        edit {
            editor.setMarkedText(text, selectedRange: NSRange(location: text.utf16.count, length: 0))
            if text.isEmpty { editor.unmarkText() }
        }
    }

    /// English and Nepali + EN suggestions/corrections for the current owned word, including it once.
    private func englishLookup(literal: Bool) -> EnglishWord? {
        guard !literal, !replacingWord else { return nil }
        let language = convertedSession.language
        guard language == .english || language == .nepali else { return nil }
        if hostAutocorrectionOff && language != .english { return nil }
        if language == .english {
            if correctionRestore != nil { return nil }
        } else {
            guard Self.savedAutoCorrectEnglish, isComposing, convertedSession.tail == 0 else { return nil }
        }
        let displayBefore = contextBeforeIncludingOwned() ?? ""
        let after = contextAfterIncludingOwned()
        let line = ensureLineState(before: displayBefore)
        var before = displayBefore
        let substitutedRomanContext = language == .nepali && isComposing && !convertedSession.context.isEmpty
        if substitutedRomanContext {
            // The host holds the converted Devanagari text; give the engine the recent Roman
            // words of this composition so Nepali context evidence can protect the new word.
            let prefix = String(shownText.dropLast(convertedSession.tail))
            before = convertedSession.context.joined(separator: " ") + (prefix.isEmpty ? "" : " " + prefix)
        }
        // A word typed right after a shortcut is a word of its own.
        let own = language == .english ? englishComposition : String(shownText.dropLast(convertedSession.tail))
        if wordFollowsShortcut, !own.isEmpty, before.hasSuffix(own) { before = before.dropLast(own.count) + " " + own }
        // Preserve freshly seeded visible parity when Roman context replaces host text.
        let engineLine = substitutedRomanContext && !line.startKnown ? LineState(startKnown: true, inside: line.inside) : line
        // What this session writes for the word: the engine offers English beside it only when that is the word itself.
        let written = language == .nepali ? convertedSession.candidates.first : nil
        let key = EnglishLookupKey(before: before, after: after, mode: language.rawValue, clipped: false, startKnown: engineLine.startKnown, inside: engineLine.inside, written: written, myWords: myWordsVersion)
        if let cached = englishLookupCache, cached.key == key { return cached.result }
        let result = Transliterator().englishSuggestions(before: before, after: after, mode: language, clippedBefore: false, lineState: engineLine, written: written)
        englishLookupCache = (key, result)
        return result
    }

    private func pendingCorrection(validateMark: Bool = true) -> PendingCorrection? {
        guard Self.savedAutoCorrectEnglish, !literalField, !hostAutocorrectionOff, !replacingWord, !editor.hasSelection,
              let word = englishWord, let correction = word.correction else { return nil }
        let language = convertedSession.language
        switch language {
        case .english:
            guard !englishComposition.isEmpty, !correctionDismissed, word.word == englishComposition,
                  !suppressedEnglishWords.contains(word.word.lowercased()) else { return nil }
            if validateMark, englishMarkState() != .intact { return nil }
            let runnerUp = word.suggestions.first { $0 != correction && $0 != word.word }
            return PendingCorrection(typed: word.word, correction: correction, runnerUp: runnerUp, bestNepali: nil)
        case .nepali:
            guard isComposing, convertedSession.tail == 0, !correctionDismissed else { return nil }
            let typed = convertedSession.roman
            guard word.word == typed, !suppressedEnglishWords.contains(typed.lowercased()),
                  !suppressedEnglishWords.contains(word.word.lowercased()) else { return nil }
            if validateMark,
               ownedMarkState(expected: shownText, editor: compositionEditor, document: compositionDocumentID) != .intact { return nil }
            let best = orderedCandidates.first { $0 != typed } ?? convertedSession.candidates.first { $0 != typed }
            return PendingCorrection(typed: typed, correction: correction, runnerUp: nil, bestNepali: best)
        default:
            return nil
        }
    }

    private func refreshEnglishForBoundary() {
        if isComposing { finishConversion() }
        updateEnglishWord(literal: literalField)
    }

    /// Applies a pending correction over the owned marked span and keeps correction + boundary marked for restore.
    private func applyPendingCorrection(_ pending: PendingCorrection, boundary: String, moveCaretAfter: Bool = true) {
        let owner = editor
        let document = owner.documentIdentifier
        appendTrackedLine(boundary)
        let span = pending.correction + boundary
        correctionRestore = nil
        edit(corrects: true) { editor.setMarkedText(span, selectedRange: NSRange(location: span.utf16.count, length: 0)) }
        let restore = CorrectionRestore(original: pending.typed, corrected: pending.correction, boundary: boundary, editor: owner, document: document)
        forgetComposition()
        correctionRestore = restore
        englishWord = nil
        tapped = nil
        automaticSpace = false
        correctionDismissed = false
    }

    private func commitEnglishComposition(boundary: String) {
        let text = englishComposition + boundary
        appendTrackedLine(boundary)
        edit { editor.insertText(text) }
        clearEnglishComposition()
        clearRestore()
        tapped = nil
        automaticSpace = false
    }

    /// Applies a boundary to English marked composition or commits it as typed, failing closed on loss.
    private func handleEnglishBoundary(_ boundary: String) -> BoundaryOutcome {
        guard !englishComposition.isEmpty else { return .literal }
        switch englishMarkState() {
        case .intact:
            refreshEnglishForBoundary()
            if let pending = pendingCorrection() {
                applyPendingCorrection(pending, boundary: boundary)
                return .handled
            }
            commitEnglishComposition(boundary: boundary)
            return .handled
        case .lost:
            // If the host committed or still holds our marked word without reporting it,
            // release that span as typed before inserting the boundary literally.
            edit { editor.unmarkText() }
            clearEnglishComposition()
            clearRestore()
            return .literal
        case .otherDocument:
            clearEnglishComposition()
            clearRestore()
            return .literal
        case .changed, .selection:
            clearEnglishComposition()
            clearRestore()
            return .blocked
        }
    }

    /// Commits an active English word (corrected when safe) without the newline, so Return
    /// can send the line break in its own insert (#258).
    private func commitEnglishForReturn() {
        guard !englishComposition.isEmpty else { return }
        switch englishMarkState() {
        case .intact:
            refreshEnglishForBoundary()
            let word = pendingCorrection()?.correction ?? englishComposition
            edit { editor.insertText(word) }
        case .lost:
            // Release a span the host still holds (no-op when already committed).
            edit { editor.unmarkText() }
        case .otherDocument, .changed, .selection:
            break
        }
        clearEnglishComposition()
        clearRestore()
        englishWord = nil
        tapped = nil
        automaticSpace = false
        correctionDismissed = false
    }

    /// Sends the line break on its own turn, never joined with the word before it (#258).
    private func queueReturnNewline() {
        if returnQueue == nil { returnQueue = []; returnField = (editor, editor.documentIdentifier) }
        returnQueue?.insert({ [weak self] in
            guard let self else { return }
            // The line break belongs to the word it finished.
            self.joinStep()
            self.edit(typed: "\n") { self.editor.insertText("\n") }
            self.updateKeyboard()
        }, at: 0)
        updateKeyboard()
        scheduleReturnQueue()
    }

    /// Applies a pending English correction in Nepali + EN, if one is active and ownership holds.
    private func handleSessionPendingBoundary(_ boundary: String) -> BoundaryOutcome? {
        guard Self.savedAutoCorrectEnglish, !literalField, !hostAutocorrectionOff, !replacingWord,
              convertedSession.language == .nepali else { return nil }
        if isComposing { finishConversion() }
        guard isComposing else { return nil }
        updateEnglishWord(literal: false)
        guard let pending = pendingCorrection(validateMark: false) else { return nil }
        switch ownedMarkState(expected: shownText, editor: compositionEditor, document: compositionDocumentID) {
        case .intact:
            applyPendingCorrection(pending, boundary: boundary)
            return .handled
        case .lost:
            edit { editor.unmarkText() }
            forgetComposition()
            return .literal
        case .otherDocument:
            forgetComposition()
            return .literal
        case .changed, .selection:
            forgetComposition()
            return .blocked
        }
    }

    /// Releases a previous marked restore span before a boundary or next word.
    private func releaseRestoreForBoundary() -> Bool {
        guard correctionRestore != nil else { return true }
        switch restoreMarkState() {
        case .intact:
            if literalField || hostAutocorrectionOff {
                // Never write the restored span into a protected field.
                edit { editor.unmarkText() }
            } else if let restore = correctionRestore {
                // Commit the intact span through insertText so the host ends the marked
                // range before the next key marks or inserts text in the same turn.
                edit { editor.insertText(restore.span) }
            }
            correctionRestore = nil
            return true
        case .changed, .selection:
            correctionRestore = nil
            return false
        case .lost:
            edit { editor.unmarkText() }
            correctionRestore = nil
            return true
        case .otherDocument:
            correctionRestore = nil
            return true
        }
    }

    /// Restores the original typed word over the marked corrected span with one insertText.
    private func restoreCorrectedWord() {
        guard let restore = correctionRestore else { return }
        guard restoreMarkState() == .intact else {
            clearRestore()
            updateKeyboard()
            return
        }
        correctionRestore = nil
        let restored = restore.original + (restore.boundary == " " ? "" : restore.boundary)
        edit { editor.insertText(restored) }
        suppressedEnglishWords.insert(restore.original.lowercased())
        automaticSpace = false
        lastSpaceTap = 0
        englishWord = nil
        tapped = nil
        shift = shift == .locked ? .locked : .automatic
        updateKeyboard()
    }

    private func insertLiteralCharacter(_ value: String) {
        let wasComposing = isComposing || !englishComposition.isEmpty
        if !englishComposition.isEmpty { clearEnglishComposition() }
        if wasComposing { forgetComposition() }
        appendTrackedLine(value)
        edit(typed: value) { editor.insertText(value) }
        tapped = nil
        automaticSpace = false
    }

    // MARK: Views
    private var viewsReady = false
    private var preferredHeight: NSLayoutConstraint!
    private var barHeight: NSLayoutConstraint!
    private var keyLayout = KeyLayout.standard
    private let predictions = UIStackView()
    private var predictionButtons: [PredictionButton] = []
    private var predictionCells: [UIView] = []
    /// A compact undo pill centered on the full bar while an automatic correction can be restored.
    private let restoreChip = PredictionButton(type: .custom)
    /// Shown in the suggestion bar when it has no words: the typing mode, tap to switch.
    private let modeButton = UIButton(type: .custom)
    /// While the bar has words: the short mode name and ⇄ at its start, so the switch stays in reach.
    private let modeChip = UIButton(type: .custom)
    private lazy var modeChipWidth = modeChip.widthAnchor.constraint(equalToConstant: 64)
    /// Opens the keyboard's settings. Like the mode name, it gives its room to suggestions.
    private let settingsButton = NativeKeyButton(type: .custom)
    /// On the gear while the app has noted a newer version.
    private let updateDot = UIView()
    /// "Paste" at the start of the idle bar after something new was copied (#208).
    private let pasteButton = UIButton(type: .custom)
    /// Undo and Redo of typing, at the start of the idle bar (#389).
    private let undoButton = NativeKeyButton(type: .custom)
    private let redoButton = NativeKeyButton(type: .custom)
    private let shortcutStrip = ShortcutStrip()
    /// Where the shortcuts begin: after the mode chip, after Redo, or after the word English of a literal field.
    private var stripStarts: [NSLayoutConstraint] = []
    private var stripEnds: [NSLayoutConstraint] = []
    /// Undo is at the start of the bar, or after the mode chip while the shortcuts are shown.
    private var historyStarts: [NSLayoutConstraint] = []
    private var modeAtStart: NSLayoutConstraint!
    /// The room each mode's full name takes.
    private var modeNameWidths: [String: CGFloat] = [:]
    private var pasteOffer: PasteOffer?
    /// Something copied lately can be offered; the bar shows it only while idle.
    private var pasteReady = false
    private var pasteExpiry: DispatchWorkItem?
    private var clipboard: NepTypeClipboard { testClipboard ?? UIPasteboard.general }
    private var dividers: [UIView] = []
    private let moreButton = NativeKeyButton(type: .custom)
    /// The emoji the word Space would write names, after its spellings. Tapping it replaces the word.
    private let emojiSuggestion = PredictionButton(type: .custom)
    /// The same emoji in the last suggestion cell, used when no suggestion fills it, so it sits next to the words.
    private let cellEmoji = PredictionButton(type: .custom)
    private var suggestedEmoji: String?
    private var barWidth: CGFloat = 0
    /// The last word looked up and its emoji, so a redraw does not ask the engine again.
    private var emojiLookup: (word: String, emoji: String?)?
    private(set) var candidatePanel: CandidatePanel?
    private let spaceIndicator = UILabel()
    private let grid = KeyGridView()
    private var oneHanded = OneHanded.saved()
    private lazy var gridLeading = grid.leadingAnchor.constraint(equalTo: view.leadingAnchor)
    private lazy var gridTrailing = grid.trailingAnchor.constraint(equalTo: view.trailingAnchor)
    /// In the empty space beside one-handed keys.
    private let fullWidthButton = UIButton(type: .custom)
    private var keysHidden = false
    private var pages: [Page: [[NativeKeyButton]]] = [:]
    /// Built once; shown above the letters only while the setting is on.
    private var numberRowButtons: [NativeKeyButton] = []
    private var shownNumberRow: Bool?
    private var bottomRow: [NativeKeyButton] = []
    private var bottomRowHasGlobe: Bool?
    private(set) lazy var voice = testVoice ?? VoiceKeyboard(app: VoiceAppPort())
    private(set) var voicePanel: VoicePanel?
    private let voiceBar = VoiceBar()
    /// Last in the bar, away from Space, and in the same place while suggestions come and go.
    private let voiceKey = NativeKeyButton(type: .custom)
    private lazy var directStopButton = key("।", label: "।", kind: .character, action: #selector(typeDirectStop(_:)))
    private var shownPage: Page?
    /// The case drawn on the letter keys, and the case they type, which is what Shift shows.
    private var shownUppercase: Bool?
    private var typesUppercase = false
    private var showLowercaseKeys = KeyboardViewController.savedShowLowercaseKeys
    private var numbersButton: NativeKeyButton!
    private weak var shiftButton: NativeKeyButton?
    private var deleteTimer: Timer?
    let keyTaps = KeyTaps()
    private var emojiButton: NativeKeyButton!
    private(set) var emojiPanel: EmojiPanel?
    private(set) var settingsPanel: SettingsPanel?
    private(set) var reportPanel: ReportPanel?
    private(set) var addWordPanel: AddWordPanel?

    override func viewDidLoad() {
        super.viewDidLoad()
        // Load dictionary metadata before the first key rather than during it.
        InputSession.purnabiramSpace = Self.savedPurnabiramSpace
        InputSession.learned = learned.preferences
        loadMyWords()
        loadShortcuts()
        DispatchQueue.global(qos: .userInitiated).async { var warm = InputSession(); _ = warm.append("namaste") }
        // Build everything first. Asking UIKit for the host's traits or sizing
        // can lay out this view or deliver a host change before this returns.
        preferredHeight = view.heightAnchor.constraint(equalToConstant: keyLayout.height)
        preferredHeight.priority = .init(999)
        buildBar()
        buildGrid()
        voice.host = self
        voice.hintWaits = { [weak self] in self?.pasteReady ?? false }
        for (name, left) in [(NSNotification.Name.NSExtensionHostWillResignActive, true), (.NSExtensionHostDidEnterBackground, true), (.NSExtensionHostDidBecomeActive, false)] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { left ? self?.voice.hostLeft() : self?.voice.hostReturned() }
            }
        }
        viewsReady = true
        use(currentLayout(width: 0))
        // All but clear, so iOS's own rounded keyboard panel shows behind the keys. Not fully clear:
        // iOS sends a keyboard no touches where nothing is drawn, so only the lines of the gear and ✕ would respond.
        view.backgroundColor = UIColor(white: 0, alpha: 0.01)
        preferredHeight.isActive = true
        inputView?.allowsSelfSizing = true
        updateKeyboard()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        loadMyWords()
        loadShortcuts()
        shortcutStrip.toStart()
        // The switches may have been flipped in another app's copy of the keyboard.
        InputSession.purnabiramSpace = Self.savedPurnabiramSpace
        showLowercaseKeys = Self.savedShowLowercaseKeys
        oneHanded = .saved()
        applyKeyboardHeight()
        shownPage = nil
        shownNumberRow = nil
        directRows.removeAll()
        placeKeys()
        observedFieldEditor = editor
        observedFieldDocument = editor.documentIdentifier
        recorder.history.reset()
        swipeRequest += 1
        swiped = nil
        swipedUse = nil
        refreshKeyTaps()
        refreshUpdateNotice()
        refreshPasteOffer()
        voice.systemMicrophoneBelow = !needsInputModeSwitchKey
        voice.appeared()
        updateKeyboard()
        // iOS forgets a value set before the keyboard appeared.
        hasDictationKey = voice.offersKey
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        guard viewsReady else { return }
        use(currentLayout(width: view.bounds.width))
        placeKeys()
        // Turning the phone shows or hides the number row.
        if bottomRowHasGlobe != needsInputModeSwitchKey || (shownNumberRow ?? showsNumberRow) != showsNumberRow { updateKeyboard() }
        updateModeName()
        if let width = predictions.superview?.bounds.width, width != barWidth {
            barWidth = width
            placeEmoji()
            if !shortcutStrip.items.isEmpty { updateBar(literal: literalField) }
        }
        warmSwipeLayout()
        placeVoicePanel()
    }

    private func currentLayout(width: CGFloat) -> KeyLayout {
        guard UIDevice.current.userInterfaceIdiom == .phone else { return .standard }
        if width > 600 { return .landscape }
        let screen = screenSize
        // On its side with Display Zoom, an iPhone can be under 600 wide. UIScreen does not turn with the keyboard.
        if width > min(screen.width, screen.height) + 1 { return .standard }
        return .portrait(screen: screen, iOS: ProcessInfo.processInfo.operatingSystemVersion.majorVersion)
    }
    private func use(_ layout: KeyLayout) {
        let height = layout.height(showingNumberRow: numberRowEnabled)
        if keyLayout != layout {
            keyLayout = layout
            barHeight.constant = layout.bar
            grid.keyLayout = layout
        }
        if preferredHeight.constant != height { preferredHeight.constant = height }
    }
    /// The setting is on and this screen has room. Phone landscape hides the row, as on Android.
    private var numberRowEnabled: Bool {
        guard Self.savedNumberRow else { return false }
        if UIDevice.current.userInterfaceIdiom != .phone { return true }
        // Hide on a phone held sideways. Width alone is not enough: a test host can be a
        // few points wider than the screen while the phone is still upright.
        if let orientation = view.window?.windowScene?.interfaceOrientation, orientation.isLandscape { return false }
        return view.bounds.width <= 600 || view.bounds.width == 0
    }
    /// The letters page shows the number row.
    private var showsNumberRow: Bool { numberRowEnabled && page == .letters }
    private func applyKeyboardHeight() {
        guard viewsReady else { return }
        use(currentLayout(width: view.bounds.width))
    }
    private var screenSize: CGSize { testScreen ?? UIScreen.main.bounds.size }

    // MARK: - One-handed keys (#421)

    /// Only the keys move. The bar and the pages over the keys stay as wide as the keyboard.
    private func placeKeys() {
        let upright = !keyLayout.stretches // iPads, phones on their side and opened folding iPhones stretch
        let space = upright ? oneHanded.space(in: view.bounds.width) : 0
        gridLeading.constant = oneHanded == .right ? space : 0
        gridTrailing.constant = oneHanded == .left ? -space : 0
        grid.slack = (space > 0 && oneHanded == .right ? OneHanded.slack : 0, space > 0 && oneHanded == .left ? OneHanded.slack : 0)
        grid.margins = (space > 0 ? oneHanded : .off).margins
        settingsPanel?.oneHandedApplies = upright
        fullWidthButton.isHidden = keysHidden || space == 0
        guard space > 0 else { return }
        fullWidthButton.setImage(UIImage(systemName: oneHanded == .left ? "chevron.right" : "chevron.left"), for: .normal)
        let width = space - OneHanded.slack, height: CGFloat = 88
        fullWidthButton.frame = CGRect(x: oneHanded == .left ? view.bounds.width - width : 0,
                                       y: (barHeight.constant + view.bounds.height - height) / 2, width: width, height: height)
    }
    /// Text, the word being typed and a swipe still being worked out stay as they are.
    private func setOneHanded(_ side: OneHanded) {
        oneHanded = side
        side.save()
        placeKeys()
    }
    /// The press now on the arrow began during a swipe or a cursor move, and does nothing.
    private var fullWidthPressIgnored = false
    /// Not a key: the last steps of a cursor move and the offer to undo a dictation go on.
    @objc private func fullWidthPressed() {
        fullWidthPressIgnored = !grid.finishHeldKeys()
        if !fullWidthPressIgnored { keyTaps.tap() }
    }
    @objc private func fullWidthLeft() { fullWidthPressIgnored = false }
    /// VoiceOver sends this without a press before it.
    @objc private func fullWidthTapped() {
        let ignored = fullWidthPressIgnored
        fullWidthPressIgnored = false
        guard !ignored, grid.finishHeldKeys() else { return }
        setOneHanded(.off)
        UIAccessibility.post(notification: .layoutChanged, argument: nil)
    }

    override func viewWillDisappear(_ animated: Bool) {
        swipeRequest += 1
        swiped = nil
        swipedUse = nil
        pasteExpiry?.cancel()
        voice.disappeared()
        hideAllSuggestions()
        stopDeleting()
        hideEmoji()
        hideSettings()
        hideReport()
        hideAddWord()
        grid.cancelTouches()
        stopCursor()
        releaseComposition()
        historyCheck?.invalidate()
        recorder.history.reset()
        super.viewWillDisappear(animated)
    }

    func refreshKeyTaps() {
        keyTaps.refresh(fullAccess: testFullAccess ?? hasFullAccess, settings: testKeyTapSettings ?? KeyTapSettings())
        keyboardDays = testFullAccess ?? hasFullAccess ? testKeyboardDays ?? KeyboardDays() : nil
    }
    /// For buttons outside the key grid, which reports its own presses.
    @objc private func tapFeedback() { keyTaps.tap() }

    /// Sensitive or structured host fields use literal input. Host traits can
    /// be absent or misdeclared, so this is a guard, not a security guarantee.
    /// The word typed so far, for settling taps between two letter keys. Nil off the letter page
    /// and in literal fields, where taps go to the nearest key.
    private var letterContext: Substring? {
        guard shownPage == .letters, !typesDirectly, !literalField else { return nil }
        if !pendingLetters.isEmpty { return Substring(shownText) }
        if session.isComposing { return Substring(session.romanBeforeCaret) }
        let before = editor.contextBefore ?? ""
        return before[(before.lastIndex { !($0.isASCII && $0.isLetter) }.map { before.index(after: $0) } ?? before.startIndex)...]
    }

    private var literalField: Bool {
        if let testLiteralField { return testLiteralField }
        let proxy = textDocumentProxy
        return Self.requiresLiteralInput(secure: proxy.isSecureTextEntry == true,
                                         content: proxy.textContentType,
                                         keyboard: proxy.keyboardType)
    }

    /// The content type of the NepType app's own Roman input box. That box converts what is
    /// typed itself, so the keyboard types plain letters there. No other app sets this value,
    /// and the keyboard reads it without Full Access. The app sets the same string.
    static let romanInputContentType = UITextContentType(rawValue: "app.neptype.roman-input")

    static func requiresLiteralInput(secure: Bool, content: UITextContentType?, keyboard: UIKeyboardType?) -> Bool {
        if secure { return true }
        if let content, [.password, .newPassword, .oneTimeCode, romanInputContentType].contains(content) { return true }
        switch keyboard {
        case .URL, .emailAddress, .numberPad, .phonePad, .decimalPad, .asciiCapableNumberPad: return true
        default: return false
        }
    }

    private var uppercase: Bool {
        switch shift {
        case .on, .locked: return true
        case .off: return false
        case .automatic: break
        }
        // Devanagari Shift shows a second set of letters, not uppercase.
        guard !typesDirectly, !isComposing, let context = contextBeforeIncludingOwned() else { return false }
        switch testAutoCapitalization ?? textDocumentProxy.autocapitalizationType {
        case .allCharacters: return true
        case .words: return context.isEmpty || context.last?.isWhitespace == true
        case .sentences:
            if context.isEmpty || context.last == "\n" { return true }
            let preceding = context.trimmingCharacters(in: .whitespaces)
            return preceding.isEmpty || (context.last?.isWhitespace == true && preceding.last.map { ".!?।".contains($0) } == true)
        default: return false
        }
    }

    // MARK: - Building views (once)

    private func buildBar() {
        let bar = UIStackView()
        bar.accessibilityIdentifier = "prediction-row"
        bar.axis = .horizontal
        bar.translatesAutoresizingMaskIntoConstraints = false
        predictions.axis = .horizontal
        predictions.distribution = .fillEqually
        for index in 0..<3 {
            let button = PredictionButton(type: .custom)
            button.isHidden = true
            style(button, title: "", label: "")
            button.titleLabel?.font = .systemFont(ofSize: 17)
            button.layer.cornerRadius = 5
            button.layer.shadowOpacity = 0
            button.contentEdgeInsets = UIEdgeInsets(top: 0, left: 6, bottom: 0, right: 6)
            button.addTarget(self, action: #selector(tapFeedback), for: .touchDown)
            button.addTarget(self, action: #selector(chooseCandidate(_:)), for: .touchUpInside)
            let cell = UIView()
            button.frame = cell.bounds
            button.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            cell.addSubview(button)
            if index == 2 {
                styleEmoji(cellEmoji)
                cellEmoji.frame = cell.bounds
                cellEmoji.autoresizingMask = [.flexibleWidth, .flexibleHeight]
                cell.addSubview(cellEmoji)
            }
            if index < 2 { addDivider(to: cell) }
            predictions.addArrangedSubview(cell)
            predictionCells.append(cell)
            predictionButtons.append(button)
        }
        for direction in [UISwipeGestureRecognizer.Direction.left, .right] {
            let swipe = UISwipeGestureRecognizer(target: self, action: #selector(swipeCandidates(_:)))
            swipe.direction = direction
            predictions.addGestureRecognizer(swipe)
        }
        modeButton.titleLabel?.font = .systemFont(ofSize: 16)
        modeButton.setTitleColor(KeyboardColors.secondaryText, for: .normal)
        modeButton.contentEdgeInsets = UIEdgeInsets(top: 0, left: 16, bottom: 0, right: 16)
        // The arrows after the name say that a tap changes it.
        modeButton.semanticContentAttribute = .forceRightToLeft
        modeButton.imageEdgeInsets = UIEdgeInsets(top: 0, left: 6, bottom: 0, right: -6)
        modeButton.tintColor = KeyboardColors.secondaryText
        modeButton.setPreferredSymbolConfiguration(.init(pointSize: 12, weight: .medium), forImageIn: .normal)
        modeButton.adjustsImageWhenHighlighted = false
        modeButton.setTitleColor(KeyboardColors.text, for: .highlighted)
        modeButton.setTitleColor(KeyboardColors.secondaryText, for: .disabled)
        modeButton.accessibilityLabel = "Typing mode"
        modeButton.accessibilityHint = "Steps through English, Nepali + EN, All Nepali and Traditional."
        modeButton.accessibilityIdentifier = "typing-mode"
        // It does not grow to reach the middle: in an email field that would take the shortcuts' room.
        modeButton.setContentHuggingPriority(.required, for: .horizontal)
        modeButton.addTarget(self, action: #selector(tapFeedback), for: .touchDown)
        modeButton.addTarget(self, action: #selector(changeMode(_:)), for: .touchUpInside)
        modeButton.translatesAutoresizingMaskIntoConstraints = false

        modeChip.titleLabel?.font = .systemFont(ofSize: 15)
        modeChip.setTitleColor(KeyboardColors.secondaryText, for: .normal)
        modeChip.setTitleColor(KeyboardColors.text, for: .highlighted)
        modeChip.contentEdgeInsets = UIEdgeInsets(top: 0, left: 10, bottom: 0, right: 14)
        modeChip.semanticContentAttribute = .forceRightToLeft
        modeChip.imageEdgeInsets = UIEdgeInsets(top: 0, left: 4, bottom: 0, right: -4)
        modeChip.tintColor = KeyboardColors.secondaryText
        modeChip.setImage(UIImage(systemName: "arrow.left.arrow.right"), for: .normal)
        modeChip.setPreferredSymbolConfiguration(.init(pointSize: 11, weight: .medium), forImageIn: .normal)
        modeChip.adjustsImageWhenHighlighted = false
        modeChip.accessibilityLabel = "Typing mode"
        modeChip.accessibilityHint = modeButton.accessibilityHint
        modeChip.accessibilityIdentifier = "typing-mode-chip"
        modeChip.addTarget(self, action: #selector(tapFeedback), for: .touchDown)
        modeChip.addTarget(self, action: #selector(changeMode(_:)), for: .touchUpInside)
        modeChip.setContentHuggingPriority(.required, for: .horizontal)
        modeChip.setContentCompressionResistancePriority(.required, for: .horizontal)
        modeChip.isHidden = true
        modeChipWidth.isActive = true
        let chipLine = UIView()
        chipLine.backgroundColor = KeyboardColors.divider
        chipLine.isUserInteractionEnabled = false
        chipLine.translatesAutoresizingMaskIntoConstraints = false
        modeChip.addSubview(chipLine)
        NSLayoutConstraint.activate([
            // Right, not trailing: the chip lays itself out right to left to put ⇄ after the name.
            chipLine.rightAnchor.constraint(equalTo: modeChip.rightAnchor),
            chipLine.centerYAnchor.constraint(equalTo: modeChip.centerYAnchor),
            chipLine.widthAnchor.constraint(equalToConstant: 1 / UIScreen.main.scale),
            chipLine.heightAnchor.constraint(equalTo: modeChip.heightAnchor, multiplier: 0.65)
        ])
        bar.addArrangedSubview(modeChip)
        bar.addArrangedSubview(predictions)

        styleEmoji(emojiSuggestion)
        emojiSuggestion.widthAnchor.constraint(equalToConstant: 44).isActive = true
        emojiSuggestion.isHidden = true
        bar.addArrangedSubview(emojiSuggestion)

        style(moreButton, title: "", label: "Show all suggestions")
        moreButton.restingFill = .clear
        moreButton.layer.shadowOpacity = 0
        moreButton.setImage(UIImage(systemName: "chevron.down"), for: .normal)
        moreButton.setPreferredSymbolConfiguration(.init(pointSize: 17, weight: .medium), forImageIn: .normal)
        moreButton.accessibilityIdentifier = "all-suggestions-button"
        moreButton.addTarget(self, action: #selector(tapFeedback), for: .touchDown)
        moreButton.addTarget(self, action: #selector(toggleAllSuggestions(_:)), for: .touchUpInside)
        moreButton.widthAnchor.constraint(equalToConstant: 44).isActive = true
        moreButton.isHidden = true
        bar.addArrangedSubview(moreButton)

        style(settingsButton, title: "", label: "Keyboard settings")
        settingsButton.restingFill = .clear
        settingsButton.layer.shadowOpacity = 0
        settingsButton.tintColor = KeyboardColors.secondaryText
        settingsButton.setImage(UIImage(systemName: "gearshape"), for: .normal)
        settingsButton.setPreferredSymbolConfiguration(.init(pointSize: 18), forImageIn: .normal)
        settingsButton.addTarget(self, action: #selector(tapFeedback), for: .touchDown)
        settingsButton.addTarget(self, action: #selector(showSettings(_:)), for: .touchUpInside)
        settingsButton.widthAnchor.constraint(equalToConstant: 44).isActive = true
        updateDot.backgroundColor = SettingsPanel.blue
        updateDot.layer.cornerRadius = 4
        updateDot.isHidden = true
        updateDot.isUserInteractionEnabled = false
        updateDot.accessibilityIdentifier = "keyboard-update-dot"
        updateDot.translatesAutoresizingMaskIntoConstraints = false
        settingsButton.addSubview(updateDot)
        NSLayoutConstraint.activate([
            updateDot.widthAnchor.constraint(equalToConstant: 8), updateDot.heightAnchor.constraint(equalToConstant: 8),
            updateDot.centerXAnchor.constraint(equalTo: settingsButton.centerXAnchor, constant: 10),
            updateDot.centerYAnchor.constraint(equalTo: settingsButton.centerYAnchor, constant: -9)
        ])
        bar.addArrangedSubview(settingsButton)

        style(voiceKey, title: "", label: VoiceKeyboard.Text.key)
        voiceKey.restingFill = .clear
        voiceKey.layer.shadowOpacity = 0
        voiceKey.tintColor = KeyboardColors.secondaryText
        voiceKey.setImage(UIImage(systemName: "mic"), for: .normal)
        voiceKey.setPreferredSymbolConfiguration(.init(pointSize: 18), forImageIn: .normal)
        voiceKey.accessibilityIdentifier = "voice-key"
        voiceKey.addTarget(self, action: #selector(voiceKeyPressed), for: .touchDown)
        voiceKey.addTarget(self, action: #selector(voiceKeyTapped(_:)), for: .touchUpInside)
        voiceKey.addTarget(self, action: #selector(voiceKeyLeft), for: [.touchUpOutside, .touchCancel])
        voiceKey.widthAnchor.constraint(equalToConstant: Self.voiceKeyWidth).isActive = true
        voiceKey.isHidden = true
        bar.addArrangedSubview(voiceKey)
        bar.addSubview(modeButton)

        pasteButton.titleLabel?.font = .systemFont(ofSize: 16)
        pasteButton.titleLabel?.lineBreakMode = .byTruncatingTail
        pasteButton.setTitle("Paste", for: .normal)
        pasteButton.setTitleColor(KeyboardColors.secondaryText, for: .normal)
        pasteButton.setTitleColor(KeyboardColors.text, for: .highlighted)
        pasteButton.tintColor = KeyboardColors.secondaryText
        pasteButton.setImage(UIImage(systemName: "doc.on.clipboard"), for: .normal)
        pasteButton.setPreferredSymbolConfiguration(.init(pointSize: 15, weight: .regular), forImageIn: .normal)
        pasteButton.adjustsImageWhenHighlighted = false
        pasteButton.contentEdgeInsets = UIEdgeInsets(top: 0, left: 10, bottom: 0, right: 16)
        pasteButton.titleEdgeInsets = UIEdgeInsets(top: 0, left: 6, bottom: 0, right: -6)
        pasteButton.accessibilityLabel = "Paste copied text"
        pasteButton.accessibilityIdentifier = "paste-copied-text"
        pasteButton.addTarget(self, action: #selector(tapFeedback), for: .touchDown)
        pasteButton.addTarget(self, action: #selector(pasteCopiedText), for: .touchUpInside)
        pasteButton.translatesAutoresizingMaskIntoConstraints = false
        // Where both do not fit, the mode's name stays whole.
        pasteButton.setContentCompressionResistancePriority(.defaultHigh - 1, for: .horizontal)
        pasteButton.isHidden = true
        bar.addSubview(pasteButton)

        for (button, label, symbol) in [(undoButton, "Undo", "arrow.uturn.backward"), (redoButton, "Redo", "arrow.uturn.forward")] {
            style(button, title: "", label: label)
            button.restingFill = .clear
            button.layer.shadowOpacity = 0
            button.tintColor = KeyboardColors.secondaryText
            button.setImage(UIImage(systemName: symbol), for: .normal)
            button.setPreferredSymbolConfiguration(.init(pointSize: 17), forImageIn: .normal)
            button.accessibilityIdentifier = "\(label.lowercased())-typing"
            button.addTarget(self, action: #selector(tapFeedback), for: .touchDown)
            button.addTarget(self, action: #selector(historyTapped(_:)), for: .touchUpInside)
            button.translatesAutoresizingMaskIntoConstraints = false
            button.isHidden = true
            bar.addSubview(button)
            if button === redoButton { button.leadingAnchor.constraint(equalTo: undoButton.trailingAnchor).isActive = true }
            NSLayoutConstraint.activate([
                button.widthAnchor.constraint(equalToConstant: Self.historyButtonWidth),
                button.topAnchor.constraint(equalTo: bar.topAnchor),
                button.bottomAnchor.constraint(equalTo: bar.bottomAnchor)
            ])
        }

        historyStarts = [undoButton.leadingAnchor.constraint(equalTo: bar.leadingAnchor), undoButton.leadingAnchor.constraint(equalTo: modeChip.trailingAnchor)]
        historyStarts[0].isActive = true

        shortcutStrip.onPress = { [weak self] in self?.keyTaps.tap() }
        shortcutStrip.onTap = { [weak self] in self?.typeShortcut($0) }
        shortcutStrip.translatesAutoresizingMaskIntoConstraints = false
        shortcutStrip.isHidden = true
        bar.addSubview(shortcutStrip)
        stripStarts = [modeChip, redoButton, modeButton].map { shortcutStrip.leadingAnchor.constraint(equalTo: $0.trailingAnchor) }
        stripStarts[0].isActive = true
        modeAtStart = modeButton.leadingAnchor.constraint(equalTo: bar.leadingAnchor)
        // A literal field has no gear and no microphone key.
        stripEnds = [settingsButton.leadingAnchor, bar.trailingAnchor].map { shortcutStrip.trailingAnchor.constraint(equalTo: $0) }
        stripEnds[0].isActive = true
        NSLayoutConstraint.activate([
            shortcutStrip.topAnchor.constraint(equalTo: bar.topAnchor),
            shortcutStrip.bottomAnchor.constraint(equalTo: bar.bottomAnchor)
        ])

        voiceBar.onPress = { [weak self] in self?.keyTaps.tap() }
        voiceBar.onHeld = { [weak self] in self?.voice.insertHeld() }
        voiceBar.onDismissHeld = { [weak self] in self?.voice.dismissHeld() }
        voiceBar.onUndo = { [weak self] in self?.voice.undo() }
        voiceBar.onAsHeard = { [weak self] in self?.voice.useAsHeard() }
        voiceBar.onDismissHint = { [weak self] in self?.voice.dismissHint() }
        voiceBar.translatesAutoresizingMaskIntoConstraints = false
        bar.addSubview(voiceBar)
        let voiceInset = voiceBar.leadingAnchor.constraint(equalTo: bar.leadingAnchor, constant: 44)
        voiceInset.priority = VoiceBar.inset
        NSLayoutConstraint.activate([
            // Up to the gear, which the microphone key moves in.
            voiceInset,
            voiceBar.leadingAnchor.constraint(greaterThanOrEqualTo: bar.leadingAnchor),
            voiceBar.trailingAnchor.constraint(equalTo: settingsButton.leadingAnchor),
            voiceBar.topAnchor.constraint(equalTo: bar.topAnchor),
            voiceBar.bottomAnchor.constraint(equalTo: bar.bottomAnchor)
        ])

        restoreChip.isHidden = true
        restoreChip.translatesAutoresizingMaskIntoConstraints = false
        restoreChip.layer.shadowOpacity = 0
        restoreChip.layer.cornerRadius = 15
        restoreChip.titleLabel?.font = .systemFont(ofSize: 17, weight: .medium)
        restoreChip.titleLabel?.lineBreakMode = .byTruncatingTail
        restoreChip.titleLabel?.numberOfLines = 1
        restoreChip.setTitleColor(KeyboardColors.text, for: .normal)
        restoreChip.tintColor = KeyboardColors.text
        restoreChip.accessibilityIdentifier = "restore-correction"
        restoreChip.isAccessibilityElement = true
        restoreChip.addTarget(self, action: #selector(tapFeedback), for: .touchDown)
        restoreChip.addTarget(self, action: #selector(chooseCandidate(_:)), for: .touchUpInside)
        bar.addSubview(restoreChip)

        view.addSubview(bar)
        barHeight = bar.heightAnchor.constraint(equalToConstant: 40)
        // In the middle, unless the gear and the microphone key need the room on a narrow phone.
        let modeCenter = modeButton.centerXAnchor.constraint(equalTo: bar.centerXAnchor)
        modeCenter.priority = .defaultHigh
        NSLayoutConstraint.activate([
            bar.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 6.5),
            bar.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -6.5),
            bar.topAnchor.constraint(equalTo: view.topAnchor),
            barHeight,
            modeCenter,
            modeButton.trailingAnchor.constraint(lessThanOrEqualTo: settingsButton.leadingAnchor),
            modeButton.topAnchor.constraint(equalTo: bar.topAnchor),
            modeButton.bottomAnchor.constraint(equalTo: bar.bottomAnchor),
            // At the start of the bar, never over the centred mode name.
            pasteButton.leadingAnchor.constraint(equalTo: bar.leadingAnchor),
            pasteButton.topAnchor.constraint(equalTo: bar.topAnchor),
            pasteButton.bottomAnchor.constraint(equalTo: bar.bottomAnchor),
            pasteButton.trailingAnchor.constraint(lessThanOrEqualTo: modeButton.leadingAnchor),
            restoreChip.centerXAnchor.constraint(equalTo: bar.centerXAnchor),
            restoreChip.centerYAnchor.constraint(equalTo: bar.centerYAnchor),
            restoreChip.heightAnchor.constraint(equalToConstant: 30),
            restoreChip.leadingAnchor.constraint(greaterThanOrEqualTo: modeChip.trailingAnchor, constant: 6),
            restoreChip.trailingAnchor.constraint(lessThanOrEqualTo: voiceKey.leadingAnchor, constant: -6)
        ])
        grid.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(grid)
        NSLayoutConstraint.activate([
            gridLeading,
            gridTrailing,
            grid.topAnchor.constraint(equalTo: bar.bottomAnchor),
            grid.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        fullWidthButton.tintColor = KeyboardColors.secondaryText
        fullWidthButton.setPreferredSymbolConfiguration(.init(pointSize: 24, weight: .medium), forImageIn: .normal)
        fullWidthButton.accessibilityLabel = "Full-width keyboard"
        fullWidthButton.accessibilityIdentifier = "full-width-keyboard"
        fullWidthButton.isHidden = true
        fullWidthButton.addTarget(self, action: #selector(fullWidthPressed), for: .touchDown)
        fullWidthButton.addTarget(self, action: #selector(fullWidthTapped), for: .touchUpInside)
        fullWidthButton.addTarget(self, action: #selector(fullWidthLeft), for: [.touchUpOutside, .touchCancel])
        view.addSubview(fullWidthButton)
    }

    private func buildGrid() {
        grid.popupContainer = view
        grid.showsPreview = Self.savedKeyPreview
        grid.onPress = { [weak self] in
            guard let self else { return }
            self.keyTaps.tap()
            self.voice.keyPressed()
            if self.cursorEnding { self.stopCursor() } // a new key acts where the caret is now
        }
        grid.onDeleteDown = { [weak self] in self?.startDeleting() }
        grid.onDeleteUp = { [weak self] in self?.stopDeleting() }
        grid.onCursorStart = { [weak self] in
            guard let self else { return }
            self.swipedUse = nil
            // The caret cannot leave a marked word, so finish it first.
            if self.correctionRestore != nil { self.clearRestore() }
            if !self.englishComposition.isEmpty {
                if self.englishMarkState() == .intact { self.edit { self.editor.unmarkText() } }
                self.clearEnglishComposition()
            }
            self.commitAccepted(keepContext: false)
            self.updateKeyboard()
        }
        grid.onCursorMove = { [weak self] in self?.queueCursor(letters: $0, lines: $1) }
        grid.onCursorEnd = { [weak self] in self?.endCursor() }
        grid.letterContext = { [weak self] in self?.letterContext }
        grid.onDirectAlternate = { [weak self] key, value in
            guard let self else { return }
            if !self.typeHeldDigit(value, from: key) { self.typeDirectAlternate(value, from: key) }
        }
        grid.onSwipe = { [weak self] points, keys in self?.finishSwipe(points: points, keys: keys) }
        grid.onKeyTouchDown = { [weak self] in self?.beginKeyTouch() }
        grid.onSwipeStart = { [weak self] in self?.swipeRequest += 1 }
        grid.swipeEnabled = { [weak self] in self?.swipeEligible ?? false }
        grid.onLayout = { [weak self] in self?.warmSwipeLayout() }
        grid.letterModel = { [weak self] in KeyLetterModel.forLanguage(self?.convertedSession.language ?? .nepali) }
        pages = [
            .letters: buildRows(.letters, ["qwertyuiop", "asdfghjkl", "zxcvbnm"]),
            .symbols: buildRows(.symbols, ["1234567890", "-/:;()$&@\"", ".,?!'"]),
            .moreSymbols: buildRows(.moreSymbols, ["[]{}#%^*+=", "_\\|~<>€£¥", ".,?!'"])
        ]
        numberRowButtons = "1234567890".map { character in
            let button = key(String(character), label: String(character), kind: .character, action: #selector(typeKey(_:)))
            button.titleLabel?.font = .systemFont(ofSize: 20)
            return button
        }
        numbersButton = key("123", label: "Numbers and symbols", kind: .immediate, action: #selector(toggleSymbols(_:)))
        numbersButton.titleLabel?.font = .systemFont(ofSize: 18)
        emojiButton = key("", label: "Emoji", kind: .command, action: #selector(showEmoji(_:)))
        emojiButton.setImage(UIImage(systemName: "face.smiling"), for: .normal)
        emojiButton.setPreferredSymbolConfiguration(.init(pointSize: 19), forImageIn: .normal)
    }

    /// Apple's keyboard draws lowercase letters larger than capitals, on the
    /// same baseline. These match its glyph sizes and baseline.
    static func letterSize(uppercase: Bool) -> CGFloat { uppercase ? 22 : 25 }
    static func letterLift(uppercase: Bool) -> CGFloat { uppercase ? 1 : 2 }

    private func buildRows(_ page: Page, _ rows: [String]) -> [[NativeKeyButton]] {
        buildRows(page, rows.map { $0.map(String.init) }, direct: false)
    }

    private func buildRows(_ page: Page, _ rows: [[String]], direct: Bool) -> [[NativeKeyButton]] {
        rows.enumerated().map { index, characters in
            var buttons = characters.map { character -> NativeKeyButton in
                let title = direct ? NepaliKeyLayout.keycap(for: character) : character
                let button = key(title, label: title, kind: .character, action: #selector(typeKey(_:)))
                if direct { button.directText = character }
                button.titleLabel?.font = .systemFont(ofSize: page == .letters ? (direct ? 22 : Self.letterSize(uppercase: false)) : 20)
                if page == .letters, !direct { button.titleLift = Self.letterLift(uppercase: false) }
                return button
            }
            guard index == 2 else { return buttons }
            let leading: NativeKeyButton
            switch page {
            case .letters:
                leading = key("", label: "Shift", kind: .immediate, action: #selector(toggleShift(_:)))
                leading.setPreferredSymbolConfiguration(.init(pointSize: 19, weight: .regular), forImageIn: .normal)
                leading.accessibilityHint = "Capitalizes the next letter. Double tap for caps lock."
                if direct {
                    leading.accessibilityHint = "Shows alternate Nepali letters. Double tap to lock."
                } else {
                    shiftButton = leading
                }
            case .symbols:
                leading = key("#+=", label: "More symbols", kind: .immediate, action: #selector(showMoreSymbols(_:)))
                leading.titleLabel?.font = .systemFont(ofSize: 16)
            case .moreSymbols, .directPunctuation:
                leading = key(page == .directPunctuation ? "१२३" : "123", label: "Basic symbols", kind: .immediate, action: #selector(showBasicSymbols(_:)))
                leading.titleLabel?.font = .systemFont(ofSize: 16)
            }
            buttons.insert(leading, at: 0)
            let delete = key("", label: "Delete", kind: .delete, action: #selector(deleteKey(_:)))
            delete.setImage(UIImage(systemName: "delete.left"), for: .normal)
            delete.setPreferredSymbolConfiguration(.init(pointSize: 19, weight: .regular), forImageIn: .normal)
            buttons.append(delete)
            return buttons
        }
    }

    private func buildGlobe() -> NativeKeyButton {
        let globe = key("", label: "Next keyboard", kind: .system, action: nil)
        globe.setImage(UIImage(systemName: "globe"), for: .normal)
        globe.setPreferredSymbolConfiguration(.init(pointSize: 22), forImageIn: .normal)
        globe.addTarget(self, action: #selector(tapFeedback), for: .touchDown)
        globe.addTarget(self, action: #selector(handleInputModeList(from:with:)), for: .allTouchEvents)
        return globe
    }

    private func buildBottomRow(globe needsGlobe: Bool) {
        bottomRowHasGlobe = needsGlobe
        var row: [NativeKeyButton] = [numbersButton]
        if needsGlobe { row.append(buildGlobe()) }
        row.append(emojiButton)
        let space = key("", label: "Space", kind: .space, action: #selector(spaceKey(_:)))
        spaceIndicator.font = .systemFont(ofSize: 10)
        spaceIndicator.textColor = KeyboardColors.secondaryText
        spaceIndicator.isAccessibilityElement = false
        spaceIndicator.translatesAutoresizingMaskIntoConstraints = false
        spaceIndicator.removeFromSuperview()
        space.addSubview(spaceIndicator)
        NSLayoutConstraint.activate([
            spaceIndicator.trailingAnchor.constraint(equalTo: space.trailingAnchor, constant: -6),
            spaceIndicator.bottomAnchor.constraint(equalTo: space.bottomAnchor, constant: -4)
        ])
        row.append(space)
        let enter = key("", label: "Return", kind: .command, action: #selector(returnKey(_:)))
        enter.setImage(UIImage(systemName: "return"), for: .normal)
        enter.setPreferredSymbolConfiguration(.init(pointSize: 19), forImageIn: .normal)
        row.append(enter)
        bottomRow = row
    }

    private func key(_ title: String, label: String, kind: NativeKeyButton.Kind, action: Selector?) -> NativeKeyButton {
        let button = NativeKeyButton(type: .custom)
        style(button, title: title, label: label)
        button.kind = kind
        if let action { button.addTarget(self, action: action, for: .touchUpInside) }
        return button
    }

    private func style(_ button: NativeKeyButton, title: String, label: String) {
        button.setTitle(title, for: .normal)
        button.accessibilityLabel = label
        button.isAccessibilityElement = true
        button.titleLabel?.font = .systemFont(ofSize: 22)
        button.titleLabel?.adjustsFontSizeToFitWidth = true
        button.titleLabel?.minimumScaleFactor = 0.6
        button.restingFill = KeyboardColors.key
        button.setTitleColor(KeyboardColors.text, for: .normal)
        button.setTitleColor(KeyboardColors.secondaryText, for: .disabled)
        button.tintColor = KeyboardColors.text
        button.adjustsImageWhenHighlighted = false
        button.layer.cornerRadius = 9
        button.layer.shadowColor = UIColor.black.cgColor
        button.layer.shadowOpacity = 0.12
        button.layer.shadowOffset = CGSize(width: 0, height: 1)
        button.layer.shadowRadius = 0.5
    }

    private func styleEmoji(_ button: PredictionButton) {
        style(button, title: "", label: "")
        button.restingFill = .clear
        button.layer.shadowOpacity = 0
        button.accessibilityIdentifier = "emoji-suggestion"
        button.isHidden = true
        button.addTarget(self, action: #selector(tapFeedback), for: .touchDown)
        button.addTarget(self, action: #selector(chooseEmojiSuggestion(_:)), for: .touchUpInside)
    }

    private func addDivider(to cell: UIView) {
        let line = UIView()
        line.backgroundColor = KeyboardColors.divider
        line.isUserInteractionEnabled = false
        line.accessibilityIdentifier = "suggestion-divider"
        line.translatesAutoresizingMaskIntoConstraints = false
        cell.addSubview(line)
        dividers.append(line)
        NSLayoutConstraint.activate([
            line.trailingAnchor.constraint(equalTo: cell.trailingAnchor),
            line.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
            line.widthAnchor.constraint(equalToConstant: 1 / UIScreen.main.scale),
            line.heightAnchor.constraint(equalTo: cell.heightAnchor, multiplier: 0.65)
        ])
    }

    // MARK: - Updating views (every key, only what changed)

    private func updateKeyboard() {
        guard viewsReady else { return }
        let literal = literalField
        if literal {
            if page == .directPunctuation { page = .symbols }
            hideEmoji(); hideSettings(); hideReport(); hideAddWord()
        }
        if emojiButton.isEnabled == literal { emojiButton.isEnabled = !literal }
        // While letters are being converted the bar waits; `showConversion` brings it up to date.
        if pendingLetters.isEmpty || literal { updateBar(literal: literal) }
        // With the caret inside a word taken up again, a drag still slides from key to key.
        swipeEligible = Self.savedSwipeTyping && !literal && page == .letters
            && !typesDirectly && convertedSession.tail == 0 && !replacingWord
            && !selectionActive && editor.documentIdentifier != nil && englishSuggestionsEnabled
        warmSwipeLayout()
        if !digitButtons.isEmpty {
            let digits = Array(activeDigitKeys())
            // Held, a digit key types the same digit in the other script. Fields that must stay 0–9 offer none.
            // The row reads 1 2 … 9 0, as on the system keyboard.
            for (index, button) in digitButtons.enumerated() {
                let digit = String(digits[Self.digit(atKey: index)])
                if typesDirectly { button.directText = digit }
                offerHeldDigit(literal ? nil : Self.otherScriptDigit(digit), on: button)
                guard button.currentTitle != digit else { continue }
                button.setTitle(digit, for: .normal)
                button.accessibilityLabel = digit
            }
        }
        if page == .letters, !typesDirectly { updateLetterDigits() }
        updatePage()
        updateCase()
        updateVoice()
        let shownMode = literal ? .english : mode
        let indicator = shownMode.shortName
        if spaceIndicator.text != indicator { spaceIndicator.text = indicator }
        if modeChip.currentTitle != indicator {
            modeChip.setTitle(indicator, for: .normal)
            // A fixed width that fits the name, ⇄ and the margins, so the stack never shortens the name.
            let text = (indicator as NSString).size(withAttributes: [.font: modeChip.titleLabel?.font ?? .systemFont(ofSize: 15)]).width
            modeChipWidth.constant = ceil(text) + 10 + 4 + 14 + 16
            placeEmoji()
        }
        if modeChip.accessibilityValue != shownMode.name { modeChip.accessibilityValue = shownMode.name }
    }

    private func updateBar(literal: Bool) {
        reconcileOwnedState()
        reconcileHistory()
        if !isComposing, englishComposition.isEmpty { wordFollowsShortcut = false }
        // Traditional types final text, so its bar never offers a word.
        var undoing = false
        if case .undo = voice.bar { undoing = !isComposing }
        let history = recorder.history, hasHistory = undoRedoOn && (history.canUndo || history.canRedo)
        // After a dictation the bar has Undo and not the word before the caret. After a tap on Undo or
        // Redo they stay too: that word's other spellings would hide Redo.
        let hidden = literal || typesDirectly || undoing || historyStays && hasHistory && !isComposing
        let afterShortcut = caretAfterShortcut()
        updateCaretWord(literal: hidden || afterShortcut)
        updateFullStopChoices(literal: hidden || afterShortcut)
        updateEnglishWord(literal: hidden || afterShortcut)
        let swipe = hidden ? [] : swipePage()
        let swipeActive = !swipe.isEmpty
        let restore = swipeActive ? nil : correctionRestore
        let pending = restore == nil && !swipeActive ? pendingCorrection() : nil
        let undo = tappedAtCaret(literal: hidden)
        let english = englishPage()
        var values: [String]
        var accepted: String
        var original: String
        if hidden {
            values = []
            accepted = ""
            original = ""
        } else if swipeActive {
            values = swipe
            accepted = swiped?.choice.text ?? ""
            original = ""
        } else if let restore {
            values = [restore.original]
            accepted = restore.original
            original = restore.original
        } else if let pending {
            switch convertedSession.language {
            case .english:
                if let runner = pending.runnerUp {
                    values = [pending.typed, pending.correction, runner]
                } else {
                    values = [pending.typed, pending.correction]
                }
            case .nepali:
                if let best = pending.bestNepali, best != pending.typed {
                    values = [pending.typed, pending.correction, best]
                } else {
                    values = [pending.typed, pending.correction]
                }
            default:
                values = [pending.typed, pending.correction]
            }
            accepted = pending.correction
            original = pending.typed
        } else {
            var base = session.isComposing ? displayedCandidates() : fullStopChoices.isEmpty ? caretPage() : fullStopChoices
            if base.isEmpty { base = english }
            if base.isEmpty, let undo { base = [undo.value, undo.typed] }
            values = base
            let shownEnglish = english.isEmpty ? nil : englishWord?.word
            accepted = session.isComposing ? acceptedText : fullStopChoices.first ?? caretWord?.text ?? shownEnglish ?? undo?.value ?? ""
            original = session.isComposing ? session.roman : shownEnglish ?? undo?.typed ?? caretRoman
        }
        // The highlighted word sits in the middle on every bar, as while typing (#188).
        if !hidden, restore == nil, pending == nil {
            values = Completions.centered(values, selected: accepted)
        }
        let parts = restore == nil && pending == nil && !swipeActive ? completionParts : [:]
        let restoring = restore != nil
        for cell in predictionCells where cell.isHidden != restoring { cell.isHidden = restoring }
        if let restore, restoring {
            // The restore pill is an overlay centered on the full bar; prediction cells
            // are hidden so they neither shift it nor remain reachable.
            for button in predictionButtons { button.show(nil, selected: false, original: false) }
            restoreChip.show(restore.original, selected: true, original: false, restore: true)
            restoreChip.isHidden = false
        } else {
            restoreChip.show(nil, selected: false, original: false)
            restoreChip.isHidden = true
            for (index, button) in predictionButtons.enumerated() {
                guard let valueIndex = Completions.valueIndex(at: index, count: values.count) else {
                    button.show(nil, selected: false, original: false)
                    continue
                }
                let value = values[valueIndex]
                button.show(value, selected: value == accepted, original: value == original, typed: parts[value])
            }
        }
        let emojiWord: String? = hidden || restore != nil || pending != nil || swipeActive ? nil
            : session.isComposing ? accepted : session.language == .english ? englishWord?.word : nil
        suggestedEmoji = emojiWord == nil ? nil : self.emoji(for: emojiWord!)
        let emoji = suggestedEmoji
        let idle = values.isEmpty && emoji == nil
        placeEmoji()
        voiceBar.show(idle && !literal ? voice.bar : .none)
        let voiceHidden = voiceBar.shown == .none
        if voiceBar.isHidden != voiceHidden { voiceBar.isHidden = voiceHidden }
        let strip = showsShortcuts(idle: idle && voiceHidden, literal: literal, history: hasHistory)
        let modeHidden = !idle || !voiceHidden || strip && !literal
        if modeButton.isHidden != modeHidden { modeButton.isHidden = modeHidden }
        // Typing over the offer sets that copy aside: it does not come back after the word.
        if !pasteButton.isHidden, session.isComposing { setPasteAside() }
        let historyHidden = !(idle && !literal && hasHistory && voiceHidden)
        for (button, possible) in [(undoButton, history.canUndo), (redoButton, history.canRedo)] {
            if button.isHidden != historyHidden { button.isHidden = historyHidden }
            if button.isEnabled != possible { button.isEnabled = possible; button.alpha = possible ? 1 : 0.35 }
        }
        placeShortcuts(shown: strip, literal: literal, history: !historyHidden)
        let pasteHidden = !(idle && !literal && pasteReady && voiceHidden && historyHidden)
        if pasteButton.isHidden != pasteHidden { pasteButton.isHidden = pasteHidden }
        let chipHidden = idle && !strip || literal
        if modeChip.isHidden != chipHidden { modeChip.isHidden = chipHidden }
        if modeChip.isEnabled == literal { modeChip.isEnabled = !literal }
        for (index, line) in dividers.enumerated() {
            let needed = !idle && !predictionButtons[index].isHidden && !predictionButtons[index + 1].isHidden
            if line.isHidden != !needed { line.isHidden = !needed }
        }
        // Password, email, link and number fields always type plain letters.
        if settingsButton.isHidden != (literal || !idle) { settingsButton.isHidden = literal || !idle }
        updateAllSuggestions(literal: literal)
        updateModeName(literal: literal)
        if modeButton.isEnabled == literal || modeButton.currentImage == nil {
            modeButton.isEnabled = !literal
            modeButton.setImage(literal ? UIImage() : UIImage(systemName: "arrow.left.arrow.right"), for: .normal)
        }
    }

    // MARK: - Shortcuts

    private var shortcutsAllowed: Bool {
        if let testShortcutsAllowed { return testShortcutsAllowed }
        let proxy = textDocumentProxy
        return Shortcuts.allowed(secure: proxy.isSecureTextEntry == true, content: proxy.textContentType ?? nil, keyboard: proxy.keyboardType)
    }
    private func loadShortcuts() {
        shortcuts.load(now: testNow ?? Date())
        shortcutStrip.show(shortcuts.entries)
    }

    /// The shortcuts come last: only where the bar has nothing else but Undo and Redo.
    private func showsShortcuts(idle: Bool, literal: Bool, history: Bool) -> Bool {
        // While a word is taken up or replaced it is not known what the bar will have.
        if replacingWord { return !shortcutStrip.isHidden && idle && shortcutsAllowed }
        guard idle, !shortcutStrip.items.isEmpty, !isComposing, englishComposition.isEmpty, correctionRestore == nil,
              literal || history || !pasteReady, shortcutsAllowed else { return false }
        guard let bar = shortcutStrip.superview?.bounds.width, bar > 0 else { return true }
        if literal { return bar - modeButton.intrinsicContentSize.width >= ShortcutStrip.least }
        let keys = 44 + (voiceKey.isHidden ? 0 : Self.voiceKeyWidth)
        return bar - modeChipWidth.constant - (history ? 2 * Self.historyButtonWidth : 0) - keys >= ShortcutStrip.least
    }
    private func placeShortcuts(shown: Bool, literal: Bool, history: Bool) {
        func use(_ index: Int, of constraints: [NSLayoutConstraint]) {
            guard !constraints[index].isActive else { return }
            NSLayoutConstraint.deactivate(constraints)
            constraints[index].isActive = true
        }
        use(shown && !literal ? 1 : 0, of: historyStarts)
        if modeAtStart.isActive != (shown && literal) { modeAtStart.isActive = shown && literal }
        if shown {
            use(literal ? 2 : history ? 1 : 0, of: stripStarts)
            use(literal ? 1 : 0, of: stripEnds)
        }
        if shortcutStrip.isHidden == shown { shortcutStrip.isHidden = !shown }
    }

    /// Writes the text of a shortcut as it was saved, after the word still being typed.
    private func typeShortcut(_ index: Int) {
        guard !replacingWord, !shortcutStrip.isHidden, shortcutsAllowed, shortcutStrip.items.indices.contains(index) else { return }
        // The list may have changed in the app, and the day at midnight.
        let drawn = shortcutStrip.items[index]
        loadShortcuts()
        guard shortcuts.entries.indices.contains(drawn.place), shortcuts.entries[drawn.place].item == drawn.item,
              let text = shortcuts.entries[drawn.place].now else { updateKeyboard(); return }
        swipeRequest += 1
        swiped = nil
        voice.keyPressed()
        automaticSpace = false
        lastSpaceTap = 0
        if editor.hasSelection { forgetComposition() }
        commitOwnedEnglishForInsertion()
        commitAccepted(keepContext: false)
        appendTrackedLine(text)
        endStep()
        edit { editor.insertText(text) }
        recorder.history.endPaste()
        session.reset()
        if !literalField { shortcutEnd = ShortcutEnd(tail: String(text.suffix(32)), editor: editor, document: editor.documentIdentifier) }
        if shift != .locked { shift = .automatic }
        updateKeyboard()
    }

    /// Whether the caret is still at the end of the shortcut typed last. The next edit ends it too.
    private func caretAfterShortcut() -> Bool {
        guard let end = shortcutEnd else { return false }
        let before = editor.contextBefore ?? "", after = editor.contextAfter ?? ""
        // An app may show only the last sentence.
        let there = before.hasSuffix(end.tail) || !before.isEmpty && end.tail.hasSuffix(before)
        if there, end.after == nil { shortcutEnd?.after = after }
        if literalField || editor.hasSelection || editor !== end.editor || editor.documentIdentifier != end.document
            || (end.after == nil ? !there && !withinOwnEditGrace : !there || after != end.after) { shortcutEnd = nil }
        return shortcutEnd != nil
    }

    /// The mode's full name in the middle of the bar, or its short one where Undo, Redo and the keys at
    /// the other end leave too little room.
    private func updateModeName(literal: Bool? = nil) {
        let shown = literal ?? literalField ? TypingMode.english : mode
        var name = shown.name
        if !undoButton.isHidden, let bar = modeButton.superview?.bounds.width, bar > 0 {
            if modeNameWidths[name] == nil {
                modeButton.setTitle(name, for: .normal)
                modeButton.setImage(UIImage(systemName: "arrow.left.arrow.right"), for: .normal)
                modeNameWidths[name] = modeButton.intrinsicContentSize.width
            }
            if modeNameWidths[name]! > bar - 4 * Self.historyButtonWidth { name = shown.shortName }
        }
        if modeButton.currentTitle != name { modeButton.setTitle(name, for: .normal) }
        if modeButton.accessibilityValue != shown.name { modeButton.accessibilityValue = shown.name }
    }

    /// Again when the width of the bar or of the mode chip changes, or the microphone key comes or goes.
    private func placeEmoji() {
        let inCell = predictionButtons[2].isHidden
        // Beside the microphone key, an emoji that would leave a word less room than this is left out, as on Android.
        let wordCell = ((predictions.superview?.bounds.width ?? 0) - modeChipWidth.constant - 3 * 44) / 3
        let fits = voiceKey.isHidden || wordCell >= 56
        for (button, value) in [(emojiSuggestion, inCell || !fits ? nil : suggestedEmoji), (cellEmoji, inCell ? suggestedEmoji : nil)] where button.value != value {
            button.show(value, selected: false, original: false)
            button.titleLabel?.font = .systemFont(ofSize: 22)
            button.accessibilityLabel = value.map { "Replace with emoji \($0)" }
            button.accessibilityHint = "Writes this emoji in place of the word."
        }
    }

    private func updatePage() {
        let hasVoice = voice.offersKey
        if voiceKey.isHidden == hasVoice {
            voiceKey.isHidden = !hasVoice
            hasDictationKey = hasVoice
            placeEmoji()
            placeClose()
        }
        if bottomRowHasGlobe != needsInputModeSwitchKey {
            buildBottomRow(globe: needsInputModeSwitchKey)
            shownPage = nil
        }
        let direct = directPage
        if page == .moreSymbols, let moreKey = pages[.moreSymbols]?[2].first {
            let title = typesDirectly ? ".,?" : "123"
            if moreKey.currentTitle != title {
                moreKey.setTitle(title, for: .normal)
                moreKey.accessibilityLabel = typesDirectly ? "Punctuation" : "Basic symbols"
            }
        }
        let letters = page == .letters
        let numbersTitle = typesDirectly
            ? (letters ? "?१२३" : "क ख") : (letters ? "123" : "ABC")
        if numbersButton.currentTitle != numbersTitle {
            numbersButton.setTitle(numbersTitle, for: .normal)
            // Keeps wide labels (क ख, ABC) off the key's edges; they shrink on narrow phones.
            numbersButton.titleLabel?.font = .systemFont(ofSize: typesDirectly ? 16 : 18)
            let side: CGFloat = typesDirectly ? 5 : 4
            numbersButton.contentEdgeInsets = UIEdgeInsets(top: 0, left: side, bottom: 0, right: side)
            numbersButton.accessibilityLabel = letters ? "Numbers and symbols" : "Letters"
        }
        guard shownPage != page || shownDirectPage != direct || shownNumberRow != showsNumberRow, var rows = keyRows(for: direct) else { return }
        shownPage = page
        shownDirectPage = direct
        shownNumberRow = showsNumberRow
        if showsNumberRow { rows = [numberRowButtons] + rows }
        let hasDirectStop = typesDirectly
        var bottom = bottomRow
        if hasDirectStop {
            let stop = letters ? "।" : "."
            directStopButton.setTitle(stop, for: .normal)
            directStopButton.accessibilityLabel = stop
            bottom.insert(directStopButton, at: bottom.count - 1)
        }
        grid.show(rows: rows, bottom: bottom, directColumns: letters && direct != nil ? 11 : 10,
                  resolvesReplacedKeys: direct != nil, hasDirectStop: hasDirectStop, hasGlobe: bottomRowHasGlobe == true)
    }

    private func keyRows(for direct: NepaliKeyLayout.Layer?) -> [[NativeKeyButton]]? {
        guard let direct else { return pages[page] }
        if shownNumberRow == showsNumberRow, let cached = directRows[direct] { return cached }
        let rows = buildRows(page, NepaliKeyLayout.rows(for: direct), direct: true)
        for (row, buttons) in rows.enumerated() {
            let letters = buttons.filter { $0.directText != nil }
            for (column, button) in letters.enumerated() {
                let values = NepaliKeyLayout.alternates(for: direct, row: row, column: column, numberRowShown: showsNumberRow)
                guard !values.isEmpty else { continue }
                button.directAlternates = values
                button.accessibilityHint = "Hold for alternate characters."
                button.accessibilityCustomActions = values.map { value in
                    UIAccessibilityCustomAction(name: NepaliKeyLayout.accessibilityName(for: value)) { [weak self, weak button] _ in
                        guard let self, let button else { return false }
                        return self.typeDirectAlternate(value, from: button)
                    }
                }
            }
        }
        if direct == .symbols {
            for button in rows[0] { offerHeldDigit(button.directText.flatMap(Self.otherScriptDigit), on: button) }
        }
        directRows[direct] = rows
        return rows
    }

    private func updateCase() {
        guard page == .letters else { return }
        let upper = uppercase
        let symbol = shift == .locked ? "capslock.fill" : (upper ? "shift.fill" : "shift")
        let shiftKey = shownDirectPage.flatMap { directRows[$0]?[2].first } ?? shiftButton
        if shiftKey?.accessibilityIdentifier != symbol {
            shiftKey?.accessibilityIdentifier = symbol
            shiftKey?.setImage(UIImage(systemName: symbol), for: .normal)
            shiftKey?.accessibilityValue = shift == .locked ? (typesDirectly ? "Alternate letters locked" : "Caps lock") : (upper ? "On" : "Off")
        }
        // With capitals always drawn, only Shift tells whether the next letter is one.
        let fill = upper && !showLowercaseKeys && !typesDirectly ? KeyboardColors.activeShift : KeyboardColors.key
        if let shiftKey, shiftKey.restingFill != fill { shiftKey.restingFill = fill }
        guard !typesDirectly else { return }
        typesUppercase = upper
        let drawn = upper || !showLowercaseKeys
        guard shownUppercase != drawn else { return }
        shownUppercase = drawn
        for button in (pages[.letters] ?? []).joined() where button.kind == .character {
            guard let title = button.currentTitle else { continue }
            let value = drawn ? title.uppercased() : title.lowercased()
            button.setTitle(value, for: .normal)
            button.titleLabel?.font = .systemFont(ofSize: Self.letterSize(uppercase: drawn))
            button.titleLift = Self.letterLift(uppercase: drawn)
            button.accessibilityLabel = value
        }
    }

    // MARK: - Voice typing

    /// Fields a dictation may go into. Typing keeps its own rule, `requiresLiteralInput`.
    static func voiceAllowed(secure: Bool, content: UITextContentType?, keyboard: UIKeyboardType?) -> Bool {
        // A field that does not say what it is cannot be told from a password box.
        guard let keyboard, keyboard != .numbersAndPunctuation, !requiresLiteralInput(secure: secure, content: content, keyboard: keyboard) else { return false }
        guard let content else { return true }
        let refused: [UITextContentType] = [.emailAddress, .URL, .username, .telephoneNumber, .postalCode, .creditCardNumber, .creditCardSecurityCode,
                                            .creditCardExpiration, .creditCardExpirationMonth, .creditCardExpirationYear, .creditCardType, .creditCardName,
                                            .creditCardGivenName, .creditCardMiddleName, .creditCardFamilyName, typingPracticeContentType]
        return !refused.contains(content)
    }
    /// The typing practice field of the app's setup guide, which has a page of its own for voice.
    static let typingPracticeContentType = UITextContentType(rawValue: "app.neptype.typing-practice")

    private var hasHomeButton: Bool { testHomeButton ?? UIDevice.current.hasHomeButton }

    static let voiceKeyWidth: CGFloat = 44

    /// The press now on the microphone key began during a swipe or a cursor move, and does nothing.
    private var voicePressIgnored = false

    /// What a key of the grid does when it is pressed.
    @objc private func voiceKeyPressed() {
        voicePressIgnored = !grid.finishHeldKeys()
        if !voicePressIgnored { grid.onPress() }
    }
    @objc private func voiceKeyLeft() { voicePressIgnored = false }

    /// VoiceOver sends this without a press before it.
    @objc private func voiceKeyTapped(_ sender: UIButton) {
        let ignored = voicePressIgnored
        voicePressIgnored = false
        // A letter pressed since then is finished too.
        if !ignored, grid.finishHeldKeys() { startVoice() }
    }
    private func startVoice() {
        if holdsKey({ [weak self] in self?.startVoice() }) { return }
        voice.tapped()
    }

    private func updateVoice() {
        let on = voice.sessionOn
        if voiceKey.accessibilityValue != (on ? "On" : "") {
            voiceKey.accessibilityValue = on ? "On" : ""
            voiceKey.setImage(UIImage(systemName: on ? "mic.fill" : "mic"), for: .normal)
            voiceKey.tintColor = on ? SettingsPanel.blue : KeyboardColors.secondaryText
        }
        let panel = voice.panel
        guard panel != .none else {
            guard let old = voicePanel else { return }
            old.removeFromSuperview()
            voicePanel = nil
            setKeysHidden(false)
            UIAccessibility.post(notification: .screenChanged, argument: voiceKey)
            return
        }
        if voicePanel == nil {
            let view = VoicePanel(globe: buildGlobe(), homeButton: hasHomeButton)
            // First: closing a page below updates the keyboard, which comes back here.
            voicePanel = view
            swipeRequest += 1
            hideAllSuggestions(); hideEmoji(); hideSettings(); hideReport(); hideAddWord()
            grid.cancelTouches()
            stopDeleting()
            view.onPress = { [weak self] in self?.keyTaps.tap() }
            view.onCancel = { [weak self] in self?.voice.cancel() }
            view.onDone = { [weak self] in self?.voice.done() }
            view.onDismiss = { [weak self] in self?.voice.dismissPanel() }
            view.onOpenSettings = { [weak self] in
                self?.openSettingsApp { opened in
                    if opened { self?.voice.dismissPanel() } else { self?.voice.showAccessSteps() }
                }
            }
            view.frame = self.view.bounds
            view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            self.view.addSubview(view)
            setKeysHidden(true)
        }
        voicePanel?.show(panel)
        placeVoicePanel()
    }
    private func placeVoicePanel() {
        guard let voicePanel else { return }
        grid.layoutIfNeeded()
        var row = grid.voiceRow(in: view)
        if let bar = predictions.superview?.frame {
            row.microphone = CGRect(x: bar.maxX - Self.voiceKeyWidth, y: bar.minY, width: Self.voiceKeyWidth, height: bar.height).insetBy(dx: 0, dy: 2)
        }
        voicePanel.row = row
    }

    // MARK: - Settings (the gear in the bar)

    /// Opens over the keys, so the app and its text field stay as they are.
    @objc private func showSettings(_ sender: UIButton) {
        guard settingsPanel == nil, !literalField, !session.isComposing, !replacingWord,
              englishComposition.isEmpty, correctionRestore == nil else { return }
        swipeRequest += 1
        hideAllSuggestions()
        grid.cancelTouches()
        let panel = SettingsPanel(update: refreshUpdateNotice(), barHeight: barHeight.constant, mode: mode, haptics: haptics, keyPreview: grid.showsPreview,
                                  purnabiramSpace: Self.savedPurnabiramSpace, autoCorrectEnglish: Self.savedAutoCorrectEnglish,
                                  swipeTyping: Self.savedSwipeTyping, numberRow: Self.savedNumberRow, showLowercaseKeys: Self.savedShowLowercaseKeys,
                                  oneHanded: UIDevice.current.userInterfaceIdiom == .phone && OneHanded.fits(screen: screenSize) ? oneHanded : nil)
        // Back to the keys right away, as with a mode, so the person sees where they are now.
        panel.onOneHanded = { [weak self] in self?.setOneHanded($0); self?.hideSettings() }
        panel.onPress = { [weak self] in self?.keyTaps.tap() }
        // Back to the keys right away, so the new mode is what the person sees next.
        panel.onMode = { [weak self] in self?.setMode($0); self?.hideSettings() }
        panel.onHaptics = { [weak self] on in
            guard let self else { return }
            (self.testKeyTapSettings ?? KeyTapSettings()).isEnabled = on
            self.refreshKeyTaps()
            // The first tap felt after turning it on shows what the setting does.
            self.keyTaps.tap()
        }
        panel.onOpenSettings = { [weak self, weak panel] in
            guard let self else { return }
            // On, so taps start the first time the keyboard runs with Full Access.
            (self.testKeyTapSettings ?? KeyTapSettings()).isEnabled = true
            self.openSettingsApp { opened in if !opened { panel?.settingsDidNotOpen() } }
        }
        panel.onKeyPreview = { [weak self] on in
            guard let self else { return }
            UserDefaults.standard.set(on, forKey: Self.keyPreviewKey)
            self.grid.showsPreview = on
        }
        panel.onShowLowercaseKeys = { [weak self] on in
            UserDefaults.standard.set(on, forKey: Self.showLowercaseKeysKey)
            self?.showLowercaseKeys = on
            self?.updateKeyboard()
        }
        panel.onPurnabiramSpace = { [weak self] on in
            UserDefaults.standard.set(on, forKey: Self.purnabiramSpaceKey)
            InputSession.purnabiramSpace = on
            self?.updateKeyboard()
        }
        panel.onAutoCorrectEnglish = { [weak self] on in
            UserDefaults.standard.set(on, forKey: Self.autoCorrectEnglishKey)
            self?.reconcileOwnedState()
            self?.updateKeyboard()
        }
        panel.onNumberRow = { [weak self] on in
            UserDefaults.standard.set(on, forKey: Self.numberRowKey)
            guard let self else { return }
            self.directRows.removeAll()
            self.shownPage = nil
            self.shownNumberRow = nil
            self.applyKeyboardHeight()
            self.updateKeyboard()
        }
        panel.onSwipeTyping = { [weak self] on in
            UserDefaults.standard.set(on, forKey: Self.swipeTypingKey)
            guard let self else { return }
            self.swipeRequest += 1
            self.swiped = nil
            self.swipedUse = nil
            self.swipeWarmed = []
            self.swipeWarmPending = []
            self.grid.cancelTouches()
            self.updateKeyboard()
            if on { self.warmSwipeLayout() }
        }
        if voice.isAvailable {
            let settings = VoiceSettings(.standard)
            panel.addVoice(englishWords: settings.englishWords, digits: settings.numbersAsDigits, sessionOn: voice.sessionOn,
                           onEnglishWords: { settings.englishWords = $0 }, onDigits: { settings.numbersAsDigits = $0 },
                           onEnd: { [weak self] in self?.voice.endSession() })
        }
        panel.onClose = { [weak self] in self?.hideSettings() }
        panel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(panel)
        NSLayoutConstraint.activate([
            panel.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            panel.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            panel.topAnchor.constraint(equalTo: view.topAnchor),
            panel.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        setKeysHidden(true)
        settingsPanel = panel
        placeClose()
        UIAccessibility.post(notification: .screenChanged, argument: panel)
    }
    /// Reads what the app noted, when the keyboard appears and when its settings open.
    @discardableResult private func refreshUpdateNotice() -> String? {
        let version = (testUpdateNotice ?? UpdateNotice()).version
        updateDot.isHidden = version == nil
        settingsButton.accessibilityLabel = version == nil ? "Keyboard settings" : "Keyboard settings, update available"
        return version
    }
    private func hideSettings() {
        guard let panel = settingsPanel else { return }
        panel.removeFromSuperview()
        settingsPanel = nil
        setKeysHidden(false)
        updateKeyboard()
        UIAccessibility.post(notification: .screenChanged, argument: settingsButton)
    }
    /// Test hosts answer here in place of iOS.
    var testOpenSettings: ((@escaping (Bool) -> Void) -> Void)?
    /// A keyboard may open Settings and no other app. Extensions have no `UIApplication.shared`,
    /// so the app is found up the responder chain; iOS may still refuse without Full Access.
    private func openSettingsApp(_ done: @escaping (Bool) -> Void) {
        if let testOpenSettings { testOpenSettings(done); return }
        guard let url = URL(string: UIApplication.openSettingsURLString) else { done(false); return }
        open(url, done)
    }
    private func open(_ url: URL, _ done: @escaping (Bool) -> Void) {
        var responder: UIResponder? = self
        while let current = responder {
            if let app = current as? UIApplication {
                app.open(url, options: [:]) { opened in DispatchQueue.main.async { done(opened) } }
                return
            }
            responder = current.next
        }
        done(false)
    }

    /// iOS plays haptics from a keyboard only with Full Access, and iPads have none.
    private var haptics: SettingsPanel.Haptics {
        guard UIDevice.current.userInterfaceIdiom == .phone else { return .unavailable }
        guard testFullAccess ?? hasFullAccess else { return .needsFullAccess }
        return (testKeyTapSettings ?? KeyTapSettings()).isEnabled ? .on : .off
    }

    // MARK: - Emoji

    /// iOS lets no keyboard open Apple's emoji keyboard, so this is our own page.
    @objc private func showEmoji(_ sender: UIButton) {
        guard emojiPanel == nil, !literalField else { return }
        swipeRequest += 1
        hideAllSuggestions()
        grid.cancelTouches()
        let panel = EmojiPanel(frame: view.bounds)
        panel.onPress = { [weak self] in self?.keyTaps.tap() }
        panel.onEmoji = { [weak self] in self?.insertEmoji($0) }
        panel.onLetters = { [weak self] in self?.hideEmoji() }
        panel.onDeleteDown = { [weak self] in self?.startDeleting() }
        panel.onDeleteUp = { [weak self] in self?.stopDeleting() }
        panel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(panel)
        NSLayoutConstraint.activate([
            panel.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            panel.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            panel.topAnchor.constraint(equalTo: view.topAnchor),
            panel.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        setKeysHidden(true)
        emojiPanel = panel
        page = .letters
    }
    private func hideEmoji() {
        guard let panel = emojiPanel else { return }
        stopDeleting()
        panel.removeFromSuperview()
        emojiPanel = nil
        setKeysHidden(false)
        updateKeyboard()
    }
    private func setKeysHidden(_ hidden: Bool) {
        keysHidden = hidden
        placeKeys()
        grid.isHidden = hidden
        predictions.superview?.isHidden = hidden
    }
    /// Preserves an active English composition and drops any restore offer before unrelated text.
    private func commitOwnedEnglishForInsertion() {
        if !englishComposition.isEmpty {
            let word = englishComposition
            switch englishMarkState() {
            case .intact:
                edit { editor.insertText(word) }
            case .lost:
                // Release any span the host still holds but cannot confirm before inserting.
                edit { editor.unmarkText() }
            case .otherDocument, .changed, .selection:
                break
            }
            clearEnglishComposition()
        }
        if correctionRestore != nil {
            _ = releaseRestoreForBoundary()
        }
        englishWord = nil
        tapped = nil
    }

    private func insertEmoji(_ emoji: String) {
        useSwiped()
        swipeRequest += 1
        swiped = nil
        guard !replacingWord else { return }
        guard !literalField else { hideEmoji(); return }
        voice.keyPressed()
        automaticSpace = false
        lastSpaceTap = 0
        commitOwnedEnglishForInsertion()
        commitAccepted(adding: emoji, keepContext: false)
        updateKeyboard()
    }

    override func didReceiveMemoryWarning() {
        super.didReceiveMemoryWarning()
        swipeRequest += 1
        grid.cancelGlide()
        hideEmoji()
    }

    // MARK: - Suggestions

    /// What Space, Return and the highlighted suggestion insert.
    private var acceptedText: String { selectedCandidate() }

    private func selectedCandidate() -> String {
        finishConversion()
        if candidatePage == 0 { return orderedCandidates.first ?? session.roman }
        let page = candidatePageValues(candidatePage)
        return pagedChoice ?? page.dropFirst().first ?? session.roman
    }

    private func refreshCandidates() {
        candidatePage = 0
        pagedChoice = nil
        completions = []
        completionLookup?.cancel()
        completionLookup = nil
        completionRequest += 1
        guard session.isComposing else { orderedCandidates = []; joinedWord = nil; return }
        // The engine already puts a learned word first.
        orderedCandidates = Array(session.candidates.prefix(30))
        addJoinedWord()
        requestCompletions()
    }

    // MARK: Converting in the background

    /// Whether `value` goes into the text field at once and is converted after. A letter of a new
    /// word only shows as typed, so nothing it writes depends on the engine. Other keys, English
    /// and words taken up again from the text are converted first.
    private func convertsLater(_ value: String) -> Bool {
        value.count == 1 && value.allSatisfy { $0.isASCII && $0.isLetter } && convertedSession.language != .english
            && convertedSession.tail == 0 && !convertedSession.continuesNepali && joinedWord == nil
            && convertedSession.composingText == convertedSession.roman
    }

    /// Converts the pending letters off the main thread. Letters typed meanwhile wait for it to
    /// end and then go together, so typing faster than the phone converts skips the steps between.
    private func startConversion() {
        completionLookup?.cancel()
        completionRequest += 1 // whole words for the older letters no longer fit
        guard conversion == nil, !pendingLetters.isEmpty else { return }
        let letters = pendingLetters, before = convertedSession, delay = testConversionDelay
        let result = Converted()
        let work = DispatchWorkItem {
            if delay > 0 { Thread.sleep(forTimeInterval: delay) }
            var session = before
            if session.append(letters) { result.session = session }
        }
        conversion = (letters, work, result)
        work.notify(queue: .main) { [weak self] in self?.conversionEnded(result) }
        Self.conversionQueue.async(execute: work)
    }

    private func conversionEnded(_ result: Converted) {
        guard conversion?.result === result else { return }
        if conversion?.letters == pendingLetters { showConversion(); return }
        conversion = nil
        startConversion()
    }

    /// Takes in the pending letters now, waiting for their lookup when it is already running.
    private func finishConversion() {
        guard !pendingLetters.isEmpty else { return }
        let letters = pendingLetters
        pendingLetters = ""
        if let conversion, conversion.letters == letters {
            conversion.work.wait()
            self.conversion = nil
            if let session = conversion.result.session { convertedSession = session }
        } else {
            dropConversion()
            _ = convertedSession.append(letters)
        }
        refreshCandidates()
        // The emoji on screen may name the word before these letters.
        suggestedEmoji = emoji(for: acceptedText)
    }

    /// An older lookup must never answer for letters typed later.
    private func dropConversion() {
        conversion?.work.cancel()
        conversion = nil
    }

    private func showConversion() {
        guard !pendingLetters.isEmpty else { return }
        finishConversion()
        updateKeyboard()
    }

    /// The emoji `word` names: the chosen Nepali spelling, the English word Nepali + EN keeps,
    /// or the word typed in English mode. Never in password, email and link fields. Every emoji
    /// in the list is one iOS 17 draws.
    private func emoji(for word: String) -> String? {
        guard !literalField else { return nil }
        if let lookup = emojiLookup, lookup.word == word { return lookup.emoji }
        let found = Transliterator().emoji(for: word)
        emojiLookup = (word, found)
        return found
    }

    @objc private func chooseEmojiSuggestion(_ sender: PredictionButton) {
        guard let value = sender.takeTouchedValue() else { return }
        chooseEmoji(value)
    }

    /// The emoji takes the place of the word. Tapping the typed letters after it brings them back.
    private func chooseEmoji(_ value: String) {
        swipeRequest += 1
        swiped = nil
        guard !replacingWord else { return }
        hideAllSuggestions()
        confirmOwnership()
        guard !literalField, value == suggestedEmoji else { updateKeyboard(); return }
        if !session.isComposing {
            chooseEnglishEmoji(value)
            return
        }
        let before = session
        let document = compositionDocumentID
        let space = textFollowsWord ? "" : " "
        _ = session.cancel()
        endComposition()
        appendTrackedLine(space)
        edit { editor.insertText(value + space) }
        tapped = (TappedCompletion(value: value, typed: before.roman), before, document, false)
        automaticSpace = !space.isEmpty
        lastSpaceTap = 0
        shift = shift == .locked ? .locked : .automatic
        updateKeyboard()
    }

    /// Replaces the English word before the caret with its emoji. The typed word stays one tap away.
    private func chooseEnglishEmoji(_ value: String) {
        swipeRequest += 1
        swiped = nil
        guard session.language == .english, let english = englishWord else { updateKeyboard(); return }
        let after = editor.contextAfter ?? ""
        guard (editor.contextBefore ?? "").hasSuffix(english.word),
              after.first.map({ $0.isLetter || $0.isNumber }) != true else { updateKeyboard(); return }
        let typed = english.word
        let space = after.first?.isWhitespace == true ? "" : " "
        let document = editor.documentIdentifier
        let before = session
        removeText(before: typed, after: "") { [weak self] removed in
            guard let self else { return }
            if removed {
                self.edit { self.editor.insertText(value + space) }
                self.tapped = (TappedCompletion(value: value, typed: typed), before, document, false)
            }
            self.englishWord = nil
            self.automaticSpace = !space.isEmpty
            self.lastSpaceTap = 0
            self.shift = self.shift == .locked ? .locked : .automatic
            self.updateKeyboard()
        }
    }

    /// Only for a new word at the end of the text, never while a word already there is changed.
    private var mayComplete: Bool {
        session.isComposing && !literalField && session.language != .english && session.tail == 0 && !session.continuesNepali
            && !textFollowsWord && joinedWord == nil && session.composingText == session.roman && !alternatives.isEmpty
    }

    /// Looked up off the main thread, so the typed letter and its spellings never wait for it.
    private func requestCompletions() {
        guard mayComplete else { return }
        let roman = session.roman, language = session.language
        let request = completionRequest
        let lookup = DispatchWorkItem { [weak self] in
            let found = Transliterator().completions(for: roman, language: language)
            guard !found.isEmpty else { return }
            DispatchQueue.main.async { self?.showCompletions(found, request: request) }
        }
        completionLookup = lookup
        Self.completionQueue.async(execute: lookup)
    }

    private func showCompletions(_ found: [String], request: Int) {
        // An answer for older letters is dropped, and pages already turned stay as they are.
        guard request == completionRequest, mayComplete, candidatePage == 0 else { return }
        completions = found.filter { $0 != session.roman && !alternatives.contains($0) }
        updateBar(literal: literalField)
    }

    /// Each completion on offer, with the part of it typed already.
    private var completionParts: [String: String] {
        guard !completions.isEmpty else { return [:] }
        let spellings = alternatives
        return Dictionary(completions.map { ($0, Completions.typedPart(of: $0, spellings: spellings)) }) { first, _ in first }
    }

    /// Letters typed right before a word may be a new word or the start of that one
    /// (m before aile). The new word comes first; both read as one is the next choice.
    private func addJoinedWord() {
        guard let after = joinedWord?.after else { return }
        joinedWord?.value = ""
        var whole = InputSession()
        whole.setLanguage(session.language)
        guard whole.resume(before: "", after: after, typed: typedRoman[after] ?? ""), whole.append(session.roman),
              let value = whole.candidates.first, !orderedCandidates.contains(value) else { return }
        joinedWord?.value = value
        let first = orderedCandidates.firstIndex { $0 != session.roman }
        orderedCandidates.insert(value, at: first.map { $0 + 1 } ?? orderedCandidates.count)
    }

    private var alternatives: [String] { finishConversion(); return orderedCandidates.filter { $0 != session.roman } }

    /// English lookup choices still reachable after the pending correction was dismissed by paging.
    private var pendingEnglishRemainder: [String]? {
        guard let word = englishWord, let correction = word.correction, correctionDismissed else { return nil }
        let listed = Set(alternatives + [session.roman, correction])
        let extras = word.suggestions.filter { !$0.isEmpty && !listed.contains($0) }
        var seen = Set<String>()
        let choices = Array(alternatives.dropFirst()) + completions + extras
        return choices.filter { $0 != correction && $0 != session.roman && seen.insert($0).inserted }
    }
    private var pendingEnglishPages: Int? {
        guard let remainder = pendingEnglishRemainder else { return nil }
        return 1 + (remainder.count + 1) / 2
    }
    /// English suggestions for a word Nepali + EN keeps in English, when it has no correction.
    private var englishOffers: [String] {
        guard session.language == .nepali, session.isComposing, let word = englishWord,
              word.correction == nil, word.word == session.roman else { return [] }
        return Completions.englishOffers(word.nepaliEnglish, roman: session.roman, listed: alternatives)
    }
    private var englishOfferPages: Int? {
        englishOffers.isEmpty ? nil : Completions.englishPageCount(spellings: alternatives, completions: completions)
    }
    private func candidatePageValues(_ page: Int) -> [String] {
        guard page > 0, let remainder = pendingEnglishRemainder else {
            let offers = englishOffers
            if !offers.isEmpty {
                return Completions.englishPage(session.roman, spellings: alternatives, completions: completions, offers: offers, page: page)
            }
            return Completions.page(session.roman, spellings: alternatives, completions: completions, page: page)
        }
        let start = (page - 1) * 2
        return [session.roman] + Array(remainder.dropFirst(start).prefix(2))
    }

    /// The typed word, the spellings and the best completion; `updateBar` puts the selected one in the middle.
    private func displayedCandidates() -> [String] {
        candidatePageValues(candidatePage)
    }

    private func changeCandidatePage(by offset: Int) {
        if !session.isComposing, !literalField, let last = swiped, swipeAtCaret(literal: literalField) != nil {
            let count = Completions.pageCount(spellings: last.others.count, completions: 0)
            swiped?.page = (last.page + offset + count) % count
            updateKeyboard()
            return
        }
        if !session.isComposing, caretWord != nil, !literalField {
            let pages = max(1, (caretOthers.count + 1) / 2)
            candidatePage = (candidatePage + offset + pages) % pages
            pagedChoice = nil
            updateKeyboard()
            return
        }
        guard session.isComposing, !literalField else { return }
        if pendingCorrection() != nil, candidatePage == 0 {
            // Paging away cancels the pending English correction and exposes the Session choices.
            correctionDismissed = true
            let pages = pendingEnglishPages ?? Completions.pageCount(spellings: alternatives.count, completions: completions.count)
            if pages > 1 {
                candidatePage = offset >= 0 ? 1 : pages - 1
                let page = candidatePageValues(candidatePage)
                pagedChoice = page.dropFirst().first
            } else {
                candidatePage = 0
                pagedChoice = nil
            }
            updateKeyboard()
            return
        }
        let count = pendingEnglishPages ?? englishOfferPages ?? Completions.pageCount(spellings: alternatives.count, completions: completions.count)
        candidatePage = (candidatePage + offset + count) % count
        let page = candidatePageValues(candidatePage)
        // The accepted word must always be one the user can see.
        pagedChoice = candidatePage == 0 ? nil : page.dropFirst().first
        updateKeyboard()
    }

    @objc private func swipeCandidates(_ gesture: UISwipeGestureRecognizer) {
        changeCandidatePage(by: gesture.direction == .left ? 1 : -1)
    }

    @objc private func chooseCandidate(_ sender: PredictionButton) {
        guard let value = sender.takeTouchedValue() else { return }
        choose(value)
    }

    private func applyPendingCorrectionChoice() -> Bool {
        refreshEnglishForBoundary()
        guard let pending = pendingCorrection() else { return false }
        switch convertedSession.language {
        case .english:
            guard englishMarkState() == .intact else { clearEnglishComposition(); return false }
        case .nepali:
            guard ownedMarkState(expected: shownText, editor: compositionEditor, document: compositionDocumentID) == .intact else { forgetComposition(); return false }
        default:
            return false
        }
        applyPendingCorrection(pending, boundary: " ")
        correctionRestore?.addedSpace = true
        lastSpaceTap = 0
        return true
    }

    private func choose(_ value: String) {
        guard !typesDirectly else { return }
        guard !replacingWord else { return }
        hideAllSuggestions()
        if !session.isComposing, let last = swipeAtCaret(literal: literalField),
           value == last.choice.text || last.others.contains(where: { $0.text == value }) {
            chooseSwipe(value)
            return
        }
        swipeRequest += 1
        swiped = nil
        if let restore = correctionRestore {
            guard restoreMarkState() == .intact else { clearRestore(); updateKeyboard(); return }
            guard value == restore.original else { updateKeyboard(); return }
            restoreCorrectedWord()
            return
        }
        if let pending = pendingCorrection(), value == pending.correction {
            if applyPendingCorrectionChoice() {
                shift = shift == .locked ? .locked : .automatic
                updateKeyboard()
            } else { updateKeyboard() }
            return
        }
        if !session.isComposing, fullStopChoices.contains(value) { replaceFullStop(with: value); return }
        if !session.isComposing, englishSuggestionsEnabled, let english = englishWord, value == english.word || english.suggestions.contains(value) {
            chooseEnglish(english, value)
            return
        }
        if !session.isComposing, value == tapped?.word.typed { restoreTypedLetters(); return }
        if !session.isComposing { replaceCaretWord(with: value); return }
        confirmOwnership()
        if session.isComposing, completions.contains(value) { complete(value); return }
        if session.isComposing, let english = englishWord,
           english.word == session.roman, value != session.roman,
           value == english.correction || english.suggestions.contains(value) {
            chooseNepaliEnglish(english, value)
            return
        }
        guard !literalField, session.isComposing, ([session.roman] + alternatives).contains(value) else { updateKeyboard(); return }
        if let joined = joinedWord, joined.value == value { joinWords(joined.after, as: value); return }
        // A tap on the suggestion already shown first chose nothing new: it counts as a use.
        let roman = session.roman, learns = !session.continuesNepali, shownFirst = orderedCandidates.first
        let space = textFollowsWord ? "" : " "
        if value == session.roman { correctionDismissed = true }
        commit(value, adding: space, keepContext: true)
        if learns { remember(roman, value: value, picked: value != shownFirst) }
        automaticSpace = !space.isEmpty
        lastSpaceTap = 0
        shift = shift == .locked ? .locked : .automatic
        updateKeyboard()
    }

    /// Commits a paged/All-suggestions English lookup choice over the owned Roman composition.
    private func chooseNepaliEnglish(_ english: EnglishWord, _ value: String) {
        let markState = session.isComposing
            ? ownedMarkState(expected: shownText, editor: compositionEditor, document: compositionDocumentID)
            : .lost
        guard !literalField, session.isComposing, english.word == session.roman, markState == .intact else {
            if session.isComposing {
                if markState == .lost { edit { editor.unmarkText() } }
                forgetSessionComposition()
            }
            updateKeyboard()
            return
        }
        let space = textFollowsWord ? "" : " "
        let pending = PendingCorrection(typed: english.word, correction: value, runnerUp: nil, bestNepali: nil)
        applyPendingCorrection(pending, boundary: space)
        automaticSpace = !space.isEmpty
        lastSpaceTap = 0
        shift = shift == .locked ? .locked : .automatic
        updateKeyboard()
    }

    // MARK: - Completions

    /// Writes a whole word for unfinished letters. They are not a spelling of it, so they go
    /// into neither the saved spellings nor typedRoman.
    private func complete(_ value: String) {
        let before = session
        guard mayComplete, session.complete(value) else { updateKeyboard(); return }
        let document = compositionDocumentID
        endComposition()
        appendTrackedLine(" ")
        edit { editor.insertText(value + " ") }
        tapped = (TappedCompletion(value: value, typed: before.roman), before, document, false)
        automaticSpace = true
        lastSpaceTap = 0
        shift = shift == .locked ? .locked : .automatic
        updateKeyboard()
    }

    /// The completion just tapped, while the caret is still beside it.
    private func tappedAtCaret(literal: Bool) -> TappedCompletion? {
        guard let last = tapped else { return nil }
        guard !replacingWord, correctionRestore == nil else { return nil }
        let there = last.word.written(before: contextBeforeIncludingOwned(), after: contextAfterIncludingOwned()) != nil
        if there { tapped?.seen = true }
        if literal || session.isComposing || editor.hasSelection || editor.documentIdentifier != last.document
            || (!there && (last.seen || !withinOwnEditGrace)) { tapped = nil }
        return tapped?.word
    }

    /// A wrong tap: the typed letters come back as the word being typed.
    private func restoreTypedLetters() {
        guard let last = tapped, tappedAtCaret(literal: literalField) != nil else { updateKeyboard(); return }
        tapped = nil
        // The host may still report the text from before the tap; the word then has its space.
        let written = last.word.written(before: contextBeforeIncludingOwned(), after: contextAfterIncludingOwned()) ?? last.word.value + " "
        automaticSpace = false
        heldKeys = []
        removeText(before: written, after: "", settleFirst: withinOwnEditGrace) { [weak self] removed in
            guard let self else { return }
            let held = self.heldKeys ?? []
            self.heldKeys = nil
            if removed, last.session.roman.isEmpty {
                // English mode writes letters straight into the text: they go back the same way.
                self.edit { self.editor.insertText(last.word.typed) }
                self.invalidateLineState()
            } else if removed {
                self.session = last.session
                self.compositionDocumentID = self.editor.documentIdentifier
                self.compositionEditor = self.editor
                self.refreshCandidates()
                self.refreshMarked()
                self.invalidateLineState()
            }
            self.updateKeyboard()
            self.keysAfterReplacing = held
        }
    }

    // MARK: - Swipe typing

    /// Any new key-grid touch makes an earlier pending swipe result stale; record the field
    /// so a lift during a field or mode change cannot target the new context.
    private func beginKeyTouch() {
        swipeRequest += 1
        swiped = nil
        historyStays = false
        touchEditor = editor
        touchDocument = editor.documentIdentifier
        touchPage = page
        touchMode = mode
    }

    private func swipeKeys(from keys: [(Character, CGRect)]) -> [SwipeKey] {
        keys.map { SwipeKey(letter: String($0.0), x: Double($0.1.minX), y: Double($0.1.minY),
                            width: Double($0.1.width), height: Double($0.1.height)) }
    }

    private static let swipeOpeningDelimiters: Set<Character> = [
        "(", "[", "{", "<", "“", "‘", "«", "「", "『", "（", "《", "〈",
    ]

    /// One leading space is needed before a swiped word after non-whitespace text,
    /// except after an opening bracket/quote. Straight quotes open only at the start or
    /// after whitespace/opening bracket; a closing straight quote still needs the space.
    private func swipeNeedsLeadingSpace(before context: String?) -> Bool {
        guard let context, let last = context.last else { return false }
        if last.isWhitespace || Self.swipeOpeningDelimiters.contains(last) { return false }
        guard last == "\"" || last == "'" else { return true }
        guard let previous = context.dropLast().last else { return false }
        return !previous.isWhitespace && !Self.swipeOpeningDelimiters.contains(previous)
    }

    /// Prepares the word lists of the typing mode once, in the background.
    private func warmSwipeLayout() {
        let language = convertedSession.language
        guard swipeEligible, !swipeWarmed.contains(language), !swipeWarmPending.contains(language), page == .letters else { return }
        let keys = grid.letterKeys()
        guard !keys.isEmpty else { return }
        let layout = swipeKeys(from: keys)
        swipeWarmPending.insert(language)
        testSwipeWarmCount += 1
        Self.swipeQueue.async { [weak self] in
            let start = ProcessInfo.processInfo.systemUptime
            let ready = Transliterator().swipeWarm(keys: layout, mode: language)
            let ms = (ProcessInfo.processInfo.systemUptime - start) * 1000
            Self.swipeLog.debug("warm \(ms, format: .fixed(precision: 2)) ms ready=\(ready, privacy: .public)")
            DispatchQueue.main.async {
                self?.swipeWarmPending.remove(language)
                if ready { self?.swipeWarmed.insert(language) }
            }
        }
    }

    /// The swiped word while the caret is still right after the word and space we inserted.
    private func swipeAtCaret(literal: Bool) -> SwipedWord? {
        guard let last = swiped, !replacingWord else { return nil }
        let tail = last.choice.text + " "
        let there = (editor.contextBefore ?? "").hasSuffix(tail)
        if there { swiped?.seen = true }
        if literal || page != .letters || isComposing || editor.hasSelection || !englishSuggestionsEnabled
            || editor !== last.editor || editor.documentIdentifier != last.document
            || (!there && (last.seen || !withinOwnEditGrace)) {
            swiped = nil
            return nil
        }
        return swiped
    }

    private func swipePage() -> [String] {
        guard let last = swipeAtCaret(literal: literalField) else { return [] }
        return Completions.page(last.choice.text, spellings: last.others.map(\.text), completions: [], page: last.page)
    }

    private func swipeLetterCase(hasTypedComposition: Bool) -> String {
        if shift == .locked { return "upper" }
        if hasTypedComposition { return shift == .on ? "title" : "lower" }
        return uppercase ? "title" : "lower"
    }

    /// Whether a swipe may be decoded and written here now.
    private var maySwipe: Bool {
        Self.savedSwipeTyping && !literalField && !typesDirectly && !replacingWord && !editor.hasSelection
            && page == .letters && convertedSession.tail == 0 && englishSuggestionsEnabled
    }

    /// What a swipe writes for the Nepali + EN or All Nepali word being typed: the choice Space
    /// would write, but never an English correction, as when the person taps their own word.
    private var wordBeforeSwipe: String {
        guard isComposing else { return "" }
        return pendingCorrection(validateMark: false) == nil ? acceptedText : session.roman
    }

    private func finishSwipe(points: [CGPoint], keys: [(Character, CGRect)]) {
        guard let startEditor = touchEditor, let startDocument = touchDocument,
              editor === startEditor, editor.documentIdentifier == startDocument,
              page == touchPage, mode == touchMode, maySwipe else { return }
        showConversion() // the swipe follows every letter typed before it
        let targetEditor = editor, document = startDocument
        swipeRequest += 1
        let request = swipeRequest
        let startMode = mode
        let expectedWord = (session.roman, wordBeforeSwipe)
        let expectedComposition = englishComposition
        let expectedCompositionEditor = englishCompositionEditor
        let expectedCompositionDocument = englishCompositionDocument
        let expectedRestore = correctionRestore != nil
        let expectedBefore = targetEditor.contextBefore
        let expectedAfter = targetEditor.contextAfter
        let letterCase = swipeLetterCase(hasTypedComposition: isComposing || !expectedComposition.isEmpty)
        let path = points.map { [Double($0.x), Double($0.y)] }
        let layout = swipeKeys(from: keys)
        var sentence = session
        if isComposing { _ = sentence.select(expectedWord.1) }
        let state = sentence
        let delay = testSwipeDelay
        let override = testSwipeOverride
        let fail = testSwipeFails
        testSwipeDecodeCount += 1
        Self.swipeQueue.async { [weak self] in
            if delay > 0 { Thread.sleep(forTimeInterval: delay) }
            let start = ProcessInfo.processInfo.systemUptime
            let choices: [SwipeChoice]
            if fail {
                choices = []
            } else if state.language != .english, override == nil {
                choices = state.swipe(points: path, keys: layout, letterCase: letterCase)
            } else {
                let words = override?(points, layout, letterCase) ?? Transliterator().swipe(points: path, keys: layout, letterCase: letterCase)
                choices = words.map { SwipeChoice(text: $0, roman: $0) }
            }
            let ms = (ProcessInfo.processInfo.systemUptime - start) * 1000
            Self.swipeLog.debug("decode \(ms, format: .fixed(precision: 2)) ms ok=\(!choices.isEmpty, privacy: .public)")
            guard !choices.isEmpty else { return }
            DispatchQueue.main.async { [weak self] in
                guard let self, self.swipeRequest == request,
                      self.editor === targetEditor, self.editor.documentIdentifier == document,
                      self.mode == startMode, self.maySwipe,
                      self.editor.contextBefore == expectedBefore, self.editor.contextAfter == expectedAfter,
                      (self.session.roman, self.wordBeforeSwipe) == expectedWord,
                      self.englishComposition == expectedComposition,
                      self.englishCompositionEditor === expectedCompositionEditor,
                      self.englishCompositionDocument == expectedCompositionDocument,
                      (self.correctionRestore != nil) == expectedRestore else { return }
                self.applySwipeResult(choices, targetEditor: targetEditor, document: document)
            }
        }
    }

    /// Finishes the word being typed, if there is one, and writes the swiped word and a space.
    private func applySwipeResult(_ choices: [SwipeChoice], targetEditor: NepTypeDocumentEditing, document: UUID) {
        guard let best = choices.first else { return }
        endStep()
        // Hosts can report context from before our edit for one turn; use the boundary we know.
        let ahead: String?
        if !englishComposition.isEmpty {
            guard englishMarkState() == .intact else { return }
            // Commit the typed word as typed plus one space, never its pending correction.
            commitEnglishComposition(boundary: " ")
            ahead = " "
        } else if let restore = correctionRestore {
            // Commit the restore span before inserting the swiped word in the same turn.
            guard restoreMarkState() == .intact, releaseRestoreForBoundary() else { return }
            ahead = restore.corrected + restore.boundary
        } else if isComposing {
            confirmOwnership()
            guard isComposing else { updateKeyboard(); return }
            let word = wordBeforeSwipe
            let text = String((contextBeforeIncludingOwned() ?? shownText).dropLast(shownText.count)) + word
            let space = swipeNeedsLeadingSpace(before: text) ? " " : ""
            if word == acceptedText { commitAccepted(adding: space, keepContext: true) }
            else { commit(word, adding: space, keepContext: true) }
            ahead = text + space
        } else {
            ahead = editor.contextBefore
        }
        guard editor === targetEditor, editor.documentIdentifier == document, maySwipe else { updateKeyboard(); return }
        useSwiped()
        writeSwiped(best, others: Array(choices.dropFirst()), after: swipeNeedsLeadingSpace(before: ahead) ? " " : "",
                    in: targetEditor, document: document, before: convertedSession.language == .english ? nil : session)
        if convertedSession.language != .english { swipedUse = (best, targetEditor, document) }
    }

    /// Writes a swiped word and its space, and gives the next word the same sentence as if it had been typed.
    private func writeSwiped(_ choice: SwipeChoice, others: [SwipeChoice], after space: String,
                             in targetEditor: NepTypeDocumentEditing, document: UUID, before: InputSession?) {
        let text = space + choice.text + " "
        appendTrackedLine(text)
        edit { editor.insertText(text) }
        if var sentence = before {
            _ = sentence.swiped(choice)
            session = sentence
            if choice.text != choice.roman, typedRoman.count < 400 { typedRoman[choice.text] = choice.roman }
        }
        englishWord = nil
        tapped = nil
        correctionDismissed = false
        automaticSpace = true
        lastSpaceTap = 0
        shift = shift == .locked ? .locked : .automatic
        lastShiftTap = 0
        swiped = SwipedWord(choice: choice, others: others, editor: targetEditor, document: document,
                            before: before, seen: false, page: 0)
        updateKeyboard()
    }

    /// The person went on after a swipe, so a learned word it wrote counts as used.
    private func useSwiped() {
        guard let use = swipedUse else { return }
        swipedUse = nil
        guard editor === use.editor, editor.documentIdentifier == use.document else { return }
        remember(use.choice.roman, value: use.choice.text, picked: false)
    }

    /// Tapping an alternative replaces the swiped word and its space through the safe removal path.
    private func chooseSwipe(_ value: String) {
        guard maySwipe, let last = swipeAtCaret(literal: literalField),
              value != last.choice.text, let choice = last.others.first(where: { $0.text == value }),
              editor === last.editor, editor.documentIdentifier == last.document,
              (editor.contextBefore ?? "").hasSuffix(last.choice.text + " "),
              contextAfterIncludingOwned().first.map({ $0.isLetter || $0.isNumber }) != true else {
            updateKeyboard()
            return
        }
        swipeRequest += 1
        swipedUse = nil
        removeText(before: last.choice.text + " ", after: "") { [weak self] removed in
            guard let self else { return }
            guard removed, self.editor === last.editor, self.editor.documentIdentifier == last.document,
                  !self.literalField, !self.editor.hasSelection else {
                self.updateKeyboard()
                return
            }
            self.invalidateLineState()
            self.writeSwiped(choice, others: [last.choice] + last.others.filter { $0 != choice }, after: "",
                             in: last.editor, document: last.document, before: last.before)
            if last.before != nil { self.remember(choice.roman, value: choice.text) }
        }
        updateKeyboard()
    }

    // MARK: - English words

    /// Suggestions for the word at the caret, including English mode's own marked composition
    /// once even when the host excludes marked text from surrounding context.
    private func updateEnglishWord(literal: Bool) {
        let selection = editor.hasSelection
        selectionActive = selection
        guard !literal, !replacingWord, !selection else {
            englishWord = nil
            return
        }
        let language = convertedSession.language
        switch language {
        case .english:
            // Keep the word available for the emoji suggestion even when the host hides
            // suggestions; pending correction and the bar apply their own host guard.
            guard correctionRestore == nil else { englishWord = nil; return }
            englishWord = englishLookup(literal: literal)
        case .nepali:
            guard Self.savedAutoCorrectEnglish, !hostAutocorrectionOff, isComposing,
                  convertedSession.tail == 0 else { englishWord = nil; return }
            let result = englishLookup(literal: literal)
            // Kept for a correction, or for suggestions the engine says belong in this bar.
            englishWord = result?.correction != nil || result?.nepaliEnglish.isEmpty == false ? result : nil
        default:
            englishWord = nil
        }
    }

    /// The host can turn word suggestions off, though the word at the caret is still known for its emoji.
    private var englishSuggestionsEnabled: Bool {
        (testAutocorrection ?? textDocumentProxy.autocorrectionType) != .no
    }

    /// The typed word and the two best suggestions; nothing when there are none. `updateBar` puts the typed word in the middle.
    private func englishPage() -> [String] {
        guard englishSuggestionsEnabled, let englishWord, !englishWord.suggestions.isEmpty else { return [] }
        return [englishWord.word] + englishWord.suggestions.prefix(2)
    }

    /// A tap on a suggestion replaces the typed word with it and a space; a tap on the typed
    /// word keeps it and adds the space. The typed word stays one tap away afterwards.
    private func chooseEnglish(_ english: EnglishWord, _ value: String) {
        let after = contextAfterIncludingOwned()
        guard !literalField, (contextBeforeIncludingOwned() ?? "").hasSuffix(english.word),
              after.first.map({ $0.isLetter || $0.isNumber }) != true else { updateKeyboard(); return }
        let space = after.first?.isWhitespace == true ? "" : " "
        let hadComposition = !englishComposition.isEmpty
        if hadComposition {
            switch englishMarkState() {
            case .intact: break
            default:
                clearEnglishComposition()
                updateKeyboard()
                return
            }
        }
        let finish = { [weak self] in
            guard let self else { return }
            self.englishWord = nil
            self.automaticSpace = !space.isEmpty
            self.lastSpaceTap = 0
            self.shift = self.shift == .locked ? .locked : .automatic
            self.updateKeyboard()
        }
        tapped = nil
        if hadComposition {
            clearRestore()
            appendTrackedLine(space)
            if value == english.word {
                edit { editor.insertText(english.word + space) }
                clearEnglishComposition()
                finish()
                return
            }
            let document = editor.documentIdentifier
            let before = session
            edit { editor.insertText(value + space) }
            clearEnglishComposition()
            tapped = (TappedCompletion(value: value, typed: english.word), before, document, false)
            finish()
            return
        }
        guard value != english.word else {
            edit(typed: space) { editor.insertText(space) }
            appendTrackedLine(space)
            finish()
            return
        }
        let document = editor.documentIdentifier
        let before = session
        removeText(before: english.word, after: "") { [weak self] removed in
            guard let self else { return }
            if removed {
                self.appendTrackedLine(space)
                self.edit { self.editor.insertText(value + space) }
                self.tapped = (TappedCompletion(value: value, typed: english.word), before, document, false)
                self.invalidateLineState()
            }
            finish()
        }
    }

    // MARK: - All suggestions

    /// Everything the bar could show for the word being typed or the word at the caret.
    private func allSuggestions(literal: Bool) -> (values: [String], selected: String, original: String)? {
        guard !literal, !typesDirectly else { return nil }
        if let last = swipeAtCaret(literal: literal) {
            return ([last.choice.text] + last.others.map(\.text), last.choice.text, "")
        }
        if let pending = pendingCorrection() {
            var values = [pending.typed, pending.correction]
            let extras: [String]
            if convertedSession.language == .english {
                extras = englishWord?.suggestions ?? []
            } else {
                extras = alternatives + (englishWord?.suggestions ?? []) + completions
            }
            for value in extras where !value.isEmpty && !values.contains(value) { values.append(value) }
            return (values, pending.correction, pending.typed)
        }
        if let restore = correctionRestore { return ([restore.original], restore.original, restore.original) }
        if session.isComposing {
            var extras = englishOffers + alternatives + completions
            if correctionDismissed, let word = englishWord, let correction = word.correction {
                extras = [correction] + word.suggestions + extras
            }
            var seen = Set<String>()
            let values = ([session.roman] + extras).filter { !$0.isEmpty && seen.insert($0).inserted }
            return (values, acceptedText, session.roman)
        }
        if englishSuggestionsEnabled, let englishWord, !englishWord.suggestions.isEmpty {
            return ([englishWord.word] + englishWord.suggestions, englishWord.word, englishWord.word)
        }
        guard let caretWord else { return nil }
        let others = caretOthers
        return others.isEmpty ? nil : ([caretWord.text] + others, caretWord.text, tapped?.word.typed ?? caretRoman)
    }

    /// The word to report: how it was typed, and what it became. A finished word typed before
    /// this keyboard opened has no known Roman, so it cannot be reported from here.
    private func wordToReport(literal: Bool) -> (typed: String, gave: String, choices: [String])? {
        // The letters a swipe was read as were not typed, so a swiped word is not reported.
        guard session.language != .english, swipeAtCaret(literal: literal) == nil,
              let all = allSuggestions(literal: literal), all.values.count > 1 else { return nil }
        let typed = session.isComposing ? session.roman : caretRoman
        guard !typed.isEmpty, typed.count <= 64, all.selected.count <= 64 else { return nil }
        // Whole words offered for unfinished letters are guesses, not spellings of it.
        let others = session.isComposing ? alternatives : all.values
        return (typed, all.selected, Array(others.filter { $0 != typed && $0 != all.selected && $0.count <= 64 }.prefix(5)))
    }

    /// The chevron appears when the bar cannot show every suggestion, and for every Nepali
    /// word that can be reported or edited: "Wrong word?" and "Edit word" are at the end of the list.
    private func updateAllSuggestions(literal: Bool) {
        let all = allSuggestions(literal: literal)
        let count = all?.values.count ?? 0
        if let panel = candidatePanel {
            guard let all, count > 1 else { hideAllSuggestions(); return }
            let rows = wordRows(literal: literal)
            panel.show(all.values, selected: all.selected, original: all.original, completions: completionParts, word: rows.word, reports: rows.reports)
        }
        let hidden = candidatePanel == nil && count <= predictionButtons.count && wordToReport(literal: literal) == nil
            && (session.isComposing || count < 2 || savedEntry(literal: literal) == nil)
        if moreButton.isHidden != hidden { moreButton.isHidden = hidden }
        moreButton.accessibilityLabel = candidatePanel == nil ? "Show all \(count) suggestions" : "Hide all suggestions"
    }

    @objc private func toggleAllSuggestions(_ sender: UIButton) {
        if candidatePanel != nil { hideAllSuggestions(); updateKeyboard(); return }
        swipeRequest += 1
        // The chevron stays on screen while a chosen word is written: keep the tap for then
        // instead of dropping it. A second tap before then takes it back.
        if replacingWord { toggleAfterReplacing.toggle(); return }
        guard let all = allSuggestions(literal: literalField) else { return }
        grid.cancelTouches()
        let panel = CandidatePanel(frame: grid.frame)
        panel.onChoose = { [weak self] in self?.keyTaps.tap(); self?.choose($0) }
        panel.onReport = { [weak self] in self?.keyTaps.tap(); self?.showReport() }
        panel.onWord = { [weak self] in self?.keyTaps.tap(); self?.openMyWord() }
        panel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(panel)
        NSLayoutConstraint.activate([
            panel.leadingAnchor.constraint(equalTo: grid.leadingAnchor),
            panel.trailingAnchor.constraint(equalTo: grid.trailingAnchor),
            panel.topAnchor.constraint(equalTo: grid.topAnchor),
            panel.bottomAnchor.constraint(equalTo: grid.bottomAnchor)
        ])
        let rows = wordRows(literal: literalField)
        panel.show(all.values, selected: all.selected, original: all.original, completions: completionParts, word: rows.word, reports: rows.reports)
        candidatePanel = panel
        grid.isHidden = true
        moreButton.setImage(UIImage(systemName: "chevron.up"), for: .normal)
        updateKeyboard()
        UIAccessibility.post(notification: .layoutChanged, argument: panel)
    }

    private func hideAllSuggestions() {
        guard let panel = candidatePanel else { return }
        panel.removeFromSuperview()
        candidatePanel = nil
        grid.isHidden = emojiPanel != nil || reportPanel != nil || addWordPanel != nil
        moreButton.setImage(UIImage(systemName: "chevron.down"), for: .normal)
    }

    // MARK: - Wrong word?

    /// Opens over the keys. The word and the text stay as they are.
    private func showReport() {
        guard reportPanel == nil, savedEntry(literal: literalField) == nil, let word = wordToReport(literal: literalField) else { return }
        swipeRequest += 1
        hideAllSuggestions()
        grid.cancelTouches()
        let mode = session.language == .allNepali ? "all" : "mixed"
        let panel = ReportPanel(barHeight: barHeight.constant, typed: word.typed, gave: word.gave, choices: word.choices)
        panel.onPress = { [weak self] in self?.keyTaps.tap() }
        panel.onClose = { [weak self] in self?.hideReport() }
        panel.onSend = { [weak self] expected, noneOfThese in
            // The suggestions go too, so the app can show the same choices; they are never sent.
            var report = ["kind": "word", "platform": "ios", "mode": mode, "typed": word.typed, "gave": word.gave, "choices": word.choices.joined(separator: "\n"),
                          "version": Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "",
                          "words": String(EngineWords.revision)]
            if let expected { report["expected"] = expected }
            if noneOfThese { report["comment"] = "None of the suggestions" }
            return self?.testSaveReport?(report) ?? ReportMailbox().add(report)
        }
        reportPanel = panel
        cover(with: panel)
    }
    private func hideReport() {
        guard let panel = reportPanel else { return }
        panel.removeFromSuperview()
        reportPanel = nil
        setKeysHidden(false)
        updateKeyboard()
    }

    // MARK: - My words

    private func loadMyWords() {
        guard myWords.load() else { return }
        myWordsChanged()
    }
    private func myWordsChanged() {
        myWordsVersion += 1
        // Its other spellings are looked up again.
        caretWord = nil
        caretChoices = []
    }

    /// The entry the word in the full list comes from. Asked while that list is open, not on each key.
    private func savedEntry(literal: Bool) -> MyWords.Entry? {
        guard session.language != .english, let all = allSuggestions(literal: literal) else { return nil }
        if let last = swipeAtCaret(literal: literal) {
            // The other choices may hold a saved word too, from another spelling of the same path.
            return myWords.entry(typed: last.choice.roman, written: last.choice.text, language: session.language)
                ?? last.others.lazy.compactMap { [self] other in
                    myWords.entry(typed: other.roman, written: other.text, language: session.language).flatMap { other.text.contains($0.word) ? $0 : nil }
                }.first
        }
        guard session.isComposing else {
            // The suggestions of a finished word are for the Roman it was looked up by, known or not.
            let word = caretWord?.text ?? all.selected
            return myWords.entry(typed: caretRoman.isEmpty ? WordAtCaret.romanize(word) : caretRoman, written: word, language: session.language)
        }
        // A word taken up again is known by what stands in the text, too.
        return myWords.entry(typed: session.roman, written: session.continuesNepali ? all.selected : "", language: session.language)
    }
    /// The rows under the full list. A word from My words is never reported: the report would carry it.
    private func wordRows(literal: Bool) -> (word: CandidatePanel.WordRow?, reports: Bool) {
        if savedEntry(literal: literal) != nil { return (.edit, false) }
        return (spellingToAdd(literal: literal) == nil ? nil : .add, wordToReport(literal: literal) != nil)
    }
    /// The letters being typed, when they can be a spelling in My words.
    private func spellingToAdd(literal: Bool) -> String? {
        guard !literal, !typesDirectly, session.language != .english, session.isComposing, !session.continuesNepali,
              (1...64).contains(session.roman.count), session.roman.allSatisfy({ $0.isASCII && $0.isLetter }) else { return nil }
        return session.roman
    }

    private func openMyWord() {
        if let entry = savedEntry(literal: literalField) {
            // Without Full Access the keyboard cannot hand the entry over: the app shows the list.
            if voiceFullAccess { myWords.wait(for: entry.roman) }
            openMyWordsInApp(orShow: "Edit word")
        } else if let roman = spellingToAdd(literal: literalField) {
            let title = "Add \(roman)"
            guard voiceFullAccess else { showSteps(title); return }
            // Whole words offered for unfinished letters, and the word after joined to this one, are not spellings of it.
            let choices = alternatives.filter { $0 != joinedWord?.value && $0.count <= 64 } + [roman]
            let panel = AddWordPanel(barHeight: barHeight.constant, title: title, choices: choices, typed: roman)
            panel.onSave = { [weak self] in self?.saveMyWord($0, for: roman) }
            panel.onOther = { [weak self] in
                guard let self else { return }
                self.myWords.wait(for: roman)
                self.openMyWordsInApp(orShow: title)
            }
            showAddWord(panel)
        }
    }
    /// Nil when it is saved: the word being typed then shows it first, and the text stays as it is.
    private func saveMyWord(_ word: String, for roman: String) -> String? {
        if let problem = myWords.change(saving: .init(roman: roman, word: word)) { return MyWords.message(problem) }
        myWordsChanged()
        session.refreshLearned()
        refreshCandidates()
        hideAddWord()
        return nil
    }
    private func openMyWordsInApp(orShow title: String) {
        voiceOpenApp(MyWords.address) { [weak self] opened in
            if opened { self?.hideAllSuggestions(); self?.hideAddWord() } else { self?.showSteps(title) }
        }
    }
    private func showSteps(_ title: String) {
        let panel = AddWordPanel(barHeight: barHeight.constant, stepsTitle: title)
        panel.onOpen = { [weak self] in self?.openMyWordsInApp(orShow: title) }
        showAddWord(panel)
    }
    /// Opens over the keys. The word and the text stay as they are.
    private func showAddWord(_ panel: AddWordPanel) {
        swipeRequest += 1
        addWordPanel?.removeFromSuperview()
        addWordPanel = panel
        hideAllSuggestions()
        grid.cancelTouches()
        panel.onPress = { [weak self] in self?.keyTaps.tap() }
        panel.onClose = { [weak self] in self?.hideAddWord() }
        cover(with: panel)
    }
    private func hideAddWord() {
        guard let panel = addWordPanel else { return }
        panel.removeFromSuperview()
        addWordPanel = nil
        setKeysHidden(false)
        updateKeyboard()
    }
    /// Directly left of the microphone key, so that a second tap on close does not start voice typing.
    private func placeClose() {
        let inset = voiceKey.isHidden ? 0 : Self.voiceKeyWidth
        settingsPanel?.closeInset = inset
        reportPanel?.closeInset = inset
        addWordPanel?.closeInset = inset
    }
    /// Puts a page over the whole keyboard and hides the keys under it.
    private func cover(with panel: UIView) {
        placeClose()
        panel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(panel)
        NSLayoutConstraint.activate([
            panel.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            panel.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            panel.topAnchor.constraint(equalTo: view.topAnchor),
            panel.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        setKeysHidden(true)
        UIAccessibility.post(notification: .screenChanged, argument: panel)
    }

    // MARK: - Changing a finished word

    private var caretRoman: String {
        guard let caretWord else { return "" }
        return caretWord.isRoman ? caretWord.text : typedRoman[caretWord.text] ?? ""
    }
    private func updateCaretWord(literal: Bool) {
        guard !literal, !session.isComposing, !replacingWord, session.language != .english, editor.hasSelection == false,
              let word = WordAtCaret(contextBefore: editor.contextBefore, contextAfter: editor.contextAfter) else {
            if caretWord != nil { caretWord = nil; caretChoices = []; candidatePage = 0; pagedChoice = nil }
            return
        }
        guard word != caretWord else { return }
        if word.text != caretWord?.text {
            candidatePage = 0
            pagedChoice = nil
            let roman = word.isRoman ? word.text : typedRoman[word.text] ?? WordAtCaret.romanize(word.text)
            var lookup = InputSession()
            lookup.setLanguage(session.language)
            var found: [String] = roman.isEmpty || !lookup.append(roman) ? [] : Array(lookup.candidates.prefix(30))
            found.removeAll { $0 == word.text || ($0 == roman && typedRoman[word.text] == nil) }
            caretChoices = found.filter { $0 != caretRomanFor(word) }
        }
        caretWord = word
    }
    private func caretRomanFor(_ word: WordAtCaret) -> String { word.isRoman ? word.text : typedRoman[word.text] ?? "" }

    /// The Roman typed for the word at the caret, then its other spellings.
    private var caretOthers: [String] {
        guard let caretWord else { return [] }
        var seen: Set<String> = ["", caretWord.text]
        return ([tapped?.word.typed ?? "", caretRoman] + caretChoices).filter { seen.insert($0).inserted }
    }

    /// The word as it is and other spellings; a word with none shows nothing. `updateBar` puts the word in the middle.
    private func caretPage() -> [String] {
        guard let caretWord else { return [] }
        let others = caretOthers
        guard !others.isEmpty else { return [] }
        return [caretWord.text] + Array(others.dropFirst(candidatePage * 2).prefix(2))
    }

    /// Replaces the word under the caret.
    private func replaceCaretWord(with value: String) {
        guard !literalField, let word = caretWord, value != word.text,
              WordAtCaret(contextBefore: editor.contextBefore, contextAfter: editor.contextAfter) == word else { updateKeyboard(); return }
        let roman = caretRoman.isEmpty ? (word.isRoman ? word.text : WordAtCaret.romanize(word.text)) : caretRoman
        removeText(before: word.before, after: word.after) { [weak self] removed in
            guard let self else { return }
            if removed { self.insertReplacement(value, roman: roman) }
            self.updateKeyboard()
        }
    }
    private func insertReplacement(_ value: String, roman: String) {
        edit { editor.insertText(value) }
        if value != roman, !roman.isEmpty, typedRoman.count < 400 { typedRoman[value] = roman }
        session.reset()
        automaticSpace = false
    }

    /// The word being typed and the one right after it become one word.
    private func joinWords(_ after: String, as value: String) {
        // The text shows the composing text (३ for a typed 3); the Roman is kept for undo.
        let before = session.composingText
        let roman = session.roman + (typedRoman[after] ?? (after.allSatisfy(\.isASCII) ? after : WordAtCaret.romanize(after)))
        beginRecording() // both edits are one step
        releaseComposition()
        removeText(before: before, after: after, settleFirst: true) { [weak self] removed in
            guard let self else { return }
            if removed { self.insertReplacement(value, roman: roman) }
            self.endRecording()
            self.updateKeyboard()
        }
    }

    /// A letter typed against a finished word corrects that word: it is taken out of the
    /// text and typed again with the new letter at the caret, so the suggestions are for all
    /// of it. Returns false when the letter starts a new word.
    private func correctTouchedWord(typing value: String) -> Bool {
        guard !literalField, !isComposing, session.language != .english, editor.documentIdentifier != nil,
              value.count == 1, value.allSatisfy({ $0.isASCII && $0.isLetter }), !editor.hasSelection else { return false }
        let after = editor.contextAfter ?? ""
        guard let word = TouchedWord(before: editor.contextBefore, after: after) else { return false }
        if word.before.isEmpty {
            if word.editable { joinedWord = (word.after, "") }
            return false
        }
        guard word.editable else {
            // Part of an email, a link or code: only the letter goes in.
            edit(typed: value) { editor.insertText(value) }
            return true
        }
        var corrected = session
        corrected.reset()
        guard corrected.resume(before: word.before, after: word.after, typed: typedRoman[word.text] ?? ""), corrected.append(value) else { return false }
        let next = after.unicodeScalars.dropFirst(word.after.unicodeScalars.count).first
        heldKeys = []
        // Right after our own edit the host may still report the text from before it.
        removeText(before: word.before, after: word.after, settleFirst: withinOwnEditGrace) { [weak self] removed in
            guard let self else { return }
            let held = self.heldKeys ?? []
            self.heldKeys = nil
            if removed {
                self.session = corrected
                self.textFollowsWord = next != nil && next != "\n"
                self.compositionDocumentID = self.editor.documentIdentifier
                self.compositionEditor = self.editor
                self.refreshCandidates()
                self.refreshMarked()
                self.invalidateLineState()
            } else if !self.literalField {
                self.type(value, asNewWord: true)
            }
            self.updateKeyboard()
            self.keysAfterReplacing = held
        }
        return true
    }
    /// True when the key waits for a word that is being taken up, or is dropped because a
    /// suggestion is replacing one.
    private func holdsKey(_ action: @escaping () -> Void) -> Bool {
        guard replacingWord else { return false }
        if returnQueue != nil { returnQueue?.append(action) } else { heldKeys?.append(action) }
        return true
    }

    /// Runs the next key waiting behind a Return on its own turn of the main queue. iOS joins
    /// insertions made in one turn, and a page then never sees the Enter key.
    private func scheduleReturnQueue() {
        guard returnQueue != nil, !replacingWord else { return }
        replacingWord = true
        DispatchQueue.main.async { [weak self] in self?.runReturnQueue() }
    }

    private func runReturnQueue() {
        guard let key = returnQueue?.first, let field = returnField,
              editor === field.editor, editor.documentIdentifier == field.document, !literalField else {
            let fieldChanged = returnQueue?.isEmpty == false
            returnQueue = nil
            returnField = nil
            replacingWord = false
            if fieldChanged { toggleAfterReplacing = false; hostDidChange() } else { updateKeyboard(); runHeldToggle() }
            return
        }
        returnQueue?.removeFirst()
        replacingWord = false
        key()
        // A key that started replacing a word goes on from `removeText`.
        scheduleReturnQueue()
    }

    /// Deletes the text on both sides of the caret.
    ///
    /// The proxy has no range replacement, removes Nepali letters in pieces, and
    /// for a few milliseconds after each edit reports a guess. So this deletes
    /// in batches of at most the number of characters left in the word, which
    /// cannot reach past it, waits until the host's text stops changing, and
    /// gives up if what is left is not this word.
    private func removeText(before: String, after: String, settleFirst: Bool = false, then completion: @escaping (Bool) -> Void) {
        let document = editor.documentIdentifier
        let host = editor
        let lead = Array((host.contextBefore ?? "").unicodeScalars.dropLast(before.unicodeScalars.count).suffix(12))
        let scalars = Array((before + after).unicodeScalars)
        func stillOurs() -> Bool { editor === host && editor.documentIdentifier == document && !literalField }
        replacingWord = true
        // What is removed and what `completion` writes are one step.
        beginRecording()
        recorder.removing = true
        func finish(_ removed: Bool) {
            recorder.removing = false
            if recorder.records {
                if removed { recorder.history.include(after); recorder.history.remove((before + after).utf16.count) } else { recorder.history.forget() }
            }
            replacingWord = false
            completion(removed)
            endRecording()
            let held = keysAfterReplacing
            keysAfterReplacing = []
            held.forEach { $0() }
            scheduleReturnQueue()
            runHeldToggle()
        }
        /// How much of the word is before the caret once the host settles.
        func settle(_ then: @escaping (Int) -> Void) {
            var last: String?, reads = 0
            func read() {
                guard stillOurs(), reads < 16 else { finish(false); return }
                reads += 1
                let context = host.contextBefore ?? ""
                if context == last {
                    let tail = Array(context.unicodeScalars)
                    for count in (0...scalars.count).reversed() where tail.suffix(lead.count + count).elementsEqual(lead + scalars.prefix(count)) { then(count); return }
                }
                last = context
                afterSettling(read)
            }
            afterSettling(read)
        }
        func remove(_ left: Int) {
            if left == 0 { finish(true); return }
            let batch = String(String.UnicodeScalarView(scalars.prefix(left))).count
            edit { for _ in 0..<batch { host.deleteBackward() } }
            settle { $0 < left ? remove($0) : finish(false) }
        }
        func start() {
            if after.isEmpty { remove(scalars.count); return }
            edit { host.adjustTextPosition(byCharacterOffset: after.utf16.count) }
            settle { $0 == scalars.count ? remove($0) : finish(false) }
        }
        if settleFirst { settle { $0 == before.unicodeScalars.count ? start() : finish(false) } } else { start() }
    }
    /// Opens the list for a chevron tap made during a replacement, if the bar still offers it.
    private func runHeldToggle() {
        guard toggleAfterReplacing, !replacingWord else { return }
        toggleAfterReplacing = false
        guard candidatePanel == nil, !moreButton.isHidden else { return }
        toggleAllSuggestions(moreButton)
    }
        private func afterSettling(_ work: @escaping () -> Void) {
        Timer.scheduledTimer(withTimeInterval: 0.03, repeats: false) { _ in work() }
    }

    // MARK: - Purnabiram or full stop

    private func updateFullStopChoices(literal: Bool) {
        let before = editor.contextBefore ?? ""
        guard !literal, !session.isComposing, !replacingWord, editor.hasSelection == false, before.hasSuffix("।") || before.hasSuffix(".") else { fullStopChoices = []; return }
        fullStopChoices = Transliterator().fullStopChoices(after: String(before.suffix(48)), language: session.language)
    }

    /// Nepali uses both marks, so the one just written can be swapped for the other.
    private func replaceFullStop(with mark: String) {
        guard !literalField, let written = fullStopChoices.first, mark != written, editor.contextBefore?.hasSuffix(written) == true else { updateKeyboard(); return }
        beginRecording()
        for _ in written { edit { editor.deleteBackward() } }
        edit { editor.insertText(mark) }
        endRecording()
        automaticSpace = false
        lastSpaceTap = 0
        updateKeyboard()
    }

    /// Reports a tap on a suggestion to the engine's learning. `picked` is false when the
    /// first suggestion was written without a tap.
    private func remember(_ roman: String, value: String, picked: Bool = true) {
        guard LearnedChoices.mayLearn(literal: literalField, secure: textDocumentProxy.isSecureTextEntry == true) else { return }
        testLearnReports.append("\(roman) \(value) \(picked ? "pick" : "use")")
        if picked { learned.pick(roman, value: value, language: session.language, keyboard: true) }
        else { learned.use(roman, value: value, language: session.language) }
        InputSession.learned = learned.preferences
    }

    // MARK: - Editing the host

    /// Every write goes through here, so Undo of typing knows of it. `typed` is text a key writes
    /// straight into the field, `deletes` a press of Delete, and `corrects` marks a finished correction.
    private func edit(typed: String? = nil, deletes: Bool = false, corrects: Bool = false, _ operation: () -> Void) {
        beginRecording(typed: typed, deletes: deletes, corrects: corrects)
        defer { endRecording() }
        shortcutEnd = nil
        let previous = editingDocument
        editingDocument = true
        operation()
        editingDocument = previous
        lastOwnEdit = ProcessInfo.processInfo.systemUptime
        if !voiceEditing { voice.typed() }
    }
    private var voiceEditing = false

    // MARK: - Undo and redo of typing (#389)

    private static let historyButtonWidth: CGFloat = 44
    /// Undo or Redo was tapped last: the buttons stay until the next key.
    private var historyStays = false
    private var historyCheck: Timer?

    private func beginRecording(typed: String? = nil, deletes: Bool = false, corrects: Bool = false) {
        guard undoRedoOn else { return }
        recorder.depth += 1
        guard recorder.depth == 1 else { return }
        historyStays = false
        historyCheck?.invalidate()
        // Without an identity nobody can tell this field from the next one. Dictation has its own Undo.
        guard !literalField, !voiceEditing, let document = editor.documentIdentifier else { recorder.history.reset(); return }
        if !recorder.belongs(to: editor) { recorder.history.reset(); recorder.field = (ObjectIdentifier(editor), document) }
        recorder.records = true
        recorder.deletes = deletes
        recorder.corrects = corrects
        if recorder.history.known, editor.hasSelection { recorder.history.forget() }
        if !deletes { settleDeletes() }
        // Right after an edit the host may report the text from before it.
        if !recorder.history.known, recorder.history.marked.isEmpty, !withinOwnEditGrace, let shown = fieldText(beginning: true) { recorder.history.start(shown) }
        recorder.history.prepare(typed: typed, deletes: deletes)
    }

    private func endRecording() {
        guard undoRedoOn else { return }
        recorder.depth -= 1
        guard recorder.depth == 0, recorder.records else { return }
        recorder.records = false
        recorder.history.close()
        if recorder.history.known { checkHistory(after: ownEditGrace) }
    }

    /// What the host shows around the caret; nil with selected text. Only an empty report can be known to
    /// be all there is: the field is empty, or the host does show the text after the caret.
    private func fieldText(beginning: Bool = false) -> FieldText? {
        guard !editor.hasSelection else { return nil }
        let before = editor.contextBefore ?? "", after = editor.contextAfter ?? ""
        let whole = before.isEmpty && (!after.isEmpty || !editor.hasText)
        // A host that gives no text at all is one that Undo could never check.
        if beginning, before.isEmpty, !whole { return nil }
        return FieldText(text: before, whole: whole, after: after)
    }

    /// What a run of Delete took is up to the host, so it is read before anything else happens.
    private func settleDeletes() { if recorder.history.deleting { recorder.history.settle(fieldText()) } }
    private func endStep() { guard undoRedoOn else { return }; settleDeletes(); recorder.history.end() }
    /// The mark about to be typed takes the place of the space that ends the last step.
    private func joinStep() { guard undoRedoOn else { return }; settleDeletes(); recorder.history.join() }

    /// The word was let go without a write, as after it was found in another state than expected.
    private func reconcileHistory() {
        guard undoRedoOn, recorder.depth == 0 else { return }
        if !recorder.history.marked.isEmpty && !isComposing && englishComposition.isEmpty
            || !recorder.history.settled.isEmpty && correctionRestore == nil { recorder.history.reset() }
    }

    /// Once typing pauses, the history is kept only if the host shows the text it knows.
    private func checkHistory(after wait: TimeInterval, until end: TimeInterval? = nil) {
        historyCheck?.invalidate()
        historyCheck = Timer.scheduledTimer(withTimeInterval: max(wait, 0.001), repeats: false) { [weak self] _ in
            guard let self, self.recorder.history.known, self.recorder.depth == 0 else { return }
            // Held, or a key still waits: the edit after this one checks again.
            if self.deleteTimer != nil || self.replacingWord { self.checkHistory(after: 0.1); return }
            let shown = self.fieldText(), now = ProcessInfo.processInfo.systemUptime, end = end ?? now + 0.5
            if let shown, !self.recorder.history.fits(shown), now < end { self.checkHistory(after: 0.05, until: end); return }
            self.settleHistory(shown, pause: true)
        }
    }
    private func settleHistory(_ shown: FieldText?, pause: Bool = false) {
        let before = testHistory
        recorder.history.settle(shown, pause: pause)
        if before != testHistory { updateKeyboard() }
    }

    @objc private func historyTapped(_ sender: UIButton) {
        // Now, as Shift can be tapped while the text is still being changed.
        if shift != .locked { shift = .automatic }
        changeHistory(undo: sender === undoButton)
    }

    /// Takes back the last step, or puts it back. A tap or key meanwhile waits for it.
    private func changeHistory(undo: Bool) {
        if holdsKey({ [weak self] in self?.changeHistory(undo: undo) }) { return }
        guard undoRedoOn, recorder.depth == 0, !literalField, !isComposing, englishComposition.isEmpty, correctionRestore == nil,
              undo ? recorder.history.canUndo : recorder.history.canRedo else { updateKeyboard(); return }
        let host = editor, document = host.documentIdentifier
        hideAllSuggestions()
        historyCheck?.invalidate()
        replacingWord = true
        heldKeys = []
        recorder.depth += 1 // these writes are not a step
        func stillOurs() -> Bool {
            editor === host && host.documentIdentifier == document && !literalField && !host.hasSelection && recorder.belongs(to: host)
        }
        func finish(_ changed: Bool) {
            recorder.depth -= 1
            replacingWord = false
            if changed {
                recorder.history.done(undo: undo)
                historyStays = true
                // The next key acts on the text as it is now, as after a paste.
                swipeRequest += 1
                swiped = nil
                swipedUse = nil
                session.reset()
                invalidateLineState()
                automaticSpace = false
                lastSpaceTap = 0
                tapped = nil
                englishWord = nil
                correctionDismissed = false
                checkHistory(after: ownEditGrace)
            } else { recorder.history.forget() }
            updateKeyboard()
            let held = heldKeys ?? []
            heldKeys = nil
            held.forEach { $0() }
            scheduleReturnQueue()
            runHeldToggle()
        }
        func change() {
            guard stillOurs() else { finish(false); return }
            settleDeletes()
            recorder.history.end()
            guard let change = recorder.history.plan(undo: undo, fieldText()) else { finish(false); return }
            func write() {
                guard stillOurs() else { finish(false); return }
                if !change.insert.isEmpty { edit { host.insertText(change.insert) } }
                finish(true)
            }
            if change.remove.isEmpty { write(); return }
            TextEraser.erase(change.remove, leads: [recorder.history.lead(change)], fromStart: recorder.history.fromStart, in: host) { stillOurs() } edit: { [weak self] in
                self?.edit($0)
            } after: { wait, work in
                Timer.scheduledTimer(withTimeInterval: wait, repeats: false) { _ in MainActor.assumeIsolated(work) }
            } done: { $0 ? write() : finish(false) }
        }
        /// Right after an edit the host reports a guess, so wait until two reads agree.
        func look(_ last: FieldText?, _ reads: Int) {
            afterSettling {
                let shown = self.fieldText()
                if reads == 16 || !stillOurs() || shown != nil && shown == last && self.recorder.history.fits(shown!) { change() } else { look(shown, reads + 1) }
            }
        }
        if withinOwnEditGrace { look(nil, 0) } else { change() }
    }

    private func refreshMarked() {
        let text = shownText
        edit {
            editor.setMarkedText(text, selectedRange: NSRange(location: String(text.dropLast(convertedSession.tail)).utf16.count, length: 0))
            if text.isEmpty { editor.unmarkText() }
        }
        if !text.isEmpty, hostShowsWord { contextShowsMark = true }
    }
    /// The text before the caret ends in the word being typed, up to the caret in it.
    private var hostShowsWord: Bool {
        guard let context = editor.contextBefore else { return false }
        // Some hosts put the caret after the marked word, whatever was asked.
        let text = shownText
        return context.hasSuffix(String(text.dropLast(convertedSession.tail))) || context.hasSuffix(text)
    }
    private var hostShowsEnglishWord: Bool {
        guard let context = editor.contextBefore else { return false }
        return !englishComposition.isEmpty && context.hasSuffix(englishComposition)
    }

    /// Replaces the marked word and ends the composition. The boundary goes in
    /// with the word: UIKit's proxy can place a separate insertion before it.
    private func commit(_ value: String, adding boundary: String, keepContext: Bool) {
        guard session.isComposing else { return }
        if value != session.roman, value != session.composingText, typedRoman.count < 400 { typedRoman[value.trimmingCharacters(in: .punctuationCharacters.union(.whitespaces))] = session.roman.trimmingCharacters(in: .punctuationCharacters) }
        if session.select(value) { _ = session.commit(keepContext: keepContext, keepLiteralState: keepContext) }
        else { _ = session.cancel() }
        endComposition()
        appendTrackedLine(boundary)
        edit { editor.insertText(value + boundary) }
    }

    private func commitAccepted(adding boundary: String = "", keepContext: Bool) {
        confirmOwnership()
        // A word typed elsewhere must never be written into a protected field.
        if literalField { forgetComposition() }
        if session.isComposing {
            let roman = session.roman, written = acceptedText, first = candidatePage == 0 && !session.continuesNepali
            commit(written, adding: boundary, keepContext: keepContext)
            if first { remember(roman, value: written, picked: false) }
        } else if !boundary.isEmpty {
            appendTrackedLine(boundary)
            edit(typed: boundary) { editor.insertText(boundary) }
        }
    }

    private func endComposition() {
        compositionDocumentID = nil
        compositionEditor = nil
        contextShowsMark = false
        textFollowsWord = false
        correctionDismissed = false
        refreshCandidates()
    }

    /// Stop tracking the word without writing anything to the host.
    private func forgetComposition() {
        pendingLetters = ""
        dropConversion()
        session.reset()
        automaticSpace = false
        clearEnglishComposition()
        clearRestore()
        endComposition()
    }

    /// Leave the Roman word where it is and stop tracking it. `unmarkText`
    /// writes no characters, so it is safe even if another field is active.
    private func releaseComposition() {
        guard isComposing || !englishComposition.isEmpty || correctionRestore != nil else { return }
        forgetComposition()
        edit { editor.unmarkText() }
    }

    private var ownEditGrace: TimeInterval { testOwnEditGrace ?? 0.4 }
    private var withinOwnEditGrace: Bool {
        ProcessInfo.processInfo.systemUptime - lastOwnEdit < ownEditGrace
    }

    /// Called before every edit: is the word still the one we marked?
    private func confirmOwnership() {
        if isComposing {
            if compositionEditor !== editor || compositionDocumentID == nil || compositionDocumentID != editor.documentIdentifier {
                if !englishComposition.isEmpty { forgetComposition() } else { forgetSessionComposition() }
            } else if contextShowsMark, !withinOwnEditGrace, !hostShowsWord {
                releaseComposition()
            }
        } else if !englishComposition.isEmpty {
            if englishMarkState() != .intact { clearEnglishComposition() }
        }
        if correctionRestore != nil, restoreMarkState() != .intact { clearRestore() }
    }

    /// Clears the Nepali + EN session composition without discarding other owned state.
    private func forgetSessionComposition() {
        pendingLetters = ""
        dropConversion()
        session.reset()
        automaticSpace = false
        endComposition()
    }

    /// Hosts also send these callbacks for our own edits, sometimes late. Only
    /// a change that moved away from our word ends it; typing always continues.
    private func hostDidChange() {
        let fieldDocument = editor.documentIdentifier
        let fieldChanged = observedFieldEditor != nil
            && (observedFieldEditor !== editor || observedFieldDocument != fieldDocument)
        observedFieldEditor = editor
        observedFieldDocument = fieldDocument
        if fieldChanged { shortcutStrip.toStart() }
        let cancelGlide = fieldChanged || editor.hasSelection || literalField || !englishSuggestionsEnabled
        if !withinOwnEditGrace || cancelGlide { swipeRequest += 1 }
        if cancelGlide || !withinOwnEditGrace { swiped = nil; swipedUse = nil }
        if cancelGlide { grid.cancelGlide() }
        if literalField || !recorder.belongs(to: editor) { recorder.history.reset() }
        guard !replacingWord else { return }
        if isComposing {
            let sameField = compositionEditor === editor && compositionDocumentID == editor.documentIdentifier
            let showsWord = hostShowsWord
            if !sameField || literalField { forgetSessionComposition() }
            else if !showsWord, !withinOwnEditGrace { releaseComposition() }
        }
        if correctionRestore != nil {
            if !withinOwnEditGrace || restoreMarkState() != .intact { clearRestore() }
        }
        if !englishComposition.isEmpty {
            let sameField = englishCompositionEditor === editor && englishCompositionDocument == editor.documentIdentifier
            let markState = englishMarkState()
            if !sameField || literalField || hostAutocorrectionOff || editor.hasSelection {
                clearEnglishComposition()
            } else if markState == .lost {
                // Release any still-marked span (no-op if already gone) before dropping the state.
                edit { editor.unmarkText() }
                clearEnglishComposition()
            } else if markState != .intact {
                clearEnglishComposition()
            } else if !withinOwnEditGrace, !hostShowsEnglishWord {
                clearEnglishComposition()
            }
        }
        if !isComposing && correctionRestore == nil && englishComposition.isEmpty, !withinOwnEditGrace {
            if !session.context.isEmpty { session.reset() }
            automaticSpace = false
        } else if !withinOwnEditGrace {
            automaticSpace = false
        }
        if !withinOwnEditGrace || editor !== lineStateEditor || editor.documentIdentifier != lineStateDocument {
            invalidateLineState()
        }
        // Within the grace period the check at its end decides.
        if !withinOwnEditGrace, recorder.history.known, recorder.depth == 0 { settleHistory(fieldText()) }
        // Text copied while the keyboard is open shows at the next caret move.
        if !isComposing { refreshPasteOffer() }
        if fieldChanged || !withinOwnEditGrace || voice.isListening { voice.fieldChanged() }
        updateKeyboard()
    }

    // MARK: - Paste the last copy (#208)

    /// Looks at the clipboard's change count and whether it holds text, never the text itself.
    /// Needs Full Access, and stays off in password and other literal fields.
    private func refreshPasteOffer() {
        pasteExpiry?.cancel()
        pasteExpiry = nil
        guard testFullAccess ?? hasFullAccess else { pasteReady = false; return }
        let board = clipboard
        let now = Date().timeIntervalSince1970
        let defaults = testPasteDefaults ?? .standard
        let count = board.changeCount
        var offer = pasteOffer ?? PasteOffer.load(defaults, currentCount: count, now: now)
        offer.observe(count: count, now: now)
        if offer != pasteOffer { offer.save(defaults) }
        pasteOffer = offer
        pasteReady = offer.offers(hasText: board.hasStrings, now: now)
        guard pasteReady, let left = offer.remaining(now: now) else { return }
        let expiry = DispatchWorkItem { [weak self] in self?.refreshPasteOffer(); self?.updateKeyboard() }
        pasteExpiry = expiry
        DispatchQueue.main.asyncAfter(deadline: .now() + left + 0.5, execute: expiry)
    }

    private func setPasteAside() {
        guard var offer = pasteOffer else { return }
        offer.use()
        offer.save(testPasteDefaults ?? .standard)
        pasteOffer = offer
        pasteReady = false
        pasteExpiry?.cancel()
    }

    /// Reading the text is what makes iOS ask "Allow Paste?", so it happens only here, off the
    /// main thread, and the text goes in only if the same field still has the caret.
    @objc private func pasteCopiedText() {
        guard pasteReady, !literalField, !session.isComposing else { return }
        swipeRequest += 1
        swiped = nil
        setPasteAside()
        commitOwnedEnglishForInsertion()
        updateKeyboard()
        let board = clipboard
        let document = editor.documentIdentifier
        let targetEditor = editor
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let text = board.string
            DispatchQueue.main.async {
                guard let self, let text, !text.isEmpty, self.editor === targetEditor,
                      self.editor.documentIdentifier == document, !self.literalField, !self.session.isComposing,
                      self.englishComposition.isEmpty, self.correctionRestore == nil else { return }
                self.appendTrackedLine(text)
                self.endStep()
                self.edit { self.editor.insertText(text) }
                self.recorder.history.endPaste()
                if !self.session.context.isEmpty { self.session.reset() }
                self.automaticSpace = false
                self.updateKeyboard()
            }
        }
    }

    override func textDidChange(_ textInput: UITextInput?) {
        super.textDidChange(textInput)
        if !editingDocument { hostDidChange() }
    }

    override func selectionDidChange(_ textInput: UITextInput?) {
        super.selectionDidChange(textInput)
        if !editingDocument { hostDidChange() }
    }

    // MARK: - Keys

    @objc private func typeDirectStop(_ sender: NativeKeyButton) {
        guard typesDirectly, sender.superview === grid, let value = sender.currentTitle else { return }
        type(value)
    }

    @objc private func typeKey(_ sender: NativeKeyButton) {
        if numberRowButtons.contains(where: { $0 === sender }) {
            guard showsNumberRow, sender.superview === grid else { return }
            if typesDirectly {
                type(sender.directText ?? sender.currentTitle ?? "")
                return
            }
            if let index = numberRowButtons.firstIndex(where: { $0 === sender }).map({ Self.digit(atKey: $0) }) {
                type(String(index), digitIndex: index)
            }
            return
        }
        if sender.directText != nil {
            guard directPage != nil, shownDirectPage == directPage, sender.superview === grid else { return }
        } else if directPage != nil {
            return
        }
        // Digit keys type their 0–9 even while they show ०–९; the engine localizes it. Traditional has no engine step.
        if !typesDirectly, let index = digitButtons.firstIndex(where: { $0 === sender }).map({ Self.digit(atKey: $0 - digitButtons.startIndex) }) {
            type(String(index), digitIndex: index)
            return
        }
        if sender.directText == nil, let letter = sender.letter {
            type(typesUppercase ? letter.uppercased() : String(letter))
            return
        }
        guard let text = sender.directText ?? sender.currentTitle else { return }
        type(text)
    }
    @discardableResult
    private func typeDirectAlternate(_ value: String, from key: NativeKeyButton) -> Bool {
        guard directPage != nil, shownDirectPage == directPage, key.superview === grid,
              key.directAlternates.contains(value) else { return false }
        type(value)
        return true
    }

    /// The same digit in the other script: ३ for 3, and 3 for ३. Nil for anything else.
    static func otherScriptDigit(_ digit: String) -> String? {
        let ascii = Array("0123456789"), nepali = Array("०१२३४५६७८९")
        guard digit.count == 1, let character = digit.first else { return nil }
        if let index = ascii.firstIndex(of: character) { return String(nepali[index]) }
        if let index = nepali.firstIndex(of: character) { return String(ascii[index]) }
        return nil
    }
    /// The letters q to p hold the digits 1 to 0 while no number row shows them, as on Android.
    private var digitLetters: [NativeKeyButton] { pages[.letters]?.first ?? [] }
    /// The digit the digit key would type now is under the finger. The Nepali modes have the other script beside it.
    private func updateLetterDigits() {
        let digits = showsNumberRow ? nil : Array(activeDigitKeys())
        let offersOtherScript = !literalField && convertedSession.language != .english
        for (index, button) in digitLetters.enumerated() {
            let digit = digits.map { String($0[Self.digit(atKey: index)]) }
            let other = offersOtherScript ? digit.flatMap(Self.otherScriptDigit) : nil
            offerHeldDigits([digit, other].compactMap { $0 }, on: button)
        }
    }
    private func offerHeldDigit(_ other: String?, on button: NativeKeyButton) { offerHeldDigits(other.map { [$0] } ?? [], on: button) }
    /// Sets or clears the digits a held key offers, for the finger and for VoiceOver. The corner shows the first, which a lift types.
    private func offerHeldDigits(_ values: [String], on button: NativeKeyButton) {
        guard button.directAlternates != values else { return }
        button.directAlternates = values
        button.cornerHint = values.first
        button.accessibilityHint = values.isEmpty ? nil : "Hold for \(values.joined(separator: " or "))."
        button.accessibilityCustomActions = values.isEmpty ? nil : values.map { value in
            UIAccessibilityCustomAction(name: value) { [weak self, weak button] _ in
                guard let self, let button else { return false }
                return self.typeHeldDigit(value, from: button)
            }
        }
    }
    /// A digit chosen by holding a digit key is written as chosen, after the word being typed:
    /// the engine keeps one script for the digits of a word. A held letter also offers the digit its
    /// digit key types now. That one is typed as the digit key, so it stays in the word.
    @discardableResult
    private func typeHeldDigit(_ value: String, from key: NativeKeyButton) -> Bool {
        if page == .letters, !typesDirectly, key.directAlternates.contains(value), let index = digitLetters.firstIndex(where: { $0 === key }) {
            if holdsKey({ [weak self] in self?.typeLetterDigit(value, at: index) }) { return true }
            typeLetterDigit(value, at: index)
            return true
        }
        guard digitButtons.contains(where: { $0 === key }), key.directAlternates.contains(value),
              !literalField else { return false }
        type(value, asWritten: true)
        return true
    }

    private func typeLetterDigit(_ value: String, at index: Int) {
        // Letters still being converted can change which script the digit keys type.
        finishConversion()
        let digit = Self.digit(atKey: index)
        if String(Array(activeDigitKeys())[digit]) == value {
            type(String(digit), digitIndex: digit)
        } else {
            type(value, asWritten: true)
        }
    }

    /// The digit keys on screen: the number row on the letters page, or the symbols-page row.
    /// Order is 1 2 … 9 0.
    private var digitButtons: ArraySlice<NativeKeyButton> {
        if showsNumberRow { return numberRowButtons.prefix(10) }
        guard page == .symbols else { return [] }
        let rows = directPage == nil ? pages[.symbols] : directRows[.symbols]
        return rows?.first?.prefix(10) ?? []
    }
    /// The digit the key at `position` in that row types.
    static func digit(atKey position: Int) -> Int { (position + 1) % 10 }
    /// What the digit keys type here: ०–९ in All Nepali and Traditional, 0–9 in the other modes and literal fields.
    private func activeDigitKeys() -> String {
        if typesDirectly { return "०१२३४५६७८९" }
        guard !literalField, convertedSession.language == .allNepali else { return "0123456789" }
        let before = String((editor.contextBefore ?? "").suffix(129))
        return convertedSession.digitKeys(before: before, clippedBefore: before.count >= 129, enabled: nil)
    }
    private func typeEnglish(_ value: String) {
        let isLetter = value.count == 1 && value.allSatisfy { $0.isASCII && $0.isLetter }
        let isApostrophe = value == "'" || value == "’"
        let isClosingBoundary = value.count == 1 && ",.!?;:)".contains(value)
        if editor.hasSelection {
            // Typing over selected text replaces it, as on main; a letter starts a fresh
            // marked word so autocorrect still applies to the replacement word.
            clearEnglishComposition()
            clearRestore()
            if isComposing { forgetComposition() }
            if isLetter {
                ensureLineState()
                englishComposition = value
                englishCompositionEditor = editor
                englishCompositionDocument = editor.documentIdentifier
                appendTrackedLine(value)
                correctionDismissed = false
                tapped = nil
                refreshMarkedEnglish()
            } else {
                insertLiteralCharacter(value)
            }
            if shift != .locked { shift = .automatic }
            lastShiftTap = 0
            updateKeyboard()
            return
        }
        if editor.documentIdentifier == nil, englishComposition.isEmpty, correctionRestore == nil {
            // No document identity: literal typing avoids an unbound mark.
            insertLiteralCharacter(value)
            if shift != .locked { shift = .automatic }
            lastShiftTap = 0
            updateKeyboard()
            return
        }
        if !englishComposition.isEmpty {
            switch englishMarkState() {
            case .intact: break
            case .changed, .selection:
                clearEnglishComposition()
                updateKeyboard()
                return
            case .lost:
                edit { editor.unmarkText() }
                clearEnglishComposition()
            case .otherDocument:
                clearEnglishComposition()
            }
        }
        if correctionRestore != nil, !releaseRestoreForBoundary() {
            updateKeyboard()
            return
        }
        // The current word stays as marked text until a boundary or explicit choice.
        if isLetter || (isApostrophe && !englishComposition.isEmpty) {
            ensureLineState()
            if englishComposition.isEmpty {
                englishCompositionEditor = editor
                englishCompositionDocument = editor.documentIdentifier
            }
            englishComposition += value
            appendTrackedLine(value)
            correctionDismissed = false
            tapped = nil
            refreshMarkedEnglish()
            if shift != .locked { shift = .automatic }
            lastShiftTap = 0
            updateKeyboard()
            return
        }
        if isClosingBoundary, !englishComposition.isEmpty {
            switch handleEnglishBoundary(value) {
            case .handled:
                lastSpaceTap = correctionRestore != nil ? 0 : ProcessInfo.processInfo.systemUptime
                if shift != .locked { shift = .automatic }
                lastShiftTap = 0
                updateKeyboard()
                return
            case .blocked:
                updateKeyboard()
                return
            case .literal:
                insertLiteralCharacter(value)
                if shift != .locked { shift = .automatic }
                lastShiftTap = 0
                updateKeyboard()
                return
            }
        }
        if !englishComposition.isEmpty {
            let state = englishMarkState()
            if state == .changed || state == .selection {
                clearEnglishComposition()
                updateKeyboard()
                return
            }
            if state == .intact {
                // Commit the marked word and the literal together. A separate
                // insertion after unmarkText can replace the still-marked word
                // on the real UIKit proxy.
                commitEnglishComposition(boundary: value)
                if shift != .locked { shift = .automatic }
                lastShiftTap = 0
                updateKeyboard()
                return
            }
            if state == .lost { edit { editor.unmarkText() } }
            clearEnglishComposition()
        }
        insertLiteralCharacter(value)
        if shift != .locked { shift = .automatic }
        lastShiftTap = 0
        updateKeyboard()
    }

    private func type(_ title: String, asNewWord: Bool = false, digitIndex: Int? = nil, asWritten: Bool = false) {
        if holdsKey({ [weak self] in self?.type(title, asNewWord: asNewWord, digitIndex: digitIndex, asWritten: asWritten) }) { return }
        useSwiped()
        swipeRequest += 1
        swiped = nil
        keyboardDays?.note()
        let afterShortcut = caretAfterShortcut()
        if afterShortcut { wordFollowsShortcut = true }
        if typesDirectly {
            typeDirect(title)
            return
        }
        var value = title
        let localizeDigit = digitIndex.map { Array(activeDigitKeys())[$0] != Character(value) } ?? false
        let language = convertedSession.language
        if !literalField, language == .english, !hostAutocorrectionOff, !replacingWord {
            if automaticSpace {
                automaticSpace = false
                if ".,?!;:)।".contains(value), editor.contextBefore?.hasSuffix(" ") == true {
                    ensureLineState()
                    joinStep()
                    edit { editor.deleteBackward() }
                    backspaceTrackedLine(" ")
                }
            }
            typeEnglish(value)
            return
        }
        if editor.hasSelection { forgetComposition() }
        if !literalField, language == .nepali, !hostAutocorrectionOff, !replacingWord,
           Self.savedAutoCorrectEnglish, value.count == 1, ",.!?;:)".contains(value) {
            if let outcome = handleSessionPendingBoundary(value) {
                switch outcome {
                case .handled:
                    lastSpaceTap = 0
                    if shift != .locked { shift = .automatic }
                    lastShiftTap = 0
                    updateKeyboard()
                    return
                case .blocked:
                    updateKeyboard()
                    return
                case .literal:
                    insertLiteralCharacter(value)
                    if shift != .locked { shift = .automatic }
                    lastShiftTap = 0
                    updateKeyboard()
                    return
                }
            }
        }
        if correctionRestore != nil {
            switch restoreMarkState() {
            case .intact:
                let ok = releaseRestoreForBoundary()
                if !ok { updateKeyboard(); return }
            case .lost:
                // Release any still-held span and let the key act normally.
                clearRestore()
            case .changed, .selection, .otherDocument:
                clearRestore()
                updateKeyboard()
                return
            }
        }
        confirmOwnership()
        ensureLineState()
        // After a finished Nepali word the engine writes a full stop as it does inside a typed
        // word: the purnabiram, or a full stop after a short form such as डा.
        var stop: FullStop?
        if value == ".", !literalField, !isComposing {
            stop = Transliterator().fullStop(after: String((editor.contextBefore ?? "").suffix(48)), language: session.language)
        }
        // A mark takes the place of the space a suggestion added. The engine was asked with it there.
        if automaticSpace {
            automaticSpace = false
            if stop == nil, ".,?!;:)।".contains(value), editor.contextBefore?.hasSuffix(" ") == true { joinStep(); edit { editor.deleteBackward() } }
        }
        if let stop {
            // The space at the end of a shortcut is part of it: the mark comes after it.
            if afterShortcut, stop.replacesSpace {
                value = String(stop.mark.drop { $0 == " " || $0 == "\u{a0}" })
            } else {
                makeRoom(for: stop)
                value = stop.mark
            }
        }
        if literalField {
            forgetComposition()
            edit { editor.insertText(value) }
            appendTrackedLine(value)
        } else if stop != nil {
            edit(typed: value) { editor.insertText(value) }
            appendTrackedLine(value)
            if value.hasSuffix("।") { session.reset() } // the sentence ends here
        } else if finishPick(with: value) {
            // The picked word and the mark are written.
        } else if convertedSession.tail > 0, !value.allSatisfy(\.isLetter) {
            // Punctuation inside a corrected word finishes it.
            commitAccepted(adding: value, keepContext: false)
        } else if asWritten {
            // A held digit in the other script never joins the word being typed.
            commitAccepted(adding: value, keepContext: false)
        } else if !asNewWord, !afterShortcut, correctTouchedWord(typing: value) {
            // The word at the caret takes the letter.
        } else if !isComposing && editor.documentIdentifier == nil {
            // No document identity: literal typing avoids an unbound mark.
            edit { editor.insertText(value) }
            appendTrackedLine(value)
        } else if convertsLater(value) {
            pendingLetters += value
            appendTrackedLine(value)
            correctionDismissed = false
            if compositionDocumentID == nil { compositionDocumentID = editor.documentIdentifier; compositionEditor = editor }
            refreshMarked()
            startConversion()
        } else if session.append(value, localizeDigit: localizeDigit) {
            appendTrackedLine(value)
            correctionDismissed = false
            if compositionDocumentID == nil { compositionDocumentID = editor.documentIdentifier; compositionEditor = editor }
            refreshCandidates()
            refreshMarked()
        } else {
            commitAccepted(adding: value, keepContext: false)
        }
        if shift != .locked { shift = .automatic }
        lastShiftTap = 0
        updateKeyboard()
    }

    /// Removes the space `stop` takes the place of, and first any selected text the mark replaces.
    private func makeRoom(for stop: FullStop) {
        guard stop.replacesSpace else { return }
        if editor.hasSelection { edit { editor.deleteBackward() } } else { joinStep() }
        edit { editor.deleteBackward() }
        backspaceTrackedLine(" ")
    }

    /// These keys already contain the final text, so never start a Roman composition.
    private func typeDirect(_ title: String) {
        var text = title
        if text == "।", !literalField, let stop = Transliterator().purnabiram(after: String((editor.contextBefore ?? "").suffix(48)), language: session.language),
           !(stop.replacesSpace && caretAfterShortcut()) {
            makeRoom(for: stop)
            text = stop.mark
        }
        automaticSpace = false
        lastSpaceTap = 0
        appendTrackedLine(text)
        edit(typed: text) { editor.insertText(text) }
        if shift != .locked { shift = .automatic }
        lastShiftTap = 0
        updateKeyboard()
    }

    /// Punctuation typed after a spelling was picked by paging: the picked word is written with the mark.
    private func finishPick(with text: String) -> Bool {
        guard text.count == 1, ".,?!;:)".contains(text), pagedChoice != nil else { return false }
        finishConversion() // letters typed since the pick drop it
        guard session.isComposing, session.tail == 0, let word = pagedChoice, word != joinedWord?.value else { return false }
        var before = editor.contextBefore ?? ""
        if before.hasSuffix(shownText) { before.removeLast(shownText.count) }
        // The space stands for the one a finished word has.
        let mark = text == "." ? Transliterator().fullStop(after: String((before + word + " ").suffix(48)), language: session.language)?.mark ?? text : text
        if completions.contains(word), mayComplete, session.complete(word) {
            endComposition()
            edit { editor.insertText(word + mark) }
        } else {
            commit(word, adding: mark, keepContext: true)
        }
        if mark.last.map({ "।?!".contains($0) }) == true { session.reset() }
        lastSpaceTap = 0
        return true
    }

    @objc private func spaceKey(_ sender: UIButton) {
        if holdsKey({ [weak self] in self?.spaceKey(sender) }) { return }
        useSwiped()
        swipeRequest += 1
        swiped = nil
        let now = ProcessInfo.processInfo.systemUptime
        if automaticSpace {
            // The suggestion already added this space.
            automaticSpace = false
            if DoubleSpace.endsWithSpace(editor.contextBefore ?? "") {
                lastSpaceTap = now
                updateKeyboard()
                return
            }
        }
        if editor.hasSelection { forgetComposition() }
        if let restore = correctionRestore, restore.addedSpace, restore.boundary == " ", !literalField, !hostAutocorrectionOff, restoreMarkState() == .intact {
            correctionRestore?.addedSpace = false
            lastSpaceTap = now
            updateKeyboard()
            return
        }
        // A field that stopped correcting since the last Space is not the one it was typed in.
        let elapsed = lastSpaceTap == 0 || correctionRestore != nil && hostAutocorrectionOff ? -1 : now - lastSpaceTap
        // A word corrected by the first Space is still marked: one write ends it, as releasing it
        // and deleting its space in the same turn can hit a stale mark.
        if let restore = correctionRestore, restoreMarkState() == .intact,
           DoubleSpace.decide(before: restore.span, composing: session.isComposing, literalField: literalField, elapsed: elapsed) == .fullStop {
            joinStep()
            edit { editor.insertText(String(restore.span.dropLast()) + ". ") }
            correctionRestore = nil
            session.reset()
            lastSpaceTap = 0
            if page != .letters { page = .letters }
            updateKeyboard()
            return
        }
        if correctionRestore != nil {
            let ok = releaseRestoreForBoundary()
            if !ok { updateKeyboard(); return }
        }
        if !englishComposition.isEmpty {
            switch handleEnglishBoundary(" ") {
            case .handled:
                lastSpaceTap = now
                if page != .letters { page = .letters }
                updateKeyboard()
                return
            case .blocked:
                updateKeyboard()
                return
            case .literal:
                insertLiteralCharacter(" ")
                lastSpaceTap = now
                if page != .letters { page = .letters }
                updateKeyboard()
                return
            }
        }
        if let outcome = handleSessionPendingBoundary(" ") {
            switch outcome {
            case .handled:
                lastSpaceTap = now
                if page != .letters { page = .letters }
                updateKeyboard()
                return
            case .blocked:
                updateKeyboard()
                return
            case .literal:
                insertLiteralCharacter(" ")
                lastSpaceTap = now
                if page != .letters { page = .letters }
                updateKeyboard()
                return
            }
        }
        confirmOwnership()
        let before = editor.contextBefore ?? ""
        if let decided = DoubleSpace.decide(before: before, composing: session.isComposing, literalField: literalField, elapsed: elapsed) {
            joinStep()
            edit { editor.deleteBackward() }
            let mark = decided == .purnabiram ? Transliterator().purnabiram(after: String(before.suffix(48)), language: session.language)?.mark ?? "।" : "."
            edit(typed: mark + " ") { editor.insertText(mark + " ") }
            session.reset()
            lastSpaceTap = 0
        } else {
            // After a letter changed inside a word, Space accepts the word; its space is there.
            commitAccepted(adding: session.tail > 0 && textFollowsWord ? "" : " ", keepContext: true)
            lastSpaceTap = now
        }
        if page != .letters { page = .letters }
        updateKeyboard()
    }

    @objc private func returnKey(_ sender: UIButton) {
        if holdsKey({ [weak self] in self?.returnKey(sender) }) { return }
        useSwiped()
        swipeRequest += 1
        swiped = nil
        automaticSpace = false
        confirmOwnership()
        // Selection replaces the selected text with the newline, as on main.
        if editor.hasSelection {
            forgetComposition()
            commitAccepted(adding: "\n", keepContext: false)
            updateKeyboard()
            return
        }
        if correctionRestore != nil {
            let ok = releaseRestoreForBoundary()
            if !ok { updateKeyboard(); return }
        }
        if !englishComposition.isEmpty {
            commitEnglishForReturn()
            queueReturnNewline()
            return
        }
        // Nepali + EN pending correction commits its accepted word, then sends the newline alone.
        refreshEnglishForBoundary()
        guard isComposing, !literalField else {
            commitAccepted(adding: "\n", keepContext: false)
            updateKeyboard()
            return
        }
        if returnQueue == nil { returnQueue = []; returnField = (editor, editor.documentIdentifier) }
        if let pending = pendingCorrection() {
            commit(pending.correction, adding: "", keepContext: false)
            clearRestore()
            englishWord = nil
            tapped = nil
            correctionDismissed = false
        } else {
            commitAccepted(keepContext: false)
        }
        queueReturnNewline()
    }

    @objc private func deleteKey(_ sender: UIButton) {
        if holdsKey({ [weak self] in self?.deleteKey(sender) }) { return }
        voice.keyPressed(delete: true)
        swipeRequest += 1
        swiped = nil
        swipedUse = nil
        automaticSpace = false
        if editor.hasSelection {
            forgetComposition()
            edit { editor.deleteBackward() }
            updateKeyboard()
            return
        }
        if let restore = correctionRestore {
            switch restoreMarkState() {
            case .intact:
                if !restore.boundary.isEmpty {
                    var next = restore
                    let removed = next.boundary
                    next.boundary = ""
                    correctionRestore = next
                    backspaceTrackedLine(removed.last)
                    edit(deletes: true, corrects: true) { editor.setMarkedText(next.corrected, selectedRange: NSRange(location: next.corrected.utf16.count, length: 0)) }
                    updateKeyboard()
                    return
                }
                correctionRestore = nil
                backspaceTrackedLine(restore.corrected.last)
                let shortened = String(restore.corrected.dropLast())
                if shortened.isEmpty {
                    edit(deletes: true) { editor.deleteBackward() }
                } else {
                    // Replace the intact owned span in one edit; unmarkText followed
                    // by deleteBackward in the same turn can hit a stale host mark.
                    edit(deletes: true) { editor.insertText(shortened) }
                }
                updateKeyboard()
                return
            case .lost:
                // Release any still-held span and let Delete act normally.
                clearRestore()
            case .changed, .selection, .otherDocument:
                clearRestore()
                updateKeyboard()
                return
            }
        }
        if !englishComposition.isEmpty {
            switch englishMarkState() {
            case .intact:
                if let removed = englishComposition.popLast() { backspaceTrackedLine(removed) }
                correctionDismissed = false
                if englishComposition.isEmpty {
                    edit {
                        editor.setMarkedText("", selectedRange: NSRange(location: 0, length: 0))
                        editor.unmarkText()
                    }
                    clearEnglishComposition()
                } else {
                    refreshMarkedEnglish()
                }
            default:
                clearEnglishComposition()
            }
            updateKeyboard()
            return
        }
        confirmOwnership()
        if literalField && isComposing { forgetComposition() }
        if !pendingLetters.isEmpty {
            // Not converted yet, so the letter just goes away.
            ensureLineState()
            let removed = pendingLetters.removeLast()
            backspaceTrackedLine(removed)
            if pendingLetters.isEmpty { dropConversion(); refreshCandidates() } else { startConversion() }
            refreshMarked()
            if !isComposing { endComposition() }
        } else if isComposing {
            ensureLineState()
            let removed = session.romanBeforeCaret.last
            if session.backspace() {
                backspaceTrackedLine(removed)
                correctionDismissed = false
                refreshCandidates()
                refreshMarked()
                if !session.isComposing { endComposition() }
            } else {
                releaseComposition()
                edit(deletes: true) { editor.deleteBackward() }
            }
        } else {
            ensureLineState()
            let removed = (editor.contextBefore ?? "").last
            releaseComposition()
            edit(deletes: true) { editor.deleteBackward() }
            backspaceTrackedLine(removed)
        }
        updateKeyboard()
    }

    private func startDeleting() {
        deleteKey(settingsButton)
        deleteTimer?.invalidate()
        deleteTimer = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: false) { [weak self] _ in
            self?.deleteTimer = Timer.scheduledTimer(withTimeInterval: 0.08, repeats: true) { [weak self] _ in
                guard let self else { return }
                self.deleteKey(self.settingsButton)
            }
        }
    }
    private func stopDeleting() { deleteTimer?.invalidate(); deleteTimer = nil }

    @objc private func toggleShift(_ sender: UIButton) {
        swipeRequest += 1
        swiped = nil
        let now = ProcessInfo.processInfo.systemUptime
        if shift == .locked { shift = .off; lastShiftTap = 0 }
        else if now - lastShiftTap < 0.3 { shift = .locked; lastShiftTap = 0 }
        else { shift = uppercase ? .off : .on; lastShiftTap = now }
        updateKeyboard()
    }
    @objc private func toggleSymbols(_ sender: UIButton) {
        swipeRequest += 1
        swiped = nil
        grid.cancelGlide()
        page = page == .letters ? .symbols : .letters
        shift = .automatic
        updateKeyboard()
    }
    @objc private func showMoreSymbols(_ sender: UIButton) {
        swipeRequest += 1
        swiped = nil
        grid.cancelGlide()
        page = .moreSymbols
        updateKeyboard()
    }
    @objc private func showBasicSymbols(_ sender: UIButton) {
        swipeRequest += 1
        swiped = nil
        grid.cancelGlide()
        page = page == .moreSymbols && typesDirectly ? .directPunctuation : .symbols
        updateKeyboard()
    }

    /// The mode name in the bar steps through the typing modes.
    @objc private func changeMode(_ sender: UIButton) {
        if holdsKey({ [weak self] in self?.changeMode(sender) }) { return }
        setMode(mode.next)
    }

    /// Picks a typing mode and keeps it across apps and keyboard reloads.
    private func setMode(_ newMode: TypingMode) {
        guard !literalField else { return }
        swipeRequest += 1
        swiped = nil
        swipedUse = nil
        if correctionRestore != nil { clearRestore() }
        if !englishComposition.isEmpty {
            if englishMarkState() == .intact { edit { editor.unmarkText() } }
            clearEnglishComposition()
        }
        commitAccepted(keepContext: false)
        endStep()
        englishWord = nil
        tapped = nil
        if newMode != .english { UserDefaults.standard.set(newMode.rawValue, forKey: Self.nepaliModeKey) }
        UserDefaults.standard.set(newMode == .english, forKey: Self.englishKey)
        let swapsKeys = (mode == .traditional) != (newMode == .traditional)
        mode = newMode
        session.setLanguage(newMode.language)
        grid.cancelGlide()
        // Traditional has its own pages and Shift letters, so neither carries over.
        if swapsKeys {
            grid.cancelTouches()
            page = .letters
            shift = .automatic
            lastShiftTap = 0
            lastSpaceTap = 0
        }
        voice.modeChanged()
        updateKeyboard()
        announce(newMode.name)
    }
    private func announce(_ text: String) {
        if UIAccessibility.isVoiceOverRunning { UIAccessibility.post(notification: .announcement, argument: text) }
    }

    /// One move per frame: right after a move the proxy reports a guess, and
    /// a second step taken from it would land inside a Nepali letter.
    private func queueCursor(letters: Int, lines: Int) {
        swipeRequest += 1
        swiped = nil
        pendingCursor += letters
        pendingLines += lines
        guard cursorStepper == nil else { return }
        stepCursor()
        runCursorSteps()
    }
    private func runCursorSteps() {
        guard cursorStepper == nil else { return }
        cursorStepper = Timer.scheduledTimer(withTimeInterval: 1.0 / 50, repeats: true) { [weak self] _ in self?.stepCursor() }
    }
    private func stepCursor() {
        if cursorRest > 0 { cursorRest -= 1; return }
        if caretJump != nil {
            continueJump()
            cursorRest = caretJump == nil ? 1 : 2
            return
        }
        if lineMove == nil, pendingLines != 0 {
            let direction = pendingLines.signum()
            pendingLines -= direction
            lineMove = LineMove(direction, column: lineColumn, width: view.bounds.width * 0.8)
        }
        if lineMove != nil {
            continueLineMove()
            cursorRest = caretJump == nil ? 1 : 2
            return
        }
        guard pendingCursor != 0 else {
            cursorStepper?.invalidate()
            cursorStepper = nil
            if cursorEnding { stopCursor() }
            return
        }
        let letters = pendingCursor
        pendingCursor = 0
        moveCursor(letters)
        cursorRest = caretJump == nil ? 1 : 2
    }
    /// A quick slide ends before its last frame; the caret still goes as far as the finger did.
    private func endCursor() {
        if cursorStepper == nil { stopCursor() } else { cursorEnding = true }
    }
    private func stopCursor() {
        pendingCursor = 0
        pendingLines = 0
        cursorRest = 0
        cursorEnding = false
        lineColumn = nil
        lineMove = nil
        lineMoveText = nil
        hostGivesText = false
        caretJump = nil
        cursorStepper?.invalidate()
        cursorStepper = nil
        afterSettling { [weak self] in self?.updateKeyboard() }
    }

    /// Moves across the next letters. Without context it does nothing instead of guessing a boundary.
    private func moveCursor(_ letters: Int) {
        guard !session.isComposing, englishComposition.isEmpty, correctionRestore == nil, !replacingWord else { return }
        guard caretJump == nil else { pendingCursor += letters; return }
        let before = editor.contextBefore ?? "", after = editor.contextAfter ?? ""
        if !before.isEmpty || !after.isEmpty { hostGivesText = true }
        let passed = letters < 0 ? before.suffix(-letters) : after.prefix(letters)
        if !passed.isEmpty {
            pendingCursor += letters - passed.count * letters.signum()
            jump(across: String(passed), letters.signum())
        } else if letters > 0, hostGivesText {
            // iOS gives no text after the caret at the end of a line, so only a line break can follow.
            pendingCursor += letters - 1
            jump(across: "\n", 1)
        } else {
            return
        }
        lineColumn = nil
    }

    private func continueLineMove() {
        guard !session.isComposing, !replacingWord, !editor.hasSelection, var move = lineMove else { lineMove = nil; return }
        let before = editor.contextBefore ?? "", after = editor.contextAfter ?? ""
        // Give a slow app a little time to report the last hop.
        if let last = lineMoveText, last == (before, after), lineMoveWaits < 3 { lineMoveWaits += 1; return }
        lineMoveWaits = 0
        if !before.isEmpty || !after.isEmpty { hostGivesText = true }
        let hop = move.next(before: before, after: after, readable: hostGivesText)
        lineMoveText = move.finished || hop.text.isEmpty ? nil : (before, after)
        lineColumn = move.column
        lineMove = move.finished ? nil : move
        if !hop.text.isEmpty { jump(across: hop.text, hop.direction) }
    }

    private func jump(across text: String, _ direction: Int) {
        let document = editor.documentIdentifier
        if document == nil || document != countsLetters.document { countsLetters = (document, nil) }
        caretJump = CaretJump(across: text, direction: direction)
        continueJump()
        if caretJump != nil { runCursorSteps() }
    }

    private func continueJump() {
        guard !session.isComposing, !replacingWord, editor.documentIdentifier == countsLetters.document, var jump = caretJump else { caretJump = nil; return }
        let offset = jump.next(before: editor.contextBefore ?? "", after: editor.contextAfter ?? "", countsLetters: &countsLetters.value)
        caretJump = jump.finished ? nil : jump
        guard offset != 0 else { return }
        edit { editor.adjustTextPosition(byCharacterOffset: offset) }
        session.reset()
        automaticSpace = false
    }
}


/// Light or dark comes from the keyboard's window, which iOS keeps matched to the panel it draws
/// behind the keys. The host's `keyboardAppearance` can be out of date after a switch, so it is not used.
enum KeyboardColors {
    static let background = UIColor { $0.userInterfaceStyle == .dark ? UIColor(red: 22/255, green: 22/255, blue: 24/255, alpha: 1) : UIColor(red: 0.82, green: 0.83, blue: 0.85, alpha: 1) }
    static let key = UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 59/255, alpha: 1) : .white }
    static let text = UIColor { $0.userInterfaceStyle == .dark ? .white : .black }
    static let secondaryText = UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 0.65, alpha: 1) : UIColor(white: 0.38, alpha: 1) }
    static let divider = UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 0.25, alpha: 1) : UIColor(white: 0.65, alpha: 1) }
    static let selectedPrediction = UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 0.24, alpha: 1) : UIColor(white: 0.94, alpha: 1) }
    /// Behind the three typing modes in the settings panel.
    static let settingsTrack = UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 43/255, alpha: 1) : UIColor(white: 0.74, alpha: 1) }
    static let popup = UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 0.36, alpha: 1) : .white }
    /// Shift while the next letter is a capital and the keys always show capitals.
    static let activeShift = UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 0.53, alpha: 1) : UIColor(white: 0.56, alpha: 1) }
    static let pressed = UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 0.48, alpha: 1) : UIColor(white: 0.9, alpha: 1) }
}

private class NativeKeyButton: UIButton {
    enum Kind { case character, command, space, immediate, delete, system }
    var kind = Kind.command
    var directText: String?
    var directAlternates: [String] = []
    var typesOnRelease: Bool { kind == .character || kind == .command || kind == .space }
    /// The a-z letter this key types, if any.
    var letter: Character? {
        guard kind == .character, let title = title(for: .normal), title.count == 1,
              let ch = title.lowercased().first, ch.isASCII, ch.isLetter else { return nil }
        return ch
    }
    var restingFill: UIColor = .clear { didSet { if !isHighlighted { backgroundColor = restingFill } } }
    /// Moves the title up by this many points.
    var titleLift: CGFloat = 0 { didSet { if oldValue != titleLift { setNeedsLayout() } } }
    /// The small character in the top corner: what the key types when held.
    var cornerHint: String? {
        didSet {
            guard oldValue != cornerHint else { return }
            if cornerHint != nil, hintLabel == nil {
                let label = UILabel()
                label.font = .systemFont(ofSize: 10, weight: .medium)
                label.textColor = KeyboardColors.secondaryText
                label.textAlignment = .right
                label.isAccessibilityElement = false
                label.accessibilityIdentifier = "key-corner-hint"
                label.alpha = contentAlpha
                addSubview(label)
                hintLabel = label
            }
            hintLabel?.text = cornerHint
            hintLabel?.isHidden = cornerHint == nil
            setNeedsLayout()
        }
    }
    private var hintLabel: UILabel?
    /// Fades what the key shows, for a Space cursor drag: its title, icon and corner hint together.
    var contentAlpha: CGFloat = 1 {
        didSet { titleLabel?.alpha = contentAlpha; imageView?.alpha = contentAlpha; hintLabel?.alpha = contentAlpha }
    }
    override var isHighlighted: Bool {
        didSet { if oldValue != isHighlighted { backgroundColor = isHighlighted ? KeyboardColors.pressed : restingFill } }
    }
    override func layoutSubviews() {
        super.layoutSubviews()
        if titleLift != 0, let label = titleLabel { label.frame.origin.y -= titleLift }
        hintLabel?.frame = CGRect(x: 0, y: 2, width: bounds.width - 4, height: 13)
        // An explicit path keeps shadows out of the offscreen render pass.
        if layer.shadowOpacity > 0 { layer.shadowPath = UIBezierPath(roundedRect: bounds, cornerRadius: layer.cornerRadius).cgPath }
    }
    override func accessibilityActivate() -> Bool {
        guard kind != .system else { return super.accessibilityActivate() }
        sendActions(for: .touchUpInside)
        return true
    }
}

extension NSAttributedString {
    /// A whole word for unfinished letters, with the part still to be typed in a lighter colour.
    static func completion(_ value: String, typed: String, font: UIFont) -> NSAttributedString {
        let title = NSMutableAttributedString(string: value, attributes: [.font: font, .foregroundColor: KeyboardColors.secondaryText])
        title.addAttribute(.foregroundColor, value: KeyboardColors.text, range: NSRange(location: 0, length: typed.utf16.count))
        return title
    }
}

private final class PredictionButton: NativeKeyButton {
    private static let restoreIconSide: CGFloat = 16
    private static let restoreGap: CGFloat = 5
    private static let restorePadding: CGFloat = 12

    private(set) var value: String?
    private var touchedValue: String?
    private var touching = false
    private var typed: String?
    private var isRestore = false

    /// `typed` is set for a completion: the part of it typed already. `restore` shows
    /// the compact undo pill (icon + original word) for an automatic correction.
    func show(_ newValue: String?, selected: Bool, original: Bool, typed newTyped: String? = nil, restore: Bool = false) {
        let showRestore = restore && newValue != nil
        // The word exactly as typed is shown in quotes, like Apple's keyboard, so it reads
        // as "keep what I typed" rather than another spelling (#26). The restore pill shows
        // the original word with an undo icon instead, never in quotes.
        // A purnabiram that brings its space is shown without it.
        let shown = newValue?.trimmingCharacters(in: .whitespaces)
        let title = shown.map { showRestore ? $0 : (original ? "“\($0)”" : $0) }
        if newValue != value || title != currentTitle || newTyped != typed || showRestore != isRestore {
            value = newValue
            typed = newTyped
            isRestore = showRestore
            setTitle(title, for: .normal)
            setAttributedTitle(newValue.flatMap { value in
                showRestore ? nil : newTyped.map { .completion(value, typed: $0, font: .systemFont(ofSize: 17)) }
            }, for: .normal)
            if showRestore, let newValue {
                setImage(UIImage(systemName: "arrow.uturn.backward",
                                 withConfiguration: UIImage.SymbolConfiguration(pointSize: 14, weight: .medium)), for: .normal)
                accessibilityLabel = "Restore " + newValue
                contentHorizontalAlignment = .center
                semanticContentAttribute = .forceLeftToRight
                imageView?.contentMode = .scaleAspectFit
                titleLabel?.lineBreakMode = .byTruncatingTail
                titleLabel?.numberOfLines = 1
                titleLabel?.adjustsFontSizeToFitWidth = false
            } else {
                setImage(nil, for: .normal)
                accessibilityLabel = shown.map { (newTyped == nil ? "Choose " : "Complete as ") + $0 }
            }
            isHidden = newValue == nil
            invalidateIntrinsicContentSize()
            setNeedsLayout()
        }
        guard newValue != nil else { return }
        restingFill = selected ? KeyboardColors.selectedPrediction : .clear
        titleLabel?.font = .systemFont(ofSize: 17, weight: selected ? .medium : .regular)
        accessibilityTraits = selected ? [.button, .selected] : .button
        accessibilityValue = selected ? "Selected" : nil
        accessibilityHint = showRestore
            ? "Restores the original typed word and suppresses this correction for the session."
            : original ? "Keeps the Roman spelling" : typed != nil ? "Writes the whole word." : "Inserts this spelling. Swipe the suggestions for more."
        if showRestore {
            invalidateIntrinsicContentSize()
            setNeedsLayout()
        }
    }
    override var intrinsicContentSize: CGSize {
        guard isRestore, let title = currentTitle else { return super.intrinsicContentSize }
        let font = titleLabel?.font ?? UIFont.systemFont(ofSize: 17, weight: .medium)
        let textWidth = ceil((title as NSString).size(withAttributes: [.font: font]).width)
        return CGSize(width: ceil(Self.restorePadding * 2 + Self.restoreIconSide + Self.restoreGap + textWidth), height: 30)
    }
    override func beginTracking(_ touch: UITouch, with event: UIEvent?) -> Bool { touching = true; touchedValue = value; return super.beginTracking(touch, with: event) }
    override func cancelTracking(with event: UIEvent?) { touching = false; super.cancelTracking(with: event) }
    /// A suggestion that changed while the finger was down is not what the user chose.
    func takeTouchedValue() -> String? {
        defer { touching = false; touchedValue = nil }
        return touching && touchedValue != value ? nil : value
    }
    override func layoutSubviews() {
        super.layoutSubviews()
        guard isRestore else { return }
        layer.cornerRadius = bounds.height / 2
        layer.borderWidth = 1
        layer.borderColor = KeyboardColors.divider.resolvedColor(with: traitCollection).cgColor
        layer.masksToBounds = true
        guard let imageView, let titleLabel, imageView.image != nil else { return }
        let padding = Self.restorePadding, gap = Self.restoreGap, iconSide = Self.restoreIconSide
        let font = titleLabel.font ?? UIFont.systemFont(ofSize: 17, weight: .medium)
        let textWidth = ceil(((titleLabel.text ?? "") as NSString).size(withAttributes: [.font: font]).width)
        let maxTitleWidth = max(0, bounds.width - padding * 2 - iconSide - gap)
        let titleWidth = min(textWidth, maxTitleWidth)
        let total = iconSide + gap + titleWidth
        let start = max(padding, floor((bounds.width - total) / 2))
        imageView.frame = CGRect(x: start, y: (bounds.height - iconSide) / 2, width: iconSide, height: iconSide)
        titleLabel.frame = CGRect(x: start + iconSide + gap, y: 0, width: titleWidth, height: bounds.height)
        titleLabel.textAlignment = .left
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.numberOfLines = 1
    }
}

/// Smooth, age-faded visual trail drawn over the keys. It never takes touches or accessibility.
private final class SwipeTrailView: UIView {
    var points: [CGPoint] = []
    var times: [TimeInterval] = []
    var now: TimeInterval = 0
    var fadeExtra: CGFloat = 1
    private let lifetime: TimeInterval = 0.50
    private let maxAlpha: CGFloat = 0.45

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        isAccessibilityElement = false
        accessibilityElementsHidden = true
        backgroundColor = .clear
        isOpaque = false
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func clear() {
        if !points.isEmpty || !times.isEmpty { points = []; times = []; setNeedsDisplay() }
    }

    private func alpha(at time: TimeInterval, extra: CGFloat) -> CGFloat {
        let remaining = 1 - CGFloat(max(0, now - time) / lifetime)
        if remaining <= 0 { return 0 }
        let eased = remaining * (2 - remaining)
        return min(1, maxAlpha * eased * extra)
    }

    override func draw(_ rect: CGRect) {
        guard points.count >= 2, let context = UIGraphicsGetCurrentContext() else { return }
        let path = CGMutablePath()
        path.move(to: points[0])
        if points.count == 2 {
            path.addLine(to: points[1])
        } else {
            for index in 1..<(points.count - 1) {
                let control = points[index]
                let next = points[index + 1]
                path.addQuadCurve(to: CGPoint(x: (control.x + next.x) / 2, y: (control.y + next.y) / 2), control: control)
            }
            path.addLine(to: points[points.count - 1])
        }
        let startAlpha = alpha(at: times.first ?? now, extra: fadeExtra)
        let endAlpha = alpha(at: times.last ?? now, extra: fadeExtra)
        guard startAlpha > 0 || endAlpha > 0 else { return }
        let color = KeyboardColors.text.resolvedColor(with: traitCollection)
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, baseAlpha: CGFloat = 0
        color.getRed(&red, green: &green, blue: &blue, alpha: &baseAlpha)
        context.saveGState()
        context.addPath(path)
        context.setLineWidth(4.0)
        context.setLineCap(.round)
        context.setLineJoin(.round)
        let first = points[0], last = points[points.count - 1]
        if hypot(last.x - first.x, last.y - first.y) > 2,
           let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                     colors: [UIColor(red: red, green: green, blue: blue, alpha: startAlpha).cgColor,
                                              UIColor(red: red, green: green, blue: blue, alpha: endAlpha).cgColor] as CFArray,
                                     locations: [0, 1]) {
            context.replacePathWithStrokedPath()
            context.clip()
            context.drawLinearGradient(gradient, start: first, end: last,
                                       options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        } else {
            context.setStrokeColor(UIColor(red: red, green: green, blue: blue, alpha: max(startAlpha, endAlpha)).cgColor)
            context.strokePath()
        }
        context.restoreGState()
    }
}

/// Owns every touch on the keys. Keys sit on fixed QWERTY pitches; a touch in a
/// gap goes to the nearest key, and a second finger finishes the first letter.
private final class KeyGridView: UIView {
    var onPress: () -> Void = {}
    var onDeleteDown: () -> Void = {}
    var onDeleteUp: () -> Void = {}
    var onCursorStart: () -> Void = {}
    var onCursorMove: (_ letters: Int, _ lines: Int) -> Void = { _, _ in }
    var onCursorEnd: () -> Void = {}
    var onSwipe: (_ points: [CGPoint], _ keys: [(Character, CGRect)]) -> Void = { _, _ in }
    var onKeyTouchDown: () -> Void = {}
    var onSwipeStart: () -> Void = {}
    var swipeEnabled: () -> Bool = { false }
    var onLayout: () -> Void = {}
    var cursorHoldDelay: TimeInterval = 0.4
    private var cursorTimer: Timer?
    private var cursorTouch: UITouch?
    private var cursorDrag = CursorDrag(at: .zero)
    weak var popupContainer: UIView?
    var showsPreview = true
    var keyLayout = KeyLayout.standard { didSet { setNeedsLayout() } }
    private var rows: [[NativeKeyButton]] = []
    private var resolvesReplacedKeys = false
    private var columns = 10
    private var hasDirectStop = false
    private var hasGlobe = false
    /// Asked on each tap; see KeyboardViewController.letterContext.
    var letterContext: () -> Substring? = { nil }
    /// Asked on each tap: the letter table of the typing mode.
    var letterModel: () -> KeyLetterModel = { .nepali }
    private var targets: [NativeKeyButton] = []
    private var targetKeys: [KeyDecoder.Key] = []
    private var active: [UITouch: NativeKeyButton] = [:]
    /// The least time a tapped key looks pressed. A touch's start and end can arrive together,
    /// and without it the key would go back before a frame shows it (#451).
    private static let minimumPressedTime: TimeInterval = 0.1
    private final class PressedLook {
        /// When the work of the key press was done, so the screen could show the key. Not the touch's own time, which can be older.
        var since: TimeInterval?
        var lifted = false
        var timer: Timer?
    }
    /// The keys that look pressed, some of them for a moment after the finger lifted.
    private var looks: [NativeKeyButton: PressedLook] = [:]
    private let popup = KeyPopup()
    private let alternatePopup = DirectAlternatePopup()
    private var alternateTimer: Timer?
    private weak var alternateTouch: UITouch?
    var onDirectAlternate: (NativeKeyButton, String) -> Void = { _, _ in }
    private let trailView = SwipeTrailView()
    private var swipeTouch: UITouch?
    private var swipePoints: [CGPoint] = []
    private var swipeDrawPoints: [CGPoint] = []
    private var swipeDrawTimes: [TimeInterval] = []
    private var swipeTracing = false
    private var swipeStarted = false
    private var swipeLength: CGFloat = 0
    private var swipeThreshold: CGFloat = 40
    private var swipeStartFrame: CGRect = .zero
    private var swipePrevious: CGPoint?
    private var trailFadePoints: [CGPoint] = []
    private var trailFadeTimes: [TimeInterval] = []
    private var trailFadeStart: TimeInterval?
    private var trailTimer: Timer?

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        alternatePopup.isHidden = true
        trailView.isHidden = true
        addSubview(trailView)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    deinit {
        trailTimer?.invalidate()
        alternateTimer?.invalidate()
    }

    func show(rows keys: [[NativeKeyButton]], bottom: [NativeKeyButton], directColumns: Int,
              resolvesReplacedKeys: Bool, hasDirectStop: Bool, hasGlobe: Bool) {
        self.resolvesReplacedKeys = resolvesReplacedKeys
        self.hasGlobe = hasGlobe
        columns = directColumns
        self.hasDirectStop = hasDirectStop
        // A finger on the page key is still down while its page is replaced.
        let next = keys + [bottom]
        let nextKeys = Set(next.joined().map(ObjectIdentifier.init))
        for button in rows.joined() where !nextKeys.contains(ObjectIdentifier(button)) { button.isHighlighted = false; button.removeFromSuperview() }
        for button in next.joined() where button.superview !== self { addSubview(button) }
        bringSubviewToFront(trailView)
        rows = next
        targets = []
        targetKeys = []
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        trailView.frame = bounds
        bringSubviewToFront(trailView)
        defer {
            targets = Array(rows.joined())
            targetKeys = targets.map { KeyDecoder.Key(frame: $0.frame, letter: $0.letter) }
            onLayout()
        }
        guard !rows.isEmpty else { return }
        let gap: CGFloat = 6
        let width = bounds.width - margins.left - margins.right
        let keyWidth = max(1, (width - CGFloat(columns - 1) * gap) / CGFloat(columns))
        let places = keyLayout.rows(rows.count, in: bounds.height)
        if columns == 11 {
            // Eleven keys are narrow on small phones. One size for all, so letters stay even.
            let size = min(22, (keyWidth * 0.8).rounded(.down))
            for button in rows.dropLast().joined() where button.directText != nil && button.titleLabel?.font.pointSize != size {
                button.titleLabel?.font = .systemFont(ofSize: size)
            }
        }
        for (index, buttons) in rows.enumerated() {
            let y = places[index].y, height = places[index].height
            func place(_ button: UIButton, _ x: CGFloat, _ keyWidth: CGFloat) {
                button.frame = CGRect(x: margins.left + x, y: y, width: max(1, keyWidth), height: height)
            }
            guard let first = buttons.first, let last = buttons.last else { continue }
            switch index {
            case rows.count - 1:
                // Page, globe (older iPhones) and emoji keys share the left side.
                let trailing = hasDirectStop ? 3 : 2
                let leading = buttons.dropLast(trailing)
                let small = (width * 0.25 - gap) / 2
                let end = hasGlobe ? width * 0.2 : width * 0.24
                let spaceEnd = width - end - gap
                for (offset, button) in leading.enumerated() { place(button, CGFloat(offset) * (small + gap), small) }
                let spaceStart = CGFloat(leading.count) * (small + gap)
                place(last, width - end, end)
                if hasDirectStop { place(buttons[buttons.count - 2], spaceEnd - small, small) }
                let stopWidth = hasDirectStop ? small + gap : 0
                place(buttons[buttons.count - trailing], spaceStart, spaceEnd - stopWidth - spaceStart)
            case rows.count - 2 where resolvesReplacedKeys:
                // Like Gboard, the shorter third row reserves wider edge controls.
                let middle = buttons.dropFirst().dropLast()
                let middleWidth = width * min(0.78, CGFloat(middle.count) * 0.086)
                let middleStart = (width - middleWidth) / 2
                let each = (middleWidth - CGFloat(middle.count - 1) * gap) / CGFloat(middle.count)
                let function = max(1, middleStart - gap)
                place(first, 0, function)
                place(last, width - function, function)
                for (offset, button) in middle.enumerated() {
                    place(button, middleStart + CGFloat(offset) * (each + gap), each)
                }
            case rows.count - 2:
                let function = keyWidth * 1.35
                place(first, 0, function)
                place(last, width - function, function)
                let middle = buttons.dropFirst().dropLast()
                let total = 7 * keyWidth + 6 * gap
                let each = (total - CGFloat(middle.count - 1) * gap) / CGFloat(max(1, middle.count))
                for (offset, button) in middle.enumerated() { place(button, (width - total) / 2 + CGFloat(offset) * (each + gap), each) }
            default:
                // Traditional letters use 11 columns; a 10-key number row still spans the width.
                let rowWidth = buttons.count == 10 && columns == 11
                    ? max(1, (width - 9 * gap) / 10) : keyWidth
                let total = CGFloat(buttons.count) * rowWidth + CGFloat(buttons.count - 1) * gap
                for (offset, button) in buttons.enumerated() { place(button, (width - total) / 2 + CGFloat(offset) * (rowWidth + gap), rowWidth) }
            }
        }
    }

    /// Where the panel puts Cancel and Done: over the keys of the bottom row.
    func voiceRow(in view: UIView) -> VoicePanel.Row {
        guard let keys = rows.last, let space = keys.firstIndex(where: { $0.kind == .space }) else { return .init() }
        func union(_ keys: ArraySlice<NativeKeyButton>) -> CGRect {
            convert(keys.map(\.frame).reduce(CGRect.null) { $0.union($1) }, to: view)
        }
        // With the globe in the row, Cancel has only the place of 123.
        let globe = keys.firstIndex { $0.kind == .system }
        return .init(cancel: union(keys[..<(globe ?? space)]), done: union(keys[(globe.map { $0 + 1 } ?? space)...]),
                     globe: globe.map { convert(keys[$0].frame, to: view) })
    }

    private func intendedKey(at point: CGPoint) -> NativeKeyButton? {
        if targets.isEmpty { layoutIfNeeded() }
        return KeyDecoder.choose(point, keys: targetKeys, context: letterContext(), model: letterModel()).map { targets[$0] }
    }

    private func nearestKey(to point: CGPoint) -> NativeKeyButton? {
        rows.joined().min { distance($0.frame, point) < distance($1.frame, point) }
    }
    private func distance(_ rect: CGRect, _ point: CGPoint) -> CGFloat {
        let dx = max(rect.minX - point.x, 0, point.x - rect.maxX)
        let dy = max(rect.minY - point.y, 0, point.y - rect.maxY)
        return dx * dx + dy * dy
    }

    /// Outside the longest key row.
    var margins = OneHanded.off.margins { didSet { if margins != oldValue { setNeedsLayout() } } }
    /// How far past its left and right edges a tap still goes to the nearest key.
    var slack: (left: CGFloat, right: CGFloat) = (0, 0)
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        bounds.inset(by: UIEdgeInsets(top: 0, left: -slack.left, bottom: 0, right: -slack.right)).contains(point)
    }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard isUserInteractionEnabled, !isHidden, self.point(inside: point, with: event) else { return nil }
        // Only the keyboard-switch key needs UIKit's own touch handling.
        if let key = nearestKey(to: point), key.kind == .system { return key }
        return self
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches.sorted(by: { $0.timestamp < $1.timestamp }) { began(touch, at: touch.location(in: self)) }
    }
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            if touch === swipeTouch, swipeTracing, let samples = event?.coalescedTouches(for: touch), !samples.isEmpty {
                for sample in samples { moved(touch, to: sample.location(in: self), at: sample.timestamp) }
            } else {
                moved(touch, to: touch.location(in: self), at: touch.timestamp)
            }
        }
    }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches.sorted(by: { $0.timestamp < $1.timestamp }) { ended(touch) }
    }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            if touch === swipeTouch { clearSwipe() }
            release(touch)
        }
    }

    func cancelTouches() {
        clearSwipe()
        for touch in Array(active.keys) { release(touch) }
        for key in Array(looks.keys) { showReleased(key) }
    }

    func cancelGlide() {
        let wasStarted = swipeStarted
        let touch = swipeTouch
        guard swipeTouch != nil || swipeStarted || trailView.isHidden == false || trailFadeStart != nil || trailTimer != nil else { return }
        clearSwipe()
        if wasStarted, let touch, active[touch] != nil { release(touch) }
    }

    private func trace(_ point: CGPoint, at time: TimeInterval) {
        let previous = swipePrevious ?? point
        let dx = point.x - previous.x, dy = point.y - previous.y
        let distance = hypot(dx, dy)
        guard distance >= 1 else { return }
        swipePoints.append(point)
        swipeLength += distance
        swipePrevious = point
        let drawLast = swipeDrawPoints.last
        let drawPoint = drawLast.map { CGPoint(x: $0.x + (point.x - $0.x) * 0.42, y: $0.y + (point.y - $0.y) * 0.42) } ?? point
        if drawLast == nil || hypot(drawPoint.x - drawLast!.x, drawPoint.y - drawLast!.y) >= 1.5 {
            swipeDrawPoints.append(drawPoint)
            swipeDrawTimes.append(time)
        }
        if !swipeStarted, swipeLength >= swipeThreshold, !swipeStartFrame.contains(point) {
            swipeStarted = true
            stopWaitingForAlternates()
            if let key = swipeTouch.flatMap({ active[$0] }) { showReleased(key) }
            onSwipeStart()
            startTrailTimer()
            updateTrailDisplay()
        } else if swipeStarted {
            updateTrailDisplay()
        }
    }

    private func startTrailTimer() {
        guard trailTimer == nil else { return }
        let timer = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in self?.trailTick() }
        RunLoop.main.add(timer, forMode: .common)
        trailTimer = timer
    }

    private func stopTrailTimer() {
        trailTimer?.invalidate()
        trailTimer = nil
    }

    private func trailTick() {
        if swipeStarted || trailFadeStart != nil {
            updateTrailDisplay()
        } else {
            stopTrailTimer()
        }
    }

    private func pruneTrail(_ points: inout [CGPoint], _ times: inout [TimeInterval], now: TimeInterval) {
        while points.count > 2, now - times[0] > 0.50 {
            points.removeFirst()
            times.removeFirst()
        }
    }

    private func updateTrailDisplay() {
        let now = ProcessInfo.processInfo.systemUptime
        if swipeStarted {
            pruneTrail(&swipeDrawPoints, &swipeDrawTimes, now: now)
            if swipeDrawPoints.count >= 2, let lastTime = swipeDrawTimes.last, now - lastTime <= 0.50 {
                trailView.points = swipeDrawPoints
                trailView.times = swipeDrawTimes
                trailView.now = now
                trailView.fadeExtra = 1
                trailView.isHidden = false
                trailView.setNeedsDisplay()
            } else {
                trailView.clear()
                trailView.isHidden = true
            }
        } else if let start = trailFadeStart {
            let progress = (now - start) / 0.14
            if progress >= 1 || trailFadePoints.count < 2 {
                trailFadePoints = []
                trailFadeTimes = []
                trailFadeStart = nil
                trailView.clear()
                trailView.isHidden = true
                stopTrailTimer()
            } else {
                pruneTrail(&trailFadePoints, &trailFadeTimes, now: now)
                trailView.points = trailFadePoints
                trailView.times = trailFadeTimes
                trailView.now = now
                trailView.fadeExtra = max(0, 1 - CGFloat(progress))
                trailView.isHidden = false
                trailView.setNeedsDisplay()
            }
        } else {
            trailView.clear()
            trailView.isHidden = true
            stopTrailTimer()
        }
    }

    private func startTrailFade() {
        trailFadePoints = swipeDrawPoints
        trailFadeTimes = swipeDrawTimes
        trailFadeStart = ProcessInfo.processInfo.systemUptime
        resetSwipeFields()
        startTrailTimer()
        updateTrailDisplay()
    }

    private func resetSwipeFields() {
        swipeTouch = nil
        swipePoints = []
        swipeDrawPoints = []
        swipeDrawTimes = []
        swipeTracing = false
        swipeStarted = false
        swipeLength = 0
        swipePrevious = nil
        swipeStartFrame = .zero
    }

    private func clearSwipe() {
        resetSwipeFields()
        trailFadePoints = []
        trailFadeTimes = []
        trailFadeStart = nil
        stopTrailTimer()
        trailView.clear()
        trailView.isHidden = true
    }

    func letterKeys() -> [(Character, CGRect)] {
        guard !rows.isEmpty else { return [] }
        return rows.joined().compactMap { button -> (Character, CGRect)? in
            guard let letter = button.letter, button.frame.width > 0, button.frame.height > 0 else { return nil }
            return (letter, button.frame)
        }
    }

    private var isBusy: Bool { swipeStarted || cursorTouch != nil }

    /// Finishes keys still held, for a new press on the grid or on a key outside it.
    /// False during a swipe or a cursor move, when a new press does nothing.
    @discardableResult func finishHeldKeys() -> Bool {
        guard !isBusy else { return false }
        for earlier in active.filter({ $0.value.typesOnRelease }).keys { ended(earlier) }
        return true
    }

    private func began(_ touch: UITouch, at point: CGPoint) {
        guard !isBusy, let firstKey = intendedKey(at: point), firstKey.isEnabled else { return }
        let startedOnDirectPage = resolvesReplacedKeys
        // Fast typing overlaps fingers: finish the earlier key first, in order.
        finishHeldKeys()
        // A one-shot Devanagari Shift can replace the grid as that key finishes.
        // Roman symbols still belong to their original touch even if Space changes the page.
        let key = startedOnDirectPage && resolvesReplacedKeys && firstKey.superview !== self
            ? intendedKey(at: point) : firstKey
        guard let key, key.isEnabled else { return }
        onKeyTouchDown()
        active[touch] = key
        showPressed(key)
        onPress()
        if key.kind == .character, key.letter != nil, swipeEnabled() {
            swipeTouch = touch
            swipeTracing = true
            swipeStarted = false
            swipePoints = [point]
            swipeDrawPoints = [point]
            swipeDrawTimes = [touch.timestamp]
            swipeLength = 0
            swipePrevious = point
            swipeThreshold = max(40, key.frame.width * 1.4)
            swipeStartFrame = key.frame
        }
        switch key.kind {
        case .character:
            showPopup(key)
            waitForAlternates(touch, key: key)
        case .delete: onDeleteDown()
        case .immediate: key.sendActions(for: .touchUpInside)
        case .space: waitForCursorHold(touch, at: point)
        case .command, .system: break
        }
    }

    private func moved(_ touch: UITouch, to point: CGPoint, at time: TimeInterval) {
        if cursorTouch === touch { moveCursor(to: point); return }
        if touch === swipeTouch, swipeTracing {
            trace(point, at: time)
            return
        }
        if alternateTouch === touch, !alternatePopup.isHidden {
            alternatePopup.move(to: convert(point, to: alternatePopup))
            return
        }
        guard let key = active[touch], key.kind == .character, distance(key.frame, point) > 64,
              let next = nearestKey(to: point), next !== key, next.kind == .character else { return }
        showReleased(key)
        showPressed(next)
        active[touch] = next
        showPopup(next)
        waitForAlternates(touch, key: next)
    }

    private func ended(_ touch: UITouch) {
        if touch === swipeTouch {
            let wasSwipe = swipeStarted
            let points = swipePoints
            let keys = letterKeys()
            if wasSwipe {
                startTrailFade()
                release(touch)
                if points.count >= 2 { onSwipe(points, keys) }
                return
            }
            clearSwipe()
        }
        guard let key = active[touch] else { return }
        let movedCursor = cursorTouch === touch
        let choosingAlternate = alternateTouch === touch && !alternatePopup.isHidden
        let alternate = alternatePopup.selectedValue
        release(touch, lingers: true)
        if choosingAlternate {
            if let alternate { onDirectAlternate(key, alternate) }
            return
        }
        if movedCursor { return }
        if key.typesOnRelease { key.sendActions(for: .touchUpInside) }
    }

    private func showPressed(_ key: NativeKeyButton) {
        looks[key]?.timer?.invalidate()
        let look = PressedLook()
        looks[key] = look
        key.isHighlighted = true
        DispatchQueue.main.async { [weak self] in
            guard let self, self.looks[key] === look else { return }
            look.since = ProcessInfo.processInfo.systemUptime
            self.finishLook(key)
        }
    }

    /// Ends the look of a key whose finger has lifted, once it has shown for long enough.
    private func finishLook(_ key: NativeKeyButton) {
        guard let look = looks[key], look.lifted, let since = look.since else { return }
        let left = since + Self.minimumPressedTime - ProcessInfo.processInfo.systemUptime
        guard left > 0 else { return showReleased(key) }
        let timer = Timer(timeInterval: left, repeats: false) { [weak self] _ in self?.showReleased(key) }
        look.timer?.invalidate()
        look.timer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func showReleased(_ key: NativeKeyButton) {
        looks.removeValue(forKey: key)?.timer?.invalidate()
        key.isHighlighted = false
        if popup.key === key { popup.hide() }
    }

    /// Lets go of the key at once. With `lingers`, only its look may stay a moment longer.
    private func release(_ touch: UITouch, lingers: Bool = false) {
        guard let key = active.removeValue(forKey: touch) else { return }
        if key.kind == .delete { onDeleteUp() }
        if key.kind == .space { endCursorHold(touch) }
        if alternateTouch === touch {
            stopWaitingForAlternates()
            alternatePopup.isHidden = true
        }
        guard lingers, let look = looks[key] else { return showReleased(key) }
        look.lifted = true
        finishLook(key)
    }

    private func waitForAlternates(_ touch: UITouch, key: NativeKeyButton) {
        alternateTimer?.invalidate()
        alternateTouch = nil
        guard !key.directAlternates.isEmpty else { return }
        alternateTouch = touch
        let timer = Timer(timeInterval: 0.4, repeats: false) { [weak self, weak touch, weak key] _ in
            guard let self, let touch, let key, let container = self.popupContainer,
                  self.active[touch] === key, key.superview === self else { return }
            // From here the finger chooses; it no longer swipes.
            if self.swipeTouch === touch { self.resetSwipeFields() }
            self.popup.hide()
            self.alternatePopup.show(key.directAlternates, above: key, in: container, finger: touch)
        }
        alternateTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }
    private func stopWaitingForAlternates() {
        alternateTimer?.invalidate()
        alternateTimer = nil
        alternateTouch = nil
    }

    // MARK: Hold Space to move the cursor

    private func waitForCursorHold(_ touch: UITouch, at point: CGPoint) {
        cursorTimer?.invalidate()
        cursorTimer = Timer.scheduledTimer(withTimeInterval: cursorHoldDelay, repeats: false) { [weak self, weak touch] _ in
            guard let self, let touch, self.active[touch] != nil, self.cursorTouch == nil else { return }
            self.cursorTouch = touch
            self.cursorDrag = CursorDrag(at: touch.location(in: self))
            for key in self.rows.joined() { key.contentAlpha = 0.15 }
            self.onCursorStart()
        }
    }
    private func moveCursor(to point: CGPoint) {
        let steps = cursorDrag.move(to: point)
        if steps != (0, 0) { onCursorMove(steps.letters, steps.lines) }
    }
    private func endCursorHold(_ touch: UITouch) {
        cursorTimer?.invalidate()
        cursorTimer = nil
        guard cursorTouch === touch else { return }
        cursorTouch = nil
        for key in rows.joined() { key.contentAlpha = 1 }
        onCursorEnd()
    }

    private func showPopup(_ key: NativeKeyButton) {
        guard let popupContainer, showsPreview, UIDevice.current.userInterfaceIdiom == .phone else { return }
        popup.show(for: key, in: popupContainer)
    }
}

/// What a held key offers. The key grid still owns the finger until release.
private final class DirectAlternatePopup: UIStackView {
    private var choices: [String] = []
    private var selection: Int?
    private var bottomOfOrigin: CGFloat = 0
    /// The choice above the key, and where the finger was when the choices opened.
    private var first = 0
    private var opened = CGPoint.zero
    /// A key also takes touches beside it, which can lie under another choice. Less movement than this never leaves the first one.
    private static let slideStart: CGFloat = 8
    var selectedValue: String? { selection.map { choices[$0] } }

    func show(_ values: [String], above key: UIButton, in container: UIView, finger: UITouch) {
        for view in arrangedSubviews { removeArrangedSubview(view); view.removeFromSuperview() }
        distribution = .fillEqually
        backgroundColor = KeyboardColors.popup
        layer.cornerRadius = 9
        layer.masksToBounds = true
        isUserInteractionEnabled = false
        accessibilityElementsHidden = true
        accessibilityIdentifier = "direct-alternates-popup"
        if superview !== container { container.addSubview(self) }
        container.bringSubviewToFront(self)
        let anchor = key.convert(key.bounds, to: container)
        let width = min(CGFloat(values.count) * max(34, anchor.width), container.bounds.width - 4)
        let halfCell = width / CGFloat(values.count) / 2
        let opensLeft = anchor.midX - halfCell + width > container.bounds.width - 2
        choices = opensLeft ? Array(values.reversed()) : values
        let start = opensLeft ? anchor.midX + halfCell - width : anchor.midX - halfCell
        let x = min(max(2, start), container.bounds.width - width - 2)
        frame = CGRect(x: x, y: max(0, anchor.minY - 46), width: width, height: 42)
        bottomOfOrigin = anchor.maxY - frame.minY
        for value in choices {
            let label = UILabel()
            label.font = .systemFont(ofSize: 18)
            label.adjustsFontSizeToFitWidth = true
            label.minimumScaleFactor = 0.6
            label.text = NepaliKeyLayout.keycap(for: value)
            label.textAlignment = .center
            label.textColor = KeyboardColors.text
            addArrangedSubview(label)
        }
        isHidden = false
        opened = container.convert(finger.location(in: container), to: self)
        first = opensLeft ? choices.count - 1 : 0
        select(first)
    }

    func move(to point: CGPoint) {
        if hypot(point.x - opened.x, point.y - opened.y) < Self.slideStart { select(first); return }
        guard point.y >= -24, point.y <= bottomOfOrigin + 8, point.x >= -8,
              point.x <= bounds.width + 8, bounds.width > 0 else { select(nil); return }
        if abs(point.x - opened.x) < Self.slideStart { select(first); return }
        let index = Int(point.x / (bounds.width / CGFloat(choices.count)))
        select(max(0, min(choices.count - 1, index)))
    }

    private func select(_ index: Int?) {
        selection = index
        for (offset, label) in arrangedSubviews.enumerated() {
            label.backgroundColor = offset == index ? KeyboardColors.selectedPrediction : .clear
        }
    }
}

/// The enlarged letter above a pressed key.
private final class KeyPopup: UIView {
    private(set) weak var key: NativeKeyButton?
    private let label = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        isAccessibilityElement = false
        accessibilityElementsHidden = true
        backgroundColor = KeyboardColors.popup
        layer.cornerRadius = 10
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.25
        layer.shadowOffset = CGSize(width: 0, height: 1)
        layer.shadowRadius = 3
        label.textAlignment = .center
        label.font = .systemFont(ofSize: 32)
        label.textColor = KeyboardColors.text
        label.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        addSubview(label)
        isHidden = true
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func show(for key: NativeKeyButton, in container: UIView) {
        self.key = key
        if superview !== container { container.addSubview(self) }
        label.text = key.currentTitle
        let rect = key.convert(key.bounds, to: container)
        let width = rect.width + 16, height: CGFloat = 50
        let x = min(max(2, rect.midX - width / 2), container.bounds.width - width - 2)
        frame = CGRect(x: x, y: max(0, rect.minY - height - 4), width: width, height: height)
        label.frame = bounds
        layer.shadowPath = UIBezierPath(roundedRect: bounds, cornerRadius: 10).cgPath
        isHidden = false
    }
    func hide() { key = nil; isHidden = true }
}

extension KeyboardViewController: VoiceKeyboardHost {
    var voiceEditor: NepTypeDocumentEditing { editor }
    var voiceFieldFits: Bool {
        if let testVoiceAllowed { return testVoiceAllowed }
        if testEditor != nil, testLiteralField != nil { return false }
        let proxy = textDocumentProxy
        return Self.voiceAllowed(secure: proxy.isSecureTextEntry == true, content: proxy.textContentType ?? nil, keyboard: proxy.keyboardType)
    }
    var voiceTraits: String {
        if let testVoiceTraits { return testVoiceTraits }
        let proxy = textDocumentProxy
        return [proxy.keyboardType?.rawValue, proxy.returnKeyType?.rawValue, proxy.autocapitalizationType?.rawValue, proxy.autocorrectionType?.rawValue]
            .map { $0.map(String.init) ?? "-" }.joined(separator: " ") + " " + ((proxy.textContentType ?? nil)?.rawValue ?? "-")
    }
    var voiceFullAccess: Bool { testFullAccess ?? hasFullAccess }
    var voiceLanguage: TypingLanguage { convertedSession.language }
    var voiceFlags: UInt32 {
        // Traditional works in All Nepali, so its dictated numbers are ०–९ too.
        VoiceSettings(.standard).flags(nepaliDigits: voiceLanguage == .allNepali, purnabiramSpace: Self.savedPurnabiramSpace)
    }
    func voiceWillListen() {
        swipeRequest += 1
        swiped = nil
        swipedUse = nil
        releaseComposition()
        recorder.history.forget()
        tapped = nil
        englishWord = nil
    }
    func voiceEdit(_ change: () -> Void) {
        voiceEditing = true
        edit(change)
        voiceEditing = false
    }
    func voiceDidEdit() {
        if !session.context.isEmpty { session.reset() }
        automaticSpace = false
        lastSpaceTap = 0
        invalidateLineState()
        updateKeyboard()
    }
    func voiceChanged() { updateKeyboard() }
    func voiceOpenApp(_ url: URL, _ done: @escaping @MainActor (Bool) -> Void) {
        if let testOpenApp { testOpenApp(url, done) } else { open(url, done) }
    }
    func voiceTap() { keyTaps.tap() }
}
