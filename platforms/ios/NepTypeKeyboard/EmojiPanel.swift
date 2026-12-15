import UIKit

/// Recently used emoji and the last skin tone per emoji, kept on this device.
enum EmojiMemory {
    private static let recentKey = "neptype.keyboard.recentEmoji"
    private static let toneKey = "neptype.keyboard.emojiTones"
    static let tones = ["", "🏻", "🏼", "🏽", "🏾", "🏿"]

    static var recent: [String] { UserDefaults.standard.stringArray(forKey: recentKey) ?? [] }
    static func use(_ emoji: String) {
        UserDefaults.standard.set(Array(([emoji] + recent.filter { $0 != emoji }).prefix(32)), forKey: recentKey)
    }
    static var chosenTones: [String: Int] { UserDefaults.standard.dictionary(forKey: toneKey) as? [String: Int] ?? [:] }
    static func remember(tone: Int, for emoji: String) {
        var values = chosenTones
        values[emoji] = tone
        UserDefaults.standard.set(values, forKey: toneKey)
    }
    /// The modifier follows each skin-tone base and replaces its presentation selector.
    static func applying(tone: Int, to emoji: String) -> String {
        guard tones.indices.contains(tone), tone > 0 else { return emoji }
        var result = String.UnicodeScalarView(), afterBase = false
        for scalar in emoji.unicodeScalars {
            if afterBase && scalar.value == 0xFE0F { afterBase = false; continue }
            result.append(scalar)
            afterBase = scalar.properties.isEmojiModifierBase
            if afterBase { result.append(contentsOf: tones[tone].unicodeScalars) }
        }
        return String(result)
    }
}

/// An offline emoji page the same size as the keys. Only cells near the screen
/// exist, and the controller discards the panel when it closes, to stay small.
final class EmojiPanel: UIView, UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {
    var onPress: () -> Void = {}
    var onEmoji: (String) -> Void = { _ in }
    var onLetters: () -> Void = {}
    var onDeleteDown: () -> Void = {}
    var onDeleteUp: () -> Void = {}

    private let groups: [EmojiGroup]
    private let renderer = EmojiRenderer()
    private var tones = EmojiMemory.chosenTones
    private let layout = UICollectionViewFlowLayout()
    private lazy var collection = UICollectionView(frame: .zero, collectionViewLayout: layout)
    private let footer = UIStackView()
    private var tabs: [UIButton] = []
    private var selectedTab = -1
    private var tonePicker: UIView?
    private var toneTarget: (emoji: String, path: IndexPath)?
    private var laidOutWidth: CGFloat = 0

    override init(frame: CGRect) {
        // The recents row is fixed while open so emoji never move under a finger.
        let recent = EmojiMemory.recent
        groups = (recent.isEmpty ? [] : [EmojiGroup(name: "Recent", symbol: "clock", emoji: recent)]) + EmojiData.groups
        super.init(frame: frame)
        // The keys under it are hidden while it is open, so iOS's own rounded panel shows through.
        backgroundColor = .clear
        layout.minimumInteritemSpacing = 0
        layout.minimumLineSpacing = 0
        collection.backgroundColor = .clear
        collection.dataSource = self
        collection.delegate = self
        collection.showsVerticalScrollIndicator = false
        collection.delaysContentTouches = false
        collection.scrollsToTop = false
        collection.contentInsetAdjustmentBehavior = .never
        // iOS 26 blurs the edges of scrolling views under system bars; nothing overlaps this one.
        if #available(iOS 26.0, *) {
            collection.topEdgeEffect.isHidden = true
            collection.bottomEdgeEffect.isHidden = true
        }
        collection.register(EmojiCell.self, forCellWithReuseIdentifier: "emoji")
        collection.register(EmojiHeader.self, forSupplementaryViewOfKind: UICollectionView.elementKindSectionHeader, withReuseIdentifier: "header")
        collection.accessibilityIdentifier = "emoji-grid"
        addSubview(collection)
        let hold = UILongPressGestureRecognizer(target: self, action: #selector(held(_:)))
        hold.minimumPressDuration = 0.35
        collection.addGestureRecognizer(hold)
        buildFooter()
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func buildFooter() {
        footer.axis = .horizontal
        let letters = button(title: "ABC", symbol: nil, label: "Letters")
        letters.addTarget(self, action: #selector(lettersTapped), for: .touchUpInside)
        letters.widthAnchor.constraint(equalToConstant: 46).isActive = true
        footer.addArrangedSubview(letters)
        let row = UIStackView()
        row.distribution = .fillEqually
        for (index, group) in groups.enumerated() {
            let tab = button(title: nil, symbol: group.symbol, label: group.name)
            tab.tag = index
            tab.addTarget(self, action: #selector(tabTapped(_:)), for: .touchUpInside)
            tabs.append(tab)
            row.addArrangedSubview(tab)
        }
        footer.addArrangedSubview(row)
        let delete = button(title: nil, symbol: "delete.left", label: "Delete")
        delete.addTarget(self, action: #selector(deleteDown), for: .touchDown)
        delete.addTarget(self, action: #selector(deleteUp), for: [.touchUpInside, .touchUpOutside, .touchCancel, .touchDragExit])
        delete.widthAnchor.constraint(equalToConstant: 46).isActive = true
        footer.addArrangedSubview(delete)
        addSubview(footer)
        select(tab: 0)
    }

    private func button(title: String?, symbol: String?, label: String) -> UIButton {
        let button = EmojiBarButton(type: .system)
        button.setTitle(title, for: .normal)
        if let symbol {
            button.setImage(UIImage(systemName: symbol), for: .normal)
            button.setPreferredSymbolConfiguration(.init(pointSize: symbol == "delete.left" ? 20 : 15), forImageIn: .normal)
        }
        button.titleLabel?.font = .systemFont(ofSize: 17)
        button.tintColor = KeyboardColors.text
        button.setTitleColor(KeyboardColors.text, for: .normal)
        button.accessibilityLabel = label
        button.addTarget(self, action: #selector(pressed), for: .touchDown)
        return button
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let footerHeight: CGFloat = bounds.height < 230 ? 36 : 42
        footer.frame = CGRect(x: 4, y: bounds.height - footerHeight, width: max(0, bounds.width - 8), height: footerHeight)
        collection.frame = CGRect(x: 0, y: 0, width: bounds.width, height: max(0, bounds.height - footerHeight))
        if laidOutWidth != bounds.width {
            laidOutWidth = bounds.width
            dismissTonePicker()
            layout.invalidateLayout()
        }
    }

    // MARK: Grid

    func numberOfSections(in collectionView: UICollectionView) -> Int { groups.count }
    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int { groups[section].emoji.count }

    private func shown(at path: IndexPath) -> String {
        let emoji = groups[path.section].emoji[path.item]
        // Recents were saved with their tone already applied.
        return EmojiMemory.applying(tone: tones[emoji] ?? 0, to: emoji)
    }

    func indexPath(showing emoji: String) -> IndexPath? {
        for section in groups.indices {
            for item in groups[section].emoji.indices where shown(at: IndexPath(item: item, section: section)) == emoji { return IndexPath(item: item, section: section) }
        }
        return nil
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt path: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "emoji", for: path) as! EmojiCell
        cell.show(shown(at: path), renderer)
        return cell
    }
    func collectionView(_ collectionView: UICollectionView, viewForSupplementaryElementOfKind kind: String, at path: IndexPath) -> UICollectionReusableView {
        let header = collectionView.dequeueReusableSupplementaryView(ofKind: kind, withReuseIdentifier: "header", for: path) as! EmojiHeader
        header.label.text = groups[path.section].name.uppercased()
        return header
    }
    func collectionView(_ collectionView: UICollectionView, layout: UICollectionViewLayout, sizeForItemAt path: IndexPath) -> CGSize {
        let columns = max(1, floor(bounds.width / 46))
        return CGSize(width: floor(bounds.width / columns * 100) / 100, height: 42)
    }
    func collectionView(_ collectionView: UICollectionView, layout: UICollectionViewLayout, referenceSizeForHeaderInSection section: Int) -> CGSize {
        CGSize(width: bounds.width, height: 24)
    }
    func collectionView(_ collectionView: UICollectionView, didSelectItemAt path: IndexPath) {
        collectionView.deselectItem(at: path, animated: false)
        if tonePicker != nil { dismissTonePicker(); return }
        insert(shown(at: path))
    }
    private func insert(_ emoji: String) {
        // On the choice, not the touch, so scrolling stays still.
        onPress()
        EmojiMemory.use(emoji)
        onEmoji(emoji)
    }

    // MARK: Categories

    @objc private func pressed() { onPress() }
    @objc private func lettersTapped() { onLetters() }
    @objc private func deleteDown() { dismissTonePicker(); onDeleteDown() }
    @objc private func deleteUp() { onDeleteUp() }

    @objc private func tabTapped(_ sender: UIButton) {
        dismissTonePicker()
        layoutIfNeeded()
        collection.layoutIfNeeded()
        let header = layout.layoutAttributesForSupplementaryView(ofKind: UICollectionView.elementKindSectionHeader, at: IndexPath(item: 0, section: sender.tag))
        let end = max(0, collection.contentSize.height - collection.bounds.height)
        collection.setContentOffset(CGPoint(x: 0, y: min(header?.frame.minY ?? 0, end)), animated: false)
        select(tab: sender.tag)
    }
    private func select(tab index: Int) {
        guard index != selectedTab else { return }
        selectedTab = index
        for (position, tab) in tabs.enumerated() {
            tab.tintColor = position == index ? KeyboardColors.text : KeyboardColors.secondaryText
            tab.backgroundColor = position == index ? KeyboardColors.pressed : .clear
            tab.accessibilityTraits = position == index ? [.button, .selected] : .button
        }
    }
    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        guard scrollView.isTracking || scrollView.isDecelerating else { return }
        dismissTonePicker()
        let point = CGPoint(x: 20, y: scrollView.contentOffset.y + 40)
        if let section = collection.indexPathForItem(at: point)?.section { select(tab: section) }
    }

    // MARK: Skin tones

    @objc private func held(_ gesture: UILongPressGestureRecognizer) {
        guard gesture.state == .began, let path = collection.indexPathForItem(at: gesture.location(in: collection)) else { return }
        showTones(at: path)
    }

    func showTones(at path: IndexPath) {
        dismissTonePicker()
        let emoji = groups[path.section].emoji[path.item]
        guard EmojiData.toneable.contains(emoji), let cell = collection.cellForItem(at: path) else { return }
        toneTarget = (emoji, path)
        let row = UIStackView()
        row.distribution = .fillEqually
        row.backgroundColor = KeyboardColors.popup
        row.layer.cornerRadius = 10
        row.layer.shadowOpacity = 0.25
        row.layer.shadowRadius = 4
        row.layer.shadowOffset = CGSize(width: 0, height: 1)
        for tone in EmojiMemory.tones.indices {
            let choice = UIButton(type: .custom)
            let toned = EmojiMemory.applying(tone: tone, to: emoji)
            choice.setImage(renderer.image(for: toned), for: .normal)
            choice.accessibilityLabel = toned
            choice.tag = tone
            choice.addTarget(self, action: #selector(toneTapped(_:)), for: .touchUpInside)
            row.addArrangedSubview(choice)
        }
        let rect = cell.convert(cell.bounds, to: self)
        let width = min(bounds.width - 8, 264), height: CGFloat = 46
        row.frame = CGRect(x: min(max(4, rect.midX - width / 2), bounds.width - width - 4),
                           y: rect.minY >= height ? rect.minY - height : rect.maxY, width: width, height: height)
        addSubview(row)
        tonePicker = row
        UIAccessibility.post(notification: .layoutChanged, argument: row)
    }
    @objc private func toneTapped(_ sender: UIButton) {
        guard let target = toneTarget else { return }
        EmojiMemory.remember(tone: sender.tag, for: target.emoji)
        tones[target.emoji] = sender.tag
        if let cell = collection.cellForItem(at: target.path) as? EmojiCell { cell.show(shown(at: target.path), renderer) }
        dismissTonePicker()
        insert(EmojiMemory.applying(tone: sender.tag, to: target.emoji))
    }
    private func dismissTonePicker() {
        tonePicker?.removeFromSuperview()
        tonePicker = nil
        toneTarget = nil
    }
}

private final class EmojiBarButton: UIButton {
    override func layoutSubviews() { super.layoutSubviews(); layer.cornerRadius = 8 }
}

private final class EmojiCell: UICollectionViewCell {
    private let picture = UIImageView()
    override init(frame: CGRect) {
        super.init(frame: frame)
        isAccessibilityElement = true
        accessibilityTraits = .button
        picture.contentMode = .center
        picture.frame = contentView.bounds
        picture.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        contentView.addSubview(picture)
        contentView.layer.cornerRadius = 8
    }
    func show(_ emoji: String, _ renderer: EmojiRenderer) {
        guard accessibilityLabel != emoji || picture.image == nil else { return }
        accessibilityLabel = emoji
        picture.image = renderer.image(for: emoji)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override var isHighlighted: Bool { didSet { contentView.backgroundColor = isHighlighted ? KeyboardColors.pressed : .clear } }
}

private final class EmojiHeader: UICollectionReusableView {
    let label = UILabel()
    override init(frame: CGRect) {
        super.init(frame: frame)
        label.font = .systemFont(ofSize: 11, weight: .medium)
        label.textColor = KeyboardColors.secondaryText
        label.frame = bounds.insetBy(dx: 12, dy: 0)
        label.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        label.accessibilityTraits = .header
        addSubview(label)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}
