import UIKit

/// Asks Apple's public lookup service which NepType version is in the App Store, and decides
/// whether the home screen announces it. The request names only the app's bundle ID, and does
/// not depend on the usage switch. The keyboard never asks; it reads `UpdateNotice`.
final class UpdateCheck {
    /// The HTTP status and body, or 0 and nil when there was no answer.
    typealias Fetch = (@escaping (Int, Data?) -> Void) -> Void

    /// Fixed, so an answer can never choose where the button goes. Opens every country's store.
    static let storeURL = URL(string: "https://apps.apple.com/app/id6829130224")!
    static let secondsBetweenAnswers: TimeInterval = 24 * 60 * 60
    /// How long closing the banner hides a version that is still not installed.
    static let secondsUntilReminder: TimeInterval = 7 * 24 * 60 * 60

    private static let latestKey = "neptype.update.latest"
    private static let answeredAtKey = "neptype.update.answeredAt"
    private static let dismissedKey = "neptype.update.dismissed"
    private static let dismissedAtKey = "neptype.update.dismissedAt"
    private static let shownKey = "neptype.update.shown"

    var onChange: () -> Void = {}
    private let defaults: UserDefaults
    private let notice: UpdateNotice
    private let installed: String
    private let system: String
    private let now: () -> Date
    private let fetch: Fetch
    private let open: (URL) -> Void
    private let analytics: AppAnalytics
    private var asking = false

    init(defaults: UserDefaults = .standard, notice: UpdateNotice = UpdateNotice(),
         installed: String = UpdateNotice.installedVersion, system: String = UIDevice.current.systemVersion,
         now: @escaping () -> Date = Date.init, fetch: @escaping Fetch = UpdateCheck.lookUp,
         open: @escaping (URL) -> Void = { UIApplication.shared.open($0) }, analytics: AppAnalytics = .shared) {
        self.defaults = defaults
        self.notice = notice
        self.installed = installed
        self.system = system
        self.now = now
        self.fetch = fetch
        self.open = open
        self.analytics = analytics
        notice.save(available)
    }

    /// The version to announce: newer than this build, and not one closed in the last seven days.
    var available: String? {
        guard let latest = defaults.string(forKey: Self.latestKey), UpdateNotice.isNewer(latest, than: installed) else { return nil }
        if let dismissed = defaults.string(forKey: Self.dismissedKey), !UpdateNotice.isNewer(latest, than: dismissed),
           isWithin(Self.secondsUntilReminder, of: Self.dismissedAtKey) { return nil }
        return latest
    }

    /// A date in the future means the phone's clock was moved back, and does not count.
    private func isWithin(_ seconds: TimeInterval, of key: String) -> Bool {
        guard let date = defaults.object(forKey: key) as? Date else { return false }
        return (0..<seconds).contains(now().timeIntervalSince(date))
    }

    /// Called each time the app comes to the front. Asks again only a day after the last answer.
    func check() {
        // A reminder can have come due since the last visit, whether or not the store is asked.
        changed()
        guard !isWithin(Self.secondsBetweenAnswers, of: Self.answeredAtKey), !asking else { return }
        asking = true
        fetch { [weak self] status, body in
            DispatchQueue.main.async {
                guard let self else { return }
                self.asking = false
                // Anything but a readable answer changes nothing and is tried again on the next return.
                guard status == 200, let body, let answer = try? JSONDecoder().decode(Answer.self, from: body) else { return }
                self.defaults.set(self.now(), forKey: Self.answeredAtKey)
                let usable = answer.results.first.flatMap { app in
                    UpdateNotice.isNewer(app.minimumOsVersion ?? "", than: self.system) ? nil : app.version
                }
                self.defaults.set(usable, forKey: Self.latestKey)
                self.changed()
            }
        }
    }

    /// Hides the notice, in the app and the keyboard, for seven days or until a later version is in the store.
    func dismiss() {
        defaults.set(available, forKey: Self.dismissedKey)
        defaults.set(now(), forKey: Self.dismissedAtKey)
        changed()
    }

    func openStore() {
        analytics.capture(.updateBannerTapped)
        open(Self.storeURL)
    }

    /// Counts the banner once per version.
    func bannerShown() {
        guard let available, defaults.string(forKey: Self.shownKey) != available else { return }
        defaults.set(available, forKey: Self.shownKey)
        analytics.capture(.updateBannerShown)
    }

    private func changed() {
        notice.save(available)
        onChange()
    }

    private struct Answer: Decodable {
        struct App: Decodable { let version: String; let minimumOsVersion: String? }
        let results: [App]
    }

    /// Keeps no cookies and no cached answer.
    static func lookUp(_ done: @escaping (Int, Data?) -> Void) {
        #if NEPTYPE_CONTAINER_TEST
        done(0, nil)
        #else
        var address = URLComponents(string: "https://itunes.apple.com/lookup")!
        address.queryItems = [URLQueryItem(name: "bundleId", value: Bundle.main.bundleIdentifier)]
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 10
        configuration.httpShouldSetCookies = false
        configuration.httpCookieStorage = nil
        configuration.urlCache = nil
        let session = URLSession(configuration: configuration)
        session.dataTask(with: address.url!) { body, response, _ in
            done((response as? HTTPURLResponse)?.statusCode ?? 0, body)
        }.resume()
        session.finishTasksAndInvalidate()
        #endif
    }
}
