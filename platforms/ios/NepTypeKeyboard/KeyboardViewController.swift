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
    private enum Page { case letters, symbols, moreSymbols }

    // MARK: Test hooks. Test hosts inject an editor without enabling an IME.
    var testEditor: NepTypeDocumentEditing?
    var testLiteralField: Bool?
    var testAutoCapitalization: UITextAutocapitalizationType?
    var testHasComposition: Bool { session.isComposing }
    /// Test hosts run through many fields at once; they opt out of the grace
    /// period in which a host callback is assumed to echo our own edit.
    var testOwnEditGrace: TimeInterval?
    func testReset() { forgetComposition(); shift = .automatic; lastShiftTap = 0; lastSpaceTap = 0; updateKeyboard() }

    // MARK: Typing state
    private var session: InputSession = {
        var session = InputSession()
        session.setLanguage(KeyboardViewController.savedLanguage)
        return session
    }()
    private var shift = Shift.automatic
    private var lastShiftTap: TimeInterval = 0
    private var page = Page.letters
    private var orderedCandidates: [String] = []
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
    private var replacingWord = false
    private var pendingCursor = 0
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
    /// Nepali + EN or All Nepali, kept until the person picks the other one. The language key
    /// always comes back from English to this mode.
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
    private let languageButton = NativeKeyButton(type: .custom)
    private let moreButton = NativeKeyButton(type: .custom)
    private(set) var candidatePanel: CandidatePanel?
    private let spaceIndicator = UILabel()
    private let grid = KeyGridView()
    private var pages: [Page: [[NativeKeyButton]]] = [:]
    private var bottomRow: [NativeKeyButton] = []
    private var bottomRowHasGlobe: Bool?
    private var shownPage: Page?
    private var shownUppercase: Bool?
    private var numbersButton: NativeKeyButton!
    private weak var shiftButton: NativeKeyButton?
    private var menuState = ""
    private var menuGeneration = 0
    private var deleteTimer: Timer?
    private var emojiButton: NativeKeyButton!
    private(set) var emojiPanel: EmojiPanel?

    override func viewDidLoad() {
        super.viewDidLoad()
        // Load dictionary metadata before the first key rather than during it.
        DispatchQueue.global(qos: .userInitiated).async { var warm = InputSession(); _ = warm.append("namaste") }
        // Build everything first. Asking UIKit for the host's traits or sizing
        // can lay out this view or deliver a host change before this returns.
        preferredHeight = view.heightAnchor.constraint(equalToConstant: 271)
        preferredHeight.priority = .init(999)
        buildBar()
        buildGrid()
        viewsReady = true
        view.backgroundColor = KeyboardColors.background
        preferredHeight.isActive = true
        inputView?.allowsSelfSizing = true
        refreshAppearance()
        updateKeyboard()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        refreshAppearance()
        updateKeyboard()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        guard viewsReady else { return }
        let compact = UIDevice.current.userInterfaceIdiom == .phone && view.bounds.width > 600
        if compactKeyboard != compact {
            compactKeyboard = compact
            preferredHeight.constant = compact ? 218 : 271
            barHeight.constant = compact ? 36 : 44
            grid.rowSpacing = compact ? 6 : 11
            grid.topInset = compact ? 6 : 8
        }
        if bottomRowHasGlobe != needsInputModeSwitchKey { updateKeyboard() }
    }

    override func viewWillDisappear(_ animated: Bool) {
        hideAllSuggestions()
        stopDeleting()
        hideEmoji()
        grid.cancelTouches()
        stopCursor()
        releaseComposition()
        super.viewWillDisappear(animated)
    }

    private func refreshAppearance() {
        let style: UIUserInterfaceStyle
        switch textDocumentProxy.keyboardAppearance {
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
        guard shownPage == .letters, !literalField else { return nil }
        if session.isComposing { return Substring(session.roman) }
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
        guard !session.isComposing, let context = editor.contextBefore else { return false }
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
        for _ in 0..<3 {
            let button = PredictionButton(type: .custom)
            button.isHidden = true
            style(button, title: "", label: "")
            button.titleLabel?.font = .systemFont(ofSize: 17)
            button.layer.cornerRadius = 5
            button.layer.shadowOpacity = 0
            button.contentEdgeInsets = UIEdgeInsets(top: 0, left: 6, bottom: 0, right: 6)
            button.addTarget(self, action: #selector(chooseCandidate(_:)), for: .touchUpInside)
            let cell = UIView()
            button.frame = cell.bounds
            button.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            cell.addSubview(button)
            addDivider(to: cell)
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
        // Only names the mode: the अA key is the one control that changes it.
        modeButton.isUserInteractionEnabled = false
        modeButton.accessibilityTraits = .staticText
        modeButton.accessibilityLabel = "Typing mode"
        modeButton.accessibilityIdentifier = "typing-mode"
        modeButton.translatesAutoresizingMaskIntoConstraints = false
        predictions.addSubview(modeButton)
        bar.addArrangedSubview(predictions)

        style(moreButton, title: "", label: "Show all suggestions")
        moreButton.restingFill = .clear
        moreButton.layer.shadowOpacity = 0
        moreButton.setImage(UIImage(systemName: "chevron.down"), for: .normal)
        moreButton.setPreferredSymbolConfiguration(.init(pointSize: 17, weight: .medium), forImageIn: .normal)
        moreButton.accessibilityIdentifier = "all-suggestions-button"
        moreButton.addTarget(self, action: #selector(toggleAllSuggestions(_:)), for: .touchUpInside)
        moreButton.widthAnchor.constraint(equalToConstant: 36).isActive = true
        moreButton.isHidden = true
        bar.addArrangedSubview(moreButton)

        style(languageButton, title: "अA", label: "Switch language")
        languageButton.titleLabel?.font = .systemFont(ofSize: 17)
        languageButton.restingFill = .clear
        languageButton.layer.shadowOpacity = 0
        languageButton.addTarget(self, action: #selector(toggleLanguage(_:)), for: .touchUpInside)
        languageButton.accessibilityHint = "Tap to step through Nepali + EN, All Nepali and English. Touch and hold for language, suggestions, and cursor options."
        languageButton.widthAnchor.constraint(equalToConstant: 44).isActive = true
        bar.addArrangedSubview(languageButton)

        view.addSubview(bar)
        barHeight = bar.heightAnchor.constraint(equalToConstant: 44)
        NSLayoutConstraint.activate([
            bar.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 6.5),
            bar.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -6.5),
            bar.topAnchor.constraint(equalTo: view.topAnchor),
            barHeight,
            modeButton.centerXAnchor.constraint(equalTo: predictions.centerXAnchor),
            modeButton.topAnchor.constraint(equalTo: predictions.topAnchor),
            modeButton.bottomAnchor.constraint(equalTo: predictions.bottomAnchor)
        ])
        grid.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(grid)
        NSLayoutConstraint.activate([
            grid.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            grid.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            grid.topAnchor.constraint(equalTo: bar.bottomAnchor),
            grid.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
    }

    private func buildGrid() {
        grid.popupContainer = view
        grid.onDeleteDown = { [weak self] in self?.startDeleting() }
        grid.onDeleteUp = { [weak self] in self?.stopDeleting() }
        grid.onCursorStart = { [weak self] in
            guard let self else { return }
            // The caret cannot leave a marked word, so finish it first.
            self.commitAccepted(keepContext: false)
            self.updateKeyboard()
        }
        grid.onCursorMove = { [weak self] in self?.queueCursor($0) }
        grid.onCursorEnd = { [weak self] in self?.stopCursor() }
        grid.letterContext = { [weak self] in self?.letterContext }
        pages = [
            .letters: buildRows(.letters, ["qwertyuiop", "asdfghjkl", "zxcvbnm"]),
            .symbols: buildRows(.symbols, ["1234567890", "-/:;()$&@\"", ".,?!'"]),
            .moreSymbols: buildRows(.moreSymbols, ["[]{}#%^*+=", "_\\|~<>€£¥", ".,?!'"])
        ]
        numbersButton = key("123", label: "Numbers and symbols", kind: .immediate, action: #selector(toggleSymbols(_:)))
        numbersButton.titleLabel?.font = .systemFont(ofSize: 18)
        emojiButton = key("", label: "Emoji", kind: .command, action: #selector(showEmoji(_:)))
        emojiButton.setImage(UIImage(systemName: "face.smiling"), for: .normal)
        emojiButton.setPreferredSymbolConfiguration(.init(pointSize: 21), forImageIn: .normal)
    }

    private func buildRows(_ page: Page, _ rows: [String]) -> [[NativeKeyButton]] {
        rows.enumerated().map { index, characters in
            var buttons = characters.map { character -> NativeKeyButton in
                let button = key(String(character), label: String(character), kind: .character, action: #selector(typeKey(_:)))
                button.titleLabel?.font = .systemFont(ofSize: page == .letters ? 22 : 20)
                return button
            }
            guard index == 2 else { return buttons }
            let leading: NativeKeyButton
            switch page {
            case .letters:
                leading = key("", label: "Shift", kind: .immediate, action: #selector(toggleShift(_:)))
                leading.setPreferredSymbolConfiguration(.init(pointSize: 20, weight: .regular), forImageIn: .normal)
                leading.accessibilityHint = "Capitalizes the next letter. Double tap for caps lock."
                shiftButton = leading
            case .symbols:
                leading = key("#+=", label: "More symbols", kind: .immediate, action: #selector(showMoreSymbols(_:)))
                leading.titleLabel?.font = .systemFont(ofSize: 16)
            case .moreSymbols:
                leading = key("123", label: "Basic symbols", kind: .immediate, action: #selector(showBasicSymbols(_:)))
                leading.titleLabel?.font = .systemFont(ofSize: 16)
            }
            buttons.insert(leading, at: 0)
            let delete = key("", label: "Delete", kind: .delete, action: #selector(deleteKey(_:)))
            delete.setImage(UIImage(systemName: "delete.left"), for: .normal)
            delete.setPreferredSymbolConfiguration(.init(pointSize: 20, weight: .regular), forImageIn: .normal)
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
        enter.setPreferredSymbolConfiguration(.init(pointSize: 24), forImageIn: .normal)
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

    private func addDivider(to cell: UIView) {
        let line = UIView()
        line.backgroundColor = KeyboardColors.divider
        line.isUserInteractionEnabled = false
        line.translatesAutoresizingMaskIntoConstraints = false
        cell.addSubview(line)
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
        if literal { hideEmoji() }
        if emojiButton.isEnabled == literal { emojiButton.isEnabled = !literal }
        updateBar(literal: literal)
        updatePage()
        updateCase()
        let indicator = literal || session.language == .english ? "EN" : session.language == .allNepali ? "ने" : "ने+EN"
        if spaceIndicator.text != indicator { spaceIndicator.text = indicator }
    }

    private func updateBar(literal: Bool) {
        updateCaretWord(literal: literal)
        updateFullStopChoices(literal: literal)
        let values = literal ? [] : session.isComposing ? displayedCandidates() : fullStopChoices.isEmpty ? caretPage() : fullStopChoices
        let accepted = session.isComposing ? acceptedText : fullStopChoices.first ?? caretWord?.text ?? ""
        let original = session.isComposing ? session.roman : caretRoman
        for (index, button) in predictionButtons.enumerated() {
            guard index < values.count else {
                button.show(nil, selected: false, original: false)
                continue
            }
            let value = values[index]
            button.show(value, selected: value == accepted, original: value == original)
        }
        modeButton.isHidden = !values.isEmpty
        updateAllSuggestions(literal: literal)
        let mode = literal ? "English" : Self.modeName(session.language)
        if modeButton.currentTitle != mode {
            modeButton.setTitle(mode, for: .normal)
            modeButton.accessibilityValue = mode
        }
        let state = literal ? "Literal field" : Self.modeName(session.language)
        if languageButton.accessibilityValue != state { languageButton.accessibilityValue = state }
        if languageButton.isEnabled == literal { languageButton.isEnabled = !literal }
        let menu = literal ? "literal" : "\(state)-\(session.isComposing)-\(session.isComposing ? candidatePageCount() : 0)-\(candidatePage)"
        if menuState != menu {
            menuState = menu
            menuGeneration &+= 1
            languageButton.menu = optionsMenu(literal: literal)
        }
    }

    private func updatePage() {
        if bottomRowHasGlobe != needsInputModeSwitchKey {
            buildBottomRow(globe: needsInputModeSwitchKey)
            shownPage = nil
        }
        guard shownPage != page, let rows = pages[page] else { return }
        shownPage = page
        let letters = page == .letters
        numbersButton.setTitle(letters ? "123" : "ABC", for: .normal)
        numbersButton.accessibilityLabel = letters ? "Numbers and symbols" : "Letters"
        grid.show(rows: rows, bottom: bottomRow)
    }

    private func updateCase() {
        guard page == .letters else { return }
        let upper = uppercase
        let symbol = shift == .locked ? "capslock.fill" : (upper ? "shift.fill" : "shift")
        if shiftButton?.accessibilityIdentifier != symbol {
            shiftButton?.accessibilityIdentifier = symbol
            shiftButton?.setImage(UIImage(systemName: symbol), for: .normal)
            shiftButton?.accessibilityValue = shift == .locked ? "Caps lock" : (upper ? "On" : "Off")
        }
        guard shownUppercase != upper else { return }
        shownUppercase = upper
        for button in (pages[.letters] ?? []).joined() where button.kind == .character {
            guard let title = button.currentTitle else { continue }
            let value = upper ? title.uppercased() : title.lowercased()
            button.setTitle(value, for: .normal)
            button.accessibilityLabel = value
        }
    }

    private func optionsMenu(literal: Bool) -> UIMenu {
        guard !literal else { return UIMenu(children: []) }
        let generation = menuGeneration
        func action(_ title: String, state: UIMenuElement.State = .off, subtitle: String? = nil, handler: @escaping (KeyboardViewController) -> Void) -> UIAction {
            let item = UIAction(title: title, state: state) { [weak self] _ in
                // A menu opened for an earlier word must not act on this one.
                guard let self, self.menuGeneration == generation, !self.literalField else { return }
                handler(self)
            }
            item.subtitle = subtitle
            return item
        }
        var actions: [UIMenuElement] = []
        if !session.isComposing {
            actions.append(action("Nepali + EN", state: session.language == .nepali ? .on : .off,
                                  subtitle: "Nepali, English words stay English") { $0.setNepaliMode(.nepali) })
            actions.append(action("All Nepali", state: session.language == .allNepali ? .on : .off,
                                  subtitle: "Every word in Nepali") { $0.setNepaliMode(.allNepali) })
            actions.append(action("Move cursor left") { $0.moveCursor(-1) })
            actions.append(action("Move cursor right") { $0.moveCursor(1) })
        } else if candidatePageCount() > 1 {
            let position = "Page \(candidatePage + 1) of \(candidatePageCount())"
            actions.append(action("Previous suggestions", subtitle: position) { $0.changeCandidatePage(by: -1) })
            actions.append(action("More suggestions", subtitle: position) { $0.changeCandidatePage(by: 1) })
        }
        return UIMenu(title: "Keyboard options", children: actions)
    }

    // MARK: - Emoji

    /// iOS lets no keyboard open Apple's emoji keyboard, so this is our own page.
    @objc private func showEmoji(_ sender: UIButton) {
        guard emojiPanel == nil, !literalField else { return }
        hideAllSuggestions()
        grid.cancelTouches()
        let panel = EmojiPanel(frame: view.bounds)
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
    private var acceptedText: String { pagedChoice ?? orderedCandidates.first ?? session.roman }

    private func refreshCandidates() {
        candidatePage = 0
        pagedChoice = nil
        guard session.isComposing else { orderedCandidates = []; return }
        var values = Array(session.candidates.prefix(30))
        if let saved = savedSpellings[session.roman.lowercased()], let index = session.candidates.firstIndex(of: saved) {
            values.removeAll { $0 == saved }
            values.insert(session.candidates[index], at: 0)
        }
        orderedCandidates = values
    }

    private var alternatives: [String] { orderedCandidates.filter { $0 != session.roman } }
    private func candidatePageCount() -> Int { max(1, (alternatives.count + 1) / 2) }

    private func displayedCandidates() -> [String] {
        [session.roman] + Array(alternatives.dropFirst(candidatePage * 2).prefix(2))
    }

    private func changeCandidatePage(by offset: Int) {
        if !session.isComposing, caretWord != nil, !literalField {
            let pages = max(1, (caretChoices.count + 1) / 2)
            candidatePage = (candidatePage + offset + pages) % pages
            updateKeyboard()
            return
        }
        guard session.isComposing, !literalField else { return }
        let count = candidatePageCount()
        candidatePage = (candidatePage + offset + count) % count
        // The accepted word must always be one the user can see.
        pagedChoice = candidatePage == 0 ? nil : alternatives.dropFirst(candidatePage * 2).first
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
        guard !replacingWord else { return }
        hideAllSuggestions()
        if !session.isComposing, fullStopChoices.contains(value) { replaceFullStop(with: value); return }
        if !session.isComposing { replaceCaretWord(with: value); return }
        confirmOwnership()
        guard !literalField, session.isComposing, ([session.roman] + alternatives).contains(value) else { updateKeyboard(); return }
        if value != session.roman { remember(session.roman, value: value) }
        commit(value, adding: " ", keepContext: true)
        automaticSpace = true
        lastSpaceTap = 0
        shift = shift == .locked ? .locked : .automatic
        updateKeyboard()
    }

    // MARK: - All suggestions

    /// Everything the bar could show for the word being typed or the word at the caret.
    private func allSuggestions(literal: Bool) -> (values: [String], selected: String, original: String)? {
        guard !literal else { return nil }
        if session.isComposing { return ([session.roman] + alternatives, acceptedText, session.roman) }
        guard let caretWord else { return nil }
        let roman = caretRoman
        let others = (roman.isEmpty || roman == caretWord.text ? [] : [roman]) + caretChoices
        return others.isEmpty ? nil : ([caretWord.text] + others, caretWord.text, roman)
    }

    /// The chevron appears only when the bar cannot show every suggestion.
    private func updateAllSuggestions(literal: Bool) {
        let all = allSuggestions(literal: literal)
        let count = all?.values.count ?? 0
        if let panel = candidatePanel {
            guard let all, count > 1 else { hideAllSuggestions(); return }
            panel.show(all.values, selected: all.selected, original: all.original)
        }
        let hidden = candidatePanel == nil && count <= predictionButtons.count
        if moreButton.isHidden != hidden { moreButton.isHidden = hidden }
        moreButton.accessibilityLabel = candidatePanel == nil ? "Show all \(count) suggestions" : "Hide all suggestions"
    }

    @objc private func toggleAllSuggestions(_ sender: UIButton) {
        if candidatePanel != nil { hideAllSuggestions(); updateKeyboard(); return }
        guard let all = allSuggestions(literal: literalField), !replacingWord else { return }
        grid.cancelTouches()
        let panel = CandidatePanel(frame: grid.frame)
        panel.onChoose = { [weak self] in self?.choose($0) }
        panel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(panel)
        NSLayoutConstraint.activate([
            panel.leadingAnchor.constraint(equalTo: grid.leadingAnchor),
            panel.trailingAnchor.constraint(equalTo: grid.trailingAnchor),
            panel.topAnchor.constraint(equalTo: grid.topAnchor),
            panel.bottomAnchor.constraint(equalTo: grid.bottomAnchor)
        ])
        panel.show(all.values, selected: all.selected, original: all.original)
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
        grid.isHidden = emojiPanel != nil
        moreButton.setImage(UIImage(systemName: "chevron.down"), for: .normal)
    }

    // MARK: - Changing a finished word

    private var caretRoman: String {
        guard let caretWord else { return "" }
        return caretWord.isRoman ? caretWord.text : typedRoman[caretWord.text] ?? ""
    }
    private func updateCaretWord(literal: Bool) {
        guard !literal, !session.isComposing, !replacingWord, session.language != .english, editor.hasSelection == false,
              let word = WordAtCaret(contextBefore: editor.contextBefore, contextAfter: editor.contextAfter) else {
            if caretWord != nil { caretWord = nil; caretChoices = []; candidatePage = 0 }
            return
        }
        guard word != caretWord else { return }
        if word.text != caretWord?.text {
            candidatePage = 0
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

    /// The word as it is, then other spellings; a word with none shows nothing.
    private func caretPage() -> [String] {
        guard let caretWord else { return [] }
        let roman = caretRoman
        let others = (roman.isEmpty || roman == caretWord.text ? [] : [roman]) + caretChoices
        guard !others.isEmpty else { return [] }
        return [caretWord.text] + Array(others.dropFirst(candidatePage * 2).prefix(2))
    }

    /// Replaces the word under the caret.
    ///
    /// The proxy has no range replacement, removes Nepali letters in pieces, and
    /// for a few milliseconds after each edit reports a guess. So this deletes
    /// in batches of at most the number of characters left in the word, which
    /// cannot reach past it, waits until the host's text stops changing, and
    /// gives up if what is left is not this word.
    private func replaceCaretWord(with value: String) {
        guard !literalField, let word = caretWord, value != word.text,
              WordAtCaret(contextBefore: editor.contextBefore, contextAfter: editor.contextAfter) == word else { updateKeyboard(); return }
        let roman = caretRoman.isEmpty ? (word.isRoman ? word.text : WordAtCaret.romanize(word.text)) : caretRoman
        let document = editor.documentIdentifier
        let host = editor
        let lead = Array((host.contextBefore ?? "").unicodeScalars.dropLast(word.before.unicodeScalars.count).suffix(12))
        let scalars = Array(word.text.unicodeScalars)
        func stillOurs() -> Bool { editor === host && editor.documentIdentifier == document && !literalField }
        replacingWord = true
        func finish(_ replaced: Bool) {
            replacingWord = false
            if replaced {
                if value != roman, !roman.isEmpty, typedRoman.count < 400 { typedRoman[value] = roman }
                session.reset()
                automaticSpace = false
            }
            updateKeyboard()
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
            if left == 0 {
                edit { host.insertText(value) }
                finish(true)
                return
            }
            let batch = String(String.UnicodeScalarView(scalars.prefix(left))).count
            edit { for _ in 0..<batch { host.deleteBackward() } }
            settle { $0 < left ? remove($0) : finish(false) }
        }
        if word.after.isEmpty { remove(scalars.count); return }
        edit { host.adjustTextPosition(byCharacterOffset: word.after.utf16.count) }
        settle { $0 == scalars.count ? remove($0) : finish(false) }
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
        let text = session.roman
        edit {
            editor.setMarkedText(text, selectedRange: NSRange(location: (text as NSString).length, length: 0))
            if text.isEmpty { editor.unmarkText() }
        }
        if !text.isEmpty, editor.contextBefore?.hasSuffix(text) == true { contextShowsMark = true }
    }

    /// Replaces the marked word and ends the composition. The boundary goes in
    /// with the word: UIKit's proxy can place a separate insertion before it.
    private func commit(_ value: String, adding boundary: String, keepContext: Bool) {
        guard session.isComposing else { return }
        if value != session.roman, typedRoman.count < 400 { typedRoman[value.trimmingCharacters(in: .punctuationCharacters)] = session.roman.trimmingCharacters(in: .punctuationCharacters) }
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
        refreshCandidates()
    }

    /// Stop tracking the word without writing anything to the host.
    private func forgetComposition() {
        session.reset()
        automaticSpace = false
        endComposition()
    }

    /// Leave the Roman word where it is and stop tracking it. `unmarkText`
    /// writes no characters, so it is safe even if another field is active.
    private func releaseComposition() {
        guard session.isComposing else { return }
        forgetComposition()
        edit { editor.unmarkText() }
    }

    private var withinOwnEditGrace: Bool {
        ProcessInfo.processInfo.systemUptime - lastOwnEdit < (testOwnEditGrace ?? 0.4)
    }

    /// Called before every edit: is the word still the one we marked?
    private func confirmOwnership() {
        guard session.isComposing else { return }
        guard compositionEditor === editor, let expected = compositionDocumentID, expected == editor.documentIdentifier else {
            forgetComposition()
            return
        }
        if contextShowsMark, !withinOwnEditGrace, editor.contextBefore?.hasSuffix(session.roman) != true { releaseComposition() }
    }

    /// Hosts also send these callbacks for our own edits, sometimes late. Only
    /// a change that moved away from our word ends it; typing always continues.
    private func hostDidChange() {
        guard !replacingWord else { return }
        refreshAppearance()
        if session.isComposing {
            let sameField = compositionEditor === editor && compositionDocumentID == editor.documentIdentifier
            let showsWord = editor.contextBefore?.hasSuffix(session.roman) == true
            if !sameField || literalField { forgetComposition() }
            else if !showsWord, !withinOwnEditGrace { releaseComposition() }
        } else if !withinOwnEditGrace {
            if !session.context.isEmpty { session.reset() }
            automaticSpace = false
        }
        updateKeyboard()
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

    @objc private func typeKey(_ sender: NativeKeyButton) {
        guard let title = sender.currentTitle, !replacingWord else { return }
        confirmOwnership()
        var value = title
        if automaticSpace {
            automaticSpace = false
            if ".,?!;:)।".contains(value), editor.contextBefore?.hasSuffix(" ") == true { edit { editor.deleteBackward() } }
        }
        // After a finished Nepali word the engine writes a full stop as it does inside a typed
        // word: the purnabiram, or a full stop after a short form such as डा.
        var stop: FullStop?
        if value == ".", !literalField, !session.isComposing {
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
        } else if !session.isComposing && editor.documentIdentifier == nil {
            // No document identity: literal typing avoids an unbound mark.
            edit { editor.insertText(value) }
        } else if session.append(value) {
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

    @objc private func spaceKey(_ sender: UIButton) {
        guard !replacingWord else { return }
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
            commitAccepted(adding: " ", keepContext: true)
            lastSpaceTap = now
        }
        if page != .letters { page = .letters }
        updateKeyboard()
    }

    @objc private func returnKey(_ sender: UIButton) {
        guard !replacingWord else { return }
        automaticSpace = false
        commitAccepted(adding: "\n", keepContext: false)
        updateKeyboard()
    }

    @objc private func deleteKey(_ sender: UIButton) {
        guard !replacingWord else { return }
        automaticSpace = false
        confirmOwnership()
        if literalField && session.isComposing { forgetComposition() }
        if session.backspace() {
            refreshCandidates()
            refreshMarked()
            if !session.isComposing { endComposition() }
        } else {
            edit { editor.deleteBackward() }
        }
        updateKeyboard()
    }

    private func startDeleting() {
        deleteKey(languageButton)
        deleteTimer?.invalidate()
        deleteTimer = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: false) { [weak self] _ in
            self?.deleteTimer = Timer.scheduledTimer(withTimeInterval: 0.08, repeats: true) { [weak self] _ in
                guard let self else { return }
                self.deleteKey(self.languageButton)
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
    @objc private func showBasicSymbols(_ sender: UIButton) { page = .symbols; updateKeyboard() }

    /// The language key steps through Nepali + EN, All Nepali and English, then back.
    @objc private func toggleLanguage(_ sender: UIButton) {
        guard !literalField else { return }
        commitAccepted(keepContext: false)
        switch session.language {
        case .nepali: setNepaliMode(.allNepali)
        case .allNepali: chooseLanguage(.english); updateKeyboard(); announce(Self.modeName(.english))
        case .english: setNepaliMode(.nepali)
        }
    }
    /// Picks Nepali + EN or All Nepali and keeps it across apps and keyboard reloads.
    private func setNepaliMode(_ mode: TypingLanguage) {
        guard mode != .english, !session.isComposing else { return }
        UserDefaults.standard.set(mode.rawValue, forKey: Self.nepaliModeKey)
        chooseLanguage(mode)
        updateKeyboard()
        announce(Self.modeName(mode))
    }
    private func announce(_ text: String) {
        if UIAccessibility.isVoiceOverRunning { UIAccessibility.post(notification: .announcement, argument: text) }
    }

    /// One character per frame: right after a move the proxy reports a guess, and
    /// a second step taken from it would land inside a Nepali letter.
    private func queueCursor(_ direction: Int) {
        pendingCursor += direction
        guard cursorStepper == nil else { return }
        stepCursor()
        cursorStepper = Timer.scheduledTimer(withTimeInterval: 1.0 / 50, repeats: true) { [weak self] _ in self?.stepCursor() }
    }
    private func stepCursor() {
        guard pendingCursor != 0 else { cursorStepper?.invalidate(); cursorStepper = nil; return }
        let direction = pendingCursor > 0 ? 1 : -1
        pendingCursor -= direction
        moveCursor(direction)
    }
    private func stopCursor() {
        pendingCursor = 0
        cursorStepper?.invalidate()
        cursorStepper = nil
        afterSettling { [weak self] in self?.updateKeyboard() }
    }

    /// Moves by the adjacent grapheme's UTF-16 length. Without context it does
    /// nothing instead of guessing a boundary.
    private func moveCursor(_ direction: Int) {
        guard !session.isComposing, !replacingWord else { return }
        guard let adjacent = direction < 0 ? editor.contextBefore?.last : editor.contextAfter?.first else { return }
        edit { editor.adjustTextPosition(byCharacterOffset: String(adjacent).utf16.count * direction) }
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
    static let popup = UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 0.36, alpha: 1) : .white }
    static let pressed = UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 0.48, alpha: 1) : UIColor(white: 0.9, alpha: 1) }
}

private class NativeKeyButton: UIButton {
    enum Kind { case character, command, space, immediate, delete, system }
    var kind = Kind.command
    var typesOnRelease: Bool { kind == .character || kind == .command || kind == .space }
    /// The a-z letter this key types, if any.
    var letter: Character? {
        guard kind == .character, let title = title(for: .normal), title.count == 1,
              let ch = title.lowercased().first, ch.isASCII, ch.isLetter else { return nil }
        return ch
    }
    var restingFill: UIColor = .clear { didSet { if !isHighlighted { backgroundColor = restingFill } } }
    override var isHighlighted: Bool {
        didSet { if oldValue != isHighlighted { backgroundColor = isHighlighted ? KeyboardColors.pressed : restingFill } }
    }
    override func layoutSubviews() {
        super.layoutSubviews()
        // An explicit path keeps shadows out of the offscreen render pass.
        if layer.shadowOpacity > 0 { layer.shadowPath = UIBezierPath(roundedRect: bounds, cornerRadius: layer.cornerRadius).cgPath }
    }
    override func accessibilityActivate() -> Bool {
        guard kind != .system else { return super.accessibilityActivate() }
        sendActions(for: .touchUpInside)
        return true
    }
}

private final class PredictionButton: NativeKeyButton {
    private(set) var value: String?
    private var touchedValue: String?
    private var touching = false

    func show(_ newValue: String?, selected: Bool, original: Bool) {
        // The word exactly as typed is shown in quotes, like Apple's keyboard, so it reads
        // as "keep what I typed" rather than another spelling (#26).
        let title = newValue.map { original ? "“\($0)”" : $0 }
        if newValue != value || title != currentTitle {
            value = newValue
            setTitle(title, for: .normal)
            accessibilityLabel = newValue.map { "Choose " + $0 }
            isHidden = newValue == nil
        }
        guard newValue != nil else { return }
        restingFill = selected ? KeyboardColors.selectedPrediction : .clear
        titleLabel?.font = .systemFont(ofSize: 17, weight: selected ? .medium : .regular)
        accessibilityTraits = selected ? [.button, .selected] : .button
        accessibilityValue = selected ? "Selected" : nil
        accessibilityHint = original ? "Keeps the Roman spelling" : "Inserts this spelling. Swipe the suggestions for more."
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
    var onDeleteDown: () -> Void = {}
    var onDeleteUp: () -> Void = {}
    var onCursorStart: () -> Void = {}
    var onCursorMove: (Int) -> Void = { _ in }
    var onCursorEnd: () -> Void = {}
    var cursorHoldDelay: TimeInterval = 0.4
    private var cursorTimer: Timer?
    private var cursorTouch: UITouch?
    private var cursorX: CGFloat = 0
    weak var popupContainer: UIView?
    var rowSpacing: CGFloat = 11 { didSet { setNeedsLayout() } }
    var topInset: CGFloat = 8 { didSet { setNeedsLayout() } }
    private var rows: [[NativeKeyButton]] = []
    /// Asked on each tap; see KeyboardViewController.letterContext.
    var letterContext: () -> Substring? = { nil }
    private var targets: [NativeKeyButton] = []
    private var targetKeys: [KeyDecoder.Key] = []
    private var active: [UITouch: NativeKeyButton] = [:]
    private let popup = KeyPopup()

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func show(rows keys: [[NativeKeyButton]], bottom: [NativeKeyButton]) {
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
        let keyWidth = max(1, (width - 9 * gap) / 10)
        let height = max(1, (bounds.height - topInset - 6 - rowSpacing * CGFloat(rows.count - 1)) / CGFloat(rows.count))
        for (index, buttons) in rows.enumerated() {
            let y = topInset + CGFloat(index) * (height + rowSpacing)
            func place(_ button: UIButton, _ x: CGFloat, _ keyWidth: CGFloat) {
                button.frame = CGRect(x: inset + x, y: y, width: max(1, keyWidth), height: height)
            }
            guard let first = buttons.first, let last = buttons.last else { continue }
            switch index {
            case rows.count - 1:
                // Page, globe (older iPhones) and emoji keys share the left side.
                let leading = buttons.dropLast(2)
                let small = (width * 0.25 - gap) / 2
                let end = leading.count > 2 ? width * 0.2 : width * 0.24
                for (offset, button) in leading.enumerated() { place(button, CGFloat(offset) * (small + gap), small) }
                let spaceStart = CGFloat(leading.count) * (small + gap)
                place(last, width - end, end)
                place(buttons[buttons.count - 2], spaceStart, width - end - gap - spaceStart)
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
        guard cursorTouch == nil, let key = intendedKey(at: point), key.isEnabled else { return }
        // Fast typing overlaps fingers: finish the earlier key first, in order.
        for earlier in active.filter({ $0.value.typesOnRelease }).keys { ended(earlier) }
        active[touch] = key
        key.isHighlighted = true
        switch key.kind {
        case .character: showPopup(key)
        case .delete: onDeleteDown()
        case .immediate: key.sendActions(for: .touchUpInside)
        case .space: waitForCursorHold(touch, at: point)
        case .command, .system: break
        }
    }

    private func moved(_ touch: UITouch, to point: CGPoint) {
        if cursorTouch === touch { moveCursor(to: point); return }
        guard let key = active[touch], key.kind == .character, distance(key.frame, point) > 64,
              let next = nearestKey(to: point), next !== key, next.kind == .character else { return }
        key.isHighlighted = false
        next.isHighlighted = true
        active[touch] = next
        showPopup(next)
    }

    private func ended(_ touch: UITouch) {
        guard let key = active[touch] else { return }
        let movedCursor = cursorTouch === touch
        release(touch)
        if movedCursor { return }
        if key.typesOnRelease { key.sendActions(for: .touchUpInside) }
    }

    private func release(_ touch: UITouch) {
        guard let key = active.removeValue(forKey: touch) else { return }
        key.isHighlighted = false
        if key.kind == .delete { onDeleteUp() }
        if key.kind == .space { endCursorHold(touch) }
        if popup.key === key { popup.hide() }
    }

    // MARK: Hold Space to move the cursor

    private func waitForCursorHold(_ touch: UITouch, at point: CGPoint) {
        cursorTimer?.invalidate()
        cursorTimer = Timer.scheduledTimer(withTimeInterval: cursorHoldDelay, repeats: false) { [weak self, weak touch] _ in
            guard let self, let touch, self.active[touch] != nil, self.cursorTouch == nil else { return }
            self.cursorTouch = touch
            self.cursorX = touch.location(in: self).x
            for key in self.rows.joined() { key.titleLabel?.alpha = 0.15; key.imageView?.alpha = 0.15 }
            self.onCursorStart()
        }
    }
    private func moveCursor(to point: CGPoint) {
        let step: CGFloat = 9
        while point.x - cursorX >= step { cursorX += step; onCursorMove(1) }
        while cursorX - point.x >= step { cursorX -= step; onCursorMove(-1) }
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
        guard let popupContainer, UIDevice.current.userInterfaceIdiom == .phone else { return }
        popup.show(for: key, in: popupContainer)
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
