import UIKit

/// The keyboard's own settings, the same size as the keyboard. Every choice applies at once
/// and the panel stays open until it is closed, so more than one can be changed.
final class SettingsPanel: UIView {
    enum Haptics { case on, off, needsFullAccess, unavailable }

    var onPress: () -> Void = {}
    var onMode: (TypingMode) -> Void = { _ in }
    var onOneHanded: (OneHanded) -> Void = { _ in }
    var onHaptics: (Bool) -> Void = { _ in }
    var onKeyPreview: (Bool) -> Void = { _ in }
    var onNepaliDigits: (Bool) -> Void = { _ in }
    var onPurnabiramSpace: (Bool) -> Void = { _ in }
    var onDoubleSpacePurnabiram: (Bool) -> Void = { _ in }
    var onAutoCorrectEnglish: (Bool) -> Void = { _ in }
    var onSwipeTyping: (Bool) -> Void = { _ in }
    var onNumberRow: (Bool) -> Void = { _ in }
    var onShowLowercaseKeys: (Bool) -> Void = { _ in }
    var onClose: () -> Void = {}
    /// "Open Settings" on the Full Access page. The keyboard answers with `settingsDidNotOpen`
    /// when iOS refuses, and the written steps are then the way.
    var onOpenSettings: () -> Void = {}

    private var mode: TypingMode
    private var modes: [(mode: TypingMode, button: UIButton)] = []
    private var oneHandedRow: UIView?
    /// The keys can be at one side only while the phone is upright. Otherwise the row shows the saved choice.
    var oneHandedApplies = true {
        didSet {
            oneHandedRow?.alpha = oneHandedApplies ? 1 : 0.4
            oneHandedRow?.isUserInteractionEnabled = oneHandedApplies
            for button in oneHandedButtons {
                button.isEnabled = oneHandedApplies
                if oneHandedApplies { button.accessibilityTraits.remove(.notEnabled) } else { button.accessibilityTraits.insert(.notEnabled) }
            }
        }
    }
    private var oneHandedButtons: [UIButton] = []
    /// Set to the microphone key's width while that key is in the bar: the gear is then this far from the end.
    var closeInset: CGFloat = 0 { didSet { closeTrailing?.constant = -6.5 - closeInset } }
    private var closeTrailing: NSLayoutConstraint?
    private let barHeight: CGFloat
    private let scroll = UIScrollView()
    private var fullAccess: UIView?
    private var fullAccessSteps: UILabel?

    static let blue = UIColor(red: 10/255, green: 99/255, blue: 1, alpha: 1)

    /// `update` is the newer version the app found, if any. Without `oneHanded` its row is not shown.
    init(update: String? = nil, barHeight: CGFloat, mode: TypingMode, haptics: Haptics, keyPreview: Bool, nepaliDigits: Bool, purnabiramSpace: Bool = false, doubleSpacePurnabiram: Bool = true, autoCorrectEnglish: Bool = true, swipeTyping: Bool = true, numberRow: Bool = true, showLowercaseKeys: Bool = true, oneHanded: OneHanded? = nil) {
        self.mode = mode
        self.barHeight = barHeight
        super.init(frame: .zero)
        // The keys under it are hidden while it is open, so iOS's own rounded panel shows through.
        backgroundColor = .clear
        accessibilityIdentifier = "keyboard-settings"

        let title = label("Keyboard settings", size: 16, color: KeyboardColors.text)
        title.accessibilityTraits = .header
        // Close sits where the gear was, so the same spot opens and closes the panel.
        let close = UIButton(type: .custom)
        close.setImage(UIImage(systemName: "xmark"), for: .normal)
        close.setPreferredSymbolConfiguration(.init(pointSize: 16, weight: .medium), forImageIn: .normal)
        close.tintColor = KeyboardColors.secondaryText
        close.accessibilityLabel = "Close settings"
        close.addTarget(self, action: #selector(pressed), for: .touchDown)
        close.addAction(UIAction { [weak self] _ in self?.onClose() }, for: .touchUpInside)

        let content = UIStackView(arrangedSubviews: [label("Typing mode", size: 13, color: KeyboardColors.secondaryText), modePicker()])
        content.axis = .vertical
        content.spacing = 6
        content.setCustomSpacing(12, after: content.arrangedSubviews[1])
        content.addArrangedSubview(autoCorrectRow(autoCorrectEnglish))
        content.setCustomSpacing(12, after: content.arrangedSubviews.last!)
        content.addArrangedSubview(swipeTypingRow(swipeTyping))
        content.setCustomSpacing(12, after: content.arrangedSubviews.last!)
        content.addArrangedSubview(numberRowToggle(numberRow))
        // iPads get neither row: iOS plays no keyboard haptics there, and the popup is phone-only.
        if haptics != .unavailable {
            content.setCustomSpacing(12, after: content.arrangedSubviews.last!)
            content.addArrangedSubview(hapticsRow(haptics))
            content.setCustomSpacing(12, after: content.arrangedSubviews.last!)
            content.addArrangedSubview(previewRow(keyPreview))
        }
        if let oneHanded {
            content.setCustomSpacing(12, after: content.arrangedSubviews.last!)
            content.addArrangedSubview(oneHandedPicker(oneHanded))
        }
        content.setCustomSpacing(12, after: content.arrangedSubviews.last!)
        content.addArrangedSubview(showLowercaseKeysRow(showLowercaseKeys))
        content.setCustomSpacing(12, after: content.arrangedSubviews.last!)
        content.addArrangedSubview(purnabiramRow(purnabiramSpace))
        content.setCustomSpacing(12, after: content.arrangedSubviews.last!)
        content.addArrangedSubview(doubleSpaceRow(doubleSpacePurnabiram))
        content.setCustomSpacing(12, after: content.arrangedSubviews.last!)
        content.addArrangedSubview(digitsRow(nepaliDigits))
        if let update {
            let row = updateRow(update)
            content.insertArrangedSubview(row, at: 0)
            content.setCustomSpacing(12, after: row)
        }
        for view in [title, close] { view.translatesAutoresizingMaskIntoConstraints = false; addSubview(view) }
        let middle = title.centerXAnchor.constraint(equalTo: centerXAnchor), closeTrailing = close.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -6.5)
        middle.priority = .defaultHigh
        self.closeTrailing = closeTrailing
        NSLayoutConstraint.activate([
            middle,
            title.trailingAnchor.constraint(lessThanOrEqualTo: close.leadingAnchor),
            title.topAnchor.constraint(equalTo: topAnchor),
            title.heightAnchor.constraint(equalToConstant: barHeight),
            closeTrailing,
            close.topAnchor.constraint(equalTo: topAnchor),
            close.widthAnchor.constraint(equalToConstant: 44),
            close.heightAnchor.constraint(equalToConstant: barHeight)
        ])
        place(content, in: scroll)
        settings = content
    }
    private weak var settings: UIStackView?

    /// The last group, only while voice typing can be used. The switch itself is in the app.
    func addVoice(englishWords: Bool, digits: Bool, sessionOn: Bool, onEnglishWords: @escaping (Bool) -> Void, onDigits: @escaping (Bool) -> Void, onEnd: @escaping () -> Void) {
        guard let settings else { return }
        let note = label("Turn voice typing on or off in the NepType app.", size: 13, color: KeyboardColors.secondaryText)
        note.accessibilityIdentifier = "keyboard-voice-note"
        var rows: [UIView] = [label("Voice typing (Beta)", size: 13, color: KeyboardColors.secondaryText),
                              toggleRow("English words in English", isOn: englishWords, identifier: "keyboard-voice-english-words") { on, _ in onEnglishWords(on) },
                              toggleRow("Numbers as digits", isOn: digits, identifier: "keyboard-voice-digits") { on, _ in onDigits(on) }]
        if sessionOn {
            var style = UIButton.Configuration.gray()
            style.title = "End voice typing"
            style.baseForegroundColor = KeyboardColors.text
            style.baseBackgroundColor = KeyboardColors.key
            style.background.cornerRadius = 10
            let end = UIButton(configuration: style)
            end.accessibilityIdentifier = "keyboard-voice-end"
            end.heightAnchor.constraint(equalToConstant: 48).isActive = true
            end.addTarget(self, action: #selector(pressed), for: .touchDown)
            end.addAction(UIAction { [weak end] _ in end?.isHidden = true; onEnd() }, for: .touchUpInside)
            rows.append(end)
        }
        rows.append(note)
        if let last = settings.arrangedSubviews.last { settings.setCustomSpacing(12, after: last) }
        for (index, row) in rows.enumerated() {
            settings.addArrangedSubview(row)
            if index > 0 { settings.setCustomSpacing(12, after: row) }
        }
    }

    /// A page under the title bar that scrolls when the keyboard is short.
    private func place(_ content: UIView, in scroll: UIScrollView) {
        scroll.contentInsetAdjustmentBehavior = .never
        scroll.hideEdgeBlur()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        content.translatesAutoresizingMaskIntoConstraints = false
        addSubview(scroll)
        scroll.addSubview(content)
        let fill = content.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor, constant: -24)
        fill.priority = .required - 1
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: topAnchor, constant: barHeight),
            scroll.leadingAnchor.constraint(equalTo: leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: bottomAnchor),
            content.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 4),
            content.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -8),
            content.centerXAnchor.constraint(equalTo: scroll.frameLayoutGuide.centerXAnchor),
            content.widthAnchor.constraint(lessThanOrEqualToConstant: 480),
            fill
        ])
    }

    // MARK: Full Access

    /// iOS plays haptics from a keyboard only with Full Access, which only Settings can allow.
    /// Turning the switch on shows why and where, in place of the settings.
    private func showFullAccess() {
        guard fullAccess == nil else { return }
        let heading = label("Turn on haptic feedback", size: 17, color: KeyboardColors.text)
        heading.font = .systemFont(ofSize: 17, weight: .semibold)
        heading.accessibilityTraits = .header
        let why = label("NepType needs iOS's Full Access to turn haptics on. Your typing stays on your phone.", size: 14, color: KeyboardColors.secondaryText)
        let steps = label("Tap Settings → Keyboards → Allow Full Access.", size: 15, color: KeyboardColors.text)
        steps.font = .systemFont(ofSize: 15, weight: .medium)
        steps.accessibilityIdentifier = "keyboard-full-access-steps"
        fullAccessSteps = steps

        var style = UIButton.Configuration.filled()
        style.title = "Settings"
        style.baseBackgroundColor = Self.blue
        style.baseForegroundColor = .white
        style.background.cornerRadius = 10
        let open = UIButton(configuration: style)
        open.accessibilityIdentifier = "keyboard-full-access-settings"
        open.heightAnchor.constraint(equalToConstant: 44).isActive = true
        open.addTarget(self, action: #selector(pressed), for: .touchDown)
        open.addAction(UIAction { [weak self] _ in self?.onOpenSettings() }, for: .touchUpInside)
        var plain = UIButton.Configuration.plain()
        plain.title = "Not now"
        plain.baseForegroundColor = KeyboardColors.secondaryText
        let back = UIButton(configuration: plain)
        back.accessibilityIdentifier = "keyboard-full-access-not-now"
        back.heightAnchor.constraint(equalToConstant: 44).isActive = true
        back.addTarget(self, action: #selector(pressed), for: .touchDown)
        back.addAction(UIAction { [weak self] _ in self?.hideFullAccess() }, for: .touchUpInside)
        let buttons = UIStackView(arrangedSubviews: [back, open])
        buttons.distribution = .fillEqually
        buttons.spacing = 10

        let content = UIStackView(arrangedSubviews: [heading, why, steps, buttons])
        content.axis = .vertical
        content.spacing = 6
        content.setCustomSpacing(10, after: why)
        content.setCustomSpacing(14, after: steps)
        let page = UIScrollView()
        page.accessibilityIdentifier = "keyboard-full-access"
        place(content, in: page)
        scroll.isHidden = true
        fullAccess = page
        UIAccessibility.post(notification: .screenChanged, argument: heading)
    }
    private func hideFullAccess() {
        fullAccess?.removeFromSuperview()
        fullAccess = nil
        fullAccessSteps = nil
        scroll.isHidden = false
        UIAccessibility.post(notification: .screenChanged, argument: self)
    }
    /// iOS may refuse to let a keyboard open Settings, so the steps start from the Home Screen.
    func settingsDidNotOpen() {
        fullAccessSteps?.text = "Open the Settings app → Apps → NepType → Keyboards → Allow Full Access."
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func label(_ text: String, size: CGFloat, color: UIColor) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = .systemFont(ofSize: size)
        label.textColor = color
        label.numberOfLines = 0
        return label
    }

    private func modePicker() -> UIView {
        let (row, buttons) = picker(TypingMode.allCases.map { mode in (mode.name, { [weak self] in self?.choose(mode) }) })
        modes = Array(zip(TypingMode.allCases, buttons))
        showMode()
        return row
    }
    private func oneHandedPicker(_ side: OneHanded) -> UIView {
        let (row, buttons) = picker(OneHanded.allCases.map { choice in
            (choice.name, { [weak self] in if choice != side { self?.onOneHanded(choice) } })
        })
        for (choice, button) in zip(OneHanded.allCases, buttons) {
            show(button, chosen: choice == side)
            button.accessibilityLabel = "One-handed keyboard, \(choice.name)"
            button.accessibilityIdentifier = "keyboard-one-handed-\(choice.rawValue)"
        }
        let title = label("One-handed keyboard", size: 13, color: KeyboardColors.secondaryText)
        title.isAccessibilityElement = false
        let group = UIStackView(arrangedSubviews: [title, row])
        group.axis = .vertical
        group.spacing = 6
        oneHandedRow = group
        oneHandedButtons = buttons
        return group
    }
    /// Choices side by side, of which one is on.
    private func picker(_ choices: [(name: String, choose: () -> Void)]) -> (row: UIView, buttons: [UIButton]) {
        let row = UIStackView()
        row.distribution = .fillEqually
        row.backgroundColor = KeyboardColors.settingsTrack
        row.layer.cornerRadius = 10
        row.isLayoutMarginsRelativeArrangement = true
        row.directionalLayoutMargins = .init(top: 3, leading: 3, bottom: 3, trailing: 3)
        row.heightAnchor.constraint(equalToConstant: 44).isActive = true
        let buttons = choices.map { choice in
            let button = UIButton(type: .custom)
            button.setTitle(choice.name, for: .normal)
            button.setTitleColor(KeyboardColors.text, for: .normal)
            button.titleLabel?.adjustsFontSizeToFitWidth = true
            button.titleLabel?.minimumScaleFactor = 0.7
            button.layer.cornerRadius = 8
            button.addTarget(self, action: #selector(pressed), for: .touchDown)
            button.addAction(UIAction { _ in choice.choose() }, for: .touchUpInside)
            row.addArrangedSubview(button)
            return button
        }
        return (row, buttons)
    }
    private func choose(_ newMode: TypingMode) {
        guard newMode != mode else { return }
        mode = newMode
        showMode()
        onMode(newMode)
    }
    private func showMode() {
        for (choice, button) in modes { show(button, chosen: choice == mode) }
    }
    private func show(_ button: UIButton, chosen on: Bool) {
        button.backgroundColor = on ? KeyboardColors.popup : .clear
        button.titleLabel?.font = .systemFont(ofSize: 14, weight: on ? .medium : .regular)
        button.accessibilityTraits = on ? [.button, .selected] : .button
        if !button.isEnabled { button.accessibilityTraits.insert(.notEnabled) }
    }

    /// Says where the update is: iOS lets a keyboard open neither the App Store nor its app.
    private func updateRow(_ version: String) -> UIView {
        let glyph = UIImageView(image: UIImage(systemName: "arrow.down.circle.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: 20)))
        glyph.tintColor = Self.blue
        glyph.setContentHuggingPriority(.required, for: .horizontal)
        let name = label("New version \(version) available", size: 15, color: KeyboardColors.text)
        name.font = .systemFont(ofSize: 15, weight: .medium)
        let words = UIStackView(arrangedSubviews: [name, label("Open the NepType app to update.", size: 13, color: KeyboardColors.secondaryText)])
        words.axis = .vertical
        words.spacing = 1
        let row = UIStackView(arrangedSubviews: [glyph, words])
        row.alignment = .center
        row.spacing = 12
        row.backgroundColor = KeyboardColors.key
        row.layer.cornerRadius = 10
        row.isLayoutMarginsRelativeArrangement = true
        row.directionalLayoutMargins = .init(top: 8, leading: 14, bottom: 8, trailing: 14)
        row.accessibilityIdentifier = "keyboard-update"
        return row
    }

    private func hapticsRow(_ haptics: Haptics) -> UIView {
        // Without Full Access the switch stays off and explains what turns haptics on.
        toggleRow("Haptic feedback", isOn: haptics == .on, identifier: "keyboard-haptics") { [weak self] on, toggle in
            guard haptics == .needsFullAccess else { self?.onHaptics(on); return }
            toggle.setOn(false, animated: true)
            self?.showFullAccess()
        }
    }

    private func previewRow(_ preview: Bool) -> UIView {
        toggleRow("Key preview", isOn: preview, identifier: "keyboard-key-preview") { [weak self] on, _ in
            self?.onKeyPreview(on)
        }
    }

    /// Named as in iOS, where the same choice is under Accessibility.
    private func showLowercaseKeysRow(_ on: Bool) -> UIView {
        toggleRow("Show Lowercase Keys", isOn: on, identifier: "keyboard-show-lowercase-keys") { [weak self] on, _ in
            self?.onShowLowercaseKeys(on)
        }
    }

    /// Applies to English and Nepali + EN; off by default for new and existing installs.
    private func autoCorrectRow(_ on: Bool) -> UIView {
        toggleRow("Auto-correct English", isOn: on, identifier: "keyboard-auto-correct-english") { [weak self] on, _ in
            self?.onAutoCorrectEnglish(on)
        }
    }

    /// Local glide-typing switch for every mode except Traditional, on by default.
    private func swipeTypingRow(_ on: Bool) -> UIView {
        toggleRow("Swipe typing", isOn: on, identifier: "keyboard-swipe-typing") { [weak self] on, _ in
            self?.onSwipeTyping(on)
        }
    }

    /// Digit keys above the letters, on by default.
    private func numberRowToggle(_ on: Bool) -> UIView {
        toggleRow("Number row", isOn: on, identifier: "keyboard-number-row") { [weak self] on, _ in
            self?.onNumberRow(on)
        }
    }

    /// The choice applies in All Nepali. Traditional always types ०–९ and the other modes never do, so
    /// there the switch shows that, cannot be flipped, and leaves the saved choice. Choosing a mode
    /// closes the panel, so this is set once.
    private func digitsRow(_ nepaliDigits: Bool) -> UIView {
        let applies = mode == .allNepali
        return toggleRow("Nepali digits (१२३)", isOn: mode == .traditional || (applies && nepaliDigits), identifier: "keyboard-nepali-digits", inactive: !applies) { [weak self] on, _ in
            self?.onNepaliDigits(on)
        }
    }

    /// Applies in every mode that types Nepali.
    private func purnabiramRow(_ on: Bool) -> UIView {
        toggleRow("Space before ।", isOn: on, identifier: "keyboard-purnabiram-space") { [weak self] on, _ in
            self?.onPurnabiramSpace(on)
        }
    }

    /// Two Space taps write । after a Nepali word, or . after an English word.
    private func doubleSpaceRow(_ on: Bool) -> UIView {
        toggleRow("Double-space ।", isOn: on, identifier: "keyboard-double-space-purnabiram") { [weak self] on, _ in
            self?.onDoubleSpacePurnabiram(on)
        }
    }

    /// A settings card with a name and a switch.
    /// An `inactive` switch does nothing here: it is dimmed and disabled.
    private func toggleRow(_ title: String, isOn: Bool, identifier: String, inactive: Bool = false, change: @escaping (Bool, UISwitch) -> Void) -> UIView {
        let name = label(title, size: 16, color: KeyboardColors.text)
        let row = UIStackView(arrangedSubviews: [name])
        row.alignment = .center
        row.spacing = 12
        row.backgroundColor = KeyboardColors.key
        row.layer.cornerRadius = 10
        row.isLayoutMarginsRelativeArrangement = true
        row.directionalLayoutMargins = .init(top: 8, leading: 14, bottom: 8, trailing: 14)
        row.heightAnchor.constraint(greaterThanOrEqualToConstant: 48).isActive = true
        name.isAccessibilityElement = false
        let toggle = UISwitch()
        toggle.isOn = isOn
        toggle.accessibilityLabel = title
        toggle.accessibilityIdentifier = identifier
        toggle.addAction(UIAction { [weak toggle] _ in if let toggle, toggle.isEnabled { change(toggle.isOn, toggle) } }, for: .valueChanged)
        row.addArrangedSubview(toggle)
        if inactive {
            name.alpha = 0.4
            toggle.isEnabled = false
        }
        return row
    }

    @objc private func pressed() { onPress() }
}
