import UIKit

/// The Shortcuts page: the list in the order of the buttons, and the form that adds, edits and
/// deletes one.
final class ShortcutsPage: UINavigationController {
    let list: ShortcutsList

    /// Tests set another day.
    static var now: () -> Date = { Date() }
    init(shortcuts: Shortcuts) {
        list = ShortcutsList(shortcuts: shortcuts)
        super.init(rootViewController: list)
        MyWordsStyle.apply(to: self)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

final class ShortcutsList: UITableViewController {
    private let shortcuts: Shortcuts
    private lazy var add = UIBarButtonItem(title: "Add", primaryAction: UIAction { [weak self] _ in self?.open(nil) })

    init(shortcuts: Shortcuts) {
        self.shortcuts = shortcuts
        super.init(style: .insetGrouped)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Shortcuts"
        view.accessibilityIdentifier = "shortcuts-page"
        tableView.backgroundColor = AppTheme.background
        tableView.separatorColor = AppTheme.line
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "shortcut")
        // Always, for the handles that change the order.
        tableView.isEditing = true
        tableView.allowsSelectionDuringEditing = true
        let back = UIBarButtonItem(image: UIImage(systemName: "chevron.left"), primaryAction: UIAction { [weak self] _ in self?.dismiss(animated: true) })
        back.accessibilityLabel = "Back"
        back.accessibilityIdentifier = "shortcuts-back"
        navigationItem.leftBarButtonItem = back
        add.style = .done
        add.accessibilityIdentifier = "shortcuts-add"
        navigationItem.rightBarButtonItem = add
        reload()
        // The dates are for today.
        NotificationCenter.default.addObserver(self, selector: #selector(reload), name: UIApplication.willEnterForegroundNotification, object: nil)
    }

    @objc func reload() {
        shortcuts.load(now: ShortcutsPage.now())
        add.isEnabled = shortcuts.problem != .newer
        if shortcuts.problem == .newer {
            let update = UILabel()
            update.text = Shortcuts.message(.newer)
            update.font = MyWordsStyle.font(17)
            update.adjustsFontForContentSizeCategory = true
            update.textColor = AppTheme.ink
            update.textAlignment = .center
            update.numberOfLines = 0
            update.accessibilityIdentifier = "shortcuts-message"
            tableView.backgroundView = update
        } else {
            tableView.backgroundView = nil
        }
        tableView.reloadData()
    }

    private func open(_ place: Int?) {
        guard presentedViewController == nil, shortcuts.problem != .newer else { return }
        let form = ShortcutForm(shortcuts: shortcuts, place: place) { [weak self] in self?.reload() }
        let page = UINavigationController(rootViewController: form)
        MyWordsStyle.apply(to: page)
        // Cancel closes it, not a swipe that loses what was typed.
        page.isModalInPresentation = true
        present(page, animated: true)
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { shortcuts.entries.count }
    override func tableView(_ tableView: UITableView, cellForRowAt index: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "shortcut", for: index), entry = shortcuts.entries[index.row]
        var text = UIListContentConfiguration.subtitleCell()
        text.text = entry.item.label
        text.textProperties.font = MyWordsStyle.font(17)
        text.textProperties.color = AppTheme.ink
        text.secondaryText = entry.now ?? Shortcuts.message(.newer)
        text.secondaryTextProperties.font = MyWordsStyle.font(14, .subheadline)
        text.secondaryTextProperties.color = entry.now == nil ? AppTheme.warning : AppTheme.muted
        text.secondaryTextProperties.numberOfLines = 2
        text.textToSecondaryTextVerticalPadding = 3
        text.directionalLayoutMargins.top = 12
        text.directionalLayoutMargins.bottom = 12
        cell.contentConfiguration = text
        cell.accessibilityTraits = .button
        var background = UIBackgroundConfiguration.listGroupedCell()
        background.backgroundColor = AppTheme.surface
        cell.backgroundConfiguration = background
        return cell
    }
    override func tableView(_ tableView: UITableView, didSelectRowAt index: IndexPath) {
        tableView.deselectRow(at: index, animated: true)
        open(index.row)
    }
    override func tableView(_ tableView: UITableView, editingStyleForRowAt index: IndexPath) -> UITableViewCell.EditingStyle { .none }
    override func tableView(_ tableView: UITableView, shouldIndentWhileEditingRowAt index: IndexPath) -> Bool { false }
    override func tableView(_ tableView: UITableView, canMoveRowAt index: IndexPath) -> Bool { shortcuts.entries.count > 1 }
    override func tableView(_ tableView: UITableView, moveRowAt from: IndexPath, to: IndexPath) {
        guard from != to, let problem = shortcuts.change(.move(from: from.row, to: to.row), now: ShortcutsPage.now()) else { return }
        let alert = UIAlertController(title: Shortcuts.message(problem), message: nil, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
        // The table is still finishing the move.
        DispatchQueue.main.async { [weak self] in self?.reload() }
    }
}

/// Add or Edit: a label, and a text or a date.
final class ShortcutForm: UIViewController, UITextFieldDelegate, UITextViewDelegate {
    private enum Kind: Int { case text, nepaliDate, englishDate }
    private let shortcuts: Shortcuts
    private let place: Int?
    private let entry: Shortcuts.Item?
    private let onClose: () -> Void
    private let formats = Shortcuts.dateFormats(now: ShortcutsPage.now())
    private let label = UITextField()
    private let text = UITextView()
    private let kinds = UISegmentedControl(items: ["Text", "Nepali date", "English date"])
    private let message = UILabel()
    private var textCard: UIView!
    private let formatCard = MyWordsStyle.card([])
    /// The kind of a date saved earlier.
    private var savedKind: Kind?
    /// The format chosen for each calendar.
    private var chosen: [Kind: String] = [:]
    private var kind: Kind { Kind(rawValue: kinds.selectedSegmentIndex) ?? .text }
    private static let labels: [Kind: String] = [.nepaliDate: "मिति", .englishDate: "Date"]

    init(shortcuts: Shortcuts, place: Int?, onClose: @escaping () -> Void) {
        self.shortcuts = shortcuts
        self.place = place
        entry = place.map { shortcuts.entries[$0].item }
        self.onClose = onClose
        super.init(nibName: nil, bundle: nil)
        for kind in [Kind.nepaliDate, .englishDate] { chosen[kind] = choices(kind).first?.name }
        kinds.selectedSegmentIndex = Kind.text.rawValue
        label.text = entry?.label
        switch entry?.content {
        case .text(let saved): text.text = saved
        case .date(let format):
            let kind = formats.first { $0.name == format }?.nepali == false ? Kind.englishDate : .nepaliDate
            chosen[kind] = format
            savedKind = kind
            kinds.selectedSegmentIndex = kind.rawValue
        case nil: break
        }
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    private func choices(_ kind: Kind) -> [Shortcuts.DateFormat] { kind == .text ? [] : formats.filter { $0.nepali == (kind == .nepaliDate) } }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = entry == nil ? "Add" : "Edit"
        view.backgroundColor = AppTheme.background
        view.accessibilityIdentifier = "shortcuts-form"
        let cancel = UIBarButtonItem(title: "Cancel", primaryAction: UIAction { [weak self] _ in self?.close() })
        cancel.accessibilityIdentifier = "shortcuts-cancel"
        navigationItem.leftBarButtonItem = cancel
        let save = UIBarButtonItem(title: "Save", primaryAction: UIAction { [weak self] _ in self?.savePressed() })
        save.style = .done
        save.accessibilityIdentifier = "shortcuts-save"
        navigationItem.rightBarButtonItem = save

        label.returnKeyType = .next
        label.delegate = self
        label.heightAnchor.constraint(greaterThanOrEqualToConstant: 54).isActive = true
        label.adjustsFontForContentSizeCategory = true
        label.addAction(UIAction { [weak self] _ in self?.message.isHidden = true }, for: .editingChanged)
        text.returnKeyType = .done
        text.delegate = self
        text.isScrollEnabled = false
        text.backgroundColor = .clear
        text.textContainerInset = UIEdgeInsets(top: 16, left: 0, bottom: 16, right: 0)
        text.textContainer.lineFragmentPadding = 0
        text.adjustsFontForContentSizeCategory = true
        text.autocapitalizationType = .none
        text.autocorrectionType = .no
        text.spellCheckingType = .no
        text.smartQuotesType = .no
        text.smartDashesType = .no
        text.keyboardAppearance = .default
        text.accessibilityLabel = "Text"
        text.accessibilityIdentifier = "shortcuts-text"
        text.font = MyWordsStyle.font(18)
        text.textColor = AppTheme.ink
        label.font = MyWordsStyle.font(18)
        label.textColor = AppTheme.ink
        label.autocorrectionType = .no
        label.spellCheckingType = .no
        label.keyboardAppearance = .default
        label.accessibilityLabel = "Label"
        label.accessibilityIdentifier = "shortcuts-label"
        textCard = MyWordsStyle.card([row("Text", text)])

        kinds.accessibilityIdentifier = "shortcuts-kind"
        kinds.backgroundColor = AppTheme.surface
        kinds.apportionsSegmentWidthsByContent = true
        kinds.addAction(UIAction { [weak self] _ in self?.kindChanged() }, for: .valueChanged)
        kinds.heightAnchor.constraint(equalToConstant: 44).isActive = true

        message.font = MyWordsStyle.font(15, .subheadline)
        message.adjustsFontForContentSizeCategory = true
        message.textColor = AppTheme.warning
        message.numberOfLines = 0
        message.isHidden = true
        message.accessibilityIdentifier = "shortcuts-message"

        let content = UIStackView(arrangedSubviews: [MyWordsStyle.card([row("Label", label)]), kinds, textCard, formatCard, message])
        if entry != nil { content.addArrangedSubview(MyWordsStyle.card([deleteButton()])) }
        content.axis = .vertical
        content.spacing = 20
        content.translatesAutoresizingMaskIntoConstraints = false
        let scroll = UIScrollView()
        scroll.keyboardDismissMode = .interactive
        scroll.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scroll)
        scroll.addSubview(content)
        NSLayoutConstraint.activate([
            scroll.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor),
            scroll.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scroll.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor),
            content.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor, constant: 20),
            content.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor, constant: -20),
            content.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 12),
            content.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -20),
            content.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor, constant: -40)
        ])
        showKind()
    }
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if entry == nil, !text.isFirstResponder { label.becomeFirstResponder() }
    }

    /// The name of a field above it, so that a long text has the whole width.
    private func row(_ name: String, _ field: UIView) -> UIView {
        let title = UILabel()
        title.text = name
        title.font = MyWordsStyle.font(13, .footnote)
        title.adjustsFontForContentSizeCategory = true
        title.textColor = AppTheme.muted
        title.isAccessibilityElement = false
        let row = UIStackView(arrangedSubviews: [title, field])
        row.axis = .vertical
        row.isLayoutMarginsRelativeArrangement = true
        row.layoutMargins = UIEdgeInsets(top: 12, left: 16, bottom: 0, right: 16)
        return row
    }
    private func deleteButton() -> UIButton {
        var style = UIButton.Configuration.plain()
        var title = AttributedString("Delete")
        title.font = MyWordsStyle.font(16)
        style.attributedTitle = title
        style.baseForegroundColor = MyWordsStyle.delete
        let button = UIButton(configuration: style, primaryAction: UIAction { [weak self] _ in self?.askToDelete() })
        button.accessibilityIdentifier = "shortcuts-delete"
        button.heightAnchor.constraint(greaterThanOrEqualToConstant: 52).isActive = true
        return button
    }

    private func kindChanged() {
        // A new date starts with a label. A name of the person's own stays, and so does a saved one.
        let typed = (label.text ?? "").trimmingCharacters(in: .whitespaces)
        if entry == nil, typed.isEmpty || Self.labels.values.contains(typed) { label.text = Self.labels[kind] }
        if kind != .text { view.endEditing(true) }
        message.isHidden = true
        showKind()
    }
    private func showKind() {
        textCard.isHidden = kind != .text
        formatCard.isHidden = kind == .text
        formatCard.arrangedSubviews.forEach { $0.removeFromSuperview() }
        for format in choices(kind) {
            if !formatCard.arrangedSubviews.isEmpty {
                let line = UIView()
                line.backgroundColor = AppTheme.line
                line.heightAnchor.constraint(equalToConstant: 1).isActive = true
                formatCard.addArrangedSubview(line)
            }
            formatCard.addArrangedSubview(formatButton(format))
        }
        if choices(kind).contains(where: { $0.now == nil }) {
            formatCard.isHidden = true
            tell(.newer)
            // A new one would type nothing. One saved earlier can still get another label.
            navigationItem.rightBarButtonItem?.isEnabled = kind == savedKind
        } else {
            navigationItem.rightBarButtonItem?.isEnabled = true
        }
    }
    private func formatButton(_ format: Shortcuts.DateFormat) -> UIButton {
        let selected = chosen[kind] == format.name
        var style = UIButton.Configuration.plain()
        var title = AttributedString(format.now ?? "")
        title.font = MyWordsStyle.font(17)
        style.attributedTitle = title
        style.baseForegroundColor = AppTheme.ink
        // Clear where it is not chosen, so that every date starts at the same place.
        style.image = UIImage(systemName: "checkmark", withConfiguration: UIImage.SymbolConfiguration(textStyle: .subheadline))
        style.imageColorTransformer = UIConfigurationColorTransformer { _ in selected ? AppTheme.accent : .clear }
        style.imagePadding = 10
        style.contentInsets = NSDirectionalEdgeInsets(top: 10, leading: 14, bottom: 10, trailing: 14)
        let button = UIButton(configuration: style, primaryAction: UIAction { [weak self] _ in
            guard let self else { return }
            self.chosen[self.kind] = format.name
            self.message.isHidden = true
            self.showKind()
            UIAccessibility.post(notification: .layoutChanged, argument: self.formatCard.arrangedSubviews.first { $0.accessibilityIdentifier == "shortcuts-\(format.name)" })
        })
        button.contentHorizontalAlignment = .leading
        button.accessibilityIdentifier = "shortcuts-\(format.name)"
        button.accessibilityTraits = selected ? [.button, .selected] : .button
        button.heightAnchor.constraint(greaterThanOrEqualToConstant: 50).isActive = true
        return button
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        if kind == .text { text.becomeFirstResponder() } else { view.endEditing(true) }
        return false
    }
    func textView(_ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText value: String) -> Bool {
        guard value == "\n" else { return true }
        textView.resignFirstResponder()
        return false
    }
    func textViewDidChange(_ textView: UITextView) { message.isHidden = true }

    private func savePressed() {
        let content = kind == .text ? Shortcuts.Content.text(text.text) : .date(chosen[kind] ?? "")
        let item = Shortcuts.Item(label: label.text ?? "", content: content)
        if let problem = shortcuts.change(place.map { .replace($0, item) } ?? .add(item), now: ShortcutsPage.now()) { tell(problem) } else { close() }
    }
    private func askToDelete() {
        guard let entry, let place else { return }
        view.endEditing(true)
        let alert = UIAlertController(title: "Delete \(entry.label)?", message: nil, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(UIAlertAction(title: "Delete", style: .destructive) { [weak self] _ in
            guard let self else { return }
            if let problem = self.shortcuts.change(.remove(place), now: ShortcutsPage.now()) { self.tell(problem) } else { self.close() }
        })
        present(alert, animated: true)
    }
    private func tell(_ problem: Shortcuts.Problem) {
        message.text = Shortcuts.message(problem)
        message.isHidden = false
        UIAccessibility.post(notification: .announcement, argument: message.text)
    }
    private func close() {
        view.endEditing(true)
        let done = onClose
        dismiss(animated: true) { done() }
    }
}
