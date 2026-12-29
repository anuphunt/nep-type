import UIKit

/// "Voice typing" in the app's settings: the only switch for it, practice, and a way to start.
final class VoiceCard: UIView {
    private let rows: [UIView]

    init(shared: VoiceShared, changed: @escaping () -> Void, practice: @escaping () -> Void, start: @escaping () -> Void) {
        let texts = VoiceTexts()
        func row(_ title: String, _ id: String, _ action: @escaping () -> Void) -> UIButton {
            var style = UIButton.Configuration.plain()
            style.title = title
            style.image = UIImage(systemName: "chevron.right", withConfiguration: UIImage.SymbolConfiguration(textStyle: .footnote))
            style.imagePlacement = .trailing
            style.imagePadding = 8
            style.baseForegroundColor = SetupStyle.ring
            style.contentInsets = .zero
            let button = UIButton(configuration: style)
            button.contentHorizontalAlignment = .leading
            button.accessibilityIdentifier = id
            button.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
            button.addAction(UIAction { _ in action() }, for: .touchUpInside)
            return button
        }
        rows = [row(texts["settings_practice"], "voice-practice-open", practice), row(texts["start_label"], "voice-start-open", start)]
        super.init(frame: .zero)
        accessibilityIdentifier = "voice-card"
        backgroundColor = Graphite.surface
        layer.cornerRadius = 16
        let toggle = UISwitch()
        toggle.isOn = shared.isOn
        toggle.accessibilityLabel = "Voice typing, Beta"
        toggle.accessibilityIdentifier = "voice-switch"
        toggle.addAction(UIAction { [weak self, weak toggle] _ in
            shared.isOn = toggle?.isOn ?? true
            changed()
            self?.update(shared.isOn)
        }, for: .valueChanged)
        let title = SetupStyle.label(texts["settings_title"], .headline, Graphite.ink, weight: .semibold)
        title.setContentCompressionResistancePriority(.required, for: .horizontal)
        let top = SetupStyle.stack([title, VoiceStyle.beta(), UIView(), toggle], spacing: 8, axis: .horizontal)
        top.alignment = .center
        let content = SetupStyle.stack([top, SetupStyle.label(texts["settings_text"], .subheadline)] + rows, spacing: 6)
        content.translatesAutoresizingMaskIntoConstraints = false
        addSubview(content)
        NSLayoutConstraint.activate([
            content.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14), content.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),
            content.topAnchor.constraint(equalTo: topAnchor, constant: 14), content.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -10)
        ])
        update(shared.isOn)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    private func update(_ on: Bool) { rows.forEach { $0.isHidden = !on } }
}

/// The licences and notices of the speech model and its runtime, from the app's own files.
final class VoiceNoticesViewController: UIViewController {
    static let files = ["VOICE-MODEL-NOTICE", "VOICE-MODEL-LICENSE", "VOICE-RUNTIME-LICENSE"]
    override func viewDidLoad() {
        super.viewDidLoad()
        overrideUserInterfaceStyle = .dark
        let text = UITextView()
        text.isEditable = false
        text.backgroundColor = Graphite.background
        text.textColor = Graphite.ink
        text.font = .preferredFont(forTextStyle: .footnote)
        text.adjustsFontForContentSizeCategory = true
        text.textContainerInset = UIEdgeInsets(top: 24, left: 16, bottom: 24, right: 16)
        text.accessibilityIdentifier = "voice-notices"
        text.text = Self.files.compactMap { Bundle.main.url(forResource: $0, withExtension: "txt").flatMap { try? String(contentsOf: $0, encoding: .utf8) } }
            .joined(separator: "\n\n———\n\n")
        view = text
    }
}
