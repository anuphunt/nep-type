import Foundation

@main
enum AnalyticsTests {
    static func main() {
        let suite = "app.neptype.analytics-tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        var date = ISO8601DateFormatter().date(from: "2026-11-02T23:59:59Z")!
        var events: [(String, [String: Any])] = []
        var dates: [Date?] = []
        var flushes = 0
        let analytics = AppAnalytics(defaults: defaults, now: { date }, keyboardDays: KeyboardDays(defaults: defaults, now: { date }),
                                     send: { name, properties, at in events.append((name, properties)); dates.append(at) },
                                     flush: { flushes += 1 })
        analytics.becameActive()
        // An open is sent at once: most first visits end before the SDK's own timer.
        precondition(flushes == 1)
        analytics.backgrounded()
        precondition(flushes == 2)
        // Displaying the prefilled example must never activate the editing metric.
        precondition(events.map(\.0) == [AppAnalytics.Event.appOpened.rawValue])
        for _ in 0..<100 { analytics.usedPad(mode: .mixed) }
        precondition(events.filter { $0.0 == AppAnalytics.Event.padUsed.rawValue }.count == 1)
        date = date.addingTimeInterval(2)
        analytics.usedPad(mode: .allNepali)
        precondition(events.filter { $0.0 == AppAnalytics.Event.appOpened.rawValue }.count == 2)
        precondition(events.filter { $0.0 == AppAnalytics.Event.padUsed.rawValue }.count == 2)
        analytics.setEnabled(false)
        let count = events.count
        analytics.becameActive()
        analytics.usedPad(mode: .mixed)
        analytics.capture(.outputCopied, mode: .mixed, origin: .edited)
        analytics.backgrounded()
        precondition(events.count == count && flushes == 2)
        precondition(!AppAnalytics(defaults: defaults).isEnabled)
        analytics.setEnabled(true)
        precondition(events.count == count + 1)

        let text = "private typing नमस्ते email@example.com"
        let hostile: [String: Any] = ["text": text, "clipboard": text, "$set": ["email": text],
                                    "$device_id": text, "$session_id": text, "mode": text,
                                    "choice_kind": text, "choice_rank": text, "choice_changed": text, "content_origin": text,
                                    "source": text, "keyboard_enabled": text,
                                    "app_version": text, "app_build": "3", "is_test": true]
        let safe = AppAnalytics.sanitized(event: AppAnalytics.Event.outputCopied.rawValue, properties: hostile)!
        precondition(!String(describing: safe).contains(text))
        precondition(safe["$geoip_disable"] as? Bool == true && safe["$ip"] as? String == "")
        precondition(safe["app_build"] as? String == "3" && safe["app_version"] == nil)
        precondition(AppAnalytics.sanitized(event: "$screen", properties: hostile) == nil)
        precondition(AppAnalytics.sanitized(event: "$snapshot", properties: hostile) == nil)
        let health = AppAnalytics.sanitized(event: AppAnalytics.Event.diagnosticReceived.rawValue,
            properties: ["crash_count": 2, "hang_count": -1, "stack_trace": text, "latency_bucket": text])!
        precondition(health["crash_count"] as? Int == 2 && health["hang_count"] == nil)
        precondition(health["stack_trace"] == nil && health["latency_bucket"] == nil)
        precondition(safe["choice_rank"] == nil && safe["choice_changed"] == nil)
        let tap = AppAnalytics.sanitized(event: AppAnalytics.Event.suggestionSelected.rawValue,
            properties: ["choice_kind": "suggestion", "choice_rank": "second", "choice_changed": true])!
        precondition(tap["choice_rank"] as? String == "second" && tap["choice_changed"] as? Bool == true)
        precondition(AppAnalytics.ChoiceRank(index: 0) == .first && AppAnalytics.ChoiceRank(index: 2) == .third)
        precondition(AppAnalytics.ChoiceRank(index: 7) == .fourthPlus && AppAnalytics.ChoiceRank(index: nil) == .original)
        // Word counts: one number per send, and nothing while analytics is off.
        events.removeAll()
        for _ in 0..<7 { analytics.wordFinished() }
        analytics.backgrounded()
        var words = events.filter { $0.0 == AppAnalytics.Event.wordsTyped.rawValue }
        precondition(words.count == 1 && words[0].1["word_count"] as? Int == 7)
        analytics.backgrounded()
        precondition(events.filter { $0.0 == AppAnalytics.Event.wordsTyped.rawValue }.count == 1)
        analytics.wordFinished(); analytics.wordFinished()
        analytics.becameActive()
        words = events.filter { $0.0 == AppAnalytics.Event.wordsTyped.rawValue }
        precondition(words.count == 2 && words[1].1["word_count"] as? Int == 2)
        analytics.wordFinished()
        analytics.setEnabled(false)
        analytics.wordFinished()
        analytics.setEnabled(true)
        precondition(events.filter { $0.0 == AppAnalytics.Event.wordsTyped.rawValue }.count == 2)
        let wordEvent = AppAnalytics.sanitized(event: AppAnalytics.Event.wordsTyped.rawValue,
            properties: ["word_count": 12, "words": text, "text": text])!
        precondition(wordEvent["word_count"] as? Int == 12 && !String(describing: wordEvent).contains(text))
        precondition(AppAnalytics.sanitized(event: AppAnalytics.Event.wordsTyped.rawValue, properties: ["word_count": -4])!["word_count"] == nil)
        // Setup funnel and status: enum and boolean values only.
        precondition(safe["source"] == nil && safe["keyboard_enabled"] == nil)
        for source in AppAnalytics.AcquisitionSource.allCases {
            let answer = AppAnalytics.sanitized(event: AppAnalytics.Event.acquisitionSource.rawValue, properties: ["source": source.rawValue])!
            precondition(answer["source"] as? String == source.rawValue)
        }
        precondition(AppAnalytics.AcquisitionSource.allCases.map(\.rawValue) == ["friend_family", "facebook", "tiktok", "youtube", "instagram", "search", "app_store", "other", "x"])
        for rejected: Any in ["Facebook", "reddit", "", 3, true, ["facebook"]] {
            precondition(AppAnalytics.sanitized(event: AppAnalytics.Event.acquisitionSource.rawValue, properties: ["source": rejected])!["source"] == nil)
        }
        for value in [true, false] {
            let status = AppAnalytics.sanitized(event: AppAnalytics.Event.keyboardStatus.rawValue, properties: ["keyboard_enabled": value, "keyboards": 4])!
            precondition(status["keyboard_enabled"] as? Bool == value && status["keyboards"] == nil)
        }
        for rejected: Any in ["true", "yes", 1, 0] {
            precondition(AppAnalytics.sanitized(event: AppAnalytics.Event.keyboardStatus.rawValue, properties: ["keyboard_enabled": rejected])!["keyboard_enabled"] == nil)
        }
        let newEvents: [(AppAnalytics.Event, String)] = [
            (.practiceBlockedNotEnabled, "neptype_ios_practice_blocked_not_enabled"), (.practiceOtherKeyboard, "neptype_ios_practice_other_keyboard"),
            (.practiceLeft, "neptype_ios_practice_left"), (.acquisitionSource, "neptype_ios_acquisition_source"),
            (.setupResumeShown, "neptype_ios_setup_resume_shown"), (.setupResumeAccepted, "neptype_ios_setup_resume_accepted"),
            (.keyboardStatus, "neptype_ios_keyboard_status"), (.wordsTyped, "neptype_ios_words_typed")]
        for (event, name) in newEvents { precondition(event.rawValue == name && AppAnalytics.sanitized(event: name, properties: [:]) != nil) }
        precondition(AppAnalytics.sanitized(event: "neptype_ios_practice_failed", properties: [:]) == nil)

        // The status event fires once per UTC day and carries only the boolean. A "no" can be
        // followed by one "yes" the same day, never the other way, and never twice.
        events.removeAll()
        analytics.keyboardStatus(enabled: false)
        analytics.keyboardStatus(enabled: false)
        var statuses = events.filter { $0.0 == AppAnalytics.Event.keyboardStatus.rawValue }
        precondition(statuses.count == 1 && statuses[0].1["keyboard_enabled"] as? Bool == false)
        precondition(statuses[0].1["is_test"] as? Bool == true)
        analytics.keyboardStatus(enabled: true)
        analytics.keyboardStatus(enabled: true)
        analytics.keyboardStatus(enabled: false)
        statuses = events.filter { $0.0 == AppAnalytics.Event.keyboardStatus.rawValue }
        precondition(statuses.count == 2 && statuses[1].1["keyboard_enabled"] as? Bool == true)
        date = date.addingTimeInterval(86_400)
        analytics.keyboardStatus(enabled: true)
        analytics.keyboardStatus(enabled: false)
        statuses = events.filter { $0.0 == AppAnalytics.Event.keyboardStatus.rawValue }
        precondition(statuses.count == 3 && statuses[2].1["keyboard_enabled"] as? Bool == true)
        // A new day starts over: "no" first, then one "yes".
        date = date.addingTimeInterval(86_400)
        analytics.keyboardStatus(enabled: false)
        analytics.keyboardStatus(enabled: true)
        statuses = events.filter { $0.0 == AppAnalytics.Event.keyboardStatus.rawValue }
        precondition(statuses.count == 5 && statuses[3].1["keyboard_enabled"] as? Bool == false && statuses[4].1["keyboard_enabled"] as? Bool == true)
        analytics.capture(.acquisitionSource, source: .tiktok)
        precondition(events.last?.0 == AppAnalytics.Event.acquisitionSource.rawValue && events.last?.1["source"] as? String == "tiktok")
        analytics.setEnabled(false)
        date = date.addingTimeInterval(86_400)
        let beforeOptOut = events.count
        analytics.keyboardStatus(enabled: true)
        analytics.capture(.acquisitionSource, source: .facebook)
        precondition(events.count == beforeOptOut)
        analytics.setEnabled(true)

        // Keyboard days: one dated event per day noted by the keyboard, and nothing but the date.
        let keyboard = KeyboardDays(defaults: defaults, now: { date })
        let firstDay = floor(date.timeIntervalSince1970 / 86_400) * 86_400
        for _ in 0..<50 { keyboard.note() }
        precondition(keyboard.waiting == [Int(firstDay / 86_400)])
        date = date.addingTimeInterval(2 * 86_400)
        keyboard.note()
        events.removeAll(); dates.removeAll()
        analytics.becameActive()
        let sent = events.indices.filter { events[$0].0 == "neptype_keyboard_day" }
        precondition(sent.map { dates[$0]!.timeIntervalSince1970 } == [firstDay, firstDay + 2 * 86_400])
        precondition(events.filter { $0.0 == AppAnalytics.Event.appOpened.rawValue }.count == 1)
        precondition(Set(events[sent[0]].1.keys) == ["app", "platform", "surface", "schema_version", "app_version", "app_build", "is_test"])
        precondition(events[sent[0]].1["surface"] as? String == "keyboard" && keyboard.waiting.isEmpty)
        analytics.becameActive(); KeyboardDays(defaults: defaults, now: { date }).note()
        precondition(events.filter { $0.0 == "neptype_keyboard_day" }.count == 2 && keyboard.waiting.isEmpty)
        // The usage switch deletes waiting days and stops new notes.
        date = date.addingTimeInterval(86_400)
        keyboard.note(); precondition(keyboard.waiting.count == 1)
        analytics.setEnabled(false); precondition(keyboard.waiting.isEmpty)
        date = date.addingTimeInterval(86_400)
        keyboard.note(); precondition(keyboard.waiting.isEmpty)
        analytics.setEnabled(true)
        for _ in 0..<KeyboardDays.limit + 5 { date = date.addingTimeInterval(86_400); keyboard.note() }
        precondition(keyboard.waiting.count == KeyboardDays.limit)
        let day = AppAnalytics.sanitized(event: "neptype_keyboard_day", properties: hostile)!
        precondition(!String(describing: day).contains(text) && day["surface"] as? String == "keyboard")
        precondition(safe["surface"] as? String == "companion_app")

        // My words and Shortcuts: no event is about them, none can carry a word or a count of them, and their code sends nothing.
        let saved: [String: Any] = ["my_words": text, "my_words_count": 3, "from_my_words": true, "roman": text, "word": text, "shortcuts": 3, "label": text]
        for event in AppAnalytics.Event.allCases {
            precondition(!event.rawValue.contains("my_words") && !event.rawValue.contains("shortcut"))
            let sent = AppAnalytics.sanitized(event: event.rawValue, properties: saved)!
            precondition(Set(sent.keys).isDisjoint(with: saved.keys) && !String(describing: sent).contains(text))
        }
        let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        for file in ["MyWordsPage.swift", "../NepTypeKeyboard/MyWordsStore.swift", "../NepTypeKeyboard/AddWordPanel.swift",
                     "ShortcutsPage.swift", "../NepTypeKeyboard/ShortcutsStore.swift", "../NepTypeKeyboard/ShortcutStrip.swift", "../../../Sources/NepaliCore/Shortcuts.swift"] {
            let source = try! String(contentsOf: folder.appendingPathComponent(file), encoding: .utf8)
            for word in ["AppAnalytics", "PostHog", "URLSession", "NSLog", "print("] { precondition(!source.contains(word), "\(file) mentions \(word)") }
        }

        for event in AppAnalytics.Event.allCases {
            precondition(AppAnalytics.sanitized(event: event.rawValue, properties: ["mode": "all_nepali", "choice_kind": "original", "content_origin": "edited"]) != nil)
        }
        print("Analytics checks passed: edit throttling, UTC rollover, persistent opt-out, example exclusion, property redaction, automatic-event rejection, setup-funnel enums, daily keyboard status, keyboard days.")
    }
}
