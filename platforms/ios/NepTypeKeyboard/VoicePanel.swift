import UIKit

/// Voice typing over the keys, the same size as the keyboard.
final class VoicePanel: UIView {
    /// Where the bottom row's keys and the bar's microphone are, in the panel.
    struct Row: Equatable { var cancel = CGRect.zero, microphone = CGRect.zero, done = CGRect.zero, globe: CGRect? }

    var onPress: () -> Void = {}
    var onCancel: () -> Void = {}
    var onDone: () -> Void = {}
    var onDismiss: () -> Void = {}
    var onOpenSettings: () -> Void = {}
    var row = Row() { didSet { if row != oldValue { setNeedsLayout() } } }

    private let headline = UILabel(), text = UILabel()
    private let bars = VoiceLevelView()
    private let page = UIStackView()
    private lazy var cancel = key("xmark", "Cancel", #selector(cancelled))
    private lazy var microphone = key("mic.fill", VoiceKeyboard.Text.key, #selector(finished))
    private lazy var done = key("checkmark", "Done", #selector(finished))
    private let globe: UIButton, homeButton: Bool
    private var shown: VoiceKeyboard.Panel?

    init(globe: UIButton, homeButton: Bool) {
        self.globe = globe; self.homeButton = homeButton
        super.init(frame: .zero)
        accessibilityIdentifier = "voice-panel"
        // Not fully clear: iOS sends a keyboard no touches where nothing is drawn.
        backgroundColor = UIColor(white: 0, alpha: 0.01)
        headline.numberOfLines = 0
        headline.textAlignment = .center
        headline.textColor = KeyboardColors.text
        headline.font = .systemFont(ofSize: 17, weight: .semibold)
        headline.accessibilityTraits.insert(.header)
        headline.accessibilityIdentifier = "voice-headline"
        text.numberOfLines = 0
        text.textAlignment = .center
        text.textColor = KeyboardColors.text
        text.font = .systemFont(ofSize: 17)
        text.adjustsFontSizeToFitWidth = true
        text.minimumScaleFactor = 0.7
        text.accessibilityIdentifier = "voice-text"
        microphone.backgroundColor = SettingsPanel.blue
        microphone.tintColor = .white
        microphone.accessibilityHint = "Finishes dictating."
        microphone.accessibilityTraits = [.button, .selected]
        microphone.accessibilityIdentifier = "voice-microphone"
        page.axis = .vertical
        page.alignment = .center
        page.spacing = 14
        addSubview(page)
        for view in [cancel, microphone, done, globe] { addSubview(view) }
        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped)))
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func show(_ panel: VoiceKeyboard.Panel) {
        guard panel != shown else { return }
        let before = shown
        shown = panel
        if case .listening(let state) = panel {
            text.text = state.writing ? VoiceKeyboard.Text.writing : state.words
            // The end of a long phrase is what was just said.
            text.lineBreakMode = .byTruncatingHead
            text.numberOfLines = 3
            bars.level = state.writing ? 0 : state.level
            if case .listening? = before { return }
        }
        page.arrangedSubviews.forEach { $0.removeFromSuperview() }
        var listening = false
        switch panel {
        case .none: break
        case .listening:
            listening = true
            page.addArrangedSubview(bars)
            page.addArrangedSubview(text)
        case .needsAccess(let steps):
            let notNow = button("Not now", filled: false) { $0.onDismiss() }
            if steps { write(VoiceKeyboard.Text.accessSteps, [notNow]) } else { write(VoiceKeyboard.Text.needsAccess, title: VoiceKeyboard.Text.accessTitle, [notNow, button("Open Settings", filled: true) { $0.onOpenSettings() }]) }
        case .opening: write(VoiceKeyboard.Text.opening, [cancelButton])
        case .swipeBack: write(homeButton ? VoiceKeyboard.Text.comeBack : VoiceKeyboard.Text.swipeBack, [cancelButton])
        case .openFailed: write(VoiceKeyboard.Text.openFailed, [cancelButton])
        case .message(let message): write(message, [])
        }
        for view in [cancel, microphone, done] { view.isHidden = !listening }
        setNeedsLayout()
        UIAccessibility.post(notification: .screenChanged, argument: listening ? "Listening" : headline.superview != nil ? headline : text)
    }
    private func write(_ words: String, title: String? = nil, _ buttons: [UIButton]) {
        if let title {
            headline.text = title
            page.addArrangedSubview(headline)
            page.setCustomSpacing(4, after: headline)
        }
        text.numberOfLines = 0
        text.lineBreakMode = .byWordWrapping
        text.text = words
        page.addArrangedSubview(text)
        guard !buttons.isEmpty else { return }
        let line = UIStackView(arrangedSubviews: buttons)
        line.spacing = 10
        line.distribution = .fillEqually
        page.addArrangedSubview(line)
    }
    private var cancelButton: UIButton { button("Cancel", filled: false) { $0.onCancel() } }

    override func layoutSubviews() {
        super.layoutSubviews()
        (cancel.frame, microphone.frame, done.frame) = (row.cancel, row.microphone, row.done)
        globe.isHidden = row.globe == nil
        if let frame = row.globe { globe.frame = frame }
        let bottom = (row.cancel == .zero ? bounds.height : row.cancel.minY) - 8
        let width = min(480, bounds.width - 32)
        // Below the microphone in its corner, or beside it on a wide and low screen.
        let clear = microphone.isHidden || (bounds.width + width) / 2 < row.microphone.minX
        let top = clear ? 8 : row.microphone.maxY
        for label in [headline, text] { label.preferredMaxLayoutWidth = width }
        let size = page.systemLayoutSizeFitting(CGSize(width: width, height: 0), withHorizontalFittingPriority: .required, verticalFittingPriority: .fittingSizeLevel)
        let height = min(size.height, bottom - top)
        page.frame = CGRect(x: (bounds.width - width) / 2, y: top + (bottom - top - height) / 2, width: width, height: height)
    }

    private func key(_ symbol: String, _ label: String, _ action: Selector) -> UIButton {
        let button = UIButton(type: .custom)
        button.setImage(UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 19, weight: .medium)), for: .normal)
        button.tintColor = KeyboardColors.text
        button.backgroundColor = KeyboardColors.key
        button.layer.cornerRadius = 9
        button.accessibilityLabel = label
        button.accessibilityIdentifier = "voice-" + label.lowercased()
        button.addTarget(self, action: #selector(pressed), for: .touchDown)
        button.addTarget(self, action: action, for: .touchUpInside)
        return button
    }
    private func button(_ title: String, filled: Bool, _ action: @escaping (VoicePanel) -> Void) -> UIButton {
        var style = filled ? UIButton.Configuration.filled() : .plain()
        style.title = title
        style.contentInsets = .init(top: 0, leading: 18, bottom: 0, trailing: 18)
        if filled { style.baseBackgroundColor = SettingsPanel.blue; style.baseForegroundColor = .white } else { style.baseForegroundColor = KeyboardColors.secondaryText }
        let button = UIButton(configuration: style)
        button.heightAnchor.constraint(equalToConstant: 44).isActive = true
        button.accessibilityIdentifier = "voice-" + title.lowercased().replacingOccurrences(of: " ", with: "-")
        button.addTarget(self, action: #selector(pressed), for: .touchDown)
        button.addAction(UIAction { [weak self] _ in if let self { action(self) } }, for: .touchUpInside)
        return button
    }

    @objc private func pressed() { onPress() }
    @objc private func cancelled() { onCancel() }
    @objc private func finished() { onDone() }
    @objc private func tapped() { if case .message = shown { onDismiss() } }
}

/// How loud it is: five bars that grow from the middle.
private final class VoiceLevelView: UIView {
    var level = 0 { didSet { if level != oldValue { move() } } }
    private let bars = (0..<5).map { _ in UIView() }
    override init(frame: CGRect) {
        super.init(frame: frame)
        isAccessibilityElement = false
        accessibilityIdentifier = "voice-level"
        for bar in bars { bar.backgroundColor = SettingsPanel.blue; bar.layer.cornerRadius = 3; addSubview(bar) }
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override var intrinsicContentSize: CGSize { CGSize(width: 62, height: 44) }
    override func layoutSubviews() { super.layoutSubviews(); place() }
    private func place() {
        for (index, bar) in bars.enumerated() {
            let share: CGFloat = [0.45, 0.75, 1, 0.75, 0.45][index], height = 6 + (bounds.height - 6) * share * CGFloat(level) / 10
            bar.frame = CGRect(x: bounds.midX - 31 + CGFloat(index) * 14, y: bounds.midY - height / 2, width: 6, height: height)
        }
    }
    private func move() {
        if UIAccessibility.isReduceMotionEnabled { place() } else { UIView.animate(withDuration: 0.15, delay: 0, options: .allowUserInteraction) { self.place() } }
    }
}

/// What voice typing offers in the idle bar: held text, Undo, or the hint in English mode.
final class VoiceBar: UIStackView {
    var onPress: () -> Void = {}
    var onHeld: () -> Void = {}, onDismissHeld: () -> Void = {}, onUndo: () -> Void = {}, onAsHeard: () -> Void = {}, onDismissHint: () -> Void = {}
    private(set) var shown = VoiceKeyboard.Bar.none
    /// How firmly the space before the bar is kept: less than any words in it, which take it on a narrow phone.
    static let inset = UILayoutPriority.defaultLow - 10

    override init(frame: CGRect) {
        super.init(frame: frame)
        accessibilityIdentifier = "voice-bar"
        spacing = 6
        alignment = .center
        isHidden = true
    }
    required init(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func show(_ bar: VoiceKeyboard.Bar) {
        guard bar != shown else { return }
        shown = bar
        arrangedSubviews.forEach { $0.removeFromSuperview() }
        switch bar {
        case .none: break
        case .held:
            add(pill(VoiceKeyboard.Text.insert, "mic", "voice-insert") { $0.onHeld() })
            add(close("Discard dictation") { $0.onDismissHeld() })
            addArrangedSubview(UIView())
        case .undo(let words):
            // Between two spaces, in the middle of the whole bar where there is room.
            addArrangedSubview(UIView())
            let undo = pill("Undo", "arrow.uturn.backward", "voice-undo") { $0.onUndo() }
            var last = undo
            add(undo)
            if let words {
                let heard = pill(words, nil, "voice-as-heard") { $0.onAsHeard() }
                heard.accessibilityLabel = "Use the words as heard: \(words)"
                heard.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
                add(heard)
                last = heard
            }
            addArrangedSubview(UIView())
            guard let bar = superview else { return }
            let pills = UILayoutGuide()
            undo.addLayoutGuide(pills)
            let middle = pills.centerXAnchor.constraint(equalTo: bar.centerXAnchor)
            middle.priority = Self.inset - 1
            NSLayoutConstraint.activate([pills.leadingAnchor.constraint(equalTo: undo.leadingAnchor), pills.trailingAnchor.constraint(equalTo: last.trailingAnchor), middle])
        case .hint(let words):
            let label = UILabel()
            label.text = words
            label.numberOfLines = 2
            label.font = .systemFont(ofSize: 13)
            label.adjustsFontSizeToFitWidth = true
            label.minimumScaleFactor = 0.8
            label.textColor = KeyboardColors.secondaryText
            label.accessibilityIdentifier = "voice-hint"
            // It has two lines and stays in its place.
            label.setContentCompressionResistancePriority(.fittingSizeLevel, for: .horizontal)
            label.setContentHuggingPriority(.fittingSizeLevel, for: .horizontal)
            addArrangedSubview(label)
            add(close("Dismiss") { $0.onDismissHint() })
        }
    }
    private func add(_ button: UIButton) {
        button.addTarget(self, action: #selector(pressed), for: .touchDown)
        addArrangedSubview(button)
    }
    private func pill(_ title: String, _ symbol: String?, _ name: String, _ action: @escaping (VoiceBar) -> Void) -> UIButton {
        var style = UIButton.Configuration.filled()
        style.title = title
        style.titleLineBreakMode = .byTruncatingTail
        style.image = symbol.map { UIImage(systemName: $0, withConfiguration: UIImage.SymbolConfiguration(pointSize: 13, weight: .medium))! }
        style.imagePadding = 6
        style.contentInsets = .init(top: 0, leading: 12, bottom: 0, trailing: 12)
        style.baseBackgroundColor = KeyboardColors.selectedPrediction
        style.baseForegroundColor = KeyboardColors.text
        style.background.cornerRadius = 15
        style.titleTextAttributesTransformer = .init { var next = $0; next.font = .systemFont(ofSize: 16, weight: .medium); return next }
        let button = UIButton(configuration: style)
        button.accessibilityIdentifier = name
        button.heightAnchor.constraint(equalToConstant: 30).isActive = true
        button.addAction(UIAction { [weak self] _ in if let self { action(self) } }, for: .touchUpInside)
        return button
    }
    private func close(_ label: String, _ action: @escaping (VoiceBar) -> Void) -> UIButton {
        let button = UIButton(type: .custom)
        button.setImage(UIImage(systemName: "xmark", withConfiguration: UIImage.SymbolConfiguration(pointSize: 13, weight: .medium)), for: .normal)
        button.tintColor = KeyboardColors.secondaryText
        button.accessibilityLabel = label
        button.accessibilityIdentifier = "voice-bar-close"
        button.widthAnchor.constraint(equalToConstant: 40).isActive = true
        button.heightAnchor.constraint(equalToConstant: 40).isActive = true
        button.addAction(UIAction { [weak self] _ in if let self { action(self) } }, for: .touchUpInside)
        return button
    }
    @objc private func pressed() { onPress() }
}
