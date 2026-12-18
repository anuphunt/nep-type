import UIKit

/// Small editing boundary; UIKit's proxy remains the production implementation.
protocol NepTypeDocumentEditing: AnyObject {
    var documentIdentifier: UUID? { get }
    var contextBefore: String? { get }
    var contextAfter: String? { get }
    var hasSelection: Bool { get }
    func setMarkedText(_ text: String, selectedRange: NSRange)
    func unmarkText()
    func insertText(_ text: String)
    func deleteBackward()
    func adjustTextPosition(byCharacterOffset offset: Int)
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
    var hasSelection: Bool { owner?.textDocumentProxy.selectedText?.isEmpty == false }
    func setMarkedText(_ text: String, selectedRange: NSRange) { owner?.textDocumentProxy.setMarkedText(text, selectedRange: selectedRange) }
    func unmarkText() { owner?.textDocumentProxy.unmarkText() }
    func insertText(_ text: String) { owner?.textDocumentProxy.insertText(text) }
    func deleteBackward() { owner?.textDocumentProxy.deleteBackward() }
    func adjustTextPosition(byCharacterOffset offset: Int) { owner?.textDocumentProxy.adjustTextPosition(byCharacterOffset: offset) }
}

/// Offline Nepali keyboard.
///
/// The keys are created once and kept on screen. A keystroke crosses into the
/// engine once, then updates only the labels that changed, so a finger already
/// down on a key never loses that key to a redraw.
final class KeyboardViewController: UIInputViewController {
    private enum Shift { case automatic, on, off, locked }
    private enum Page { case letters, symbols, moreSymbols, directPunctuation }
    private struct DirectPage: Hashable {
        let layout: NepaliKeyLayout
        let layer: NepaliKeyLayout.Layer
    }

    // MARK: Test hooks. Test hosts inject an editor without enabling an IME.
    var testEditor: NepTypeDocumentEditing?
    var testLiteralField: Bool?
    var testAutoCapitalization: UITextAutocapitalizationType?
    var testAutocorrection: UITextAutocorrectionType?
    var testHasComposition: Bool { session.isComposing }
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
    /// Takes the place of the mailbox, and says whether the report was saved.
    var testSaveReport: (([String: String]) -> Bool)?
    /// Only with Full Access; nil otherwise.
    private var keyboardDays: KeyboardDays?
    func testChangePage(by offset: Int) { changeCandidatePage(by: offset) }
    func testMoveCursor(_ direction: Int) { moveCursor(direction) }
    func testReset() { forgetComposition(); stopCursor(); shift = .automatic; lastShiftTap = 0; lastSpaceTap = 0; updateKeyboard() }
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
        session.setLanguage(KeyboardViewController.savedLanguage)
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
    static let nepaliLayoutKey = "neptype.keyboard.nepaliLayout"
    static var savedNepaliLayout: NepaliKeyLayout {
        UserDefaults.standard.string(forKey: nepaliLayoutKey).flatMap(NepaliKeyLayout.init(rawValue:)) ?? .roman
    }
    private var nepaliLayout = KeyboardViewController.savedNepaliLayout
    private var directLayout: NepaliKeyLayout? {
        // Don't read session here: it waits for pending Roman conversions.
        guard nepaliLayout != .roman, convertedSession.language != .english, !literalField else { return nil }
        return nepaliLayout
    }
    private var directPage: DirectPage? {
        guard let layout = directLayout else { return nil }
        switch page {
        case .letters: return DirectPage(layout: layout, layer: uppercase ? .shifted : .letters)
        case .symbols: return DirectPage(layout: layout, layer: .symbols)
        case .directPunctuation: return DirectPage(layout: layout, layer: .supplemental)
        case .moreSymbols: return nil
        }
    }
    private var directRows: [DirectPage: [[NativeKeyButton]]] = [:]
    private var shownDirectPage: DirectPage?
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
    /// "।" and "." while the caret is right after one of them, the written one first.
    private var fullStopChoices: [String] = []
    /// English mode: the word right before the caret and words to replace it with.
    private var englishWord: EnglishWord?
    private var replacingWord = false
    /// A chevron tap made while a word was being replaced, run once the replacement ends (#223).
    private var toggleAfterReplacing = false
    /// Keys pressed while a finished word is being taken up, in order.
    private var heldKeys: [() -> Void]?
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
    /// Spellings chosen twice over the engine's first choice; they then come first.
    /// (Version 2: before, one tap was enough, so a single mistaken tap stuck.)
    private lazy var savedSpellings: [String: String] =
        UserDefaults.standard.dictionary(forKey: Self.spellingsKey) as? [String: String] ?? [:]
    /// Spellings chosen once, waiting for a second choice.
    private lazy var pendingSpellings: [String: String] =
        UserDefaults.standard.dictionary(forKey: Self.pendingSpellingsKey) as? [String: String] ?? [:]
    static let spellingsKey = "neptype.keyboard.spellings.v2"
    static let pendingSpellingsKey = "neptype.keyboard.spellings.pending"
    /// Nepali + EN or All Nepali, kept until the person picks the other one.
    static let nepaliModeKey = "neptype.keyboard.nepaliMode"
    static var savedNepaliMode: TypingLanguage {
        UserDefaults.standard.string(forKey: nepaliModeKey) == TypingLanguage.allNepali.rawValue ? .allNepali : .nepali
    }
    /// Whether the person last chose English. iOS reloads the keyboard often, so a new keyboard
    /// starts in the language last picked (issue #19). Literal fields never change it.
    static let englishKey = "neptype.keyboard.english"
    static var savedLanguage: TypingLanguage {
        UserDefaults.standard.bool(forKey: englishKey) ? .english : savedNepaliMode
    }
    /// Whether the enlarged letter shows above a pressed key. On until turned off (issue #88).
    static let keyPreviewKey = "neptype.keyboard.keyPreview"
    static var savedKeyPreview: Bool {
        (UserDefaults.standard.object(forKey: keyPreviewKey) as? Bool) ?? true
    }
    /// Whether 0–9 types ०–९ in All Nepali. Nil until the person flips the switch, which any mode can do.
    static let nepaliDigitsKey = "neptype.keyboard.nepaliDigits"
    static var savedNepaliDigits: Bool? { UserDefaults.standard.object(forKey: nepaliDigitsKey) as? Bool }
    /// The saved choice, or the engine's default for `language`.
    /// Only All Nepali types ०–९: Nepali + EN keeps 0–9 whatever the switch says.
    static func nepaliDigits(_ language: TypingLanguage) -> Bool {
        language == .allNepali && (savedNepaliDigits ?? InputSession.nepaliDigitsDefault(language))
    }
    /// Sets the language the person picked and keeps it for the next keyboard.
    private func chooseLanguage(_ language: TypingLanguage) {
        session.setLanguage(language)
        UserDefaults.standard.set(language == .english, forKey: Self.englishKey)
    }
    static func modeName(_ language: TypingLanguage) -> String {
        switch language { case .nepali: "Nepali + EN"; case .allNepali: "All Nepali"; case .english: "English" }
    }

    // MARK: Ownership of the marked word
    private var editingDocument = false
    private var lastOwnEdit: TimeInterval = -.infinity
    private var compositionDocumentID: UUID?
    private var compositionEditor: NepTypeDocumentEditing?
    /// Whether this host reports the marked word as text before the caret.
    private var contextShowsMark = false
    private lazy var proxyEditor: NepTypeDocumentEditing = ProxyEditor(self)
    private var editor: NepTypeDocumentEditing { testEditor ?? proxyEditor }

    // MARK: Views
    private var viewsReady = false
    private var preferredHeight: NSLayoutConstraint!
    private var barHeight: NSLayoutConstraint!
    private var compactKeyboard = false
    private let predictions = UIStackView()
    private var predictionButtons: [PredictionButton] = []
    /// Shown in the suggestion bar when it has no words: the typing mode, tap to switch.
    private let modeButton = UIButton(type: .custom)
    /// While the bar has words: the short mode name and ⇄ at its start, so the switch stays in reach.
    private let modeChip = UIButton(type: .custom)
    private lazy var modeChipWidth = modeChip.widthAnchor.constraint(equalToConstant: 64)
    /// The new mode's name over the keys for a moment after a switch. It takes no touches.
    private let modeNotice = UIButton(type: .custom)
    private var modeNoticeHide: DispatchWorkItem?
    /// Opens the keyboard's settings. Like the mode name, it gives its room to suggestions.
    private let settingsButton = NativeKeyButton(type: .custom)
    /// "Paste" at the start of the idle bar after something new was copied (#208).
    private let pasteButton = UIButton(type: .custom)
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
    /// The last word looked up and its emoji, so a redraw does not ask the engine again.
    private var emojiLookup: (word: String, emoji: String?)?
    private(set) var candidatePanel: CandidatePanel?
    private let spaceIndicator = UILabel()
    private let grid = KeyGridView()
    private var pages: [Page: [[NativeKeyButton]]] = [:]
    private var bottomRow: [NativeKeyButton] = []
    private var bottomRowHasGlobe: Bool?
    private lazy var directStopButton = key("।", label: "।", kind: .character, action: #selector(typeDirectStop(_:)))
    private var shownPage: Page?
    private var shownUppercase: Bool?
    private var numbersButton: NativeKeyButton!
    private weak var shiftButton: NativeKeyButton?
    private var deleteTimer: Timer?
    let keyTaps = KeyTaps()
    private var emojiButton: NativeKeyButton!
    private(set) var emojiPanel: EmojiPanel?
    private(set) var settingsPanel: SettingsPanel?
    private(set) var reportPanel: ReportPanel?

    override func viewDidLoad() {
        super.viewDidLoad()
        // Load dictionary metadata before the first key rather than during it.
        DispatchQueue.global(qos: .userInitiated).async { var warm = InputSession(); _ = warm.append("namaste") }
        // Build everything first. Asking UIKit for the host's traits or sizing
        // can lay out this view or deliver a host change before this returns.
        preferredHeight = view.heightAnchor.constraint(equalToConstant: 253)
        preferredHeight.priority = .init(999)
        buildBar()
        buildGrid()
        viewsReady = true
        // All but clear, so iOS's own rounded keyboard panel shows behind the keys. Not fully clear:
        // iOS sends a keyboard no touches where nothing is drawn, so only the lines of the gear and ✕ would respond.
        view.backgroundColor = UIColor(white: 0, alpha: 0.01)
        preferredHeight.isActive = true
        inputView?.allowsSelfSizing = true
        refreshAppearance()
        updateKeyboard()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        refreshKeyTaps()
        appliedHostAppearance = nil
        refreshAppearance()
        refreshPasteOffer()
        updateKeyboard()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        watchWindowAppearance()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        guard viewsReady else { return }
        let compact = UIDevice.current.userInterfaceIdiom == .phone && view.bounds.width > 600
        if compactKeyboard != compact {
            compactKeyboard = compact
            preferredHeight.constant = compact ? 218 : 253
            barHeight.constant = compact ? 36 : 40
            grid.rowSpacing = compact ? 6 : 11
            grid.topInset = compact ? 6 : 8
            grid.bottomInset = compact ? 6 : 0
        }
        if bottomRowHasGlobe != needsInputModeSwitchKey { updateKeyboard() }
    }

    override func viewWillDisappear(_ animated: Bool) {
        pasteExpiry?.cancel()
        hideAllSuggestions()
        stopDeleting()
        hideEmoji()
        hideSettings()
        hideReport()
        grid.cancelTouches()
        stopCursor()
        releaseComposition()
        super.viewWillDisappear(animated)
    }

    func refreshKeyTaps() {
        keyTaps.refresh(fullAccess: testFullAccess ?? hasFullAccess, settings: testKeyTapSettings ?? KeyTapSettings())
        keyboardDays = testFullAccess ?? hasFullAccess ? testKeyboardDays ?? KeyboardDays() : nil
    }
    /// For buttons outside the key grid, which reports its own presses.
    @objc private func tapFeedback() { keyTaps.tap() }

    /// The host's appearance is read when the keyboard opens and pins this
    /// controller's style, so a later system light/dark switch never reaches
    /// it. The window is not pinned: follow its style when that changes.
    private weak var watchedWindow: UIWindow?
    private func watchWindowAppearance() {
        guard let window = view.window, window !== watchedWindow else { return }
        watchedWindow = window
        window.registerForTraitChanges([UITraitUserInterfaceStyle.self]) { [weak self] (window: UIWindow, _: UITraitCollection) in
            guard let self, window === self.watchedWindow else { return }
            let style = window.traitCollection.userInterfaceStyle
            if self.overrideUserInterfaceStyle != style { self.overrideUserInterfaceStyle = style }
        }
    }

    /// The host's value can stay stale after a system switch, so it is applied
    /// only when it changes, not on every host callback.
    private var appliedHostAppearance: UIKeyboardAppearance?
    private func refreshAppearance() {
        let appearance = textDocumentProxy.keyboardAppearance
        guard appearance != appliedHostAppearance else { return }
        appliedHostAppearance = appearance
        let style: UIUserInterfaceStyle
        switch appearance {
        case .dark: style = .dark
        case .light: style = .light
        default: style = .unspecified
        }
        if overrideUserInterfaceStyle != style { overrideUserInterfaceStyle = style }
    }

    /// Sensitive or structured host fields use literal input. Host traits can
    /// be absent or misdeclared, so this is a guard, not a security guarantee.
    /// The word typed so far, for settling taps between two letter keys. Nil off the letter page
    /// and in literal fields, where taps go to the nearest key.
    private var letterContext: Substring? {
        guard shownPage == .letters, directLayout == nil, !literalField else { return nil }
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
        guard directLayout == nil, !isComposing, let context = editor.contextBefore else { return false }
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
        modeButton.accessibilityHint = "Steps through Nepali + EN, All Nepali and English."
        modeButton.accessibilityIdentifier = "typing-mode"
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
        bar.addArrangedSubview(settingsButton)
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
        pasteButton.isHidden = true
        bar.addSubview(pasteButton)

        view.addSubview(bar)
        barHeight = bar.heightAnchor.constraint(equalToConstant: 40)
        NSLayoutConstraint.activate([
            bar.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 6.5),
            bar.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -6.5),
            bar.topAnchor.constraint(equalTo: view.topAnchor),
            barHeight,
            modeButton.centerXAnchor.constraint(equalTo: bar.centerXAnchor),
            modeButton.topAnchor.constraint(equalTo: bar.topAnchor),
            modeButton.bottomAnchor.constraint(equalTo: bar.bottomAnchor),
            // At the start of the bar, never over the centred mode name.
            pasteButton.leadingAnchor.constraint(equalTo: bar.leadingAnchor),
            pasteButton.topAnchor.constraint(equalTo: bar.topAnchor),
            pasteButton.bottomAnchor.constraint(equalTo: bar.bottomAnchor),
            pasteButton.trailingAnchor.constraint(lessThanOrEqualTo: modeButton.leadingAnchor, constant: -4)
        ])
        grid.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(grid)
        NSLayoutConstraint.activate([
            grid.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            grid.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            grid.topAnchor.constraint(equalTo: bar.bottomAnchor),
            grid.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])

        modeNotice.titleLabel?.font = .systemFont(ofSize: 17, weight: .medium)
        modeNotice.setTitleColor(KeyboardColors.text, for: .normal)
        modeNotice.backgroundColor = KeyboardColors.popup
        modeNotice.contentEdgeInsets = UIEdgeInsets(top: 0, left: 20, bottom: 0, right: 20)
        modeNotice.layer.cornerRadius = 22
        modeNotice.layer.masksToBounds = true
        modeNotice.isUserInteractionEnabled = false
        modeNotice.isAccessibilityElement = false
        modeNotice.accessibilityIdentifier = "mode-notice"
        modeNotice.alpha = 0
        modeNotice.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(modeNotice)
        NSLayoutConstraint.activate([
            modeNotice.centerXAnchor.constraint(equalTo: grid.centerXAnchor),
            modeNotice.centerYAnchor.constraint(equalTo: grid.centerYAnchor, constant: -20),
            modeNotice.heightAnchor.constraint(equalToConstant: 44),
            modeNotice.widthAnchor.constraint(greaterThanOrEqualToConstant: 120)
        ])
    }

    /// Names the new mode over the keys for a second: the letter keys look the same in every mode.
    private func showModeNotice(_ name: String) {
        modeNotice.setTitle(name, for: .normal)
        modeNoticeHide?.cancel()
        view.bringSubviewToFront(modeNotice)
        modeNotice.alpha = 1
        let hide = DispatchWorkItem { [weak self] in
            UIView.animate(withDuration: 0.2) { self?.modeNotice.alpha = 0 }
        }
        modeNoticeHide = hide
        DispatchQueue.main.asyncAfter(deadline: .now() + 1, execute: hide)
    }

    private func buildGrid() {
        grid.popupContainer = view
        grid.showsPreview = Self.savedKeyPreview
        grid.onPress = { [weak self] in
            guard let self else { return }
            self.keyTaps.tap()
            if self.cursorEnding { self.stopCursor() } // a new key acts where the caret is now
        }
        grid.onDeleteDown = { [weak self] in self?.startDeleting() }
        grid.onDeleteUp = { [weak self] in self?.stopDeleting() }
        grid.onCursorStart = { [weak self] in
            guard let self else { return }
            // The caret cannot leave a marked word, so finish it first.
            self.commitAccepted(keepContext: false)
            self.updateKeyboard()
        }
        grid.onCursorMove = { [weak self] in self?.queueCursor(letters: $0, lines: $1) }
        grid.onCursorEnd = { [weak self] in self?.endCursor() }
        grid.letterContext = { [weak self] in self?.letterContext }
        grid.onDirectAlternate = { [weak self] key, value in self?.typeDirectAlternate(value, from: key) }
        pages = [
            .letters: buildRows(.letters, ["qwertyuiop", "asdfghjkl", "zxcvbnm"]),
            .symbols: buildRows(.symbols, ["1234567890", "-/:;()$&@\"", ".,?!'"]),
            .moreSymbols: buildRows(.moreSymbols, ["[]{}#%^*+=", "_\\|~<>€£¥", ".,?!'"])
        ]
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
                let label = character == "\u{200D}" ? "Zero-width joiner" : character == "\u{200C}" ? "Zero-width non-joiner" : title
                let button = key(title, label: label, kind: .character, action: #selector(typeKey(_:)))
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
                leading = key("123", label: "Basic symbols", kind: .immediate, action: #selector(showBasicSymbols(_:)))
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

    private func buildBottomRow(globe needsGlobe: Bool) {
        bottomRowHasGlobe = needsGlobe
        var row: [NativeKeyButton] = [numbersButton]
        if needsGlobe {
            let globe = key("", label: "Next keyboard", kind: .system, action: nil)
            globe.setImage(UIImage(systemName: "globe"), for: .normal)
            globe.setPreferredSymbolConfiguration(.init(pointSize: 22), forImageIn: .normal)
            globe.addTarget(self, action: #selector(tapFeedback), for: .touchDown)
            globe.addTarget(self, action: #selector(handleInputModeList(from:with:)), for: .allTouchEvents)
            row.append(globe)
        }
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
            hideEmoji(); hideSettings(); hideReport()
        }
        if emojiButton.isEnabled == literal { emojiButton.isEnabled = !literal }
        // While letters are being converted the bar waits; `showConversion` brings it up to date.
        if pendingLetters.isEmpty || literal { updateBar(literal: literal) }
        if page == .symbols, directPage == nil {
            let digits = Array(activeDigitKeys())
            // The row reads 1 2 … 9 0, as on the system keyboard.
            for (index, button) in digitButtons.enumerated() {
                let digit = String(digits[Self.digit(atKey: index)])
                guard button.currentTitle != digit else { continue }
                button.setTitle(digit, for: .normal)
                button.accessibilityLabel = digit
            }
        }
        updatePage()
        updateCase()
        let language = convertedSession.language // a letter never changes it
        let indicator = literal || language == .english ? "EN" : (directLayout != nil || language == .allNepali) ? "ने" : "ने+EN"
        if spaceIndicator.text != indicator { spaceIndicator.text = indicator }
        if modeChip.currentTitle != indicator {
            modeChip.setTitle(indicator, for: .normal)
            // A fixed width that fits the name, ⇄ and the margins, so the stack never shortens the name.
            let text = (indicator as NSString).size(withAttributes: [.font: modeChip.titleLabel?.font ?? .systemFont(ofSize: 15)]).width
            modeChipWidth.constant = ceil(text) + 10 + 4 + 14 + 16
        }
        let chipValue = literal ? "English" : Self.modeName(language)
        if modeChip.accessibilityValue != chipValue { modeChip.accessibilityValue = chipValue }
    }

    private func updateBar(literal: Bool) {
        let hideSuggestions = literal || directLayout != nil
        updateCaretWord(literal: hideSuggestions)
        updateFullStopChoices(literal: hideSuggestions)
        updateEnglishWord(literal: hideSuggestions)
        let undo = tappedAtCaret(literal: hideSuggestions)
        let english = englishPage()
        var values = hideSuggestions ? [] : session.isComposing ? displayedCandidates() : fullStopChoices.isEmpty ? caretPage() : fullStopChoices
        if values.isEmpty { values = english }
        if values.isEmpty, let undo { values = [undo.value, undo.typed] }
        let shownEnglish = english.isEmpty ? nil : englishWord?.word
        let accepted = session.isComposing ? acceptedText : fullStopChoices.first ?? caretWord?.text ?? shownEnglish ?? undo?.value ?? ""
        let original = session.isComposing ? session.roman : shownEnglish ?? undo?.typed ?? caretRoman
        // The highlighted word sits in the middle on every bar, as while typing (#188).
        values = Completions.centered(values, selected: accepted)
        let parts = completionParts
        for (index, button) in predictionButtons.enumerated() {
            guard let valueIndex = Completions.valueIndex(at: index, count: values.count) else {
                button.show(nil, selected: false, original: false)
                continue
            }
            let value = values[valueIndex]
            button.show(value, selected: value == accepted, original: value == original, typed: parts[value])
        }
        let idle = values.isEmpty
        suggestedEmoji = literal || idle || !session.isComposing ? nil : self.emoji(for: acceptedText)
        let emoji = suggestedEmoji
        let inCell = predictionButtons[2].isHidden
        for (button, value) in [(emojiSuggestion, inCell ? nil : emoji), (cellEmoji, inCell ? emoji : nil)] where button.value != value {
            button.show(value, selected: false, original: false)
            button.titleLabel?.font = .systemFont(ofSize: 22)
            button.accessibilityLabel = value.map { "Replace with emoji \($0)" }
            button.accessibilityHint = "Writes this emoji in place of the word."
        }
        if modeButton.isHidden == idle { modeButton.isHidden = !idle }
        // Typing over the offer sets that copy aside: it does not come back after the word.
        if !pasteButton.isHidden, session.isComposing { setPasteAside() }
        let pasteHidden = !(idle && !literal && pasteReady)
        if pasteButton.isHidden != pasteHidden { pasteButton.isHidden = pasteHidden }
        let chipHidden = idle || literal
        if modeChip.isHidden != chipHidden { modeChip.isHidden = chipHidden }
        if modeChip.isEnabled == literal { modeChip.isEnabled = !literal }
        for (index, line) in dividers.enumerated() {
            let needed = !idle && !predictionButtons[index].isHidden && !predictionButtons[index + 1].isHidden
            if line.isHidden != !needed { line.isHidden = !needed }
        }
        // Password, email, link and number fields always type plain letters.
        if settingsButton.isHidden != (literal || !idle) { settingsButton.isHidden = literal || !idle }
        updateAllSuggestions(literal: literal)
        let mode = literal ? "English" : directLayout?.title ?? Self.modeName(session.language)
        modeButton.accessibilityHint = directLayout == nil && nepaliLayout == .roman
            ? "Steps through Nepali + EN, All Nepali and English."
            : "Switches between the chosen Nepali layout and English."
        if modeButton.currentTitle != mode {
            modeButton.setTitle(mode, for: .normal)
            modeButton.accessibilityValue = mode
        }
        if modeButton.isEnabled == literal || modeButton.currentImage == nil {
            modeButton.isEnabled = !literal
            modeButton.setImage(literal ? UIImage() : UIImage(systemName: "arrow.left.arrow.right"), for: .normal)
        }
    }

    private func updatePage() {
        if bottomRowHasGlobe != needsInputModeSwitchKey {
            buildBottomRow(globe: needsInputModeSwitchKey)
            shownPage = nil
        }
        let direct = directPage
        if page == .moreSymbols, let moreKey = pages[.moreSymbols]?[2].first {
            let title = directLayout == nil ? "123" : ".,?"
            if moreKey.currentTitle != title {
                moreKey.setTitle(title, for: .normal)
                moreKey.accessibilityLabel = directLayout == nil ? "Basic symbols" : "Punctuation"
            }
        }
        let letters = page == .letters
        let numbersTitle = directLayout == nil
            ? (letters ? "123" : "ABC") : (letters ? "?१२३" : "कखग")
        if numbersButton.currentTitle != numbersTitle {
            numbersButton.setTitle(numbersTitle, for: .normal)
            numbersButton.accessibilityLabel = letters ? "Numbers and symbols" : "Letters"
        }
        guard shownPage != page || shownDirectPage != direct, let rows = keyRows(for: direct) else { return }
        shownPage = page
        shownDirectPage = direct
        let hasDirectStop = directLayout != nil
        var bottom = bottomRow
        if hasDirectStop {
            let stop = letters ? "।" : "."
            directStopButton.setTitle(stop, for: .normal)
            directStopButton.accessibilityLabel = stop
            bottom.insert(directStopButton, at: bottom.count - 1)
        }
        grid.show(rows: rows, bottom: bottom, directColumns: letters && direct != nil ? 11 : 10,
                  resolvesReplacedKeys: direct != nil, hasDirectStop: hasDirectStop)
    }

    private func keyRows(for direct: DirectPage?) -> [[NativeKeyButton]]? {
        guard let direct else { return pages[page] }
        if let cached = directRows[direct] { return cached }
        let rows = buildRows(page, direct.layout.rows(for: direct.layer), direct: true)
        for (row, buttons) in rows.enumerated() {
            let letters = buttons.filter { $0.directText != nil }
            for (column, button) in letters.enumerated() {
                let values = direct.layout.alternates(for: direct.layer, row: row, column: column)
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
            shiftKey?.accessibilityValue = shift == .locked ? (directLayout == nil ? "Caps lock" : "Alternate letters locked") : (upper ? "On" : "Off")
        }
        guard directLayout == nil, shownUppercase != upper else { return }
        shownUppercase = upper
        for button in (pages[.letters] ?? []).joined() where button.kind == .character {
            guard let title = button.currentTitle else { continue }
            let value = upper ? title.uppercased() : title.lowercased()
            button.setTitle(value, for: .normal)
            button.titleLabel?.font = .systemFont(ofSize: Self.letterSize(uppercase: upper))
            button.titleLift = Self.letterLift(uppercase: upper)
            button.accessibilityLabel = value
        }
    }

    // MARK: - Settings (the gear in the bar)

    /// Opens over the keys, so the app and its text field stay as they are.
    @objc private func showSettings(_ sender: UIButton) {
        guard settingsPanel == nil, !literalField, !session.isComposing, !replacingWord else { return }
        hideAllSuggestions()
        grid.cancelTouches()
        let panel = SettingsPanel(barHeight: barHeight.constant, language: session.language, haptics: haptics, keyPreview: grid.showsPreview,
                                  nepaliDigits: Self.nepaliDigits(.allNepali), nepaliLayout: nepaliLayout)
        panel.onPress = { [weak self] in self?.keyTaps.tap() }
        // Back to the keys right away, so the new mode is what the person sees next.
        panel.onLanguage = { [weak self] in self?.setLanguage($0); self?.hideSettings() }
        panel.onNepaliLayout = { [weak self] in self?.setNepaliLayout($0) }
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
        panel.onNepaliDigits = { on in UserDefaults.standard.set(on, forKey: Self.nepaliDigitsKey) }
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
        UIAccessibility.post(notification: .screenChanged, argument: panel)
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
        grid.isHidden = hidden
        predictions.superview?.isHidden = hidden
    }
    private func insertEmoji(_ emoji: String) {
        guard !replacingWord else { return }
        guard !literalField else { hideEmoji(); return }
        automaticSpace = false
        lastSpaceTap = 0
        commitAccepted(adding: emoji, keepContext: false)
        updateKeyboard()
    }

    override func didReceiveMemoryWarning() {
        super.didReceiveMemoryWarning()
        hideEmoji()
    }

    // MARK: - Suggestions

    /// What Space, Return and the highlighted suggestion insert.
    private var acceptedText: String { selectedCandidate() }

    private func selectedCandidate() -> String {
        finishConversion()
        if candidatePage == 0 { return orderedCandidates.first ?? session.roman }
        let page = Completions.page(session.roman, spellings: alternatives, completions: completions, page: candidatePage)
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
        var values = Array(session.candidates.prefix(30))
        // A Nepali word taken up again keeps its own spelling first.
        if !session.continuesNepali, session.composingText == session.roman, let saved = savedSpellings[session.roman.lowercased()], let index = session.candidates.firstIndex(of: saved) {
            values.removeAll { $0 == saved }
            values.insert(session.candidates[index], at: 0)
        }
        orderedCandidates = values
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

    /// The emoji `word`, the word Space would write, names: the chosen Nepali spelling, or the
    /// English word Nepali + EN keeps. Never in password, email and link fields. Every emoji in
    /// the list is one iOS 17 draws.
    private func emoji(for word: String) -> String? {
        guard !literalField, session.language != .english else { return nil }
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
        guard !replacingWord else { return }
        hideAllSuggestions()
        confirmOwnership()
        guard !literalField, session.isComposing, value == suggestedEmoji else { updateKeyboard(); return }
        let before = session
        let document = compositionDocumentID
        let space = textFollowsWord ? "" : " "
        _ = session.cancel()
        endComposition()
        edit { editor.insertText(value + space) }
        tapped = (TappedCompletion(value: value, typed: before.roman), before, document, false)
        automaticSpace = !space.isEmpty
        lastSpaceTap = 0
        shift = shift == .locked ? .locked : .automatic
        updateKeyboard()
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

    /// The typed word, the spellings and the best completion; `updateBar` puts the selected one in the middle.
    private func displayedCandidates() -> [String] {
        Completions.page(session.roman, spellings: alternatives, completions: completions, page: candidatePage)
    }

    private func changeCandidatePage(by offset: Int) {
        if !session.isComposing, caretWord != nil, !literalField {
            let pages = max(1, (caretOthers.count + 1) / 2)
            candidatePage = (candidatePage + offset + pages) % pages
            pagedChoice = nil
            updateKeyboard()
            return
        }
        guard session.isComposing, !literalField else { return }
        let count = Completions.pageCount(spellings: alternatives.count, completions: completions.count)
        candidatePage = (candidatePage + offset + count) % count
        let page = Completions.page(session.roman, spellings: alternatives, completions: completions, page: candidatePage)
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

    private func choose(_ value: String) {
        guard directLayout == nil else { return }
        guard !replacingWord else { return }
        hideAllSuggestions()
        if !session.isComposing, fullStopChoices.contains(value) { replaceFullStop(with: value); return }
        if !session.isComposing, let english = englishWord, value == english.word || english.suggestions.contains(value) {
            chooseEnglish(english, value)
            return
        }
        if !session.isComposing, value == tapped?.word.typed { restoreTypedLetters(); return }
        if !session.isComposing { replaceCaretWord(with: value); return }
        confirmOwnership()
        if session.isComposing, completions.contains(value) { complete(value); return }
        guard !literalField, session.isComposing, ([session.roman] + alternatives).contains(value) else { updateKeyboard(); return }
        if let joined = joinedWord, joined.value == value { joinWords(joined.after, as: value); return }
        if value != session.roman, value != session.composingText, !session.continuesNepali { remember(session.roman, value: value) }
        let space = textFollowsWord ? "" : " "
        commit(value, adding: space, keepContext: true)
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
        guard !replacingWord else { return nil }
        let there = last.word.written(before: editor.contextBefore, after: editor.contextAfter) != nil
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
        let written = last.word.written(before: editor.contextBefore, after: editor.contextAfter) ?? last.word.value + " "
        automaticSpace = false
        heldKeys = []
        removeText(before: written, after: "", settleFirst: withinOwnEditGrace) { [weak self] removed in
            guard let self else { return }
            let held = self.heldKeys ?? []
            self.heldKeys = nil
            if removed, last.session.roman.isEmpty {
                // English mode writes letters straight into the text: they go back the same way.
                self.edit { self.editor.insertText(last.word.typed) }
            } else if removed {
                self.session = last.session
                self.compositionDocumentID = self.editor.documentIdentifier
                self.compositionEditor = self.editor
                self.refreshCandidates()
                self.refreshMarked()
            }
            self.updateKeyboard()
            held.forEach { $0() }
        }
    }

    // MARK: - English words

    /// In English mode letters go straight into the text, so suggestions are for the word that
    /// ends at the caret. Nothing is changed until a suggestion is tapped.
    private func updateEnglishWord(literal: Bool) {
        guard !literal, !session.isComposing, !replacingWord, session.language == .english, !editor.hasSelection,
              (testAutocorrection ?? textDocumentProxy.autocorrectionType) != .no else {
            englishWord = nil
            return
        }
        englishWord = Transliterator().englishSuggestions(before: String((editor.contextBefore ?? "").suffix(48)),
                                                          after: String((editor.contextAfter ?? "").prefix(1)))
    }

    /// The typed word and the two best suggestions; nothing when there are none. `updateBar` puts the typed word in the middle.
    private func englishPage() -> [String] {
        guard let englishWord, !englishWord.suggestions.isEmpty else { return [] }
        return [englishWord.word] + englishWord.suggestions.prefix(2)
    }

    /// A tap on a suggestion replaces the typed word with it and a space; a tap on the typed
    /// word keeps it and adds the space. The typed word stays one tap away afterwards.
    private func chooseEnglish(_ english: EnglishWord, _ value: String) {
        let after = editor.contextAfter ?? ""
        guard !literalField, (editor.contextBefore ?? "").hasSuffix(english.word),
              after.first.map({ $0.isLetter || $0.isNumber }) != true else { updateKeyboard(); return }
        let space = after.first?.isWhitespace == true ? "" : " "
        let finish = { [weak self] in
            guard let self else { return }
            self.englishWord = nil
            self.automaticSpace = !space.isEmpty
            self.lastSpaceTap = 0
            self.shift = self.shift == .locked ? .locked : .automatic
            self.updateKeyboard()
        }
        tapped = nil
        guard value != english.word else {
            edit { editor.insertText(space) }
            finish()
            return
        }
        let document = editor.documentIdentifier
        let before = session
        removeText(before: english.word, after: "") { [weak self] removed in
            guard let self else { return }
            if removed {
                self.edit { self.editor.insertText(value + space) }
                self.tapped = (TappedCompletion(value: value, typed: english.word), before, document, false)
            }
            finish()
        }
    }

    // MARK: - All suggestions

    /// Everything the bar could show for the word being typed or the word at the caret.
    private func allSuggestions(literal: Bool) -> (values: [String], selected: String, original: String)? {
        guard !literal, directLayout == nil else { return nil }
        if session.isComposing { return ([session.roman] + alternatives + completions, acceptedText, session.roman) }
        if let englishWord, !englishWord.suggestions.isEmpty { return ([englishWord.word] + englishWord.suggestions, englishWord.word, englishWord.word) }
        guard let caretWord else { return nil }
        let others = caretOthers
        return others.isEmpty ? nil : ([caretWord.text] + others, caretWord.text, tapped?.word.typed ?? caretRoman)
    }

    /// The word to report: how it was typed, and what it became. A finished word typed before
    /// this keyboard opened has no known Roman, so it cannot be reported from here.
    private func wordToReport(literal: Bool) -> (typed: String, gave: String, choices: [String])? {
        guard session.language != .english, let all = allSuggestions(literal: literal), all.values.count > 1 else { return nil }
        let typed = session.isComposing ? session.roman : caretRoman
        guard !typed.isEmpty, typed.count <= 64, all.selected.count <= 64 else { return nil }
        // Whole words offered for unfinished letters are guesses, not spellings of it.
        let others = session.isComposing ? alternatives : all.values
        return (typed, all.selected, Array(others.filter { $0 != typed && $0 != all.selected && $0.count <= 64 }.prefix(5)))
    }

    /// The chevron appears when the bar cannot show every suggestion, and for every Nepali
    /// word that can be reported: "Wrong word?" is at the end of the list.
    private func updateAllSuggestions(literal: Bool) {
        let all = allSuggestions(literal: literal)
        let count = all?.values.count ?? 0
        if let panel = candidatePanel {
            guard let all, count > 1 else { hideAllSuggestions(); return }
            panel.show(all.values, selected: all.selected, original: all.original, completions: completionParts, reports: wordToReport(literal: literal) != nil)
        }
        let hidden = candidatePanel == nil && count <= predictionButtons.count && wordToReport(literal: literal) == nil
        if moreButton.isHidden != hidden { moreButton.isHidden = hidden }
        moreButton.accessibilityLabel = candidatePanel == nil ? "Show all \(count) suggestions" : "Hide all suggestions"
    }

    @objc private func toggleAllSuggestions(_ sender: UIButton) {
        if candidatePanel != nil { hideAllSuggestions(); updateKeyboard(); return }
        // The chevron stays on screen while a chosen word is written: keep the tap for then
        // instead of dropping it. A second tap before then takes it back.
        if replacingWord { toggleAfterReplacing.toggle(); return }
        guard let all = allSuggestions(literal: literalField) else { return }
        grid.cancelTouches()
        let panel = CandidatePanel(frame: grid.frame)
        panel.onChoose = { [weak self] in self?.keyTaps.tap(); self?.choose($0) }
        panel.onReport = { [weak self] in self?.keyTaps.tap(); self?.showReport() }
        panel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(panel)
        NSLayoutConstraint.activate([
            panel.leadingAnchor.constraint(equalTo: grid.leadingAnchor),
            panel.trailingAnchor.constraint(equalTo: grid.trailingAnchor),
            panel.topAnchor.constraint(equalTo: grid.topAnchor),
            panel.bottomAnchor.constraint(equalTo: grid.bottomAnchor)
        ])
        panel.show(all.values, selected: all.selected, original: all.original, completions: completionParts, reports: wordToReport(literal: literalField) != nil)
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
        grid.isHidden = emojiPanel != nil || reportPanel != nil
        moreButton.setImage(UIImage(systemName: "chevron.down"), for: .normal)
    }

    // MARK: - Wrong word?

    /// Opens over the keys. The word and the text stay as they are.
    private func showReport() {
        guard reportPanel == nil, let word = wordToReport(literal: literalField) else { return }
        hideAllSuggestions()
        grid.cancelTouches()
        let mode = session.language == .allNepali ? "all" : "mixed"
        let panel = ReportPanel(barHeight: barHeight.constant, typed: word.typed, gave: word.gave, choices: word.choices)
        panel.onPress = { [weak self] in self?.keyTaps.tap() }
        panel.onClose = { [weak self] in self?.hideReport() }
        panel.onSend = { [weak self] expected, noneOfThese in
            // The suggestions go too, so the app can show the same choices; they are never sent.
            var report = ["kind": "word", "platform": "ios", "mode": mode, "typed": word.typed, "gave": word.gave, "choices": word.choices.joined(separator: "\n"),
                          "version": Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""]
            if let expected { report["expected"] = expected }
            if noneOfThese { report["comment"] = "None of the suggestions" }
            return self?.testSaveReport?(report) ?? ReportMailbox().add(report)
        }
        panel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(panel)
        NSLayoutConstraint.activate([
            panel.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            panel.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            panel.topAnchor.constraint(equalTo: view.topAnchor),
            panel.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        reportPanel = panel
        setKeysHidden(true)
        UIAccessibility.post(notification: .screenChanged, argument: panel)
    }
    private func hideReport() {
        guard let panel = reportPanel else { return }
        panel.removeFromSuperview()
        reportPanel = nil
        setKeysHidden(false)
        updateKeyboard()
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
        releaseComposition()
        removeText(before: before, after: after, settleFirst: true) { [weak self] removed in
            guard let self else { return }
            if removed { self.insertReplacement(value, roman: roman) }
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
            edit { editor.insertText(value) }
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
            } else if !self.literalField {
                self.type(value, asNewWord: true)
            }
            self.updateKeyboard()
            held.forEach { $0() }
        }
        return true
    }
    /// True when the key waits for a word that is being taken up, or is dropped because a
    /// suggestion is replacing one.
    private func holdsKey(_ action: @escaping () -> Void) -> Bool {
        guard replacingWord else { return false }
        heldKeys?.append(action)
        return true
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
        func finish(_ removed: Bool) {
            replacingWord = false
            completion(removed)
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
        edit { editor.deleteBackward() }
        edit { editor.insertText(mark) }
        automaticSpace = false
        lastSpaceTap = 0
        updateKeyboard()
    }

    private func remember(_ roman: String, value: String) {
        guard roman.range(of: "^[A-Za-z]{1,64}$", options: .regularExpression) != nil,
              let first = session.candidates.first else { return }
        let key = roman.lowercased()
        if value == first {
            let saved = savedSpellings.removeValue(forKey: key), pending = pendingSpellings.removeValue(forKey: key)
            guard saved != nil || pending != nil else { return }
        } else if savedSpellings[key] == value {
            pendingSpellings.removeValue(forKey: key)
        } else if pendingSpellings[key] == value {
            // Chosen a second time: now it comes first.
            pendingSpellings.removeValue(forKey: key)
            if savedSpellings.count >= 256, savedSpellings[key] == nil, let oldest = savedSpellings.keys.min() { savedSpellings.removeValue(forKey: oldest) }
            savedSpellings[key] = value
        } else {
            if pendingSpellings.count >= 256, let oldest = pendingSpellings.keys.min() { pendingSpellings.removeValue(forKey: oldest) }
            pendingSpellings[key] = value
        }
        UserDefaults.standard.set(savedSpellings, forKey: Self.spellingsKey)
        UserDefaults.standard.set(pendingSpellings, forKey: Self.pendingSpellingsKey)
    }

    // MARK: - Editing the host

    private func edit(_ operation: () -> Void) {
        let previous = editingDocument
        editingDocument = true
        operation()
        editingDocument = previous
        lastOwnEdit = ProcessInfo.processInfo.systemUptime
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

    /// Replaces the marked word and ends the composition. The boundary goes in
    /// with the word: UIKit's proxy can place a separate insertion before it.
    private func commit(_ value: String, adding boundary: String, keepContext: Bool) {
        guard session.isComposing else { return }
        if value != session.roman, value != session.composingText, typedRoman.count < 400 { typedRoman[value.trimmingCharacters(in: .punctuationCharacters)] = session.roman.trimmingCharacters(in: .punctuationCharacters) }
        if session.select(value) { _ = session.commit(keepContext: keepContext, keepLiteralState: keepContext) }
        else { _ = session.cancel() }
        endComposition()
        edit { editor.insertText(value + boundary) }
    }

    private func commitAccepted(adding boundary: String = "", keepContext: Bool) {
        confirmOwnership()
        // A word typed elsewhere must never be written into a protected field.
        if literalField { forgetComposition() }
        if session.isComposing { commit(acceptedText, adding: boundary, keepContext: keepContext) }
        else if !boundary.isEmpty { edit { editor.insertText(boundary) } }
    }

    private func endComposition() {
        compositionDocumentID = nil
        compositionEditor = nil
        contextShowsMark = false
        textFollowsWord = false
        refreshCandidates()
    }

    /// Stop tracking the word without writing anything to the host.
    private func forgetComposition() {
        pendingLetters = ""
        dropConversion()
        session.reset()
        automaticSpace = false
        endComposition()
    }

    /// Leave the Roman word where it is and stop tracking it. `unmarkText`
    /// writes no characters, so it is safe even if another field is active.
    private func releaseComposition() {
        guard isComposing else { return }
        forgetComposition()
        edit { editor.unmarkText() }
    }

    private var withinOwnEditGrace: Bool {
        ProcessInfo.processInfo.systemUptime - lastOwnEdit < (testOwnEditGrace ?? 0.4)
    }

    /// Called before every edit: is the word still the one we marked?
    private func confirmOwnership() {
        guard isComposing else { return }
        guard compositionEditor === editor, let expected = compositionDocumentID, expected == editor.documentIdentifier else {
            forgetComposition()
            return
        }
        if contextShowsMark, !withinOwnEditGrace, !hostShowsWord { releaseComposition() }
    }

    /// Hosts also send these callbacks for our own edits, sometimes late. Only
    /// a change that moved away from our word ends it; typing always continues.
    private func hostDidChange() {
        guard !replacingWord else { return }
        refreshAppearance()
        if isComposing {
            let sameField = compositionEditor === editor && compositionDocumentID == editor.documentIdentifier
            let showsWord = hostShowsWord
            if !sameField || literalField { forgetComposition() }
            else if !showsWord, !withinOwnEditGrace { releaseComposition() }
        } else if !withinOwnEditGrace {
            if !session.context.isEmpty { session.reset() }
            automaticSpace = false
        }
        // Text copied while the keyboard is open shows at the next caret move.
        if !isComposing { refreshPasteOffer() }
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
        setPasteAside()
        updateKeyboard()
        let board = clipboard
        let document = editor.documentIdentifier
        let targetEditor = editor
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let text = board.string
            DispatchQueue.main.async {
                guard let self, let text, !text.isEmpty, self.editor === targetEditor,
                      self.editor.documentIdentifier == document, !self.literalField, !self.session.isComposing else { return }
                self.edit { self.editor.insertText(text) }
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
        guard directLayout != nil, sender.superview === grid, let value = sender.currentTitle else { return }
        type(value)
    }

    @objc private func typeKey(_ sender: NativeKeyButton) {
        if sender.directText != nil {
            guard directPage != nil, shownDirectPage == directPage, sender.superview === grid else { return }
        } else if directPage != nil {
            return
        }
        // Digit keys type their 0–9 even while they show ०–९; the engine localizes it.
        if let index = digitButtons.firstIndex(where: { $0 === sender }).map({ Self.digit(atKey: $0 - digitButtons.startIndex) }) {
            type(String(index), digitIndex: index)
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

    /// The digit keys on the symbols page, in their order on screen: 1 2 … 9 0.
    private var digitButtons: ArraySlice<NativeKeyButton> {
        guard page == .symbols, directPage == nil else { return [] }
        return pages[.symbols]?.first?.prefix(10) ?? []
    }
    /// The digit the key at `position` in that row types.
    static func digit(atKey position: Int) -> Int { (position + 1) % 10 }
    /// What the digit keys type here: 0–9 in literal fields, English or with the setting off.
    private func activeDigitKeys() -> String {
        guard !literalField, Self.nepaliDigits(session.language) else { return "0123456789" }
        let before = String((editor.contextBefore ?? "").suffix(129))
        return session.digitKeys(before: before, clippedBefore: before.count >= 129, enabled: Self.savedNepaliDigits)
    }
    private func type(_ title: String, asNewWord: Bool = false, digitIndex: Int? = nil) {
        if holdsKey({ [weak self] in self?.type(title, asNewWord: asNewWord, digitIndex: digitIndex) }) { return }
        keyboardDays?.note()
        if directLayout != nil {
            typeDirect(title)
            return
        }
        confirmOwnership()
        var value = title
        let localizeDigit = digitIndex.map { Array(activeDigitKeys())[$0] != Character(value) } ?? false
        if automaticSpace {
            automaticSpace = false
            if ".,?!;:)।".contains(value), editor.contextBefore?.hasSuffix(" ") == true { edit { editor.deleteBackward() } }
        }
        // After a finished Nepali word the engine writes a full stop as it does inside a typed
        // word: the purnabiram, or a full stop after a short form such as डा.
        var stop: FullStop?
        if value == ".", !literalField, !isComposing {
            stop = Transliterator().fullStop(after: String((editor.contextBefore ?? "").suffix(48)), language: session.language)
        }
        if let stop {
            if stop.replacesSpace { edit { editor.deleteBackward() } }
            value = stop.mark
        }
        if literalField {
            forgetComposition()
            edit { editor.insertText(value) }
        } else if stop != nil {
            edit { editor.insertText(value) }
        } else if convertedSession.tail > 0, !value.allSatisfy(\.isLetter) {
            // Punctuation inside a corrected word finishes it.
            commitAccepted(adding: value, keepContext: false)
        } else if !asNewWord, correctTouchedWord(typing: value) {
            // The word at the caret takes the letter.
        } else if !isComposing && editor.documentIdentifier == nil {
            // No document identity: literal typing avoids an unbound mark.
            edit { editor.insertText(value) }
        } else if convertsLater(value) {
            pendingLetters += value
            if compositionDocumentID == nil { compositionDocumentID = editor.documentIdentifier; compositionEditor = editor }
            refreshMarked()
            startConversion()
        } else if session.append(value, localizeDigit: localizeDigit) {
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

    /// These keys already contain the final text, so never start a Roman composition.
    private func typeDirect(_ text: String) {
        automaticSpace = false
        lastSpaceTap = 0
        edit { editor.insertText(text) }
        if shift != .locked { shift = .automatic }
        lastShiftTap = 0
        updateKeyboard()
    }

    @objc private func spaceKey(_ sender: UIButton) {
        if holdsKey({ [weak self] in self?.spaceKey(sender) }) { return }
        let now = ProcessInfo.processInfo.systemUptime
        if automaticSpace {
            // The suggestion already added this space.
            automaticSpace = false
            if editor.contextBefore?.hasSuffix(" ") == true { updateKeyboard(); return }
        }
        confirmOwnership()
        let before = editor.contextBefore ?? ""
        if !session.isComposing, !literalField, now - lastSpaceTap < 0.5, before.hasSuffix(" "),
           let previous = before.dropLast().last, previous.isLetter || previous.isNumber || ")\"'".contains(previous) {
            let nepali = previous.unicodeScalars.contains { (0x0900...0x097F).contains($0.value) }
            edit { editor.deleteBackward() }
            edit { editor.insertText(nepali ? "। " : ". ") }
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
        automaticSpace = false
        commitAccepted(adding: "\n", keepContext: false)
        updateKeyboard()
    }

    @objc private func deleteKey(_ sender: UIButton) {
        if holdsKey({ [weak self] in self?.deleteKey(sender) }) { return }
        automaticSpace = false
        confirmOwnership()
        if literalField && isComposing { forgetComposition() }
        if !pendingLetters.isEmpty {
            // Not converted yet, so the letter just goes away.
            pendingLetters.removeLast()
            if pendingLetters.isEmpty { dropConversion(); refreshCandidates() } else { startConversion() }
            refreshMarked()
            if !isComposing { endComposition() }
        } else if session.backspace() {
            refreshCandidates()
            refreshMarked()
            if !session.isComposing { endComposition() }
        } else {
            releaseComposition() // the caret is at the start of a corrected word
            edit { editor.deleteBackward() }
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
        let now = ProcessInfo.processInfo.systemUptime
        if shift == .locked { shift = .off; lastShiftTap = 0 }
        else if now - lastShiftTap < 0.3 { shift = .locked; lastShiftTap = 0 }
        else { shift = uppercase ? .off : .on; lastShiftTap = now }
        updateKeyboard()
    }
    @objc private func toggleSymbols(_ sender: UIButton) { page = page == .letters ? .symbols : .letters; shift = .automatic; updateKeyboard() }
    @objc private func showMoreSymbols(_ sender: UIButton) { page = .moreSymbols; updateKeyboard() }
    @objc private func showBasicSymbols(_ sender: UIButton) {
        page = page == .moreSymbols && directLayout != nil ? .directPunctuation : .symbols
        updateKeyboard()
    }

    /// The mode name in the bar steps through Nepali + EN, All Nepali and English, then back.
    @objc private func changeMode(_ sender: UIButton) {
        if holdsKey({ [weak self] in self?.changeMode(sender) }) { return }
        if nepaliLayout != .roman {
            setLanguage(session.language == .english ? Self.savedNepaliMode : .english)
            return
        }
        switch session.language {
        case .nepali: setLanguage(.allNepali)
        case .allNepali: setLanguage(.english)
        case .english: setLanguage(.nepali)
        }
    }
    private func setNepaliLayout(_ layout: NepaliKeyLayout) {
        guard !literalField, layout != nepaliLayout else { return }
        commitAccepted(keepContext: false)
        forgetComposition()
        tapped = nil
        grid.cancelTouches()
        page = .letters
        shift = .automatic
        lastShiftTap = 0
        lastSpaceTap = 0
        nepaliLayout = layout
        UserDefaults.standard.set(layout.rawValue, forKey: Self.nepaliLayoutKey)
        updateKeyboard()
        announce(layout.title)
    }

    /// Picks a typing mode and keeps it across apps and keyboard reloads.
    private func setLanguage(_ mode: TypingLanguage) {
        guard !literalField else { return }
        commitAccepted(keepContext: false)
        tapped = nil
        if mode != .english { UserDefaults.standard.set(mode.rawValue, forKey: Self.nepaliModeKey) }
        chooseLanguage(mode)
        if nepaliLayout != .roman {
            grid.cancelTouches()
            page = .letters
            shift = .automatic
            lastShiftTap = 0
            lastSpaceTap = 0
        }
        updateKeyboard()
        let title = directLayout?.title ?? Self.modeName(mode)
        showModeNotice(title)
        announce(title)
    }
    private func announce(_ text: String) {
        if UIAccessibility.isVoiceOverRunning { UIAccessibility.post(notification: .announcement, argument: text) }
    }

    /// One move per frame: right after a move the proxy reports a guess, and
    /// a second step taken from it would land inside a Nepali letter.
    private func queueCursor(letters: Int, lines: Int) {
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
            lineMove = LineMove(direction, column: lineColumn, width: grid.bounds.width * 0.8)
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
        guard !session.isComposing, !replacingWord else { return }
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
    override var isHighlighted: Bool {
        didSet { if oldValue != isHighlighted { backgroundColor = isHighlighted ? KeyboardColors.pressed : restingFill } }
    }
    override func layoutSubviews() {
        super.layoutSubviews()
        if titleLift != 0, let label = titleLabel { label.frame.origin.y -= titleLift }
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
    private(set) var value: String?
    private var touchedValue: String?
    private var touching = false
    private var typed: String?

    /// `typed` is set for a completion: the part of it typed already.
    func show(_ newValue: String?, selected: Bool, original: Bool, typed newTyped: String? = nil) {
        // The word exactly as typed is shown in quotes, like Apple's keyboard, so it reads
        // as "keep what I typed" rather than another spelling (#26).
        let title = newValue.map { original ? "“\($0)”" : $0 }
        if newValue != value || title != currentTitle || newTyped != typed {
            value = newValue
            typed = newTyped
            setTitle(title, for: .normal)
            setAttributedTitle(newValue.flatMap { value in newTyped.map { .completion(value, typed: $0, font: .systemFont(ofSize: 17)) } }, for: .normal)
            accessibilityLabel = newValue.map { (newTyped == nil ? "Choose " : "Complete as ") + $0 }
            isHidden = newValue == nil
        }
        guard newValue != nil else { return }
        restingFill = selected ? KeyboardColors.selectedPrediction : .clear
        titleLabel?.font = .systemFont(ofSize: 17, weight: selected ? .medium : .regular)
        accessibilityTraits = selected ? [.button, .selected] : .button
        accessibilityValue = selected ? "Selected" : nil
        accessibilityHint = original ? "Keeps the Roman spelling" : typed != nil ? "Writes the whole word." : "Inserts this spelling. Swipe the suggestions for more."
    }
    override func beginTracking(_ touch: UITouch, with event: UIEvent?) -> Bool { touching = true; touchedValue = value; return super.beginTracking(touch, with: event) }
    override func cancelTracking(with event: UIEvent?) { touching = false; super.cancelTracking(with: event) }
    /// A suggestion that changed while the finger was down is not what the user chose.
    func takeTouchedValue() -> String? {
        defer { touching = false; touchedValue = nil }
        return touching && touchedValue != value ? nil : value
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
    var cursorHoldDelay: TimeInterval = 0.4
    private var cursorTimer: Timer?
    private var cursorTouch: UITouch?
    private var cursorDrag = CursorDrag(at: .zero)
    weak var popupContainer: UIView?
    var showsPreview = true
    // Apple's portrait keys: 43pt tall, 11pt apart, the last row at the bottom.
    var rowSpacing: CGFloat = 11 { didSet { setNeedsLayout() } }
    var topInset: CGFloat = 8 { didSet { setNeedsLayout() } }
    var bottomInset: CGFloat = 0 { didSet { setNeedsLayout() } }
    private var rows: [[NativeKeyButton]] = []
    private var resolvesReplacedKeys = false
    private var columns = 10
    private var hasDirectStop = false
    /// Asked on each tap; see KeyboardViewController.letterContext.
    var letterContext: () -> Substring? = { nil }
    private var targets: [NativeKeyButton] = []
    private var targetKeys: [KeyDecoder.Key] = []
    private var active: [UITouch: NativeKeyButton] = [:]
    private let popup = KeyPopup()
    private let alternatePopup = DirectAlternatePopup()
    private var alternateTimer: Timer?
    private weak var alternateTouch: UITouch?
    var onDirectAlternate: (NativeKeyButton, String) -> Void = { _, _ in }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        alternatePopup.isHidden = true
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func show(rows keys: [[NativeKeyButton]], bottom: [NativeKeyButton], directColumns: Int,
              resolvesReplacedKeys: Bool, hasDirectStop: Bool) {
        self.resolvesReplacedKeys = resolvesReplacedKeys
        columns = directColumns
        self.hasDirectStop = hasDirectStop
        // A finger on the page key is still down while its page is replaced.
        let next = keys + [bottom]
        let nextKeys = Set(next.joined().map(ObjectIdentifier.init))
        for button in rows.joined() where !nextKeys.contains(ObjectIdentifier(button)) { button.isHighlighted = false; button.removeFromSuperview() }
        for button in next.joined() where button.superview !== self { addSubview(button) }
        rows = next
        targets = []
        targetKeys = []
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        defer {
            targets = Array(rows.joined())
            targetKeys = targets.map { KeyDecoder.Key(frame: $0.frame, letter: $0.letter) }
        }
        guard !rows.isEmpty else { return }
        let inset: CGFloat = 6.5, gap: CGFloat = 6
        let width = bounds.width - 2 * inset
        let keyWidth = max(1, (width - CGFloat(columns - 1) * gap) / CGFloat(columns))
        let height = max(1, (bounds.height - topInset - bottomInset - rowSpacing * CGFloat(rows.count - 1)) / CGFloat(rows.count))
        for (index, buttons) in rows.enumerated() {
            let y = topInset + CGFloat(index) * (height + rowSpacing)
            func place(_ button: UIButton, _ x: CGFloat, _ keyWidth: CGFloat) {
                button.frame = CGRect(x: inset + x, y: y, width: max(1, keyWidth), height: height)
            }
            guard let first = buttons.first, let last = buttons.last else { continue }
            switch index {
            case rows.count - 1:
                // Page, globe (older iPhones) and emoji keys share the left side.
                let trailing = hasDirectStop ? 3 : 2
                let leading = buttons.dropLast(trailing)
                let small = (width * 0.25 - gap) / 2
                let end = leading.count > 2 ? width * 0.2 : width * 0.24
                for (offset, button) in leading.enumerated() { place(button, CGFloat(offset) * (small + gap), small) }
                let spaceStart = CGFloat(leading.count) * (small + gap)
                place(last, width - end, end)
                let spaceEnd = width - end - gap
                if hasDirectStop { place(buttons[buttons.count - 2], spaceEnd - small, small) }
                let stopWidth = hasDirectStop ? small + gap : 0
                place(buttons[buttons.count - trailing], spaceStart, spaceEnd - stopWidth - spaceStart)
            case 2 where resolvesReplacedKeys:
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
            case 2:
                let function = keyWidth * 1.35
                place(first, 0, function)
                place(last, width - function, function)
                let middle = buttons.dropFirst().dropLast()
                let total = 7 * keyWidth + 6 * gap
                let each = (total - CGFloat(middle.count - 1) * gap) / CGFloat(max(1, middle.count))
                for (offset, button) in middle.enumerated() { place(button, (width - total) / 2 + CGFloat(offset) * (each + gap), each) }
            default:
                let total = CGFloat(buttons.count) * keyWidth + CGFloat(buttons.count - 1) * gap
                for (offset, button) in buttons.enumerated() { place(button, (width - total) / 2 + CGFloat(offset) * (keyWidth + gap), keyWidth) }
            }
        }
    }

    private func intendedKey(at point: CGPoint) -> NativeKeyButton? {
        if targets.isEmpty { layoutIfNeeded() }
        return KeyDecoder.choose(point, keys: targetKeys, context: letterContext()).map { targets[$0] }
    }

    private func nearestKey(to point: CGPoint) -> NativeKeyButton? {
        rows.joined().min { distance($0.frame, point) < distance($1.frame, point) }
    }
    private func distance(_ rect: CGRect, _ point: CGPoint) -> CGFloat {
        let dx = max(rect.minX - point.x, 0, point.x - rect.maxX)
        let dy = max(rect.minY - point.y, 0, point.y - rect.maxY)
        return dx * dx + dy * dy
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
        for touch in touches { moved(touch, to: touch.location(in: self)) }
    }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches.sorted(by: { $0.timestamp < $1.timestamp }) { ended(touch) }
    }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches { release(touch) }
    }

    func cancelTouches() { for touch in Array(active.keys) { release(touch) } }

    private func began(_ touch: UITouch, at point: CGPoint) {
        guard cursorTouch == nil, let firstKey = intendedKey(at: point), firstKey.isEnabled else { return }
        let startedOnDirectPage = resolvesReplacedKeys
        // Fast typing overlaps fingers: finish the earlier key first, in order.
        for earlier in active.filter({ $0.value.typesOnRelease }).keys { ended(earlier) }
        // A one-shot Devanagari Shift can replace the grid as that key finishes.
        // Roman symbols still belong to their original touch even if Space changes the page.
        let key = startedOnDirectPage && resolvesReplacedKeys && firstKey.superview !== self
            ? intendedKey(at: point) : firstKey
        guard let key, key.isEnabled else { return }
        active[touch] = key
        key.isHighlighted = true
        onPress()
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

    private func moved(_ touch: UITouch, to point: CGPoint) {
        if cursorTouch === touch { moveCursor(to: point); return }
        if alternateTouch === touch, !alternatePopup.isHidden {
            alternatePopup.move(to: convert(point, to: alternatePopup))
            return
        }
        guard let key = active[touch], key.kind == .character, distance(key.frame, point) > 64,
              let next = nearestKey(to: point), next !== key, next.kind == .character else { return }
        key.isHighlighted = false
        next.isHighlighted = true
        active[touch] = next
        showPopup(next)
        waitForAlternates(touch, key: next)
    }

    private func ended(_ touch: UITouch) {
        guard let key = active[touch] else { return }
        let movedCursor = cursorTouch === touch
        let choosingAlternate = alternateTouch === touch && !alternatePopup.isHidden
        let alternate = alternatePopup.selectedValue
        release(touch)
        if choosingAlternate {
            if let alternate { onDirectAlternate(key, alternate) }
            return
        }
        if movedCursor { return }
        if key.typesOnRelease { key.sendActions(for: .touchUpInside) }
    }

    private func release(_ touch: UITouch) {
        guard let key = active.removeValue(forKey: touch) else { return }
        key.isHighlighted = false
        if key.kind == .delete { onDeleteUp() }
        if key.kind == .space { endCursorHold(touch) }
        if alternateTouch === touch {
            alternateTimer?.invalidate()
            alternateTimer = nil
            alternateTouch = nil
            alternatePopup.isHidden = true
        }
        if popup.key === key { popup.hide() }
    }

    private func waitForAlternates(_ touch: UITouch, key: NativeKeyButton) {
        alternateTimer?.invalidate()
        alternateTouch = nil
        guard !key.directAlternates.isEmpty else { return }
        alternateTouch = touch
        let timer = Timer(timeInterval: 0.4, repeats: false) { [weak self, weak touch, weak key] _ in
            guard let self, let touch, let key, let container = self.popupContainer,
                  self.active[touch] === key, key.superview === self else { return }
            self.popup.hide()
            self.alternatePopup.show(key.directAlternates, above: key, in: container)
        }
        alternateTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    // MARK: Hold Space to move the cursor

    private func waitForCursorHold(_ touch: UITouch, at point: CGPoint) {
        cursorTimer?.invalidate()
        cursorTimer = Timer.scheduledTimer(withTimeInterval: cursorHoldDelay, repeats: false) { [weak self, weak touch] _ in
            guard let self, let touch, self.active[touch] != nil, self.cursorTouch == nil else { return }
            self.cursorTouch = touch
            self.cursorDrag = CursorDrag(at: touch.location(in: self))
            for key in self.rows.joined() { key.titleLabel?.alpha = 0.15; key.imageView?.alpha = 0.15 }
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
        for key in rows.joined() { key.titleLabel?.alpha = 1; key.imageView?.alpha = 1 }
        onCursorEnd()
    }

    private func showPopup(_ key: NativeKeyButton) {
        guard let popupContainer, showsPreview, UIDevice.current.userInterfaceIdiom == .phone else { return }
        popup.show(for: key, in: popupContainer)
    }
}

/// Direct layouts only. The key grid still owns the finger until release.
private final class DirectAlternatePopup: UIStackView {
    private var choices: [String] = []
    private var selection: Int?
    private var bottomOfOrigin: CGFloat = 0
    var selectedValue: String? { selection.map { choices[$0] } }

    func show(_ values: [String], above key: UIButton, in container: UIView) {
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
        select(opensLeft ? choices.count - 1 : 0)
    }

    func move(to point: CGPoint) {
        guard point.y >= -24, point.y <= bottomOfOrigin + 8, point.x >= -8,
              point.x <= bounds.width + 8, bounds.width > 0 else { select(nil); return }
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
