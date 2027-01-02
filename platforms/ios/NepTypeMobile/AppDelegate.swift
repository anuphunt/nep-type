import SwiftUI
import UIKit

#if !NEPTYPE_CONTAINER_TEST
@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        AppVoice.appStarted()
        WordUpdates.registerTask()
        return true
    }
    func application(_ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: "Default Configuration", sessionRole: connectingSceneSession.role)
        configuration.delegateClass = SceneDelegate.self
        return configuration
    }
}
#endif

/// iOS 27 requires UIScene lifecycle adoption; apps that create their window
/// in the app delegate are terminated at launch.
///
/// iOS may connect the scene when it starts the app in the background for a word check, on a locked
/// phone too. The draft cannot be read then, and a pad without it would later save an empty one in its
/// place. So nothing is made or counted until the scene comes to the front.
final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    // Tests put their own in place of these.
    var makePad: () -> WelcomeViewController = { WelcomeViewController() }
    var readAppearance: () -> Void = { _ = AppearanceManager.shared.preference }
    var startAnalytics: () -> Void = { AppAnalytics.shared.start() }
    lazy var words = WordUpdates.shared
    /// Links that came while there was no pad.
    private var waitingLinks: [URL] = []
    private var pad: WelcomeViewController? { window?.rootViewController as? WelcomeViewController }

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) { open(connectionOptions.urlContexts.map(\.url)) }
    func scene(_ scene: UIScene, openURLContexts contexts: Set<UIOpenURLContext>) { open(contexts.map(\.url)) }
    func open(_ links: [URL]) {
        guard let pad else { waitingLinks += links; return }
        if links.contains(where: { AppVoice.opened($0) }) { pad.showVoiceScreen() }
        else if links.contains(where: { WelcomeViewController.opensMyWords($0) }) { pad.openMyWords() }
    }
    func sceneWillEnterForeground(_ scene: UIScene) {
        guard window == nil, let windowScene = scene as? UIWindowScene else { return }
        // Resolve and record the appearance before analytics writes its own keys, so a fresh install is
        // not mistaken for an existing one and left on Dark. Not at launch: before the phone's first
        // unlock the saved settings cannot be read, and an existing install would look fresh.
        readAppearance()
        startAnalytics()
        let window = UIWindow(windowScene: windowScene)
        window.rootViewController = makePad()
        window.makeKeyAndVisible()
        self.window = window
        let links = waitingLinks
        waitingLinks = []
        open(links)
    }
    func sceneDidBecomeActive(_ scene: UIScene) {
        AppAnalytics.shared.becameActive()
        AppVoice.session.becameActive()
        words.opened()
    }
    func sceneDidEnterBackground(_ scene: UIScene) {
        // Without a pad the person never opened the app, and what waits to be counted stays.
        guard let pad else { return }
        pad.flushDraft()
        guard AppAnalytics.shared.isEnabled else { return }
        // iOS suspends the app moments after it leaves the screen. Ask for a few seconds so the
        // queued events are sent now and not at the next open, which may never come.
        let app = UIApplication.shared
        var task = UIBackgroundTaskIdentifier.invalid
        let end = {
            guard task != .invalid else { return }
            app.endBackgroundTask(task)
            task = .invalid
        }
        task = app.beginBackgroundTask(withName: "analytics", expirationHandler: end)
        AppAnalytics.shared.backgrounded()
        DispatchQueue.main.asyncAfter(deadline: .now() + 8, execute: end)
    }
}

/// The device being set up, so iPad users are not told to open iPhone settings.
enum DeviceCopy {
    static var name: String { UIDevice.current.userInterfaceIdiom == .pad ? "iPad" : "iPhone" }
}

/// A sheet that says when it has gone, by a button or a swipe.
final class ClosingSheet: UIViewController, UIAdaptivePresentationControllerDelegate {
    var onClose: () -> Void = {}
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        presentationController?.delegate = self
    }
    override func dismiss(animated flag: Bool, completion: (() -> Void)? = nil) {
        super.dismiss(animated: flag) { [onClose] in onClose(); completion?() }
    }
    func presentationControllerDidDismiss(_ presentationController: UIPresentationController) { onClose() }
}

/// Standalone local typing pad with a first-launch keyboard setup guide.
final class WelcomeViewController: UIViewController, UITextViewDelegate {
    private weak var keyTapsRow: KeyTapsRow?
    /// A new key for the six-page guide, so people updating from the older one see it once too.
    private static let setupPresentedKey = "neptype.keyboardSetupPresented.v2"
    private let setupDefaults: UserDefaults
    private let experience: LocalExperience
    private var draftSave: DispatchWorkItem?
    private let keyboardSetup: KeyboardSetup
    private let setupLink = UIButton(type: .system)
    private let setupBanner = UIStackView()
    private let updates: UpdateCheck
    private let updateBanner = UIStackView()
    private let updateDetail = UILabel()
    /// The pad starts under the toolbar, or under the banner while it shows.
    private var padBelowToolbar: NSLayoutConstraint?
    private var padBelowBanner: NSLayoutConstraint?
    private var copyPrompt: CopyPromptView?
    private weak var suggestionDock: UIView?
    private var shareButton: UIButton?
    private let wrongWord = UIButton(type: .system)
    /// The word at the cursor, for "Wrong word?". Empty when the cursor is not on a word.
    private var shownWord = WordReport()
    private let input = UITextView()
    private let inputHint = UILabel()
    private let output = UITextView()
    /// The example's Nepali, shown greyed in the output box while the Roman box shows the example.
    private let outputHint = UILabel()
    /// The Roman box's placeholder; the Nepali box shows what the engine makes of it.
    static let exampleSource = "aba nepalima message lekhna sajilo bhayo"
    private let candidates = UIStackView()
    private let mode = OutputModeControl(names: ["Nepali + EN", "All Nepali"])
    private var modeWidth: NSLayoutConstraint?
    private var appearanceSwitch: FlagSwitchControl!
    private let appearance = AppearanceManager.shared
    private var compactMode = false
    private let copy = IconButton(type: .system)
    private let status = UILabel()
    private var brandWordmark: UILabel?
    private var composer = Composer()
    private let queue = DispatchQueue(label: "app.neptype.pad.render", qos: .userInitiated)
    private var generation = 0
    private var copyGeneration = 0
    private var syncing = false
    private var points: CGFloat = 18
    private var work: DispatchWorkItem?
    private var userEditedPad = false
    private var lastPadLength = 0
    /// App-open prompts (resume setup, how did you hear). Off in layout tests.
    private let openPrompts: Bool
    private var launchHandled = false
    private var backgroundedAt: Date?
    private let reviewRequest: ReviewRequest
    private let showReviewPrompt: @MainActor (UIWindowScene) -> Void
    /// How long the pad must stay quiet before a rating request.
    private let reviewDelay: TimeInterval
    private var reviewWait: DispatchWorkItem?
    /// The text in the pad was already counted, so copying it twice is one success.
    private var successCounted = false
    /// Copied or shared, with nothing typed since: coming back means they used it.
    private var finishedText = false
    /// Another prompt or a problem was shown on this visit, so it is not the time to ask.
    private var reviewBlockedThisVisit = false
    /// The voice screen was asked for before the pad was on screen.
    private var voiceWaits = false
    private var hasVoiceTrip = false
    /// My words was asked for before the pad was on screen.
    private var myWordsWaits = false
    private let myWords: MyWords
    private let shortcuts: Shortcuts
    /// Reports saved in the keyboard, each opened once in the form.
    private let savedReports: () -> [(id: String, report: [String: String])]
    private let removeSavedReport: (String) -> Void
    private var analyticsMode: AppAnalytics.Mode { mode.selectedSegmentIndex == 0 ? .mixed : .allNepali }

    init(setupDefaults: UserDefaults = .standard, keyboardSetup: KeyboardSetup? = nil, openPrompts: Bool = true,
         updates: UpdateCheck? = nil, reviewRequest: ReviewRequest? = nil, reviewDelay: TimeInterval = 2,
         showReviewPrompt: @escaping @MainActor (UIWindowScene) -> Void = ReviewRequest.showSystemPrompt,
         savedReports: @escaping () -> [(id: String, report: [String: String])] = { ReportMailbox().waiting() },
         removeSavedReport: @escaping (String) -> Void = { ReportMailbox().remove($0) }, myWords: MyWords = .shared(), shortcuts: Shortcuts = .shared(),
         experience: LocalExperience? = nil) {
        self.setupDefaults = setupDefaults
        self.myWords = myWords
        self.shortcuts = shortcuts
        self.savedReports = savedReports
        self.removeSavedReport = removeSavedReport
        self.keyboardSetup = keyboardSetup ?? KeyboardSetup(defaults: setupDefaults)
        self.openPrompts = openPrompts
        self.updates = updates ?? UpdateCheck(defaults: setupDefaults)
        self.reviewRequest = reviewRequest ?? ReviewRequest(defaults: setupDefaults)
        self.reviewDelay = reviewDelay
        self.showReviewPrompt = showReviewPrompt
        #if NEPTYPE_CONTAINER_TEST
        self.experience = experience ?? LocalExperience(defaults: setupDefaults, persistent: false)
        #else
        self.experience = experience ?? LocalExperience(defaults: setupDefaults)
        #endif
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) {
        setupDefaults = .standard
        keyboardSetup = KeyboardSetup()
        experience = LocalExperience()
        openPrompts = true
        updates = UpdateCheck()
        reviewRequest = ReviewRequest()
        reviewDelay = 2
        showReviewPrompt = ReviewRequest.showSystemPrompt
        savedReports = { ReportMailbox().waiting() }
        removeSavedReport = { ReportMailbox().remove($0) }
        myWords = .shared()
        shortcuts = .shared()
        super.init(coder: coder)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        appearance.apply(to: view.window)
        if !launchHandled {
            launchHandled = true
            appOpened()
        }
        // Also after a full-screen guide that covered the banner closes.
        countUpdateBanner()
        if voiceWaits { showVoiceScreen(); return }
        if myWordsWaits { openMyWords(); return }
        guard !setupDefaults.bool(forKey: Self.setupPresentedKey), presentedViewController == nil else { return }
        // Everyone sees the whole guide once, from its first page, whether or not the keyboard is on.
        // Someone who turned it on earlier reaches practice through "It's already on" on the next page.
        presentKeyboardSetup(start: .invite)
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = AppTheme.background
        view.addAmbientBackground()
        let scroll = UIScrollView()
        scroll.accessibilityIdentifier = "typing-pad-scroll"
        scroll.keyboardDismissMode = .interactive
        scroll.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scroll)
        scroll.contentInsetAdjustmentBehavior = .never
        scroll.alwaysBounceVertical = true
        let mark = UIImageView(image: UIImage(named: "NepTypeMark"))
        mark.contentMode = .scaleAspectFit
        mark.layer.cornerRadius = 7
        mark.layer.cornerCurve = .continuous
        mark.clipsToBounds = true
        mark.widthAnchor.constraint(equalToConstant: 32).isActive = true
        mark.heightAnchor.constraint(equalToConstant: 32).isActive = true
        let wordmark = label("NepType", size: 15, color: AppTheme.ink)
        wordmark.numberOfLines = 1
        brandWordmark = wordmark
        let brand = row([mark, wordmark], spacing: 6)
        brand.isAccessibilityElement = true
        brand.accessibilityLabel = "NepType"
        mode.selectedSegmentIndex = 0
        mode.accessibilityLabel = "Output mode"
        mode.accessibilityIdentifier = "language-switch"
        mode.selectedSegmentTintColor = AppTheme.line
        mode.setTitleTextAttributes([.foregroundColor: AppTheme.muted, .font: UIFont.systemFont(ofSize: 11)], for: .normal)
        mode.setTitleTextAttributes([.foregroundColor: AppTheme.ink], for: .selected)
        let width = mode.widthAnchor.constraint(equalToConstant: 166)
        width.isActive = true
        modeWidth = width
        mode.heightAnchor.constraint(equalToConstant: 36).isActive = true
        mode.addTarget(self, action: #selector(modeChanged), for: .valueChanged)
        let help = icon("gearshape", label: "Settings and help", action: #selector(showHelp))
        help.accessibilityIdentifier = "typing-help"
        let share = actionButton(symbol: "square.and.arrow.up", label: "Share output")
        share.accessibilityIdentifier = "share-output"
        share.addTarget(self, action: #selector(shareOutput(_:)), for: .touchUpInside)
        shareButton = share
        let pref = appearance.preference
        let initialDark = pref == .dark || (pref == .system && traitCollection.userInterfaceStyle == .dark)
        appearanceSwitch = FlagSwitchControl(preference: pref, dark: initialDark, onToggle: { [weak self] in self?.toggleAppearance() })
        appearanceSwitch.accessibilityIdentifier = "appearance-switch"
        let gap = UIView()
        let toolbar = row([brand, gap, mode, appearanceSwitch, help], spacing: 8)
        toolbar.setCustomSpacing(0, after: gap)
        toolbar.accessibilityIdentifier = "typing-toolbar"
        toolbar.heightAnchor.constraint(equalToConstant: 44).isActive = true
        toolbar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(toolbar)
        setupLink.accessibilityIdentifier = "keyboard-setup-link"
        setupLink.accessibilityHint = "Shows how to turn on and choose the NepType keyboard."
        setupLink.addTarget(self, action: #selector(showKeyboardSetup), for: .touchUpInside)
        setupBanner.addArrangedSubview(setupLink)
        setupBanner.alignment = .center
        setupBanner.distribution = .equalCentering
        setupBanner.axis = .vertical
        setupBanner.accessibilityIdentifier = "keyboard-setup-banner"
        configure(input, editable: true)
        input.accessibilityLabel = "Roman input"
        input.accessibilityIdentifier = "roman-input"
        input.delegate = self
        inputHint.text = Self.exampleSource
        inputHint.textColor = AppTheme.muted
        inputHint.numberOfLines = 0
        inputHint.isUserInteractionEnabled = false
        inputHint.isAccessibilityElement = false
        inputHint.translatesAutoresizingMaskIntoConstraints = false
        input.addSubview(inputHint)
        NSLayoutConstraint.activate([
            inputHint.topAnchor.constraint(equalTo: input.frameLayoutGuide.topAnchor, constant: 10),
            inputHint.leadingAnchor.constraint(equalTo: input.frameLayoutGuide.leadingAnchor, constant: 15),
            inputHint.trailingAnchor.constraint(equalTo: input.frameLayoutGuide.trailingAnchor, constant: -15)
        ])
        input.autocapitalizationType = .none
        // Tells the NepType keyboard that this box converts what is typed itself, so the
        // keyboard types plain Roman letters here (see KeyboardViewController.romanInputContentType).
        input.textContentType = UITextContentType(rawValue: "app.neptype.roman-input")
        input.autocorrectionType = .no
        input.smartQuotesType = .no
        input.smartDashesType = .no
        input.keyboardAppearance = .default
        input.heightAnchor.constraint(greaterThanOrEqualToConstant: 96).isActive = true
        let clear = UIButton(type: .system)
        clear.setTitle("Clear", for: .normal)
        clear.titleLabel?.font = .systemFont(ofSize: 12)
        clear.tintColor = AppTheme.muted
        clear.accessibilityIdentifier = "clear"
        clear.widthAnchor.constraint(equalToConstant: 44).isActive = true
        clear.heightAnchor.constraint(equalToConstant: 44).isActive = true
        clear.addTarget(self, action: #selector(clearText), for: .touchUpInside)
        let source = panel(input, heading: "Roman input", action: clear)
        let dock = UIView()
        dock.accessibilityIdentifier = "suggestion-dock"
        dock.backgroundColor = AppTheme.surface
        dock.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(dock)
        let dockLine = UIView()
        dockLine.backgroundColor = AppTheme.line
        dockLine.translatesAutoresizingMaskIntoConstraints = false
        dock.addSubview(dockLine)
        let candidateScroll = UIScrollView()
        candidateScroll.accessibilityIdentifier = "word-suggestions"
        candidateScroll.showsHorizontalScrollIndicator = false
        candidateScroll.accessibilityLabel = "Word suggestions"
        candidateScroll.translatesAutoresizingMaskIntoConstraints = false
        dock.addSubview(candidateScroll)
        candidates.axis = .horizontal
        candidates.spacing = 8
        candidates.distribution = .fillEqually
        candidates.translatesAutoresizingMaskIntoConstraints = false
        candidateScroll.addSubview(candidates)
        NSLayoutConstraint.activate([
            candidates.leadingAnchor.constraint(equalTo: candidateScroll.contentLayoutGuide.leadingAnchor, constant: 4),
            candidates.trailingAnchor.constraint(equalTo: candidateScroll.contentLayoutGuide.trailingAnchor, constant: -4),
            candidates.widthAnchor.constraint(greaterThanOrEqualTo: candidateScroll.frameLayoutGuide.widthAnchor, constant: -8),
            candidates.topAnchor.constraint(equalTo: candidateScroll.contentLayoutGuide.topAnchor, constant: 4),
            candidates.bottomAnchor.constraint(equalTo: candidateScroll.contentLayoutGuide.bottomAnchor, constant: -4),
            candidates.heightAnchor.constraint(equalTo: candidateScroll.frameLayoutGuide.heightAnchor, constant: -8)
        ])
        configure(output, editable: false)
        output.accessibilityLabel = "Nepali output"
        output.accessibilityIdentifier = "nepali-output"
        // With the 44-point report row below, the panel is as tall as before.
        output.heightAnchor.constraint(greaterThanOrEqualToConstant: 70).isActive = true
        outputHint.textColor = AppTheme.muted
        outputHint.numberOfLines = 0
        outputHint.isUserInteractionEnabled = false
        outputHint.isAccessibilityElement = false
        outputHint.accessibilityIdentifier = "nepali-output-hint"
        outputHint.translatesAutoresizingMaskIntoConstraints = false
        output.addSubview(outputHint)
        NSLayoutConstraint.activate([
            outputHint.topAnchor.constraint(equalTo: output.frameLayoutGuide.topAnchor, constant: 10),
            outputHint.leadingAnchor.constraint(equalTo: output.frameLayoutGuide.leadingAnchor, constant: 15),
            outputHint.trailingAnchor.constraint(equalTo: output.frameLayoutGuide.trailingAnchor, constant: -15)
        ])
        copy.configuration = actionStyle(symbol: "doc.on.doc")
        styleAction(copy)
        copy.accessibilityLabel = "Copy text"
        copy.accessibilityIdentifier = "copy-output"
        copy.addTarget(self, action: #selector(copyText), for: .touchUpInside)
        status.font = .preferredFont(forTextStyle: .caption1)
        status.textColor = AppTheme.muted
        status.accessibilityIdentifier = "status"
        status.isHidden = true
        // Icon-only Share and Copy sit in the Nepali panel's header: both act on that text,
        // and the header adds no height, so the pad still fits above the keyboard.
        // The two glyphs sit close together; their 44-point targets overlap and split the overlap evenly.
        let overlap: CGFloat = 18
        let actions = row([share, copy], spacing: -overlap)
        share.sharedEdges.right = overlap / 2
        copy.sharedEdges.left = overlap / 2
        actions.accessibilityIdentifier = "output-actions"
        let result = panel(output, heading: "नेपाली", action: actions, feedback: status)
        var wrongStyle = UIButton.Configuration.plain()
        wrongStyle.title = "Wrong word?"
        wrongStyle.image = UIImage(systemName: "flag", withConfiguration: UIImage.SymbolConfiguration(textStyle: .subheadline))
        wrongStyle.imagePadding = 8
        wrongStyle.baseForegroundColor = AppTheme.ink
        wrongStyle.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in
            var changed = attributes
            changed.font = UIFontMetrics(forTextStyle: .subheadline).scaledFont(for: .systemFont(ofSize: 15), maximumPointSize: 21)
            return changed
        }
        wrongWord.configuration = wrongStyle
        wrongWord.accessibilityIdentifier = "wrong-word"
        wrongWord.accessibilityHint = "Opens a form to tell us about it."
        wrongWord.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            self.openReport(self.shownWord, from: self)
        }, for: .touchUpInside)
        let reportRow = row([UIView(), wrongWord], spacing: 0)
        wrongWord.heightAnchor.constraint(equalToConstant: 44).isActive = true
        (result as? UIStackView)?.addArrangedSubview(reportRow)
        makeUpdateBanner()
        view.addSubview(updateBanner)
        let belowToolbar = scroll.topAnchor.constraint(equalTo: toolbar.bottomAnchor)
        padBelowToolbar = belowToolbar
        padBelowBanner = scroll.topAnchor.constraint(equalTo: updateBanner.bottomAnchor)
        // The setup button sits right above the Roman box and is centred with the boxes.
        let content = UIStackView(arrangedSubviews: [setupBanner, source, result])
        content.accessibilityIdentifier = "document-stack"
        content.axis = .vertical
        content.spacing = 12
        // The button's 44-point touch area has 7 clear points below its 30-point pill.
        content.setCustomSpacing(1, after: setupBanner)
        content.translatesAutoresizingMaskIntoConstraints = false
        let canvas = UIView()
        canvas.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(canvas)
        canvas.addSubview(content)
        let toolbarWidth = toolbar.widthAnchor.constraint(equalTo: view.safeAreaLayoutGuide.widthAnchor, constant: -32)
        toolbarWidth.priority = .init(999)
        let contentWidth = content.widthAnchor.constraint(equalTo: canvas.widthAnchor, constant: -32)
        contentWidth.priority = .init(999)
        let dockWidth = candidateScroll.widthAnchor.constraint(equalTo: view.safeAreaLayoutGuide.widthAnchor, constant: -16)
        dockWidth.priority = .init(999)
        let preferredCanvasHeight = canvas.heightAnchor.constraint(equalTo: scroll.frameLayoutGuide.heightAnchor)
        preferredCanvasHeight.priority = .defaultLow
        NSLayoutConstraint.activate([
            toolbar.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 4),
            toolbar.centerXAnchor.constraint(equalTo: view.safeAreaLayoutGuide.centerXAnchor),
            toolbar.widthAnchor.constraint(lessThanOrEqualToConstant: 400), toolbarWidth,
            toolbar.leadingAnchor.constraint(greaterThanOrEqualTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 16),
            toolbar.trailingAnchor.constraint(lessThanOrEqualTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -16),
            // UIKit moves this edge with the software keyboard, including
            // interactive dismissal. The candidate strip never overlays it.
            dock.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor),
            dock.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            dock.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            dock.heightAnchor.constraint(equalToConstant: 52),
            dockLine.leadingAnchor.constraint(equalTo: dock.leadingAnchor),
            dockLine.trailingAnchor.constraint(equalTo: dock.trailingAnchor),
            dockLine.topAnchor.constraint(equalTo: dock.topAnchor),
            dockLine.heightAnchor.constraint(equalToConstant: 1 / UIScreen.main.scale),
            candidateScroll.topAnchor.constraint(equalTo: dock.topAnchor),
            candidateScroll.bottomAnchor.constraint(equalTo: dock.bottomAnchor),
            candidateScroll.centerXAnchor.constraint(equalTo: view.safeAreaLayoutGuide.centerXAnchor),
            candidateScroll.widthAnchor.constraint(lessThanOrEqualToConstant: 392), dockWidth,
            scroll.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor),
            updateBanner.topAnchor.constraint(equalTo: toolbar.bottomAnchor, constant: 8),
            updateBanner.leadingAnchor.constraint(equalTo: toolbar.leadingAnchor),
            updateBanner.trailingAnchor.constraint(equalTo: toolbar.trailingAnchor),
            belowToolbar,
            setupLink.heightAnchor.constraint(greaterThanOrEqualToConstant: 44),
            scroll.bottomAnchor.constraint(equalTo: dock.topAnchor),
            canvas.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
            canvas.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
            canvas.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
            canvas.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
            canvas.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor),
            canvas.heightAnchor.constraint(greaterThanOrEqualTo: scroll.frameLayoutGuide.heightAnchor), preferredCanvasHeight,
            // Center short documents in the available space. Long documents
            // and large text grow the scroll canvas instead of being clipped.
            content.centerXAnchor.constraint(equalTo: canvas.centerXAnchor),
            content.centerYAnchor.constraint(equalTo: canvas.centerYAnchor),
            content.widthAnchor.constraint(lessThanOrEqualToConstant: 360), contentWidth,
            content.leadingAnchor.constraint(greaterThanOrEqualTo: canvas.leadingAnchor, constant: 16),
            content.trailingAnchor.constraint(lessThanOrEqualTo: canvas.trailingAnchor, constant: -16),
            content.topAnchor.constraint(greaterThanOrEqualTo: canvas.topAnchor, constant: 12),
            content.bottomAnchor.constraint(lessThanOrEqualTo: canvas.bottomAnchor, constant: -12)
        ])
        suggestionDock = dock
        updates.onChange = { [weak self] in self?.updateSetupBanner() }
        updateSetupBanner()
        // Settings can also be opened from help, with no setup sheet to return to.
        NotificationCenter.default.addObserver(self, selector: #selector(becameActive), name: UIApplication.didBecomeActiveNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(enteredBackground), name: UIApplication.didEnterBackgroundNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(willEnterForeground), name: UIApplication.willEnterForegroundNotification, object: nil)
        applyFonts()
        input.text = ""
        composer.setSource(input.text)
        myWords.load()
        composer.setMyWords(MyWords.current)
        if experience.restore(into: &composer) {
            input.text = composer.state.source
            input.selectedRange = NSRange(location: (input.text as NSString).length, length: 0)
            mode.selectedSegmentIndex = composer.state.language == .allNepali ? 1 : 0
            userEditedPad = true
        }
        lastPadLength = (input.text as NSString).length
        inputHint.isHidden = !input.text.isEmpty
        refresh()
        updates.check()
    }

    private func configure(_ text: UITextView, editable: Bool) {
        text.isEditable = editable
        text.isSelectable = true
        text.isScrollEnabled = false
        text.backgroundColor = .clear
        text.textColor = AppTheme.ink
        text.tintColor = AppTheme.accent
        text.textContainerInset = UIEdgeInsets(top: 10, left: 10, bottom: 12, right: 10)
        text.adjustsFontForContentSizeCategory = true
    }
    private func applyFonts() {
        input.font = UIFontMetrics(forTextStyle: .body).scaledFont(for: .monospacedSystemFont(ofSize: points, weight: .regular))
        output.font = UIFontMetrics(forTextStyle: .title3).scaledFont(for: .systemFont(ofSize: points + 6))
        inputHint.font = input.font
        outputHint.font = output.font
    }
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        // Keep the output-mode and help controls usable on narrow phones.
        let width = view.safeAreaLayoutGuide.layoutFrame.width
        brandWordmark?.isHidden = width < 430
        if width > 0 {
            let narrow = width < 360
            if narrow != compactMode {
                compactMode = narrow
                mode.removeAllSegments()
                // The narrow titles are abbreviations; VoiceOver still reads the full names.
                let titles = narrow ? ["ने+EN", "ने"] : mode.names
                for (i, title) in titles.enumerated() { mode.insertSegment(withTitle: title, at: i, animated: false) }
                mode.selectedSegmentIndex = composer.state.language == .allNepali ? 1 : 0
                modeWidth?.constant = narrow ? 112 : 166
            }
        }
    }
    private func toggleAppearance() {
        let oldDark = view.traitCollection.userInterfaceStyle == .dark
        let next = AppearancePreference.tapped(resolvedDark: oldDark)
        let newDark = next.resolvedDark(systemDark: AppearanceManager.systemIsDark())
        appearance.set(next, in: view.window, lifted: appearanceSwitch) { _, _, _, newPref in
            FlagSwitchControl(preference: newPref, dark: newDark, fromDark: oldDark, onToggle: nil)
        }
        appearanceSwitch.setState(preference: next, dark: newDark, animated: false)
    }
    private func label(_ text: String, size: CGFloat, color: UIColor = AppTheme.muted) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = UIFontMetrics(forTextStyle: .body).scaledFont(for: .systemFont(ofSize: size))
        label.textColor = color
        label.numberOfLines = 0
        label.adjustsFontForContentSizeCategory = true
        return label
    }
    private func row(_ views: [UIView], spacing: CGFloat) -> UIStackView {
        let row = UIStackView(arrangedSubviews: views)
        row.axis = .horizontal; row.alignment = .center; row.spacing = spacing
        return row
    }
    private func icon(_ name: String, label: String, action: Selector) -> UIButton {
        let button = UIButton(type: .system)
        button.setImage(UIImage(systemName: name), for: .normal)
        button.tintColor = AppTheme.muted
        button.accessibilityLabel = label
        button.widthAnchor.constraint(equalToConstant: 44).isActive = true
        button.heightAnchor.constraint(equalToConstant: 44).isActive = true
        button.addTarget(self, action: action, for: .touchUpInside)
        return button
    }
    /// Icon-only header button: a small glyph in a 44-point tap target, labelled for VoiceOver.
    private func actionStyle(symbol: String) -> UIButton.Configuration {
        var style = UIButton.Configuration.plain()
        style.image = UIImage(systemName: symbol)
        style.preferredSymbolConfigurationForImage = UIImage.SymbolConfiguration(pointSize: 20, weight: .regular, scale: .small)
        style.baseForegroundColor = AppTheme.ink
        style.contentInsets = .zero
        return style
    }
    private func styleAction(_ button: UIButton) {
        button.heightAnchor.constraint(equalToConstant: 44).isActive = true
        button.widthAnchor.constraint(equalToConstant: 44).isActive = true
        button.setContentCompressionResistancePriority(.required, for: .horizontal)
    }
    private func actionButton(symbol: String, label: String) -> IconButton {
        let button = IconButton(configuration: actionStyle(symbol: symbol))
        button.accessibilityLabel = label
        styleAction(button)
        return button
    }
    private func setCopyFeedback(_ copied: Bool) {
        copy.configuration?.image = UIImage(systemName: copied ? "checkmark" : "doc.on.doc")
        copy.accessibilityValue = copied ? "Copied" : nil
    }
    private func panel(_ text: UITextView, heading: String, action: UIView?, feedback: UILabel? = nil) -> UIView {
        let title = label(heading, size: 12)
        title.numberOfLines = 1
        title.adjustsFontSizeToFitWidth = true
        title.minimumScaleFactor = 0.8
        var views: [UIView] = [title, UIView()]
        if let feedback { views.append(feedback) }
        if let action { views.append(action) }
        let header = row(views, spacing: 8)
        header.heightAnchor.constraint(equalToConstant: 44).isActive = true
        header.isLayoutMarginsRelativeArrangement = true
        header.layoutMargins = UIEdgeInsets(top: 0, left: 12, bottom: 0, right: 6)
        let divider = UIView()
        divider.backgroundColor = AppTheme.line
        divider.heightAnchor.constraint(equalToConstant: 1 / UIScreen.main.scale).isActive = true
        let panel = UIStackView(arrangedSubviews: [header, divider, text])
        panel.axis = .vertical
        panel.backgroundColor = AppTheme.surface
        panel.layer.cornerRadius = 9
        panel.layer.borderWidth = 1
        panel.themedBorder(AppTheme.line, width: 1)
        panel.clipsToBounds = true
        return panel
    }

    func textViewDidBeginEditing(_ textView: UITextView) {
        guard textView === input else { return }
        inputHint.isHidden = true
        outputHint.isHidden = true
        updateSetupBanner()
    }
    func textViewDidEndEditing(_ textView: UITextView) {
        guard textView === input else { return }
        inputHint.isHidden = !input.text.isEmpty
        outputHint.isHidden = inputHint.isHidden
        updateSetupBanner()
    }
    func textViewDidChange(_ textView: UITextView) {
        guard !syncing, textView === input else { return }
        userEditedPad = true
        textEdited()
        if !input.text.isEmpty { AppAnalytics.shared.usedPad(mode: analyticsMode) }
        countFinishedWord()
        let caret = composer.setSource(input.text, caret: input.selectedRange.location)
        showRewrittenPadText(caret)
        scheduleDraftSave()
        refresh()
    }
    /// The engine rewrites the text when a mark takes the place of a chosen word's
    /// space; the field then shows its text, with the caret the engine gives.
    private func showRewrittenPadText(_ caret: Int?) {
        guard composer.state.source != input.text else { return }
        syncing = true
        input.text = composer.state.source
        input.selectedRange = NSRange(location: min(caret ?? input.selectedRange.location, (input.text as NSString).length), length: 0)
        syncing = false
    }
    /// One count when a space or punctuation mark is typed straight after a letter.
    private func countFinishedWord() {
        let text = input.text as NSString
        defer { lastPadLength = text.length }
        let caret = input.selectedRange.location
        guard text.length == lastPadLength + 1, caret >= 2, caret <= text.length else { return }
        let typed = text.substring(with: NSRange(location: caret - 1, length: 1))
        let before = text.substring(with: NSRange(location: caret - 2, length: 1))
        guard typed.rangeOfCharacter(from: CharacterSet.whitespacesAndNewlines.union(.punctuationCharacters)) != nil,
              before.rangeOfCharacter(from: .letters) != nil else { return }
        AppAnalytics.shared.wordFinished()
    }
    func textViewDidChangeSelection(_ textView: UITextView) {
        guard !syncing, textView === input else { return }
        refresh()
    }
    @objc private func modeChanged() {
        stillWorking()
        AppAnalytics.shared.capture(.modeChanged, mode: analyticsMode)
        composer.setLanguage(mode.selectedSegmentIndex == 0 ? .nepali : .allNepali)
        scheduleDraftSave()
        refresh()
    }
    private func refresh() {
        inputHint.isHidden = input.isFirstResponder || !input.text.isEmpty
        outputHint.isHidden = inputHint.isHidden
        let showsExample = !inputHint.isHidden
        generation &+= 1
        let current = generation
        work?.cancel()
        copyGeneration &+= 1
        setCopyFeedback(false)
        copy.isEnabled = false
        shareButton?.isEnabled = false
        shownWord = WordReport(mode: composer.state.language == .allNepali ? "all" : "mixed")
        for view in candidates.arrangedSubviews { candidates.removeArrangedSubview(view); view.removeFromSuperview() }
        let snapshot = composer
        let caret = input.selectedRange.location
        status.text = nil
        status.isHidden = true
        let task = DispatchWorkItem { [weak self] in
            let started = DispatchTime.now().uptimeNanoseconds
            let rendered = snapshot.renderedText
            let result = rendered.text
            var exampleText = ""
            if showsExample {
                var example = Composer(engine: snapshot.engine)
                example.setLanguage(snapshot.state.language)
                example.setSource(Self.exampleSource)
                exampleText = example.renderedText.text
            }
            let found = snapshot.suggestions(at: caret)
            let token = found?.word, choices = found?.choices ?? []
            DispatchQueue.main.async {
                guard let self, self.generation == current else { return }
                self.output.text = result
                self.outputHint.text = exampleText
                if self.userEditedPad { AppAnalytics.shared.conversionCompleted(milliseconds: Double(DispatchTime.now().uptimeNanoseconds - started) / 1_000_000) }
                self.copy.isEnabled = !result.isEmpty
                self.shareButton?.isEnabled = !result.isEmpty
                // Kept in place but unseen, so the panel does not jump with the first letter.
                self.wrongWord.alpha = result.isEmpty ? 0 : 1
                self.wrongWord.isEnabled = !result.isEmpty
                if let token {
                    let alternatives = choices.filter { $0 != token.text }
                    // Horizontal scrolling keeps every choice reachable on iPhone.
                    let visible = alternatives + [token.text]
                    let word = rendered.words.first { $0.source == token }
                    let selected = word.map { (result as NSString).substring(with: $0.outputRange) }
                    if let word, let selected {
                        self.shownWord.typed = token.text
                        self.shownWord.gave = selected
                        self.shownWord.choices = alternatives
                        self.shownWord.sentence = WordReport.sentence(in: result, around: word.outputRange)
                        // A report would carry a saved word, so there is none for it.
                        if self.myWords.entry(typed: token.text, written: selected, language: snapshot.state.language) != nil {
                            self.wrongWord.alpha = 0
                            self.wrongWord.isEnabled = false
                        }
                    }
                    for (index, value) in visible.enumerated() {
                        var config = UIButton.Configuration.plain()
                        config.title = value
                        config.baseForegroundColor = value == selected ? AppTheme.onAccent : AppTheme.ink
                        config.background.backgroundColor = value == selected ? AppTheme.accent : AppTheme.surface
                        config.background.cornerRadius = 6
                        config.background.strokeColor = AppTheme.line
                        config.background.strokeWidth = 1
                        config.contentInsets = NSDirectionalEdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12)
                        let button = UIButton(configuration: config)
                        button.accessibilityIdentifier = "candidate-\(index)"
                        button.accessibilityLabel = value == token.text ? "Keep original word \(value)" : "Choose suggestion \(value)"
                        button.accessibilityValue = value == selected ? "Selected" : "Not selected"
                        button.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
                        button.widthAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
                        button.addAction(UIAction { [weak self] _ in
                            guard let self, self.generation == current, self.composer.state.source == snapshot.state.source else { return }
                            self.stillWorking()
                            let caret = self.composer.choose(value, for: token, caret: self.input.selectedRange.location)
                            self.showRewrittenPadText(caret)
                            self.experience.remember(token.text, value: value, candidates: choices + [token.text], language: self.composer.state.language)
                            self.composer.setPreferredSpellings(self.experience.spellings)
                            self.scheduleDraftSave()
                            let isOriginal = value == token.text
                            AppAnalytics.shared.capture(.suggestionSelected, mode: self.analyticsMode,
                                                        choice: isOriginal ? .original : .suggestion,
                                                        rank: AppAnalytics.ChoiceRank(index: isOriginal ? nil : alternatives.firstIndex(of: value)),
                                                        changed: value != selected)
                            self.refresh()
                        }, for: .touchUpInside)
                        self.candidates.addArrangedSubview(button)
                    }
                }
            }
        }
        work = task
        queue.async(execute: task)
    }
    @objc private func clearText() {
        userEditedPad = true
        successCounted = false
        reviewWait?.cancel()
        syncing = true
        input.text = ""
        composer.setSource("")
        lastPadLength = 0
        draftSave?.cancel()
        if !experience.clearDraft() { status.text = "Draft could not be deleted. Try Clear again."; status.isHidden = false; blockReviewThisVisit() }
        syncing = false
        refresh()
    }
    private func scheduleDraftSave() {
        draftSave?.cancel()
        let state = composer.state
        let task = DispatchWorkItem { [weak self] in
            guard let self else { return }
            if !self.experience.saveDraft(state) {
                self.status.text = "Draft could not be saved. Copy text you want to keep."
                self.status.isHidden = false
                self.blockReviewThisVisit()
            }
        }
        draftSave = task
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: task)
    }
    func flushDraft() {
        draftSave?.cancel()
        _ = experience.saveDraft(composer.state)
    }
    @objc private func copyText() {
        guard copy.isEnabled, !output.text.isEmpty else { return }
        UIPasteboard.general.string = output.text
        AppAnalytics.shared.capture(.outputCopied, mode: analyticsMode, origin: userEditedPad ? .edited : .example)
        textUsed()
        if keyboardSetup.shouldPromptAfterCopy() { showCopyPrompt() }
        copyGeneration &+= 1
        let current = copyGeneration
        setCopyFeedback(true)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) { [weak self] in
            guard let self, self.copyGeneration == current else { return }
            self.setCopyFeedback(false)
        }
    }
    @objc private func showKeyboardSetup() { presentKeyboardSetup(start: nil) }
    private func presentKeyboardSetup(start: KeyboardSetupViewController.Stage?) {
        guard presentedViewController == nil else { return }
        view.endEditing(true)
        AppAnalytics.shared.capture(.setupGuideOpened)
        hideCopyPrompt()
        blockReviewThisVisit()
        let guide = KeyboardSetupViewController(setup: keyboardSetup, start: start, openSettings: { [weak self] in self?.openSettings() },
                                                onChange: { [weak self] in self?.updateSetupBanner() },
                                                onDismiss: { [weak self] in
            // Ask how they heard right after a finished setup.
            guard let self, self.openPrompts, self.keyboardSetup.state == .done else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
                guard let self, self.presentedViewController == nil, self.keyboardSetup.claimSurvey() else { return }
                self.showSurvey()
            }
        })
        present(guide, animated: true)
        // This records that the guide was shown, never that the keyboard was enabled.
        setupDefaults.set(true, forKey: Self.setupPresentedKey)
    }

    @objc private func becameActive() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            guard let self else { return }
            if self.hasVoiceTrip { self.hasVoiceTrip = false; self.keyboardSetup.endVoiceTrip() }
            _ = self.keyboardSetup.returnedFromSettings()
            // Once per UTC day; the count is only read when the event will be sent.
            AppAnalytics.shared.keyboardStatus(enabled: self.keyboardSetup.keyboardDetected)
            self.updateSetupBanner()
            self.openSavedReport()
        }
    }
    /// A report saved in the keyboard opens in the form, filled in, so the person only checks it
    /// and taps Send. It is shown once: closing the form without sending lets it go. Waits while
    /// setup or another sheet is on screen, and the next one waits for the next return.
    func openSavedReport() {
        guard view.window != nil, presentedViewController == nil, let first = savedReports().first else { return }
        removeSavedReport(first.id)
        let model = WordReportModel(saved: first.report)
        openReport(model.report, model: model, from: self)
    }
    @objc private func enteredBackground() {
        backgroundedAt = Date()
        reviewWait?.cancel()
    }
    /// A return after a real break counts as an app open; a trip to Settings does not.
    @objc private func willEnterForeground() {
        // A word may have been saved from the keyboard meanwhile.
        if myWords.load() { useMyWords() }
        openMyWordsPage?.list.reload()
        // The box can keep the cursor while the app is away, and the banner waits for typing to stop.
        if updates.available != nil { view.endEditing(true) }
        updates.check()
        guard let away = backgroundedAt else { return }
        let backFromUsingText = finishedText
        finishedText = false
        if Date().timeIntervalSince(away) >= 10 * 60 { appOpened() } else if backFromUsingText { askForReviewWhenQuiet() }
    }
    private func appOpened() {
        reviewBlockedThisVisit = false
        keyboardSetup.repairFalseOn()
        updateSetupBanner()
        keyboardSetup.recordBaseline()
        keyboardSetup.registerOpen()
        guard openPrompts else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in self?.offerOpenPrompt() }
    }
    /// At most one prompt per open: the guide for someone whose keyboard was turned on
    /// while it was closed, then finishing setup, then the one-time question.
    private func offerOpenPrompt() {
        guard view.window != nil, presentedViewController == nil else { return }
        switch AppVoice.isOffered ? keyboardSetup.claimVoiceTrip() : nil {
        case .guideAccess?: presentKeyboardSetup(start: .privacy); return
        case .guideMicrophone?: presentKeyboardSetup(start: .voice); return
        case .settingsMicrophone?: showVoicePractice(from: self); return
        default: keyboardSetup.endVoiceTrip()
        }
        let interrupted = keyboardSetup.claimInterruptedTrip()
        if interrupted { AppAnalytics.shared.capture(.setupKeyboardSeen) }
        let unfinished = keyboardSetup.state != .done || !keyboardSetup.tipsSeen
        // Opens where setup stands: practice until Nepali was typed, then the usage pages.
        if keyboardSetup.claimTips() || (interrupted && unfinished) {
            presentKeyboardSetup(start: nil)
        } else if keyboardSetup.claimResumeOffer() {
            showResumeOffer()
        } else if keyboardSetup.claimSurvey() {
            showSurvey()
        }
    }
    // MARK: Rating request

    private func textEdited() {
        successCounted = false
        stillWorking()
    }
    private func stillWorking() {
        finishedText = false
        reviewWait?.cancel()
    }
    private func textUsed() {
        guard userEditedPad else { return }
        finishedText = true
        guard !successCounted else { return }
        successCounted = true
        reviewRequest.recordSuccess()
    }
    private func blockReviewThisVisit() {
        reviewBlockedThisVisit = true
        reviewWait?.cancel()
    }
    /// Asks only if nothing happens for a moment: no typing, no other prompt, still in the app.
    private func askForReviewWhenQuiet() {
        reviewWait?.cancel()
        let wait = DispatchWorkItem { [weak self] in
            guard let self, !self.reviewBlockedThisVisit, self.presentedViewController == nil, self.copyPrompt == nil,
                  let scene = self.view.window?.windowScene, scene.activationState == .foregroundActive,
                  self.reviewRequest.claim(visits: self.keyboardSetup.opens) else { return }
            self.blockReviewThisVisit()
            self.showReviewPrompt(scene)
        }
        reviewWait = wait
        DispatchQueue.main.asyncAfter(deadline: .now() + reviewDelay, execute: wait)
    }
    /// The share sheet closed. Cancelling it is not a success.
    func shareFinished(completed: Bool) {
        guard completed else { return }
        textUsed()
        askForReviewWhenQuiet()
    }
    private func openStoreReview() {
        UIApplication.shared.open(ReviewRequest.storeURL) { [weak self] opened in
            if opened { self?.reviewRequest.recordStoreOpened() }
        }
    }

    private func showResumeOffer() {
        blockReviewThisVisit()
        AppAnalytics.shared.capture(.setupResumeShown)
        let alert = UIAlertController(title: "Finish setting up NepType?",
                                      message: "You're a step away from typing Nepali in any app.", preferredStyle: .alert)
        alert.view.accessibilityIdentifier = "setup-resume"
        alert.addAction(UIAlertAction(title: "Not now", style: .cancel))
        let resume = UIAlertAction(title: "Continue", style: .default) { [weak self] _ in
            AppAnalytics.shared.capture(.setupResumeAccepted)
            self?.showKeyboardSetup()
        }
        alert.addAction(resume)
        alert.preferredAction = resume
        present(alert, animated: true)
    }
    private func showSurvey() {
        blockReviewThisVisit()
        view.endEditing(true)
        present(AcquisitionSurveyViewController(), animated: true)
    }
    /// The banner names the next step and goes away once setup is finished. It steps
    /// aside while the pad is being typed in, so the text keeps its room above the keys.
    /// It is a small, quiet pill: it stays on the pad until setup is done, so it must not
    /// outweigh the boxes it sits above.
    private func updateSetupBanner() {
        let state = keyboardSetup.state
        let title = state == .notOn ? "Turn on keyboard" : "Finish: choose NepType"
        let font = UIFontMetrics(forTextStyle: .footnote).scaledFont(for: .systemFont(ofSize: 13, weight: .medium), maximumPointSize: 19)
        let text = NSMutableAttributedString(string: title + " ", attributes: [.font: font])
        if let chevron = UIImage(systemName: "chevron.right", withConfiguration: UIImage.SymbolConfiguration(font: font, scale: .small)) {
            text.append(NSAttributedString(attachment: NSTextAttachment(image: chevron.withTintColor(SetupStyle.ring, renderingMode: .alwaysOriginal))))
        }
        var style = UIButton.Configuration.filled()
        style.attributedTitle = AttributedString(text)
        style.image = UIImage(systemName: state == .notOn ? "keyboard" : "globe", withConfiguration: UIImage.SymbolConfiguration(font: font, scale: .small))
        style.imagePadding = 6
        style.contentInsets = NSDirectionalEdgeInsets(top: 13, leading: 12, bottom: 13, trailing: 12)
        // The pill is drawn 7 points inside the 44-point touch area, top and bottom.
        style.background.backgroundInsets = NSDirectionalEdgeInsets(top: 7, leading: 0, bottom: 7, trailing: 0)
        style.cornerStyle = .capsule
        style.baseForegroundColor = SetupStyle.ring
        style.baseBackgroundColor = SetupStyle.tint
        setupLink.configuration = style
        setupLink.accessibilityLabel = title
        setupBanner.isHidden = !keyboardSetup.showsBanner || input.isFirstResponder
        if state != .notOn { hideCopyPrompt() }
        let version = updates.available
        let showsUpdate = version != nil && !input.isFirstResponder
        if let version { updateDetail.text = "NepType \(version)" }
        updateBanner.isHidden = !showsUpdate
        // Never both at once.
        (showsUpdate ? padBelowToolbar : padBelowBanner)?.isActive = false
        (showsUpdate ? padBelowBanner : padBelowToolbar)?.isActive = true
        countUpdateBanner()
    }
    /// Counts the banner only when a person can see it: not behind setup, help or another sheet.
    private func countUpdateBanner() {
        guard !updateBanner.isHidden, view.window != nil, setupDefaults.bool(forKey: Self.setupPresentedKey),
              presentedViewController.map(\.isBeingDismissed) ?? true else { return }
        updates.bannerShown()
    }
    /// A quiet card in the panels' own style: what is new, one Update button and a close button.
    private func makeUpdateBanner() {
        let glyph = UIImageView(image: UIImage(systemName: "arrow.down.circle.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: 22)))
        glyph.tintColor = SetupStyle.ring
        glyph.setContentHuggingPriority(.required, for: .horizontal)
        glyph.setContentCompressionResistancePriority(.required, for: .horizontal)
        func font(_ size: CGFloat, _ weight: UIFont.Weight, maximum: CGFloat) -> UIFont {
            UIFontMetrics(forTextStyle: .footnote).scaledFont(for: .systemFont(ofSize: size, weight: weight), maximumPointSize: maximum)
        }
        let title = label("New version available", size: 14, color: AppTheme.ink)
        title.font = font(14, .semibold, maximum: 20)
        updateDetail.font = font(12, .regular, maximum: 18)
        updateDetail.textColor = AppTheme.muted
        updateDetail.numberOfLines = 0
        updateDetail.adjustsFontForContentSizeCategory = true
        let words = UIStackView(arrangedSubviews: [title, updateDetail])
        words.axis = .vertical
        words.spacing = 1
        var style = UIButton.Configuration.filled()
        style.attributedTitle = AttributedString("Update", attributes: AttributeContainer([.font: font(14, .semibold, maximum: 20)]))
        style.contentInsets = NSDirectionalEdgeInsets(top: 13, leading: 14, bottom: 13, trailing: 14)
        // Drawn smaller than its 44-point touch area, like the setup button.
        style.background.backgroundInsets = NSDirectionalEdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0)
        style.cornerStyle = .capsule
        style.baseForegroundColor = SetupStyle.ring
        style.baseBackgroundColor = SetupStyle.tint
        let update = UIButton(configuration: style)
        update.accessibilityIdentifier = "update-app"
        update.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        update.setContentHuggingPriority(.required, for: .horizontal)
        update.setContentCompressionResistancePriority(.required, for: .horizontal)
        update.addAction(UIAction { [weak self] _ in
            // Coming back from the store is not coming back from using the text.
            self?.stillWorking()
            self?.updates.openStore()
        }, for: .touchUpInside)
        let close = icon("xmark", label: "Not now", action: #selector(dismissUpdate))
        close.setPreferredSymbolConfiguration(UIImage.SymbolConfiguration(pointSize: 13, weight: .semibold), forImageIn: .normal)
        close.accessibilityIdentifier = "update-dismiss"
        for view in [glyph, words, update, close] { updateBanner.addArrangedSubview(view) }
        updateBanner.alignment = .center
        updateBanner.spacing = 10
        updateBanner.setCustomSpacing(0, after: update)
        updateBanner.isLayoutMarginsRelativeArrangement = true
        updateBanner.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 2)
        updateBanner.backgroundColor = AppTheme.surface
        updateBanner.layer.cornerRadius = 9
        updateBanner.layer.borderWidth = 1
        updateBanner.themedBorder(SetupStyle.tint, width: 1)
        updateBanner.accessibilityIdentifier = "update-banner"
        updateBanner.translatesAutoresizingMaskIntoConstraints = false
    }
    @objc private func dismissUpdate() {
        stillWorking()
        updates.dismiss()
    }
    private func showCopyPrompt() {
        guard copyPrompt == nil, let dock = suggestionDock else { return }
        blockReviewThisVisit()
        AppAnalytics.shared.capture(.copyPromptShown)
        view.endEditing(true)
        let card = CopyPromptView(turnOn: { [weak self] in
            AppAnalytics.shared.capture(.copyPromptAccepted)
            self?.showKeyboardSetup()
        }, dismiss: { [weak self] in self?.hideCopyPrompt() })
        card.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(card)
        let width = card.widthAnchor.constraint(equalTo: view.safeAreaLayoutGuide.widthAnchor, constant: -32)
        width.priority = .init(999)
        NSLayoutConstraint.activate([
            card.centerXAnchor.constraint(equalTo: view.safeAreaLayoutGuide.centerXAnchor), width,
            card.widthAnchor.constraint(lessThanOrEqualToConstant: 420),
            card.bottomAnchor.constraint(equalTo: dock.topAnchor, constant: -10)
        ])
        copyPrompt = card
        UIAccessibility.post(notification: .layoutChanged, argument: card)
    }
    private func hideCopyPrompt() {
        copyPrompt?.removeFromSuperview()
        copyPrompt = nil
    }

    // MARK: Voice typing

    /// Over whatever is open. A practice that is open stops: the microphone is wanted elsewhere.
    func showVoiceScreen() {
        // A full-screen page over this view takes it out of the window.
        guard view.window != nil || presentedViewController != nil else { voiceWaits = true; return }
        voiceWaits = false
        view.endEditing(true)
        blockReviewThisVisit()
        if let open = presentedViewController {
            var top: UIViewController? = open
            while let next = top {
                if next is VoiceScreen, !next.isBeingDismissed { return }
                top = next.presentedViewController
            }
            dismiss(animated: false) { [weak self] in self?.presentVoiceScreen(from: self) }
        } else { presentVoiceScreen(from: self) }
    }
    private func presentVoiceScreen(from presenter: UIViewController?) {
        presenter?.present(VoiceScreen(session: AppVoice.session) { [weak self] trip in
            self?.openSettings()
            if trip == .access { KeyTapSettings().askedForAccess() }
        }, animated: true)
    }
    private func showVoicePractice(from presenter: UIViewController) {
        guard presenter.presentedViewController == nil else { return }
        presenter.present(VoicePracticeViewController(practice: AppVoice.practice()) { [weak self] trip in
            guard let self else { return }
            self.keyboardSetup.startVoiceTrip(trip == .access ? .settingsAccess : .settingsMicrophone)
            self.hasVoiceTrip = true
            self.openSettings()
            if trip == .access { KeyTapSettings().askedForAccess() }
        }, animated: true)
    }

    // MARK: My words

    static func opensMyWords(_ url: URL) -> Bool { url.scheme == MyWords.address.scheme && url.host == MyWords.address.host }

    private func myWordsPage() -> MyWordsPage {
        MyWordsPage(words: myWords, language: composer.state.language) { [weak self] in self?.useMyWords() }
    }
    /// Words already in the pad's text stay as they are.
    private func useMyWords() {
        composer.setMyWords(MyWords.current)
        // A word learned from a saved one counts again when its entry is back.
        composer.setPreferredSpellings(experience.spellings)
        refresh()
    }
    private var openMyWordsPage: MyWordsPage? {
        var top = presentedViewController
        while let next = top, !(next is MyWordsPage) { top = next.presentedViewController }
        return top as? MyWordsPage
    }
    /// The keyboard opened neptype://my-words: the list, and the form when a spelling waits for it.
    func openMyWords() {
        guard view.window != nil || presentedViewController != nil else { myWordsWaits = true; return }
        myWordsWaits = false
        view.endEditing(true)
        blockReviewThisVisit()
        if let page = openMyWordsPage, !page.isBeingDismissed {
            // What is typed in an open form stays; the spelling keeps waiting.
            if page.list.form?.hasChanges == true { return }
            if page.presentedViewController != nil {
                page.dismiss(animated: false) { [weak self] in self?.openWaitingWord(on: page) }
            } else { openWaitingWord(on: page) }
            return
        }
        let show = { [weak self] in
            guard let self else { return }
            let page = self.myWordsPage()
            self.present(page, animated: true) { [weak self] in self?.openWaitingWord(on: page) }
        }
        if presentedViewController != nil { dismiss(animated: false, completion: show) } else { show() }
    }
    private func openWaitingWord(on page: MyWordsPage) {
        page.list.reload()
        if let roman = myWords.takeWaiting() { page.list.open(spelling: roman) }
    }

    @objc private func showHelp() {
        AppAnalytics.shared.capture(.helpOpened)
        let help = UIViewController()
        help.view.backgroundColor = AppTheme.background
        help.view.addAmbientBackground()
        let analytics = UISwitch()
        analytics.isOn = AppAnalytics.shared.isEnabled
        analytics.accessibilityLabel = "Share anonymous usage analytics"
        analytics.accessibilityIdentifier = "usage-analytics"
        analytics.addTarget(self, action: #selector(analyticsChanged(_:)), for: .valueChanged)
        let analyticsRow = row([label("Share anonymous usage analytics", size: 14, color: AppTheme.ink), UIView(), analytics], spacing: 12)
        let privacy = label("What you type never leaves your phone, even with this on.", size: 12)
        let feedback = FeedbackPanel(shortcuts: { [weak self, weak help] in
            guard let self, let help, help.presentedViewController == nil else { return }
            help.present(ShortcutsPage(shortcuts: self.shortcuts), animated: true)
        }, myWords: { [weak self, weak help] in
            guard let self, let help, help.presentedViewController == nil else { return }
            help.present(self.myWordsPage(), animated: true)
        }, rate: { [weak self] in self?.openStoreReview() }, report: { [weak self, weak help] in
            guard let self, let help else { return }
            self.openReport(WordReport(mode: self.shownWord.mode), from: help)
        })
        let keyTaps = KeyTapSettings()
        let taps = KeyTapsRow(settings: keyTaps) { [weak self, weak help] in
            guard let help else { return }
            self?.askForFullAccess(keyTaps, from: help)
        }
        taps.isHidden = !KeyTapsRow.isSupported
        keyTapsRow = taps
        let analyticsGroup = UIStackView(arrangedSubviews: [analyticsRow, privacy])
        analyticsGroup.axis = .vertical; analyticsGroup.spacing = 6
        let appearanceCard = AppearanceCardView { [weak help] next, control in
            requestAppearanceChange(next, from: control, in: help?.view.window)
        }
        let content = UIStackView(arrangedSubviews: [keyboardStatusCard(), appearanceCard])
        if AppVoice.isSupported {
            content.addArrangedSubview(VoiceCard(shared: AppVoice.shared, changed: { AppVoice.session.switchChanged() },
                                                 practice: { [weak self, weak help] in if let help { self?.showVoicePractice(from: help) } },
                                                 start: { [weak self, weak help] in
                AppVoice.session.start()
                if let help { self?.presentVoiceScreen(from: help) }
            }))
        }
        let words = label("NepType looks for word fixes on neptype.com about once a day. This sends nothing you type.", size: 12)
        words.accessibilityIdentifier = "word-fixes"
        for view in [taps, feedback, analyticsGroup, words, aboutRow()] { content.addArrangedSubview(view) }
        content.axis = .vertical; content.spacing = 18; content.translatesAutoresizingMaskIntoConstraints = false
        let scroll = UIScrollView(); scroll.translatesAutoresizingMaskIntoConstraints = false
        help.view.addSubview(scroll); scroll.addSubview(content)
        NSLayoutConstraint.activate([
            scroll.leadingAnchor.constraint(equalTo: help.view.safeAreaLayoutGuide.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: help.view.safeAreaLayoutGuide.trailingAnchor),
            scroll.topAnchor.constraint(equalTo: help.view.safeAreaLayoutGuide.topAnchor),
            scroll.bottomAnchor.constraint(equalTo: help.view.safeAreaLayoutGuide.bottomAnchor),
            content.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor, constant: 20),
            content.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor, constant: -20),
            content.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 20),
            content.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -20),
            content.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor, constant: -40)
        ])
        help.modalPresentationStyle = .pageSheet
        help.sheetPresentationController?.detents = [.medium(), .large()]
        present(help, animated: true)
    }
    /// The version, with the speech model's when there is one, and the notices of what is inside.
    private func aboutRow() -> UIView {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        let text = label("NepType \(version)" + (AppVoice.isSupported ? "\nSpeech model \(AppVoice.model.identifier)" : ""), size: 12)
        text.accessibilityIdentifier = "app-version"
        guard AppVoice.isSupported else { return text }
        let notices = SetupStyle.link("Voice typing licences", id: "voice-licences")
        notices.contentHorizontalAlignment = .leading
        notices.configuration?.contentInsets = .zero
        notices.addAction(UIAction { [weak self] _ in
            self?.presentedViewController?.present(VoiceNoticesViewController(), animated: true)
        }, for: .touchUpInside)
        return SetupStyle.stack([text, notices], spacing: 0)
    }
    /// Says whether the keyboard is ready, with a button only while there is a step left.
    private func keyboardStatusCard() -> UIView {
        _ = keyboardSetup.keyboardDetected
        let state = keyboardSetup.state
        let ready = state == .done
        let tint = ready ? SetupStyle.success : SetupStyle.warning
        let icon = UIImageView(image: UIImage(systemName: ready ? "checkmark.circle" : "keyboard"))
        icon.tintColor = tint
        icon.setContentHuggingPriority(.required, for: .horizontal)
        let title: String
        switch state {
        case .done: title = "Keyboard is on"
        case .on: title = "Almost ready"
        case .notOn: title = "Keyboard is off"
        }
        let heading = SetupStyle.label(title, .headline, AppTheme.ink, weight: .semibold)
        heading.accessibilityIdentifier = "keyboard-status"
        let top = SetupStyle.stack([icon, heading], spacing: 8, axis: .horizontal)
        top.alignment = .center
        var parts: [UIView] = [top]
        if !ready {
            let detail = state == .notOn ? "Turn on NepType to type Nepali in any app." : "Choose NepType with the globe key to type Nepali."
            let setUp = SetupStyle.primary(state == .notOn ? "Turn on keyboard" : "Finish: choose NepType", nil, id: "help-keyboard-setup")
            setUp.addAction(UIAction { [weak self] _ in
                self?.presentedViewController?.dismiss(animated: true) { self?.showKeyboardSetup() }
            }, for: .touchUpInside)
            parts += [SetupStyle.label(detail, .subheadline), setUp]
        }
        let content = SetupStyle.stack(parts, spacing: 10)
        content.translatesAutoresizingMaskIntoConstraints = false
        let card = UIView()
        card.accessibilityIdentifier = "keyboard-status-card"
        card.backgroundColor = tint.withAlphaComponent(0.12)
        card.layer.cornerRadius = 16
        card.layer.borderWidth = 1
        card.themedBorder(tint.withAlphaComponent(0.35), width: 1)
        card.addSubview(content)
        NSLayoutConstraint.activate([
            content.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 14),
            content.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -14),
            content.topAnchor.constraint(equalTo: card.topAnchor, constant: 14),
            content.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -14)
        ])
        return card
    }
    /// The same page the keyboard shows when its haptics switch is turned on without Full Access.
    private func askForFullAccess(_ keyTaps: KeyTapSettings, from presenter: UIViewController) {
        guard presenter.presentedViewController == nil else { return }
        let sheet = ClosingSheet()
        // However it closes, the switch goes back to what is true.
        sheet.onClose = { [weak self] in self?.keyTapsRow?.refresh() }
        sheet.view.backgroundColor = AppTheme.background
        sheet.view.accessibilityIdentifier = "full-access-sheet"
        let heading = SetupStyle.label("Turn on haptic feedback", .title3, AppTheme.ink, weight: .semibold)
        heading.accessibilityTraits = .header
        let why = SetupStyle.label("NepType needs iOS's Full Access to turn haptics on. Your typing stays on your phone.", .body)
        let steps = SetupStyle.label("Tap Settings → Keyboards → Allow Full Access.", .headline, AppTheme.ink, weight: .semibold)
        let open = SetupStyle.primary("Settings", nil, id: "full-access-settings")
        let notNow = SetupStyle.link("Not now", id: "full-access-not-now")
        open.addAction(UIAction { [weak self, weak sheet] _ in
            keyTaps.isEnabled = true
            keyTaps.askedForAccess()
            self?.keyTapsRow?.refresh()
            sheet?.dismiss(animated: true) { self?.openSettings() }
        }, for: .touchUpInside)
        notNow.addAction(UIAction { [weak sheet] _ in sheet?.dismiss(animated: true) }, for: .touchUpInside)
        let content = SetupStyle.stack([heading, why, steps, open, notNow], spacing: 8)
        content.setCustomSpacing(16, after: why)
        content.setCustomSpacing(20, after: steps)
        content.translatesAutoresizingMaskIntoConstraints = false
        sheet.view.addSubview(content)
        NSLayoutConstraint.activate([
            content.leadingAnchor.constraint(equalTo: sheet.view.safeAreaLayoutGuide.leadingAnchor, constant: 24),
            content.trailingAnchor.constraint(equalTo: sheet.view.safeAreaLayoutGuide.trailingAnchor, constant: -24),
            content.topAnchor.constraint(equalTo: sheet.view.topAnchor, constant: 28)
        ])
        if let fit = sheet.sheetPresentationController {
            let width = min(presenter.view.bounds.width, 600) - 48
            let height = content.systemLayoutSizeFitting(CGSize(width: width, height: 0), withHorizontalFittingPriority: .required, verticalFittingPriority: .fittingSizeLevel).height
            fit.detents = [.custom { _ in height + 36 }]
            fit.prefersGrabberVisible = true
        }
        presenter.present(sheet, animated: true)
    }
    @objc private func analyticsChanged(_ sender: UISwitch) { AppAnalytics.shared.setEnabled(sender.isOn) }
    @objc private func shareOutput(_ sender: UIButton) {
        guard copy.isEnabled, !output.text.isEmpty else { return }
        let sheet = UIActivityViewController(activityItems: [output.text ?? ""], applicationActivities: nil)
        sheet.popoverPresentationController?.sourceView = sender
        sheet.popoverPresentationController?.sourceRect = sender.bounds
        sheet.completionWithItemsHandler = { [weak self] _, completed, _, _ in self?.shareFinished(completed: completed) }
        present(sheet, animated: true)
        AppAnalytics.shared.capture(.shareOpened)
    }
    /// Only the form's own Send button sends anything.
    private func openReport(_ report: WordReport, model: WordReportModel? = nil, from presenter: UIViewController) {
        guard presenter.presentedViewController == nil else { return }
        AppAnalytics.shared.capture(.feedbackOpened)
        reviewRequest.recordProblem()
        blockReviewThisVisit()
        view.endEditing(true)
        let form = UIHostingController(rootView: WordReportForm(model: model ?? WordReportModel(report)) { [weak presenter] in presenter?.dismiss(animated: true) })
        form.view.accessibilityIdentifier = "word-report"
        presenter.present(form, animated: true)
    }
    @objc private func openSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString), UIApplication.shared.canOpenURL(url) else { return }
        keyboardSetup.willOpenSettings()
        KeyTapSettings().settingsOpened()
        UIApplication.shared.open(url) { opened in
            if opened { AppAnalytics.shared.capture(.keyboardSettingsOpened) }
        }
    }
}

/// An icon button whose touch area can give up an edge to a neighbour that overlaps it.
final class IconButton: UIButton {
    var sharedEdges = UIEdgeInsets.zero
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        bounds.inset(by: sharedEdges).contains(point)
    }
}

/// Segments whose spoken names do not depend on their visible titles. UIKit makes its own segment
/// elements only while an assistive technology runs, so names set on those can be missed or lost.
final class OutputModeControl: UISegmentedControl {
    let names: [String]
    private lazy var segments = names.indices.map { Segment(index: $0, control: self) }

    init(names: [String]) {
        self.names = names
        super.init(frame: .zero)
        for (index, name) in names.enumerated() { insertSegment(withTitle: name, at: index, animated: false) }
    }
    required init?(coder: NSCoder) { fatalError() }

    override var isAccessibilityElement: Bool { get { false } set {} }
    override var accessibilityElements: [Any]? { get { segments } set {} }
    override func accessibilityElementCount() -> Int { segments.count }
    override func accessibilityElement(at index: Int) -> Any? { segments.indices.contains(index) ? segments[index] : nil }
    override func index(ofAccessibilityElement element: Any) -> Int {
        segments.firstIndex { $0 === element as AnyObject } ?? NSNotFound
    }

    private final class Segment: UIAccessibilityElement {
        private let index: Int
        private weak var control: OutputModeControl?

        init(index: Int, control: OutputModeControl) {
            self.index = index
            self.control = control
            super.init(accessibilityContainer: control)
            accessibilityLabel = control.names[index]
        }
        override var accessibilityTraits: UIAccessibilityTraits {
            get { control?.selectedSegmentIndex == index ? [.button, .selected] : .button }
            set {}
        }
        override var accessibilityFrame: CGRect {
            get {
                guard let control else { return .zero }
                let width = control.bounds.width / CGFloat(control.names.count)
                let place = control.effectiveUserInterfaceLayoutDirection == .rightToLeft ? control.names.count - 1 - index : index
                return UIAccessibility.convertToScreenCoordinates(CGRect(x: CGFloat(place) * width, y: 0, width: width, height: control.bounds.height), in: control)
            }
            set {}
        }
        override func accessibilityActivate() -> Bool {
            guard let control, control.isEnabled else { return false }
            if control.selectedSegmentIndex != index {
                control.selectedSegmentIndex = index
                control.sendActions(for: .valueChanged)
            }
            return true
        }
    }
}
