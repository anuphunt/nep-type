import UIKit

/// Every suggestion for the word being typed, shown over the keys when the chevron
/// in the suggestion bar is tapped. Tapping one chooses it.
final class CandidatePanel: UIView {
    var onChoose: (String) -> Void = { _ in }
    var onReport: () -> Void = {}
    /// "Add word" or "Edit word" was tapped.
    var onWord: () -> Void = {}
    /// The row for My words: a new word, or the entry this word comes from.
    enum WordRow: String { case add = "Add word", edit = "Edit word" }
    private let scroll = UIScrollView()
    private var buttons: [UIButton] = []
    /// The last row, for a word none of these gets right.
    private lazy var report: UIButton = {
        var title = AttributedString("Wrong word? Tell us")
        title.font = .systemFont(ofSize: 15)
        var nepali = AttributedString("   शब्द मिलेन?")
        nepali.font = .systemFont(ofSize: 15)
        nepali.foregroundColor = KeyboardColors.secondaryText
        return row(title + nepali, symbol: "flag", label: "Wrong word? Tell us", id: "report-word") { [weak self] in self?.onReport() }
    }()
    private var wordRow: WordRow?
    private var word: UIButton?
    private func row(_ title: AttributedString, symbol: String, label: String, id: String, action: @escaping () -> Void) -> UIButton {
        var style = UIButton.Configuration.plain()
        style.image = UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 14))
        style.imagePadding = 8
        style.baseForegroundColor = KeyboardColors.text
        style.attributedTitle = title
        let button = UIButton(configuration: style)
        button.contentHorizontalAlignment = .leading
        button.accessibilityLabel = label
        button.accessibilityIdentifier = id
        button.addAction(UIAction { _ in action() }, for: .touchUpInside)
        let line = UIView(frame: CGRect(x: 0, y: 0, width: button.bounds.width, height: 1))
        line.autoresizingMask = [.flexibleWidth]
        line.backgroundColor = KeyboardColors.divider
        button.addSubview(line)
        return button
    }
    private(set) var values: [String] = []

    override init(frame: CGRect) {
        super.init(frame: frame)
        // The keys under it are hidden while it is open, so iOS's own rounded panel shows through.
        backgroundColor = .clear
        accessibilityIdentifier = "all-suggestions"
        scroll.alwaysBounceVertical = true
        scroll.contentInsetAdjustmentBehavior = .never
        scroll.hideEdgeBlur()
        addSubview(scroll)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// `values` in the order shown; `selected` is what Space would insert; `original` is the Roman spelling.
    /// `completions` gives each whole word offered for unfinished letters, and the part of it typed already.
    func show(_ values: [String], selected: String, original: String, completions: [String: String] = [:], word wanted: WordRow? = nil, reports: Bool = false) {
        if wanted != wordRow {
            wordRow = wanted
            word?.removeFromSuperview()
            word = wanted.map { wanted in
                var title = AttributedString(wanted.rawValue)
                title.font = .systemFont(ofSize: 15)
                return row(title, symbol: wanted == .add ? "plus" : "pencil", label: wanted.rawValue, id: "my-word") { [weak self] in self?.onWord() }
            }
            if let word { scroll.addSubview(word) }
            setNeedsLayout()
        }
        if reports != (report.superview != nil) {
            if reports { scroll.addSubview(report) } else { report.removeFromSuperview() }
            setNeedsLayout()
        }
        if values != self.values {
            self.values = values
            buttons.forEach { $0.removeFromSuperview() }
            buttons = values.map { value in
                let button = UIButton(type: .custom)
                // The word exactly as typed is in quotes, as in the suggestion bar (#26).
                button.setTitle(value == original ? "“\(value)”" : value, for: .normal)
                button.titleLabel?.font = .systemFont(ofSize: 20)
                button.titleLabel?.lineBreakMode = .byTruncatingTail
                button.setTitleColor(KeyboardColors.text, for: .normal)
                button.layer.cornerRadius = 9
                button.contentEdgeInsets = UIEdgeInsets(top: 0, left: 14, bottom: 0, right: 14)
                if let typed = completions[value] {
                    button.setAttributedTitle(.completion(value, typed: typed, font: .systemFont(ofSize: 20)), for: .normal)
                }
                button.accessibilityLabel = (completions[value] == nil ? "Choose " : "Complete as ") + value
                button.addTarget(self, action: #selector(choose(_:)), for: .touchUpInside)
                scroll.addSubview(button)
                return button
            }
            setNeedsLayout()
        }
        for (button, value) in zip(buttons, values) {
            let isSelected = value == selected
            button.backgroundColor = isSelected ? KeyboardColors.popup : KeyboardColors.key
            button.titleLabel?.font = .systemFont(ofSize: 20, weight: isSelected ? .semibold : .regular)
            button.accessibilityTraits = isSelected ? [.button, .selected] : .button
            button.accessibilityHint = value == original ? "Keeps the Roman spelling" : nil
        }
    }

    @objc private func choose(_ sender: UIButton) {
        guard let index = buttons.firstIndex(of: sender) else { return }
        onChoose(values[index])
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        scroll.frame = bounds
        // Rows that wrap like words; each suggestion is as wide as its text, at least a key and a half.
        let margin: CGFloat = 8, gap: CGFloat = 8, height: CGFloat = 46
        let available = bounds.width - 2 * margin
        var x = margin, y = margin
        for button in buttons {
            let fitted = button.sizeThatFits(CGSize(width: available, height: height)).width
            let width = min(available, max(56, ceil(fitted)))
            if x > margin, x + width > margin + available { x = margin; y += height + gap }
            button.frame = CGRect(x: x, y: y, width: width, height: height)
            x += width + gap
        }
        y += height + margin
        for row in [word, report].compactMap({ $0 }) where row.superview != nil {
            row.frame = CGRect(x: 0, y: y, width: bounds.width, height: height)
            y += height
        }
        scroll.contentSize = CGSize(width: bounds.width, height: y)
    }
}

extension UIScrollView {
    /// iOS 26 blurs the edges of scrolling views, and the first row here sits right at the top.
    func hideEdgeBlur() {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) { topEdgeEffect.isHidden = true; bottomEdgeEffect.isHidden = true }
        #endif
    }
}
