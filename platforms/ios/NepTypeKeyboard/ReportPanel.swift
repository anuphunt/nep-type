import UIKit

/// "Wrong word?", the same size as the keyboard. Nothing is saved until Save report, and the
/// keyboard never sends it: the NepType app opens the saved words in its form, to send from there.
final class ReportPanel: KeyboardPage {
    /// The right word, or nil when none was picked. Returns whether the report was saved.
    var onSend: (_ expected: String?, _ noneOfThese: Bool) -> Bool = { _, _ in false }

    private static let none = "None of these"
    private var chips: [UIButton] = []
    private(set) var picked: String?

    init(barHeight: CGFloat, typed: String, gave: String, choices: [String]) {
        super.init(barHeight: barHeight, title: "Wrong word?", closeLabel: "Close report", id: "report-panel")
        let question = label("", size: 15, color: KeyboardColors.secondaryText)
        let text = NSMutableAttributedString(string: "You typed ")
        let strong: [NSAttributedString.Key: Any] = [.foregroundColor: KeyboardColors.text, .font: UIFont.systemFont(ofSize: 15, weight: .semibold)]
        text.append(NSAttributedString(string: typed, attributes: strong))
        text.append(NSAttributedString(string: " and got "))
        text.append(NSAttributedString(string: gave, attributes: strong))
        text.append(NSAttributedString(string: ". What should it be?"))
        question.attributedText = text
        content.addArrangedSubview(question)
        let wrap = WrapView()
        chips = (choices + [Self.none]).map { choice in
            let chip = button(choice, #selector(pick(_:)))
            chip.titleLabel?.font = .systemFont(ofSize: choice == Self.none ? 16 : 18)
            chip.titleLabel?.lineBreakMode = .byTruncatingTail
            chip.layer.cornerRadius = 9
            chip.contentEdgeInsets = UIEdgeInsets(top: 0, left: 14, bottom: 0, right: 14)
            wrap.addSubview(chip)
            return chip
        }
        content.addArrangedSubview(wrap)

        footer.addArrangedSubview(label("Nothing is sent from here. You send it in the NepType app.", size: 12, color: KeyboardColors.secondaryText))
        footer.addArrangedSubview(mainButton("Save report", #selector(send)))

        showPicked()
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// Tapping the picked one again clears it: an answer is never required.
    @objc private func pick(_ sender: UIButton) {
        picked = picked == sender.currentTitle ? nil : sender.currentTitle
        showPicked()
    }
    private func showPicked() {
        for chip in chips {
            let on = chip.currentTitle == picked
            chip.backgroundColor = on ? KeyboardColors.text : KeyboardColors.key
            chip.setTitleColor(on ? KeyboardColors.background : KeyboardColors.text, for: .normal)
            chip.accessibilityTraits = on ? [.button, .selected] : .button
        }
    }

    @objc private func send() {
        let saved = onSend(picked == Self.none ? nil : picked, picked == Self.none)
        for view in content.arrangedSubviews + footer.arrangedSubviews { view.removeFromSuperview() }
        chips = []
        let heading = label(saved ? "धन्यवाद!" : "Your report was not saved", size: 20, weight: .semibold, color: KeyboardColors.text)
        let note = label(saved ? "Saved. Open the NepType app to check your report and send it."
                               : "iPhone did not let the keyboard save it. You can report this word in the NepType app instead: type it there and tap Wrong word?",
                         size: 15, color: KeyboardColors.secondaryText)
        content.addArrangedSubview(heading)
        content.addArrangedSubview(note)
        footer.addArrangedSubview(mainButton("Done", #selector(closePressed)))
        accessibilityValue = saved ? "saved" : "not saved"
        UIAccessibility.post(notification: .screenChanged, argument: heading)
    }
}
