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
///
/// A Nepali entry in that list is not a sign: Apple's own Nepali keyboard looks the
/// same. A note left by the keyboard is not one either: it outlives the keyboard
/// being turned off. Either made the guide skip its first page with NepType off.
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
    private static let tipsSeenKey = "neptype.keyboardSetup.tipsSeen"
    private static let tipsOfferedKey = "neptype.keyboardSetup.tipsOffered"
    private static let settingsTripKey = "neptype.keyboardSetup.settingsTrip"
    private static let falseOnRepairedKey = "neptype.keyboardSetup.falseOnRepaired.v1"
    private static let voiceTripKey = "neptype.keyboardSetup.voiceTrip"
    private static let voiceTripTimeKey = "neptype.keyboardSetup.voiceTripTime"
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

    /// Build 0.1.6 (17) could record NepType as on, with a keyboard count that left it
    /// out, while it was off. Unfinished "on" is cleared once; a keyboard that really is
    /// on is found again from the count seen while it was off. Finished setup is kept.
    func repairFalseOn() {
        guard !defaults.bool(forKey: Self.falseOnRepairedKey) else { return }
        defaults.set(true, forKey: Self.falseOnRepairedKey)
        guard state == .on else { return }
        defaults.removeObject(forKey: Self.stateKey)
        defaults.removeObject(forKey: Self.onModesKey)
    }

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

    /// The pages on how to use the keyboard count as seen once the last one is reached.
    var tipsSeen: Bool { defaults.bool(forKey: Self.tipsSeenKey) }
    func markTipsSeen() { defaults.set(true, forKey: Self.tipsSeenKey) }

    /// For someone who left the guide early and turned the keyboard on later, the guide
    /// opens once by itself, where setup stands, the next time the app opens.
    func claimTips() -> Bool {
        guard !tipsSeen, !defaults.bool(forKey: Self.tipsOfferedKey), keyboardDetected else { return false }
        defaults.set(true, forKey: Self.tipsOfferedKey)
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
    func returnedFromSettings() -> Bool { state != .notOn || keyboardDetected }

    /// The guide's own trip to Settings. iOS ends this app when Allow Full Access is
    /// changed there, so the trip is kept on the device until its result is known.
    func startSettingsTrip() {
        willOpenSettings()
        defaults.set(true, forKey: Self.settingsTripKey)
    }
    func endSettingsTrip() { defaults.removeObject(forKey: Self.settingsTripKey) }

    /// For a fresh launch: whether the app was closed during a trip that turned the
    /// keyboard on. True once per trip.
    func claimInterruptedTrip() -> Bool {
        guard defaults.bool(forKey: Self.settingsTripKey) else { return false }
        endSettingsTrip()
        return keyboardDetected
    }

    /// A trip to Settings from the voice practice page: what for, and from where. iOS ends the app
    /// for some changes there, and the next start then goes on where the person was.
    enum VoiceTrip: String { case guideAccess, guideMicrophone, settingsAccess, settingsMicrophone }
    func startVoiceTrip(_ trip: VoiceTrip) {
        defaults.set(trip.rawValue, forKey: Self.voiceTripKey)
        defaults.set(now().timeIntervalSince1970, forKey: Self.voiceTripTimeKey)
    }
    func endVoiceTrip() {
        defaults.removeObject(forKey: Self.voiceTripKey)
        defaults.removeObject(forKey: Self.voiceTripTimeKey)
    }
    /// For a fresh launch, once per trip. nil when there is nothing to open.
    func claimVoiceTrip() -> VoiceTrip? {
        guard let trip = defaults.string(forKey: Self.voiceTripKey).flatMap(VoiceTrip.init) else { return nil }
        let age = now().timeIntervalSince1970 - defaults.double(forKey: Self.voiceTripTimeKey)
        endVoiceTrip()
        switch trip {
        case .guideAccess, .guideMicrophone: return trip
        case .settingsMicrophone: return (0...600).contains(age) ? trip : nil
        case .settingsAccess: return nil
        }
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
    /// The dark blue behind anything the pictures point at.
    static let tint = UIColor(red: 29/255, green: 49/255, blue: 87/255, alpha: 1)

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

/// The first-run guide, seven pages on one full screen, or six without voice typing: turn
/// the keyboard on, switch to it, then short pages on how to use it. Full screen so a stray swipe
/// cannot close it; "Later" and "Finish later" are the way out.
/// iOS owns keyboard installation and selection; this only opens the app's own
/// settings page, and never on its own.
final class KeyboardSetupViewController: UIViewController, UITextFieldDelegate {
    /// `notSeen` is page 1 again, after Settings did not turn the keyboard on.
    /// `keyTaps`: the optional step after the last page, haptic feedback.
    enum Stage {
        case invite, notSeen, practice, modes, choices, report, voice, privacy, keyTaps
        fileprivate var position: Int {
            switch self {
            case .invite, .notSeen: return 1
            case .practice: return 2
            case .modes: return 3
            case .choices: return 4
            case .report: return 5
            case .voice: return 6
            case .privacy, .keyTaps: return 7
            }
        }
    }
    /// Decided when the guide opens, so the marks do not change while it is open.
    let hasVoice: Bool
    var pageCount: Int { hasVoice ? 7 : 6 }
    private func page(_ stage: Stage) -> Int { hasVoice ? stage.position : min(stage.position, 6) }
    private let makePractice: @MainActor () -> VoicePractice
    private var voicePage: VoicePracticePage?
    private var hasVoiceTrip = false

    private let setup: KeyboardSetup
    private let keyTaps: KeyTapSettings
    private let openSettings: () -> Void
    private let onChange: () -> Void
    private let onDismiss: () -> Void
    private(set) var stage: Stage
    private var awaitingReturn = false
    /// The keyboard was already known to be on when page 1 was shown, so seeing it is no news.
    private var knownOnAtFirstPage = false
    private var showsLongPath = false
    private var practiceActive = false
    private var practiceSucceeded = false
    private var otherKeyboardLogged = false
    private let scroll = UIScrollView()
    private let content = UIStackView()
    private let footer = UIStackView()
    private let back = UIButton(type: .system)
    private let forward = UIButton(type: .system)
    private let progress = UIStackView()
    private weak var practiceField: UITextField?
    private weak var practiceHint: UILabel?
    private var footerBottom = NSLayoutConstraint()
    /// The last view of the page's heading; the free space is shared out after it.
    private weak var headingEnd: UIView?
    /// Stretches a page that fits down to the buttons, so it has free space to share.
    private var fillsPage = NSLayoutConstraint()

    /// Starts on `start`, or where this person's setup stands: turning it on,
    /// switching to it, or the pages on how to use it.
    init(setup: KeyboardSetup, keyTaps: KeyTapSettings = KeyTapSettings(), start: Stage? = nil, hasVoice: Bool? = nil,
         practice: @escaping @MainActor () -> VoicePractice = { AppVoice.practice() }, openSettings: @escaping () -> Void,
         onChange: @escaping () -> Void = {}, onDismiss: @escaping () -> Void = {}) {
        self.setup = setup
        self.keyTaps = keyTaps
        let hasVoice = hasVoice ?? AppVoice.isOffered
        self.hasVoice = hasVoice
        makePractice = practice
        self.openSettings = openSettings
        self.onChange = onChange
        self.onDismiss = onDismiss
        let start = start == .voice && !hasVoice ? .privacy : start
        switch setup.state {
        case .notOn: stage = start ?? .invite
        case .on: stage = start ?? .practice
        case .done: stage = start ?? .modes
        }
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .fullScreen
    }
    required init?(coder: NSCoder) { fatalError("Use init(setup:openSettings:)") }

    override func viewDidLoad() {
        super.viewDidLoad()
        overrideUserInterfaceStyle = .dark
        view.backgroundColor = Graphite.background
        view.accessibilityIdentifier = "keyboard-setup-guide"
        for (button, symbol, label, id) in [(back, "chevron.left", "Back", "keyboard-setup-back"), (forward, "chevron.right", "Next", "keyboard-setup-forward")] {
            button.setImage(UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 18, weight: .semibold)), for: .normal)
            button.tintColor = Graphite.ink
            button.accessibilityLabel = label
            button.accessibilityIdentifier = id
            NSLayoutConstraint.activate([button.widthAnchor.constraint(equalToConstant: 34), button.heightAnchor.constraint(equalToConstant: 44)])
        }
        back.addAction(UIAction { [weak self] _ in self?.goBack() }, for: .touchUpInside)
        forward.addAction(UIAction { [weak self] _ in self?.goForward() }, for: .touchUpInside)
        progress.spacing = 6
        progress.distribution = .fillEqually
        progress.isAccessibilityElement = true
        progress.accessibilityIdentifier = "keyboard-setup-progress"
        for _ in 0..<pageCount {
            let part = UIView()
            part.layer.cornerRadius = 3
            part.heightAnchor.constraint(equalToConstant: 6).isActive = true
            progress.addArrangedSubview(part)
        }
        let header = SetupStyle.stack([back, progress, forward], spacing: 6, axis: .horizontal)
        header.alignment = .center
        scroll.accessibilityIdentifier = "keyboard-setup-scroll"
        scroll.keyboardDismissMode = .none
        content.axis = .vertical
        content.spacing = 8
        footer.axis = .vertical
        footer.spacing = 2
        for item in [header, scroll, footer] { item.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(item) }
        content.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(content)
        let contentWidth = content.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor, constant: -40)
        footerBottom = footer.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor, constant: -12)
        fillsPage = content.heightAnchor.constraint(equalTo: scroll.frameLayoutGuide.heightAnchor, constant: -16)
        // Below the labels' own 750, so a page that does not fit scrolls instead of squeezing its text.
        fillsPage.priority = .init(740)
        let footerWidth = footer.widthAnchor.constraint(equalTo: view.safeAreaLayoutGuide.widthAnchor, constant: -40)
        let headerWidth = header.widthAnchor.constraint(equalTo: view.safeAreaLayoutGuide.widthAnchor, constant: -20)
        for width in [contentWidth, footerWidth, headerWidth] { width.priority = .init(999) }
        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 2),
            header.centerXAnchor.constraint(equalTo: view.safeAreaLayoutGuide.centerXAnchor),
            header.widthAnchor.constraint(lessThanOrEqualToConstant: 500), headerWidth,
            scroll.topAnchor.constraint(equalTo: header.bottomAnchor),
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
            footerBottom
        ])
        NotificationCenter.default.addObserver(self, selector: #selector(becameActive), name: UIApplication.didBecomeActiveNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(keyboardChanged), name: UITextInputMode.currentInputModeDidChangeNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(keyboardShown), name: UIResponder.keyboardDidShowNotification, object: nil)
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
        leaveVoice()
        setup.markClosed()
        onChange()
        onDismiss()
    }

    @objc private func becameActive() {
        if hasVoiceTrip { hasVoiceTrip = false; setup.endVoiceTrip() }
        voicePage?.refresh()
        // The list of keyboards can lag the app switch by a moment.
        if awaitingReturn {
            awaitingReturn = false
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in self?.checkReturn() }
        } else if page(stage) == 1 {
            // Turned on from the Settings app directly, without the button.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in self?.checkQuietly() }
        }
    }
    func checkReturn() {
        setup.endSettingsTrip()
        guard page(stage) == 1 else { return }
        let found = setup.returnedFromSettings()
        AppAnalytics.shared.capture(found ? .setupKeyboardSeen : .setupKeyboardNotSeen)
        onChange()
        show(found ? .practice : .notSeen)
    }
    func checkQuietly() {
        // The app may already have marked it on when it came back to the front.
        guard page(stage) == 1, setup.keyboardDetected else { return }
        if !knownOnAtFirstPage { AppAnalytics.shared.capture(.setupKeyboardSeen) }
        onChange()
        show(.practice)
    }

    private func goToSettings() {
        setup.startSettingsTrip()
        awaitingReturn = true
        openSettings()
    }
    /// The person is believed: iOS cannot always show that the keyboard is on, and
    /// practice only succeeds once Nepali arrives from it, which is the real check.
    func alreadyOn() {
        if setup.keyboardDetected { onChange() } else { AppAnalytics.shared.capture(.practiceBlockedNotEnabled) }
        show(.practice)
    }
    private func finish(later: Bool) {
        if later, stage == .invite { AppAnalytics.shared.capture(.setupLater) }
        dismiss(animated: true)
    }

    // MARK: Pages

    /// Next is open once the page's job is done: the keyboard is on, or Nepali was typed.
    /// The later pages ask for nothing.
    private var canGoForward: Bool {
        switch page(stage) {
        case 1: return setup.state != .notOn
        case 2: return setup.state == .done
        default: return stage != .keyTaps
        }
    }
    func goBack() {
        switch stage {
        case .practice: show(.invite)
        case .modes: show(.practice)
        case .choices: show(.modes)
        case .report: show(.choices)
        case .voice: show(.report)
        case .privacy: show(hasVoice ? .voice : .report)
        default: break
        }
    }
    func goForward() {
        guard canGoForward else { return }
        switch stage {
        case .invite, .notSeen: show(.practice)
        case .practice: show(.modes)
        case .modes: show(.choices)
        case .choices: show(.report)
        case .report: show(hasVoice ? .voice : .privacy)
        case .voice: show(.privacy)
        case .privacy: finishOrOfferKeyTaps()
        case .keyTaps: break
        }
    }
    private func updateHeader() {
        let page = page(stage)
        for (index, part) in progress.arrangedSubviews.enumerated() { part.backgroundColor = index < page ? SetupStyle.blue : Graphite.line }
        progress.accessibilityLabel = "Page \(page) of \(pageCount)"
        // The arrows keep their places when hidden, so the bar does not jump between pages.
        let extra = stage == .keyTaps
        back.alpha = page > 1 && !extra ? 1 : 0
        back.isEnabled = page > 1 && !extra
        forward.isEnabled = canGoForward
        forward.alpha = extra ? 0 : canGoForward ? 1 : 0.3
        progress.alpha = extra ? 0 : 1
    }

    private func show(_ next: Stage) {
        if stage == .practice, next != .practice { leavePractice() }
        leaveVoice()
        stage = next
        if page(next) == 1 { knownOnAtFirstPage = setup.state != .notOn }
        for stack in [content, footer] { for item in stack.arrangedSubviews { item.removeFromSuperview() } }
        if next != .practice { view.endEditing(true) }
        switch next {
        case .invite: showInvite()
        case .notSeen: showNotSeen()
        case .practice: showPractice()
        case .modes: showModes()
        case .choices: showTip("See more choices", "Tap the down arrow to see every suggestion, then tap the one you want.", .choices)
        case .report: showTip("Wrong word? Tell us", nil, .report)
        case .voice: showVoice()
        case .privacy: showPrivacy()
        case .keyTaps: showKeyTaps()
        }
        balancePage()
        updateHeader()
        // Page 2 shares the screen with the keyboard, so its link sits close above the keys.
        footerBottom.constant = next == .practice ? -2 : -12
        scroll.setContentOffset(.zero, animated: false)
        UIAccessibility.post(notification: .screenChanged, argument: content.arrangedSubviews.first { $0.accessibilityTraits.contains(.header) })
    }

    private func heading(_ text: String, _ detail: String? = nil, gap: CGFloat = 16) {
        let title = SetupStyle.label(text, .title1, Graphite.ink, weight: .bold)
        title.accessibilityTraits.insert(.header)
        title.textAlignment = .center
        content.addArrangedSubview(title)
        if let detail {
            let line = SetupStyle.label(detail, .body)
            line.textAlignment = .center
            content.addArrangedSubview(line)
        }
        headingEnd = content.arrangedSubviews.last
        if let headingEnd { content.setCustomSpacing(gap, after: headingEnd) }
    }
    /// Puts a third of the free space above the steps or picture and the rest below,
    /// so a tall phone has no single large gap. Page 2 shares the screen with the
    /// keyboard and the haptics step fills up with its recording, so both stay at the top.
    private func balancePage() {
        let balanced = stage != .practice && stage != .keyTaps && stage != .voice
        fillsPage.isActive = balanced
        guard balanced, let headingEnd, let index = content.arrangedSubviews.firstIndex(of: headingEnd), let last = content.arrangedSubviews.last else { return }
        let above = UIView(), below = UIView()
        content.insertArrangedSubview(above, at: index + 1)
        content.addArrangedSubview(below)
        for view in [headingEnd, above, last] { content.setCustomSpacing(0, after: view) }
        let least = above.heightAnchor.constraint(greaterThanOrEqualToConstant: 24)
        least.priority = .init(730)
        // A limit and a wish, not an equality: past 110 an equality stretches the rows instead.
        let third = above.heightAnchor.constraint(lessThanOrEqualTo: below.heightAnchor, multiplier: 0.5)
        third.priority = .init(725)
        let most = above.heightAnchor.constraint(equalToConstant: 110)
        most.priority = .init(200)
        NSLayoutConstraint.activate([
            above.heightAnchor.constraint(greaterThanOrEqualToConstant: 16),
            above.heightAnchor.constraint(lessThanOrEqualToConstant: 110),
            least, third, most
        ])
    }
    private func nextButton() -> UIButton {
        let next = SetupStyle.primary("Next", nil, id: "keyboard-setup-next")
        next.addAction(UIAction { [weak self] _ in self?.goForward() }, for: .touchUpInside)
        return next
    }

    private func showInvite() {
        heading("Type Nepali in any app")
        let on = setup.state != .notOn
        if on { addKeyboardIsOn() }
        addSteps()
        let settings = on ? SetupStyle.link("Open Settings", id: "keyboard-setup-settings") : SetupStyle.primary("Open Settings", nil, id: "keyboard-setup-settings")
        settings.accessibilityHint = "Opens NepType settings."
        settings.addAction(UIAction { [weak self] _ in self?.goToSettings() }, for: .touchUpInside)
        let later = SetupStyle.link("Later", id: "keyboard-setup-later")
        later.addAction(UIAction { [weak self] _ in self?.finish(later: true) }, for: .touchUpInside)
        if on {
            // Back from page 2, or an update on a phone where the keyboard is already on.
            let links = SetupStyle.stack([settings, later], axis: .horizontal)
            links.distribution = .fillEqually
            footer.addArrangedSubview(nextButton())
            footer.addArrangedSubview(links)
        } else {
            footer.addArrangedSubview(settings)
            footer.addArrangedSubview(later)
        }
    }

    private func showNotSeen() {
        heading("Not on yet", "Follow these steps. If you already turned it on, choose It's already on.")
        addSteps()
        let path = SetupStyle.label("Or open the Settings app and go to Settings → General → Keyboard → Keyboards → Add New Keyboard, then choose NepType.", .callout, Graphite.ink)
        path.accessibilityIdentifier = "keyboard-setup-long-path"
        path.isHidden = !showsLongPath
        content.addArrangedSubview(path)
        content.setCustomSpacing(0, after: path) // the link is gone once this shows, so it ends the page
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
        let later = SetupStyle.link("Later", id: "keyboard-setup-later")
        later.addAction(UIAction { [weak self] _ in self?.finish(later: true) }, for: .touchUpInside)
        let on = SetupStyle.link("It's already on", id: "keyboard-setup-already-on")
        on.addAction(UIAction { [weak self] _ in self?.alreadyOn() }, for: .touchUpInside)
        let links = SetupStyle.stack([on, later], axis: .horizontal)
        links.distribution = .fillEqually
        content.addArrangedSubview(help)
        footer.addArrangedSubview(open)
        footer.addArrangedSubview(links)
    }

    private func addKeyboardIsOn() {
        let check = UIImageView(image: UIImage(systemName: "checkmark.circle.fill"))
        check.tintColor = SetupStyle.success
        check.setContentHuggingPriority(.required, for: .horizontal)
        let line = SetupStyle.stack([check, SetupStyle.label("Keyboard is on", .callout, SetupStyle.success)], spacing: 8, axis: .horizontal)
        let centred = SetupStyle.stack([line])
        centred.alignment = .center
        content.addArrangedSubview(centred)
        if let headingEnd { content.setCustomSpacing(8, after: headingEnd) }
        headingEnd = centred
    }

    /// Leaving practice without Nepali arriving, by any route, counts once.
    private func leavePractice() {
        guard practiceActive else { return }
        practiceActive = false
        guard !practiceSucceeded, setup.state != .done else { return }
        AppAnalytics.shared.capture(.practiceLeft)
        setup.markPracticeFailed()
    }

    /// Page 2 ends by itself when Nepali arrives, so finishing it means NepType was
    /// used. The person's own keyboard is open under the field; the drawing above it
    /// shows where the globe key is, since iOS lets no app point at the real one.
    private func showPractice() {
        AppAnalytics.shared.capture(.practiceStarted)
        practiceActive = true
        practiceSucceeded = false
        otherKeyboardLogged = false
        // Kept tight so the title, both steps and the field fit above the keyboard on most iPhones.
        heading("Try NepType", gap: 12)
        let demo = SetupDemoView(.globe)
        demo.accessibilityIdentifier = "keyboard-setup-switch-demo"
        let demoWidth = demo.widthAnchor.constraint(equalToConstant: 232)
        demoWidth.priority = .defaultHigh
        demoWidth.isActive = true
        let demoRow = SetupStyle.stack([demo, UIView()], spacing: 0, axis: .horizontal)
        addStep(1, "Switch to NepType", inset(demoRow), gap: 12)
        let field = UITextField()
        field.attributedPlaceholder = NSAttributedString(string: "namaste", attributes: [.foregroundColor: Graphite.muted])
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
        // The NepType keyboard shows no microphone here: voice has a page of its own.
        field.textContentType = UITextContentType(rawValue: "app.neptype.typing-practice")
        field.accessibilityIdentifier = "keyboard-setup-practice"
        let padding = UIView(frame: CGRect(x: 0, y: 0, width: 14, height: 1))
        field.leftView = padding
        field.leftViewMode = .always
        field.heightAnchor.constraint(greaterThanOrEqualToConstant: 48).isActive = true
        field.delegate = self
        field.addTarget(self, action: #selector(practiceChanged(_:)), for: .editingChanged)
        practiceField = field
        // Says nothing until another keyboard types, so the page stays two steps.
        let hint = SetupStyle.label("", .callout)
        hint.accessibilityIdentifier = "keyboard-setup-practice-hint"
        hint.isHidden = true
        practiceHint = hint
        addStep(2, "Type namaste, then space", inset(SetupStyle.stack([field, hint], spacing: 6)))
        let skip = SetupStyle.link("Finish later", id: "keyboard-setup-finish-later")
        skip.addAction(UIAction { [weak self] _ in self?.finish(later: false) }, for: .touchUpInside)
        footer.addArrangedSubview(skip)
        if view.window != nil { field.becomeFirstResponder() }
    }
    /// Lines a step's picture up with its title, past the number.
    private func inset(_ view: UIView) -> UIView {
        let row = SetupStyle.stack([view])
        row.isLayoutMarginsRelativeArrangement = true
        row.layoutMargins = UIEdgeInsets(top: 0, left: 40, bottom: 0, right: 0)
        return row
    }
    private func setPracticeHint(_ text: String) {
        practiceHint?.text = text
        practiceHint?.isHidden = false
        UIAccessibility.post(notification: .announcement, argument: text)
    }
    /// On a short phone the keyboard would cover the field; keep it in view.
    @objc private func keyboardShown() {
        guard stage == .practice, let field = practiceField else { return }
        scroll.layoutIfNeeded()
        scroll.scrollRectToVisible(field.convert(field.bounds, to: scroll).insetBy(dx: 0, dy: -10), animated: true)
    }

    // MARK: How to use it

    private func showTip(_ title: String, _ detail: String?, _ script: DemoScript) {
        heading(title, detail)
        let demo = SetupDemoView(script)
        demo.accessibilityIdentifier = "keyboard-setup-tip-demo"
        content.addArrangedSubview(demo)
        footer.addArrangedSubview(nextButton())
    }

    private func showModes() {
        heading("Three ways to type", "Tap the name at the top of the keyboard to switch.")
        let demo = SetupDemoView(.modes)
        demo.accessibilityIdentifier = "keyboard-setup-tip-demo"
        content.addArrangedSubview(demo)
        content.setCustomSpacing(14, after: demo)
        let rows = [("Nepali + EN", "Nepali, but English words stay English"), ("All Nepali", "Every word in Nepali letters"),
                    ("English", "Plain English, nothing is changed")].map { name, detail -> UIView in
            let title = SetupStyle.label(name, .callout, Graphite.ink, weight: .semibold)
            title.widthAnchor.constraint(equalToConstant: 112).isActive = true
            let row = SetupStyle.stack([title, SetupStyle.label(detail, .footnote)], spacing: 12, axis: .horizontal)
            row.alignment = .center
            row.isLayoutMarginsRelativeArrangement = true
            row.layoutMargins = UIEdgeInsets(top: 9, left: 12, bottom: 9, right: 12)
            row.layer.cornerRadius = 12
            row.layer.borderColor = SetupStyle.ring.cgColor
            row.heightAnchor.constraint(greaterThanOrEqualToConstant: 48).isActive = true
            row.isAccessibilityElement = true
            row.accessibilityLabel = "\(name): \(detail)"
            content.addArrangedSubview(row)
            content.setCustomSpacing(6, after: row)
            return row
        }
        // The row for the mode the picture is in lights up with it.
        let light: (DemoFrame) -> Void = { frame in
            for (index, row) in rows.enumerated() {
                let on = index == frame.mode.rawValue
                row.backgroundColor = on ? SetupStyle.tint : .clear
                row.layer.borderWidth = on ? 1.5 : 0
            }
        }
        demo.onFrame = light
        light(DemoFrame())
        footer.addArrangedSubview(nextButton())
    }

    /// The app records here itself; see VoicePractice. The title stays in place through all states.
    private func showVoice() {
        headingEnd = nil
        voicePage = VoicePracticePage(makePractice(), content: content, footer: footer, inGuide: true, accessSeen: { [keyTaps] in keyTaps.access == .on },
                                      openSettings: { [weak self] trip in
            guard let self else { return }
            self.setup.startVoiceTrip(trip == .access ? .guideAccess : .guideMicrophone)
            self.hasVoiceTrip = true
            self.openSettings()
            // After it, which counts any trip as one for something else.
            if trip == .access { self.keyTaps.askedForAccess() }
        }, leave: { [weak self] in self?.goForward() })
    }
    private func leaveVoice() {
        voicePage?.close()
        voicePage = nil
    }

    private func showPrivacy() {
        setup.markTipsSeen()
        heading("Free, open source and private")
        let shield = UIImageView(image: UIImage(systemName: "lock.shield.fill"))
        shield.tintColor = SetupStyle.blue
        shield.contentMode = .center
        shield.preferredSymbolConfiguration = .init(pointSize: 110)
        shield.accessibilityElementsHidden = true
        let promise = SetupStyle.label("Words you type never leave your device.", .title2, Graphite.ink, weight: .semibold)
        promise.textAlignment = .center
        content.addArrangedSubview(shield)
        content.setCustomSpacing(18, after: shield)
        content.addArrangedSubview(promise)
        content.setCustomSpacing(26, after: promise)
        for (symbol, name, detail) in [("gift", "Free", "No account, no sign-up"),
                                       ("chevron.left.forwardslash.chevron.right", "Open source", "Anyone can read the code on GitHub"),
                                       ("wifi.slash", "Works offline", "Typing never uses the internet")] {
            let icon = UIImageView(image: UIImage(systemName: symbol))
            icon.tintColor = SetupStyle.ring
            icon.contentMode = .center
            icon.preferredSymbolConfiguration = .init(pointSize: 17, weight: .medium)
            icon.backgroundColor = SetupStyle.tint
            icon.layer.cornerRadius = 20
            NSLayoutConstraint.activate([icon.widthAnchor.constraint(equalToConstant: 40), icon.heightAnchor.constraint(equalToConstant: 40)])
            let texts = SetupStyle.stack([SetupStyle.label(name, .headline, Graphite.ink, weight: .semibold), SetupStyle.label(detail, .subheadline)], spacing: 1)
            let row = SetupStyle.stack([icon, texts], spacing: 14, axis: .horizontal)
            row.alignment = .center
            row.isLayoutMarginsRelativeArrangement = true
            row.layoutMargins = UIEdgeInsets(top: 12, left: 14, bottom: 12, right: 14)
            row.backgroundColor = Graphite.surface
            row.layer.cornerRadius = 14
            row.isAccessibilityElement = true
            row.accessibilityLabel = "\(name). \(detail)."
            content.addArrangedSubview(row)
            content.setCustomSpacing(10, after: row)
        }
        let start = SetupStyle.primary("Start typing", nil, id: "keyboard-setup-finish")
        start.addAction(UIAction { [weak self] _ in self?.finishOrOfferKeyTaps() }, for: .touchUpInside)
        footer.addArrangedSubview(start)
    }

    private func finishOrOfferKeyTaps() {
        guard KeyTapsRow.isSupported, keyTaps.access == .off, setup.state != .notOn, setup.claimKeyTapsOffer() else { finish(later: false); return }
        show(.keyTaps)
    }

    /// iOS plays haptics from a keyboard only with Full Access, which the person has to
    /// allow in Settings. Typing never needs it, so this step can always be skipped.
    private func showKeyTaps() {
        heading("Haptic feedback", "Optional. Tap Keyboards, turn on Allow Full Access, then tap Allow.")
        let demo = SettingsRecordingView()
        demo.accessibilityIdentifier = "keyboard-setup-key-taps-demo"
        demo.translatesAutoresizingMaskIntoConstraints = false
        let holder = UIView()
        holder.addSubview(demo)
        content.addArrangedSubview(holder)
        content.setCustomSpacing(16, after: holder)
        let width = demo.widthAnchor.constraint(equalTo: holder.widthAnchor)
        width.priority = .defaultHigh
        // What the words and buttons leave at the normal text size, so nothing scrolls, even on an iPhone SE.
        let room = demo.heightAnchor.constraint(lessThanOrEqualTo: view.safeAreaLayoutGuide.heightAnchor, constant: -350)
        room.priority = .init(999)
        NSLayoutConstraint.activate([
            demo.topAnchor.constraint(equalTo: holder.topAnchor), demo.bottomAnchor.constraint(equalTo: holder.bottomAnchor),
            demo.centerXAnchor.constraint(equalTo: holder.centerXAnchor), demo.widthAnchor.constraint(lessThanOrEqualTo: holder.widthAnchor), width,
            demo.heightAnchor.constraint(greaterThanOrEqualToConstant: 200), room
        ])
        content.addArrangedSubview(SetupStyle.label("Words you type never leave your device, even with Full Access on.", .body))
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

    /// The two taps people make in Settings, then the trip back. iOS shows a link
    /// back to NepType at the top left of Settings; the last picture points at it.
    private func addSteps() {
        addStep(1, "Tap Keyboards", SetupPicture.keyboardsRow())
        addStep(2, "Turn on NepType", SetupPicture.toggle())
        addStep(3, "Come back to NepType", SetupPicture.backLink())
    }
    private func addStep(_ number: Int, _ title: String, _ picture: UIView, gap: CGFloat = 18) {
        let badge = SetupStyle.label(String(number), .headline, .white, weight: .bold)
        badge.textAlignment = .center
        badge.backgroundColor = SetupStyle.blue
        badge.layer.cornerRadius = 14
        badge.clipsToBounds = true
        NSLayoutConstraint.activate([badge.widthAnchor.constraint(equalToConstant: 28), badge.heightAnchor.constraint(equalToConstant: 28)])
        let line = SetupStyle.stack([badge, SetupStyle.label(title, .headline, Graphite.ink, weight: .semibold)], spacing: 12, axis: .horizontal)
        line.alignment = .center
        line.isAccessibilityElement = true
        line.accessibilityLabel = "Step \(number). \(title)."
        content.addArrangedSubview(line)
        content.setCustomSpacing(8, after: line)
        content.addArrangedSubview(picture)
        content.setCustomSpacing(gap, after: picture)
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
            updateHeader()
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            // Let the keyboard finish the word before the field goes away.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { [weak self] in
                guard let self, self.stage == .practice else { return }
                self.show(.modes)
            }
        } else if text.hasSuffix(" ") {
            setPracticeHint("That was another keyboard. Hold the globe or emoji key, choose NepType, then type namaste again.")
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
        setPracticeHint("Once NepType is chosen, type namaste, then space.")
    }
    func textFieldShouldReturn(_ textField: UITextField) -> Bool { false }
}

/// The haptic feedback switch in the app's settings, with what is still needed for it to work.
final class KeyTapsRow: UIStackView {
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

/// Simple drawings of what to tap, laid out like the iOS Settings app. Drawn rather
/// than captured, so they stay sharp and do not go stale with each iOS version.
/// Hidden from VoiceOver, which reads the step text instead.
enum SetupPicture {
    private static let group = UIColor(white: 28/255, alpha: 1)

    static func keyboardsRow() -> UIView {
        let icon = UIImageView(image: UIImage(systemName: "keyboard"))
        icon.tintColor = .white
        icon.contentMode = .center
        icon.preferredSymbolConfiguration = .init(pointSize: 13)
        icon.backgroundColor = UIColor(white: 142/255, alpha: 1)
        icon.layer.cornerRadius = 7
        NSLayoutConstraint.activate([icon.widthAnchor.constraint(equalToConstant: 29), icon.heightAnchor.constraint(equalToConstant: 29)])
        let chevron = UIImageView(image: UIImage(systemName: "chevron.right"))
        chevron.tintColor = UIColor(white: 111/255, alpha: 1)
        chevron.preferredSymbolConfiguration = .init(pointSize: 13, weight: .semibold)
        chevron.setContentHuggingPriority(.required, for: .horizontal)
        return panel([row("Keyboards", icon: icon, accessory: chevron, target: true)])
    }
    /// Full Access is drawn switched off: typing does not need it, and people stop at that row.
    static func toggle() -> UIView {
        func control(_ on: Bool) -> UISwitch {
            let control = UISwitch()
            control.isOn = on
            control.isUserInteractionEnabled = false
            return control
        }
        let access = row("Allow Full Access", icon: nil, accessory: control(false), target: false)
        access.alpha = 0.45
        return panel([row("NepType", icon: nil, accessory: control(true), target: true), access])
    }
    /// The top of the Settings screen, with the link iOS adds back to the app it was opened from.
    static func backLink() -> UIView {
        let link = SetupStyle.label("◀ NepType", .subheadline, UIColor(red: 76/255, green: 141/255, blue: 1, alpha: 1), weight: .semibold)
        link.numberOfLines = 1
        let pill = SetupStyle.stack([link])
        pill.isLayoutMarginsRelativeArrangement = true
        pill.layoutMargins = UIEdgeInsets(top: 5, left: 9, bottom: 5, right: 9)
        pill.backgroundColor = SetupStyle.tint
        pill.layer.cornerRadius = 9
        ring(pill)
        let island = UIView(), battery = UIView()
        island.backgroundColor = .black
        island.layer.cornerRadius = 13
        battery.backgroundColor = Graphite.ink
        battery.layer.cornerRadius = 3
        NSLayoutConstraint.activate([island.widthAnchor.constraint(equalToConstant: 90), island.heightAnchor.constraint(equalToConstant: 26),
                                     battery.widthAnchor.constraint(equalToConstant: 26), battery.heightAnchor.constraint(equalToConstant: 12)])
        let bar = SetupStyle.stack([pill, UIView(), battery], spacing: 8, axis: .horizontal)
        bar.alignment = .center
        bar.isLayoutMarginsRelativeArrangement = true
        bar.layoutMargins = UIEdgeInsets(top: 10, left: 12, bottom: 10, right: 12)
        bar.backgroundColor = group
        bar.layer.cornerRadius = 10
        island.translatesAutoresizingMaskIntoConstraints = false
        bar.addSubview(island)
        NSLayoutConstraint.activate([island.centerXAnchor.constraint(equalTo: bar.centerXAnchor), island.centerYAnchor.constraint(equalTo: bar.centerYAnchor)])
        return panel([bar], grouped: false)
    }

    /// A black card holding one Settings group.
    private static func panel(_ rows: [UIView], grouped: Bool = true) -> UIView {
        let inner = SetupStyle.stack(rows, spacing: 0)
        if grouped {
            inner.backgroundColor = group
            inner.layer.cornerRadius = 10
        }
        let stack = SetupStyle.stack([inner])
        stack.backgroundColor = .black
        stack.layer.cornerRadius = 14
        stack.isLayoutMarginsRelativeArrangement = true
        stack.layoutMargins = UIEdgeInsets(top: 8, left: 8, bottom: 8, right: 8)
        stack.accessibilityElementsHidden = true
        return stack
    }
    private static func row(_ title: String, icon: UIView?, accessory: UIView?, target: Bool) -> UIView {
        let label = SetupStyle.label(title, .callout, Graphite.ink)
        var views: [UIView] = []
        if let icon { views.append(icon) }
        views += [label, UIView()]
        if let accessory { views.append(accessory) }
        let row = SetupStyle.stack(views, spacing: 12, axis: .horizontal)
        row.alignment = .center
        row.isLayoutMarginsRelativeArrangement = true
        row.layoutMargins = UIEdgeInsets(top: 6, left: 12, bottom: 6, right: 12)
        row.layer.cornerRadius = 10
        row.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        if target {
            ring(row)
            row.backgroundColor = SetupStyle.tint
        }
        return row
    }
    private static func ring(_ view: UIView) {
        view.layer.borderWidth = 2
        view.layer.borderColor = SetupStyle.ring.cgColor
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
