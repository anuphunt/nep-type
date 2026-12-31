import UIKit

extension Shortcuts {
    /// Whether a field may show shortcuts. Typing keeps its own rule, `requiresLiteralInput`: an
    /// email or link field takes plain letters and still has shortcuts.
    @MainActor static func allowed(secure: Bool, content: UITextContentType?, keyboard: UIKeyboardType?) -> Bool {
        // A field that does not say what it is cannot be told from a password box.
        guard !secure, let keyboard, ![.numberPad, .phonePad, .decimalPad, .asciiCapableNumberPad].contains(keyboard) else { return false }
        guard let content else { return true }
        let refused: [UITextContentType] = [.password, .newPassword, .oneTimeCode, KeyboardViewController.romanInputContentType, .telephoneNumber,
                                            .creditCardNumber, .creditCardSecurityCode, .creditCardExpiration, .creditCardExpirationMonth,
                                            .creditCardExpirationYear, .creditCardType, .creditCardName, .creditCardGivenName,
                                            .creditCardMiddleName, .creditCardFamilyName]
        return !refused.contains(content)
    }
}

/// The shortcut buttons in the bar above the keys. They scroll sideways when they do not fit.
final class ShortcutStrip: UIScrollView {
    var onPress: () -> Void = {}
    var onTap: (Int) -> Void = { _ in }
    /// The places in the list of the buttons shown, and their items.
    private(set) var items: [(place: Int, item: Shortcuts.Item)] = []
    private let row = UIStackView()
    /// The space before the first button.
    private static let gap: CGFloat = 4
    /// The room for that space and one button that is wide enough to touch.
    static let least = gap + 44

    override init(frame: CGRect) {
        super.init(frame: frame)
        showsHorizontalScrollIndicator = false
        contentInsetAdjustmentBehavior = .never
        // iOS 26 blurs what is near the edge of a scroll view. The strip is as high as that blur.
        if #available(iOS 26, *) {
            for effect in [topEdgeEffect, bottomEdgeEffect, leftEdgeEffect, rightEdgeEffect] { effect.isHidden = true }
        }
        accessibilityIdentifier = "shortcuts"
        row.spacing = 6
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)
        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: contentLayoutGuide.leadingAnchor, constant: Self.gap),
            row.trailingAnchor.constraint(equalTo: contentLayoutGuide.trailingAnchor),
            row.topAnchor.constraint(equalTo: contentLayoutGuide.topAnchor),
            row.bottomAnchor.constraint(equalTo: contentLayoutGuide.bottomAnchor),
            row.heightAnchor.constraint(equalTo: frameLayoutGuide.heightAnchor)
        ])
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    /// A drag that starts on a button scrolls instead of tapping it.
    override func touchesShouldCancel(in view: UIView) -> Bool { true }

    /// A shortcut that has nothing to type today has no button.
    func show(_ entries: [Shortcuts.Entry]) {
        let shown = entries.enumerated().filter { $1.now != nil }.map { (place: $0, item: $1.item) }
        guard !shown.elementsEqual(items, by: { $0.place == $1.place && $0.item == $1.item }) else { return }
        items = shown
        row.arrangedSubviews.forEach { $0.removeFromSuperview() }
        for (index, entry) in shown.enumerated() {
            var style = UIButton.Configuration.plain()
            var title = AttributedString(entry.item.label)
            title.font = UIFont.systemFont(ofSize: 15)
            style.attributedTitle = title
            style.titleLineBreakMode = .byTruncatingTail
            style.baseForegroundColor = KeyboardColors.text
            style.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: 10, bottom: 0, trailing: 10)
            style.background.backgroundColor = KeyboardColors.key
            style.background.cornerRadius = 15
            style.background.backgroundInsets = NSDirectionalEdgeInsets(top: 5, leading: 0, bottom: 5, trailing: 0)
            let button = UIButton(configuration: style, primaryAction: UIAction { [weak self] _ in self?.onTap(index) })
            button.addAction(UIAction { [weak self] _ in self?.onPress() }, for: .touchDown)
            button.titleLabel?.numberOfLines = 1
            button.accessibilityLabel = "Shortcut, \(entry.item.label)"
            button.accessibilityIdentifier = "shortcut-\(entry.place)"
            row.addArrangedSubview(button)
            NSLayoutConstraint.activate([
                button.widthAnchor.constraint(greaterThanOrEqualToConstant: 44),
                button.widthAnchor.constraint(lessThanOrEqualTo: frameLayoutGuide.widthAnchor, constant: -Self.gap)
            ])
        }
        toStart()
    }
    func toStart() { contentOffset = .zero }
}
