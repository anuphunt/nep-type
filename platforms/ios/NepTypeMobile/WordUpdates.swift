import BackgroundTasks
import UIKit

/// Fetches reviewed word fixes from neptype.com, about once a day. The engine checks each file's
/// signature and keeps it for the next start of the app and of the keyboard. Only the app does this:
/// the keyboard reads what was saved. The request says nothing about the person, the device or the app.
@MainActor final class WordUpdates {
    enum Result { case notDue, nothingNew, saved, failed }
    /// The engine's part. None of it loads the dictionary or settles the words in use.
    struct Engine: Sendable {
        var compatibility: @Sendable () -> Int = { EngineWords.compatibility }
        var wanted: @Sendable (Data, URL) -> Int? = { EngineWords.wanted($0, in: $1) }
        var save: @Sendable (Data, URL) -> EngineWords.Saved = { EngineWords.save($0, in: $1) }
    }
    /// The answer to a request, or nil when it is not a plain 200 or is larger than the limit.
    typealias Fetch = @Sendable (URL, Int) async -> Data?
    /// Asks iOS for time to go on after the app has left the screen. Gives what ends it.
    typealias KeepRunning = (_ expired: @escaping @MainActor () -> Void) -> @MainActor () -> Void

    static let shared = WordUpdates()
    /// The largest answers the engine reads.
    nonisolated static let mostLatestBytes = 1024, mostBytes = 2 * 1024 * 1024
    private static let hour: TimeInterval = 60 * 60, day = 24 * hour
    private static let succeededKey = "neptype.words.succeededAt", failedKey = "neptype.words.failedAt"
    nonisolated static let taskName = (Bundle.main.bundleIdentifier ?? "") + ".words"

    /// Where the keyboard looks too. Without one nothing is fetched.
    private let folder: URL?
    private let server: URL
    private let defaults: UserDefaults
    private let engine: Engine
    private let unprotect: @Sendable (String) -> Void
    private let fetch: Fetch
    private let now: () -> Date
    private let requestRun: @Sendable (Date) throws -> Void
    /// Asking iOS for a run can take long, so never on the main thread. One at a time: the last one counts.
    private let requests = DispatchQueue(label: "neptype.words.requests")
    private let keepRunning: KeepRunning
    private var running: Task<Void, Never>?
    /// Who waits for the running check. Nil when none runs.
    private var waiting: [(Result) -> Void]?

    init(folder: URL? = EngineWords.folder, server: URL = URL(string: "https://neptype.com")!, defaults: UserDefaults = .standard,
         engine: Engine = Engine(), unprotect: @escaping @Sendable (String) -> Void = WordUpdates.removeProtection, fetch: @escaping Fetch = WordUpdates.download, now: @escaping () -> Date = Date.init,
         requestRun: @escaping @Sendable (Date) throws -> Void = WordUpdates.askForRun, keepRunning: @escaping KeepRunning = WordUpdates.holdBackgroundTime) {
        self.folder = folder
        self.server = server
        self.defaults = defaults
        self.engine = engine
        self.unprotect = unprotect
        self.fetch = fetch
        self.now = now
        self.requestRun = requestRun
        self.keepRunning = keepRunning
    }

    // MARK: When to check

    /// When the last check stops counting: a day after a success, an hour after a failure. A time later
    /// than now comes from a clock that was wrong, and is not counted.
    private var dueDate: Date {
        let now = now()
        func end(_ key: String, _ span: TimeInterval) -> Date? {
            guard let date = defaults.object(forKey: key) as? Date, date <= now, now.timeIntervalSince(date) < span else { return nil }
            return date.addingTimeInterval(span)
        }
        return [end(Self.succeededKey, Self.day), end(Self.failedKey, Self.hour)].compactMap { $0 }.max() ?? now
    }
    private var isDue: Bool { dueDate <= now() }

    /// The app came to the front. Returns at once. A check that starts here may finish after the person leaves.
    func opened() {
        guard folder != nil, waiting == nil, isDue else { check(); return }
        var end: @MainActor () -> Void = {}
        end = keepRunning { [weak self] in self?.stop() }
        check { _ in end() }
    }

    /// iOS started the app for this, or woke it. Should iOS end it before the result is kept, the request
    /// made first still waits an hour, as after a failure.
    func runInBackground(_ done: @escaping (Result) -> Void) {
        guard folder != nil else { done(.notDue); return }
        ask(for: now().addingTimeInterval(Self.hour))
        check(done)
    }

    /// Checks if a check is due. A second caller waits for the running check and gets its result. Callers
    /// hear once iOS has the next request, as it may suspend the app right after.
    func check(_ done: @escaping (Result) -> Void = { _ in }) {
        guard let folder else { done(.notDue); return }
        if waiting != nil { waiting?.append(done); return }
        guard isDue else { ask(for: dueDate) { done(.notDue) }; return }
        waiting = [done]
        let engine = engine, unprotect = unprotect, fetch = fetch, server = server
        // Holds on to itself until the callers have heard.
        running = Task.detached { [self] in
            let result = await Self.look(in: folder, on: server, engine: engine, unprotect: unprotect, fetch: fetch)
            await ended(result)
        }
    }

    /// The time is up: the request is cancelled and the check has failed.
    func stop() {
        guard waiting != nil else { return }
        running?.cancel()
        finish(.failed)
    }

    private func ended(_ result: Result) {
        // One that was stopped is over already.
        guard !Task.isCancelled else { return }
        finish(result)
    }
    private func finish(_ result: Result) {
        let callers = waiting ?? []
        waiting = nil
        running = nil
        defaults.set(now(), forKey: result == .failed ? Self.failedKey : Self.succeededKey)
        ask(for: dueDate) { callers.forEach { $0(result) } }
    }
    /// A refused request is not shown or kept: the next opening asks again.
    private func ask(for date: Date, then: @escaping @MainActor () -> Void = {}) {
        requests.async { [requestRun] in
            try? requestRun(date)
            DispatchQueue.main.async { MainActor.assumeIsolated { then() } }
        }
    }

    // MARK: Away from the main thread

    private nonisolated static func look(in folder: URL, on server: URL, engine: Engine, unprotect: @Sendable (String) -> Void, fetch: Fetch) async -> Result {
        prepare(folder, unprotect)
        let published = server.appendingPathComponent("updates/words/v\(engine.compatibility())")
        guard let latest = await fetch(published.appendingPathComponent("latest.json"), mostLatestBytes),
              let revision = engine.wanted(latest, folder) else { return .failed }
        if revision == 0 { return .nothingNew }
        guard let file = await fetch(published.appendingPathComponent("words-\(revision).txt"), mostBytes), !Task.isCancelled else { return .failed }
        let saved = engine.save(file, folder)
        // Saving puts a new file in place of the old one.
        prepare(folder, unprotect)
        return saved == .saved ? .saved : .failed
    }

    /// Readable at any time, as a keyboard started before the first unlock would otherwise settle on
    /// the built-in words. Left out of backups: a restored phone fetches the newest words itself.
    private nonisolated static func prepare(_ folder: URL, _ unprotect: (String) -> Void) {
        let files = FileManager.default, file = folder.appendingPathComponent("words.txt")
        try? files.createDirectory(at: folder, withIntermediateDirectories: true)
        for path in [folder.path, file.path] where files.fileExists(atPath: path) { unprotect(path) }
        var kept = folder, values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? kept.setResourceValues(values)
    }
    nonisolated static func removeProtection(_ path: String) { try? FileManager.default.setAttributes([.protectionKey: FileProtectionType.none], ofItemAtPath: path) }

    /// No cookies, cache, logins or redirects, and no header that says who or what asks.
    nonisolated static func download(_ address: URL, limit: Int) async -> Data? {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 10
        configuration.timeoutIntervalForResource = 10
        configuration.httpShouldSetCookies = false
        configuration.httpCookieStorage = nil
        configuration.urlCache = nil
        configuration.urlCredentialStorage = nil
        // Apple's own name the app and its version, and the languages of the device.
        configuration.httpAdditionalHeaders = ["User-Agent": "NepType", "Accept-Language": "*"]
        let session = URLSession(configuration: configuration, delegate: NoRedirects(), delegateQueue: nil)
        // Also stops an answer that is not read to its end.
        defer { session.invalidateAndCancel() }
        guard let (bytes, response) = try? await session.bytes(from: address), (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        var answer = Data()
        do {
            for try await byte in bytes {
                // One byte more than allowed is enough to refuse it.
                guard answer.count < limit else { return nil }
                answer.append(byte)
            }
        } catch { return nil }
        return answer
    }
    private final class NoRedirects: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest) async -> URLRequest? { nil }
    }

    // MARK: iOS

    /// Before the app has finished launching: iOS may be starting it for this.
    static func registerTask() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: taskName, using: .main) { task in
            MainActor.assumeIsolated {
                task.expirationHandler = { DispatchQueue.main.async { MainActor.assumeIsolated { shared.stop() } } }
                shared.runInBackground { task.setTaskCompleted(success: $0 != .failed) }
            }
        }
    }
    /// iOS decides when. The date is the earliest. A new request takes the place of the last.
    nonisolated static func askForRun(_ date: Date) throws {
        let request = BGAppRefreshTaskRequest(identifier: taskName)
        request.earliestBeginDate = date
        try BGTaskScheduler.shared.submit(request)
    }
    static func holdBackgroundTime(_ expired: @escaping @MainActor () -> Void) -> @MainActor () -> Void {
        var task = UIBackgroundTaskIdentifier.invalid
        let end: @MainActor () -> Void = {
            guard task != .invalid else { return }
            UIApplication.shared.endBackgroundTask(task)
            task = .invalid
        }
        task = UIApplication.shared.beginBackgroundTask(withName: "words") { MainActor.assumeIsolated { expired(); end() } }
        return end
    }
}
