import UIKit

/// What this app knows about its keyboard, kept on this device.
///
/// iOS has no public "is my keyboard on" check, and reading the system's own
/// keyboard list from user defaults is outside this app's declared privacy
/// reason. Counting the public list of active input modes before and after
/// Settings shows a keyboard being added without naming any of them. The same
/// count is remembered while NepType is known to be off (first launch) and when
/// it is known to be on (a count rise, or Nepali typed in practice), so a later
/// count can be compared with both. It can miss a keyboard that was turned on
/// before the first launch, so people can always say so themselves.
final class KeyboardSetup {
    enum State: String { case notOn, on, done }

    private static let stateKey = "neptype.keyboardSetup.state"
    private static let closedKey = "neptype.keyboardSetup.closed"
    private static let modesKey = "neptype.keyboardSetup.modesBeforeSettings"
    private static let copiesKey = "neptype.keyboardSetup.copies"
    private static let promptsKey = "neptype.keyboardSetup.copyPrompts"
    private static let promptDayKey = "neptype.keyboardSetup.copyPromptDay"
    private static let offModesKey = "neptype.keyboardSetup.modesWhileOff"
    private static let onModesKey = "neptype.keyboardSetup.modesWhileOn"
    private static let practiceFailedKey = "neptype.keyboardSetup.practiceFailed"
    private static let resumeCountKey = "neptype.keyboardSetup.resumeOffers"
    private static let resumeDayKey = "neptype.keyboardSetup.resumeOfferDay"
    private static let opensKey = "neptype.app.opens"
    private static let keyTapsKey = "neptype.keyboardSetup.keyTapsOffered"
    private static let surveyKey = "neptype.acquisitionSurvey.shown"
    static let maximumPrompts = 3
    static let maximumResumeOffers = 3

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
    func markDone() {
        defaults.set(State.done.rawValue, forKey: Self.stateKey)
        // Nepali arrived from the keyboard, so today's count includes NepType.
        defaults.set(activeModes(), forKey: Self.onModesKey)
        defaults.set(false, forKey: Self.practiceFailedKey)
    }

    private var day: Int { Int(floor(now().timeIntervalSince1970 / 86_400)) }
    private func count(_ key: String) -> Int? { defaults.object(forKey: key) as? Int }

    /// Remembers the keyboard count while NepType is surely off (before any setup)
    /// or surely on (setup finished on an earlier version). Safe to call often.
    func recordBaseline() {
        switch state {
        case .notOn where count(Self.offModesKey) == nil: defaults.set(activeModes(), forKey: Self.offModesKey)
        case .done where count(Self.onModesKey) == nil: defaults.set(activeModes(), forKey: Self.onModesKey)
        default: break
        }
    }

    /// Best public guess at whether NepType is turned on right now. A count at or
    /// above the one seen while it was on, or above the one seen while it was off,
    /// means yes. Removing another keyboard can hide it, and swapping NepType for
    /// another keyboard can fake it, so this gates help, never the keyboard itself.
    var keyboardDetected: Bool {
        recordBaseline()
        let current = activeModes()
        if let on = count(Self.onModesKey) { return current >= on }
        let off = [count(Self.offModesKey), state == .notOn ? count(Self.modesKey) : nil].compactMap { $0 }.min()
        guard let off, current > off else { return false }
        defaults.set(current, forKey: Self.onModesKey)
        markOn()
        return true
    }

    /// Practice was left without Nepali arriving.
    var practiceFailed: Bool { defaults.bool(forKey: Self.practiceFailedKey) }
    func markPracticeFailed() { if state != .done { defaults.set(true, forKey: Self.practiceFailedKey) } }

    /// Counts app opens (launches and returns after a long break) for the prompts below.
    @discardableResult func registerOpen() -> Int {
        let opens = defaults.integer(forKey: Self.opensKey) + 1
        defaults.set(opens, forKey: Self.opensKey)
        return opens
    }
    var opens: Int { defaults.integer(forKey: Self.opensKey) }

    /// Unfinished setup that the person did not turn down, or practice that failed.
    var resumeEligible: Bool { state != .done && (!wasClosed || practiceFailed) }

    /// Offer to continue setup at most once per UTC day and three times in all.
    func claimResumeOffer() -> Bool {
        let offers = defaults.integer(forKey: Self.resumeCountKey)
        guard resumeEligible, opens >= 2, offers < Self.maximumResumeOffers,
              count(Self.resumeDayKey) != day else { return false }
        defaults.set(offers + 1, forKey: Self.resumeCountKey)
        defaults.set(day, forKey: Self.resumeDayKey)
        return true
    }

    /// "How did you hear about NepType?" once: after setup is done, or from the second open.
    func claimSurvey() -> Bool {
        guard !defaults.bool(forKey: Self.surveyKey), state == .done || opens >= 2 else { return false }
        defaults.set(true, forKey: Self.surveyKey)
        return true
    }

    /// Haptic feedback is offered once, at the end of the guide; settings keeps the switch.
    func claimKeyTapsOffer() -> Bool {
        guard !defaults.bool(forKey: Self.keyTapsKey) else { return false }
        defaults.set(true, forKey: Self.keyTapsKey)
        return true
    }

    /// Closing the guide unfinished means not now: the guide and the resume alert stop
    /// opening by themselves, but the pad keeps its setup button until setup is done.
    var wasClosed: Bool { defaults.bool(forKey: Self.closedKey) }
    func markClosed() { defaults.set(true, forKey: Self.closedKey) }
    var showsBanner: Bool { state != .done }

    func willOpenSettings() { defaults.set(activeModes(), forKey: Self.modesKey) }

    /// Whether a keyboard was added since Settings was opened.
    func returnedFromSettings() -> Bool {
        if state != .notOn { return true }
        guard let before = defaults.object(forKey: Self.modesKey) as? Int, activeModes() > before else { return false }
        defaults.set(activeModes(), forKey: Self.onModesKey)
        markOn()
        return true
    }

    /// After the second copy, once a day and three times in all.
    func shouldPromptAfterCopy() -> Bool {
        guard state == .notOn else { return false }
        let copies = defaults.integer(forKey: Self.copiesKey) + 1
        defaults.set(copies, forKey: Self.copiesKey)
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

/// One guided sheet: turn it on, come back, see how to switch to it.
/// iOS owns keyboard installation and selection; this only opens the app's own
/// settings page, and never on its own.
final class KeyboardSetupViewController: UIViewController, UITextFieldDelegate {
    /// `blocked`: "It's already on" was tapped but the keyboard cannot be seen.
    /// `demo`: how to switch to NepType in any app. `practice` is optional, from there.
    /// `keyTaps`: the optional last step, haptic feedback.
    enum Stage { case invite, notSeen, blocked, demo, practice, done, keyTaps }

    private let setup: KeyboardSetup
    private let keyTaps: KeyTapSettings
    private let openSettings: () -> Void
    private let onChange: () -> Void
    private let onDismiss: () -> Void
    private(set) var stage: Stage
    private var awaitingReturn = false
    private var showsLongPath = false
    /// Whether practice was reached because the keyboard was seen, not on the person's word alone.
    private var keyboardSeen: Bool
    private var practiceActive = false
    private var practiceSucceeded = false
    private var otherKeyboardLogged = false
    private let scroll = UIScrollView()
    private let content = UIStackView()
    private let footer = UIStackView()
    private let close = UIButton(type: .system)
    private weak var practiceField: UITextField?
    private weak var practiceHint: UILabel?

    init(setup: KeyboardSetup, keyTaps: KeyTapSettings = KeyTapSettings(), openSettings: @escaping () -> Void, onChange: @escaping () -> Void = {},
         onDismiss: @escaping () -> Void = {}) {
        self.setup = setup
        self.keyTaps = keyTaps
        self.openSettings = openSettings
        self.onChange = onChange
        self.onDismiss = onDismiss
        keyboardSeen = setup.state != .notOn
        stage = setup.state == .notOn ? .invite : .demo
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
        NotificationCenter.default.addObserver(self, selector: #selector(keyboardChanged), name: UITextInputMode.currentInputModeDidChangeNotification, object: nil)
        show(stage)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if stage == .practice { practiceField?.becomeFirstResponder() }
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        guard isBeingDismissed else { return }
        if stage == .practice { leavePractice() }
        setup.markClosed()
        onChange()
        onDismiss()
    }

    @objc private func becameActive() {
        // The list of keyboards can lag the app switch by a moment.
        if awaitingReturn {
            awaitingReturn = false
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in self?.checkReturn() }
        } else if stage == .notSeen || stage == .blocked {
            // Turned on from the Settings app directly, without the button.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in self?.checkQuietly() }
        }
    }
    func checkReturn() {
        guard stage == .invite || stage == .notSeen || stage == .blocked else { return }
        let found = setup.returnedFromSettings()
        AppAnalytics.shared.capture(found ? .setupKeyboardSeen : .setupKeyboardNotSeen)
        onChange()
        keyboardSeen = found
        show(found ? .demo : .notSeen)
    }
    func checkQuietly() {
        guard stage == .notSeen || stage == .blocked, setup.keyboardDetected else { return }
        AppAnalytics.shared.capture(.setupKeyboardSeen)
        onChange()
        keyboardSeen = true
        show(.demo)
    }

    private func goToSettings() {
        setup.willOpenSettings()
        awaitingReturn = true
        openSettings()
    }
    /// Practice can only succeed with the keyboard on, so a tap is checked first.
    /// The check can miss a keyboard turned on before the first launch, so the
    /// blocked screen still lets people try.
    func alreadyOn() {
        if setup.keyboardDetected {
            onChange()
            keyboardSeen = true
            show(.demo)
        } else {
            AppAnalytics.shared.capture(.practiceBlockedNotEnabled)
            show(.blocked)
        }
    }
    private func finish(later: Bool) {
        if later, stage == .invite { AppAnalytics.shared.capture(.setupLater) }
        dismiss(animated: true)
    }

    // MARK: Screens

    private func show(_ next: Stage) {
        if stage == .practice, next != .practice { leavePractice() }
        stage = next
        for stack in [content, footer] { for item in stack.arrangedSubviews { item.removeFromSuperview() } }
        switch next {
        case .invite: showInvite()
        case .notSeen: showNotSeen(blocked: false)
        case .blocked: showNotSeen(blocked: true)
        case .demo: showDemo()
        case .practice: showPractice()
        case .done: showDone()
        case .keyTaps: showKeyTaps()
        }
        scroll.setContentOffset(.zero, animated: false)
        UIAccessibility.post(notification: .screenChanged, argument: content.arrangedSubviews.first { $0.accessibilityTraits.contains(.header) })
    }

    private func heading(_ text: String, _ detail: String) {
        let title = SetupStyle.label(text, .title1, Graphite.ink, weight: .bold)
        title.accessibilityTraits.insert(.header)
        content.addArrangedSubview(title)
        content.addArrangedSubview(SetupStyle.label(detail, .body))
    }

    private func showInvite() {
        heading("Turn on NepType", "Three taps in Settings, then come back here.")
        content.setCustomSpacing(16, after: content.arrangedSubviews[1])
        addSteps()
        let turnOn = SetupStyle.primary("Open Settings", nil, id: "keyboard-setup-settings")
        turnOn.accessibilityHint = "Opens NepType settings."
        turnOn.addAction(UIAction { [weak self] _ in self?.goToSettings() }, for: .touchUpInside)
        let on = SetupStyle.link("It's already on", id: "keyboard-setup-already-on")
        on.addAction(UIAction { [weak self] _ in self?.alreadyOn() }, for: .touchUpInside)
        let later = SetupStyle.link("Later", id: "keyboard-setup-later")
        later.addAction(UIAction { [weak self] _ in self?.finish(later: true) }, for: .touchUpInside)
        let links = SetupStyle.stack([on, later], axis: .horizontal)
        links.distribution = .fillEqually
        footer.addArrangedSubview(turnOn)
        footer.addArrangedSubview(links)
    }

    private func showNotSeen(blocked: Bool) {
        if blocked {
            heading("NepType isn't on yet", "We can't find it in your keyboards. Turn it on in Settings, then come back.")
        } else {
            heading("Not on yet", "Follow these three taps. If you already turned it on, choose It's already on.")
        }
        content.setCustomSpacing(16, after: content.arrangedSubviews[1])
        addSteps()
        let path = SetupStyle.label("Or open the Settings app and go to Settings → General → Keyboard → Keyboards → Add New Keyboard, then choose NepType.", .callout, Graphite.ink)
        path.accessibilityIdentifier = "keyboard-setup-long-path"
        path.isHidden = !showsLongPath
        content.addArrangedSubview(path)
        let help = SetupStyle.link("I can't find it", id: "keyboard-setup-help")
        help.isHidden = showsLongPath
        help.addAction(UIAction { [weak self, weak path, weak help] _ in
            self?.showsLongPath = true
            path?.isHidden = false
            help?.isHidden = true
            UIAccessibility.post(notification: .layoutChanged, argument: path)
        }, for: .touchUpInside)
        let open = SetupStyle.primary("Open Settings", nil, id: "keyboard-setup-settings")
        open.addAction(UIAction { [weak self] _ in self?.goToSettings() }, for: .touchUpInside)
        let on: UIButton
        if blocked {
            on = SetupStyle.link("Try it anyway", id: "keyboard-setup-try-anyway")
            on.addAction(UIAction { [weak self] _ in self?.keyboardSeen = false; self?.show(.demo) }, for: .touchUpInside)
        } else {
            on = SetupStyle.link("It's already on", id: "keyboard-setup-already-on")
            on.addAction(UIAction { [weak self] _ in self?.alreadyOn() }, for: .touchUpInside)
        }
        content.addArrangedSubview(help)
        footer.addArrangedSubview(open)
        footer.addArrangedSubview(on)
    }

    /// The last step for most people: the keyboard works in every app, and this is
    /// how to reach it. Typing a word here is offered, never required.
    private func showDemo() {
        view.endEditing(true)
        if keyboardSeen { addKeyboardIsOn() }
        heading(keyboardSeen ? "You can now type in any app" : "Switch to NepType", "Hold the globe key, then choose NepType.")
        if let last = content.arrangedSubviews.last { content.setCustomSpacing(16, after: last) }
        let demo = SwitchDemoView()
        demo.accessibilityIdentifier = "keyboard-setup-switch-demo"
        content.addArrangedSubview(demo)
        content.setCustomSpacing(14, after: demo)
        content.addArrangedSubview(SetupStyle.label("No globe key? Hold the emoji key instead.", .callout))
        let done = SetupStyle.primary("Done", nil, id: "keyboard-setup-demo-finish")
        done.addAction(UIAction { [weak self] _ in self?.finishOrOfferKeyTaps() }, for: .touchUpInside)
        let tryIt = SetupStyle.link("Try it here", id: "keyboard-setup-demo-try")
        tryIt.accessibilityHint = "Opens a practice field."
        tryIt.addAction(UIAction { [weak self] _ in self?.show(.practice) }, for: .touchUpInside)
        footer.addArrangedSubview(done)
        footer.addArrangedSubview(tryIt)
    }

    private func addKeyboardIsOn() {
        let check = UIImageView(image: UIImage(systemName: "checkmark.circle.fill"))
        check.tintColor = SetupStyle.success
        check.setContentHuggingPriority(.required, for: .horizontal)
        content.addArrangedSubview(SetupStyle.stack([check, SetupStyle.label("Keyboard is on", .callout, SetupStyle.success)], spacing: 8, axis: .horizontal))
    }

    /// Leaving practice without Nepali arriving, by any route, counts once.
    private func leavePractice() {
        guard practiceActive else { return }
        practiceActive = false
        guard !practiceSucceeded else { return }
        AppAnalytics.shared.capture(.practiceLeft)
        setup.markPracticeFailed()
    }

    private func showPractice() {
        AppAnalytics.shared.capture(.practiceStarted)
        practiceActive = true
        practiceSucceeded = false
        otherKeyboardLogged = false
        if keyboardSeen { addKeyboardIsOn() }
        heading("Now switch to it", "Hold the globe key, then choose NepType.")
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
        content.addArrangedSubview(SetupPicture.switcher())
        let hint = SetupStyle.label("No globe? Hold the emoji key instead.", .callout)
        practiceHint = hint
        content.addArrangedSubview(hint)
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
        let detail = SetupStyle.label("Use NepType in Messages, Notes, and your other apps.", .body)
        for label in [title, detail] { label.textAlignment = .center }
        content.addArrangedSubview(UIView())
        content.setCustomSpacing(40, after: content.arrangedSubviews[0])
        for item in [check, word, title, detail] { content.addArrangedSubview(item) }
        let start = SetupStyle.primary("Start typing", nil, id: "keyboard-setup-finish")
        start.addAction(UIAction { [weak self] _ in self?.finishOrOfferKeyTaps() }, for: .touchUpInside)
        footer.addArrangedSubview(start)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        if !UIAccessibility.isReduceMotionEnabled {
            word.transform = CGAffineTransform(scaleX: 0.6, y: 0.6)
            UIView.animate(withDuration: 0.5, delay: 0, usingSpringWithDamping: 0.55, initialSpringVelocity: 0) { word.transform = .identity }
        }
    }

    private func finishOrOfferKeyTaps() {
        guard KeyTapsRow.isSupported, keyTaps.access == .off, setup.claimKeyTapsOffer() else { finish(later: false); return }
        show(.keyTaps)
    }

    /// iOS plays haptics from a keyboard only with Full Access, which the person has to
    /// allow in Settings. Typing never needs it, so this step can always be skipped.
    private func showKeyTaps() {
        view.endEditing(true)
        heading("Turn on haptic feedback on the keyboard (optional)", "Turn on Allow Full Access to enable haptic feedback.")
        if let last = content.arrangedSubviews.last { content.setCustomSpacing(16, after: last) }
        content.addArrangedSubview(SetupStyle.label("In Settings: Keyboards → Allow Full Access", .headline, Graphite.ink, weight: .semibold))
        if let last = content.arrangedSubviews.last { content.setCustomSpacing(16, after: last) }
        content.addArrangedSubview(SetupStyle.label(KeyTapsRow.privacy, .body))
        if let last = content.arrangedSubviews.last { content.setCustomSpacing(16, after: last) }
        content.addArrangedSubview(SetupStyle.label("You can turn this on later in NepType's settings.", .body))
        let open = SetupStyle.primary("Open Settings", nil, id: "keyboard-setup-key-taps-settings")
        let skip = SetupStyle.link("Not now", id: "keyboard-setup-key-taps-skip")
        open.addAction(UIAction { [weak self, weak skip] _ in
            guard let self else { return }
            self.keyTaps.askedForAccess()
            self.openSettings()
            skip?.configuration?.title = "Done"
        }, for: .touchUpInside)
        skip.addAction(UIAction { [weak self] _ in self?.finish(later: false) }, for: .touchUpInside)
        footer.addArrangedSubview(open)
        footer.addArrangedSubview(skip)
    }

    /// iOS decides where the settings link lands: usually NepType's own page, but
    /// sometimes the list of apps, so the list is a step that can be skipped.
    private func addSteps() {
        addStep(1, "Tap NepType", "Skip this if you don't see a list of apps.", SetupPicture.appList())
        addStep(2, "Tap Keyboards", nil, SetupPicture.settingsPage())
        addStep(3, "Turn on NepType", nil, SetupPicture.toggle())
    }
    private func addStep(_ number: Int, _ title: String, _ note: String?, _ picture: UIView) {
        let badge = SetupStyle.label(String(number), .headline, .white, weight: .bold)
        badge.textAlignment = .center
        badge.backgroundColor = SetupStyle.blue
        badge.layer.cornerRadius = 15
        badge.clipsToBounds = true
        NSLayoutConstraint.activate([badge.widthAnchor.constraint(equalToConstant: 30), badge.heightAnchor.constraint(equalToConstant: 30)])
        var texts: [UIView] = [SetupStyle.label(title, .headline, Graphite.ink, weight: .semibold)]
        if let note { texts.append(SetupStyle.label(note, .footnote)) }
        let line = SetupStyle.stack([badge, SetupStyle.stack(texts, spacing: 1)], spacing: 12, axis: .horizontal)
        line.alignment = .center
        line.isAccessibilityElement = true
        line.accessibilityLabel = "Step \(number). \(title)." + (note.map { " " + $0 } ?? "")
        content.addArrangedSubview(line)
        content.setCustomSpacing(8, after: line)
        content.addArrangedSubview(picture)
        content.setCustomSpacing(18, after: picture)
    }

    // MARK: Practice

    @objc private func practiceChanged(_ field: UITextField) {
        let text = field.text ?? ""
        // Nepali letters arriving is the best public sign of a Nepali keyboard.
        if text.unicodeScalars.contains(where: { (0x0900...0x097F).contains($0.value) }) {
            guard !practiceSucceeded else { return }
            practiceSucceeded = true
            setup.markDone()
            AppAnalytics.shared.capture(.practiceCompleted)
            onChange()
            // Let the keyboard finish the word before the field goes away.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                guard let self, self.stage == .practice else { return }
                self.show(.done)
            }
        } else if text.hasSuffix(" ") {
            practiceHint?.text = "That was another keyboard. Hold the globe or emoji key, choose NepType, then type namaste again."
            // Leave the word long enough to be seen, and leave anything typed since.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self, weak field] in
                guard let self, let field, self.stage == .practice, !self.practiceSucceeded, field.text == text else { return }
                field.text = ""
            }
            if !otherKeyboardLogged {
                otherKeyboardLogged = true
                AppAnalytics.shared.capture(.practiceOtherKeyboard)
            }
        }
    }
    /// iOS says that the keyboard changed, not which one is in use now, so Roman
    /// letters left by the last one are cleared and the hint fits any keyboard.
    @objc private func keyboardChanged() {
        guard stage == .practice, !practiceSucceeded, let field = practiceField, field.text?.isEmpty == false else { return }
        field.text = ""
        practiceHint?.text = "Once NepType is chosen, type namaste, then space."
    }
    func textFieldShouldReturn(_ textField: UITextField) -> Bool { false }
}

/// The haptic feedback switch in the app's settings, with what is still needed for it to work.
final class KeyTapsRow: UIStackView {
    static let privacy = "iOS will warn that keyboards with Full Access can send what you type. NepType's keyboard has no internet code, and your typing stays on your phone. It keeps only the words you choose to report, and which days you used it, for the anonymous usage count you can turn off in Help."
    /// iPads have no haptics.
    static var isSupported: Bool { UIDevice.current.userInterfaceIdiom == .phone }

    private let settings: KeyTapSettings
    private let askForAccess: () -> Void
    private let toggle = UISwitch()
    private let status = SetupStyle.label("", .caption1)

    init(settings: KeyTapSettings, askForAccess: @escaping () -> Void) {
        self.settings = settings
        self.askForAccess = askForAccess
        super.init(frame: .zero)
        axis = .vertical
        spacing = 4
        toggle.accessibilityLabel = "Haptic feedback"
        toggle.accessibilityIdentifier = "key-taps"
        toggle.addAction(UIAction { [weak self] _ in self?.changed() }, for: .valueChanged)
        status.accessibilityIdentifier = "key-taps-status"
        let line = SetupStyle.stack([SetupStyle.label("Haptic feedback", .subheadline, Graphite.ink), UIView(), toggle], spacing: 12, axis: .horizontal)
        line.alignment = .center
        addArrangedSubview(line)
        addArrangedSubview(status)
        NotificationCenter.default.addObserver(self, selector: #selector(refresh), name: UIApplication.didBecomeActiveNotification, object: nil)
        refresh()
    }
    required init(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    @objc func refresh() {
        let access = settings.access
        toggle.isOn = settings.isEnabled && access != .off
        // Only the in-between step needs words; the switch shows the rest.
        status.text = access == .waiting ? "After allowing Full Access, open the NepType keyboard once to finish." : nil
        status.isHidden = access != .waiting
    }
    private func changed() {
        settings.isEnabled = toggle.isOn
        if toggle.isOn, settings.access == .off { askForAccess() }
    }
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
        let stack = SetupStyle.stack([title, SetupStyle.label("Type Nepali right inside your other apps.", .callout), button, notNow])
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

/// Simple drawings of what to tap. Drawn rather than captured, so they stay sharp
/// and do not go stale with each iOS version. Hidden from VoiceOver, which reads
/// the step text instead.
enum SetupPicture {
    static func appList() -> UIView {
        panel([placeholder(0.34), row("NepType", icon: logo(), accessory: chevron(), target: true), placeholder(0.46)])
    }
    static func settingsPage() -> UIView {
        panel([row("Keyboards", icon: symbol("keyboard"), accessory: chevron(), target: true), placeholder(0.4)])
    }
    static func toggle() -> UIView {
        let on = UISwitch()
        on.isOn = true
        on.isUserInteractionEnabled = false
        return panel([row("NepType", icon: nil, accessory: on, target: true)])
    }
    static func switcher() -> UIView {
        let menu = panel([placeholder(0.4), row("NepType", icon: nil, accessory: nil, target: true)])
        menu.widthAnchor.constraint(equalToConstant: 190).isActive = true
        let globe = UIImageView(image: UIImage(systemName: "globe"))
        globe.tintColor = Graphite.ink
        globe.contentMode = .center
        globe.preferredSymbolConfiguration = .init(pointSize: 22)
        ring(globe)
        globe.layer.cornerRadius = 10
        NSLayoutConstraint.activate([globe.widthAnchor.constraint(equalToConstant: 48), globe.heightAnchor.constraint(equalToConstant: 48)])
        let arrow = UIImageView(image: UIImage(systemName: "arrow.right"))
        arrow.tintColor = Graphite.muted
        let stack = SetupStyle.stack([globe, arrow, menu, UIView()], spacing: 12, axis: .horizontal)
        stack.alignment = .center
        stack.accessibilityElementsHidden = true
        return stack
    }

    private static func panel(_ rows: [UIView]) -> UIView {
        let stack = SetupStyle.stack(rows, spacing: 0)
        stack.backgroundColor = Graphite.surface
        stack.layer.cornerRadius = 14
        stack.isLayoutMarginsRelativeArrangement = true
        stack.layoutMargins = UIEdgeInsets(top: 5, left: 5, bottom: 5, right: 5)
        stack.accessibilityElementsHidden = true
        return stack
    }
    private static func row(_ title: String, icon: UIView?, accessory: UIView?, target: Bool) -> UIView {
        let label = SetupStyle.label(title, .body, Graphite.ink, weight: .medium)
        var views: [UIView] = []
        if let icon { views.append(icon) }
        views += [label, UIView()]
        if let accessory { views.append(accessory) }
        let row = SetupStyle.stack(views, spacing: 10, axis: .horizontal)
        row.alignment = .center
        row.isLayoutMarginsRelativeArrangement = true
        row.layoutMargins = UIEdgeInsets(top: 5, left: 10, bottom: 5, right: 10)
        row.layer.cornerRadius = 10
        row.heightAnchor.constraint(greaterThanOrEqualToConstant: 42).isActive = true
        if target {
            ring(row)
            row.backgroundColor = SetupStyle.blue.withAlphaComponent(0.22)
        }
        return row
    }
    private static func placeholder(_ width: CGFloat) -> UIView {
        let square = UIView(), bar = UIView()
        for view in [square, bar] { view.backgroundColor = Graphite.line; view.layer.cornerRadius = 5 }
        NSLayoutConstraint.activate([square.widthAnchor.constraint(equalToConstant: 20), square.heightAnchor.constraint(equalToConstant: 20), bar.heightAnchor.constraint(equalToConstant: 9)])
        let spacer = UIView()
        let row = SetupStyle.stack([square, bar, spacer], spacing: 12, axis: .horizontal)
        row.alignment = .center
        row.isLayoutMarginsRelativeArrangement = true
        row.layoutMargins = UIEdgeInsets(top: 7, left: 12, bottom: 7, right: 12)
        bar.widthAnchor.constraint(equalTo: row.widthAnchor, multiplier: width).isActive = true
        return row
    }
    private static func ring(_ view: UIView) {
        view.layer.borderWidth = 2
        view.layer.borderColor = SetupStyle.ring.cgColor
    }
    private static func chevron() -> UIView { symbol("chevron.right", color: Graphite.muted) }
    private static func symbol(_ name: String, color: UIColor = Graphite.ink) -> UIView {
        let image = UIImageView(image: UIImage(systemName: name))
        image.tintColor = color
        image.setContentHuggingPriority(.required, for: .horizontal)
        return image
    }
    private static func logo() -> UIView {
        let image = UIImageView(image: UIImage(named: "NepTypeMark"))
        image.contentMode = .scaleAspectFit
        image.backgroundColor = .black
        image.layer.cornerRadius = 6
        image.clipsToBounds = true
        NSLayoutConstraint.activate([image.widthAnchor.constraint(equalToConstant: 26), image.heightAnchor.constraint(equalToConstant: 26)])
        return image
    }
}

/// A drawn demo of switching keyboards, laid out like the iPhone's own: a finger
/// holds the globe key, the keyboard list opens, the finger slides to NepType,
/// and "namaste" typed on it turns into नमस्ते. It loops, and with Reduce Motion
/// on it shows the list with NepType chosen, without moving. Hidden from
/// VoiceOver; the text around it says the same thing.
final class SwitchDemoView: UIView {
    /// Everything under the message is placed in iPhone points, then scaled to fit.
    private static let canvasSize = CGSize(width: 402, height: 362)
    private static let word = "namaste"
    private static let nepTypeKey = UIColor(white: 58/255, alpha: 1)
    private let message = UIView()
    private let nepali = SwitchDemoView.text("नमस्ते", 19)
    private let letters = SwitchDemoView.word.map { SwitchDemoView.text(String($0), 18) }
    private let canvas = UIView(frame: CGRect(origin: .zero, size: SwitchDemoView.canvasSize))
    private let english = UIView()
    private let nepType = UIView()
    private let idleStrip = UIView()
    private let wordStrip = UIView()
    private let choice = UIView()
    private var typingKeys: [Character: UIView] = [:]
    private let globe = UIImageView(image: UIImage(systemName: "globe"))
    private let press = UIView()
    private let menu = UIView()
    private let englishRow = UIView()
    private let targetRow = UIView()
    private let finger = UIImageView(image: UIImage(systemName: "hand.point.up.left.fill"))
    private var animatedSize: CGSize = .zero

    override init(frame: CGRect) {
        super.init(frame: frame)
        accessibilityElementsHidden = true
        isUserInteractionEnabled = false
        message.backgroundColor = Graphite.surface
        message.layer.cornerRadius = 20
        message.layer.borderWidth = 1
        message.layer.borderColor = Graphite.line.cgColor
        for item in letters + [nepali] { message.addSubview(item) }
        canvas.clipsToBounds = false
        buildEnglish()
        buildNepType()
        buildMenu()
        press.frame = CGRect(x: 18, y: 298, width: 48, height: 48)
        press.layer.cornerRadius = 24
        press.backgroundColor = SetupStyle.blue
        let mic = Self.symbol("mic.fill", 23)
        mic.center = CGPoint(x: 359, y: 322)
        globe.tintColor = .white
        globe.preferredSymbolConfiguration = .init(pointSize: 25)
        globe.sizeToFit()
        globe.center = CGPoint(x: 42, y: 322)
        finger.tintColor = .white
        finger.preferredSymbolConfiguration = .init(pointSize: 36)
        finger.contentMode = .topLeft
        finger.layer.shadowOpacity = 0.7
        finger.layer.shadowRadius = 4
        finger.layer.shadowOffset = .zero
        for item in [english, nepType, press, globe, mic, menu, finger] { canvas.addSubview(item) }
        for item in [message, canvas] { addSubview(item) }
        heightAnchor.constraint(equalTo: widthAnchor, multiplier: Self.canvasSize.height / Self.canvasSize.width, constant: 50).isActive = true
        // iOS drops running animations when the app leaves the screen.
        for name in [UIAccessibility.reduceMotionStatusDidChangeNotification, UIApplication.willEnterForegroundNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(restart), name: name, object: nil)
        }
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: Drawing

    private static func text(_ text: String, _ size: CGFloat, _ color: UIColor = .white, weight: UIFont.Weight = .regular) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = .systemFont(ofSize: size, weight: weight)
        label.textColor = color
        label.sizeToFit()
        return label
    }
    private static func symbol(_ name: String, _ size: CGFloat, _ color: UIColor = .white) -> UIImageView {
        let image = UIImageView(image: UIImage(systemName: name))
        image.tintColor = color
        image.preferredSymbolConfiguration = .init(pointSize: size)
        image.sizeToFit()
        return image
    }
    private static func place(_ item: UIView, at x: CGFloat, _ y: CGFloat, in parent: UIView) {
        item.center = CGPoint(x: x, y: y)
        parent.addSubview(item)
    }
    private static func divider(_ x: CGFloat, _ y: CGFloat, in parent: UIView) {
        let line = UIView(frame: CGRect(x: x, y: y - 12, width: 1, height: 24))
        line.backgroundColor = UIColor(white: 62/255, alpha: 1)
        parent.addSubview(line)
    }
    @discardableResult
    private static func key(_ face: UIView?, _ frame: CGRect, _ color: UIColor, in parent: UIView) -> UIView {
        let key = UIView(frame: frame)
        key.backgroundColor = color
        key.layer.cornerRadius = 8.5
        key.layer.cornerCurve = .continuous
        if let face { place(face, at: frame.width / 2, frame.height / 2, in: key) }
        parent.addSubview(key)
        return key
    }
    /// The three letter rows, with shift and delete.
    private static func letterRows(top: CGFloat, height: CGFloat, pitch: CGFloat, size: CGFloat, color: UIColor, in parent: UIView) -> [Character: UIView] {
        var keys: [Character: UIView] = [:]
        for (index, (row, start)) in [("qwertyuiop", 6.5), ("asdfghjkl", 26), ("zxcvbnm", 65.5)].enumerated() {
            for (column, letter) in row.enumerated() {
                let frame = CGRect(x: CGFloat(start) + CGFloat(column) * 39.5, y: top + CGFloat(index) * pitch, width: 33.5, height: height)
                keys[letter] = key(text(String(letter), size), frame, color, in: parent)
            }
        }
        let third = top + 2 * pitch
        key(symbol("shift", 19), CGRect(x: 6.5, y: third, width: 45, height: height), color, in: parent)
        key(symbol("delete.left", 18), CGRect(x: 350, y: third, width: 45.5, height: height), color, in: parent)
        return keys
    }
    private static func tray(_ view: UIView, _ frame: CGRect) {
        view.frame = frame
        view.backgroundColor = UIColor(white: 34/255, alpha: 1)
        view.layer.cornerRadius = 27
        view.layer.cornerCurve = .continuous
        view.layer.borderWidth = 0.5
        view.layer.borderColor = UIColor(white: 60/255, alpha: 1).cgColor
        view.clipsToBounds = true
    }

    private func buildEnglish() {
        Self.tray(english, CGRect(x: 0, y: 35, width: 402, height: 327))
        let color = UIColor(white: 70/255, alpha: 1), muted = UIColor(white: 160/255, alpha: 1)
        for (word, x) in [("I", 67), ("The", 201), ("I’m", 335)] { Self.place(Self.text(word, 17, muted), at: CGFloat(x), 24, in: english) }
        for x in [134, 268] { Self.divider(CGFloat(x), 24, in: english) }
        _ = Self.letterRows(top: 51, height: 43, pitch: 54, size: 24, color: color, in: english)
        Self.key(Self.text("123", 18), CGRect(x: 6.5, y: 213, width: 92.5, height: 43), color, in: english)
        Self.key(nil, CGRect(x: 105, y: 213, width: 191.5, height: 43), color, in: english)
        Self.key(Self.symbol("return", 18), CGRect(x: 302.5, y: 213, width: 93, height: 43), color, in: english)
    }

    private func buildNepType() {
        Self.tray(nepType, CGRect(x: 0, y: 0, width: 402, height: 362))
        let panel = UIView(frame: CGRect(x: 0, y: 16, width: 402, height: 271))
        panel.backgroundColor = UIColor(white: 22/255, alpha: 1)
        nepType.addSubview(panel)
        for item in [idleStrip, wordStrip] { item.frame = CGRect(x: 0, y: 0, width: 402, height: 46); panel.addSubview(item) }
        let quiet = UIColor(white: 160/255, alpha: 1)
        Self.place(Self.text("Nepali + EN", 16, quiet), at: 190, 22, in: idleStrip)
        Self.place(Self.symbol("arrow.left.arrow.right", 12, quiet), at: 246, 22, in: idleStrip)
        Self.place(Self.symbol("gearshape", 18, quiet), at: 373, 22, in: idleStrip)
        for x in [136, 266] { Self.divider(CGFloat(x), 22, in: wordStrip) }
        Self.place(Self.text("“namaste”", 16), at: 71, 22, in: wordStrip)
        choice.frame = CGRect(x: 143, y: 2, width: 116, height: 40)
        choice.layer.cornerRadius = 7
        Self.place(Self.text("नमस्ते", 17), at: 58, 20, in: choice)
        wordStrip.addSubview(choice)
        typingKeys = Self.letterRows(top: 52, height: 45, pitch: 56, size: 23, color: Self.nepTypeKey, in: panel)
        Self.key(Self.text("123", 18), CGRect(x: 6.5, y: 220, width: 45, height: 45), Self.nepTypeKey, in: panel)
        Self.key(Self.symbol("face.smiling", 20), CGRect(x: 58, y: 220, width: 45.5, height: 45), Self.nepTypeKey, in: panel)
        let space = Self.key(nil, CGRect(x: 110, y: 220, width: 186, height: 45), Self.nepTypeKey, in: panel)
        Self.place(Self.text("ने+EN", 11, UIColor(white: 160/255, alpha: 1)), at: 166, 35, in: space)
        Self.key(Self.symbol("return", 20), CGRect(x: 302.5, y: 220, width: 93, height: 45), Self.nepTypeKey, in: panel)
    }

    private func buildMenu() {
        menu.frame = CGRect(x: 5, y: 13, width: 228, height: 274)
        menu.backgroundColor = UIColor(white: 66/255, alpha: 0.98)
        menu.layer.cornerRadius = 25
        menu.layer.cornerCurve = .continuous
        menu.layer.borderWidth = 0.5
        menu.layer.borderColor = UIColor(white: 110/255, alpha: 1).cgColor
        menu.layer.shadowOpacity = 0.45
        menu.layer.shadowRadius = 14
        menu.layer.shadowOffset = CGSize(width: 0, height: 4)
        englishRow.frame = CGRect(x: 10, y: 61, width: 208, height: 50)
        targetRow.frame = CGRect(x: 10, y: 161, width: 208, height: 50)
        let middle = UIView(frame: CGRect(x: 82, y: 216, width: 64, height: 40))
        for pill in [englishRow, targetRow, middle] { pill.layer.cornerRadius = pill.bounds.height / 2; menu.addSubview(pill) }
        middle.backgroundColor = UIColor(white: 88/255, alpha: 1)
        for (title, y) in [("Keyboard Settings…", 36), ("English (US)", 86), ("Emoji", 136), ("NepType", 177)] {
            let label = Self.text(title, 17)
            Self.place(label, at: 26 + label.bounds.width / 2, CGFloat(y), in: menu)
        }
        let language = Self.text("Nepali", 12, UIColor(white: 160/255, alpha: 1))
        Self.place(language, at: 26 + language.bounds.width / 2, 197, in: menu)
        for (name, x) in [("keyboard.onehanded.left", 41), ("keyboard", 114), ("keyboard.onehanded.right", 187)] {
            Self.place(Self.symbol(name, 20), at: CGFloat(x), 236, in: menu)
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        message.frame = CGRect(x: 0, y: 0, width: bounds.width, height: 40)
        var x: CGFloat = 16
        for letter in letters {
            letter.frame = CGRect(x: x, y: 0, width: letter.intrinsicContentSize.width, height: 40)
            x = letter.frame.maxX
        }
        nepali.frame = CGRect(x: 16, y: 0, width: 120, height: 40)
        let scale = bounds.width / Self.canvasSize.width
        canvas.transform = CGAffineTransform(scaleX: scale, y: scale)
        canvas.center = CGPoint(x: bounds.midX, y: 50 + Self.canvasSize.height * scale / 2)
        if bounds.size != animatedSize { animatedSize = bounds.size; restart() }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        restart()
    }

    // MARK: Motion

    private func pressed(_ on: Bool) { press.alpha = on ? 1 : 0 }
    private func picked(_ on: Bool) {
        let chosen = UIColor(white: 104/255, alpha: 1)
        englishRow.backgroundColor = on ? .clear : chosen
        targetRow.backgroundColor = on ? chosen : .clear
    }
    /// NepType covers the English keyboard, which stays underneath.
    private func usesNepType(_ on: Bool) { nepType.alpha = on ? 1 : 0 }
    private func typing(_ on: Bool) { wordStrip.alpha = on ? 1 : 0; idleStrip.alpha = on ? 0 : 1 }
    private func converted(_ on: Bool) {
        for letter in letters { letter.alpha = 0 }
        nepali.alpha = on ? 1 : 0
        typing(false)
    }
    private let slideToTarget = CGAffineTransform(translationX: 108, y: -118)

    @objc private func restart() {
        let moving = [finger, menu, press, nepType, englishRow, targetRow, nepali, idleStrip, wordStrip, choice] + letters + Array(typingKeys.values)
        for view in moving { view.layer.removeAllAnimations() }
        guard window != nil, bounds.width > 0 else { return }
        finger.transform = .identity
        finger.frame = CGRect(x: 38, y: 320, width: 46, height: 50)
        choice.backgroundColor = .clear
        for key in typingKeys.values { key.backgroundColor = Self.nepTypeKey }
        converted(false); usesNepType(false)
        if UIAccessibility.isReduceMotionEnabled {
            // The choice itself, still: globe held, list open, NepType chosen.
            pressed(true); picked(true); menu.alpha = 1; finger.alpha = 1
            finger.transform = slideToTarget
            return
        }
        pressed(false); picked(false)
        menu.alpha = 0
        finger.alpha = 0
        finger.transform = CGAffineTransform(translationX: 18, y: 20)
        // Layout can run with animations off, so start on the next turn.
        NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(play), object: nil)
        perform(#selector(play), with: nil, afterDelay: 0.1)
    }

    @objc private func play() {
        guard window != nil, !UIAccessibility.isReduceMotionEnabled else { return }
        UIView.animateKeyframes(withDuration: 8, delay: 0.2, options: [.repeat, .calculationModeLinear, .allowUserInteraction]) {
            func at(_ time: Double, _ length: Double, _ change: @escaping () -> Void) {
                UIView.addKeyframe(withRelativeStartTime: time, relativeDuration: length, animations: change)
            }
            at(0, 0.06) { self.finger.alpha = 1; self.finger.transform = .identity }
            at(0.07, 0.03) { self.pressed(true) }
            at(0.13, 0.03) { self.menu.alpha = 1 }
            at(0.23, 0.11) { self.finger.transform = self.slideToTarget }
            at(0.32, 0.02) { self.picked(true) }
            at(0.42, 0.03) { self.menu.alpha = 0; self.finger.alpha = 0; self.pressed(false) }
            at(0.45, 0.006) { self.usesNepType(true) }
            // Type the word, one lit key at a time.
            at(0.51, 0.02) { self.typing(true) }
            for (index, letter) in Self.word.enumerated() {
                let time = 0.51 + Double(index) * 0.03
                at(time, 0.01) { self.letters[index].alpha = 1; self.typingKeys[letter]?.backgroundColor = UIColor(white: 125/255, alpha: 1) }
                at(time + 0.013, 0.012) { self.typingKeys[letter]?.backgroundColor = Self.nepTypeKey }
            }
            at(0.74, 0.02) { self.choice.backgroundColor = UIColor(white: 80/255, alpha: 1) }
            at(0.79, 0.02) { self.converted(true) }
            at(0.97, 0.02) { self.converted(false) }
            at(0.99, 0.006) { self.usesNepType(false) }
        }
    }
}

/// One optional question, asked once: "How did you hear about NepType?"
/// A tap sends one of a fixed set of answers; Skip or swiping away sends nothing.
final class AcquisitionSurveyViewController: UIViewController {
    static let options: [(AppAnalytics.AcquisitionSource, String)] = [
        (.friendFamily, "Friend or family"), (.x, "X (Twitter)"), (.facebook, "Facebook"), (.tiktok, "TikTok"),
        (.youtube, "YouTube"), (.instagram, "Instagram"), (.search, "Web search"), (.appStore, "App Store"), (.other, "Other")]
    private let onAnswer: (AppAnalytics.AcquisitionSource) -> Void
    private let scroll = UIScrollView()
    private let content = UIStackView()
    private static let fitted = UISheetPresentationController.Detent.Identifier("acquisition-fitted")

    init(onAnswer: @escaping (AppAnalytics.AcquisitionSource) -> Void = { AppAnalytics.shared.capture(.acquisitionSource, source: $0) }) {
        self.onAnswer = onAnswer
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .pageSheet
        // As tall as the question and its answers, so no empty space is left below Skip.
        sheetPresentationController?.detents = [.custom(identifier: Self.fitted) { [weak self] context in
            guard let self else { return context.maximumDetentValue * 0.5 }
            return min(self.fittedHeight(), context.maximumDetentValue)
        }]
        sheetPresentationController?.prefersGrabberVisible = true
    }
    private var lastWidth: CGFloat = 0
    /// Height of the content at the sheet's width, plus the margins around it.
    private func fittedHeight() -> CGFloat {
        let width = view.bounds.width > 0 ? view.bounds.width : (view.window?.bounds.width ?? 390)
        let contentWidth = min(480, width - view.safeAreaInsets.left - view.safeAreaInsets.right - 40)
        let size = content.systemLayoutSizeFitting(CGSize(width: contentWidth, height: UIView.layoutFittingCompressedSize.height),
                                                   withHorizontalFittingPriority: .required, verticalFittingPriority: .fittingSizeLevel)
        return ceil(size.height) + 36 + view.safeAreaInsets.top
    }
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        // Width or text size changed: refit the sheet.
        guard view.bounds.width != lastWidth, let sheet = sheetPresentationController else { return }
        lastWidth = view.bounds.width
        sheet.animateChanges { sheet.invalidateDetents() }
    }
    override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        if previous?.preferredContentSizeCategory != traitCollection.preferredContentSizeCategory { lastWidth = 0; view.setNeedsLayout() }
    }
    required init?(coder: NSCoder) { fatalError("Use init(onAnswer:)") }

    override func viewDidLoad() {
        super.viewDidLoad()
        overrideUserInterfaceStyle = .dark
        view.backgroundColor = Graphite.background
        view.accessibilityIdentifier = "acquisition-survey"
        let title = SetupStyle.label("How did you hear about NepType?", .title2, Graphite.ink, weight: .bold)
        title.accessibilityTraits.insert(.header)
        let detail = SetupStyle.label("One tap. It helps us reach more Nepali speakers.", .callout)
        var rows: [UIView] = []
        for pair in stride(from: 0, to: Self.options.count, by: 2) {
            let buttons = Self.options[pair..<min(pair + 2, Self.options.count)].map { option(source: $0.0, title: $0.1) }
            let row = SetupStyle.stack(buttons, spacing: 10, axis: .horizontal)
            row.distribution = .fillEqually
            rows.append(row)
        }
        let grid = SetupStyle.stack(rows, spacing: 10)
        let skip = SetupStyle.link("Skip", id: "acquisition-skip")
        skip.addAction(UIAction { [weak self] _ in self?.dismiss(animated: true) }, for: .touchUpInside)
        for item in [title, detail, grid, skip] { content.addArrangedSubview(item) }
        content.axis = .vertical
        content.spacing = 8
        content.setCustomSpacing(18, after: detail)
        content.translatesAutoresizingMaskIntoConstraints = false
        scroll.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scroll)
        scroll.addSubview(content)
        let width = content.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor, constant: -40)
        width.priority = .init(999)
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 12),
            scroll.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
            content.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 12),
            content.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -12),
            content.centerXAnchor.constraint(equalTo: scroll.frameLayoutGuide.centerXAnchor),
            content.widthAnchor.constraint(lessThanOrEqualToConstant: 480), width
        ])
    }

    private func option(source: AppAnalytics.AcquisitionSource, title: String) -> UIButton {
        var style = UIButton.Configuration.gray()
        style.title = title
        style.baseBackgroundColor = Graphite.surface
        style.baseForegroundColor = Graphite.ink
        style.background.strokeColor = Graphite.line
        style.background.strokeWidth = 1
        style.background.cornerRadius = 12
        style.titleLineBreakMode = .byWordWrapping
        style.contentInsets = NSDirectionalEdgeInsets(top: 10, leading: 10, bottom: 10, trailing: 10)
        let button = UIButton(configuration: style)
        button.accessibilityIdentifier = "acquisition-\(source.rawValue)"
        button.heightAnchor.constraint(greaterThanOrEqualToConstant: 48).isActive = true
        button.addAction(UIAction { [weak self] _ in
            self?.onAnswer(source)
            self?.dismiss(animated: true)
        }, for: .touchUpInside)
        return button
    }
}
