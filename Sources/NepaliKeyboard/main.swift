import AppKit
import ServiceManagement
import NepaliCore
#if NEPTYPE_VOICE
import VoiceDictation
#endif

let appMainStarted = DispatchTime.now().uptimeNanoseconds

/// Buttons retain their generation and choice, so a queued action cannot
/// select a different word or page after the candidate row is rebuilt.
final class CandidateChoiceButton: NSButton {
    var candidateGeneration = 0
    var candidateWord: WordToken?
    var candidateValue = ""
    override var intrinsicContentSize: NSSize {
        let size = super.intrinsicContentSize
        return NSSize(width: size.width + 18, height: 32)
    }
}
/// Selectable output with a transient, non-editing hover highlight.
final class InteractiveOutputTextView: CandidateShortcutTextView {
    var mappedWords: [RenderedWord] = [] { didSet { updateHover(nil) } }
    var onWordClick: ((RenderedWord) -> Void)?
    private var hoverTracking: NSTrackingArea?
    private var hoverWord: RenderedWord?
    private var hoverLayer: CAShapeLayer?
    var hoverHighlightIsVisible: Bool { hoverLayer?.path?.isEmpty == false && hoverLayer?.animation(forKey: "hoverFade") != nil }

    override func updateTrackingAreas() {
        if let hoverTracking { removeTrackingArea(hoverTracking) }
        let area = NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self, userInfo: nil)
        addTrackingArea(area); hoverTracking = area
        super.updateTrackingAreas()
    }

    func word(at point: NSPoint) -> RenderedWord? {
        guard let layoutManager, let textContainer, layoutManager.numberOfGlyphs > 0 else { return nil }
        let local = NSPoint(x: point.x - textContainerOrigin.x, y: point.y - textContainerOrigin.y)
        let glyph = layoutManager.glyphIndex(for: local, in: textContainer)
        guard glyph < layoutManager.numberOfGlyphs else { return nil }
        let char = layoutManager.characterIndexForGlyph(at: glyph)
        guard let word = mappedWords.first(where: { NSLocationInRange(char, $0.outputRange) }) else { return nil }
        let glyphs = layoutManager.glyphRange(forCharacterRange: word.outputRange, actualCharacterRange: nil)
        var withinWord = false
        layoutManager.enumerateEnclosingRects(forGlyphRange: glyphs, withinSelectedGlyphRange: NSRange(location: NSNotFound, length: 0), in: textContainer) { rect, _ in
            if rect.contains(local) { withinWord = true }
        }
        return withinWord ? word : nil
    }

    override func mouseMoved(with event: NSEvent) { updateHover(word(at: convert(event.locationInWindow, from: nil))) }
    override func mouseExited(with event: NSEvent) { updateHover(nil) }
    override func mouseDown(with event: NSEvent) {
        let hit = event.clickCount == 1 ? word(at: convert(event.locationInWindow, from: nil)) : nil
        super.mouseDown(with: event)
        // Preserve native drag and double-click selection; only a plain click
        // on a mapped word selects the corresponding source token.
        if let hit, selectedRange().length == 0 { onWordClick?(hit) }
    }
    private func updateHover(_ word: RenderedWord?) {
        guard hoverWord != word else { return }
        hoverWord = word
        hoverLayer?.removeFromSuperlayer(); hoverLayer = nil
        guard let word, let layoutManager, let textContainer else { return }
        let glyphs = layoutManager.glyphRange(forCharacterRange: word.outputRange, actualCharacterRange: nil)
        let path = CGMutablePath()
        layoutManager.enumerateEnclosingRects(forGlyphRange: glyphs, withinSelectedGlyphRange: NSRange(location: NSNotFound, length: 0), in: textContainer) { rect, _ in
            let r = rect.offsetBy(dx: self.textContainerOrigin.x, dy: self.textContainerOrigin.y).insetBy(dx: -2, dy: -1)
            path.addRoundedRect(in: r, cornerWidth: 4, cornerHeight: 4)
        }
        wantsLayer = true
        let highlight = CAShapeLayer(); highlight.frame = bounds; highlight.path = path
        highlight.fillColor = AppTheme.palette(effectiveAppearance).accent.withAlphaComponent(0.14).cgColor
        highlight.isGeometryFlipped = false
        layer?.addSublayer(highlight); hoverLayer = highlight
        let fade = CABasicAnimation(keyPath: "opacity"); fade.fromValue = 0; fade.toValue = 1; fade.duration = 0.15
        highlight.add(fade, forKey: "hoverFade")
    }
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        if let hoverWord { let word = hoverWord; self.hoverWord = nil; updateHover(word) }
    }
}

/// Copy button owns its cursor and feedback so it remains distinct from the
/// text view underneath it, even as that view scrolls.
final class CopyIconButton: NSButton {
    private var hoverTracking: NSTrackingArea?
    weak var feedbackLabel: NSTextField?
    private var feedbackGeneration = 0
    private var restingImage: NSImage?
    private var restingToolTip: String?
    private var hovering = false
    override func updateTrackingAreas() {
        if let hoverTracking { removeTrackingArea(hoverTracking) }
        let tracking = NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .cursorUpdate, .activeInKeyWindow, .inVisibleRect], owner: self, userInfo: nil)
        addTrackingArea(tracking); hoverTracking = tracking
        super.updateTrackingAreas()
    }
    override func resetCursorRects() {
        super.resetCursorRects()
        if isEnabled { addCursorRect(bounds, cursor: .pointingHand) }
    }
    override func cursorUpdate(with event: NSEvent) { (isEnabled ? NSCursor.pointingHand : NSCursor.arrow).set() }
    override func mouseEntered(with event: NSEvent) {
        guard isEnabled else { return }
        hovering = true
        wantsLayer = true; layer?.cornerRadius = 6
        layer?.backgroundColor = AppTheme.palette(effectiveAppearance).ink.withAlphaComponent(0.08).cgColor
        NSCursor.pointingHand.set()
    }
    override func mouseExited(with event: NSEvent) {
        hovering = false
        layer?.backgroundColor = NSColor.clear.cgColor
        NSCursor.arrow.set()
    }
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        if hovering, isEnabled, let layer {
            layer.backgroundColor = AppTheme.palette(effectiveAppearance).ink.withAlphaComponent(0.08).cgColor
        }
    }
    func resetFeedback() {
        feedbackGeneration &+= 1
        if let restingImage { image = restingImage; toolTip = restingToolTip }
        feedbackLabel?.isHidden = true
        setAccessibilityValue(nil)
    }
    func showCopied() {
        if restingImage == nil { restingImage = image; restingToolTip = toolTip }
        feedbackGeneration &+= 1
        let generation = feedbackGeneration
        image = NSImage(systemSymbolName: "checkmark", accessibilityDescription: nil)
        toolTip = "Copied"
        feedbackLabel?.isHidden = false
        setAccessibilityValue("Copied")
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) { [weak self] in
            guard let self, self.feedbackGeneration == generation else { return }
            self.image = self.restingImage
            self.toolTip = self.restingToolTip
            self.feedbackLabel?.isHidden = true
            self.setAccessibilityValue(nil)
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSTextViewDelegate, NSWindowDelegate, NSSearchFieldDelegate, NSMenuItemValidation {
    var window: NSWindow!
    var settingsMode: NSSegmentedControl?
    var modeInfo: NSButton?
    var modeInfoPopover: NSPopover?
    var modePersistence: UserDefaults? = .standard
    var lastObservedMode: TypingLanguage?
    var settingsTextSize: NSSlider?
    var settingsReset: NSButton?
    /// "Nepali digits (१२३)" in the settings popover, the Typing menu and the menu bar menu.
    var settingsDigits: NSButton?
    var digitsMenuItems: [NSMenuItem] = []
    /// Where the digits choice is saved; nil in test runs until a test suite is set.
    /// Shared with the input method, so a choice made in either applies to both.
    var digitsPreferences: MacNepaliDigits? = MacNepaliDigits.shared(legacyKey: nepaliDigitsKey)
    /// The person's choice in each mode; no entry until they pick it there, while the mode decides.
    var savedNepaliDigits: [TypingLanguage: Bool] = [:]
    /// "Space before ।" in the same three places, saved and shared the same way. Off until picked.
    var settingsPurnabiram: NSButton?
    var purnabiramMenuItems: [NSMenuItem] = []
    /// Appearance preference, window appearance and cross-fade coordination.
    var appearance: AppearanceManager!
    var appearanceControl: AppearanceSegmentedControl!
    var appearanceSettingsEntry: AppearanceSettingsEntry?
    var ambient: AmbientView?
    var sourceScroll: NSScrollView?
    var resultScroll: NSScrollView?
    var appearanceTestDefaults: UserDefaults?
    var appearanceTestSuiteName: String?
    weak var activeGuideAlert: NSAlert?
    var purnabiramPreferences = MacPurnabiramSpace.shared()
    var purnabiramSpace = false
    var statusItem: NSStatusItem?
    var statusLanguageItem: NSMenuItem?
    var updater: AppUpdater?
    #if NEPTYPE_VOICE
    var voicePractice: VoicePracticeWindow?
    /// Whether the input method in this app can do voice typing on this Mac.
    var voiceCanRun = false
    /// Nil in test runs until a test suite is set.
    var voiceSwitch = VoiceSwitch.shared(), voiceOffer: VoicePracticeOffer? = VoicePracticeOffer(.standard)
    var voiceEntry: VoiceSettingsEntry?
    /// Replaced in the smoke test.
    var makePracticeLink: () -> VoicePracticeLink = { SystemPracticeLink() }
    var keyboardIsReady: () -> Bool = { InputMethodInstaller.isEnabled }
    #endif
    /// Last known Open at Login state. Menu validation runs on every keyboard
    /// shortcut, and asking ServiceManagement there can stall key handling.
    var openAtLoginShown = false
    /// Off for smoke, shortcut and benchmark runs, which never touch login items.
    var readsLoginItemState = false
    var input: NSTextView!
    var output: InteractiveOutputTextView!
    var selectedOutputSource: WordToken?
    var suppressCandidateSuggestions = false
    var mode: NSSegmentedControl!
    var candidateRow: NSStackView!
    var candidateTitle: NSTextField!
    var candidatePageLabel: NSTextField!
    var candidatePrevious: NSButton!
    var candidateNext: NSButton!
    var candidatePage = 0
    var candidatePageWord: WordToken?
    /// Alternative index shown first, so a resize keeps the same words in view.
    var candidateFirstIndex = 0
    var candidatePageStarts: [Int] = [0]
    var candidateBar: NSStackView!
    var candidateTitles: [String] = []
    var candidateOriginalTitle = ""
    let candidateMeasure = CandidateChoiceButton(title: "", target: nil, action: nil)
    /// ⌘1–⌘9: at most eight alternatives plus the original word per page.
    static let maxCandidatesPerPage = 9
    var candidateGeneration = 0
    /// Typing shows its letter first; the preview and suggestions are worked out on `padQueue`.
    static let padQueue = DispatchQueue(label: "app.neptype.pad.render", qos: .userInteractive)
    var padRequest = 0
    var padRunning = false
    /// An edit is not in the preview and suggestions yet.
    var padWaiting = false
    /// Self-checks read the result of an edit at once.
    var padUpdatesAtOnce = false
    var status: NSTextField!
    var copyButton: CopyIconButton!
    var shareButton: NSButton?
    var keyboardSetupButton: NSButton?
    var composer = Composer()
    var experience = LocalExperience()
    var draftSave: DispatchWorkItem?
    var active: WordToken?
    var choices: [String] = []
    var refreshing = false
    var padTextSize: CGFloat = 18
    // Graphite tokens resolve for light or dark from the window's effective appearance.
    var ink: NSColor { AppTheme.ink }
    var muted: NSColor { AppTheme.muted }
    var accent: NSColor { AppTheme.accent }
    var onAccent: NSColor { AppTheme.onAccent }
    var background: NSColor { AppTheme.background }
    var surface: NSColor { AppTheme.surface }
    var hairline: NSColor { AppTheme.line }

    // Calculate WCAG relative contrast in sRGB for the app's opaque colors.
    func contrastRatio(_ foreground: NSColor, _ background: NSColor) -> CGFloat {
        guard let a = foreground.usingColorSpace(.sRGB), let b = background.usingColorSpace(.sRGB) else { return 0 }
        func luminance(_ color: NSColor) -> CGFloat {
            func linear(_ c: CGFloat) -> CGFloat { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
            return 0.2126 * linear(color.redComponent) + 0.7152 * linear(color.greenComponent) + 0.0722 * linear(color.blueComponent)
        }
        let first = luminance(a), second = luminance(b)
        return (max(first, second) + 0.05) / (min(first, second) + 0.05)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let testRun = ["--smoke-test", "--shortcut-test", "--benchmark-startup"].contains { CommandLine.arguments.contains($0) }
        if testRun {
            let suite = "local.neptype.app-test.\(UUID().uuidString)"
            let defaults = UserDefaults(suiteName: suite)!
            defaults.set(AppearancePreference.dark.rawValue, forKey: AppearanceStore.key)
            appearanceTestSuiteName = suite
            appearanceTestDefaults = defaults
            appearance = AppearanceManager(store: AppearanceStore(defaults: defaults, sharedDefaults: nil, hasLegacyData: { false }))
        } else {
            appearance = AppearanceManager()
        }
        NotificationCenter.default.addObserver(self, selector: #selector(appearanceDidChange(_:)), name: AppearanceManager.changed, object: appearance)
        padUpdatesAtOnce = testRun
        // Opened by macOS at sign-in: stay in the menu bar, no window or Dock icon.
        let quietStart = !testRun && LoginItem.launchedAtLogin
        if quietStart { NSApp.setActivationPolicy(.accessory) }
        updater = AppUpdater(enabled: !testRun)
        readsLoginItemState = !testRun
        refreshOpenAtLoginShown()
        #if NEPTYPE_VOICE
        voiceCanRun = voiceCanRun(in: Self.carriedInputMethod)
        if testRun { voiceSwitch = nil; voiceOffer = nil }
        #endif
        makeMenu()
        makeWindow()
        makeStatusMenu()
        // Preview/test runs stay deterministic and do not alter preferences.
        if CommandLine.arguments.contains("--smoke-test") || CommandLine.arguments.contains("--shortcut-test") || CommandLine.arguments.contains("--benchmark-startup") { modePersistence = nil }
        if modePersistence == nil { experience = LocalExperience(persistent: false); digitsPreferences = nil; purnabiramPreferences = nil }
        savedNepaliDigits = digitsPreferences?.saved ?? [:]
        purnabiramSpace = purnabiramPreferences?.isOn ?? false
        let startupMode = modePersistence.map { preferredStartupLanguage($0) } ?? .nepali
        composer.setLanguage(startupMode)
        composer.setSource("")
        let restoredDraft = modePersistence != nil && experience.restore(into: &composer)
        refresh(syncInput: true)
        if !quietStart {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
        }
        window.makeFirstResponder(input)
        let sourceLength = (input.string as NSString).length
        input.setSelectedRange(NSRange(location: restoredDraft ? sourceLength : 0, length: restoredDraft ? 0 : sourceLength))
        if CommandLine.arguments.contains("--benchmark-startup") {
            let elapsed = Double(DispatchTime.now().uptimeNanoseconds - appMainStarted) / 1_000_000
            print(String(format: "App main to first window ready: %.3f ms", elapsed))
            fflush(stdout)
            NSApp.terminate(nil)
        }
        if let index = CommandLine.arguments.firstIndex(of: "--smoke-test"), CommandLine.arguments.count > index + 1 {
            let destination = CommandLine.arguments[index + 1]
            // A timer, not the main queue: the preview arrives on that queue while a check waits.
            Timer.scheduledTimer(withTimeInterval: 0.6, repeats: false) { _ in MainActor.assumeIsolated { self.smokeTest(destination: destination) } }
        }
        if let index = CommandLine.arguments.firstIndex(of: "--shortcut-test"), CommandLine.arguments.count > index + 1 {
            let destination = CommandLine.arguments[index + 1]
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { self.runShortcutTests(destination: destination) }
        }
        // Only signed release builds (bundle ID set by package-mac.sh) touch the
        // installed keyboard; a development build must never replace it.
        if !testRun, Bundle.main.bundleIdentifier == "com.neptype.mac" { DispatchQueue.main.async { self.refreshInstalledKeyboard() } }
        if !quietStart, modePersistence != nil, !UserDefaults.standard.bool(forKey: "neptypePadGuideSeen") {
            UserDefaults.standard.set(true, forKey: "neptypePadGuideSeen")
            DispatchQueue.main.async { self.guideAction(nil) }
        }
        #if NEPTYPE_VOICE
        if !quietStart { DispatchQueue.main.async { self.openWaitingPractice() } }
        #endif
    }

    /// After an in-app update, bring an installed system keyboard up to the
    /// version bundled in this app. Does nothing if the keyboard was never installed.
    func refreshInstalledKeyboard() {
        guard let resources = Bundle.main.resourceURL else { return }
        let source = resources.appendingPathComponent("Input Methods/NepType Input.app")
        let directory = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Input Methods")
        do { try InputMethodInstaller.refreshAfterAppUpdate(source: source, directory: directory) }
        catch { NSLog("NepType keyboard refresh after update failed: %@", error.localizedDescription) }
        enableOpenAtLoginForExistingKeyboard(directory: directory)
    }

    /// People who installed the keyboard before Open at Login existed never saw
    /// the setup checkbox. Turn it on for them once, so the keyboard keeps
    /// getting updates; macOS shows its own "login item added" notice. Never
    /// repeated, so a user who turns it off keeps it off.
    func enableOpenAtLoginForExistingKeyboard(directory: URL) {
        let defaults = UserDefaults.standard
        guard LoginItem.isSupported, !defaults.bool(forKey: Self.openAtLoginOfferedKey),
              InputMethodInstaller.isInstalled(in: directory) else { return }
        defaults.set(true, forKey: Self.openAtLoginOfferedKey)
        guard !LoginItem.isEnabled else { return }
        do { try LoginItem.set(true) }
        catch { NSLog("NepType could not turn on Open at Login: %@", error.localizedDescription) }
        refreshOpenAtLoginShown()
    }
    static let openAtLoginOfferedKey = "neptypeOpenAtLoginOffered"

    // Keep the menu-bar controls available when the user closes a window.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { showPad(nil) }
        #if NEPTYPE_VOICE
        openWaitingPractice()
        #endif
        return true
    }

    func label(_ value: String, size: CGFloat = 13, weight: NSFont.Weight = .regular, color: NSColor? = nil) -> NSTextField {
        let field = NSTextField(labelWithString: value)
        field.font = NSFont.systemFont(ofSize: size, weight: weight)
        field.textColor = color ?? ink
        field.lineBreakMode = .byWordWrapping
        field.maximumNumberOfLines = 0
        return field
    }

    func stack(_ views: [NSView], vertical: Bool = true, spacing: CGFloat = 12) -> NSStackView {
        let result = NSStackView(views: views)
        result.orientation = vertical ? .vertical : .horizontal
        result.alignment = vertical ? .leading : .centerY
        result.spacing = spacing
        result.translatesAutoresizingMaskIntoConstraints = false
        return result
    }

    func button(_ title: String, action: Selector, id: String? = nil) -> NSButton {
        let result = NSButton(title: title, target: self, action: action)
        result.bezelStyle = .rounded
        result.controlSize = .large
        if let id { result.setAccessibilityIdentifier(id) }
        return result
    }

    func flexible() -> NSView {
        let view = NSView()
        view.setContentHuggingPriority(.defaultLow, for: .horizontal)
        return view
    }

    func preferredPadTextSize(_ defaults: UserDefaults = .standard) -> Double {
        let stored = defaults.double(forKey: "neptypePadTextSize")
        return (16...30).contains(stored) ? stored : 18
    }

    func preferredStartupLanguage(_ defaults: UserDefaults = .standard) -> TypingLanguage {
        guard let stored = defaults.string(forKey: "neptypePadStartupLanguage"),
              let language = TypingLanguage(rawValue: stored), language != .english else { return .nepali }
        return language
    }

    /// Where the pad kept the choice before it was shared with the input method.
    static let nepaliDigitsKey = "neptypePadNepaliDigits"
    func preferredNepaliDigits(_ defaults: UserDefaults) -> [TypingLanguage: Bool] { MacNepaliDigits(defaults).saved }

    /// Whether numbers in the output use ०–९: the mode's saved choice, or the engine's default for it.
    var nepaliDigits: Bool {
        composer.state.language != .english
            && (savedNepaliDigits[composer.state.language] ?? InputSession.nepaliDigitsDefault(composer.state.language))
    }

    func storeStartupLanguage(_ language: TypingLanguage, defaults: UserDefaults = .standard) {
        defaults.set(language.rawValue, forKey: "neptypePadStartupLanguage")
    }

    func pin(_ view: NSView, inside parent: NSView, inset: CGFloat) {
        view.translatesAutoresizingMaskIntoConstraints = false
        parent.addSubview(view)
        NSLayoutConstraint.activate([
            view.leadingAnchor.constraint(equalTo: parent.leadingAnchor, constant: inset),
            view.trailingAnchor.constraint(equalTo: parent.trailingAnchor, constant: -inset),
            view.topAnchor.constraint(equalTo: parent.topAnchor, constant: inset),
            view.bottomAnchor.constraint(equalTo: parent.bottomAnchor, constant: -inset)
        ])
    }

    func textArea(editable: Bool, id: String) -> (NSScrollView, NSTextView) {
        let scroll = NSScrollView()
        scroll.borderType = .noBorder
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = true
        scroll.backgroundColor = surface
        scroll.wantsLayer = true
        scroll.layer?.cornerRadius = 8
        // Match the scroll view's initial content width before attaching the
        // autoresizing document view. Starting at a fixed 650 points adds that
        // width again when Auto Layout sizes the initially empty scroll view.
        let frame = NSRect(x: 0, y: 0, width: scroll.contentSize.width, height: 140)
        let text: CandidateShortcutTextView = editable ? CandidateShortcutTextView(frame: frame) : InteractiveOutputTextView(frame: frame)
        text.onCandidateShortcut = { [weak self] index in self?.chooseCandidate(at: index) }
        text.isEditable = editable
        text.isSelectable = true
        text.isRichText = false
        text.allowsUndo = false
        text.isAutomaticQuoteSubstitutionEnabled = false
        text.isAutomaticDashSubstitutionEnabled = false
        text.isAutomaticTextReplacementEnabled = false
        text.isAutomaticSpellingCorrectionEnabled = false
        text.isContinuousSpellCheckingEnabled = false
        text.font = NSFont.systemFont(ofSize: editable ? 18 : 24)
        text.textColor = ink
        text.backgroundColor = surface
        text.insertionPointColor = accent
        text.textContainerInset = NSSize(width: 10, height: 10)
        text.isVerticallyResizable = true
        text.isHorizontallyResizable = false
        text.autoresizingMask = [.width]
        text.minSize = NSSize(width: 0, height: 72)
        text.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        text.textContainer?.containerSize = NSSize(width: scroll.contentSize.width, height: CGFloat.greatestFiniteMagnitude)
        text.textContainer?.widthTracksTextView = true
        text.setAccessibilityLabel(editable ? "Romanized input" : "Nepali output")
        text.setAccessibilityIdentifier(id)
        scroll.documentView = text
        return (scroll, text)
    }

    func copyIcon(action: Selector, label: String, id: String) -> CopyIconButton {
        let image = NSImage(systemSymbolName: "doc.on.doc", accessibilityDescription: label) ?? NSImage()
        let control = CopyIconButton(image: image, target: self, action: action)
        control.isBordered = false
        control.contentTintColor = muted
        control.toolTip = label
        control.setAccessibilityLabel(label)
        control.setAccessibilityIdentifier(id)
        control.translatesAutoresizingMaskIntoConstraints = false
        control.widthAnchor.constraint(equalToConstant: 32).isActive = true
        control.heightAnchor.constraint(equalToConstant: 32).isActive = true
        return control
    }

    func editorPanel(_ scroll: NSScrollView, heading: String, action: NSView, primary: Bool = false) -> NSView {
        let panel = ThemedLayerView()
        panel.style = { palette, layer in
            layer.backgroundColor = palette.surface.cgColor
            layer.cornerRadius = 9
            layer.borderWidth = 1
            layer.borderColor = palette.line.cgColor
        }
        panel.translatesAutoresizingMaskIntoConstraints = false
        let title = label(heading, size: 11, color: primary ? ink : muted)
        var headerViews: [NSView] = [title, flexible()]
        if primary {
            let feedback = label("Copied", size: 11, color: muted)
            feedback.isHidden = true
            feedback.setAccessibilityIdentifier("copy-feedback")
            copyButton.feedbackLabel = feedback
            headerViews.append(feedback)
        }
        headerViews.append(action)
        let header = stack(headerViews, vertical: false, spacing: 8)
        header.edgeInsets = NSEdgeInsets(top: 0, left: 12, bottom: 0, right: 10)
        header.heightAnchor.constraint(equalToConstant: 35).isActive = true
        let line = ThemedLayerView()
        line.style = { palette, layer in layer.backgroundColor = palette.line.cgColor }
        line.translatesAutoresizingMaskIntoConstraints = false
        line.heightAnchor.constraint(equalToConstant: 1).isActive = true
        let contents = stack([header, line, scroll], spacing: 0)
        pin(contents, inside: panel, inset: 1)
        for view in [header, line, scroll] { view.widthAnchor.constraint(equalTo: contents.widthAnchor).isActive = true }
        scroll.setContentHuggingPriority(.defaultLow, for: .vertical)
        return panel
    }

    func makeWindow() {
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 720, height: 540),
                          styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        window.title = "NepType · Typing pad"
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.contentMinSize = NSSize(width: 520, height: 398)
        window.delegate = self
        window.center()
        window.backgroundColor = appearance.palette.background
        window.appearance = appearance.windowAppearance
        let root = ThemedLayerView()
        root.style = { palette, layer in layer.backgroundColor = palette.background.cgColor }
        window.contentView = root
        let ambient = AmbientView(frame: .zero)
        ambient.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(ambient)
        NSLayoutConstraint.activate([
            ambient.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            ambient.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            ambient.topAnchor.constraint(equalTo: root.topAnchor),
            ambient.bottomAnchor.constraint(equalTo: root.bottomAnchor)
        ])
        self.ambient = ambient

        let glyph = NSImageView()
        if let url = Bundle.main.url(forResource: "NepTypeMark", withExtension: "png") {
            glyph.image = NSImage(contentsOf: url)
        }
        glyph.imageScaling = .scaleProportionallyUpOrDown
        glyph.setAccessibilityLabel("NepType logo")
        glyph.wantsLayer = true
        glyph.layer?.cornerRadius = 7
        glyph.layer?.cornerCurve = .continuous
        glyph.layer?.masksToBounds = true
        glyph.widthAnchor.constraint(equalToConstant: 32).isActive = true
        glyph.heightAnchor.constraint(equalToConstant: 32).isActive = true
        let name = label("NepType", size: 13, weight: .medium)
        mode = NSSegmentedControl(labels: ["Nepali + EN", "All Nepali"], trackingMode: .selectOne, target: self, action: #selector(modeChanged(_:)))
        mode.controlSize = .small
        mode.segmentStyle = .rounded
        mode.font = NSFont.systemFont(ofSize: 11)
        mode.selectedSegment = 0
        mode.setAccessibilityIdentifier("language-switch")
        mode.setAccessibilityLabel("Output mode")
        mode.setAccessibilityHelp("Nepali plus English keeps recognized English words. All Nepali writes English words in Nepali letters too.")
        settingsMode = mode
        let info = NSButton(image: NSImage(systemSymbolName: "questionmark.circle", accessibilityDescription: "Typing settings and help") ?? NSImage(), target: self, action: #selector(showModeInfo(_:)))
        info.isBordered = false
        info.contentTintColor = muted
        info.toolTip = "Typing settings and help · Nepali + EN keeps recognized English words. All Nepali writes every word in Nepali letters."
        info.setAccessibilityLabel("Typing settings and help")
        info.setAccessibilityHelp(info.toolTip)
        info.setAccessibilityIdentifier("output-mode-info")
        info.widthAnchor.constraint(equalToConstant: 24).isActive = true
        info.heightAnchor.constraint(equalToConstant: 28).isActive = true
        modeInfo = info
        let appearanceControl = AppearanceSegmentedControl(manager: appearance, preference: appearance.preference, initialDark: appearance.resolvedDark)
        appearanceControl.setAccessibilityIdentifier("appearance-control")
        appearanceControl.toolTip = "Appearance"
        appearanceControl.onSelect = { [weak self] next in
            guard let self, let control = self.appearanceControl else { return }
            self.changeAppearance(next, from: control)
        }
        appearanceControl.onCancel = { [weak self] in
            guard let self else { return }
            self.window.makeFirstResponder(self.input)
        }
        appearanceControl.widthAnchor.constraint(equalToConstant: 108).isActive = true
        appearanceControl.heightAnchor.constraint(equalToConstant: 32).isActive = true
        self.appearanceControl = appearanceControl
        let share = NSButton(image: NSImage(systemSymbolName: "square.and.arrow.up", accessibilityDescription: "Share output") ?? NSImage(), target: self, action: #selector(shareAction(_:)))
        share.isBordered = false
        share.contentTintColor = muted
        share.setAccessibilityLabel("Share output")
        share.setAccessibilityIdentifier("share-output")
        share.widthAnchor.constraint(equalToConstant: 28).isActive = true
        shareButton = share
        let toolbar = stack([glyph, name, flexible(), mode!, appearanceControl, share, info], vertical: false, spacing: 8)
        toolbar.heightAnchor.constraint(equalToConstant: 32).isActive = true

        // Settings live behind the help control instead of occupying the pad.
        let slider = NSSlider(value: preferredPadTextSize(), minValue: 16, maxValue: 30, target: self, action: #selector(textSizeChanged(_:)))
        slider.setAccessibilityLabel("Typing pad text size")
        settingsTextSize = slider
        let reset = button("Reset text size", action: #selector(resetPadSettings(_:)), id: "reset-pad-settings")
        reset.controlSize = .small
        reset.setAccessibilityHelp("Resets text size; current text and output mode remain unchanged.")
        settingsReset = reset
        let digits = NSButton(checkboxWithTitle: "Nepali digits (१२३)", target: self, action: #selector(nepaliDigitsChanged(_:)))
        digits.setAccessibilityIdentifier("nepali-digits")
        digits.setAccessibilityHelp("Writes numbers with Nepali digits, such as ३ बजे. 5kg, emails and links stay as typed.")
        settingsDigits = digits
        let purnabiram = NSButton(checkboxWithTitle: "Space before ।", target: self, action: #selector(purnabiramSpaceChanged(_:)))
        purnabiram.setAccessibilityIdentifier("purnabiram-space")
        purnabiram.setAccessibilityHelp("Writes a space between the last word and the purnabiram, such as घर ।")
        settingsPurnabiram = purnabiram

        let clear = button("Clear", action: #selector(clearAction(_:)), id: "clear")
        clear.isBordered = false
        clear.font = NSFont.systemFont(ofSize: 11)
        clear.contentTintColor = muted
        let (sourceScroll, sourceText) = textArea(editable: true, id: "roman-input")
        self.sourceScroll = sourceScroll
        input = sourceText
        input.delegate = self
        let sourcePanel = editorPanel(sourceScroll, heading: "Roman input", action: clear)
        sourcePanel.heightAnchor.constraint(equalToConstant: 108).isActive = true

        // The title remains available as accessibility context, without a
        // visible heading line above the suggestion buttons.
        candidateTitle = label("", size: 11, color: muted)
        candidatePrevious = button("‹", action: #selector(previousCandidates(_:)), id: "candidate-previous")
        candidateNext = button("›", action: #selector(nextCandidates(_:)), id: "candidate-next")
        for control in [candidatePrevious!, candidateNext!] {
            control.controlSize = .small
            control.widthAnchor.constraint(equalToConstant: 24).isActive = true
        }
        candidatePrevious.setAccessibilityLabel("Previous suggestion page")
        candidateNext.setAccessibilityLabel("Next suggestion page")
        candidatePageLabel = label("", size: 11, color: muted)
        candidatePageLabel.setAccessibilityLabel("Suggestion page")
        candidateRow = stack([], vertical: false, spacing: 6)
        candidateRow.setContentHuggingPriority(.defaultLow, for: .horizontal)
        candidateRow.setAccessibilityLabel("Word suggestions")
        let suggestions = stack([candidateRow!, candidatePageLabel!, candidatePrevious!, candidateNext!], vertical: false, spacing: 6)
        suggestions.heightAnchor.constraint(equalToConstant: 36).isActive = true
        candidateBar = suggestions
        candidateMeasure.bezelStyle = .rounded; candidateMeasure.controlSize = .large
        candidateMeasure.font = NSFont.systemFont(ofSize: 14, weight: .regular)
        suggestions.postsFrameChangedNotifications = true
        NotificationCenter.default.addObserver(forName: NSView.frameDidChangeNotification, object: suggestions, queue: .main) { [weak self] _ in
            // Refit the row after layout settles; only rebuild if the pages change.
            DispatchQueue.main.async {
                guard let self, self.active != nil, !self.candidateTitles.isEmpty,
                      self.candidatePageLayout() != self.candidatePageStarts else { return }
                self.refreshCandidates()
            }
        }

        let (resultScroll, resultText) = textArea(editable: false, id: "nepali-output")
        self.resultScroll = resultScroll
        output = resultText as? InteractiveOutputTextView
        output.delegate = self
        let initialPalette = appearance.palette
        output.selectedTextAttributes = [.backgroundColor: initialPalette.accent.withAlphaComponent(0.2), .foregroundColor: initialPalette.ink]
        output.onWordClick = { [weak self] word in self?.selectOutputWord(word) }
        padTextSize = preferredPadTextSize()
        applyPadFonts()
        copyButton = copyIcon(action: #selector(copyOutput(_:)), label: "Copy text", id: "copy-output")
        let wrongWord = button("Wrong word?", action: #selector(reportWrongWord(_:)), id: "wrong-word")
        wrongWord.image = NSImage(systemSymbolName: "flag", accessibilityDescription: nil)
        wrongWord.imagePosition = .imageLeading
        wrongWord.isBordered = false
        wrongWord.font = NSFont.systemFont(ofSize: 12)
        wrongWord.contentTintColor = ink
        wrongWord.toolTip = "Opens a form in your browser with this word filled in. Nothing is sent until you press Send there."
        wrongWord.setAccessibilityHelp(wrongWord.toolTip)
        let resultPanel = editorPanel(resultScroll, heading: "नेपाली", action: stack([wrongWord, copyButton], vertical: false, spacing: 12), primary: true)
        resultPanel.heightAnchor.constraint(greaterThanOrEqualToConstant: 128).isActive = true
        resultPanel.setContentHuggingPriority(.defaultLow, for: .vertical)

        let shield = NSImageView(image: NSImage(systemSymbolName: "checkmark.shield", accessibilityDescription: nil) ?? NSImage())
        shield.contentTintColor = muted
        shield.widthAnchor.constraint(equalToConstant: 13).isActive = true
        shield.heightAnchor.constraint(equalToConstant: 13).isActive = true
        status = label("Local & offline", size: 11, color: muted)
        status.maximumNumberOfLines = 1
        status.lineBreakMode = .byTruncatingTail
        status.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        status.setAccessibilityIdentifier("status")
        let setup = button("Keyboard setup", action: #selector(keyboardSetupAction(_:)), id: "keyboard-setup")
        keyboardSetupButton = setup
        let footer = stack([shield, status!, flexible(), setup], vertical: false, spacing: 6)
        footer.heightAnchor.constraint(greaterThanOrEqualToConstant: 24).isActive = true
        let setupLink = button("Add NepType to your Mac keyboard", action: #selector(keyboardSetupAction(_:)), id: "keyboard-setup-link")
        setupLink.isBordered = false
        setupLink.contentTintColor = muted
        let setupInfo = NSButton(image: NSImage(systemSymbolName: "info.circle", accessibilityDescription: "How to add NepType to your Mac keyboard") ?? NSImage(), target: self, action: #selector(keyboardSetupAction(_:)))
        setupInfo.isBordered = false
        setupInfo.contentTintColor = muted
        setupInfo.setAccessibilityIdentifier("keyboard-setup-info")
        let setupBanner = stack([flexible(), setupLink, setupInfo], vertical: false, spacing: 6)
        setupBanner.heightAnchor.constraint(equalToConstant: 28).isActive = true
        let main = stack([toolbar, setupBanner, sourcePanel, suggestions, resultPanel, footer], spacing: 11)
        pin(main, inside: root, inset: 16)
        for view in [toolbar, setupBanner, sourcePanel, suggestions, resultPanel, footer] { view.widthAnchor.constraint(equalTo: main.widthAnchor).isActive = true }
    }

    func makeMenu() {
        let menu = NSMenu()
        let appItem = NSMenuItem()
        menu.addItem(appItem)
        let appMenu = NSMenu()
        appItem.submenu = appMenu
        appMenu.addItem(withTitle: "About NepType", action: #selector(aboutAction(_:)), keyEquivalent: "").target = self
        if let check = updater?.makeMenuItem() { appMenu.addItem(check) }
        appMenu.addItem(withTitle: "Getting Started…", action: #selector(guideAction(_:)), keyEquivalent: "").target = self
        appMenu.addItem(withTitle: "Typing Settings…", action: #selector(settingsAction(_:)), keyEquivalent: ",").target = self
        if LoginItem.isSupported { appMenu.addItem(withTitle: "Open at Login", action: #selector(toggleOpenAtLogin(_:)), keyEquivalent: "").target = self }
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Quit NepType", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let editItem = NSMenuItem()
        menu.addItem(editItem)
        let edit = NSMenu(title: "Edit")
        editItem.submenu = edit
        let undo = edit.addItem(withTitle: "Undo", action: #selector(undoAction(_:)), keyEquivalent: "z"); undo.target = self
        let redo = edit.addItem(withTitle: "Redo", action: #selector(redoAction(_:)), keyEquivalent: "z"); redo.target = self; redo.keyEquivalentModifierMask = [.command, .shift]
        edit.addItem(.separator())
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        edit.addItem(.separator())
        let copy = edit.addItem(withTitle: "Copy Output", action: #selector(copyOutput(_:)), keyEquivalent: "c")
        copy.target = self; copy.keyEquivalentModifierMask = [.command, .shift]
        edit.addItem(withTitle: "Copy Original", action: #selector(copyOriginal(_:)), keyEquivalent: "").target = self
        let typingItem = NSMenuItem()
        menu.addItem(typingItem)
        let typing = NSMenu(title: "Typing")
        typingItem.submenu = typing
        let toggle = typing.addItem(withTitle: "Switch output mode", action: #selector(toggleLanguage(_:)), keyEquivalent: " ")
        toggle.target = self; toggle.keyEquivalentModifierMask = [.command, .shift]
        let typingDigits = typing.addItem(withTitle: "Nepali digits (१२३)", action: #selector(nepaliDigitsChanged(_:)), keyEquivalent: "")
        typingDigits.target = self
        digitsMenuItems.append(typingDigits)
        addPurnabiramItem(to: typing)
        let keepOriginal = typing.addItem(withTitle: "Keep Original Word", action: #selector(keepOriginalWord(_:)), keyEquivalent: "o")
        keepOriginal.target = self; keepOriginal.keyEquivalentModifierMask = [.command, .shift]
        let previousPage = typing.addItem(withTitle: "Previous Suggestions", action: #selector(previousCandidates(_:)), keyEquivalent: "[")
        previousPage.target = self; previousPage.keyEquivalentModifierMask = [.command, .option]
        let nextPage = typing.addItem(withTitle: "Next Suggestions", action: #selector(nextCandidates(_:)), keyEquivalent: "]")
        nextPage.target = self; nextPage.keyEquivalentModifierMask = [.command, .option]
        for index in 0..<Self.maxCandidatesPerPage {
            let item = typing.addItem(withTitle: "Choose Suggestion \(index + 1)", action: #selector(candidateAction(_:)), keyEquivalent: "\(index + 1)")
            item.target = self; item.tag = index; item.keyEquivalentModifierMask = [.command]
        }
        NSApp.mainMenu = menu
    }

    func makeStatusMenu() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let url = Bundle.main.url(forResource: "NepTypeMark", withExtension: "png"),
           let image = NSImage(contentsOf: url) {
            image.size = NSSize(width: 18, height: 18)
            image.isTemplate = false
            item.button?.image = image
        } else {
            item.button?.title = "NT"
        }
        item.button?.setAccessibilityLabel("NepType typing pad")
        let menu = NSMenu()
        let open = menu.addItem(withTitle: "Open typing pad", action: #selector(openPad(_:)), keyEquivalent: "")
        open.target = self
        let current = menu.addItem(withTitle: "Pad language: Nepali", action: #selector(toggleLanguageFromMenu(_:)), keyEquivalent: "")
        current.target = self
        statusLanguageItem = current
        let digits = menu.addItem(withTitle: "Nepali digits (१२३)", action: #selector(nepaliDigitsChanged(_:)), keyEquivalent: "")
        digits.target = self
        digitsMenuItems.append(digits)
        addPurnabiramItem(to: menu)
        let settings = menu.addItem(withTitle: "Typing settings…", action: #selector(settingsAction(_:)), keyEquivalent: "")
        settings.target = self
        let report = menu.addItem(withTitle: "Report a wrong word…", action: #selector(reportWrongWord(_:)), keyEquivalent: "")
        report.target = self
        report.image = NSImage(systemSymbolName: "flag", accessibilityDescription: nil)
        let guide = menu.addItem(withTitle: "Getting started…", action: #selector(guideAction(_:)), keyEquivalent: "")
        guide.target = self
        if let check = updater?.makeMenuItem() { menu.addItem(check) }
        if LoginItem.isSupported { menu.addItem(withTitle: "Open at login", action: #selector(toggleOpenAtLogin(_:)), keyEquivalent: "").target = self }
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit NepType", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "")
        item.menu = menu
        statusItem = item
    }

    @objc func toggleOpenAtLogin(_ sender: Any?) {
        setOpenAtLogin(!LoginItem.isEnabled)
    }

    /// Reads the login item state once, outside menu validation.
    func refreshOpenAtLoginShown() {
        openAtLoginShown = readsLoginItemState && LoginItem.isSupported && LoginItem.isEnabled
    }

    // Catch changes made in System Settings › Login Items while NepType was in the background.
    func applicationDidBecomeActive(_ notification: Notification) {
        appearance?.systemAppearanceMayHaveChanged()
        refreshOpenAtLoginShown()
        // Choices made in the input method's menu apply here too.
        let digits = digitsPreferences.map(\.saved) ?? savedNepaliDigits, space = purnabiramPreferences?.isOn ?? purnabiramSpace
        if digits != savedNepaliDigits || space != purnabiramSpace {
            (savedNepaliDigits, purnabiramSpace) = (digits, space)
            refresh(syncInput: false)
        }
    }

    /// Turns the login item on or off, explaining any step macOS leaves to the user.
    func setOpenAtLogin(_ enabled: Bool) {
        defer { refreshOpenAtLoginShown() }
        do {
            try LoginItem.set(enabled)
            if enabled, LoginItem.needsApproval {
                let alert = NSAlert()
                alert.window.appearance = appearance.windowAppearance
                alert.messageText = "Allow NepType in Login Items"
                alert.informativeText = "macOS has NepType switched off in Login Items. Turn it on there so NepType can keep your keyboard up to date."
                alert.addButton(withTitle: "Open Login Items")
                alert.addButton(withTitle: "Later")
                if alert.runModal() == .alertFirstButtonReturn { SMAppService.openSystemSettingsLoginItems() }
            }
        } catch {
            let alert = NSAlert()
            alert.window.appearance = appearance.windowAppearance
            alert.messageText = enabled ? "Couldn't turn on Open at Login" : "Couldn't turn off Open at Login"
            alert.informativeText = error.localizedDescription + "\n\nYou can change it in System Settings › General › Login Items."
            alert.addButton(withTitle: "OK")
            alert.runModal()
        }
    }

    /// The keyboard-setup alerts carry a checkbox, on by default, offering to
    /// open NepType at login so the keyboard keeps getting updates.
    func offerOpenAtLogin(on alert: NSAlert) {
        guard LoginItem.isSupported, !LoginItem.isEnabled else { return }
        // The user now decides here; the one-time default for older installs must not override it.
        UserDefaults.standard.set(true, forKey: Self.openAtLoginOfferedKey)
        alert.showsSuppressionButton = true
        alert.suppressionButton?.title = "Open NepType at login to keep the keyboard up to date"
        alert.suppressionButton?.state = .on
        alert.suppressionButton?.setAccessibilityIdentifier("open-at-login")
    }
    func applyOpenAtLoginChoice(from alert: NSAlert) {
        guard alert.showsSuppressionButton, alert.suppressionButton?.state == .on else { return }
        setOpenAtLogin(true)
    }

    @objc func toggleLanguageFromMenu(_ sender: Any?) {
        mode.selectedSegment = mode.selectedSegment == 0 ? 1 : 0
        composer.setLanguage(mode.selectedSegment == 0 ? .nepali : .allNepali)
        refresh(syncInput: false)
        status.stringValue = composer.state.language == .allNepali ? "All Nepali" : "Nepali + EN"
    }

    @objc func openPad(_ sender: Any?) {
        showPad(sender)
        #if NEPTYPE_VOICE
        openWaitingPractice()
        #endif
    }

    @objc func showPad(_ sender: Any?) {
        // After a quiet start at login the app has no Dock icon until the pad opens.
        if NSApp.activationPolicy() != .regular { NSApp.setActivationPolicy(.regular) }
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc func settingsLanguageChanged(_ sender: NSSegmentedControl) {
        mode.selectedSegment = sender.selectedSegment
        composer.setLanguage(mode.selectedSegment == 0 ? .nepali : .allNepali)
        refresh(syncInput: false)
        status.stringValue = composer.state.language == .allNepali ? "All Nepali" : "Nepali + EN"
    }

    /// Saves the opposite of what is shown, for the current mode. English offers no choice.
    @objc func nepaliDigitsChanged(_ sender: Any?) {
        let language = composer.state.language
        guard language != .english else { refresh(syncInput: false); return }
        let on = (sender as? NSButton).map { $0.state == .on } ?? !nepaliDigits
        savedNepaliDigits[language] = on
        digitsPreferences?[language] = on
        refresh(syncInput: false)
        status.stringValue = on ? "Nepali digits on · ३ बजे" : "Nepali digits off · 3 बजे"
    }

    private func addPurnabiramItem(to menu: NSMenu) {
        let item = menu.addItem(withTitle: "Space before ।", action: #selector(purnabiramSpaceChanged(_:)), keyEquivalent: "")
        item.target = self
        purnabiramMenuItems.append(item)
    }
    @objc func purnabiramSpaceChanged(_ sender: Any?) {
        purnabiramSpace = (sender as? NSButton).map { $0.state == .on } ?? !purnabiramSpace
        purnabiramPreferences?.isOn = purnabiramSpace
        refresh(syncInput: false)
        status.stringValue = purnabiramSpace ? "Space before the purnabiram on · घर\u{a0}।" : "Space before the purnabiram off · घर।"
    }

    @objc func textSizeChanged(_ sender: NSSlider) {
        padTextSize = sender.doubleValue
        applyPadFonts()
        if !CommandLine.arguments.contains("--smoke-test") && !CommandLine.arguments.contains("--benchmark-startup") {
            UserDefaults.standard.set(sender.doubleValue, forKey: "neptypePadTextSize")
        }
    }

    func resetPadPreferences(_ defaults: UserDefaults = .standard) {
        for key in ["neptypePadTextSize", "neptypePadGuideSeen"] { defaults.removeObject(forKey: key) }
    }

    @objc func resetPadSettings(_ sender: Any?) {
        resetPadPreferences()
        settingsTextSize?.doubleValue = 18
        padTextSize = 18
        applyPadFonts()
        status.stringValue = "Pad settings reset · Your text and current language remain unchanged"
    }

    @objc private func appearanceDidChange(_ note: Notification) {
        if let systemChange = note.userInfo?[AppearanceManager.systemChangeKey] as? Bool, systemChange,
           let oldDark = note.userInfo?[AppearanceManager.oldDarkKey] as? Bool,
           let newDark = note.userInfo?[AppearanceManager.newDarkKey] as? Bool, oldDark != newDark {
            let windows = fadeWindowsForAppearance()
            // The OS has already switched System appearance by the time this notification arrives.
            // Pin the windows to the previous appearance so the snapshot really holds the old theme.
            let oldStyle = NSAppearance(named: oldDark ? .darkAqua : .aqua)
            for window in windows { window.appearance = oldStyle }
            let snapshots = appearance.prepareFade(in: windows)
            applyAppearance()
            appearance.startFade(snapshots, toDark: newDark)
            return
        }
        applyAppearance()
    }

    private func fadeWindowsForAppearance() -> [NSWindow] {
        var windows: [NSWindow] = []
        if let window { windows.append(window) }
        #if NEPTYPE_VOICE
        if let practice = voicePractice, practice.window.isVisible { windows.append(practice.window) }
        #endif
        return windows
    }

    /// Repaints in place after a preference or live System change; text, caret and undo state are untouched.
    func applyAppearance() {
        guard let appearance else { return }
        let palette = appearance.palette
        appearance.apply(to: window)
        window.backgroundColor = palette.background
        activeGuideAlert?.window.appearance = appearance.windowAppearance
        activeGuideAlert?.window.contentView?.needsDisplay = true
        modeInfoPopover?.contentViewController?.view.appearance = appearance.windowAppearance
        modeInfoPopover?.contentViewController?.view.needsDisplay = true
        appearanceSettingsEntry?.updateState()
        #if NEPTYPE_VOICE
        voicePractice?.window.appearance = appearance.windowAppearance
        voicePractice?.window.backgroundColor = palette.background
        #endif
        input?.textColor = palette.ink
        input?.insertionPointColor = palette.accent
        input?.backgroundColor = palette.surface
        output?.textColor = palette.ink
        output?.insertionPointColor = palette.accent
        output?.backgroundColor = palette.surface
        output?.selectedTextAttributes = [.backgroundColor: palette.accent.withAlphaComponent(0.2), .foregroundColor: palette.ink]
        sourceScroll?.backgroundColor = palette.surface
        resultScroll?.backgroundColor = palette.surface
        window.contentView?.needsDisplay = true
        window.contentView?.subviews.forEach { $0.needsDisplay = true }
        let focusedCandidate = (window.firstResponder as? CandidateChoiceButton).flatMap { button in
            candidateRow.arrangedSubviews.firstIndex { $0 === button }.map { (index: $0, value: button.candidateValue) }
        }
        if !candidateRow.arrangedSubviews.isEmpty || active != nil { refreshCandidates() }
        if let focusedCandidate {
            let matches = candidateRow.arrangedSubviews.compactMap { $0 as? CandidateChoiceButton }
            let restored = matches.first { $0.candidateValue == focusedCandidate.value }
                ?? (focusedCandidate.index < matches.count ? matches[focusedCandidate.index] : nil)
            if let restored { window.makeFirstResponder(restored) } else { window.makeFirstResponder(input) }
        }
        window.displayIfNeeded()
    }

    /// Applies a header/Appearance-row selection. Same resolved theme slides the pill only;
    /// a resolved theme change fades the window and lifts the pressed control above the fade.
    func changeAppearance(_ next: AppearancePreference, from control: AppearanceSegmentedControl) {
        let oldDark = appearance.resolvedDark
        let newDark = next.resolvedDark(systemDark: appearance.systemDark)
        if oldDark == newDark {
            appearance.set(next, in: window)
            return
        }
        let sameWindow = control.window === window
        let extra = fadeWindowsForAppearance().filter { $0 !== window }
        appearance.set(next, in: window, extraWindows: extra, lifted: sameWindow ? control : nil) { oldDark, newDark, oldPreference, newPreference in
            guard sameWindow else { return nil }
            return AppearanceSegmentedControl(manager: nil, preference: newPreference, fromPreference: oldPreference,
                                              initialDark: newDark, fromDark: oldDark, interactive: false)
        }
    }

    @objc func showModeInfo(_ sender: NSButton) {
        if modeInfoPopover?.isShown == true { modeInfoPopover?.performClose(nil); return }
        if modeInfoPopover == nil {
            let text = label("Nepali + EN keeps recognized English words.\nAll Nepali writes every word in Nepali letters.", size: 12, color: muted)
            text.preferredMaxLayoutWidth = 268
            let content = NSViewController()
            let background = ThemedLayerView(frame: NSRect(x: 0, y: 0, width: 304, height: 300))
            background.style = { palette, layer in
                layer.backgroundColor = palette.surface.cgColor
                layer.cornerRadius = 10
            }
            background.appearance = appearance.windowAppearance
            content.view = background
            let guide = button("Quick guide", action: #selector(guideAction(_:)), id: "quick-guide")
            guide.controlSize = .small
            let appearanceEntry = AppearanceSettingsEntry(manager: appearance, width: 268) { [weak self] control, next in
                self?.changeAppearance(next, from: control)
            }
            appearanceEntry.setAccessibilityIdentifier("appearance-settings")
            appearanceEntry.control.onCancel = { [weak self] in self?.modeInfoPopover?.performClose(nil) }
            appearanceSettingsEntry = appearanceEntry
            let contents = stack([label("Typing settings", size: 14, weight: .medium), text,
                                  settingsDigits!, settingsPurnabiram!, appearanceEntry, label("Text size", size: 11, color: muted), settingsTextSize!, settingsReset!, guide], spacing: 12)
            #if NEPTYPE_VOICE
            if voiceCanRun {
                let entry = VoiceSettingsEntry(isOn: voiceSwitch?.isOn ?? true, width: 268, target: self, action: #selector(practiceVoiceTyping(_:))) { [weak self] on in
                    self?.voiceSwitch?.isOn = on
                    self?.fitModeInfo()
                }
                contents.insertArrangedSubview(entry, at: 5) // after the two typing switches and appearance
                voiceEntry = entry
            }
            #endif
            pin(contents, inside: background, inset: 18)
            for view in [text, settingsTextSize!, appearanceEntry] { view.widthAnchor.constraint(equalTo: contents.widthAnchor).isActive = true }
            let popover = NSPopover()
            popover.contentViewController = content
            popover.behavior = .transient
            modeInfoPopover = popover
            fitModeInfo()
        }
        modeInfoPopover?.show(relativeTo: sender.bounds, of: sender, preferredEdge: .minY)
    }

    @objc func settingsAction(_ sender: Any?) {
        showPad(sender)
        if modeInfoPopover?.isShown != true, let modeInfo { showModeInfo(modeInfo) }
    }

    @objc func guideAction(_ sender: Any?) {
        let guide = makeGuideAlert()
        activeGuideAlert = guide
        guide.runModal()
        activeGuideAlert = nil
        showPad(nil)
    }

    /// The first-run / Quick guide alert, including the Appearance section.
    func makeGuideAlert() -> NSAlert {
        let guide = NSAlert()
        guide.window.appearance = appearance.windowAppearance
        guide.messageText = "Get started with NepType"
        guide.informativeText = "1. Type Roman Nepali, such as ma office janchu.\n2. Press ⌘1–5 to choose a visible spelling, or ⌘⇧O to keep the Roman word.\n3. Copy or share your Nepali message.\n\nYour draft is saved locally; Clear deletes it. NepType works offline. Keyboard setup offers the experimental Mac input source; host-app compatibility still needs testing."
        guide.accessoryView = guideAppearanceView()
        guide.addButton(withTitle: "Start typing")
        return guide
    }

    private func guideAppearanceView() -> NSView {
        let entry = AppearanceSettingsEntry(manager: appearance, width: 360) { [weak self] control, next in
            self?.changeAppearance(next, from: control)
        }
        entry.setAccessibilityIdentifier("guide-appearance")
        let container = NSView(frame: NSRect(x: 0, y: 0, width: 360, height: 80))
        entry.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(entry)
        NSLayoutConstraint.activate([
            entry.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            entry.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            entry.topAnchor.constraint(equalTo: container.topAnchor, constant: 8),
            entry.bottomAnchor.constraint(equalTo: container.bottomAnchor)
        ])
        container.layoutSubtreeIfNeeded()
        let height = entry.fittingSize.height + 8
        container.frame = NSRect(x: 0, y: 0, width: 360, height: max(64, height))
        return container
    }

    /// Separate wrapping rows give every step room at the alert's actual width.
    func instructionList(_ steps: [String], note: String) -> NSView {
        let rows = steps.enumerated().map { index, step -> NSView in
            let bullet = label("•", size: 14)
            bullet.setAccessibilityElement(false)
            bullet.widthAnchor.constraint(equalToConstant: 10).isActive = true
            let text = label(step, size: 13)
            text.maximumNumberOfLines = 0
            text.preferredMaxLayoutWidth = 342
            text.setAccessibilityIdentifier("setup-step-\(index + 1)")
            let row = stack([bullet, text], vertical: false, spacing: 8)
            row.alignment = .top
            return row
        }
        let hint = label(note, size: 12, color: muted)
        hint.maximumNumberOfLines = 0
        hint.preferredMaxLayoutWidth = 360
        let content = stack(rows + [hint], spacing: 14)
        content.setAccessibilityIdentifier("keyboard-instructions")
        content.widthAnchor.constraint(equalToConstant: 360).isActive = true
        for row in rows { row.widthAnchor.constraint(equalTo: content.widthAnchor).isActive = true }
        content.layoutSubtreeIfNeeded()
        content.setFrameSize(content.fittingSize)
        return content
    }

    func keyboardSetupAlert(installed: Bool = false, needsSignIn: Bool = false) -> NSAlert {
        let guide = NSAlert()
        guide.window.appearance = appearance.windowAppearance
        guide.messageText = installed ? "NepType keyboard installed" : "Add NepType to your Mac keyboard"
        if !installed {
            guide.accessoryView = instructionList(["Click Install Keyboard below.", "NepType adds itself to your keyboards and switches to it. If macOS asks, allow it."], note: "Prefer to do it yourself? Open Keyboard Settings, click Edit under Text Input, then + → Nepali → NepType Nepali.\n\nTo switch back, choose your usual keyboard from the input menu.")
            guide.addButton(withTitle: "Install Keyboard")
            guide.addButton(withTitle: "Open Keyboard Settings")
            guide.addButton(withTitle: "Done")
            return guide
        }
        let uninstall = "\n\nTo uninstall, switch keyboards, remove NepType in Keyboard Settings, then delete NepType Input.app from Library/Input Methods in your home folder."
        if needsSignIn {
            let steps = ["Open Keyboard Settings. Under Text Input, click Edit, then +.",
                         "Select Nepali, choose NepType Nepali, then click Add.",
                         "Choose NepType Nepali from the input menu in the menu bar."]
            guide.accessoryView = instructionList(steps, note: "If NepType Nepali isn't listed under Nepali yet, sign out of your Mac, sign back in, then add it." + uninstall)
        } else {
            let steps = ["Look for NepType Nepali in the input menu in the menu bar. It can take a few seconds to appear.",
                         "Not there? Open Keyboard Settings. Under Text Input, click Edit, then +.",
                         "Select Nepali, choose NepType Nepali, then click Add."]
            guide.accessoryView = instructionList(steps, note: "Switch keyboards any time with Control-Space or the Globe key." + uninstall)
        }
        guide.addButton(withTitle: "Open Keyboard Settings")
        guide.addButton(withTitle: "Later")
        return guide
    }

    enum KeyboardSetupEnd { case ready, later, notAdded }

    @objc func keyboardSetupAction(_ sender: Any?) {
        let end = runKeyboardSetup()
        #if NEPTYPE_VOICE
        finishSetup(end, asked: false)
        #endif
    }

    @discardableResult func runKeyboardSetup() -> KeyboardSetupEnd {
        let guide = keyboardSetupAlert()
        switch guide.runModal() {
        case .alertFirstButtonReturn:
            do {
                guard let resources = Bundle.main.resourceURL else { throw InputMethodInstaller.Failure.invalidBundle }
                let source = resources.appendingPathComponent("Input Methods/NepType Input.app")
                let directory = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Input Methods")
                let bundle = try InputMethodInstaller.install(source: source, directory: directory)
                let activation = InputMethodInstaller.activate(installed: bundle)
                if activation == .needsSignIn || activation == .pending {
                    let installed = keyboardSetupAlert(installed: true, needsSignIn: activation == .needsSignIn)
                    offerOpenAtLogin(on: installed)
                    let response = installed.runModal()
                    applyOpenAtLoginChoice(from: installed)
                    if response == .alertFirstButtonReturn { openKeyboardSettings() }
                    return .later
                } else {
                    let ready = keyboardReadyAlert(selected: activation == .selected)
                    offerOpenAtLogin(on: ready)
                    ready.runModal()
                    applyOpenAtLoginChoice(from: ready)
                    return .ready
                }
            } catch {
                let failure = NSAlert()
                failure.window.appearance = appearance.windowAppearance
                failure.messageText = "Keyboard installation"
                failure.informativeText = error.localizedDescription
                failure.addButton(withTitle: "OK")
                failure.runModal()
            }
        case .alertSecondButtonReturn: openKeyboardSettings(); return .later
        default: break
        }
        return .notAdded
    }

    static var carriedInputMethod: URL { Bundle.main.bundleURL.appendingPathComponent("Contents/Resources/Input Methods/NepType Input.app") }

    /// The popover is as high as what it shows.
    func fitModeInfo() {
        guard let content = modeInfoPopover?.contentViewController?.view, let contents = content.subviews.first else { return }
        contents.layoutSubtreeIfNeeded()
        modeInfoPopover?.contentSize = NSSize(width: 304, height: contents.fittingSize.height + 36)
    }

    #if NEPTYPE_VOICE
    func voiceCanRun(in inputMethod: URL) -> Bool {
        #if arch(arm64)
        let architecture = "arm64"
        #else
        let architecture = "x86_64"
        #endif
        return VoiceInstallation(inputMethod: inputMethod, architecture: architecture).availability(loadFailed: false, switchedOn: true, english: false) == .offered
    }
    var voiceIsOffered: Bool { voiceCanRun && voiceSwitch?.isOn != false }

    /// Practising is the last step of Keyboard setup, once. `asked`: Practice voice typing led there.
    func finishSetup(_ end: KeyboardSetupEnd, asked: Bool) {
        let setup: VoicePracticeOffer.Setup = switch end { case .ready: .ready; case .later: .later; case .notAdded: .notAdded }
        if voiceIsOffered, voiceOffer?.opens(after: setup, asked: asked) == true { openPractice(inSetup: !asked) }
    }
    /// macOS could not use the keyboard when setup ended. Now it can.
    func openWaitingPractice() {
        if voiceIsOffered, voicePractice == nil, let voiceOffer, voiceOffer.opensNow(keyboardReady: keyboardIsReady()) { openPractice(inSetup: true) }
    }
    @objc func practiceVoiceTyping(_ sender: Any?) {
        modeInfoPopover?.performClose(nil)
        if keyboardIsReady() { openPractice(inSetup: false) } else { finishSetup(runKeyboardSetup(), asked: true) }
    }
    func openPractice(inSetup: Bool) {
        if let voicePractice { voicePractice.open(); return }
        if NSApp.activationPolicy() != .regular { NSApp.setActivationPolicy(.regular) }
        voiceOffer?.shown()
        let practice = VoicePracticeWindow(link: makePracticeLink(), schedule: PracticeSchedule(), inSetup: inSetup, appearance: appearance, openSettings: {
            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone") { NSWorkspace.shared.open(url) }
        }, closed: { [weak self] in self?.voicePractice = nil })
        voicePractice = practice
        practice.open()
    }
    #endif

    func keyboardReadyAlert(selected: Bool) -> NSAlert {
        let ready = NSAlert()
        ready.window.appearance = appearance.windowAppearance
        ready.messageText = selected ? "NepType keyboard is on" : "NepType keyboard added"
        let steps = selected
            ? ["You can type Roman Nepali in any app now.", "Switch keyboards from the input menu in the menu bar, or press Control-Space or the Globe key."]
            : ["Choose NepType Nepali from the input menu in the menu bar.", "Switch keyboards any time with Control-Space or the Globe key."]
        ready.accessoryView = instructionList(steps, note: "Tab cycles spellings, Space commits, Esc keeps the Roman word. Option-Z turns English on and off; Option-Shift-Z switches Nepali + EN and All Nepali.")
        ready.addButton(withTitle: "Done")
        return ready
    }
    private func openKeyboardSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension") { NSWorkspace.shared.open(url) }
    }
    @objc func practiceAction(_ sender: Any?) {
        showPad(nil)
        status.stringValue = "Try: ma office janchu · Your draft stays here"
        window.makeFirstResponder(input)
    }
    @objc func shareAction(_ sender: Any?) {
        guard !composer.output.isEmpty else { return }
        NSSharingServicePicker(items: [composer.output]).show(relativeTo: copyButton.bounds, of: copyButton, preferredEdge: .minY)
    }
    func applicationWillTerminate(_ notification: Notification) {
        #if NEPTYPE_VOICE
        voicePractice?.window.close()
        #endif
        NotificationCenter.default.removeObserver(self, name: AppearanceManager.changed, object: nil)
        if let suite = appearanceTestSuiteName {
            appearanceTestDefaults?.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Preferences/\(suite).plist"))
        }
        draftSave?.cancel()
        if modePersistence != nil { _ = experience.saveDraft(composer.state) }
    }

    // NSTextView may retain an emoji fallback font as the typing font after
    // inserting an emoji. Reapply the pad font to plain text so subsequent
    // spaces and letters do not inherit emoji glyph metrics. Font fallback
    // remains available for Devanagari and emoji glyphs.
    func applyPadFonts() {
        guard input != nil, output != nil else { return }
        for (view, size) in [(input!, padTextSize), (output!, padTextSize + 6)] {
            let font = view === input ? NSFont.monospacedSystemFont(ofSize: size, weight: .regular) : NSFont.systemFont(ofSize: size)
            if let storage = view.textStorage, storage.length > 0 {
                storage.addAttribute(.font, value: font, range: NSRange(location: 0, length: storage.length))
            }
            var attributes = view.typingAttributes
            attributes[.font] = font
            view.typingAttributes = attributes
        }
    }

    func textDidChange(_ notification: Notification) {
        guard !refreshing else { return }
        applyPadFonts()
        selectedOutputSource = nil
        suppressCandidateSuggestions = false
        if input.string.isEmpty && !composer.state.source.isEmpty {
            composer.clear(caret: (composer.state.source as NSString).length)
        } else {
            let caret = composer.setSource(input.string, caret: input.selectedRange().location)
            showRewrittenPadText(caret)
        }
        status.stringValue = "Local & offline"
        refreshLater()
        if padUpdatesAtOnce { finishPad() }
    }

    /// Works out the preview and suggestions off the main thread, so a key never waits for them.
    /// One runs at a time; edits made meanwhile are then taken together.
    func refreshLater() {
        padRequest &+= 1
        padWaiting = true
        guard !padRunning else { return }
        padRunning = true
        if composer.nepaliDigits != nepaliDigits { composer.setNepaliDigits(nepaliDigits) }
        if composer.purnabiramSpace != purnabiramSpace { composer.setPurnabiramSpace(purnabiramSpace) }
        let request = padRequest, snapshot = composer.detached(), source = input.string, caret = input.selectedRange().location
        Self.padQueue.async { [weak self] in
            let view = PadView(snapshot, source: source, caret: caret)
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.padReady(view, request: request) } }
        }
    }

    func padReady(_ view: PadView, request: Int) {
        padRunning = false
        guard padWaiting else { return }
        if request == padRequest {
            refresh(syncInput: false, prepared: view)
            scrollOutputToInputCaret()
            return
        }
        // More was typed. The preview still moves along; the suggestions wait for the last edit.
        refreshing = true
        output.string = view.rendered.text
        output.mappedWords = view.rendered.words
        applyPadFonts()
        refreshing = false
        refreshLater()
    }

    /// Brings the preview and suggestions up to date now, before anything acts on them.
    func finishPad() {
        guard padWaiting else { return }
        refresh(syncInput: false)
        scrollOutputToInputCaret()
    }

    /// The engine rewrites the text when a mark takes the place of a chosen word's
    /// space; the editor then shows its text, with the caret the engine gives.
    func showRewrittenPadText(_ caret: Int?) {
        guard composer.state.source != input.string else { return }
        refreshing = true
        input.string = composer.state.source
        let at = caret ?? input.selectedRange().location
        input.setSelectedRange(NSRange(location: min(at, (input.string as NSString).length), length: 0))
        refreshing = false
    }

    /// Follow edits without moving the output selection or taking keyboard focus.
    /// Word mappings account for Roman and Nepali strings having different lengths;
    /// gaps between words retain their UTF-16 length (including emoji and newlines).
    func scrollOutputToInputCaret() {
        let caret = min(input.selectedRange().location, (input.string as NSString).length)
        var position = caret
        for word in output.mappedWords {
            if caret < word.source.range.location { break }
            if caret < NSMaxRange(word.source.range) {
                position = NSMaxRange(word.outputRange)
                break
            }
            position = NSMaxRange(word.outputRange) + caret - NSMaxRange(word.source.range)
        }
        if let layout = output.layoutManager, let container = output.textContainer {
            layout.ensureLayout(for: container)
        }
        output.scrollRangeToVisible(NSRange(location: min(position, (output.string as NSString).length), length: 0))
    }

    func textViewDidChangeSelection(_ notification: Notification) {
        guard !refreshing, input != nil, candidateRow != nil else { return }
        if notification.object as? NSTextView === input {
            selectedOutputSource = nil
            suppressCandidateSuggestions = false
            // AppKit moves the caret before it reports the edit; textDidChange follows.
            guard composer.state.source == input.string else { return }
            if padWaiting { refreshLater() } else { refreshCandidates() }
        } else if notification.object as? NSTextView === output, window.firstResponder === output {
            let selection = output.selectedRange()
            let mapped = output.mappedWords.first {
                selection.length == 0 ? NSLocationInRange(selection.location, $0.outputRange) : NSEqualRanges(selection, $0.outputRange)
            }
            if let mapped { adoptOutputWord(mapped, selectWord: false) }
            else {
                selectedOutputSource = nil
                suppressCandidateSuggestions = true
                refreshCandidates()
            }
        }
    }

    func selectOutputWord(_ mapped: RenderedWord) { adoptOutputWord(mapped, selectWord: true) }

    private func adoptOutputWord(_ mapped: RenderedWord, selectWord: Bool) {
        guard output.mappedWords.contains(mapped), !mapped.source.isLiteral,
              composer.engine.tokens(in: input.string).contains(mapped.source) else { return }
        refreshing = true
        input.setSelectedRange(NSRange(location: mapped.source.range.location, length: 0))
        if selectWord { output.setSelectedRange(mapped.outputRange) }
        selectedOutputSource = mapped.source
        suppressCandidateSuggestions = false
        refreshing = false
        refreshCandidates()
        window.makeFirstResponder(output)
    }

    /// `prepared` is what `padQueue` worked out for the text and caret as they are now.
    func refresh(syncInput: Bool, prepared: PadView? = nil, caret: Int? = nil) {
        padRequest &+= 1
        padWaiting = false
        refreshing = true
        if syncInput {
            let oldCaret = caret ?? input.selectedRange().location
            input.string = composer.state.source
            input.setSelectedRange(NSRange(location: min(oldCaret, (input.string as NSString).length), length: 0))
        }
        // The mode can change with undo too, so the default is worked out on every refresh.
        if composer.nepaliDigits != nepaliDigits { composer.setNepaliDigits(nepaliDigits) }
        if composer.purnabiramSpace != purnabiramSpace { composer.setPurnabiramSpace(purnabiramSpace) }
        settingsPurnabiram?.state = purnabiramSpace ? .on : .off
        for item in purnabiramMenuItems { item.state = purnabiramSpace ? .on : .off }
        settingsDigits?.state = nepaliDigits ? .on : .off
        settingsDigits?.isEnabled = composer.state.language != .english
        for item in digitsMenuItems { item.state = nepaliDigits ? .on : .off }
        let rendered = prepared?.rendered ?? composer.renderedText
        if modePersistence != nil {
            draftSave?.cancel()
            let snapshot = composer.state, store = experience
            let task = DispatchWorkItem { _ = store.saveDraft(snapshot) }
            draftSave = task
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: task)
        }
        if output.string != rendered.text { copyButton?.resetFeedback() }
        output.string = rendered.text
        output.mappedWords = rendered.words
        if let selected = selectedOutputSource,
           let mapped = rendered.words.first(where: { $0.source == selected }) {
            output.setSelectedRange(mapped.outputRange)
        } else { selectedOutputSource = nil }
        applyPadFonts()
        mode.selectedSegment = composer.state.language == .nepali ? 0 : 1
        if lastObservedMode != composer.state.language {
            if let defaults = modePersistence { storeStartupLanguage(composer.state.language, defaults: defaults) }
            lastObservedMode = composer.state.language
        }
        settingsMode?.selectedSegment = mode.selectedSegment
        let languageName = mode.selectedSegment == 0 ? "Nepali + EN" : "All Nepali"
        statusItem?.button?.toolTip = "NepType typing pad · " + languageName
        statusLanguageItem?.title = "Pad language: " + languageName + " (switch)"
        copyButton.isEnabled = !rendered.text.isEmpty
        shareButton?.isEnabled = !rendered.text.isEmpty
        refreshing = false
        refreshCandidates(prepared)
    }

    func refreshCandidates(_ prepared: PadView? = nil) {
        candidateGeneration &+= 1
        for view in candidateRow.arrangedSubviews { candidateRow.removeArrangedSubview(view); view.removeFromSuperview() }
        active = prepared.map(\.active) ?? composer.engine.activeToken(in: input.string, caret: input.selectedRange().location)
        choices = []
        guard !suppressCandidateSuggestions, composer.state.language != .english, let word = active,
              let found = prepared?.suggestions ?? PadSuggestions(composer, source: input.string, word: word) else {
            candidatePageWord = nil; candidatePage = 0; candidateFirstIndex = 0
            candidateTitles = []; candidatePageStarts = [0]
            candidatePageLabel.stringValue = ""
            candidatePrevious.isEnabled = false; candidateNext.isEnabled = false
            candidatePrevious.isHidden = true; candidateNext.isHidden = true
            candidatePageLabel.isHidden = true
            candidateTitle.stringValue = composer.state.language == .english ? "ORIGINAL MODE" : "WORD SUGGESTIONS"
            candidateRow.addArrangedSubview(label(composer.state.language == .english ? "Original text" : "Select a word for suggestions.", size: 13, color: muted))
            return
        }
        if candidatePageWord != word { candidatePageWord = word; candidatePage = 0; candidateFirstIndex = 0 }
        let context = found.context
        let uncertain = context?.uncertain == true && composer.state.overrides[word.range.location] == nil
        candidateTitle.stringValue = (uncertain ? "UNSURE — CHOOSE FOR “" : "SUGGESTIONS FOR “") + word.text.uppercased() + "”"
        candidateRow.setAccessibilityHelp(candidateTitle.stringValue)
        candidateRow.toolTip = candidateTitle.stringValue
        let all = found.all
        let alternatives = all.filter { $0 != word.text }
        let experimental = found.experimental, aksharantar = found.aksharantar, automaticAksharantar = found.automaticAksharantar
        func marker(_ choice: String, first: Bool) -> String {
            aksharantar.contains(choice) || (first && automaticAksharantar) ? " †" : (experimental.contains(choice) && choice != word.text ? " ·" : "")
        }
        // Fill the row as far as its width allows; page only the overflow.
        candidateTitles = alternatives.enumerated().map { "\($1)\(marker($1, first: $0 == 0))  ⌘9" }
        candidateOriginalTitle = "\(word.text)\(marker(word.text, first: alternatives.isEmpty))  ⌘9"
        candidatePageStarts = candidatePageLayout()
        let pageCount = candidatePageStarts.count
        candidateFirstIndex = min(candidateFirstIndex, max(0, alternatives.count - 1))
        candidatePage = candidatePageStarts.lastIndex { $0 <= candidateFirstIndex } ?? 0
        let start = candidatePageStarts[candidatePage]
        let end = candidatePage + 1 < pageCount ? candidatePageStarts[candidatePage + 1] : alternatives.count
        candidateFirstIndex = start
        choices = Array(alternatives[start..<end])
        choices.append(word.text) // original is accessible on every page
        candidatePageLabel.stringValue = pageCount > 1 ? "\(candidatePage + 1) of \(pageCount)" : ""
        candidatePageLabel.setAccessibilityValue(pageCount > 1 ? "Page \(candidatePage + 1) of \(pageCount)" : "One page")
        candidatePrevious.isEnabled = candidatePage > 0
        candidateNext.isEnabled = candidatePage + 1 < pageCount
        candidatePrevious.isHidden = pageCount == 1
        candidateNext.isHidden = pageCount == 1
        candidatePageLabel.isHidden = pageCount == 1
        let selected = composer.state.overrides[word.range.location] ?? context?.preferred ?? all.first
        let palette = appearance?.palette ?? AppTheme.palette(window?.effectiveAppearance ?? NSApp.effectiveAppearance)
        for (index, choice) in choices.enumerated() {
            let marker = marker(choice, first: start + index == 0)
            let item = CandidateChoiceButton(title: "\(choice)\(marker)  ⌘\(index + 1)", target: self, action: #selector(candidateAction(_:)))
            item.bezelStyle = .rounded; item.controlSize = .large
            item.isBordered = false
            item.wantsLayer = true
            item.layer?.cornerRadius = 6
            item.layer?.borderWidth = 1
            item.layer?.borderColor = (choice == selected ? palette.accent : palette.line).cgColor
            item.layer?.backgroundColor = (choice == selected ? palette.accent : palette.surface).cgColor
            item.heightAnchor.constraint(equalToConstant: 32).isActive = true
            item.cell?.lineBreakMode = .byTruncatingTail
            item.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            item.setAccessibilityIdentifier("candidate-\(index + 1)")
            item.candidateGeneration = candidateGeneration; item.candidateWord = word; item.candidateValue = choice
            item.font = NSFont.systemFont(ofSize: 14, weight: .regular)
            item.attributedTitle = NSAttributedString(string: item.title, attributes: [.font: item.font!, .foregroundColor: choice == selected ? palette.onAccent : palette.ink])
            item.tag = index
            item.contentTintColor = choice == selected ? palette.accent : palette.ink
            let source = marker == " †" ? " · Dictionary suggestion" : (marker == " ·" ? " · Typo suggestion" : "")
            item.toolTip = (choice == word.text ? "Keep original · Command \(index + 1)" : "Choose \(choice) · Command \(index + 1)") + source
            item.setAccessibilityLabel(choice == word.text ? "Keep original word \(choice)" : "Choose suggestion \(choice)")
            item.setAccessibilityValue(choice == selected ? "Selected" : "Not selected")
            item.setAccessibilityHelp((uncertain ? "Spelling uncertain. " : "") + "Command \(index + 1). The choice can be undone.")
            candidateRow.addArrangedSubview(item)
        }
    }

    /// Start index of each page of alternatives for the row's current width.
    /// Every page also shows the original word, so its width is reserved.
    func candidatePageLayout() -> [Int] {
        guard !candidateTitles.isEmpty else { return [0] }
        func width(_ title: String) -> CGFloat {
            candidateMeasure.title = title
            return ceil(candidateMeasure.intrinsicContentSize.width)
        }
        let widths = candidateTitles.map(width)
        let original = width(candidateOriginalTitle)
        var bar = candidateBar.bounds.width
        if bar < 100 { bar = (window.contentView?.bounds.width ?? 720) - 50 }
        let spacing: CGFloat = 6, perPage = Self.maxCandidatesPerPage - 1
        func fits(_ slice: ArraySlice<CGFloat>, in available: CGFloat) -> Bool {
            slice.reduce(original, +) + spacing * CGFloat(slice.count) <= available
        }
        if widths.count <= perPage, fits(widths[...], in: bar) { return [0] }
        // Room for the page label and the ‹ › buttons.
        let available = bar - (44 + 24 + 24 + spacing * 3)
        var starts: [Int] = [], start = 0
        while start < widths.count {
            starts.append(start)
            var end = start + 1
            while end < widths.count, end - start < perPage, fits(widths[start...end], in: available) { end += 1 }
            start = end
        }
        return starts
    }

    @objc func previousCandidates(_ sender: Any?) {
        finishPad()
        guard candidatePrevious.isEnabled, candidatePage > 0 else { return }
        candidateFirstIndex = candidatePageStarts[candidatePage - 1]; refreshCandidates()
    }
    @objc func nextCandidates(_ sender: Any?) {
        finishPad()
        guard candidateNext.isEnabled, candidatePage + 1 < candidatePageStarts.count else { return }
        candidateFirstIndex = candidatePageStarts[candidatePage + 1]; refreshCandidates()
    }

    @objc func candidateAction(_ sender: Any) {
        let index = (sender as? NSButton)?.tag ?? (sender as? NSMenuItem)?.tag ?? -1
        guard canChooseCandidate(at: index), let word = active else { return }
        if let button = sender as? CandidateChoiceButton {
            guard button.candidateGeneration == candidateGeneration, button.candidateWord == word,
                  button.candidateValue == choices[index] else { return }
        } else if sender is NSMenuItem {
            guard window.isKeyWindow, NSApp.modalWindow == nil,
                  window.firstResponder === input || window.firstResponder === output else { return }
        } else { return }
        chooseCandidate(at: index)
    }

    func canChooseCandidate(at index: Int) -> Bool {
        finishPad()
        guard !suppressCandidateSuggestions, composer.state.language != .english,
              !input.hasMarkedText(), !output.hasMarkedText(), let word = active,
              choices.indices.contains(index), composer.state.source == input.string,
              composer.engine.activeToken(in: input.string, caret: input.selectedRange().location) == word,
              NSMaxRange(input.selectedRange()) <= NSMaxRange(word.range) else { return false }
        return true
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        if item.action == #selector(nepaliDigitsChanged(_:)) { return composer.state.language != .english }
        if item.action == #selector(toggleOpenAtLogin(_:)) {
            item.state = openAtLoginShown ? .on : .off
            return true
        }
        guard item.action == #selector(candidateAction(_:)) else { return true }
        return window.isKeyWindow && NSApp.modalWindow == nil
            && (window.firstResponder === input || window.firstResponder === output)
            && canChooseCandidate(at: item.tag)
    }

    func chooseCandidate(at index: Int) {
        guard canChooseCandidate(at: index), let word = active else { return }
        let chosen = choices[index]
        let caret = composer.choose(chosen, for: word, caret: input.selectedRange().location)
        if modePersistence != nil {
            experience.remember(word.text, value: chosen, candidates: composer.engine.candidates(for: word.text), language: composer.state.language)
            composer.setPreferredSpellings(experience.spellings)
        }
        refresh(syncInput: true)
        if let caret { input.setSelectedRange(NSRange(location: min(caret, (input.string as NSString).length), length: 0)) }
        status.stringValue = "Chosen: \(chosen) · ⌘Z to undo"
        window.makeFirstResponder(selectedOutputSource == nil ? input : output)
    }

    @objc func keepOriginalWord(_ sender: Any?) {
        finishPad()
        guard !suppressCandidateSuggestions, let word = active, composer.state.language != .english else { return }
        let caret = composer.choose(word.text, for: word, caret: input.selectedRange().location)
        refresh(syncInput: true)
        if let caret { input.setSelectedRange(NSRange(location: min(caret, (input.string as NSString).length), length: 0)) }
        status.stringValue = "Original kept: \(word.text) · ⌘Z to undo"
        window.makeFirstResponder(input)
    }

    @objc func modeChanged(_ sender: Any?) {
        composer.setLanguage(mode.selectedSegment == 0 ? .nepali : .allNepali)
        refresh(syncInput: false)
        status.stringValue = composer.state.language == .allNepali ? "All Nepali" : "Nepali + EN"
        window.makeFirstResponder(input)
    }

    @objc func toggleLanguage(_ sender: Any?) {
        mode.selectedSegment = mode.selectedSegment == 0 ? 1 : 0
        modeChanged(sender)
    }

   @objc func undoAction(_ sender: Any?) {
        let selection = input.selectedRange()
        let selectedAll = selection.length > 0 && selection.length == (input.string as NSString).length
        let restoredCaret = composer.undo()
        let caret = restoredCaret ?? (selectedAll ? (composer.state.source as NSString).length : nil)
        refresh(syncInput: true, caret: caret)
        if caret != nil {
            input.scrollRangeToVisible(input.selectedRange())
            scrollOutputToInputCaret()
        }
        status.stringValue = "Undone · ⌘⇧Z to redo"
    }

    @objc func redoAction(_ sender: Any?) {
        composer.redo()
        refresh(syncInput: true)
        status.stringValue = "Redone"
    }

    @objc func clearAction(_ sender: Any?) {
        composer.clear(caret: input.selectedRange().location)
        refresh(syncInput: true)
        window.makeFirstResponder(input)
        status.stringValue = "Start typing · ⌘Z restores your text"
    }
    @objc func copyOutput(_ sender: Any?) {
        guard !composer.output.isEmpty else { return }
        NSPasteboard.general.clearContents()
        if NSPasteboard.general.setString(composer.output, forType: .string) {
            copyButton.showCopied(); status.stringValue = "Copied"
        } else { status.stringValue = "Copy failed" }
    }

    @objc func copyOriginal(_ sender: Any?) {
        guard !composer.state.source.isEmpty else { return }
        NSPasteboard.general.clearContents()
        if NSPasteboard.general.setString(composer.state.source, forType: .string) {
            status.stringValue = "Original copied"
        } else { status.stringValue = "Copy failed" }
    }

    /// The word whose suggestions are shown, as the form should receive it.
    func wordToReport() -> WordReport {
        finishPad()
        guard let active, let shown = output.mappedWords.first(where: { $0.source == active }) else { return WordReport() }
        return WordReport(typed: active.text, gave: (output.string as NSString).substring(with: shown.outputRange), choices: choices,
                          sentence: WordReport.sentence(in: output.string, around: shown.outputRange))
    }
    @objc func reportWrongWord(_ sender: Any?) { wordToReport().open(language: composer.state.language) }

    @objc func exampleAction(_ sender: NSButton) {
        let examples = ["namaste, tapai sanchai hunuhuncha?", "ma office janchu", "bholi meeting pachi bhetau"]
        composer.setSource(examples[sender.tag])
        composer.setLanguage(.nepali)
        refresh(syncInput: true)
        input.setSelectedRange(NSRange(location: (input.string as NSString).length, length: 0))
        window.makeFirstResponder(input)
        status.stringValue = "Example loaded · Type your own words to keep going"
    }

    @objc func aboutAction(_ sender: Any?) {
        let alert = NSAlert()
        alert.window.appearance = appearance.windowAppearance
        alert.messageText = "NepType"
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "development"
        var voice = false
        #if NEPTYPE_VOICE
        voice = voiceCanRun
        #endif
        alert.informativeText = Self.aboutText(version: version, voice: voice)
        alert.runModal()
    }
    static func aboutText(version: String, voice: Bool) -> String {
        "A Nepali typing pad and keyboard for the Mac. Version \(version)\n\n"
            + (voice ? "Typing and voice typing (Beta) work on this Mac. NepType never sends what you type or say." : "Typing works on this Mac. NepType never sends what you type.")
            + " If you report a wrong word, you see the report and send it yourself. The app uses the internet only to check for and download updates. No accounts, analytics or global keyboard monitoring.\n\nKeyboard setup adds NepType to the input menu, so you can type in other apps."
    }

    func smokeTest(destination: String) {
        var checks: [String: Bool] = [:]
        func check(_ name: String, _ value: Bool) { checks[name] = value }
        let light = ThemePalette.light, dark = ThemePalette.dark
        print("Light contrast ratios:", contrastRatio(light.muted, light.surface), contrastRatio(light.ink, light.background), contrastRatio(light.accent, light.surface))
        print("Dark contrast ratios:", contrastRatio(dark.muted, dark.surface), contrastRatio(dark.ink, dark.background), contrastRatio(dark.accent, dark.surface))
        check("light_muted_text_contrast_editor", contrastRatio(light.muted, light.surface) >= 4.5)
        check("light_muted_text_contrast_main", contrastRatio(light.muted, light.background) >= 4.5)
        check("light_accent_text_contrast_editor", contrastRatio(light.accent, light.surface) >= 4.5)
        check("light_selected_candidate_contrast", contrastRatio(light.onAccent, light.accent) >= 4.5)
        check("dark_muted_text_contrast_editor", contrastRatio(dark.muted, dark.surface) >= 4.5)
        check("dark_muted_text_contrast_main", contrastRatio(dark.muted, dark.background) >= 4.5)
        check("dark_accent_text_contrast_editor", contrastRatio(dark.accent, dark.surface) >= 4.5)
        check("dark_selected_candidate_contrast", contrastRatio(dark.onAccent, dark.accent) >= 4.5)
        func contrastPairs(_ palette: ThemePalette) -> Bool {
            contrastRatio(palette.ink, palette.background) >= 4.5 && contrastRatio(palette.ink, palette.surface) >= 4.5
                && contrastRatio(palette.muted, palette.background) >= 4.5 && contrastRatio(palette.muted, palette.surface) >= 4.5
                && contrastRatio(palette.faint, palette.background) >= 4.5 && contrastRatio(palette.faint, palette.surface) >= 4.5
                && contrastRatio(palette.link, palette.background) >= 4.5 && contrastRatio(palette.link, palette.surface) >= 4.5
                && contrastRatio(palette.onAccent, palette.accent) >= 4.5
                && contrastRatio(palette.success, palette.background) >= 4.5 && contrastRatio(palette.success, palette.surface) >= 4.5
                && contrastRatio(palette.warning, palette.background) >= 4.5 && contrastRatio(palette.warning, palette.surface) >= 4.5
        }
        func nonTextPairs(_ palette: ThemePalette, requireCrimson: Bool) -> Bool {
            let crimson = contrastRatio(palette.emblem, palette.crimson) >= 3
            return crimson && contrastRatio(palette.ring, palette.background) >= 3 && contrastRatio(palette.ring, palette.surface) >= 3
                && contrastRatio(palette.brandBlue, palette.background) >= 3 && contrastRatio(palette.brandBlue, palette.surface) >= 3
                && contrastRatio(palette.accent, palette.surface) >= 3
                && (!requireCrimson || contrastRatio(palette.crimson, palette.background) >= 3)
        }
        check("appearance_light_contrast_pairs", contrastPairs(light) && nonTextPairs(light, requireCrimson: true))
        check("appearance_dark_contrast_pairs", contrastPairs(dark) && nonTextPairs(dark, requireCrimson: false))
        let aqua = NSAppearance(named: .aqua)!, darkAqua = NSAppearance(named: .darkAqua)!
        check("appearance_dynamic_colors_follow_traits",
              AppTheme.background.resolved(for: aqua).isSameRGB(light.background) && AppTheme.background.resolved(for: darkAqua).isSameRGB(dark.background)
              && AppTheme.ink.resolved(for: aqua).isSameRGB(light.ink) && AppTheme.ink.resolved(for: darkAqua).isSameRGB(dark.ink))
        check("appearance_dim_night_colours", dark.crimson.isSameRGB(NSColor(hex: 0x7A1129)) && dark.emblem.isSameRGB(NSColor(hex: 0xF3E4E7)))
        check("larger_default_window", window.contentView!.bounds.width == 720 && window.contentView!.bounds.height == 540)
        check("night_shift_appearance", window.appearance?.name == .darkAqua && appearance.preference == .dark && appearance.resolvedDark)
        appearanceChecks(check: check)
        input.string = "ma office janchu"
        input.setSelectedRange(NSRange(location: (input.string as NSString).length, length: 0))
        textDidChange(Notification(name: NSText.didChangeNotification, object: input))
        check("typing_updates_preview", output.string == "म office जान्छु")
        let report = wordToReport(), reportLink = report.link(language: .nepali, version: "1.2").absoluteString
        check("report_has_word_at_caret", report.typed == "janchu" && report.gave == "जान्छु" && report.choices.count > 1 && report.sentence == "म office जान्छु")
        check("report_word_stays_behind_hash", reportLink.hasPrefix("https://neptype.com/report/#platform=mac&mode=mixed&version=1.2&typed=janchu&gave=%E0") && reportLink.filter { $0 == "#" }.count == 1)
        check("report_in_menu_bar", statusItem?.menu?.items.contains { $0.action == #selector(reportWrongWord(_:)) && $0.target === self } == true)
        let twoSentences = "पहिलो कुरा। हामी झर्न हेर्न जाने। गोप्य कुरा"
        check("report_offers_only_its_sentence", WordReport.sentence(in: twoSentences, around: (twoSentences as NSString).range(of: "झर्न")) == "हामी झर्न हेर्न जाने")
        shortcutSmokeChecks(check: check)
        check("copy_enabled_for_output", copyButton.isEnabled)
        check("guide_available", NSApp.mainMenu?.items.first?.submenu?.items.contains { $0.action == #selector(guideAction(_:)) } == true)
        // All Nepali writes an English word with the engine's first Nepali spelling.
        let officeInNepali = composer.engine.candidates(for: "office").first { $0.unicodeScalars.contains { $0.value >= 0x900 && $0.value <= 0x97F } } ?? ""
        toggleLanguage(nil)
        check("english_switch", output.string == "म \(officeInNepali) जान्छु")
        settingsAction(nil)
        check("settings_reflect_language", settingsMode?.selectedSegment == 1)
        check("settings_popover_controls", settingsMode?.window === window && modeInfo?.window === window && modeInfoPopover?.isShown == true && settingsTextSize?.window != nil && settingsTextSize?.window === settingsReset?.window)
        check("menu_bar_stays_after_window_close", !applicationShouldTerminateAfterLastWindowClosed(NSApp))
        window.contentView?.layoutSubtreeIfNeeded()
        if let reset = settingsReset, let content = modeInfoPopover?.contentViewController?.view {
            check("reset_pad_control_visible", content.bounds.contains(reset.convert(reset.bounds, to: content)))
        } else { check("reset_pad_control_visible", false) }
        check("mode_info_accessible", modeInfo?.toolTip?.contains("All Nepali") == true && modeInfo?.accessibilityLabel() == "Typing settings and help")
        settingsMode?.selectedSegment = 0
        if let settingsMode { settingsLanguageChanged(settingsMode) }
        check("settings_change_language", output.string == "म office जान्छु" && mode.selectedSegment == 0)
        settingsTextSize?.doubleValue = 26
        if let settingsTextSize { textSizeChanged(settingsTextSize) }
        check("settings_text_size", input.font?.pointSize == 26 && output.font?.pointSize == 32)
        let testSuiteName = "local.neptype.pad-test.\(UUID().uuidString)"
        if let testDefaults = UserDefaults(suiteName: testSuiteName) {
            // Nepali digits (१२३): the mode decides until the person picks it there, then that mode's choice holds.
            let digitsText = input.string
            func typeDigits(_ text: String) {
                input.string = text
                input.setSelectedRange(NSRange(location: (text as NSString).length, length: 0))
                textDidChange(Notification(name: NSText.didChangeNotification, object: input))
            }
            func setMode(_ segment: Int) { mode.selectedSegment = segment; modeChanged(nil) }
            digitsPreferences = MacNepaliDigits(testDefaults); savedNepaliDigits = [:]
            setMode(0); typeDigits("3 baje")
            check("digits_default_off_mixed", output.string == "3 बजे" && settingsDigits?.state == .off && digitsMenuItems.allSatisfy { $0.state == .off })
            check("digits_offered_in_mixed", settingsDigits?.isEnabled == true && digitsMenuItems.allSatisfy { validateMenuItem($0) })
            setMode(1)
            check("digits_default_on_all_nepali", output.string == "३ बजे" && settingsDigits?.state == .on && settingsDigits?.isEnabled == true
                  && digitsMenuItems.allSatisfy { validateMenuItem($0) } && preferredNepaliDigits(testDefaults).isEmpty)
            typeDigits("5kg 4G covid19 ram123@gmail.com `12` 3.5 10:30 2083/08/29 50%")
            check("digits_keep_words_as_typed", output.string.hasPrefix("5kg 4G covid19 ram123@gmail.com `12` ") && output.string.hasSuffix(" ३.५ १०:३० २०८३/०८/२९ ५०%") && input.string.hasSuffix("2083/08/29 50%"))
            setMode(0)
            check("digits_mode_change_saves_nothing", output.string.hasSuffix(" 3.5 10:30 2083/08/29 50%") && preferredNepaliDigits(testDefaults).isEmpty)
            setMode(1)
            typeDigits("aaja 3 baje meeting cha. 2083/08/29 ma bhetau")
            settingsAction(nil)
            window.contentView?.layoutSubtreeIfNeeded()
            func captureDigits(_ view: NSView?, _ name: String) {
                guard let view, let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
                view.layoutSubtreeIfNeeded()
                view.cacheDisplay(in: view.bounds, to: rep)
                try? FileManager.default.createDirectory(atPath: destination, withIntermediateDirectories: true)
                try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: destination).appendingPathComponent(name))
            }
            // Isolated fixtures for visual review; no user text.
            captureDigits(window.contentView, "nepali-digits-all-nepali.png")
            captureDigits(modeInfoPopover?.contentViewController?.view, "nepali-digits-settings.png")
            check("digits_setting_in_popover", settingsDigits?.title == "Nepali digits (१२३)" && settingsDigits?.window != nil && settingsDigits?.window === settingsTextSize?.window)
            modeInfoPopover?.performClose(nil)
            typeDigits("3 baje")
            settingsDigits?.state = .off
            if let settingsDigits { nepaliDigitsChanged(settingsDigits) }
            check("digits_toggle_saved", output.string == "3 बजे" && preferredNepaliDigits(testDefaults) == [.allNepali: false] && savedNepaliDigits == [.allNepali: false])
            setMode(0)
            let offInMixed = output.string == "3 बजे"
            setMode(1)
            check("digits_off_held_across_modes", offInMixed && output.string == "3 बजे" && settingsDigits?.state == .off)
            nepaliDigitsChanged(digitsMenuItems.first)
            check("digits_menu_toggle_saved", output.string == "३ बजे" && preferredNepaliDigits(testDefaults) == [.allNepali: true] && digitsMenuItems.count == 2 && digitsMenuItems.allSatisfy { $0.state == .on })
            setMode(0)
            check("digits_all_nepali_choice_leaves_mixed_off", output.string == "3 बजे" && settingsDigits?.state == .off)
            nepaliDigitsChanged(digitsMenuItems.first)
            check("digits_on_in_mixed", output.string == "३ बजे" && input.string == "3 baje" && settingsDigits?.state == .on
                  && preferredNepaliDigits(testDefaults) == [.nepali: true, .allNepali: true])
            typeDigits("office 9 baje 5kg")
            check("digits_mixed_keeps_english", output.string == "office ९ बजे 5kg")
            settingsAction(nil)
            window.contentView?.layoutSubtreeIfNeeded()
            captureDigits(window.contentView, "nepali-digits-nepali-en.png")
            captureDigits(modeInfoPopover?.contentViewController?.view, "nepali-digits-settings-nepali-en.png")
            modeInfoPopover?.performClose(nil)
            typeDigits("3 baje")
            // A choice made in the input method's menu applies when the pad is opened again.
            MacNepaliDigits(testDefaults)[.nepali] = false
            applicationDidBecomeActive(Notification(name: NSApplication.didBecomeActiveNotification))
            check("digits_mixed_choice_from_input_method", output.string == "3 बजे" && settingsDigits?.state == .off)
            setMode(1)
            check("digits_on_held_in_all_nepali", output.string == "३ बजे" && settingsDigits?.state == .on)
            typeDigits("5kg")
            check("digits_5kg_unchanged", output.string == "5kg")
            check("digits_copy_output", composer.output == "5kg")
            typeDigits("3")
            check("digits_copy_output_nepali", composer.output == "३" && composer.state.source == "3")
            savedNepaliDigits = [:]; digitsPreferences = nil

            // Space before ।: off until it is picked, one saved value with the input method.
            let shared = MacPurnabiramSpace(testDefaults)
            purnabiramPreferences = shared
            setMode(0); typeDigits("ma ghar janchu.")
            check("purnabiram_space_default_off", output.string == "म घर जान्छु।" && settingsPurnabiram?.state == .off && purnabiramMenuItems.count == 2 && purnabiramMenuItems.allSatisfy { $0.state == .off && validateMenuItem($0) })
            purnabiramSpaceChanged(purnabiramMenuItems.first)
            check("purnabiram_space_menu_saved", output.string == "म घर जान्छु\u{a0}।" && composer.output == output.string && shared.isOn && settingsPurnabiram?.state == .on && purnabiramMenuItems.allSatisfy { $0.state == .on })
            setMode(1)
            check("purnabiram_space_in_all_nepali", output.string == "म घर जान्छु\u{a0}।" && settingsPurnabiram?.isEnabled == true)
            check("purnabiram_space_leaves_roman", input.string == "ma ghar janchu." && composer.state.source == "ma ghar janchu.")
            settingsAction(nil)
            check("purnabiram_space_setting_in_popover", settingsPurnabiram?.title == "Space before ।" && settingsPurnabiram?.window != nil && settingsPurnabiram?.window === settingsDigits?.window)
            captureDigits(window.contentView, "purnabiram-space.png")
            captureDigits(modeInfoPopover?.contentViewController?.view, "purnabiram-space-settings.png")
            modeInfoPopover?.performClose(nil)
            settingsPurnabiram?.state = .off
            if let settingsPurnabiram { purnabiramSpaceChanged(settingsPurnabiram) }
            check("purnabiram_space_checkbox_saved", output.string == "म घर जान्छु।" && !shared.isOn)
            // The input method's menu writes the same value; the pad reads it when it becomes active.
            shared.isOn = true
            applicationDidBecomeActive(Notification(name: NSApplication.didBecomeActiveNotification))
            check("purnabiram_space_picked_up", output.string == "म घर जान्छु\u{a0}।" && purnabiramSpace)
            shared.isOn = false; purnabiramSpace = false; purnabiramPreferences = nil
            setMode(0); typeDigits(digitsText)
            testDefaults.set(27.0, forKey: "neptypePadTextSize")
            check("settings_saved_size", preferredPadTextSize(testDefaults) == 27)
            testDefaults.set(99.0, forKey: "neptypePadTextSize")
            check("settings_invalid_size_fallback", preferredPadTextSize(testDefaults) == 18)
            check("startup_language_defaults_nepali", preferredStartupLanguage(testDefaults) == .nepali)
            testDefaults.set("english", forKey: "neptypePadStartupLanguage")
            check("legacy_original_mode_defaults_to_mixed", preferredStartupLanguage(testDefaults) == .nepali)
            storeStartupLanguage(.allNepali, defaults: testDefaults)
            check("startup_language_saved", preferredStartupLanguage(testDefaults) == .allNepali)
            testDefaults.set("invalid", forKey: "neptypePadStartupLanguage")
            check("startup_language_invalid_fallback", preferredStartupLanguage(testDefaults) == .nepali)
            modePersistence = testDefaults
            toggleLanguage(nil)
            check("mode_change_persists", preferredStartupLanguage(testDefaults) == .allNepali)
            undoAction(nil)
            check("undo_mode_persists", preferredStartupLanguage(testDefaults) == .nepali)
            redoAction(nil)
            check("redo_mode_persists", preferredStartupLanguage(testDefaults) == .allNepali)
            toggleLanguage(nil)
            check("mode_toggle_back_persists", preferredStartupLanguage(testDefaults) == .nepali)
            modePersistence = nil
            storeStartupLanguage(.allNepali, defaults: testDefaults)
            testDefaults.set(true, forKey: "neptypePadGuideSeen")
            testDefaults.set("keep", forKey: "unrelatedPreference")
            testDefaults.set("light", forKey: AppearanceStore.key)
            resetPadPreferences(testDefaults)
            check("reset_pad_owned_preferences", testDefaults.object(forKey: "neptypePadTextSize") == nil && preferredStartupLanguage(testDefaults) == .allNepali && testDefaults.object(forKey: "neptypePadGuideSeen") == nil && testDefaults.string(forKey: "unrelatedPreference") == "keep" && testDefaults.string(forKey: AppearanceStore.key) == "light")
            testDefaults.removePersistentDomain(forName: testSuiteName)
        } else {
            check("settings_saved_size", false)
            check("settings_invalid_size_fallback", false)
            check("startup_language_defaults_nepali", false)
            check("legacy_original_mode_defaults_to_mixed", false)
            check("startup_language_saved", false)
            check("startup_language_invalid_fallback", false)
            check("reset_pad_owned_preferences", false)
            check("mode_change_persists", false)
            check("undo_mode_persists", false)
            check("redo_mode_persists", false)
            check("mode_toggle_back_persists", false)
        }
        settingsTextSize?.doubleValue = 18
        if let settingsTextSize { textSizeChanged(settingsTextSize) }
        modeInfoPopover?.performClose(nil)
        check("menu_displays_language", statusLanguageItem?.title.contains("Nepali") == true)
        toggleLanguageFromMenu(nil)
        check("menu_changes_language", output.string == "म \(officeInNepali) जान्छु" && settingsMode?.selectedSegment == 1)
        toggleLanguageFromMenu(nil)
        settingsMode?.selectedSegment = 1
        if let settingsMode { settingsLanguageChanged(settingsMode) }
        showPad(nil)
        undoAction(nil)
        check("undo_language_switch", output.string == "म office जान्छु")
        redoAction(nil)
        check("redo_language_switch", output.string == "म \(officeInNepali) जान्छु")
        toggleLanguage(nil)
        input.string = "👋 ma pani"
        input.setSelectedRange(NSRange(location: (input.string as NSString).length, length: 0))
        textDidChange(Notification(name: NSText.didChangeNotification, object: input))
        if let second = candidateRow.arrangedSubviews.dropFirst().first as? NSButton { second.performClick(nil) }
        check("candidate_button", output.string == "👋 म पानी " && input.string == "👋 ma pani " && input.selectedRange().location == 11)
        undoAction(nil)
        check("undo_candidate", output.string == "👋 म पनि" && input.string == "👋 ma pani")
        redoAction(nil)
        check("redo_candidate", output.string == "👋 म पानी " && input.string == "👋 ma pani ")
        if let selectedButton = candidateRow.arrangedSubviews.first(where: { ($0 as? NSButton)?.accessibilityValue() as? String == "Selected" }) as? NSButton {
            check("candidate_accessibility_state", selectedButton.accessibilityLabel()?.contains("पानी") == true)
        } else { check("candidate_accessibility_state", false) }
        keepOriginalWord(nil)
        // The kept word reuses the space the pick wrote instead of doubling it.
        check("keep_original_word", output.string == "👋 म pani " && input.string == "👋 ma pani ")
        undoAction(nil)
        check("undo_keep_original_word", output.string == "👋 म पानी ")
        // Save and restore the clipboard while verifying our own copy action.
        let saved = NSPasteboard.general.pasteboardItems?.map { item in item.types.compactMap { type in item.data(forType: type).map { (type, $0) } } } ?? []
        if let hover = NSEvent.enterExitEvent(with: .mouseEntered, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber, context: nil, eventNumber: 0, trackingNumber: 0, userData: nil) {
            copyButton.mouseEntered(with: hover)
            check("copy_hover_feedback", (copyButton.layer?.backgroundColor?.alpha ?? 0) > 0 && NSCursor.current == NSCursor.pointingHand)
            copyButton.mouseExited(with: hover)
            check("copy_hover_clears", (copyButton.layer?.backgroundColor?.alpha ?? 0) == 0)
        } else { check("copy_hover_feedback", false); check("copy_hover_clears", false) }
        copyOriginal(nil)
        check("copy_input", NSPasteboard.general.string(forType: .string) == "👋 ma pani ")
        check("copy_input_feedback", status.stringValue == "Original copied")
        copyButton.performClick(nil)
        check("copy_output", NSPasteboard.general.string(forType: .string) == "👋 म पानी ")
        check("copy_output_feedback", copyButton.feedbackLabel?.isHidden == false && copyButton.accessibilityValue() as? String == "Copied")
        let beforeClear = NSRange(location: 6, length: 0)
        input.setSelectedRange(beforeClear)
        clearAction(nil)
        check("clear", output.string.isEmpty && input.string.isEmpty)
        check("copy_disabled_after_clear", !copyButton.isEnabled)
        // Copying empty text must preserve the existing clipboard.
        copyOutput(nil)
        check("empty_copy_output_preserves_clipboard", NSPasteboard.general.string(forType: .string) == "👋 म पानी ")
        copyOriginal(nil)
        check("empty_copy_original_preserves_clipboard", NSPasteboard.general.string(forType: .string) == "👋 म पानी ")
        NSPasteboard.general.clearContents()
        let restored = saved.map { pairs in let item = NSPasteboardItem(); for (type, data) in pairs { item.setData(data, forType: type) }; return item }
        NSPasteboard.general.writeObjects(restored)
        undoAction(nil)
        check("undo_clear", output.string == "👋 म पानी " && input.string == "👋 ma pani ")
        check("undo_clear_restores_caret", input.selectedRange() == beforeClear)
        check("copy_reenabled_after_undo", copyButton.isEnabled)
        input.selectAll(nil)
        input.deleteBackward(nil)
        check("select_all_delete", input.string.isEmpty)
        undoAction(nil)
        check("undo_delete_restores_text", input.string == "👋 ma pani ")
        check("undo_delete_restores_caret", input.selectedRange() == NSRange(location: 11, length: 0))
        let priorText = input.string
        input.insertText("more", replacementRange: input.selectedRange())
        check("append_more", input.string == priorText + "more")
        input.selectAll(nil)
        check("all_selected", input.selectedRange().length == (input.string as NSString).length)
        undoAction(nil)
        check("undo_selected_text", input.string == priorText)
        check("undo_selected_end", input.selectedRange() == NSRange(location: (priorText as NSString).length, length: 0))
        input.insertText("!", replacementRange: input.selectedRange())
        check("append_after_undo", input.string == priorText + "!")
        input.string = "ma pani"
        input.setSelectedRange(NSRange(location: (input.string as NSString).length, length: 0))
        textDidChange(Notification(name: NSText.didChangeNotification, object: input))
        if let corrected = candidateRow.arrangedSubviews.compactMap({ $0 as? CandidateChoiceButton }).first(where: { $0.candidateValue == "पानी" }) {
            corrected.performClick(nil)
            input.string = "ma pani "
            input.setSelectedRange(NSRange(location: (input.string as NSString).length, length: 0))
            textDidChange(Notification(name: NSText.didChangeNotification, object: input))
            check("selected_word_survives_space", output.string == "म पानी ")
            input.string = "ma pani cha."
            input.setSelectedRange(NSRange(location: (input.string as NSString).length, length: 0))
            textDidChange(Notification(name: NSText.didChangeNotification, object: input))
            check("selected_word_survives_continued_typing", output.string == "म पानी छ।")
            input.string = "aaja ma pani cha."
            input.setSelectedRange(NSRange(location: 0, length: 0))
            textDidChange(Notification(name: NSText.didChangeNotification, object: input))
            check("selected_word_survives_earlier_edit", output.string == "आज म पानी छ।")
        } else {
            check("selected_word_survives_space", false)
            check("selected_word_survives_continued_typing", false)
            check("selected_word_survives_earlier_edit", false)
        }
        input.string = "dudh"
        input.setSelectedRange(NSRange(location: 4, length: 0))
        textDidChange(Notification(name: NSText.didChangeNotification, object: input))
        let originalPreview = output.string
        // Any generated spelling on show will do; which ones appear depends on the dictionary.
        let generated = candidateRow.arrangedSubviews.firstIndex { ($0 as? NSButton)?.title.contains("·") == true }
        if let index = generated, index < choices.count, let button = candidateRow.arrangedSubviews[index] as? NSButton {
            let spelling = choices[index]
            check("generated_candidate_marked", button.title.contains("·"))
            button.performClick(nil)
            check("generated_candidate_selection", output.string == spelling + " ")
            undoAction(nil)
            check("generated_candidate_undo", output.string == originalPreview)
        } else {
            check("generated_candidate_marked", false)
            check("generated_candidate_selection", false)
            check("generated_candidate_undo", false)
        }
        input.string = "bhaisakeko"
        input.setSelectedRange(NSRange(location: 10, length: 0))
        textDidChange(Notification(name: NSText.didChangeNotification, object: input))
        check("intentional_dictionary_default", output.string == "भइसकेको")
        let oldPreview = output.string
        if let index = choices.firstIndex(of: "भइसकेको"), let button = candidateRow.arrangedSubviews[index] as? NSButton {
            check("aksharantar_candidate_marked", button.title.contains("†"))
            button.performClick(nil)
            check("aksharantar_candidate_selection", output.string == "भइसकेको ")
            undoAction(nil)
            check("aksharantar_candidate_undo", output.string == oldPreview)
        } else {
            check("aksharantar_candidate_marked", false)
            check("aksharantar_candidate_selection", false)
            check("aksharantar_candidate_undo", false)
        }
        input.string = "paani"
        input.setSelectedRange(NSRange(location: 5, length: 0))
        textDidChange(Notification(name: NSText.didChangeNotification, object: input))
        let stale = candidateRow.arrangedSubviews.first as? CandidateChoiceButton
        let firstPage = choices
        let beforeStale = output.string
        if candidateNext.isEnabled, let stale {
            nextCandidates(nil)
            check("candidate_page_advances", candidatePage == 1 && choices != firstPage)
            check("candidate_original_on_later_page", choices.last == "paani")
            candidateAction(stale)
            check("stale_candidate_action_ignored", output.string == beforeStale)
            previousCandidates(nil)
            check("candidate_page_returns", candidatePage == 0 && choices == firstPage)
        } else {
            check("candidate_page_advances", false)
            check("candidate_original_on_later_page", false)
            check("stale_candidate_action_ignored", false)
            check("candidate_page_returns", false)
        }
        let beforeLongCandidateFrame = window.frame
        window.setContentSize(NSSize(width: 520, height: 398))
        input.string = String(repeating: "a", count: 90)
        input.setSelectedRange(NSRange(location: 90, length: 0))
        textDidChange(Notification(name: NSText.didChangeNotification, object: input))
        window.contentView?.layoutSubtreeIfNeeded()
        if let content = window.contentView, let source = input.enclosingScrollView, let result = output.enclosingScrollView {
            let sourceFrame = source.convert(source.bounds, to: content)
            let rowFrame = candidateRow.convert(candidateRow.bounds, to: content)
            let resultFrame = result.convert(result.bounds, to: content)
            check("compact_stacked_editors_fit", content.bounds.contains(sourceFrame) && content.bounds.contains(resultFrame) && content.bounds.contains(rowFrame) && sourceFrame.minY > rowFrame.maxY && rowFrame.minY > resultFrame.maxY)
        } else { check("compact_stacked_editors_fit", false) }
        let longButtons = candidateRow.arrangedSubviews.compactMap { $0 as? CandidateChoiceButton }
        check("long_candidates_fit_row", !longButtons.isEmpty && longButtons.allSatisfy { button in
            let frame = button.convert(button.bounds, to: candidateRow)
            // AppKit's rounded button frame includes a ~6-point shadow outside
            // its alignment rectangle; allow that visual margin at each edge.
            return frame.minX >= -8 && frame.maxX <= candidateRow.bounds.width + 8
        })
        check("long_original_accessible", longButtons.contains { $0.candidateValue == input.string && $0.accessibilityLabel()?.contains(input.string) == true })
        window.setFrame(beforeLongCandidateFrame, display: true)
        input.string = "👋 ma pani, ma office."
        input.setSelectedRange(NSRange(location: 0, length: 0))
        textDidChange(Notification(name: NSText.didChangeNotification, object: input))
        let mappedWords = output.mappedWords
        if mappedWords.count == 4, let layout = output.layoutManager, let container = output.textContainer {
            let target = mappedWords[2]
            layout.ensureLayout(for: container)
            let glyphs = layout.glyphRange(forCharacterRange: target.outputRange, actualCharacterRange: nil)
            var rect = NSRect.zero
            layout.enumerateEnclosingRects(forGlyphRange: glyphs, withinSelectedGlyphRange: NSRange(location: NSNotFound, length: 0), in: container) { r, _ in rect = r }
            let point = NSPoint(x: rect.midX + output.textContainerOrigin.x, y: rect.midY + output.textContainerOrigin.y)
            check("output_word_hit_maps_repeated_word", output.word(at: point) == target)
            selectOutputWord(target)
            check("output_click_selects_exact_source", input.selectedRange().location == target.source.range.location && NSEqualRanges(output.selectedRange(), target.outputRange) && active == target.source)
            check("output_click_shows_suggestions", !choices.isEmpty && candidateTitle.stringValue.contains("MA"))
            let hoverGlyphs = layout.glyphRange(forCharacterRange: mappedWords[1].outputRange, actualCharacterRange: nil)
            var hoverRect = NSRect.zero
            layout.enumerateEnclosingRects(forGlyphRange: hoverGlyphs, withinSelectedGlyphRange: NSRange(location: NSNotFound, length: 0), in: container) { r, _ in hoverRect = r }
            let hoverPoint = NSPoint(x: hoverRect.midX + output.textContainerOrigin.x, y: hoverRect.midY + output.textContainerOrigin.y)
            if let event = NSEvent.mouseEvent(with: .mouseMoved, location: output.convert(hoverPoint, to: nil), modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 0, pressure: 0) {
                output.mouseMoved(with: event)
                check("output_hover_animation", output.hoverHighlightIsVisible)
            } else { check("output_hover_animation", false) }
            // Capture this isolated fixture for visual review; no user text.
            if let view = window.contentView {
                view.layoutSubtreeIfNeeded(); view.displayIfNeeded()
                try? FileManager.default.createDirectory(atPath: destination, withIntermediateDirectories: true)
                if let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
                    view.cacheDisplay(in: view.bounds, to: rep)
                    if let png = rep.representation(using: .png, properties: [:]) {
                        try? png.write(to: URL(fileURLWithPath: destination).appendingPathComponent("output-selected.png"))
                    }
                }
            }
            if let button = candidateRow.arrangedSubviews.compactMap({ $0 as? CandidateChoiceButton }).first(where: { $0.candidateValue == "मा" }) {
                candidateAction(button)
                let selected = output.selectedRange()
                check("output_choice_preserves_input_and_selects_result", input.string == "👋 ma pani, ma office." && (output.string as NSString).substring(with: selected) == "मा" && window.firstResponder === output)
                let oldButton = candidateRow.arrangedSubviews.first as? CandidateChoiceButton
                output.setSelectedRange(NSRange(location: 0, length: 5))
                textViewDidChangeSelection(Notification(name: NSTextView.didChangeSelectionNotification, object: output))
                let preservedSelection = output.selectedRange(), before = output.string
                if let oldButton { candidateAction(oldButton) }
                check("output_drag_selection_preserved", NSEqualRanges(output.selectedRange(), preservedSelection) && output.string == before && suppressCandidateSuggestions)
            } else {
                check("output_choice_preserves_input_and_selects_result", false)
                check("output_drag_selection_preserved", false)
            }
            let stale = target
            input.string = "changed"; input.setSelectedRange(NSRange(location: 0, length: 0))
            textDidChange(Notification(name: NSText.didChangeNotification, object: input))
            let before = output.string
            selectOutputWord(stale)
            check("stale_output_mapping_ignored", output.string == before && input.selectedRange().location == 0)
        } else {
            check("output_word_hit_maps_repeated_word", false); check("output_click_selects_exact_source", false)
            check("output_click_shows_suggestions", false); check("stale_output_mapping_ignored", false)
            check("output_hover_animation", false); check("output_choice_preserves_input_and_selects_result", false); check("output_drag_selection_preserved", false)
        }
        input.string = "the man is here"
        input.setSelectedRange(NSRange(location: 6, length: 0))
        textDidChange(Notification(name: NSText.didChangeNotification, object: input))
        check("context_english_man", output.string == "the man is here")
        input.string = "mero man ramro cha"
        input.setSelectedRange(NSRange(location: 6, length: 0))
        textDidChange(Notification(name: NSText.didChangeNotification, object: input))
        check("context_nepali_man", output.string == "मेरो मन राम्रो छ")
        input.string = "namaste! ma office janchu.\nbholi meeting pachi bhetau."
        input.setSelectedRange(NSRange(location: 7, length: 0))
        textDidChange(Notification(name: NSText.didChangeNotification, object: input))
        check("multiline_mixed_text", output.string == "नमस्ते! म office जान्छु।\nभोलि meeting पछि भेटौँ।")
        check("punctuation_input_unchanged", input.string == "namaste! ma office janchu.\nbholi meeting pachi bhetau.")
        let sentence = String(repeating: "namaste ma football khelna man parchha ", count: 20)
        input.string = sentence
        textDidChange(Notification(name: NSText.didChangeNotification, object: input))
        func inspectWrap(_ view: NSTextView) -> (Int, CGFloat, CGFloat) {
            guard let lm = view.layoutManager, let container = view.textContainer, let scroll = view.enclosingScrollView else { return (0, 0, 0) }
            lm.ensureLayout(for: container)
            var lines = 0
            lm.enumerateLineFragments(forGlyphRange: NSRange(location: 0, length: lm.numberOfGlyphs)) { _, _, _, _, _ in lines += 1 }
            return (lines, view.frame.width, scroll.contentView.bounds.width)
        }
        let originalFrame = window.frame
        window.setContentSize(NSSize(width: 520, height: 398))
        window.contentView?.layoutSubtreeIfNeeded()
        let narrowInput = inspectWrap(input), narrowOutput = inspectWrap(output)
        check("input_wrap_narrow", narrowInput.0 > 1 && abs(narrowInput.1 - narrowInput.2) < 2)
        check("output_wrap_narrow", narrowOutput.0 > 1 && abs(narrowOutput.1 - narrowOutput.2) < 2)
        window.setContentSize(NSSize(width: 940, height: 650))
        window.contentView?.layoutSubtreeIfNeeded()
        let wideInput = inspectWrap(input), wideOutput = inspectWrap(output)
        check("input_wrap_resize", wideInput.0 > 1 && wideInput.0 < narrowInput.0 && abs(wideInput.1 - wideInput.2) < 2)
        check("output_wrap_resize", wideOutput.0 > 1 && wideOutput.0 < narrowOutput.0 && abs(wideOutput.1 - wideOutput.2) < 2)
        print("Wrap metrics narrow input=\(narrowInput) output=\(narrowOutput); wide input=\(wideInput) output=\(wideOutput)")
        window.setFrame(originalFrame, display: true)
        window.contentView?.layoutSubtreeIfNeeded()
        window.makeFirstResponder(input)
        input.string = String(repeating: "👋 ma office janchu. ", count: 80)
        input.setSelectedRange(NSRange(location: (input.string as NSString).length, length: 0))
        textDidChange(Notification(name: NSText.didChangeNotification, object: input))
        func outputEndIsVisible() -> Bool {
            guard let layout = output.layoutManager, let container = output.textContainer,
                  let scroll = output.enclosingScrollView else { return false }
            layout.ensureLayout(for: container)
            let rect: NSRect
            if output.string.hasSuffix("\n") {
                rect = layout.extraLineFragmentRect
            } else {
                let glyph = layout.glyphIndexForCharacter(at: (output.string as NSString).length - 1)
                rect = layout.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
            }
            let point = NSPoint(x: rect.minX + output.textContainerOrigin.x,
                                y: rect.midY + output.textContainerOrigin.y)
            return scroll.documentVisibleRect.contains(point)
        }
        check("long_paragraph_output_follows_end", outputEndIsVisible() && output.visibleRect.minY > 0)
        output.scrollRangeToVisible(NSRange(location: 0, length: 0))
        input.insertText("namaste", replacementRange: input.selectedRange())
        check("typing_scrolls_output_back_to_end", outputEndIsVisible() && window.firstResponder === input)
        input.insertText("\n", replacementRange: input.selectedRange())
        check("trailing_newline_output_visible", outputEndIsVisible())
        if let view = window.contentView {
            view.layoutSubtreeIfNeeded(); view.displayIfNeeded()
            if let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
                view.cacheDisplay(in: view.bounds, to: rep)
                if let png = rep.representation(using: .png, properties: [:]) {
                    try? png.write(to: URL(fileURLWithPath: destination).appendingPathComponent("long-paragraph.png"))
                }
            }
        }
        input.setSelectedRange(NSRange(location: 0, length: 0))
        input.insertText("namaste ", replacementRange: input.selectedRange())
        check("editing_start_reveals_start_of_output", output.visibleRect.minY < 1 && window.firstResponder === input)
        input.string = "namaste! ma office janchu.\nbholi meeting pachi bhetau."
        textDidChange(Notification(name: NSText.didChangeNotification, object: input))
        // Simulate text changes through the same delegate and layout path used
        // by the editor. This excludes OS key event delivery and cold launch.
        func editTimings(words: Int) -> [String: Double] {
            var samples: [Double] = []
            let text = String(repeating: "ma office janchu ", count: words / 3)
            for i in 0..<30 {
                let start = DispatchTime.now().uptimeNanoseconds
                input.string = text + String(i)
                input.setSelectedRange(NSRange(location: (input.string as NSString).length, length: 0))
                textDidChange(Notification(name: NSText.didChangeNotification, object: input))
                window.contentView?.layoutSubtreeIfNeeded()
                window.contentView?.displayIfNeeded()
                samples.append(Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000)
            }
            samples.sort()
            return ["p50_ms": samples[15], "p95_ms": samples[28], "p99_ms": samples[29], "samples": Double(samples.count)]
        }
        var editPerformance = ["short_9_words": editTimings(words: 9), "long_99_words": editTimings(words: 99)]
        // As people type: the key does not wait for the preview, which follows on its own.
        func settle() { let end = Date().addingTimeInterval(5); while padWaiting || padRunning, Date() < end { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) } }
        padUpdatesAtOnce = false
        editPerformance["short_9_words_typing"] = editTimings(words: 9); settle()
        editPerformance["long_99_words_typing"] = editTimings(words: 99); settle()
        input.string = ""; textDidChange(Notification(name: NSText.didChangeNotification, object: input)); settle()
        for letter in "mero ghar kathmandu ma chha" { input.insertText(String(letter), replacementRange: input.selectedRange()) }
        check("fast_typing_does_not_wait", input.string == "mero ghar kathmandu ma chha" && padWaiting)
        settle()
        check("preview_follows_fast_typing", output.string == "मेरो घर काठमाडौं मा छ" && active?.text == "chha" && choices.last == "chha")
        input.insertText(" pani", replacementRange: input.selectedRange())
        let quickChoice = canChooseCandidate(at: 1) ? choices[1] : "none"
        chooseCandidate(at: 1)
        check("choice_right_after_typing_is_for_that_word", quickChoice == "पानी" && input.string == "mero ghar kathmandu ma chha pani " && output.string.hasSuffix(" पानी "))
        settle()
        check("late_preview_keeps_the_choice", output.string.hasSuffix(" पानी "))
        input.insertText("ghar", replacementRange: input.selectedRange()); undoAction(nil); settle()
        check("undo_right_after_typing", output.string == composer.output && input.string == composer.state.source)
        padUpdatesAtOnce = true
        input.string = "namaste! ma office janchu.\nbholi meeting pachi bhetau."
        textDidChange(Notification(name: NSText.didChangeNotification, object: input))
        status.stringValue = "Local & offline"
        if let lm = input.layoutManager, let tc = input.textContainer {
            lm.ensureLayout(for: tc)
            let start = lm.location(forGlyphAt: lm.glyphIndexForCharacter(at: 8)).x
            let end = lm.location(forGlyphAt: lm.glyphIndexForCharacter(at: 9)).x
            check("normal_space_width_after_emoji", end - start < padTextSize * 0.7)
        } else { check("normal_space_width_after_emoji", false) }
        if let lm = output.layoutManager, let tc = output.textContainer {
            lm.ensureLayout(for: tc)
            let index = (output.string as NSString).range(of: " ").location
            if index != NSNotFound && index + 1 < (output.string as NSString).length {
                let start = lm.location(forGlyphAt: lm.glyphIndexForCharacter(at: index)).x
                let end = lm.location(forGlyphAt: lm.glyphIndexForCharacter(at: index + 1)).x
                check("normal_output_space_width_after_emoji", end - start < (padTextSize + 6) * 0.7)
            } else { check("normal_output_space_width_after_emoji", false) }
        } else { check("normal_output_space_width_after_emoji", false) }
        let sampleWord = (input.string as NSString).range(of: "bhetau")
        input.setSelectedRange(NSRange(location: sampleWord.location + 2, length: 0))
        window.makeFirstResponder(input)
        refreshCandidates()
        copyButton.feedbackLabel?.isHidden = true
        window.contentView?.layoutSubtreeIfNeeded()
        do {
            try FileManager.default.createDirectory(atPath: destination, withIntermediateDirectories: true)
            let view = window.contentView!
            if let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
                view.cacheDisplay(in: view.bounds, to: rep)
                if let png = rep.representation(using: .png, properties: [:]) {
                    try png.write(to: URL(fileURLWithPath: destination).appendingPathComponent("prototype.png"))
                }
            }
            func capture(_ view: NSView, _ name: String) {
                view.layoutSubtreeIfNeeded()
                if CommandLine.arguments.contains("--capture-native-alerts"), let nativeWindow = view.window {
                    nativeWindow.displayIfNeeded()
                    RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.3))
                    let task = Process()
                    task.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
                    task.arguments = ["-x", "-l", String(nativeWindow.windowNumber), URL(fileURLWithPath: destination).appendingPathComponent(name).path]
                    try? task.run()
                    task.waitUntilExit()
                    return
                }
                if let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
                    view.cacheDisplay(in: view.bounds, to: rep)
                    if let png = rep.representation(using: .png, properties: [:]) {
                        try? png.write(to: URL(fileURLWithPath: destination).appendingPathComponent(name))
                    }
                }
            }
            // Switching appearance mid-typing keeps draft, output, caret, focus, choices and undo/redo.
            let savedMotion = AppearanceMotion.overrideForTesting
            AppearanceMotion.overrideForTesting = true
            let preservedSource = input.string, preservedOutput = output.string
            let preservedSelection = input.selectedRange(), preservedOutputSelection = output.selectedRange()
            let preservedChoices = choices, preservedActive = active?.text, preservedLanguage = composer.state.language
            let preservedFocus = window.firstResponder === input
            appearance.set(.dark, in: window, animated: false)
            window.makeFirstResponder(input)
            changeAppearance(.light, from: appearanceControl)
            changeAppearance(.dark, from: appearanceControl)
            check("appearance_switch_preserves_draft", input.string == preservedSource && output.string == preservedOutput)
            check("appearance_switch_preserves_selection_and_focus", input.selectedRange() == preservedSelection
                  && output.selectedRange() == preservedOutputSelection && active?.text == preservedActive
                  && choices == preservedChoices && composer.state.language == preservedLanguage && window.firstResponder === input && preservedFocus)
            if let candidate = candidateRow.arrangedSubviews.compactMap({ $0 as? CandidateChoiceButton }).first {
                let value = candidate.candidateValue
                window.makeFirstResponder(candidate)
                changeAppearance(.light, from: appearanceControl)
                changeAppearance(.dark, from: appearanceControl)
                let restored = window.firstResponder as? CandidateChoiceButton
                check("appearance_switch_preserves_candidate_focus", restored?.candidateValue == value)
                window.makeFirstResponder(input)
            } else {
                check("appearance_switch_preserves_candidate_focus", false)
            }
            let beforeUndo = input.string + "\u{1F}" + output.string
            undoAction(nil)
            let undone = beforeUndo != input.string + "\u{1F}" + output.string
            redoAction(nil)
            check("appearance_switch_preserves_undo_redo", undone && input.string == preservedSource && output.string == preservedOutput)
            // Reset to a clean sample card for the light/dark screenshots.
            input.string = preservedSource
            input.setSelectedRange(preservedSelection)
            textDidChange(Notification(name: NSText.didChangeNotification, object: input))
            refreshCandidates()
            window.makeFirstResponder(input)

            func setThemeForCapture(_ theme: AppearancePreference) {
                AppearanceMotion.overrideForTesting = true
                appearance.set(theme, in: window, animated: false)
                window.contentView?.layoutSubtreeIfNeeded()
                window.contentView?.displayIfNeeded()
            }
            let savedFrame = window.frame
            let defaultContent = window.contentView?.bounds.size ?? .zero
            for theme in [AppearancePreference.dark, .light] {
                setThemeForCapture(theme)
                let suffix = theme == .dark ? "dark" : "light"
                for (width, height, sizeName) in [(520.0, 398.0, "small"), (1280.0, 800.0, "large"), (1920.0, 1080.0, "wide")] {
                    window.setContentSize(NSSize(width: width, height: height))
                    window.contentView?.layoutSubtreeIfNeeded()
                    RunLoop.main.run(until: Date().addingTimeInterval(0.12))
                    // The suggestions refit just after the resize; a capture before that shows them squeezed.
                    let refitDeadline = Date().addingTimeInterval(2)
                    while candidatePageLayout() != candidatePageStarts && Date() < refitDeadline {
                        RunLoop.main.run(until: Date().addingTimeInterval(0.02))
                    }
                    check("candidates_refit_\(sizeName)_\(suffix)", candidatePageLayout() == candidatePageStarts
                          && candidateNext.isHidden == (candidatePageStarts.count == 1))
                    capture(window.contentView!, "pad-\(sizeName)-\(suffix).png")
                }
                window.setContentSize(defaultContent)
                window.contentView?.layoutSubtreeIfNeeded()
            }
            // Settings popover in both appearances.
            setThemeForCapture(.dark)
            settingsAction(nil)
            if let settingsView = modeInfoPopover?.contentViewController?.view {
                settingsView.layoutSubtreeIfNeeded()
                capture(settingsView, "settings-dark.png")
                setThemeForCapture(.light)
                settingsView.layoutSubtreeIfNeeded()
                capture(settingsView, "settings-light.png")
                modeInfoPopover?.performClose(nil)
            }
            setThemeForCapture(.dark)
            window.setFrame(savedFrame, display: true)
            AppearanceMotion.overrideForTesting = savedMotion

            voiceSmokeChecks(destination: destination, check: check, capture: capture)
            for theme in [AppearancePreference.dark, .light] {
                AppearanceMotion.overrideForTesting = true
                appearance.set(theme, in: window, animated: false)
                for (installed, needsSignIn) in [(false, false), (true, false), (true, true)] {
                    let guide = keyboardSetupAlert(installed: installed, needsSignIn: needsSignIn)
                    guide.layout()
                    guide.window.makeKeyAndOrderFront(nil)
                    guide.window.contentView?.layoutSubtreeIfNeeded()
                    if let instructions = guide.accessoryView as? NSStackView {
                        let rows = instructions.arrangedSubviews
                        let name = installed ? (needsSignIn ? "sign_in" : "installed") : "setup"
                        check(name + "_instructions_fit",
                              rows.allSatisfy { instructions.bounds.insetBy(dx: -1, dy: -1).contains($0.alignmentRect(forFrame: $0.frame)) && $0.frame.height > 10 })
                        check(name + "_steps_spaced", instructions.spacing >= 14)
                        check(name + "_bullet_count", rows.count == (installed ? 4 : 3))
                    }
                    let base = installed ? (needsSignIn ? "keyboard-needs-sign-in" : "keyboard-installed") : "keyboard-setup"
                    check(base + "_alert_follows_appearance", guide.window.appearance?.name == appearance.windowAppearance?.name)
                    capture(guide.window.contentView!, base + (theme == .dark ? "" : "-light") + ".png")
                    guide.window.close()
                }
            }
            AppearanceMotion.overrideForTesting = savedMotion
            setThemeForCapture(.dark)
            let payload: [String: Any] = ["checks": checks, "passed": checks.values.allSatisfy { $0 }, "output": output.string, "source": input.string, "edit_timing": editPerformance]
            let data = try JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted, .sortedKeys])
            try data.write(to: URL(fileURLWithPath: destination).appendingPathComponent("ui-smoke-test.json"))
            print(String(data: data, encoding: .utf8)!)
        } catch { fputs("UI smoke test failed: \(error)\n", stderr) }
        NSApp.terminate(nil)
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
