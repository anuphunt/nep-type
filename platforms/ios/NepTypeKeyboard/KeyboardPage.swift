import UIKit

/// A page over the keys, the same size as the keyboard: a title and a close button, content that
/// scrolls, and what stays at the bottom.
class KeyboardPage: UIView {
    var onPress: () -> Void = {}
    var onClose: () -> Void = {}
    /// Set to the microphone key's width while that key is in the bar, so close is beside it and not in its place.
    var closeInset: CGFloat = 0 { didSet { closeTrailing?.constant = -6.5 - closeInset } }
    private var closeTrailing: NSLayoutConstraint?
    let content = UIStackView()
    let footer = UIStackView()

    init(barHeight: CGFloat, title text: String, closeLabel: String, id: String) {
        super.init(frame: .zero)
        // The keys under it are hidden while it is open, so iOS's own rounded panel shows through.
        backgroundColor = .clear
        accessibilityIdentifier = id
        let title = label(text, size: 17, weight: .semibold, color: KeyboardColors.text)
        title.numberOfLines = 1
        title.accessibilityTraits = .header
        let close = button("", #selector(closePressed))
        close.setImage(UIImage(systemName: "xmark"), for: .normal)
        close.setPreferredSymbolConfiguration(.init(pointSize: 16, weight: .medium), forImageIn: .normal)
        close.tintColor = KeyboardColors.text
        close.accessibilityLabel = closeLabel
        content.axis = .vertical
        content.spacing = 10
        footer.axis = .vertical
        footer.spacing = 6

        let scroll = UIScrollView()
        scroll.contentInsetAdjustmentBehavior = .never
        scroll.hideEdgeBlur()
        for view in [title, close, scroll, footer] { view.translatesAutoresizingMaskIntoConstraints = false; addSubview(view) }
        content.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(content)
        let closeTrailing = close.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -6.5)
        self.closeTrailing = closeTrailing
        NSLayoutConstraint.activate([
            title.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            title.trailingAnchor.constraint(lessThanOrEqualTo: close.leadingAnchor, constant: -8),
            title.topAnchor.constraint(equalTo: topAnchor),
            title.heightAnchor.constraint(equalToConstant: barHeight),
            closeTrailing,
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
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func label(_ text: String, size: CGFloat, weight: UIFont.Weight = .regular, color: UIColor) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = .systemFont(ofSize: size, weight: weight)
        label.textColor = color
        label.numberOfLines = 0
        return label
    }
    func button(_ title: String, _ action: Selector) -> UIButton {
        let button = UIButton(type: .custom)
        button.setTitle(title, for: .normal)
        button.addTarget(self, action: #selector(pressed), for: .touchDown)
        button.addTarget(self, action: action, for: .touchUpInside)
        return button
    }
    func mainButton(_ title: String, _ action: Selector) -> UIButton {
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
    @objc func closePressed() { onClose() }
}

/// Rows of buttons that wrap like words.
final class WrapView: UIView {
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
