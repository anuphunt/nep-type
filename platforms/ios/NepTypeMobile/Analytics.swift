import Foundation
#if !NEPTYPE_CONTAINER_TEST
import PostHog
import MetricKit
#endif

/// Companion-app events only. This file is never compiled into the keyboard extension, which
/// only notes the days it was used (KeyboardDays); the app sends those dates from here.
/// Call sites accept enums, never text, candidates, clipboard values or host context.
final class AppAnalytics {
    enum Event: String, CaseIterable {
        case appOpened = "neptype_ios_app_opened"
        case padUsed = "neptype_ios_pad_used"
        case outputCopied = "neptype_ios_output_copied"
        case suggestionSelected = "neptype_ios_suggestion_selected"
        case modeChanged = "neptype_ios_mode_changed"
        case helpOpened = "neptype_ios_help_opened"
        case keyboardSettingsOpened = "neptype_ios_keyboard_settings_opened"
        case setupGuideOpened = "neptype_ios_setup_guide_opened"
        case setupLater = "neptype_ios_setup_later"
        case setupKeyboardSeen = "neptype_ios_setup_keyboard_seen"
        case setupKeyboardNotSeen = "neptype_ios_setup_keyboard_not_seen"
        case copyPromptShown = "neptype_ios_copy_prompt_shown"
        case copyPromptAccepted = "neptype_ios_copy_prompt_accepted"
        case practiceStarted = "neptype_ios_practice_started"
        case practiceCompleted = "neptype_ios_practice_completed"
        case shareOpened = "neptype_ios_share_opened"
        case feedbackOpened = "neptype_ios_feedback_opened"
        case conversionMeasured = "neptype_ios_conversion_measured"
        case diagnosticReceived = "neptype_ios_diagnostic_received"
        case exitHealthReceived = "neptype_ios_exit_health_received"
        case practiceBlockedNotEnabled = "neptype_ios_practice_blocked_not_enabled"
        case practiceOtherKeyboard = "neptype_ios_practice_other_keyboard"
        case practiceLeft = "neptype_ios_practice_left"
        case acquisitionSource = "neptype_ios_acquisition_source"
        case updateBannerShown = "neptype_ios_update_banner_shown"
        case updateBannerTapped = "neptype_ios_update_banner_tapped"
        case setupResumeShown = "neptype_ios_setup_resume_shown"
        case setupResumeAccepted = "neptype_ios_setup_resume_accepted"
        case keyboardStatus = "neptype_ios_keyboard_status"
        case wordsTyped = "neptype_ios_words_typed"
        /// One per phone and UTC day. Named apart from the app's events so it never counts as an app open.
        case keyboardDay = "neptype_keyboard_day"
        /// One per dictation, with lists of values only (shared/voice/analytics-schema.json).
        case voiceDictation = "voice_dictation"
    }
    enum Mode: String { case mixed = "nepali_en", allNepali = "all_nepali" }
    enum Choice: String { case original, suggestion }
    /// Position of the tapped choice in the engine's ordered list; never the word itself.
    enum ChoiceRank: String {
        case first, second, third, fourthPlus = "fourth_plus", original
        init(index: Int?) {
            switch index { case 0?: self = .first; case 1?: self = .second; case 2?: self = .third
            case .some: self = .fourthPlus; case nil: self = .original }
        }
    }
    enum ContentOrigin: String { case example, edited }
    /// The one-tap answer to "How did you hear about NepType?". Skipping sends nothing.
    enum AcquisitionSource: String, CaseIterable {
        case friendFamily = "friend_family", facebook, tiktok, youtube, instagram, search, appStore = "app_store", other, x
    }

    #if NEPTYPE_CONTAINER_TEST
    static var shared = AppAnalytics()
    #else
    static let shared = AppAnalytics()
    #endif
    private static let preferenceKey = "neptype.usageAnalyticsEnabled"
    private static let keyboardStatusDayKey = "neptype.analytics.keyboardStatusDay"
    private static let keyboardStatusOnKey = "neptype.analytics.keyboardStatusOn"
    private static let pendingWordsKey = "neptype.analytics.pendingWords"
    private let defaults: UserDefaults
    private let now: () -> Date
    private let keyboardDays: KeyboardDays
    private var send: ((String, [String: Any], Date?) -> Void)?
    private var flush: (() -> Void)?
    private var sdkStarted = false
    private var activityDay: Int?
    private var padDay: Int?
    private var conversionCount = 0

    init(defaults: UserDefaults = .standard, now: @escaping () -> Date = Date.init,
         keyboardDays: KeyboardDays = KeyboardDays(), send: ((String, [String: Any], Date?) -> Void)? = nil,
         flush: (() -> Void)? = nil) {
        self.defaults = defaults
        self.now = now
        self.keyboardDays = keyboardDays
        self.send = send
        self.flush = flush
    }

    var isEnabled: Bool { defaults.object(forKey: Self.preferenceKey) as? Bool ?? true }

    func start() {
        if !isEnabled { keyboardDays.setEnabled(false) }
        guard isEnabled, !sdkStarted else { return }
        #if !NEPTYPE_CONTAINER_TEST
        guard let key = Bundle.main.object(forInfoDictionaryKey: "NepTypePostHogKey") as? String,
              key.hasPrefix("phc_"),
              let host = Bundle.main.object(forInfoDictionaryKey: "NepTypePostHogHost") as? String,
              let url = URL(string: host), url.scheme == "https", url.host != nil,
              url.user == nil, url.password == nil, url.query == nil, url.fragment == nil else { return }
        let config = PostHogConfig(projectToken: key, host: host)
        config.captureApplicationLifecycleEvents = false
        config.captureScreenViews = false
        config.captureElementInteractions = false
        config.enableSwizzling = false
        config.sessionReplay = false
        config.surveys = false
        config.errorTrackingConfig.autoCapture = false
        config.preloadFeatureFlags = false
        config.sendFeatureFlagEvent = false
        config.personProfiles = .never
        config.setDefaultPersonProperties = false
        config.maxQueueSize = 250
        config.setBeforeSend { event in
            guard let properties = Self.sanitized(event: event.event, properties: event.properties) else { return nil }
            event.properties = properties
            return event
        }
        PostHogSDK.shared.setup(config)
        PostHogSDK.shared.optIn()
        sdkStarted = true
        send = { PostHogSDK.shared.capture($0, properties: $1, timestamp: $2) }
        flush = { PostHogSDK.shared.flush() }
        AppHealthMonitor.shared.start()
        #endif
    }

    func setEnabled(_ enabled: Bool) {
        defaults.set(enabled, forKey: Self.preferenceKey)
        keyboardDays.setEnabled(enabled)
        if !enabled { defaults.removeObject(forKey: Self.pendingWordsKey) }
        activityDay = nil
        padDay = nil
        if enabled {
            start()
            becameActive()
        } else {
            #if !NEPTYPE_CONTAINER_TEST
            if sdkStarted {
                PostHogSDK.shared.optOut()
                PostHogSDK.shared.close()
                sdkStarted = false
                send = nil
                flush = nil
                AppHealthMonitor.shared.stop()
            }
            #endif
        }
    }

    func becameActive() {
        activityDay = utcDay
        padDay = nil
        capture(.appOpened)
        flushWords()
        sendKeyboardDays()
        deliver()
    }

    /// Sends what is queued now. The SDK otherwise waits for 20 events or 30 seconds, and most
    /// first visits are shorter than both, so an open was only reported if the app was opened again.
    private func deliver() {
        guard isEnabled else { return }
        flush?()
    }

    /// Sends one event for each day the keyboard noted, dated midnight: the day and not the time.
    private func sendKeyboardDays() {
        guard isEnabled, send != nil else { return }
        let days = keyboardDays.waiting
        guard !days.isEmpty else { return }
        for day in days { capture(.keyboardDay, at: Date(timeIntervalSince1970: Double(day) * 86_400)) }
        keyboardDays.remove(days)
    }

    /// Counts one finished word in the typing pad. Only the number is kept; never the word.
    func wordFinished() {
        guard isEnabled, send != nil else { return }
        defaults.set(min((defaults.object(forKey: Self.pendingWordsKey) as? Int ?? 0) + 1, 100_000), forKey: Self.pendingWordsKey)
    }

    /// Sends the words finished since the last send as one number, so the share of words
    /// that needed a non-first suggestion can be measured without any text leaving the phone.
    func flushWords() {
        let pending = defaults.object(forKey: Self.pendingWordsKey) as? Int ?? 0
        defaults.removeObject(forKey: Self.pendingWordsKey)
        guard pending > 0, isEnabled, send != nil else { return }
        capture(.wordsTyped, measurements: ["word_count": pending])
    }

    func backgrounded() {
        flushWords()
        deliver()
    }

    /// At most one editing event per foreground/day, regardless of keystroke count.
    func usedPad(mode: Mode) {
        guard isEnabled, send != nil else { return }
        ensureActiveDay()
        guard padDay != utcDay else { return }
        padDay = utcDay
        capture(.padUsed, mode: mode)
    }

    /// One yes/no per UTC day: whether this app can see its keyboard turned on. A "no" can be
    /// followed by one "yes" the same day, so a keyboard turned on during the first visit
    /// (iOS restarts the app when Full Access changes) is not reported as off until tomorrow.
    func keyboardStatus(enabled: Bool) {
        guard isEnabled, send != nil else { return }
        let sentToday = defaults.object(forKey: Self.keyboardStatusDayKey) as? Int == utcDay
        guard !sentToday || (enabled && !defaults.bool(forKey: Self.keyboardStatusOnKey)) else { return }
        defaults.set(utcDay, forKey: Self.keyboardStatusDayKey)
        defaults.set(enabled, forKey: Self.keyboardStatusOnKey)
        capture(.keyboardStatus, keyboardEnabled: enabled)
    }

    func capture(_ event: Event, mode: Mode? = nil, choice: Choice? = nil, rank: ChoiceRank? = nil, changed: Bool? = nil, origin: ContentOrigin? = nil, source: AcquisitionSource? = nil, keyboardEnabled: Bool? = nil, measurements: [String:Int] = [:], latencyBucket: String? = nil, at date: Date? = nil) {
        guard isEnabled, let send else { return }
        if event != .appOpened, event != .keyboardDay { ensureActiveDay() }
        var properties: [String: Any] = [
            "app": "neptype", "platform": "ios", "surface": Self.surface(event), "schema_version": 1,
            "app_version": Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown",
            "app_build": Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "unknown"
        ]
        #if targetEnvironment(simulator) || DEBUG || NEPTYPE_CONTAINER_TEST
        properties["is_test"] = true
        #else
        properties["is_test"] = false
        #endif
        if let mode { properties["mode"] = mode.rawValue }
        if let choice { properties["choice_kind"] = choice.rawValue }
        if let rank { properties["choice_rank"] = rank.rawValue }
        if let changed { properties["choice_changed"] = changed }
        if let origin { properties["content_origin"] = origin.rawValue }
        if let source { properties["source"] = source.rawValue }
        if let keyboardEnabled { properties["keyboard_enabled"] = keyboardEnabled }
        for (key,value) in measurements where Self.measurementKeys.contains(key) && (0...1_000_000_000).contains(value) { properties[key] = value }
        if let latencyBucket { properties["latency_bucket"] = latencyBucket }
        send(event.rawValue, properties, date)
    }
    /// Sent while the app is behind another one, so it does not count as opening the app.
    func voiceDictation(_ fields: [String: String]) {
        guard isEnabled, let send else { return }
        send(Event.voiceDictation.rawValue, fields, nil)
        deliver()
    }
    /// The fields and values of shared/voice/analytics-schema.json. scripts/check-ios-voice.py compares them.
    static let voiceValues: [String: [String]] = [
        "platform": ["ios"],
        "ended_by": ["person", "silence", "no_speech", "limit", "time_cap", "field_change", "interrupted", "error"],
        "error_code": ["none", "-1", "-2", "-3", "-4", "-5", "-6", "-7", "-8"],
        "mode": ["nepali_en", "all_nepali"],
        "phrases": ["0", "1", "2-5", "6-20", "21+"],
        "speech_seconds": ["0-2", "2-5", "5-15", "15-60", "60+"],
        "words": ["0", "1-3", "4-10", "11-30", "31+"],
        "wait": ["none", "under 0.5 s", "0.5-1.5 s", "over 1.5 s"],
        "first_use_load": ["not a first use", "under 2 s", "2-4 s", "over 4 s"],
        "outcome": ["none", "kept", "edited", "undone", "deleted", "unknown"],
        "edited_share": ["none", "0", "1-10%", "11-30%", "31-60%", "over 60%", "unknown"],
        "transcript_restored": ["yes", "no"],
        "rules_enabled": ["none", "loanwords", "digits", "both"]
    ]
    static let voicePatterns = ["app_version": "unknown|[0-9]{1,5}(\\.[0-9]{1,5}){1,3}", "model_id": "[a-z0-9][a-z0-9.-]{0,39}@[0-9a-f]{40}"]
    private static func sanitizedVoice(_ properties: [String: Any]) -> [String: Any] {
        var safe: [String: Any] = ["$process_person_profile": false, "$geoip_disable": true, "$ip": ""]
        for (field, allowed) in voiceValues { if let value = properties[field] as? String, allowed.contains(value) { safe[field] = value } }
        for (field, pattern) in voicePatterns {
            if let value = properties[field] as? String, value.range(of: "\\A(?:\(pattern))\\z", options: .regularExpression) != nil { safe[field] = value }
        }
        return safe
    }
    private static func surface(_ event: Event?) -> String { event == .keyboardDay ? "keyboard" : "companion_app" }
    private static let measurementKeys: Set<String> = ["crash_count","hang_count","normal_exits","crash_exits","watchdog_exits","memory_exits","word_count"]
    func conversionCompleted(milliseconds: Double) {
        guard milliseconds.isFinite, milliseconds >= 0 else { return }
        conversionCount += 1
        guard conversionCount % 20 == 1 else { return }
        let bucket = milliseconds < 16 ? "under_16ms" : milliseconds < 50 ? "16_to_49ms" : milliseconds < 150 ? "50_to_149ms" : "150ms_plus"
        capture(.conversionMeasured, latencyBucket: bucket)
    }

    private var utcDay: Int { Int(floor(now().timeIntervalSince1970 / 86_400)) }

    private func ensureActiveDay() {
        guard activityDay != utcDay else { return }
        activityDay = utcDay
        capture(.appOpened)
    }

    /// A second boundary strips SDK enrichment and rejects unexpected events/values before disk/network.
    static func sanitized(event: String, properties: [String: Any]) -> [String: Any]? {
        guard let known = Event(rawValue: event) else { return nil }
        if known == .voiceDictation { return sanitizedVoice(properties) }
        var safe: [String: Any] = ["app": "neptype", "platform": "ios", "surface": surface(known),
                                   "schema_version": 1, "$process_person_profile": false,
                                   "$geoip_disable": true, "$ip": ""]
        for key in ["app_version", "app_build"] {
            if let value = properties[key] as? String,
               value.range(of: "^[0-9]+([.][0-9]+)*$", options: .regularExpression) != nil {
                safe[key] = value
            }
        }
        safe["is_test"] = properties["is_test"] as? Bool ?? true
        if let value = properties["mode"] as? String, Mode(rawValue: value) != nil { safe["mode"] = value }
        if let value = properties["choice_kind"] as? String, Choice(rawValue: value) != nil { safe["choice_kind"] = value }
        if let value = properties["choice_rank"] as? String, ChoiceRank(rawValue: value) != nil { safe["choice_rank"] = value }
        if let value = properties["choice_changed"] as? Bool { safe["choice_changed"] = value }
        if let value = properties["content_origin"] as? String, ContentOrigin(rawValue: value) != nil { safe["content_origin"] = value }
        if let value = properties["source"] as? String, AcquisitionSource(rawValue: value) != nil { safe["source"] = value }
        if let value = properties["keyboard_enabled"] as? Bool { safe["keyboard_enabled"] = value }
        if let value = properties["latency_bucket"] as? String, ["under_16ms","16_to_49ms","50_to_149ms","150ms_plus"].contains(value) { safe["latency_bucket"] = value }
        for key in measurementKeys {
            if let value = properties[key] as? Int, (0...1_000_000_000).contains(value) { safe[key] = value }
        }
        return safe
    }
}

#if !NEPTYPE_CONTAINER_TEST
/// Numeric OS reports only. Stack traces, exception messages and diagnostic JSON never leave the device.
private final class AppHealthMonitor: NSObject, MXMetricManagerSubscriber {
    static let shared = AppHealthMonitor()
    private var enabled = false
    private let defaults = UserDefaults.standard
    func start() {
        guard !enabled else { return }; enabled = true
        if defaults.object(forKey: "neptype.health.enabledSince") == nil { defaults.set(Date(),forKey:"neptype.health.enabledSince") }
        MXMetricManager.shared.add(self)
    }
    func stop() {
        enabled = false; MXMetricManager.shared.remove(self)
        defaults.removeObject(forKey: "neptype.health.enabledSince")
    }
    private func accepts(_ begin: Date, _ end: Date, kind: String) -> Bool {
        guard enabled, AppAnalytics.shared.isEnabled,
              let since = defaults.object(forKey: "neptype.health.enabledSince") as? Date, begin >= since else { return false }
        let key = "\(kind):\(begin.timeIntervalSince1970):\(end.timeIntervalSince1970)"
        var seen = defaults.stringArray(forKey:"neptype.health.receipts") ?? []
        guard !seen.contains(key) else { return false }
        seen.append(key); defaults.set(Array(seen.suffix(128)),forKey:"neptype.health.receipts")
        return true
    }
    func didReceive(_ payloads: [MXDiagnosticPayload]) {
        DispatchQueue.main.async {
            for payload in payloads where self.accepts(payload.timeStampBegin,payload.timeStampEnd,kind:"diagnostic") {
                AppAnalytics.shared.capture(.diagnosticReceived, measurements:["crash_count":payload.crashDiagnostics?.count ?? 0,"hang_count":payload.hangDiagnostics?.count ?? 0])
            }
        }
    }
    func didReceive(_ payloads: [MXMetricPayload]) {
        DispatchQueue.main.async {
            for payload in payloads {
                guard let exits = payload.applicationExitMetrics?.foregroundExitData,
                      self.accepts(payload.timeStampBegin,payload.timeStampEnd,kind:"exits") else { continue }
                AppAnalytics.shared.capture(.exitHealthReceived, measurements:[
                    "normal_exits":exits.cumulativeNormalAppExitCount,
                    "crash_exits":exits.cumulativeAbnormalExitCount + exits.cumulativeBadAccessExitCount + exits.cumulativeIllegalInstructionExitCount,
                    "watchdog_exits":exits.cumulativeAppWatchdogExitCount,
                    "memory_exits":exits.cumulativeMemoryResourceLimitExitCount])
            }
        }
    }
}
#endif
