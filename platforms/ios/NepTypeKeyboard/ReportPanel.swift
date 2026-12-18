import UIKit

/// "Wrong word?", the same size as the keyboard. Nothing is saved until Save report, and the
/// keyboard never sends it: the NepType app opens the saved words in its form, to send from there.
final class ReportPanel: UIView {
    var onPress: () -> Void = {}
    var onClose: () -> Void = {}
    /// The right word, or nil when none was picked. Returns whether the report was saved.
    var onSend: (_ expected: String?, _ noneOfThese: Bool) -> Bool = { _, _ in false }

    private static let none = "None of these"
    private let content = UIStackView()
    private let footer = UIStackView()
    private var chips: [UIButton] = []
    private(set) var picked: String?

    init(barHeight: CGFloat, typed: String, gave: String, choices: [String]) {
        super.init(frame: .zero)
        // The keys under it are hidden while it is open, so iOS's own rounded panel shows through.
        backgroundColor = .clear
        accessibilityIdentifier = "report-panel"
        let title = label("Wrong word?", size: 17, weight: .semibold, color: KeyboardColors.text)
        title.accessibilityTraits = .header
        let close = button("", #selector(closePressed))
        close.setImage(UIImage(systemName: "xmark"), for: .normal)
        close.setPreferredSymbolConfiguration(.init(pointSize: 16, weight: .medium), forImageIn: .normal)
        close.tintColor = KeyboardColors.text
        close.accessibilityLabel = "Close report"

        let question = label("", size: 15, color: KeyboardColors.secondaryText)
        let text = NSMutableAttributedString(string: "You typed ")
        let strong: [NSAttributedString.Key: Any] = [.foregroundColor: KeyboardColors.text, .font: UIFont.systemFont(ofSize: 15, weight: .semibold)]
        text.append(NSAttributedString(string: typed, attributes: strong))
        text.append(NSAttributedString(string: " and got "))
        text.append(NSAttributedString(string: gave, attributes: strong))
        text.append(NSAttributedString(string: ". What should it be?"))
        question.attributedText = text
        content.axis = .vertical
        content.spacing = 10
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

        footer.axis = .vertical
        footer.spacing = 6
        footer.addArrangedSubview(label("Nothing is sent from here. You send it in the NepType app.", size: 12, color: KeyboardColors.secondaryText))
        footer.addArrangedSubview(mainButton("Save report", #selector(send)))

        let scroll = UIScrollView()
        scroll.contentInsetAdjustmentBehavior = .never
        scroll.hideEdgeBlur()
        for view in [title, close, scroll, footer] { view.translatesAutoresizingMaskIntoConstraints = false; addSubview(view) }
        content.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(content)
        NSLayoutConstraint.activate([
            title.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            title.topAnchor.constraint(equalTo: topAnchor),
            title.heightAnchor.constraint(equalToConstant: barHeight),
            close.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -6.5),
            close.topAnchor.constraint(equalTo: topAnchor),
            close.widthAnchor.constraint(equalToConstant: 44),
            close.heightAnchor.constraint(equalToConstant: barHeight),
            scroll.topAnchor.constraint(equalTo: title.bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            scroll.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            scroll.bottomAnchor.constraint(equalTo: footer.topAnchor, constant: -6),
            content.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 2),
            content.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
            content.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
            content.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor),
            footer.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            footer.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            footer.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -6)
        ])
        showPicked()
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func label(_ text: String, size: CGFloat, weight: UIFont.Weight = .regular, color: UIColor) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = .systemFont(ofSize: size, weight: weight)
        label.textColor = color
        label.numberOfLines = 0
        return label
    }
    private func button(_ title: String, _ action: Selector) -> UIButton {
        let button = UIButton(type: .custom)
        button.setTitle(title, for: .normal)
        button.addTarget(self, action: #selector(pressed), for: .touchDown)
        button.addTarget(self, action: action, for: .touchUpInside)
        return button
    }
    private func mainButton(_ title: String, _ action: Selector) -> UIButton {
        let button = button(title, action)
        button.titleLabel?.font = .systemFont(ofSize: 17, weight: .semibold)
        button.backgroundColor = KeyboardColors.text
        button.setTitleColor(KeyboardColors.background, for: .normal)
        button.layer.cornerRadius = 9
        let height = button.heightAnchor.constraint(equalToConstant: 44)
        height.priority = .required - 1
        height.isActive = true
        return button
    }

    @objc private func pressed() { onPress() }
    @objc private func closePressed() { onClose() }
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

/// Rows of buttons that wrap like words.
private final class WrapView: UIView {
    override var intrinsicContentSize: CGSize { CGSize(width: UIView.noIntrinsicMetric, height: place(move: false)) }
    private var placedWidth: CGFloat = 0
    override func layoutSubviews() {
        super.layoutSubviews()
        _ = place(move: true)
        if placedWidth != bounds.width { placedWidth = bounds.width; invalidateIntrinsicContentSize() }
    }
    private func place(move: Bool) -> CGFloat {
        let gap: CGFloat = 8, height: CGFloat = 44, available = bounds.width
        guard available > 0 else { return height }
        var x: CGFloat = 0, y: CGFloat = 0
        for view in subviews {
            let width = min(available, max(56, ceil(view.sizeThatFits(CGSize(width: available, height: height)).width)))
            if x > 0, x + width > available { x = 0; y += height + gap }
            if move { view.frame = CGRect(x: x, y: y, width: width, height: height) }
            x += width + gap
        }
        return y + height
    }
}
