import UIKit

/// What this app knows about its keyboard, kept on this device.
///
/// iOS has no public "is my keyboard on" check, and reading the system's own
/// keyboard list from user defaults is outside this app's declared privacy
/// reason. Counting the public list of active input modes before and after
/// Settings shows a keyboard being added without naming any of them. It can
/// miss one that was already on, so people can always say so themselves.
final class KeyboardSetup {
    enum State: String { case notOn, on, done }

    private static let stateKey = "neptype.keyboardSetup.state"
    private static let modesKey = "neptype.keyboardSetup.modesBeforeSettings"
    private static let copiesKey = "neptype.keyboardSetup.copies"
    private static let promptsKey = "neptype.keyboardSetup.copyPrompts"
    private static let promptDayKey = "neptype.keyboardSetup.copyPromptDay"
    static let maximumPrompts = 3

    private let defaults: UserDefaults
    private let activeModes: () -> Int
    private let now: () -> Date

    init(defaults: UserDefaults = .standard,
         activeModes: @escaping () -> Int = { UITextInputMode.activeInputModes.count },
         now: @escaping () -> Date = Date.init) {
        self.defaults = defaults
        self.activeModes = activeModes
        self.now = now
    }

    var state: State { State(rawValue: defaults.string(forKey: Self.stateKey) ?? "") ?? .notOn }

    /// Progress only moves forward; a person who finished is not asked again.
    func markOn() { if state == .notOn { defaults.set(State.on.rawValue, forKey: Self.stateKey) } }
    func markDone() { defaults.set(State.done.rawValue, forKey: Self.stateKey) }

    func willOpenSettings() { defaults.set(activeModes(), forKey: Self.modesKey) }

    /// Whether a keyboard was added since Settings was opened.
    func returnedFromSettings() -> Bool {
        if state != .notOn { return true }
        guard let before = defaults.object(forKey: Self.modesKey) as? Int, activeModes() > before else { return false }
        markOn()
        return true
    }

    /// After the second copy, once a day and three times in all.
    func shouldPromptAfterCopy() -> Bool {
        guard state == .notOn else { return false }
        let copies = defaults.integer(forKey: Self.copiesKey) + 1
        defaults.set(copies, forKey: Self.copiesKey)
        let day = Int(floor(now().timeIntervalSince1970 / 86_400))
        let prompts = defaults.integer(forKey: Self.promptsKey)
        guard copies >= 2, prompts < Self.maximumPrompts, defaults.object(forKey: Self.promptDayKey) as? Int != day else { return false }
        defaults.set(prompts + 1, forKey: Self.promptsKey)
        defaults.set(day, forKey: Self.promptDayKey)
        return true
    }
}

enum SetupStyle {
    static let blue = UIColor(red: 10/255, green: 99/255, blue: 1, alpha: 1)
    static let ring = UIColor(red: 107/255, green: 163/255, blue: 1, alpha: 1)
    static let success = UIColor(red: 122/255, green: 212/255, blue: 139/255, alpha: 1)
    static let warning = UIColor(red: 240/255, green: 180/255, blue: 91/255, alpha: 1)

    static func label(_ text: String, _ style: UIFont.TextStyle, _ color: UIColor = Graphite.muted, weight: UIFont.Weight = .regular, nepali: Bool = false) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = UIFontMetrics(forTextStyle: style).scaledFont(for: .systemFont(ofSize: UIFont.preferredFont(forTextStyle: style, compatibleWith: UITraitCollection(preferredContentSizeCategory: .large)).pointSize, weight: weight))
        label.textColor = color
        label.numberOfLines = 0
        label.adjustsFontForContentSizeCategory = true
        if nepali { label.accessibilityLanguage = "ne" }
        return label
    }
    static func primary(_ english: String, _ nepali: String?, id: String) -> UIButton {
        let button = UIButton(type: .system)
        var style = UIButton.Configuration.filled()
        style.title = english
        style.subtitle = nepali
        style.titleAlignment = .center
        style.baseBackgroundColor = blue
        style.baseForegroundColor = .white
        style.background.cornerRadius = 13
        style.contentInsets = NSDirectionalEdgeInsets(top: 11, leading: 16, bottom: 11, trailing: 16)
        style.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in
            var changed = attributes
            changed.font = UIFontMetrics(forTextStyle: .headline).scaledFont(for: .systemFont(ofSize: 17, weight: .semibold))
            return changed
        }
        button.configuration = style
        button.accessibilityIdentifier = id
        button.accessibilityLabel = english
        button.heightAnchor.constraint(greaterThanOrEqualToConstant: 50).isActive = true
        return button
    }
    static func link(_ title: String, id: String) -> UIButton {
        let button = UIButton(type: .system)
        var style = UIButton.Configuration.plain()
        style.title = title
        style.baseForegroundColor = Graphite.muted
        button.configuration = style
        button.accessibilityIdentifier = id
        button.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        return button
    }
    static func stack(_ views: [UIView], spacing: CGFloat = 4, axis: NSLayoutConstraint.Axis = .vertical) -> UIStackView {
        let stack = UIStackView(arrangedSubviews: views)
        stack.axis = axis
        stack.spacing = spacing
        return stack
    }
}

/// One guided sheet: turn it on, come back, switch to it, type one word.
/// iOS owns keyboard installation and selection; this only opens the app's own
/// settings page, and never on its own.
final class KeyboardSetupViewController: UIViewController, UITextFieldDelegate {
    enum Stage { case invite, notSeen, practice, done }

    private let setup: KeyboardSetup
    private let openSettings: () -> Void
    private let onChange: () -> Void
    private(set) var stage: Stage
    private var awaitingReturn = false
    private var showsLongPath = false
    private let scroll = UIScrollView()
    private let content = UIStackView()
    private let footer = UIStackView()
    private let close = UIButton(type: .system)
    private weak var practiceField: UITextField?
    private weak var practiceHint: UILabel?

    init(setup: KeyboardSetup, openSettings: @escaping () -> Void, onChange: @escaping () -> Void = {}) {
        self.setup = setup
        self.openSettings = openSettings
        self.onChange = onChange
        stage = setup.state == .notOn ? .invite : .practice
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .pageSheet
        sheetPresentationController?.detents = [.large()]
        sheetPresentationController?.prefersGrabberVisible = true
    }
    required init?(coder: NSCoder) { fatalError("Use init(setup:openSettings:)") }

    override func viewDidLoad() {
        super.viewDidLoad()
        overrideUserInterfaceStyle = .dark
        view.backgroundColor = Graphite.background
        view.accessibilityIdentifier = "keyboard-setup-guide"
        close.setImage(UIImage(systemName: "xmark"), for: .normal)
        close.tintColor = Graphite.muted
        close.accessibilityLabel = "Close"
        close.accessibilityIdentifier = "keyboard-setup-done"
        close.addAction(UIAction { [weak self] _ in self?.finish(later: true) }, for: .touchUpInside)
        scroll.accessibilityIdentifier = "keyboard-setup-scroll"
        scroll.keyboardDismissMode = .interactive
        content.axis = .vertical
        content.spacing = 8
        footer.axis = .vertical
        footer.spacing = 2
        for item in [close, scroll, footer] { item.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(item) }
        content.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(content)
        let contentWidth = content.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor, constant: -40)
        let footerWidth = footer.widthAnchor.constraint(equalTo: view.safeAreaLayoutGuide.widthAnchor, constant: -40)
        contentWidth.priority = .init(999); footerWidth.priority = .init(999)
        NSLayoutConstraint.activate([
            close.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
            close.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -12),
            close.widthAnchor.constraint(equalToConstant: 44), close.heightAnchor.constraint(equalToConstant: 44),
            scroll.topAnchor.constraint(equalTo: close.bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: footer.topAnchor, constant: -8),
            content.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 4),
            content.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -12),
            content.leadingAnchor.constraint(greaterThanOrEqualTo: scroll.contentLayoutGuide.leadingAnchor, constant: 20),
            content.trailingAnchor.constraint(lessThanOrEqualTo: scroll.contentLayoutGuide.trailingAnchor, constant: -20),
            content.centerXAnchor.constraint(equalTo: scroll.frameLayoutGuide.centerXAnchor),
            content.widthAnchor.constraint(lessThanOrEqualToConstant: 480), contentWidth,
            footer.centerXAnchor.constraint(equalTo: view.safeAreaLayoutGuide.centerXAnchor),
            footer.widthAnchor.constraint(lessThanOrEqualToConstant: 480), footerWidth,
            footer.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor, constant: -12)
        ])
        NotificationCenter.default.addObserver(self, selector: #selector(becameActive), name: UIApplication.didBecomeActiveNotification, object: nil)
        show(stage)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if stage == .practice { practiceField?.becomeFirstResponder() }
    }

    @objc private func becameActive() {
        guard awaitingReturn else { return }
        awaitingReturn = false
        // The list of keyboards can lag the app switch by a moment.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in self?.checkReturn() }
    }
    func checkReturn() {
        guard stage == .invite || stage == .notSeen else { return }
        let found = setup.returnedFromSettings()
        AppAnalytics.shared.capture(found ? .setupKeyboardSeen : .setupKeyboardNotSeen)
        onChange()
        show(found ? .practice : .notSeen)
    }

    private func goToSettings() {
        setup.willOpenSettings()
        awaitingReturn = true
        openSettings()
    }
    private func alreadyOn() {
        setup.markOn()
        onChange()
        show(.practice)
    }
    private func finish(later: Bool) {
        if later, stage == .invite { AppAnalytics.shared.capture(.setupLater) }
        dismiss(animated: true)
    }

    // MARK: Screens

    private func show(_ next: Stage) {
        stage = next
        for stack in [content, footer] { for item in stack.arrangedSubviews { item.removeFromSuperview() } }
        switch next {
        case .invite: showInvite()
        case .notSeen: showNotSeen()
        case .practice: showPractice()
        case .done: showDone()
        }
        scroll.setContentOffset(.zero, animated: false)
        UIAccessibility.post(notification: .screenChanged, argument: content.arrangedSubviews.first { $0.accessibilityTraits.contains(.header) })
    }

    private func heading(_ english: String, _ nepali: String) {
        let title = SetupStyle.label(english, .title1, Graphite.ink, weight: .bold)
        title.accessibilityTraits.insert(.header)
        content.addArrangedSubview(title)
        content.addArrangedSubview(SetupStyle.label(nepali, .body, nepali: true))
    }

    private func showInvite() {
        let bubbleText = SetupStyle.label("नमस्ते", .title1, .white, weight: .medium, nepali: true)
        let bubble = UIView()
        bubble.backgroundColor = SetupStyle.blue
        bubble.layer.cornerRadius = 18
        bubbleText.translatesAutoresizingMaskIntoConstraints = false
        bubble.addSubview(bubbleText)
        NSLayoutConstraint.activate([
            bubbleText.leadingAnchor.constraint(equalTo: bubble.leadingAnchor, constant: 18), bubbleText.trailingAnchor.constraint(equalTo: bubble.trailingAnchor, constant: -18),
            bubbleText.topAnchor.constraint(equalTo: bubble.topAnchor, constant: 10), bubbleText.bottomAnchor.constraint(equalTo: bubble.bottomAnchor, constant: -10)
        ])
        let sample = SetupStyle.stack([SetupStyle.label("namaste", .callout), bubble])
        sample.alignment = .trailing
        sample.isAccessibilityElement = true
        sample.accessibilityLabel = "Typing namaste becomes नमस्ते"
        content.addArrangedSubview(sample)
        content.setCustomSpacing(16, after: sample)
        heading("Type Nepali in every app", "सबै एपमा नेपाली लेख्नुहोस्")
        if let last = content.arrangedSubviews.last { content.setCustomSpacing(18, after: last) }
        addSteps(title: "Two taps in Settings, then come back here", nepali: "सेटिङमा दुई ठाउँ थिच्नुहोस्, अनि यहाँ फर्कनुहोस्")
        content.addArrangedSubview(SetupStyle.label("Works offline. No Full Access needed.", .footnote))
        let turnOn = SetupStyle.primary("Turn on keyboard", "किबोर्ड अन गर्नुहोस्", id: "keyboard-setup-settings")
        turnOn.accessibilityHint = "Opens NepType settings."
        turnOn.addAction(UIAction { [weak self] _ in self?.goToSettings() }, for: .touchUpInside)
        let on = SetupStyle.link("It's already on", id: "keyboard-setup-already-on")
        on.addAction(UIAction { [weak self] _ in self?.alreadyOn() }, for: .touchUpInside)
        let later = SetupStyle.link("Later / पछि", id: "keyboard-setup-later")
        later.addAction(UIAction { [weak self] _ in self?.finish(later: true) }, for: .touchUpInside)
        let links = SetupStyle.stack([on, later], axis: .horizontal)
        links.distribution = .fillEqually
        footer.addArrangedSubview(turnOn)
        footer.addArrangedSubview(links)
    }

    private func showNotSeen() {
        let icon = UIImageView(image: UIImage(systemName: "keyboard.badge.ellipsis"))
        icon.tintColor = SetupStyle.warning
        icon.contentMode = .left
        icon.preferredSymbolConfiguration = .init(pointSize: 28)
        content.addArrangedSubview(icon)
        heading("Not on yet", "अझै अन भएको छैन")
        if let last = content.arrangedSubviews.last { content.setCustomSpacing(18, after: last) }
        addSteps(title: "In Settings", nepali: "सेटिङमा")
        content.addArrangedSubview(SetupStyle.label("Turned it on before? Choose It's already on.", .footnote))
        let path = SetupStyle.label("Or go to Settings → General → Keyboard → Keyboards → Add New Keyboard, then choose NepType.", .callout, Graphite.ink)
        path.accessibilityIdentifier = "keyboard-setup-long-path"
        path.isHidden = !showsLongPath
        content.addArrangedSubview(path)
        let help = SetupStyle.link("Can't find Keyboards?", id: "keyboard-setup-help")
        help.isHidden = showsLongPath
        help.addAction(UIAction { [weak self, weak path, weak help] _ in
            self?.showsLongPath = true
            path?.isHidden = false
            help?.isHidden = true
            UIAccessibility.post(notification: .layoutChanged, argument: path)
        }, for: .touchUpInside)
        let open = SetupStyle.primary("Open Settings", "सेटिङ खोल्नुहोस्", id: "keyboard-setup-settings")
        open.addAction(UIAction { [weak self] _ in self?.goToSettings() }, for: .touchUpInside)
        let on = SetupStyle.link("It's already on", id: "keyboard-setup-already-on")
        on.addAction(UIAction { [weak self] _ in self?.alreadyOn() }, for: .touchUpInside)
        content.addArrangedSubview(help)
        footer.addArrangedSubview(open)
        footer.addArrangedSubview(on)
    }

    private func showPractice() {
        AppAnalytics.shared.capture(.practiceStarted)
        let check = UIImageView(image: UIImage(systemName: "checkmark.circle.fill"))
        check.tintColor = SetupStyle.success
        check.setContentHuggingPriority(.required, for: .horizontal)
        let status = SetupStyle.stack([check, SetupStyle.label("Keyboard is on", .callout, SetupStyle.success)], spacing: 8, axis: .horizontal)
        content.addArrangedSubview(status)
        heading("Now switch to it", "अब NepType छान्नुहोस्")
        if let last = content.arrangedSubviews.last { content.setCustomSpacing(16, after: last) }
        let field = UITextField()
        field.placeholder = "namaste"
        field.attributedPlaceholder = NSAttributedString(string: "Type namaste, then space", attributes: [.foregroundColor: Graphite.muted])
        field.font = .preferredFont(forTextStyle: .title3)
        field.adjustsFontForContentSizeCategory = true
        field.textColor = Graphite.ink
        field.backgroundColor = Graphite.surface
        field.layer.cornerRadius = 12
        field.layer.borderWidth = 1.5
        field.layer.borderColor = SetupStyle.ring.cgColor
        field.autocorrectionType = .no
        field.autocapitalizationType = .none
        field.spellCheckingType = .no
        field.returnKeyType = .done
        field.accessibilityLabel = "Practice field"
        field.accessibilityIdentifier = "keyboard-setup-practice"
        let padding = UIView(frame: CGRect(x: 0, y: 0, width: 14, height: 1))
        field.leftView = padding
        field.leftViewMode = .always
        field.heightAnchor.constraint(greaterThanOrEqualToConstant: 52).isActive = true
        field.delegate = self
        field.addTarget(self, action: #selector(practiceChanged(_:)), for: .editingChanged)
        content.addArrangedSubview(field)
        practiceField = field
        let globe = UIImageView(image: UIImage(systemName: "globe"))
        globe.tintColor = Graphite.ink
        globe.preferredSymbolConfiguration = .init(pointSize: 22)
        globe.contentMode = .center
        globe.backgroundColor = Graphite.line
        globe.layer.cornerRadius = 8
        globe.layer.borderWidth = 2
        globe.layer.borderColor = SetupStyle.ring.cgColor
        globe.clipsToBounds = true
        NSLayoutConstraint.activate([globe.widthAnchor.constraint(equalToConstant: 46), globe.heightAnchor.constraint(equalToConstant: 46)])
        let hint = SetupStyle.label("Hold the globe or emoji key on the keyboard and choose NepType.", .callout, Graphite.ink)
        let nepali = SetupStyle.label("ग्लोब थिचिराख्नुहोस् र NepType छान्नुहोस्", .callout, nepali: true)
        practiceHint = hint
        let row = SetupStyle.stack([globe, SetupStyle.stack([hint, nepali])], spacing: 12, axis: .horizontal)
        row.alignment = .center
        content.addArrangedSubview(row)
        let skip = SetupStyle.link("Finish later", id: "keyboard-setup-finish-later")
        skip.addAction(UIAction { [weak self] _ in self?.finish(later: false) }, for: .touchUpInside)
        let off = SetupStyle.link("NepType isn't in the list", id: "keyboard-setup-not-listed")
        off.addAction(UIAction { [weak self] _ in self?.view.endEditing(true); self?.showsLongPath = true; self?.show(.notSeen) }, for: .touchUpInside)
        let links = SetupStyle.stack([off, skip], axis: .horizontal)
        footer.addArrangedSubview(links)
        links.distribution = .fillProportionally
        if view.window != nil { field.becomeFirstResponder() }
    }

    private func showDone() {
        view.endEditing(true)
        let word = SetupStyle.label("नमस्ते", .largeTitle, Graphite.ink, weight: .medium, nepali: true)
        word.textAlignment = .center
        let check = UIImageView(image: UIImage(systemName: "checkmark.circle.fill"))
        check.tintColor = SetupStyle.success
        check.contentMode = .center
        check.preferredSymbolConfiguration = .init(pointSize: 44)
        let title = SetupStyle.label("You're set", .title1, Graphite.ink, weight: .bold)
        title.accessibilityTraits.insert(.header)
        let nepali = SetupStyle.label("तयार भयो", .title3, nepali: true)
        let detail = SetupStyle.label("Use NepType in Messages, Notes, and your other apps.", .body)
        for label in [title, nepali, detail] { label.textAlignment = .center }
        content.addArrangedSubview(UIView())
        content.setCustomSpacing(40, after: content.arrangedSubviews[0])
        for item in [check, word, title, nepali, detail] { content.addArrangedSubview(item) }
        let start = SetupStyle.primary("Start typing", "लेख्न सुरु गर्नुहोस्", id: "keyboard-setup-finish")
        start.addAction(UIAction { [weak self] _ in self?.finish(later: false) }, for: .touchUpInside)
        footer.addArrangedSubview(start)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        if !UIAccessibility.isReduceMotionEnabled {
            word.transform = CGAffineTransform(scaleX: 0.6, y: 0.6)
            UIView.animate(withDuration: 0.5, delay: 0, usingSpringWithDamping: 0.55, initialSpringVelocity: 0) { word.transform = .identity }
        }
    }

    /// Drawn steps. Setting names stay in English because that is what iOS shows.
    private func addSteps(title: String, nepali: String) {
        let header = SetupStyle.label(title, .callout, Graphite.ink)
        content.addArrangedSubview(header)
        content.addArrangedSubview(SetupStyle.label(nepali, .callout, nepali: true))
        let arrow = UIImageView(image: UIImage(systemName: "chevron.right"))
        arrow.tintColor = Graphite.muted
        let toggle = UISwitch()
        toggle.isOn = true
        toggle.isUserInteractionEnabled = false
        toggle.isAccessibilityElement = false
        content.addArrangedSubview(step(1, "Keyboards", arrow, "Step 1. Tap Keyboards."))
        content.addArrangedSubview(step(2, "NepType", toggle, "Step 2. Turn on NepType."))
    }
    private func step(_ number: Int, _ name: String, _ accessory: UIView, _ spoken: String) -> UIView {
        let text = SetupStyle.label("\(number).  \(name)", .headline, Graphite.ink, weight: .semibold)
        accessory.setContentHuggingPriority(.required, for: .horizontal)
        accessory.setContentCompressionResistancePriority(.required, for: .horizontal)
        let row = SetupStyle.stack([text, accessory], spacing: 8, axis: .horizontal)
        row.alignment = .center
        row.isLayoutMarginsRelativeArrangement = true
        row.layoutMargins = UIEdgeInsets(top: 8, left: 14, bottom: 8, right: 14)
        row.backgroundColor = Graphite.surface
        row.layer.cornerRadius = 12
        row.layer.borderWidth = 2
        row.layer.borderColor = SetupStyle.ring.cgColor
        row.heightAnchor.constraint(greaterThanOrEqualToConstant: 50).isActive = true
        row.isAccessibilityElement = true
        row.accessibilityLabel = spoken
        return row
    }

    // MARK: Practice

    @objc private func practiceChanged(_ field: UITextField) {
        let text = field.text ?? ""
        // Nepali letters arriving is the best public sign of a Nepali keyboard.
        if text.unicodeScalars.contains(where: { (0x0900...0x097F).contains($0.value) }) {
            setup.markDone()
            AppAnalytics.shared.capture(.practiceCompleted)
            onChange()
            // Let the keyboard finish the word before the field goes away.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in if self?.stage == .practice { self?.show(.done) } }
        } else if text.hasSuffix(" ") {
            practiceHint?.text = "That was another keyboard. Hold the globe or emoji key and choose NepType."
        }
    }
    func textFieldShouldReturn(_ textField: UITextField) -> Bool { false }
}

/// Offered after copying, when the keyboard would have saved the work.
final class CopyPromptView: UIView {
    init(turnOn: @escaping () -> Void, dismiss: @escaping () -> Void) {
        super.init(frame: .zero)
        accessibilityIdentifier = "copy-prompt"
        backgroundColor = UIColor(white: 48/255, alpha: 1)
        layer.cornerRadius = 16
        layer.borderWidth = 1
        layer.borderColor = UIColor(white: 90/255, alpha: 1).cgColor
        let button = SetupStyle.primary("Turn on keyboard", nil, id: "copy-prompt-turn-on")
        button.addAction(UIAction { _ in turnOn() }, for: .touchUpInside)
        let notNow = SetupStyle.link("Not now", id: "copy-prompt-not-now")
        notNow.addAction(UIAction { _ in dismiss() }, for: .touchUpInside)
        let title = SetupStyle.label("Skip copying next time", .headline, Graphite.ink, weight: .semibold)
        title.accessibilityTraits.insert(.header)
        let stack = SetupStyle.stack([title, SetupStyle.label("कपी नगरी सिधै लेख्नुहोस्", .callout, nepali: true), button, notNow])
        stack.setCustomSpacing(12, after: stack.arrangedSubviews[1])
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16), stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 14), stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -6)
        ])
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}
