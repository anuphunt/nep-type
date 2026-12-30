import UIKit

/// "Add word", the same size as the keyboard: saves one of the suggestions for the letters typed,
/// or opens the app for another word. Nothing is written into the text.
final class AddWordPanel: KeyboardPage {
    /// Saves the word, and says why when it could not.
    var onSave: (String) -> String? = { _ in nil }
    var onOther: () -> Void = {}
    var onOpen: () -> Void = {}

    private static let other = "Other…"
    private var chips: [(button: UIButton, value: String)] = []
    private var picked: String?
    private let message = UILabel()
    private lazy var save = mainButton("Save", #selector(savePressed))

    /// `choices` ends with the letters as typed.
    init(barHeight: CGFloat, title: String, choices: [String], typed: String) {
        super.init(barHeight: barHeight, title: title, closeLabel: "Close", id: "add-word-panel")
        let wrap = WrapView()
        for value in choices {
            // The word exactly as typed is in quotes, as in the list of suggestions.
            let chip = chip(value == typed ? "“\(value)”" : value, #selector(pick(_:)))
            chip.accessibilityLabel = value
            chips.append((chip, value))
            wrap.addSubview(chip)
        }
        wrap.addSubview(chip(Self.other, #selector(otherPressed)))
        content.addArrangedSubview(wrap)
        message.font = .systemFont(ofSize: 15)
        message.textColor = KeyboardColors.text
        message.textAlignment = .center
        message.isHidden = true
        message.accessibilityIdentifier = "add-word-message"
        footer.addArrangedSubview(message)
        footer.addArrangedSubview(save)
        showPicked()
    }

    /// Where My words is in the app, for a keyboard that cannot save or could not open the app.
    init(barHeight: CGFloat, stepsTitle title: String) {
        super.init(barHeight: barHeight, title: title, closeLabel: "Close", id: "add-word-panel")
        // U+FE0E keeps the gear a plain sign and not an emoji.
        let steps = label("NepType → ⚙\u{FE0E} → My words", size: 18, color: KeyboardColors.text)
        steps.textAlignment = .center
        steps.accessibilityLabel = "NepType, Settings, My words"
        steps.accessibilityIdentifier = "add-word-steps"
        steps.translatesAutoresizingMaskIntoConstraints = false
        addSubview(steps)
        footer.addArrangedSubview(mainButton("Open NepType", #selector(openPressed)))
        NSLayoutConstraint.activate([
            steps.leadingAnchor.constraint(equalTo: footer.leadingAnchor),
            steps.trailingAnchor.constraint(equalTo: footer.trailingAnchor),
            steps.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func chip(_ title: String, _ action: Selector) -> UIButton {
        let chip = button(title, action)
        chip.titleLabel?.lineBreakMode = .byTruncatingTail
        chip.titleLabel?.font = .systemFont(ofSize: 18)
        chip.setTitleColor(KeyboardColors.text, for: .normal)
        chip.backgroundColor = KeyboardColors.key
        chip.layer.cornerRadius = 9
        chip.contentEdgeInsets = UIEdgeInsets(top: 0, left: 14, bottom: 0, right: 14)
        return chip
    }
    @objc private func pick(_ sender: UIButton) {
        picked = chips.first { $0.button === sender }?.value
        message.isHidden = true
        showPicked()
    }
    private func showPicked() {
        for (chip, value) in chips {
            let on = value == picked
            chip.backgroundColor = on ? KeyboardColors.popup : KeyboardColors.key
            chip.titleLabel?.font = .systemFont(ofSize: 18, weight: on ? .semibold : .regular)
            chip.accessibilityTraits = on ? [.button, .selected] : .button
        }
        save.isEnabled = picked != nil
        save.alpha = picked == nil ? 0.4 : 1
    }
    @objc private func otherPressed() { onOther() }
    @objc private func openPressed() { onOpen() }
    @objc private func savePressed() {
        guard let picked, let problem = onSave(picked) else { return }
        message.text = problem
        message.isHidden = false
        UIAccessibility.post(notification: .announcement, argument: problem)
    }
}
