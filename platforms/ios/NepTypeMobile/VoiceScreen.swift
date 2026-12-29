import Combine
import UIKit

/// Where the microphone key lands: the steps that are still missing, then "NepType is listening".
final class VoiceScreen: UIViewController {
    enum Text {
        static let title = "Voice typing"
        static let about = "Speak Nepali and NepType writes it in any app. The microphone stays on while you use it, until you turn it off."
        static let promise = "Your voice is turned into text on this device. No sound is saved or sent."
        static let allow = "Allow the microphone in Settings"
        static let listening = "NepType is listening"
        static let swipe = "Swipe right along the bottom edge to go back to your app"
        static let link = "Tap the link at the top left to go back to your app"
        static let use = "Open any app and tap the microphone on the NepType keyboard."
        static let length = "Turn off the microphone when not used for"
        static let noPasscode = "This device has no passcode, so the microphone turns off after \(VoiceSessionModel.unlockedMinutes) minutes without use."
        static let access = "Tap Keyboards, turn on Allow Full Access, then tap Allow."
        static let accessWhy = "The NepType keyboard needs it to reach the microphone. Your voice and words stay on this device."
    }
    private let session: VoiceSessionModel, homeButton: Bool, openSettings: (VoicePracticePage.Trip) -> Void
    private var content = UIStackView(), footer = UIStackView(), changes: AnyCancellable?
    private var drawn: String?

    init(session: VoiceSessionModel, homeButton: Bool? = nil, openSettings: @escaping (VoicePracticePage.Trip) -> Void) {
        self.session = session; self.homeButton = homeButton ?? UIDevice.current.hasHomeButton; self.openSettings = openSettings
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .fullScreen
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.accessibilityIdentifier = "voice-screen"
        (content, footer) = VoicePageLayout.make(in: view)
        let close = UIButton(type: .system)
        close.setImage(UIImage(systemName: "xmark", withConfiguration: UIImage.SymbolConfiguration(pointSize: 16, weight: .semibold)), for: .normal)
        close.tintColor = Graphite.muted
        close.accessibilityLabel = "Close"
        close.accessibilityIdentifier = "voice-close"
        close.addAction(UIAction { [weak self] _ in self?.dismiss(animated: true) }, for: .touchUpInside)
        close.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(close)
        NSLayoutConstraint.activate([close.widthAnchor.constraint(equalToConstant: 44), close.heightAnchor.constraint(equalToConstant: 44),
                                     close.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 2),
                                     close.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -10)])
        // The new value is there only after this call.
        session.lookForPasscode()
        changes = session.objectWillChange.receive(on: DispatchQueue.main).sink { [weak self] in self?.draw() }
        draw()
    }

    private func draw() {
        let now = "\(session.state) \(session.fromKeyboard) \(session.minutes) \(session.noPasscode)"
        guard now != drawn else { return }
        let first = drawn == nil
        drawn = now
        for stack in [content, footer] { stack.arrangedSubviews.forEach { $0.removeFromSuperview() } }
        // Beta stands beside the name on every step.
        let name = SetupStyle.stack([SetupStyle.label(Text.title, .subheadline, Graphite.muted, weight: .semibold), VoiceStyle.beta()], spacing: 8, axis: .horizontal)
        name.alignment = .center
        let centred = SetupStyle.stack([name])
        centred.alignment = .center
        add(centred, 14)
        switch session.state {
        case .off:
            head("mic.fill", Text.title)
            text(Text.about)
            text(Text.promise)
            addLength()
            main("Start", "voice-start") { [session] in session.start() }
        case .needsPermission:
            head("mic.fill", "Speak instead of typing")
            text(Text.about)
            text(Text.promise)
            main("Continue", "voice-continue") { [session] in session.askPermission() }
        case .refused:
            head("mic.slash.fill", Text.allow)
            text("Turn on Microphone for NepType, then come back.")
            text(Text.promise)
            main("Open Settings", "voice-settings") { [openSettings] in openSettings(.microphone) }
        case .needsAccess: drawAccess()
        case .failed:
            head("exclamationmark.circle.fill", VoiceTexts()["unavailable_title"])
            text("Typing works as usual.")
            main("Try again", "voice-start") { [session] in session.start() }
        case .starting:
            let spinner = UIActivityIndicatorView(style: .large)
            spinner.color = Graphite.ink
            spinner.startAnimating()
            add(spinner, 18)
            title(VoiceTexts()["getting_ready"])
        case .on:
            head("mic.fill", Text.listening)
            if session.fromKeyboard {
                let line = SetupStyle.label(homeButton ? Text.link : Text.swipe, .title3, Graphite.ink, weight: .semibold)
                line.textAlignment = .center
                line.accessibilityIdentifier = "voice-return"
                add(line, 18)
                add(homeButton ? BackLinkPicture() : SwipeBackPicture(), 22)
            } else { text(Text.use) }
            addLength()
            text(Text.promise)
            main("End", "voice-end") { [session] in session.end(.person) }
        }
        if !first { UIAccessibility.post(notification: .screenChanged, argument: content.arrangedSubviews.first { $0.accessibilityTraits.contains(.header) }) }
    }

    private func drawAccess() {
        title("Allow Full Access")
        text(Text.access)
        let demo = SettingsRecordingView()
        demo.translatesAutoresizingMaskIntoConstraints = false
        let holder = UIView()
        holder.addSubview(demo)
        add(holder, 14)
        let width = demo.widthAnchor.constraint(equalTo: holder.widthAnchor)
        width.priority = .defaultHigh
        let room = demo.heightAnchor.constraint(lessThanOrEqualTo: view.safeAreaLayoutGuide.heightAnchor, constant: -390)
        room.priority = .init(999)
        NSLayoutConstraint.activate([
            demo.topAnchor.constraint(equalTo: holder.topAnchor), demo.bottomAnchor.constraint(equalTo: holder.bottomAnchor),
            demo.centerXAnchor.constraint(equalTo: holder.centerXAnchor), demo.widthAnchor.constraint(lessThanOrEqualTo: holder.widthAnchor), width,
            demo.heightAnchor.constraint(greaterThanOrEqualToConstant: 180), room
        ])
        text(Text.accessWhy)
        main("Open Settings", "voice-settings") { [openSettings] in openSettings(.access) }
        let skip = SetupStyle.link("Continue", id: "voice-access-continue")
        skip.addAction(UIAction { [session] _ in session.skipAccess() }, for: .touchUpInside)
        footer.addArrangedSubview(skip)
    }

    private func add(_ view: UIView, _ gap: CGFloat) {
        content.addArrangedSubview(view)
        content.setCustomSpacing(gap, after: view)
    }
    private func head(_ symbol: String, _ words: String) {
        let icon = UIImageView(image: UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 44)))
        icon.tintColor = SetupStyle.ring
        icon.contentMode = .center
        add(icon, 14)
        title(words)
    }
    private func title(_ words: String) {
        let label = SetupStyle.label(words, .title1, Graphite.ink, weight: .bold)
        label.textAlignment = .center
        label.accessibilityTraits.insert(.header)
        label.accessibilityIdentifier = "voice-title"
        add(label, 12)
    }
    private func text(_ words: String) {
        let label = SetupStyle.label(words, .body)
        label.textAlignment = .center
        add(label, 14)
    }
    private func main(_ words: String, _ id: String, _ action: @escaping () -> Void) {
        let button = SetupStyle.primary(words, nil, id: id)
        button.addAction(UIAction { _ in action() }, for: .touchUpInside)
        footer.addArrangedSubview(button)
    }
    private func addLength() {
        if session.noPasscode {
            add(VoiceStyle.panel(SetupStyle.label(Text.noPasscode, .subheadline, Graphite.ink), padding: 14), 14)
            return
        }
        let label = SetupStyle.label(Text.length, .subheadline, Graphite.ink)
        let choices = UISegmentedControl(items: VoiceSessionModel.lengths.map { $0 == 60 ? "1 hour" : "\($0) minutes" })
        choices.selectedSegmentIndex = VoiceSessionModel.lengths.firstIndex(of: session.minutes) ?? 2
        choices.accessibilityIdentifier = "voice-length"
        choices.addAction(UIAction { [session, weak choices] _ in
            if let index = choices?.selectedSegmentIndex, VoiceSessionModel.lengths.indices.contains(index) { session.minutes = VoiceSessionModel.lengths[index] }
        }, for: .valueChanged)
        add(VoiceStyle.panel(SetupStyle.stack([label, choices], spacing: 10), padding: 14), 14)
    }
}

/// The top of the phone with the link that iOS adds back to the app it came from.
private final class BackLinkPicture: UIView {
    init() {
        super.init(frame: .zero)
        accessibilityElementsHidden = true
        backgroundColor = Graphite.surface
        layer.cornerRadius = 22
        layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
        let link = SetupStyle.label("◀ App", .footnote, Graphite.ink, weight: .semibold)
        let hand = UIImageView(image: UIImage(systemName: "hand.point.up.left.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: 28)))
        hand.tintColor = SetupStyle.ring
        for view in [link, hand] { view.translatesAutoresizingMaskIntoConstraints = false; addSubview(view) }
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 84),
            link.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 18), link.topAnchor.constraint(equalTo: topAnchor, constant: 10),
            hand.leadingAnchor.constraint(equalTo: link.centerXAnchor), hand.topAnchor.constraint(equalTo: link.bottomAnchor, constant: 2)
        ])
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

/// The bottom of the phone with a finger that slides along it to the right.
private final class SwipeBackPicture: UIView {
    private let bar = UIView(), hand = UIImageView(image: UIImage(systemName: "hand.point.up.left.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: 28)))
    private var width: CGFloat = 0
    init() {
        super.init(frame: .zero)
        accessibilityElementsHidden = true
        backgroundColor = Graphite.surface
        layer.cornerRadius = 22
        layer.maskedCorners = [.layerMinXMaxYCorner, .layerMaxXMaxYCorner]
        bar.backgroundColor = Graphite.ink
        bar.layer.cornerRadius = 2.5
        hand.tintColor = SetupStyle.ring
        for view in [bar, hand] { addSubview(view) }
        heightAnchor.constraint(equalToConstant: 84).isActive = true
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width != width else { return }
        width = bounds.width
        bar.frame = CGRect(x: bounds.midX - 65, y: bounds.maxY - 14, width: 130, height: 5)
        start()
    }
    override func didMoveToWindow() { super.didMoveToWindow(); start() }
    private func start() {
        guard window != nil, width > 0 else { return }
        hand.layer.removeAllAnimations()
        let from = CGPoint(x: bounds.midX - 60, y: bounds.maxY - 26), to = CGPoint(x: bounds.midX + 80, y: bounds.maxY - 26)
        hand.sizeToFit()
        hand.center = UIAccessibility.isReduceMotionEnabled ? CGPoint(x: bounds.midX, y: from.y) : from
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        UIView.animate(withDuration: 1.4, delay: 0.3, options: [.repeat, .curveEaseInOut]) { self.hand.center = to }
    }
}
