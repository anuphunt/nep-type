import UIKit

/// The keyboard's own settings, the same size as the keyboard. Every choice applies at once
/// and the panel stays open until it is closed, so more than one can be changed.
final class SettingsPanel: UIView {
    enum Haptics { case on, off, needsFullAccess, unavailable }

    var onPress: () -> Void = {}
    var onLanguage: (TypingLanguage) -> Void = { _ in }
    var onNepaliLayout: (NepaliKeyLayout) -> Void = { _ in }
    var onHaptics: (Bool) -> Void = { _ in }
    var onKeyPreview: (Bool) -> Void = { _ in }
    var onNepaliDigits: (Bool) -> Void = { _ in }
    var onClose: () -> Void = {}

    private var language: TypingLanguage
    private var modes: [(language: TypingLanguage, button: UIButton)] = []
    /// Nepali digits for a typing mode: the saved choice, or that mode's default.
    private let nepaliDigitsOn: (TypingLanguage) -> Bool
    private var digits: UISwitch?

    init(barHeight: CGFloat, language: TypingLanguage, haptics: Haptics, keyPreview: Bool, nepaliDigits: @escaping (TypingLanguage) -> Bool,
         nepaliLayout: NepaliKeyLayout) {
        self.language = language
        nepaliDigitsOn = nepaliDigits
        super.init(frame: .zero)
        // The keys under it are hidden while it is open, so iOS's own rounded panel shows through.
        backgroundColor = .clear
        accessibilityIdentifier = "keyboard-settings"

        let title = label("Keyboard settings", size: 16, color: KeyboardColors.text)
        title.accessibilityTraits = .header
        // Close sits where the gear was, so the same spot opens and closes the panel.
        let close = UIButton(type: .custom)
        close.setImage(UIImage(systemName: "xmark"), for: .normal)
        close.setPreferredSymbolConfiguration(.init(pointSize: 16, weight: .medium), forImageIn: .normal)
        close.tintColor = KeyboardColors.secondaryText
        close.accessibilityLabel = "Close settings"
        close.addTarget(self, action: #selector(pressed), for: .touchDown)
        close.addAction(UIAction { [weak self] _ in self?.onClose() }, for: .touchUpInside)

        let content = UIStackView(arrangedSubviews: [label("Typing mode", size: 13, color: KeyboardColors.secondaryText), modePicker()])
        content.axis = .vertical
        content.spacing = 6
        // iPads get neither row: iOS plays no keyboard haptics there, and the popup is phone-only.
        if haptics != .unavailable {
            content.setCustomSpacing(12, after: content.arrangedSubviews[1])
            content.addArrangedSubview(hapticsRow(haptics))
            content.setCustomSpacing(12, after: content.arrangedSubviews[2])
            content.addArrangedSubview(previewRow(keyPreview))
        }
        content.setCustomSpacing(12, after: content.arrangedSubviews.last!)
        content.addArrangedSubview(digitsRow())
        content.setCustomSpacing(12, after: content.arrangedSubviews.last!)
        content.addArrangedSubview(label("Nepali layout", size: 13, color: KeyboardColors.secondaryText))
        content.addArrangedSubview(layoutPicker(nepaliLayout))
        let scroll = UIScrollView()
        scroll.contentInsetAdjustmentBehavior = .never
        scroll.hideEdgeBlur()
        for view in [title, close, scroll] { view.translatesAutoresizingMaskIntoConstraints = false; addSubview(view) }
        content.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(content)
        let fill = content.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor, constant: -24)
        fill.priority = .required - 1
        NSLayoutConstraint.activate([
            title.centerXAnchor.constraint(equalTo: centerXAnchor),
            title.topAnchor.constraint(equalTo: topAnchor),
            title.heightAnchor.constraint(equalToConstant: barHeight),
            close.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -6.5),
            close.topAnchor.constraint(equalTo: topAnchor),
            close.widthAnchor.constraint(equalToConstant: 44),
            close.heightAnchor.constraint(equalToConstant: barHeight),
            scroll.topAnchor.constraint(equalTo: topAnchor, constant: barHeight),
            scroll.leadingAnchor.constraint(equalTo: leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: bottomAnchor),
            content.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 4),
            content.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -8),
            content.centerXAnchor.constraint(equalTo: scroll.frameLayoutGuide.centerXAnchor),
            content.widthAnchor.constraint(lessThanOrEqualToConstant: 480),
            fill
        ])
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func label(_ text: String, size: CGFloat, color: UIColor) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = .systemFont(ofSize: size)
        label.textColor = color
        label.numberOfLines = 0
        return label
    }

    private func modePicker() -> UIView {
        let row = UIStackView()
        row.distribution = .fillEqually
        row.backgroundColor = KeyboardColors.settingsTrack
        row.layer.cornerRadius = 10
        row.isLayoutMarginsRelativeArrangement = true
        row.directionalLayoutMargins = .init(top: 3, leading: 3, bottom: 3, trailing: 3)
        row.heightAnchor.constraint(equalToConstant: 44).isActive = true
        for mode in [TypingLanguage.english, .nepali, .allNepali] {
            let button = UIButton(type: .custom)
            button.setTitle(KeyboardViewController.modeName(mode), for: .normal)
            button.setTitleColor(KeyboardColors.text, for: .normal)
            button.titleLabel?.adjustsFontSizeToFitWidth = true
            button.layer.cornerRadius = 8
            button.addTarget(self, action: #selector(pressed), for: .touchDown)
            button.addAction(UIAction { [weak self] _ in self?.choose(mode) }, for: .touchUpInside)
            modes.append((mode, button))
            row.addArrangedSubview(button)
        }
        showMode()
        return row
    }
    private func layoutPicker(_ layout: NepaliKeyLayout) -> UIView {
        let choices = NepaliKeyLayout.allCases
        let picker = UISegmentedControl(items: choices.map(\.title))
        picker.accessibilityIdentifier = "keyboard-nepali-layout"
        picker.accessibilityLabel = "Nepali layout"
        picker.accessibilityHint = "Applies when typing Nepali. Phonetic and Traditional type Nepali letters directly."
        picker.selectedSegmentIndex = choices.firstIndex(of: layout) ?? 0
        picker.heightAnchor.constraint(equalToConstant: 44).isActive = true
        picker.addAction(UIAction { [weak self, weak picker] _ in
            guard let index = picker?.selectedSegmentIndex, choices.indices.contains(index) else { return }
            self?.onPress()
            self?.onNepaliLayout(choices[index])
        }, for: .valueChanged)
        return picker
    }

    private func choose(_ mode: TypingLanguage) {
        guard mode != language else { return }
        language = mode
        showMode()
        onLanguage(mode)
        // Shows the new mode's setting; nothing is saved until the switch itself is flipped.
        showDigits()
    }
    /// The switch only does something in All Nepali, so it is dimmed in the other modes.
    private func showDigits() {
        guard let digits else { return }
        digits.isOn = nepaliDigitsOn(language)
        digits.isEnabled = language == .allNepali
    }
    private func showMode() {
        for (mode, button) in modes {
            let on = mode == language
            button.backgroundColor = on ? KeyboardColors.popup : .clear
            button.titleLabel?.font = .systemFont(ofSize: 14, weight: on ? .medium : .regular)
            button.accessibilityTraits = on ? [.button, .selected] : .button
        }
    }

    private func hapticsRow(_ haptics: Haptics) -> UIView {
        // A switch here would do nothing: iOS blocks haptics until Full Access is allowed.
        let note = haptics == .needsFullAccess ? "Needs Full Access. Turn it on in the NepType app's settings." : nil
        return toggleRow("Haptic feedback", note: note, isOn: haptics == .on, identifier: "keyboard-haptics") { [weak self] on in
            self?.onHaptics(on)
        }
    }

    private func previewRow(_ preview: Bool) -> UIView {
        toggleRow("Key preview", isOn: preview, identifier: "keyboard-key-preview") { [weak self] on in
            self?.onKeyPreview(on)
        }
    }

    private func digitsRow() -> UIView {
        let row = toggleRow("Nepali digits (१२३)", isOn: nepaliDigitsOn(language), identifier: "keyboard-nepali-digits") { [weak self] on in
            self?.onNepaliDigits(on)
        }
        digits = row.subviews.lazy.compactMap { $0 as? UISwitch }.first
        showDigits()
        return row
    }

    /// A settings card with a name, an optional note, and a switch when the note leaves it usable.
    private func toggleRow(_ title: String, note: String? = nil, isOn: Bool, identifier: String, change: @escaping (Bool) -> Void) -> UIView {
        let name = label(title, size: 16, color: KeyboardColors.text)
        let words = UIStackView(arrangedSubviews: [name])
        words.axis = .vertical
        words.spacing = 2
        if let note { words.addArrangedSubview(label(note, size: 13, color: KeyboardColors.secondaryText)) }
        let row = UIStackView(arrangedSubviews: [words])
        row.alignment = .center
        row.spacing = 12
        row.backgroundColor = KeyboardColors.key
        row.layer.cornerRadius = 10
        row.isLayoutMarginsRelativeArrangement = true
        row.directionalLayoutMargins = .init(top: 8, leading: 14, bottom: 8, trailing: 14)
        row.heightAnchor.constraint(greaterThanOrEqualToConstant: 48).isActive = true
        if note == nil {
            name.isAccessibilityElement = false
            let toggle = UISwitch()
            toggle.isOn = isOn
            toggle.accessibilityLabel = title
            toggle.accessibilityIdentifier = identifier
            toggle.addAction(UIAction { [weak toggle] _ in change(toggle?.isOn == true) }, for: .valueChanged)
            row.addArrangedSubview(toggle)
        }
        return row
    }

    @objc private func pressed() { onPress() }
}
