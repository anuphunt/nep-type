import UIKit

/// Draws a practice into the two stacks of a page: what scrolls, and the buttons under it.
@MainActor final class VoicePracticePage {
    enum Trip { case microphone, access }
    private let content: UIStackView, footer: UIStackView
    private let practice: VoicePractice, texts = VoiceTexts()
    private let accessSeen: () -> Bool, openSettings: (Trip) -> Void, leave: () -> Void
    /// "Next" in the guide and "Done" from the settings.
    private let onward: String
    private let bars = VoiceBars()
    private var link: CADisplayLink?

    init(_ practice: VoicePractice, content: UIStackView, footer: UIStackView, inGuide: Bool, accessSeen: @escaping () -> Bool,
         openSettings: @escaping (Trip) -> Void, leave: @escaping () -> Void) {
        self.practice = practice; self.content = content; self.footer = footer; self.accessSeen = accessSeen
        self.openSettings = openSettings; self.leave = leave
        onward = inGuide ? "next" : "done"
        practice.onChange = { [weak self] in self?.draw(announce: true) }
        practice.open()
        draw(announce: false)
    }
    /// The microphone closes and the text goes.
    func close() {
        practice.onChange = {}
        practice.leave()
        link?.invalidate()
        link = nil
    }
    /// Full Access may have been seen since.
    func refresh() { if case .success = practice.state { draw(announce: false) } }

    private func draw(announce: Bool) {
        for stack in [content, footer] { stack.arrangedSubviews.forEach { $0.removeFromSuperview() } }
        let state = practice.state
        var success: String?
        if case .success(let text) = state { success = text }

        let title = SetupStyle.label(texts[success == nil ? "title" : "success_title"], .title1, AppTheme.ink, weight: .bold)
        title.accessibilityTraits.insert(.header)
        title.accessibilityIdentifier = "voice-practice-title"
        title.textAlignment = .center
        add(title, 8)
        let line = SetupStyle.label(texts[success == nil ? "instruction" : "success_text"], .body)
        line.textAlignment = .center
        if success == nil {
            let row = SetupStyle.stack([line, VoiceStyle.beta()], spacing: 8, axis: .horizontal)
            row.alignment = .center
            add(centred(row), 14)
        } else { add(line, 14) }

        switch state {
        case .microphoneOff:
            add(card("mic.slash.fill", "mic_off_title", "mic_off_text"), 14)
        case .unavailable:
            add(card("exclamationmark.circle.fill", "unavailable_title", "unavailable_text"), 14)
        case .success(let text):
            add(box(SetupStyle.label(text, .title3, AppTheme.ink, nepali: true), "voice-practice-text"), 14)
            add(useCard(), 14)
        default:
            add(sentence(), 12)
            if state == .quiet { add(card("waveform", "quiet_title", "quiet_tip_phone"), 12) }
            if case .failed(let cause) = state { add(card("exclamationmark.circle.fill", cause.rawValue + "_title", cause == .unknown ? nil : cause.rawValue + "_tip"), 12) }
            addMicrophone(state)
            if state == .listening { add(box(bars, "voice-practice-level", centre: true), 12) } else if state != .quiet {
                let hint = SetupStyle.label(texts["text_box"], .callout)
                add(box(hint, "voice-practice-box"), 12)
            }
        }
        if success == nil {
            let lock = UIImageView(image: UIImage(systemName: "lock.fill", withConfiguration: UIImage.SymbolConfiguration(textStyle: .footnote)))
            lock.tintColor = AppTheme.muted
            let row = SetupStyle.stack([lock, SetupStyle.label(texts["privacy"], .footnote)], spacing: 6, axis: .horizontal)
            row.alignment = .center
            add(centred(row), 0)
        }
        addFooter(state)
        follow(state == .listening)
        guard announce else { return }
        // Also read by VoiceOver when nothing on the page has the focus.
        switch state {
        case .gettingReady: UIAccessibility.post(notification: .announcement, argument: texts["getting_ready"])
        case .writing: UIAccessibility.post(notification: .announcement, argument: texts["writing"])
        // Spoken words would end up in the text.
        case .listening: break
        default: UIAccessibility.post(notification: .screenChanged, argument: content.arrangedSubviews.first)
        }
    }

    private func add(_ view: UIView, _ gap: CGFloat) {
        content.addArrangedSubview(view)
        content.setCustomSpacing(gap, after: view)
    }
    private func centred(_ view: UIView) -> UIView {
        let stack = SetupStyle.stack([view])
        stack.alignment = .center
        return stack
    }

    private func sentence() -> UIView {
        let small = SetupStyle.label(texts["say_this"], .footnote)
        let words = SetupStyle.label(texts["sentence"], .title2, AppTheme.ink, weight: .semibold, nepali: true)
        for label in [small, words] { label.textAlignment = .center }
        let stack = SetupStyle.stack([small, words], spacing: 2)
        stack.isAccessibilityElement = true
        stack.accessibilityLabel = "\(texts["say_this"]): \(texts["sentence"])"
        return VoiceStyle.panel(stack, padding: 12)
    }

    private func addMicrophone(_ state: VoicePractice.State) {
        let listening = state == .listening, busy = state == .gettingReady || state == .writing
        let button = UIButton(type: .custom)
        var style = UIButton.Configuration.filled()
        style.cornerStyle = .capsule
        style.baseBackgroundColor = AppTheme.brandBlue
        style.baseForegroundColor = .white
        style.showsActivityIndicator = busy
        if !busy { style.image = UIImage(systemName: listening ? "stop.fill" : "mic.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: listening ? 26 : 32)) }
        button.configuration = style
        button.isUserInteractionEnabled = !busy
        button.accessibilityIdentifier = "voice-practice-microphone"
        button.accessibilityLabel = texts[listening ? "stop_label" : "start_label"]
        button.addAction(UIAction { [weak self] _ in self?.practice.tap() }, for: .touchUpInside)
        button.translatesAutoresizingMaskIntoConstraints = false
        let holder = UIView()
        if listening { holder.addSubview(VoiceHalo(around: button)) }
        holder.addSubview(button)
        NSLayoutConstraint.activate([
            button.widthAnchor.constraint(equalToConstant: 80), button.heightAnchor.constraint(equalToConstant: 80),
            button.centerXAnchor.constraint(equalTo: holder.centerXAnchor),
            button.topAnchor.constraint(equalTo: holder.topAnchor, constant: 8), button.bottomAnchor.constraint(equalTo: holder.bottomAnchor, constant: -8)
        ])
        add(holder, 2)
        let key: String
        switch state {
        case .gettingReady: key = "getting_ready"
        case .listening: key = "listening"
        case .writing: key = "writing"
        case .start: key = "start"
        default: key = "quiet_again"
        }
        let caption = SetupStyle.label(texts[key], .callout, AppTheme.ink)
        caption.textAlignment = .center
        caption.accessibilityIdentifier = "voice-practice-caption"
        add(caption, 14)
    }

    private func box(_ inside: UIView, _ name: String, centre: Bool = false) -> UIView {
        let panel = VoiceStyle.panel(centre ? centred(inside) : inside, padding: 14)
        panel.accessibilityIdentifier = name
        panel.heightAnchor.constraint(greaterThanOrEqualToConstant: 60).isActive = true
        return panel
    }
    private func card(_ symbol: String, _ title: String, _ text: String?) -> UIView {
        let icon = UIImageView(image: UIImage(systemName: symbol))
        icon.tintColor = SetupStyle.warning
        icon.setContentHuggingPriority(.required, for: .horizontal)
        icon.setContentCompressionResistancePriority(.required, for: .horizontal)
        var words: [UIView] = [SetupStyle.label(texts[title], .headline, AppTheme.ink, weight: .semibold)]
        if let text { words.append(SetupStyle.label(texts[text], .subheadline)) }
        let row = SetupStyle.stack([icon, SetupStyle.stack(words, spacing: 2)], spacing: 12, axis: .horizontal)
        row.alignment = .center
        let panel = VoiceStyle.panel(row, padding: 14)
        panel.accessibilityIdentifier = "voice-practice-card"
        return panel
    }
    private func useCard() -> UIView {
        let words = SetupStyle.label(accessSeen() ? VoiceTexts.practiceTrigger : VoiceTexts.accessTrigger, .subheadline)
        words.accessibilityIdentifier = "voice-practice-use"
        let panel = VoiceStyle.panel(SetupStyle.stack([SetupStyle.label(texts["use_title"], .headline, AppTheme.ink, weight: .semibold), words, VoiceStyle.bottomRow()], spacing: 8), padding: 14)
        panel.accessibilityIdentifier = "voice-practice-use-card"
        return panel
    }

    private func addFooter(_ state: VoicePractice.State) {
        func button(_ key: String, _ id: String, main: Bool, _ action: @escaping (VoicePracticePage) -> Void) -> UIButton {
            let button = main ? SetupStyle.primary(texts[key], nil, id: id) : SetupStyle.link(texts[key], id: id)
            button.addAction(UIAction { [weak self] _ in if let self { action(self) } }, for: .touchUpInside)
            return button
        }
        guard case .success = state else {
            if state == .microphoneOff { footer.addArrangedSubview(button("open_settings", "voice-practice-settings", main: true) { $0.openSettings(.microphone) }) }
            footer.addArrangedSubview(button("not_now", "voice-practice-not-now", main: false) { $0.leave() })
            return
        }
        let again = button("try_again", "voice-practice-again", main: false) { $0.practice.tryAgain() }
        if accessSeen() {
            footer.addArrangedSubview(button(onward, "voice-practice-next", main: true) { $0.leave() })
            footer.addArrangedSubview(again)
        } else {
            footer.addArrangedSubview(button("open_settings", "voice-practice-settings", main: true) { $0.openSettings(.access) })
            let links = SetupStyle.stack([again, button(onward, "voice-practice-next", main: false) { $0.leave() }], axis: .horizontal)
            links.distribution = .fillEqually
            footer.addArrangedSubview(links)
        }
    }

    private final class Ticker { weak var page: VoicePracticePage?; init(_ page: VoicePracticePage) { self.page = page }
        @MainActor @objc func tick() { if let page { page.bars.level = page.practice.level } }
    }
    private func follow(_ on: Bool) {
        link?.invalidate()
        link = nil
        guard on else { bars.level = 0; return }
        let next = CADisplayLink(target: Ticker(self), selector: #selector(Ticker.tick))
        next.preferredFrameRateRange = .init(minimum: 8, maximum: 15, preferred: 12)
        next.add(to: .main, forMode: .common)
        link = next
    }
}

@MainActor enum VoiceStyle {
    static func beta() -> UIView {
        let label = SetupStyle.label(VoiceTexts.beta, .caption1, AppTheme.link, weight: .semibold)
        label.numberOfLines = 1
        // The line beside it wraps instead, also at the largest text sizes.
        label.setContentCompressionResistancePriority(.required, for: .horizontal)
        label.setContentHuggingPriority(.required, for: .horizontal)
        let pill = SetupStyle.stack([label])
        pill.isLayoutMarginsRelativeArrangement = true
        pill.layoutMargins = UIEdgeInsets(top: 3, left: 8, bottom: 3, right: 8)
        pill.backgroundColor = SetupStyle.tint
        pill.layer.cornerRadius = 8
        pill.setContentHuggingPriority(.required, for: .horizontal)
        pill.setContentCompressionResistancePriority(.required, for: .horizontal)
        return pill
    }
    static func panel(_ inside: UIView, padding: CGFloat) -> UIView {
        let panel = SetupStyle.stack([inside])
        panel.isLayoutMarginsRelativeArrangement = true
        panel.layoutMargins = UIEdgeInsets(top: padding, left: padding, bottom: padding, right: padding)
        panel.backgroundColor = AppTheme.surface
        panel.layer.cornerRadius = 14
        return panel
    }
    /// The bottom row of the NepType keyboard on this device, with the microphone marked.
    static func bottomRow() -> UIView {
        let size = UIScreen.main.bounds.size, phone = UIDevice.current.userInterfaceIdiom == .phone
        let home = phone && max(size.width, size.height) / min(size.width, size.height) < 1.9
        let keys: [(symbol: String?, text: String?, width: CGFloat, name: String)] = home
            ? [(nil, "123", 1, "123"), ("globe", nil, 1, "globe"), ("mic", nil, 1, "microphone"), ("face.smiling", nil, 1, "emoji"), (nil, nil, 3, "Space"), ("return", nil, 1.7, "Return")]
            : [(nil, "123", 1.2, "123"), ("face.smiling", nil, 1.2, "emoji"), ("mic", nil, 1.2, "microphone"), (nil, nil, 3.4, "Space"), ("return", nil, 1.9, "Return")]
        var first: UIView?
        let views = keys.map { key -> UIView in
            let view = UIView()
            let marked = key.name == "microphone"
            view.backgroundColor = marked ? AppTheme.brandBlue : AppTheme.lineStrong
            view.layer.cornerRadius = 6
            view.heightAnchor.constraint(equalToConstant: 34).isActive = true
            let foreground = marked ? AppTheme.onAccent : AppTheme.ink
            let inside: UIView
            if let symbol = key.symbol {
                let image = UIImageView(image: UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 14, weight: .medium)))
                image.tintColor = foreground
                inside = image
            } else {
                let label = UILabel()
                label.text = key.text
                label.textColor = foreground
                label.font = .systemFont(ofSize: 12, weight: .medium)
                inside = label
            }
            inside.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(inside)
            NSLayoutConstraint.activate([inside.centerXAnchor.constraint(equalTo: view.centerXAnchor), inside.centerYAnchor.constraint(equalTo: view.centerYAnchor)])
            return view
        }
        let row = SetupStyle.stack(views, spacing: 5, axis: .horizontal)
        for (key, view) in zip(keys, views) {
            if let first { view.widthAnchor.constraint(equalTo: first.widthAnchor, multiplier: key.width / keys[0].width).isActive = true } else { first = view }
        }
        row.isAccessibilityElement = true
        row.accessibilityTraits = .image
        row.accessibilityIdentifier = "voice-bottom-row"
        row.accessibilityLabel = "The bottom row of the keyboard: " + keys.map(\.name).joined(separator: ", ")
        return row
    }
}

/// How loud it is.
private final class VoiceBars: UIView {
    var level = 0 { didSet { if level != oldValue { setNeedsLayout() } } }
    private let bars = (0..<7).map { _ in UIView() }
    init() {
        super.init(frame: .zero)
        for bar in bars { bar.backgroundColor = AppTheme.ring; bar.layer.cornerRadius = 3; addSubview(bar) }
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override var intrinsicContentSize: CGSize { CGSize(width: 90, height: 32) }
    override func layoutSubviews() {
        super.layoutSubviews()
        for (index, bar) in bars.enumerated() {
            let share: CGFloat = [0.4, 0.6, 0.85, 1, 0.85, 0.6, 0.4][index], height = 6 + (bounds.height - 6) * share * CGFloat(level) / 10
            bar.frame = CGRect(x: bounds.midX - 45 + CGFloat(index) * 14, y: bounds.midY - height / 2, width: 6, height: height)
        }
    }
}

/// A slow ring around Stop, still with Reduce Motion.
final class VoiceHalo: UIView {
    private weak var button: UIView?
    init(around button: UIView) {
        self.button = button
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        accessibilityIdentifier = "voice-practice-halo"
        backgroundColor = AppTheme.brandBlue.withAlphaComponent(0.3)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func didMoveToWindow() {
        super.didMoveToWindow()
        superview?.setNeedsLayout()
        DispatchQueue.main.async { [weak self] in self?.start() }
    }
    private func start() {
        guard let button, window != nil else { return }
        bounds.size = CGSize(width: 96, height: 96)
        layer.cornerRadius = 48
        center = button.center
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        UIView.animate(withDuration: 0.9, delay: 0, options: [.autoreverse, .repeat, .curveEaseInOut]) { self.transform = CGAffineTransform(scaleX: 1.16, y: 1.16) }
    }
}

/// The practice page on its own, from "Practice voice typing".
final class VoicePracticeViewController: UIViewController {
    private let practice: VoicePractice, openSettings: (VoicePracticePage.Trip) -> Void
    private let keyTaps: KeyTapSettings
    private var page: VoicePracticePage?

    init(practice: VoicePractice, keyTaps: KeyTapSettings = KeyTapSettings(), openSettings: @escaping (VoicePracticePage.Trip) -> Void) {
        self.practice = practice; self.keyTaps = keyTaps; self.openSettings = openSettings
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .fullScreen
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.accessibilityIdentifier = "voice-practice"
        let (content, footer) = VoicePageLayout.make(in: view)
        page = VoicePracticePage(practice, content: content, footer: footer, inGuide: false, accessSeen: { [keyTaps] in keyTaps.access == .on },
                                 openSettings: openSettings) { [weak self] in self?.dismiss(animated: true) }
        NotificationCenter.default.addObserver(self, selector: #selector(becameActive), name: UIApplication.didBecomeActiveNotification, object: nil)
    }
    @objc private func becameActive() { page?.refresh() }
    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if isBeingDismissed { page?.close() }
    }
}

/// A page like the guide's, with its title at the same height, that scrolls when it has to.
@MainActor enum VoicePageLayout {
    static func make(in view: UIView) -> (content: UIStackView, footer: UIStackView) {
        view.backgroundColor = AppTheme.background
        let scroll = UIScrollView(), content = UIStackView(), footer = UIStackView()
        scroll.accessibilityIdentifier = "voice-scroll"
        content.axis = .vertical
        content.spacing = 8
        footer.axis = .vertical
        footer.spacing = 2
        for item in [scroll, footer] { item.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(item) }
        content.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(content)
        let contentWidth = content.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor, constant: -40)
        let footerWidth = footer.widthAnchor.constraint(equalTo: view.safeAreaLayoutGuide.widthAnchor, constant: -40)
        for width in [contentWidth, footerWidth] { width.priority = .init(999) }
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 46),
            scroll.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: footer.topAnchor, constant: -8),
            content.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 4),
            content.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -12),
            content.centerXAnchor.constraint(equalTo: scroll.frameLayoutGuide.centerXAnchor),
            content.widthAnchor.constraint(lessThanOrEqualToConstant: 480), contentWidth,
            footer.centerXAnchor.constraint(equalTo: view.safeAreaLayoutGuide.centerXAnchor),
            footer.widthAnchor.constraint(lessThanOrEqualToConstant: 480), footerWidth,
            footer.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -12)
        ])
        return (content, footer)
    }
}
