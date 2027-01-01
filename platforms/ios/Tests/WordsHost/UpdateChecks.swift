import UIKit

/// The checks and downloads of `WordUpdates`, with a made-up clock, engine, network and iOS.
@MainActor final class Fakes {
    final class Calls: @unchecked Sendable {
        private let lock = NSLock()
        private var stored: [String] = []
        var list: [String] { lock.withLock { stored } }
        func add(_ call: String) { lock.withLock { stored.append(call) } }
    }
    static var number = 0
    let defaults: UserDefaults, folder: URL
    var now = Date(timeIntervalSince1970: 1_800_000_000)
    let calls = Calls()
    /// What the network gives, by the end of the address. Nothing is a failed request.
    var answers: [String: Data] = ["latest.json": Data("latest".utf8), "words-7.txt": Data("words".utf8)]
    var wanted: Int? = 7, saves = EngineWords.Saved.saved, neverAnswers = false, refusesRuns = false
    var runs: [TimeInterval] = [], held = 0, ended = 0, expired: (@MainActor () -> Void)?
    /// Set, iOS takes each request only after a signal.
    var iOSTakes: DispatchSemaphore?

    init() {
        Self.number += 1
        let suite = "wordshost.\(Self.number)"
        defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("words-fake-\(Self.number)/Words")
        try? FileManager.default.removeItem(at: folder.deletingLastPathComponent())
    }
    func updates() -> WordUpdates {
        let calls = calls, answers = answers, wanted = wanted, saves = saves, neverAnswers = neverAnswers, iOSTakes = iOSTakes
        let engine = WordUpdates.Engine(compatibility: { 1 }, wanted: { data, _ in calls.add("wanted " + String(decoding: data, as: UTF8.self)); return wanted },
                                        save: { data, folder in
            calls.add("save " + String(decoding: data, as: UTF8.self))
            try? data.write(to: folder.appendingPathComponent("words.txt"), options: .atomic)
            return saves
        })
        return WordUpdates(folder: folder, defaults: defaults, engine: engine, unprotect: { calls.add("unprotect " + ($0 as NSString).lastPathComponent) },
                           fetch: { address, limit in
            calls.add("fetch \(address.absoluteString) \(limit)")
            if neverAnswers { try? await Task.sleep(nanoseconds: 60_000_000_000); return nil }
            return answers[address.lastPathComponent]
        }, now: { MainActor.assumeIsolated { self.now } }, requestRun: { date in
            _ = iOSTakes?.wait(timeout: .now() + 10)
            // Stops the test if it is asked on the main thread.
            try DispatchQueue.main.sync {
                try MainActor.assumeIsolated {
                    self.runs.append(date.timeIntervalSince(self.now))
                    if self.refusesRuns { throw CocoaError(.featureUnsupported) }
                }
            }
        }, keepRunning: { expired in self.held += 1; self.expired = expired; return { self.ended += 1 } })
    }
    var fetches: Int { calls.list.filter { $0.hasPrefix("fetch") }.count }
    func check(_ updates: WordUpdates? = nil) async -> WordUpdates.Result {
        let updates = updates ?? self.updates()
        return await withCheckedContinuation { done in updates.check { done.resume(returning: $0) } }
    }
    var succeeded: Date? { get { defaults.object(forKey: "neptype.words.succeededAt") as? Date } set { defaults.set(newValue, forKey: "neptype.words.succeededAt") } }
    var failed: Date? { get { defaults.object(forKey: "neptype.words.failedAt") as? Date } set { defaults.set(newValue, forKey: "neptype.words.failedAt") } }
}

extension Run {
    static let hour: TimeInterval = 3600, day: TimeInterval = 24 * 3600

    /// When a check is due.
    func due() async {
        func isDue(_ name: String, _ expected: Bool, succeeded: TimeInterval? = nil, failed: TimeInterval? = nil, next: TimeInterval? = nil) async {
            let fakes = Fakes()
            fakes.wanted = 0
            fakes.succeeded = succeeded.map { fakes.now.addingTimeInterval(-$0) }
            fakes.failed = failed.map { fakes.now.addingTimeInterval(-$0) }
            let result = await fakes.check()
            check(name, result == (expected ? .nothingNew : .notDue) && fakes.fetches == (expected ? 1 : 0))
            check(name + ": the next run", fakes.runs == [next ?? Self.day])
        }
        await isDue("never checked", true)
        await isDue("23 hours after a success", false, succeeded: 23 * Self.hour, next: Self.hour)
        await isDue("24 hours after a success", true, succeeded: Self.day)
        await isDue("59 minutes after a failure", false, failed: 59 * 60, next: 60)
        await isDue("60 minutes after a failure", true, failed: Self.hour)
        await isDue("a success later than now", true, succeeded: -60)
        await isDue("a failure later than now", true, failed: -60)
        await isDue("a failure later than now, with a recent success", false, succeeded: Self.hour, failed: -60, next: 23 * Self.hour)
        await isDue("a success later than now, with a recent failure", false, succeeded: -60, failed: 60, next: 59 * 60)
        await isDue("an old success and a recent failure", false, succeeded: 30 * Self.hour, failed: 60, next: 59 * 60)
        let fakes = Fakes(), none = WordUpdates(folder: nil, defaults: fakes.defaults, fetch: { _, _ in fatalError("asked without a folder") }, requestRun: { _ in fatalError("asked iOS without a folder") },
                                               keepRunning: { _ in fatalError("held without a folder") })
        none.opened()
        let result = await fakes.check(none)
        check("without an App Group nothing is asked", result == .notDue)
    }

    /// What each outcome does and leaves.
    func results() async {
        func outcome(_ name: String, _ expected: WordUpdates.Result, _ calls: [String], _ change: (Fakes) -> Void = { _ in }) async {
            let fakes = Fakes()
            change(fakes)
            let result = await fakes.check(), failed = expected == .failed
            check(name, result == expected)
            check(name + ": what was asked", fakes.calls.list.filter { !$0.hasPrefix("unprotect") } == calls)
            check(name + ": the time", (fakes.failed == fakes.now) == failed && (fakes.succeeded == fakes.now) == !failed)
            check(name + ": the next run", fakes.runs == [failed ? Self.hour : Self.day])
        }
        let latest = "fetch https://neptype.com/updates/words/v1/latest.json 1024", file = "fetch https://neptype.com/updates/words/v1/words-7.txt 2097152"
        await outcome("nothing newer", .nothingNew, [latest, "wanted latest"]) { $0.wanted = 0 }
        await outcome("saved", .saved, [latest, "wanted latest", file, "save words"])
        await outcome("refused", .failed, [latest, "wanted latest", file, "save words"]) { $0.saves = .refused }
        await outcome("not newer after all", .failed, [latest, "wanted latest", file, "save words"]) { $0.saves = .notNewer }
        await outcome("could not be written", .failed, [latest, "wanted latest", file, "save words"]) { $0.saves = .notWritten }
        await outcome("latest.json cannot be read", .failed, [latest, "wanted latest"]) { $0.wanted = nil }
        await outcome("no answer for latest.json", .failed, [latest]) { $0.answers["latest.json"] = nil }
        await outcome("no answer for the file", .failed, [latest, "wanted latest", file]) { $0.answers["words-7.txt"] = nil }
        await outcome("iOS refuses the next run", .saved, [latest, "wanted latest", file, "save words"]) { $0.refusesRuns = true }
        AppAnalytics.shared = AppAnalytics(defaults: Fakes().defaults, send: { _, _, _ in })
        AppAnalytics.shared.setEnabled(false)
        await outcome("analytics is off", .saved, [latest, "wanted latest", file, "save words"])

        let two = Fakes(), updates = two.updates()
        async let first = two.check(updates)
        async let second = two.check(updates)
        let both = await [first, second]
        check("two callers at once share one check", both == [.saved, .saved] && two.fetches == 2 && two.runs == [Self.day])

        let stopped = Fakes()
        stopped.neverAnswers = true
        let slow = stopped.updates()
        var results: [WordUpdates.Result] = []
        slow.check { results.append($0) }
        slow.check { results.append($0) }
        await until { stopped.fetches == 1 }
        slow.stop()
        await until { results.count == 2 }
        check("cancelled: both callers hear it", results == [.failed, .failed])
        check("cancelled: it counts as failed", stopped.failed == stopped.now && stopped.succeeded == nil && stopped.runs == [Self.hour])
        slow.stop()
        await wait(0.3)
        check("cancelled: nothing more comes of it", results.count == 2 && stopped.runs.count == 1 && !stopped.calls.list.contains { $0.hasPrefix("save") })
    }

    /// The date each run in the background leaves with iOS.
    func runs() async {
        func run(_ fakes: Fakes, _ updates: WordUpdates? = nil) async -> WordUpdates.Result {
            let updates = updates ?? fakes.updates()
            return await withCheckedContinuation { done in updates.runInBackground { done.resume(returning: $0) } }
        }
        let good = Fakes(), result = await run(good)
        check("a run asks for one in an hour, and after a success for the next day", result == .saved && good.runs == [Self.hour, Self.day])
        let bad = Fakes(); bad.answers = [:]
        let failure = await run(bad)
        check("after a failure it asks for the next hour", failure == .failed && bad.runs == [Self.hour, Self.hour])
        let early = Fakes(); early.succeeded = early.now.addingTimeInterval(-20 * Self.hour)
        let notDue = await run(early)
        check("a check that was not due asks for when it is", notDue == .notDue && early.runs == [Self.hour, 4 * Self.hour] && early.fetches == 0)
        let slow = Fakes(); slow.neverAnswers = true
        let updates = slow.updates()
        var ended: [WordUpdates.Result] = []
        updates.runInBackground { ended.append($0) }
        await until { slow.fetches == 1 && !slow.runs.isEmpty }
        check("the request for the next hour is made before the answer", slow.runs == [Self.hour])
        updates.stop()
        await until { !ended.isEmpty }
        check("a run iOS ends has failed", ended == [.failed] && slow.runs == [Self.hour, Self.hour])
        let stuck = Fakes(), taken = DispatchSemaphore(value: 0); stuck.iOSTakes = taken
        var over = false
        stuck.updates().runInBackground { _ in over = true }
        await until { stuck.succeeded != nil }
        taken.signal()
        await until { !stuck.runs.isEmpty }
        await wait(0.2)
        check("a run is not over before iOS has the last request", stuck.succeeded != nil && stuck.runs == [Self.hour] && !over)
        taken.signal()
        await until { over }
        check("and is over after it", over && stuck.runs == [Self.hour, Self.day])
        let refused = Fakes(); refused.refusesRuns = true
        let anyway = await run(refused)
        check("a refused request changes nothing", anyway == .saved && refused.succeeded == refused.now && refused.failed == nil)
    }

    /// The app comes to the front.
    func opened() async {
        let slow = Fakes(); slow.neverAnswers = true
        let updates = slow.updates(), start = Date()
        updates.opened()
        check("it returns at once, with time asked of iOS", Date().timeIntervalSince(start) < 0.05 && slow.held == 1 && slow.ended == 0)
        updates.opened()
        check("a second opening joins the running check", slow.held == 1)
        await until { slow.fetches == 1 }
        slow.expired?()
        await until { slow.ended > 0 }
        check("when the time is up the request is cancelled and the time given back once", slow.ended == 1 && slow.failed == slow.now && slow.runs == [Self.hour])
        await wait(0.2)
        check("and it stays so", slow.ended == 1 && slow.runs.count == 1)

        let quick = Fakes()
        quick.updates().opened()
        await until { quick.ended > 0 }
        await wait(0.1)
        check("a finished check gives the time back once", quick.held == 1 && quick.ended == 1 && quick.succeeded == quick.now)

        let recent = Fakes(); recent.succeeded = recent.now.addingTimeInterval(-60)
        recent.updates().opened()
        await until { !recent.runs.isEmpty }
        await wait(0.1)
        check("no time is asked when no check is due", recent.held == 0 && recent.fetches == 0 && recent.runs == [Self.day - 60])

        let stuck = Fakes(), taken = DispatchSemaphore(value: 0); stuck.iOSTakes = taken
        stuck.succeeded = stuck.now.addingTimeInterval(-60)
        let opened = Date()
        stuck.updates().opened()
        check("it does not wait for iOS to take the next request", Date().timeIntervalSince(opened) < 1 && stuck.runs.isEmpty)
        taken.signal()
        await until { !stuck.runs.isEmpty }
        check("which iOS gets later", stuck.runs == [Self.day - 60])
    }

    /// The folder and its file. The simulator keeps no protection, so what was asked for is checked.
    func folderAndFile() async {
        let fakes = Fakes(), file = fakes.folder.appendingPathComponent("words.txt")
        func asked() -> [String] { fakes.calls.list.compactMap { $0.hasPrefix("save") ? "save" : $0.hasPrefix("unprotect ") ? String($0.dropFirst(10)) : nil } }
        func isKept() -> Bool? { try? URL(fileURLWithPath: fakes.folder.path).resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup }
        _ = await fakes.check()
        check("first save: the folder before it, both after it", asked() == ["Words", "save", "Words", "words.txt"])
        check("first save: not in backups", isKept() == true && FileManager.default.fileExists(atPath: file.path))
        fakes.now.addTimeInterval(Self.day)
        _ = await fakes.check()
        check("second save: both before it and after it", Array(asked().dropFirst(4)) == ["Words", "words.txt", "save", "Words", "words.txt"])
        check("second save: not in backups", isKept() == true)
        fakes.now.addTimeInterval(Self.day)
        fakes.wanted = 0
        _ = await fakes.check()
        check("a check without a new file sets both too", Array(asked().dropFirst(9)) == ["Words", "words.txt"])
    }

    // MARK: Requests

    var server: URL { URL(string: ProcessInfo.processInfo.environment["NEPTYPE_TEST_SERVER"]!)! }
    func get(_ path: String, _ limit: Int = 4096) async -> Data? { await WordUpdates.download(server.appendingPathComponent(path), limit: limit) }

    func requests() async {
        func headers(_ data: Data?) -> [String: String] { data.flatMap { try? JSONDecoder().decode([String: String].self, from: $0) } ?? [:] }
        let plain = headers(try? await URLSession.shared.data(from: server.appendingPathComponent("headers")).0)
        check("Apple's own request names the app and the language", plain["User-Agent"]?.contains("CFNetwork") == true && plain["Accept-Language"]?.hasPrefix("ne") == true)
        let first = headers(await get("headers")), second = headers(await get("headers"))
        check("the request names only NepType", first["User-Agent"] == "NepType")
        check("it does not tell the language", first["Accept-Language"] == "*")
        check("no cookie goes back", !first.isEmpty && first == second && second["Cookie"] == nil)
        check("there is no other header", Set(first.keys) == ["Host", "User-Agent", "Accept", "Accept-Language", "Accept-Encoding", "Connection"] && first["Accept"] == "*/*")
        if Set(first.keys).count != 6 { print(first) }
        let moved = await get("redirect")
        check("a redirect is refused", moved == nil)
        for status in [201, 204, 206, 404, 500] {
            let answer = await get("status/\(status)")
            check("status \(status) is refused", answer == nil)
        }
        for limit in [WordUpdates.mostLatestBytes, WordUpdates.mostBytes] {
            for kind in ["size", "gzip"] {
                let fits = await get("\(kind)/\(limit)", limit), over = await get("\(kind)/\(limit + 1)", limit)
                check("\(kind) \(limit) is taken", fits?.count == limit)
                check("\(kind) \(limit) and one more is refused", over == nil)
            }
        }
        var start = Date()
        let endless = await get("endless", 1024)
        check("an answer without an end is refused at once", endless == nil && Date().timeIntervalSince(start) < 3)
        await wait(1)
        let taken = await get("sent")
        check("and is not read on", taken.map { String(decoding: $0, as: UTF8.self).contains(#""over": true"#) } == true)
        start = Date()
        async let silent = get("silent"), slow = get("slow")
        let none = await [silent, slow]
        check("no answer and a slow one end after 10 seconds", none == [nil, nil] && (9..<13).contains(Date().timeIntervalSince(start)))
        let gone = await WordUpdates.download(URL(string: "http://localhost:1/latest.json")!, limit: 1024)
        check("no server is a failure", gone == nil)
    }

    // MARK: The whole path

    /// The published file arrives. The start after this one has its words.
    func fetch() async {
        have(nil)
        let defaults = UserDefaults(suiteName: "wordshost.path")!
        defaults.removePersistentDomain(forName: "wordshost.path")
        let updates = WordUpdates(server: server, defaults: defaults)
        let result = await withCheckedContinuation { done in updates.check { done.resume(returning: $0) } }
        check("the published words are saved", result == .saved && (try? Data(contentsOf: file)) == signed(1))
        let asked = await get("asked").map { String(decoding: $0, as: UTF8.self) } ?? ""
        check("two files were asked for", asked == #"["/updates/words/v1/latest.json", "/updates/words/v1/words-1.txt"]"#)
        _ = KeyboardViewController()
        check("a keyboard that starts now has them", settled == 1)
        let again = await withCheckedContinuation { done in WordUpdates(server: server, defaults: UserDefaults(suiteName: "wordshost.again")!).check { done.resume(returning: $0) } }
        check("a later check finds nothing newer", again == .nothingNew)
        UserDefaults().removePersistentDomain(forName: "wordshost.again")
    }
    func fetched() async {
        let keyboard = KeyboardViewController()
        check("the keyboard's first words are the fetched ones", settled == 1)
        withExtendedLifetime(keyboard) {}
        var session = InputSession()
        _ = session.append("qwxqz")
        check("the keyboard offers the corrected word first", session.candidates.first == "नेप्टाइप")
        let pad = show(WelcomeViewController(setupDefaults: quiet(), openPrompts: false))
        type("qwxqz ", in: pad)
        await until { self.output(pad).contains("नेप्टाइप") }
        check("the pad writes the corrected word", output(pad).contains("नेप्टाइप"))
    }
}
