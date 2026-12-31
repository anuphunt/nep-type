import UIKit
#if !NEPTYPE_CONTAINER_TEST
import StoreKit
#endif

/// Decides when to ask for an App Store rating. Keeps counts and dates on this
/// device, never any text. Apple decides whether its prompt appears and does not
/// say, so every request counts as one that was seen.
final class ReviewRequest {
    static let firstSuccesses = 2
    static let maximumRequests = 3
    static let daysBetweenRequests = 120.0
    static let daysAfterProblem = 30.0
    /// Rating by hand, from a tap. The system prompt must never be tied to a button.
    static let storeURL = URL(string: "https://apps.apple.com/app/id6829130224?action=write-review")!

    private static let successesKey = "neptype.review.successes"
    private static let requestsKey = "neptype.review.requests"
    private static let requestedAtKey = "neptype.review.requestedAt"
    private static let versionKey = "neptype.review.requestedVersion"
    private static let ratedKey = "neptype.review.openedStore"
    private static let problemAtKey = "neptype.review.problemAt"
    /// Earlier builds asked once, right after setup, and did not keep the date.
    private static let afterSetupKey = "neptype.keyboardSetup.reviewRequested"

    private let defaults: UserDefaults
    private let version: String
    private let now: () -> Date

    init(defaults: UserDefaults = .standard,
         version: String = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "",
         now: @escaping () -> Date = Date.init) {
        self.defaults = defaults
        self.version = version
        self.now = now
        if defaults.bool(forKey: Self.afterSetupKey), requests == 0 {
            defaults.set(1, forKey: Self.requestsKey)
            defaults.set(now(), forKey: Self.requestedAtKey)
        }
    }

    private var requests: Int { defaults.integer(forKey: Self.requestsKey) }
    private func days(since key: String) -> Double {
        guard let date = defaults.object(forKey: key) as? Date else { return .infinity }
        return now().timeIntervalSince(date) / 86_400
    }

    /// The person copied or shared Nepali that they typed.
    func recordSuccess() {
        defaults.set(defaults.integer(forKey: Self.successesKey) + 1, forKey: Self.successesKey)
    }
    /// They went to the store themselves, so there is nothing left to ask.
    func recordStoreOpened() { defaults.set(true, forKey: Self.ratedKey) }
    func recordProblem() { defaults.set(now(), forKey: Self.problemAtKey) }

    /// True when a request may be made now, and counts it. `visits` includes this one.
    func claim(visits: Int) -> Bool {
        guard visits >= 2, !defaults.bool(forKey: Self.ratedKey), requests < Self.maximumRequests,
              defaults.integer(forKey: Self.successesKey) >= (requests == 0 ? Self.firstSuccesses : 1),
              days(since: Self.requestedAtKey) >= Self.daysBetweenRequests,
              days(since: Self.problemAtKey) >= Self.daysAfterProblem,
              defaults.string(forKey: Self.versionKey) != version else { return false }
        defaults.set(requests + 1, forKey: Self.requestsKey)
        defaults.set(now(), forKey: Self.requestedAtKey)
        defaults.set(version, forKey: Self.versionKey)
        defaults.set(0, forKey: Self.successesKey)
        return true
    }

    @MainActor static func showSystemPrompt(in scene: UIWindowScene) {
        #if !NEPTYPE_CONTAINER_TEST
        AppStore.requestReview(in: scene)
        #endif
    }
}

/// Settings rows: My words, rate the app in the App Store, or report a problem.
final class FeedbackPanel: UIStackView {
    init(shortcuts: @escaping () -> Void, myWords: @escaping () -> Void, rate: @escaping () -> Void, report: @escaping () -> Void) {
        super.init(frame: .zero)
        axis = .vertical
        backgroundColor = Graphite.surface
        layer.cornerRadius = 9
        layer.borderWidth = 1
        layer.borderColor = Graphite.line.cgColor
        clipsToBounds = true
        accessibilityIdentifier = "feedback-panel"
        func line() -> UIView {
            let line = UIView()
            line.backgroundColor = Graphite.line
            line.heightAnchor.constraint(equalToConstant: 1).isActive = true
            return line
        }
        addArrangedSubview(Self.row("Shortcuts", nil, symbol: "text.cursor", leaves: false, hint: nil, id: "shortcuts-row", action: shortcuts))
        addArrangedSubview(line())
        addArrangedSubview(Self.row("My words", nil, symbol: "book.closed", leaves: false, hint: nil, id: "my-words-row", action: myWords))
        addArrangedSubview(line())
        addArrangedSubview(Self.row("Rate NepType", "A rating helps other Nepali speakers find it.", symbol: "star", leaves: true,
                                    hint: "Opens the App Store.", id: "rate-neptype", action: rate))
        addArrangedSubview(line())
        addArrangedSubview(Self.row("Report a typing problem", "Tell us about a wrong word.", symbol: "flag", leaves: false,
                                    hint: "Opens a form.", id: "report-problem", action: report))
    }
    required init(coder: NSCoder) { fatalError("Use init(shortcuts:myWords:rate:report:)") }

    private static func row(_ title: String, _ detail: String?, symbol: String, leaves: Bool, hint: String?, id: String, action: @escaping () -> Void) -> UIButton {
        func font(_ style: UIFont.TextStyle, _ size: CGFloat, _ weight: UIFont.Weight, _ color: UIColor) -> UIConfigurationTextAttributesTransformer {
            UIConfigurationTextAttributesTransformer { attributes in
                var changed = attributes
                changed.font = UIFontMetrics(forTextStyle: style).scaledFont(for: .systemFont(ofSize: size, weight: weight))
                changed.foregroundColor = color
                return changed
            }
        }
        var style = UIButton.Configuration.plain()
        style.title = title
        style.subtitle = detail
        style.titlePadding = 3
        style.titleAlignment = .leading
        style.baseForegroundColor = Graphite.accent
        style.background.cornerRadius = 0
        style.contentInsets = NSDirectionalEdgeInsets(top: 10, leading: 50, bottom: 10, trailing: 44)
        style.titleTextAttributesTransformer = font(.subheadline, 15, .medium, Graphite.ink)
        style.subtitleTextAttributesTransformer = font(.caption1, 12, .regular, Graphite.muted)
        let button = UIButton(configuration: style, primaryAction: UIAction { _ in action() })
        button.contentHorizontalAlignment = .leading
        button.accessibilityIdentifier = id
        button.accessibilityLabel = title
        button.accessibilityHint = hint
        let arrow = UIImageView(image: UIImage(systemName: leaves ? "arrow.up.right" : "chevron.right", withConfiguration: UIImage.SymbolConfiguration(textStyle: .footnote)))
        arrow.tintColor = Graphite.muted
        // Centred in its own column: symbols differ in width, and the titles must line up.
        let icon = UIImageView(image: UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(textStyle: .body)))
        icon.tintColor = Graphite.accent
        for image in [icon, arrow] {
            image.translatesAutoresizingMaskIntoConstraints = false
            button.addSubview(image)
        }
        NSLayoutConstraint.activate([
            button.heightAnchor.constraint(greaterThanOrEqualToConstant: 60),
            icon.centerXAnchor.constraint(equalTo: button.leadingAnchor, constant: 26),
            icon.centerYAnchor.constraint(equalTo: button.centerYAnchor),
            arrow.trailingAnchor.constraint(equalTo: button.trailingAnchor, constant: -14),
            arrow.centerYAnchor.constraint(equalTo: button.centerYAnchor)
        ])
        return button
    }
}
