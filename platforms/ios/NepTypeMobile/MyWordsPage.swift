import UIKit

/// The My words page: the list, and the form that adds, edits and deletes a word.
final class MyWordsPage: UINavigationController {
    let list: MyWordsList

    init(words: MyWords, language: TypingLanguage, onChange: @escaping () -> Void) {
        list = MyWordsList(words: words, language: language, onChange: onChange)
        super.init(rootViewController: list)
        MyWordsStyle.apply(to: self)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

/// Also the look of the Shortcuts page.
@MainActor enum MyWordsStyle {
    /// The red used for destructive actions, readable on both appearances.
    static var delete: UIColor {
        UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor(red: 1, green: 122/255, blue: 112/255, alpha: 1)
                : AppTheme.palette(traits).crimson
        }
    }

    static func apply(to page: UINavigationController) {
        page.modalPresentationStyle = .pageSheet
        let bar = UINavigationBarAppearance()
        bar.configureWithOpaqueBackground()
        bar.backgroundColor = AppTheme.background
        bar.shadowColor = .clear
        bar.titleTextAttributes = [.foregroundColor: AppTheme.ink]
        page.navigationBar.standardAppearance = bar
        page.navigationBar.scrollEdgeAppearance = bar
        page.navigationBar.compactAppearance = bar
        page.navigationBar.tintColor = AppTheme.ink
    }
    static func font(_ size: CGFloat, _ style: UIFont.TextStyle = .body, _ weight: UIFont.Weight = .regular) -> UIFont {
        UIFontMetrics(forTextStyle: style).scaledFont(for: .systemFont(ofSize: size, weight: weight))
    }
    static func card(_ views: [UIView]) -> UIStackView {
        let card = UIStackView(arrangedSubviews: views)
        card.axis = .vertical
        card.backgroundColor = AppTheme.surface
        card.layer.cornerRadius = 9
        card.themedBorder(AppTheme.line, width: 1)
        card.clipsToBounds = true
        return card
    }
}

final class MyWordsList: UITableViewController {
    private let words: MyWords
    private let language: TypingLanguage
    private let onChange: () -> Void
    private lazy var add = UIBarButtonItem(title: "Add", primaryAction: UIAction { [weak self] _ in self?.open(nil) })

    init(words: MyWords, language: TypingLanguage, onChange: @escaping () -> Void) {
        self.words = words
        self.language = language
        self.onChange = onChange
        super.init(style: .insetGrouped)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "My words"
        view.accessibilityIdentifier = "my-words"
        tableView.backgroundColor = AppTheme.background
        tableView.separatorColor = AppTheme.line
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "word")
        let back = UIBarButtonItem(image: UIImage(systemName: "chevron.left"), primaryAction: UIAction { [weak self] _ in self?.dismiss(animated: true) })
        back.accessibilityLabel = "Back"
        back.accessibilityIdentifier = "my-words-back"
        navigationItem.leftBarButtonItem = back
        add.style = .done
        add.accessibilityIdentifier = "my-words-add"
        navigationItem.rightBarButtonItem = add
        reload()
    }

    /// Reads the list again: a word may have been saved from the keyboard.
    func reload() {
        if words.load() { onChange() }
        add.isEnabled = words.problem != .newer
        if words.problem == .newer {
            let update = UILabel()
            update.text = MyWords.message(.newer)
            update.font = MyWordsStyle.font(17)
            update.adjustsFontForContentSizeCategory = true
            update.textColor = AppTheme.ink
            update.textAlignment = .center
            update.numberOfLines = 0
            update.accessibilityIdentifier = "my-words-message"
            tableView.backgroundView = update
        } else {
            tableView.backgroundView = nil
        }
        tableView.reloadData()
    }

    /// The entry saved for `roman`, or a new word with it filled in.
    func open(spelling roman: String) {
        if let entry = words.entries.first(where: { $0.roman == roman.lowercased() }) { open(entry) } else { open(nil, roman: roman) }
    }
    /// The form that is open now, if any.
    var form: MyWordForm? { (presentedViewController as? UINavigationController)?.viewControllers.first as? MyWordForm }

    private func open(_ entry: MyWords.Entry?, roman: String = "") {
        guard presentedViewController == nil, words.problem != .newer else { return }
        let form = MyWordForm(words: words, language: language, entry: entry, roman: roman) { [weak self] changed in
            if changed { self?.onChange() }
            self?.reload()
        }
        let page = UINavigationController(rootViewController: form)
        MyWordsStyle.apply(to: page)
        // Cancel closes it, not a swipe that loses what was typed.
        page.isModalInPresentation = true
        present(page, animated: true)
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { words.entries.count }
    override func tableView(_ tableView: UITableView, cellForRowAt index: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "word", for: index), entry = words.entries[index.row]
        var text = UIListContentConfiguration.valueCell()
        text.text = entry.roman
        text.textProperties.font = MyWordsStyle.font(15, .subheadline)
        text.textProperties.color = AppTheme.muted
        text.secondaryText = entry.word
        text.secondaryTextProperties.font = MyWordsStyle.font(17)
        text.secondaryTextProperties.color = AppTheme.ink
        text.directionalLayoutMargins.top = 16
        text.directionalLayoutMargins.bottom = 16
        cell.contentConfiguration = text
        cell.accessibilityTraits = .button
        var background = UIBackgroundConfiguration.listGroupedCell()
        background.backgroundColor = AppTheme.surface
        cell.backgroundConfiguration = background
        return cell
    }
    override func tableView(_ tableView: UITableView, didSelectRowAt index: IndexPath) {
        tableView.deselectRow(at: index, animated: true)
        open(words.entries[index.row])
    }
}

/// Add or Edit. The suggestions for the spelling fill in the word.
final class MyWordForm: UIViewController, UITextFieldDelegate {
    private let words: MyWords
    private let entry: MyWords.Entry?
    private let onClose: (_ changed: Bool) -> Void
    private let roman = UITextField()
    private let word = UITextField()
    private let message = UILabel()
    private let choices = UIStackView()
    private let choiceScroll = UIScrollView()
    private var rows: [UIStackView] = []
    private var composer = Composer()
    private var lookup = 0
    private static let queue = DispatchQueue(label: "app.neptype.mywords", qos: .userInitiated)
    private lazy var save = UIBarButtonItem(title: "Save", primaryAction: UIAction { [weak self] _ in self?.savePressed() })

    init(words: MyWords, language: TypingLanguage, entry: MyWords.Entry?, roman spelling: String, onClose: @escaping (Bool) -> Void) {
        self.words = words
        self.entry = entry
        self.onClose = onClose
        super.init(nibName: nil, bundle: nil)
        composer.setLanguage(language)
        roman.text = entry?.roman ?? spelling
        word.text = entry?.word
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// Something typed here would be lost if it closed.
    var hasChanges: Bool { (word.text ?? "") != (entry?.word ?? "") || (entry != nil && roman.text != entry?.roman) }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = entry == nil ? "Add" : "Edit"
        view.backgroundColor = AppTheme.background
        view.accessibilityIdentifier = "my-words-form"
        let cancel = UIBarButtonItem(title: "Cancel", primaryAction: UIAction { [weak self] _ in self?.close(changed: false) })
        cancel.accessibilityIdentifier = "my-words-cancel"
        navigationItem.leftBarButtonItem = cancel
        save.style = .done
        save.accessibilityIdentifier = "my-words-save"
        navigationItem.rightBarButtonItem = save

        // Plain letters here, also when NepType is the keyboard (KeyboardViewController.romanInputContentType).
        roman.textContentType = UITextContentType(rawValue: "app.neptype.roman-input")
        roman.returnKeyType = .next
        word.returnKeyType = .done
        let line = UIView()
        line.backgroundColor = AppTheme.line
        line.heightAnchor.constraint(equalToConstant: 1).isActive = true
        let card = MyWordsStyle.card([row("Roman", roman, id: "my-words-roman"), line, row("Word", word, id: "my-words-word")])

        choices.spacing = 8
        choices.translatesAutoresizingMaskIntoConstraints = false
        choiceScroll.showsHorizontalScrollIndicator = false
        choiceScroll.accessibilityIdentifier = "my-words-choices"
        choiceScroll.isHidden = true
        choiceScroll.addSubview(choices)
        NSLayoutConstraint.activate([
            choices.leadingAnchor.constraint(equalTo: choiceScroll.contentLayoutGuide.leadingAnchor),
            choices.trailingAnchor.constraint(equalTo: choiceScroll.contentLayoutGuide.trailingAnchor),
            choices.topAnchor.constraint(equalTo: choiceScroll.contentLayoutGuide.topAnchor),
            choices.bottomAnchor.constraint(equalTo: choiceScroll.contentLayoutGuide.bottomAnchor),
            choices.heightAnchor.constraint(equalTo: choiceScroll.frameLayoutGuide.heightAnchor)
        ])
        message.font = MyWordsStyle.font(15, .subheadline)
        message.adjustsFontForContentSizeCategory = true
        message.textColor = AppTheme.warning
        message.numberOfLines = 0
        message.isHidden = true
        message.accessibilityIdentifier = "my-words-message"

        let content = UIStackView(arrangedSubviews: [card, choiceScroll, message])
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
        stackRows()
        updateSave()
        if entry == nil { showChoices() }
    }
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if entry == nil, !roman.isFirstResponder, !word.isFirstResponder { (roman.text?.isEmpty == false ? word : roman).becomeFirstResponder() }
    }
    override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        stackRows()
    }
    /// At the largest text sizes the name of a field goes above it.
    private func stackRows() {
        let tall = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
        for row in rows {
            row.axis = tall ? .vertical : .horizontal
            row.alignment = tall ? .fill : .center
            row.layoutMargins = UIEdgeInsets(top: tall ? 8 : 0, left: 16, bottom: 0, right: 16)
        }
    }

    private func row(_ name: String, _ field: UITextField, id: String) -> UIView {
        let label = UILabel()
        label.text = name
        label.font = MyWordsStyle.font(15, .subheadline)
        label.adjustsFontForContentSizeCategory = true
        label.textColor = AppTheme.muted
        label.isAccessibilityElement = false
        let width = label.widthAnchor.constraint(greaterThanOrEqualToConstant: 72)
        width.isActive = true
        label.setContentHuggingPriority(.required, for: .horizontal)
        label.setContentCompressionResistancePriority(.required, for: .horizontal)
        field.font = MyWordsStyle.font(18)
        field.adjustsFontForContentSizeCategory = true
        field.textColor = AppTheme.ink
        field.autocapitalizationType = .none
        field.autocorrectionType = .no
        field.spellCheckingType = .no
        field.smartQuotesType = .no
        field.smartDashesType = .no
        field.keyboardAppearance = .default
        field.delegate = self
        field.accessibilityLabel = name
        field.accessibilityIdentifier = id
        field.heightAnchor.constraint(greaterThanOrEqualToConstant: 54).isActive = true
        field.addAction(UIAction { [weak self, weak field] _ in
            guard let self else { return }
            self.message.isHidden = true
            self.updateSave()
            if field === self.roman { self.showChoices() }
        }, for: .editingChanged)
        let row = UIStackView(arrangedSubviews: [label, field])
        row.isLayoutMarginsRelativeArrangement = true
        rows.append(row)
        return row
    }
    private func deleteButton() -> UIButton {
        var style = UIButton.Configuration.plain()
        var title = AttributedString("Delete")
        title.font = MyWordsStyle.font(16)
        style.attributedTitle = title
        style.baseForegroundColor = MyWordsStyle.delete
        let button = UIButton(configuration: style, primaryAction: UIAction { [weak self] _ in self?.askToDelete() })
        button.accessibilityIdentifier = "my-words-delete"
        button.heightAnchor.constraint(greaterThanOrEqualToConstant: 52).isActive = true
        return button
    }

    /// The engine's suggestions for the spelling, without saved words, then the letters as typed.
    private func showChoices() {
        lookup += 1
        let current = lookup, letters = (roman.text ?? "").trimmingCharacters(in: .whitespaces)
        guard !letters.isEmpty, letters.count <= 64, letters.allSatisfy({ $0.isASCII && $0.isLetter }) else { show([]); return }
        composer.setSource(letters)
        let copy = composer.detached()
        Self.queue.async { [weak self] in
            let found = (copy.suggestions(at: 0)?.choices ?? []).filter { $0 != letters && $0.count <= 64 } + [letters]
            DispatchQueue.main.async {
                guard let self, self.lookup == current else { return }
                self.show(found)
            }
        }
    }
    private func show(_ values: [String]) {
        choices.arrangedSubviews.forEach { $0.removeFromSuperview() }
        for value in values {
            var style = UIButton.Configuration.plain()
            var title = AttributedString(value)
            title.font = MyWordsStyle.font(17)
            style.attributedTitle = title
            style.baseForegroundColor = AppTheme.ink
            style.background.backgroundColor = AppTheme.surface
            style.background.cornerRadius = 9
            style.background.strokeColor = AppTheme.line
            style.background.strokeWidth = 1
            style.contentInsets = NSDirectionalEdgeInsets(top: 8, leading: 14, bottom: 8, trailing: 14)
            let button = UIButton(configuration: style, primaryAction: UIAction { [weak self] _ in
                self?.word.text = value
                self?.message.isHidden = true
                self?.updateSave()
            })
            button.titleLabel?.numberOfLines = 1
            button.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
            button.widthAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
            choices.addArrangedSubview(button)
        }
        choiceScroll.contentOffset = .zero
        choiceScroll.isHidden = values.isEmpty
    }

    private func updateSave() {
        save.isEnabled = [roman, word].allSatisfy { !($0.text ?? "").trimmingCharacters(in: .whitespaces).isEmpty }
    }
    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        if textField === roman { word.becomeFirstResponder() } else if save.isEnabled { savePressed() }
        return false
    }

    private func savePressed(replacing: Bool = false) {
        let problem = words.change(removing: entry?.roman, saving: .init(roman: roman.text ?? "", word: word.text ?? ""), replacing: replacing)
        guard let problem else { close(changed: true); return }
        if case .exists(let present) = problem {
            ask("Replace \(present)?", "Replace", .default) { [weak self] in self?.savePressed(replacing: true) }
        } else { tell(problem) }
    }
    private func askToDelete() {
        guard let entry else { return }
        ask("Delete \(entry.roman)?", "Delete", .destructive) { [weak self] in
            guard let self else { return }
            if let problem = self.words.change(removing: entry.roman) { self.tell(problem) } else { self.close(changed: true) }
        }
    }
    private func ask(_ question: String, _ yes: String, _ style: UIAlertAction.Style, then: @escaping () -> Void) {
        view.endEditing(true)
        let alert = UIAlertController(title: question, message: nil, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(UIAlertAction(title: yes, style: style) { _ in then() })
        present(alert, animated: true)
    }
    private func tell(_ problem: MyWords.Problem) {
        message.text = MyWords.message(problem)
        message.isHidden = false
        UIAccessibility.post(notification: .announcement, argument: message.text)
    }
    private func close(changed: Bool) {
        view.endEditing(true)
        let done = onClose
        dismiss(animated: true) { done(changed) }
    }
}
