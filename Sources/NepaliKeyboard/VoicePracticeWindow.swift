#if NEPTYPE_VOICE
import AppKit
import VoiceDictation

private typealias Text = VoicePracticeText

private enum Paint {
    static let back = AppTheme.background, surface = AppTheme.surface, hairline = AppTheme.line
    static let ink = AppTheme.ink, soft = AppTheme.soft, muted = AppTheme.muted, accent = AppTheme.accent
    static let onAccent = AppTheme.onAccent, raised = AppTheme.surface3, raisedLine = AppTheme.lineStrong
    static let button = AppTheme.accent, primary = AppTheme.brandBlue, warning = AppTheme.warning, warningLine = AppTheme.warningLine
    static let ring = AppTheme.ring
}

/// The app's side of the messages, and the input source. A stand-in in the smoke test.
@MainActor protocol VoicePracticeLink: AnyObject {
    var received: ((String?) -> Void)? { get set }
    func send(_ value: String)
    var keyboardIsSelected: Bool { get }
    func selectKeyboard()
    func restoreKeyboard()
}

/// Messages through macOS, and the input source of this Mac.
@MainActor final class SystemPracticeLink: NSObject, VoicePracticeLink {
    var received: ((String?) -> Void)?
    private var previous: InputMethodInstaller.Source?

    override init() {
        super.init()
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(message(_:)), name: VoicePracticeChannel.states, object: nil,
                                                            suspensionBehavior: .deliverImmediately)
    }
    deinit { DistributedNotificationCenter.default().removeObserver(self) }

    @objc nonisolated private func message(_ notification: Notification) {
        let value = notification.object as? String
        DispatchQueue.main.async { MainActor.assumeIsolated { self.received?(value) } }
    }
    func send(_ value: String) {
        DistributedNotificationCenter.default().postNotificationName(VoicePracticeChannel.requests, object: value, userInfo: nil, deliverImmediately: true)
    }
    var keyboardIsSelected: Bool { InputMethodInstaller.isSelected }
    func selectKeyboard() { previous = InputMethodInstaller.select() }
    /// Not when the person chose another one meanwhile.
    func restoreKeyboard() {
        if let previous, InputMethodInstaller.isSelected { InputMethodInstaller.select(previous) }
        previous = nil
    }
}

/// "Your words appear here". It takes one insert a try from the input method, and nothing else.
@MainActor final class VoicePracticeBox: NSTextView {
    var take: ((String) -> Bool)?
    /// The start mark is in the box. The input method can read it, the person cannot see or hear it.
    private(set) var isMarked = false

    convenience init() {
        self.init(frame: .zero)
        (isRichText, allowsUndo, importsGraphics, drawsBackground, isEditable, isSelectable) = (false, false, false, false, false, false)
        (isAutomaticSpellingCorrectionEnabled, isAutomaticTextReplacementEnabled, isContinuousSpellCheckingEnabled, isGrammarCheckingEnabled) = (false, false, false, false)
        (isAutomaticQuoteSubstitutionEnabled, isAutomaticDashSubstitutionEnabled, isAutomaticTextCompletionEnabled) = (false, false, false)
        (isAutomaticLinkDetectionEnabled, isAutomaticDataDetectionEnabled, smartInsertDeleteEnabled) = (false, false, false)
        insertionPointColor = .clear
        textContainerInset = .zero
        textContainer?.lineFragmentPadding = 0
        isVerticallyResizable = true
        autoresizingMask = .width
        unregisterDraggedTypes()
        setAccessibilityLabel(Text["text_box"])
        setAccessibilityIdentifier("voice-practice-text")
    }

    static func styled(_ text: String, _ color: NSColor) -> NSAttributedString { .voice(text, size: 18, line: 28, color: color) }
    func fill(_ text: String, marked: Bool = false) {
        isMarked = marked
        setAccessibilityElement(!marked)
        textStorage?.setAttributedString(Self.styled(text, marked ? .clear : Paint.ink))
        setSelectedRange(NSRange(location: (text as NSString).length, length: 0))
        scroll(.zero)
    }

    override func insertText(_ string: Any, replacementRange: NSRange) {
        let text = (string as? NSAttributedString)?.string ?? string as? String ?? ""
        if take?(text) == true { fill(text) }
    }
    override func setMarkedText(_ string: Any, selectedRange: NSRange, replacementRange: NSRange) {}
    override func doCommand(by selector: Selector) {}
    override func keyDown(with event: NSEvent) {}
    override func paste(_ sender: Any?) {}
    override func pasteAsPlainText(_ sender: Any?) {}
    override func pasteAsRichText(_ sender: Any?) {}
    override func cut(_ sender: Any?) {}
    override func copy(_ sender: Any?) {}
    override func readSelection(from board: NSPasteboard, type: NSPasteboard.PasteboardType) -> Bool { false }
    override func writeSelection(to board: NSPasteboard, type: NSPasteboard.PasteboardType) -> Bool { false }
    override func validRequestor(forSendType sendType: NSPasteboard.PasteboardType?, returnType: NSPasteboard.PasteboardType?) -> Any? { nil }
    override func updateDragTypeRegistration() {}
    override func menu(for event: NSEvent) -> NSMenu? { nil }
    override var acceptableDragTypes: [NSPasteboard.PasteboardType] { [] }
    override func accessibilityValue() -> String? { isMarked ? "" : string }
}

/// A button of the approved drawing. All of them can be reached with Tab.
@MainActor class VoicePracticeButton: NSButton {
    var fill = Paint.button { didSet { needsDisplay = true } }
    override var acceptsFirstResponder: Bool { isEnabled }
    override var wantsDefaultClipping: Bool { false } // the focus ring draws just outside the button's fill
    override func becomeFirstResponder() -> Bool { needsDisplay = true; return true }
    override func resignFirstResponder() -> Bool { needsDisplay = true; return true }
    var showsFocus: Bool { window?.firstResponder === self && (window as? VoicePracticePanel)?.showsFocus == true }

    convenience init(_ title: String, id: String, target: AnyObject, action: Selector) {
        self.init(frame: .zero)
        (self.title, self.target, self.action, isBordered) = (title, target, action, false)
        setButtonType(.momentaryChange)
        focusRingType = .none
        setAccessibilityIdentifier(id)
    }
    private var words: NSAttributedString { .voice(title, size: 13, line: 18, weight: .medium, color: Paint.onAccent) }
    override var intrinsicContentSize: NSSize { NSSize(width: ceil(words.size().width) + 28, height: 28) }
    override func viewDidChangeEffectiveAppearance() { super.viewDidChangeEffectiveAppearance(); needsDisplay = true }
    override func draw(_ dirtyRect: NSRect) {
        fill.setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 6, yRadius: 6).fill()
        if isHighlighted { NSColor.black.withAlphaComponent(0.2).setFill(); NSBezierPath(roundedRect: bounds, xRadius: 6, yRadius: 6).fill() }
        let size = words.size()
        words.draw(in: NSRect(x: (bounds.width - size.width) / 2, y: 5, width: size.width + 1, height: 18))
        if showsFocus { Self.ring(NSBezierPath(roundedRect: bounds.insetBy(dx: -2, dy: -2), xRadius: 8, yRadius: 8)) }
    }
    static func ring(_ path: NSBezierPath) { path.lineWidth = 2; Paint.ring.setStroke(); path.stroke() }
}

/// The round microphone button, 64 points with room for its halo.
@MainActor final class VoicePracticeMicrophone: VoicePracticeButton {
    enum Look { case microphone, busy, stop }
    static let margin: CGFloat = 8
    var look = Look.microphone { didSet { needsDisplay = true } }
    var turn: CGFloat = 0 { didSet { needsDisplay = true } }
    override func draw(_ dirtyRect: NSRect) {
        let circle = bounds.insetBy(dx: Self.margin, dy: Self.margin)
        if look == .stop { Paint.accent.withAlphaComponent(0.18).setFill(); NSBezierPath(ovalIn: circle.insetBy(dx: -7, dy: -7)).fill() }
        (look == .busy ? Paint.raised : isHighlighted ? Paint.soft : Paint.accent).setFill()
        NSBezierPath(ovalIn: circle).fill()
        let icon = NSRect(x: bounds.midX - 15, y: bounds.midY - 15, width: 30, height: 30)
        switch look {
        case .microphone: VoiceSymbol.microphone.draw(in: icon, color: Paint.onAccent, line: 1.9)
        case .stop: Paint.onAccent.setFill(); NSBezierPath(roundedRect: NSRect(x: bounds.midX - 10, y: bounds.midY - 10, width: 20, height: 20), xRadius: 4, yRadius: 4).fill()
        case .busy:
            let move = NSAffineTransform()
            move.translateX(by: bounds.midX, yBy: bounds.midY); move.rotate(byDegrees: turn); move.translateX(by: -bounds.midX, yBy: -bounds.midY)
            NSGraphicsContext.saveGraphicsState()
            move.concat()
            VoiceSymbol.busy.draw(in: icon, color: Paint.ink, line: 2.2)
            NSGraphicsContext.restoreGraphicsState()
        }
        if showsFocus { VoicePracticeButton.ring(NSBezierPath(ovalIn: circle.insetBy(dx: -4, dy: -4))) }
    }
}

/// Seven bars on each side of the button. They move while speech is heard.
@MainActor private final class LevelBars: NSView {
    let heights: [CGFloat]
    var scale: [CGFloat] = [] { didSet { needsDisplay = true } }
    init(_ heights: [CGFloat]) { self.heights = heights; super.init(frame: .zero); setAccessibilityElement(false) }
    required init?(coder: NSCoder) { nil }
    override func viewDidChangeEffectiveAppearance() { super.viewDidChangeEffectiveAppearance(); needsDisplay = true }
    override func draw(_ dirtyRect: NSRect) {
        Paint.accent.setFill()
        for (index, height) in heights.enumerated() {
            let height = scale.isEmpty ? 8 : max(8, height * scale[index])
            NSBezierPath(roundedRect: NSRect(x: 11 + CGFloat(index) * 8, y: (bounds.height - height) / 2, width: 4, height: height), xRadius: 2, yRadius: 2).fill()
        }
    }
}

/// A rounded box: the text, the notice or the keys.
@MainActor private final class Card: NSView {
    var line = Paint.hairline { didSet { needsDisplay = true } }
    var drawing: ((NSRect) -> Void)?
    override var isFlipped: Bool { true }
    override func viewDidChangeEffectiveAppearance() { super.viewDidChangeEffectiveAppearance(); needsDisplay = true }
    override func draw(_ dirtyRect: NSRect) {
        let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 8.5, yRadius: 8.5)
        Paint.surface.setFill(); path.fill()
        line.setStroke(); path.stroke()
        drawing?(bounds)
    }
}
@MainActor private final class Drawing: NSView {
    var drawing: ((NSRect) -> Void)?
    override var isFlipped: Bool { true }
    override func viewDidChangeEffectiveAppearance() { super.viewDidChangeEffectiveAppearance(); needsDisplay = true }
    override func draw(_ dirtyRect: NSRect) { drawing?(bounds) }
}

/// "Beta", as it is shown everywhere beside voice typing.
@MainActor func voiceBetaTag() -> NSView {
    let words = NSAttributedString.voice(Text["beta"], size: 11, line: 16, weight: .semibold, color: Paint.ink), width = ceil(words.size().width) + 12
    let tag = Drawing(frame: NSRect(x: 0, y: 0, width: width, height: 16))
    tag.drawing = {
        Paint.raised.setFill(); NSBezierPath(roundedRect: $0, xRadius: 4, yRadius: 4).fill()
        words.draw(in: NSRect(x: 6, y: 0, width: width, height: 16))
    }
    tag.setAccessibilityElement(true); tag.setAccessibilityRole(.staticText); tag.setAccessibilityLabel(Text["beta"]); tag.setAccessibilityValue(Text["beta"])
    tag.translatesAutoresizingMaskIntoConstraints = false
    NSLayoutConstraint.activate([tag.widthAnchor.constraint(equalToConstant: width), tag.heightAnchor.constraint(equalToConstant: 16)])
    return tag
}

/// The window takes every key itself, so none reaches the input method.
@MainActor final class VoicePracticePanel: NSWindow {
    var key: ((NSEvent) -> Void)?
    /// After the first Tab.
    var showsFocus = false
    override func sendEvent(_ event: NSEvent) {
        switch event.type {
        case .keyDown: key?(event)
        case .keyUp, .flagsChanged: break
        default: super.sendEvent(event)
        }
    }
}

@MainActor final class VoicePracticeWindow: NSObject, NSWindowDelegate, VoicePracticeStage {
    let window: VoicePracticePanel, box = VoicePracticeBox(), microphone: VoicePracticeMicrophone
    private(set) var screen: VoicePracticeScreen!
    private(set) var announced: [String] = []
    private let link: VoicePracticeLink, inSetup: Bool, closed: () -> Void, openSettings: () -> Void
    private let appearance: AppearanceManager
    private let ambient = AmbientView(frame: .zero)
    private let view = Content(), scroll = NSScrollView(), textCard = Card(), noticeCard = Card(), useCard = Card()
    private let left = LevelBars([8, 16, 28, 18, 36, 24, 14]), right = LevelBars([12, 26, 38, 20, 30, 14, 8]), lock = Drawing(), tag = voiceBetaTag()
    private var labels: [String: NSTextField] = [:], timer: Timer?
    private var again: VoicePracticeButton!, leave: VoicePracticeButton!, settings: VoicePracticeButton!

    /// Lays out from the top, in the measures of the approved drawing.
    private final class Content: NSView {
        var place: (() -> Void)?
        override var isFlipped: Bool { true }
        override func viewDidChangeEffectiveAppearance() { super.viewDidChangeEffectiveAppearance(); needsDisplay = true }
        override func layout() { super.layout(); place?() }
        override func draw(_ dirtyRect: NSRect) { Paint.back.setFill(); bounds.fill() }
    }

    init(link: VoicePracticeLink, schedule: VoiceSchedule, inSetup: Bool, appearance: AppearanceManager, openSettings: @escaping () -> Void, closed: @escaping () -> Void) {
        (self.link, self.inSetup, self.openSettings, self.closed, self.appearance) = (link, inSetup, openSettings, closed, appearance)
        window = VoicePracticePanel(contentRect: NSRect(x: 0, y: 0, width: 480, height: 436), styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        microphone = VoicePracticeMicrophone(frame: .zero)
        super.init()
        screen = VoicePracticeScreen(stage: self, schedule: schedule)
        window.title = "NepType"
        window.appearance = appearance.windowAppearance
        (window.backgroundColor, window.titlebarAppearsTransparent, window.isReleasedWhenClosed, window.isRestorable) = (appearance.palette.background, true, false, false)
        window.tabbingMode = .disallowed
        window.contentMinSize = NSSize(width: 420, height: 436)
        window.delegate = self
        window.contentView = view
        window.key = { [weak self] in self?.pressed($0) }
        window.setAccessibilityIdentifier("voice-practice")
        build()
        show(.start)
        window.center()
        link.received = { [weak self] value in VoicePracticeMessage<VoicePracticeWord>(value).map { self?.screen.received($0) } }
        box.take = { [weak self] in self?.screen.insert($0) ?? false }
    }

    // MARK: Views

    private func build() {
        microphone.target = self; microphone.action = #selector(click(_:)); microphone.isBordered = false; microphone.title = ""
        microphone.setButtonType(.momentaryChange); microphone.focusRingType = .none
        microphone.setAccessibilityIdentifier("voice-practice-microphone")
        again = VoicePracticeButton(Text["try_again"], id: "voice-practice-again", target: self, action: #selector(click(_:)))
        leave = VoicePracticeButton(Text["not_now"], id: "voice-practice-leave", target: self, action: #selector(leave(_:)))
        settings = VoicePracticeButton(Text["open_settings"], id: "voice-practice-settings", target: self, action: #selector(settings(_:)))
        settings.fill = Paint.primary
        (scroll.drawsBackground, scroll.hasVerticalScroller, scroll.autohidesScrollers, scroll.documentView) = (false, true, true, box)
        textCard.addSubview(scroll)
        for name in ["title", "subtitle", "say", "sentence", "status", "placeholder", "notice", "tip", "privacy", "use", "how"] {
            let label = NSTextField(labelWithString: "")
            (label.maximumNumberOfLines, label.lineBreakMode, label.isSelectable) = (0, .byWordWrapping, false)
            label.cell?.wraps = true
            labels[name] = label
        }
        lock.drawing = { VoiceSymbol.lock.draw(in: $0, color: Paint.muted, line: 1.8) }
        noticeCard.line = Paint.warningLine
        noticeCard.drawing = { _ in VoiceSymbol.warning.draw(in: NSRect(x: 15, y: 13, width: 20, height: 20), color: Paint.warning, line: 1.8) }
        useCard.drawing = { bounds in
            var x = bounds.width - 15
            for key in ["V", "⌥ Option"] {
                let words = NSAttributedString.voice(key, size: 13, line: 18, color: Paint.ink), size = words.size(), width = max(28, ceil(size.width) + 20)
                x -= width
                let cap = NSBezierPath(roundedRect: NSRect(x: x + 0.5, y: bounds.midY - 13.5, width: width - 1, height: 27), xRadius: 5.5, yRadius: 5.5)
                Paint.raised.setFill(); cap.fill(); Paint.raisedLine.setStroke(); cap.stroke()
                words.draw(in: NSRect(x: x + (width - size.width) / 2, y: bounds.midY - 9, width: size.width + 1, height: 18))
                x -= 6
            }
        }
        // Before the first text these are the parts, in the order VoiceOver reads them.
        let parts: [NSView] = [labels["title"]!, labels["subtitle"]!, tag, labels["say"]!, labels["sentence"]!, left, microphone, right, labels["status"]!, textCard, labels["placeholder"]!,
                               again, noticeCard, labels["notice"]!, labels["tip"]!, useCard, labels["use"]!, labels["how"]!, lock, labels["privacy"]!, leave, settings]
        tag.translatesAutoresizingMaskIntoConstraints = true
        ambient.setAccessibilityElement(false)
        ambient.autoresizingMask = []
        view.addSubview(ambient)
        parts.forEach(view.addSubview)
        labels["placeholder"]!.setAccessibilityElement(false)
        view.place = { [weak self] in self?.layout() }
    }

    private func set(_ name: String, _ text: String?, size: CGFloat = 13, line: CGFloat = 18, weight: NSFont.Weight = .regular, color: NSColor = Paint.ink, center: Bool = false) {
        labels[name]!.isHidden = text == nil
        labels[name]!.attributedStringValue = .voice(text ?? "", size: size, line: line, weight: weight, color: color, alignment: center ? .center : .left)
    }

    func show(_ state: VoicePracticeScreen.State) {
        let notice = Text.notice(state), result: String? = if case .success(let text) = state { text } else { nil }
        let success = result != nil, button = !success && state != .microphoneOff && state != .unavailable
        set("title", Text[success ? "success_title" : "title"], size: 22, line: 28, weight: .semibold, center: true)
        set("subtitle", success ? Text["success_text"] : state == .unavailable ? nil : Text["instruction"], color: Paint.muted)
        tag.isHidden = success
        set("say", success ? nil : Text["say_this"], size: 12, line: 16, color: Paint.muted, center: true)
        set("sentence", success ? nil : Text["sentence"], size: 22, line: 34, weight: .semibold, color: Paint.ink, center: true)
        var listening = false, hearing = false
        let status: String
        switch state {
        case .preparing: status = Text["getting_ready"]
        case .listening(let speech): (listening, hearing, status) = (true, speech, Text["listening"])
        case .writing: status = Text["writing"]
        case .quiet, .failed: status = Text["quiet_again"]
        default: status = Text["start"]
        }
        let busy = state == .preparing || state == .writing
        set("status", button ? status : nil, center: true)
        microphone.isHidden = !button
        microphone.look = busy ? .busy : listening ? .stop : .microphone
        microphone.isEnabled = !busy
        microphone.setAccessibilityLabel(busy ? status : Text[listening ? "stop_label" : "start_label"])
        for bars in [left, right] { bars.isHidden = !listening; bars.scale = [] }
        textCard.isHidden = notice != nil
        textCard.line = success ? Paint.accent : Paint.hairline
        set("placeholder", notice == nil && !success ? Text["text_box"] : nil, size: 18, line: 28, color: Paint.muted)
        if success { box.isEditable = false; box.isSelectable = false }
        noticeCard.isHidden = notice == nil
        set("notice", notice?.title, line: 20, weight: .semibold)
        set("tip", notice?.tip, color: Paint.soft)
        again.isHidden = !success
        useCard.isHidden = !success
        set("use", success ? Text["use_title"] : nil, line: 20, weight: .semibold)
        set("how", success ? Text["use_text"] : nil, color: Paint.soft)
        set("privacy", success ? nil : Text["privacy"], size: 12, line: 16, color: Paint.muted)
        lock.isHidden = success
        leave.title = Text[success ? (inSetup ? "next" : "done") : "not_now"]
        leave.fill = success ? Paint.primary : Paint.button
        settings.isHidden = state != .microphoneOff
        view.needsLayout = true
        animate(busy: busy, hearing: hearing)
        if !screen.isTrying { window.makeFirstResponder(controls.first { $0 === (success ? leave : state == .microphoneOff ? settings : microphone) } ?? leave) }
        if state != .start || !announced.isEmpty {
            announce(success ? "\(Text["success_title"]). \(result!)" : notice.map { [$0.title, $0.tip].compactMap { $0 }.joined(separator: ". ") } ?? status)
        }
    }
    private func announce(_ text: String) {
        // Listening is one state, with or without speech.
        guard announced.last != text else { return }
        announced.append(text)
        NSAccessibility.post(element: window, notification: .announcementRequested, userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.high.rawValue])
    }

    private func animate(busy: Bool, hearing: Bool) {
        timer?.invalidate()
        timer = nil
        guard busy || hearing else { return }
        let still = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if hearing { for bars in [left, right] { bars.scale = bars.heights.map { _ in 1 } } }
        guard !still else { return }
        let next = Timer(timeInterval: hearing ? 0.12 : 1.0 / 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                if hearing { for bars in [self.left, self.right] { bars.scale = bars.heights.map { _ in .random(in: 0.35...1.05) } } }
                else { self.microphone.turn += 12 }
            }
        }
        RunLoop.main.add(next, forMode: .common)
        timer = next
    }

    private func layout() {
        ambient.frame = view.bounds
        let side: CGFloat = 24, width = view.bounds.width - 2 * side, middle = view.bounds.midX, bottom = view.bounds.height - 20
        func height(_ text: NSAttributedString, _ width: CGFloat) -> CGFloat { ceil(text.boundingRect(with: NSSize(width: width, height: 10_000), options: .usesLineFragmentOrigin).height) }
        // A label draws 2 points inside its frame.
        func place(_ name: String, x: CGFloat, y: CGFloat, width: CGFloat) -> CGFloat {
            let label = labels[name]!, tall = height(label.attributedStringValue, width)
            label.frame = NSRect(x: x - 2, y: y, width: width + 4, height: tall)
            return y + tall
        }
        var y = place("title", x: side, y: 14, width: width) + 6
        // The instruction and the tag are centred together.
        let words = labels["subtitle"]!.isHidden ? 0 : ceil(labels["subtitle"]!.attributedStringValue.size().width) + 1, gap: CGFloat = words > 0 && !tag.isHidden ? 8 : 0
        var x = middle - (words + gap + (tag.isHidden ? 0 : tag.frame.width)) / 2
        if words > 0 { _ = place("subtitle", x: x, y: y, width: words); x += words + gap }
        tag.setFrameOrigin(NSPoint(x: x, y: y + 1))
        y += 18 + 20
        if !labels["say"]!.isHidden {
            y = place("say", x: side, y: y, width: width) + 2
            y = place("sentence", x: side, y: y, width: width) + 20
        }
        if !microphone.isHidden {
            let margin = VoicePracticeMicrophone.margin
            microphone.frame = NSRect(x: middle - 32 - margin, y: y - margin, width: 64 + 2 * margin, height: 64 + 2 * margin)
            left.frame = NSRect(x: middle - 32 - 22 - 74, y: y + 10, width: 74, height: 44)
            right.frame = NSRect(x: middle + 32 + 22, y: y + 10, width: 74, height: 44)
            y = place("status", x: side, y: y + 64 + 12, width: width) + 20
        }
        let footer = bottom - 28
        if !textCard.isHidden {
            let inner = width - 30, text = again.isHidden ? 28 : height(VoicePracticeBox.styled(box.string, Paint.ink), inner)
            // What comes under it in success: the button, the card and the gaps.
            let room = footer - y - (again.isHidden ? 12 : 20 + 28 + 20 + 64 + 12)
            textCard.frame = NSRect(x: side, y: y, width: width, height: min(max(56, text + 28), max(56, room)))
            scroll.frame = NSRect(x: 15, y: 14, width: inner, height: textCard.frame.height - 28)
            box.frame.size.width = inner
            if !labels["placeholder"]!.isHidden { _ = place("placeholder", x: side + 15, y: y + 14, width: inner) }
            y += textCard.frame.height + 20
        }
        if !noticeCard.isHidden {
            var inner = place("notice", x: side + 45, y: y + 13, width: width - 60)
            if !labels["tip"]!.isHidden { inner = place("tip", x: side + 45, y: inner + 3, width: width - 60) }
            noticeCard.frame = NSRect(x: side, y: y, width: width, height: inner + 13 - y)
            y += noticeCard.frame.height + 20
        }
        if !again.isHidden {
            let size = again.intrinsicContentSize
            again.frame = NSRect(x: middle - size.width / 2, y: y, width: size.width, height: 28)
            y += 28 + 20
            let inner = width - 30 - 16 - 118
            let end = place("how", x: side + 15, y: place("use", x: side + 15, y: y + 13, width: inner) + 3, width: inner)
            useCard.frame = NSRect(x: side, y: y, width: width, height: end + 13 - y)
        }
        if !lock.isHidden {
            // With two buttons there is no room beside them.
            let line = settings.isHidden ? footer + 6 : y
            lock.frame = NSRect(x: side, y: line + 1, width: 14, height: 14)
            _ = place("privacy", x: side + 20, y: line, width: 230)
        }
        var edge = view.bounds.width - side
        for button in [settings!, leave!] where !button.isHidden {
            let size = button.intrinsicContentSize
            button.frame = NSRect(x: edge - size.width, y: footer, width: size.width, height: 28)
            edge -= size.width + 8
        }
        [noticeCard, useCard, textCard, lock].forEach { $0.needsDisplay = true }
    }

    // MARK: Keys and buttons

    var controls: [NSView] { [microphone, again, leave, settings].filter { !$0.isHidden && $0.isEnabled } }

    private func pressed(_ event: NSEvent) {
        if event.modifierFlags.contains(.command) {
            if event.charactersIgnoringModifiers == "w" { window.performClose(nil) }
            return
        }
        let key = VoiceKey(event)
        switch key.kind {
        case .optionV: if !key.isRepeat { screen.click() }
        case .escape: if !key.isRepeat { screen.escape() }
        case _ where screen.isTrying: if !key.isRepeat { screen.otherKey() }
        case _ where event.keyCode == 48:
            window.showsFocus = true
            let controls = controls, now = controls.firstIndex { $0 === window.firstResponder } ?? -1
            guard !controls.isEmpty else { return }
            window.makeFirstResponder(controls[(now + (event.modifierFlags.contains(.shift) ? controls.count - 1 : 1) + (now < 0 && event.modifierFlags.contains(.shift) ? 1 : 0)) % controls.count])
        case _ where [36, 49, 76].contains(event.keyCode): if !key.isRepeat { (window.firstResponder as? NSButton)?.performClick(nil) }
        default: break
        }
    }
    @objc private func click(_ sender: Any?) { screen.click() }
    @objc private func leave(_ sender: Any?) { window.close() }
    @objc private func settings(_ sender: Any?) { openSettings() }

    // MARK: Stage

    func openBox() {
        box.fill("")
        box.isEditable = true
        window.makeFirstResponder(box)
    }
    func setMark(_ mark: String?) { box.fill(mark ?? "", marked: mark != nil) }
    func closeBox() {
        box.fill("")
        if window.firstResponder === box { window.makeFirstResponder(nil) }
        box.isEditable = false
        box.isSelectable = false
    }
    var keyboardIsSelected: Bool { link.keyboardIsSelected }
    func selectKeyboard() { link.selectKeyboard() }
    func restoreKeyboard() { link.restoreKeyboard() }
    func send(_ request: VoicePracticeRequest, number: UInt64) { link.send(VoicePracticeMessage(request, number: number).value) }

    // MARK: Window

    func open() {
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
    func windowDidResignKey(_ notification: Notification) { screen.lostFocus() }
    func windowDidBecomeKey(_ notification: Notification) { screen.becameActive() }
    func windowWillClose(_ notification: Notification) {
        timer?.invalidate()
        screen.close()
        link.received = nil
        closed()
    }
}

/// Timers on the main run loop. The practice screen has no work of its own on other threads.
final class PracticeSchedule: VoiceSchedule {
    @MainActor private final class Alarm: VoiceTimer {
        let timer: Timer
        init(_ timer: Timer) { self.timer = timer }
        func cancel() { timer.invalidate() }
    }
    @MainActor func after(_ seconds: Double, _ work: @escaping @MainActor @Sendable () -> Void) -> VoiceTimer {
        let timer = Timer(timeInterval: seconds, repeats: false) { @Sendable _ in MainActor.assumeIsolated { work() } }
        RunLoop.main.add(timer, forMode: .common)
        return Alarm(timer)
    }
    func background(_ work: @escaping @Sendable () -> Void) { DispatchQueue.global().async(execute: work) }
    func main(_ work: @escaping @MainActor @Sendable () -> Void) { DispatchQueue.main.async { MainActor.assumeIsolated { work() } } }
}

/// Voice typing in Typing Settings: the switch, how to start it, and the way to the practice screen.
@MainActor final class VoiceSettingsEntry: NSStackView {
    let toggle = NSSwitch(), practice = NSButton(title: Text["settings_practice"], target: nil, action: nil)
    let how = NSTextField(wrappingLabelWithString: Text["settings_text"])
    private let changed: (Bool) -> Void

    init(isOn: Bool, width: CGFloat, target: AnyObject, action: Selector, changed: @escaping (Bool) -> Void) {
        self.changed = changed
        super.init(frame: .zero)
        (orientation, alignment, spacing) = (.vertical, .leading, 8)
        translatesAutoresizingMaskIntoConstraints = false
        edgeInsets = NSEdgeInsets(top: 13, left: 0, bottom: 13, right: 0)
        let title = NSTextField(labelWithString: Text["settings_title"])
        (title.font, title.textColor) = (.systemFont(ofSize: 13, weight: .medium), Paint.ink)
        toggle.controlSize = .small
        toggle.state = isOn ? .on : .off
        (toggle.target, toggle.action) = (self, #selector(switched(_:)))
        toggle.setAccessibilityLabel(Text["settings_title"]); toggle.setAccessibilityIdentifier("voice-typing-switch")
        let space = NSView()
        space.setContentHuggingPriority(.init(1), for: .horizontal)
        let row = NSStackView(views: [title, voiceBetaTag(), space, toggle])
        row.spacing = 8
        (how.font, how.textColor, how.preferredMaxLayoutWidth) = (.systemFont(ofSize: 12), Paint.muted, width)
        (practice.target, practice.action, practice.bezelStyle, practice.controlSize) = (target, action, .rounded, .small)
        practice.setAccessibilityIdentifier("practice-voice-typing")
        [row, how, practice].forEach(addArrangedSubview)
        NSLayoutConstraint.activate([widthAnchor.constraint(equalToConstant: width), row.widthAnchor.constraint(equalToConstant: width), how.widthAnchor.constraint(equalToConstant: width)])
        update()
    }
    required init?(coder: NSCoder) { nil }
    private func update() { how.isHidden = toggle.state == .off; practice.isHidden = toggle.state == .off }
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        let title = subviews.compactMap { $0 as? NSStackView }.first?.arrangedSubviews.first as? NSTextField
        title?.textColor = Paint.ink
        how.textColor = Paint.muted
        needsDisplay = true
    }
    @objc func switched(_ sender: Any?) { update(); changed(toggle.state == .on) }
    override func draw(_ dirtyRect: NSRect) {
        // The Appearance row above already draws the upper divider.
        Paint.hairline.setFill()
        NSRect(x: 0, y: 0, width: bounds.width, height: 1).fill()
    }
}
#endif
