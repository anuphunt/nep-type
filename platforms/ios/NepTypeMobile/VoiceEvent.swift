import Foundation

/// What is counted about one dictation. Numbers only; the event has them as broad ranges
/// (shared/voice/analytics-schema.json).
struct VoiceTally {
    var mode = VoiceLink.Mode.mixed, rules = VoiceLink.Rules.none
    var phrases = 0, words = 0, speech = 0.0
    /// The slowest time from the end of a phrase to its text.
    var wait: Double?
    /// Only in the first dictation of a voice session.
    var load: Double?
    var stop = VoiceLink.Stop.person, code: Int32 = 0
    var report: VoiceLink.Report?

    mutating func inserted(_ text: String) {
        phrases += 1
        words += text.split(whereSeparator: \.isWhitespace).count
    }

    /// A value on the edge of two ranges is in the higher one.
    private static func range(_ value: Double, _ ranges: [(below: Double, name: String)], _ last: String) -> String {
        ranges.first { value < $0.below }?.name ?? last
    }
    func fields(model: String, version: String) -> [String: String] {
        let ended: String
        switch stop {
        case .person: ended = "person"
        case .changed: ended = "field_change"
        case .silence: ended = "silence"
        case .noSpeech: ended = "no_speech"
        case .limit: ended = "limit"
        case .cap: ended = "time_cap"
        case .interrupted: ended = "interrupted"
        case .error: ended = "error"
        }
        let report = phrases == 0 ? nil : report ?? VoiceLink.Report(outcome: .unknown, share: .unknown, restored: false)
        return [
            "platform": "ios", "app_version": version, "model_id": model, "ended_by": ended,
            "error_code": (-8 ... -1).contains(code) ? String(code) : "none",
            "mode": mode.rawValue, "rules_enabled": rules.rawValue,
            "phrases": Self.range(Double(phrases), [(1, "0"), (2, "1"), (6, "2-5"), (21, "6-20")], "21+"),
            "words": Self.range(Double(words), [(1, "0"), (4, "1-3"), (11, "4-10"), (31, "11-30")], "31+"),
            "speech_seconds": Self.range(speech, [(2, "0-2"), (5, "2-5"), (15, "5-15"), (60, "15-60")], "60+"),
            "wait": wait.map { Self.range($0, [(0.5, "under 0.5 s"), (1.5, "0.5-1.5 s")], "over 1.5 s") } ?? "none",
            "first_use_load": load.map { Self.range($0, [(2, "under 2 s"), (4, "2-4 s")], "over 4 s") } ?? "not a first use",
            "outcome": report?.outcome.rawValue ?? "none", "edited_share": report?.share.rawValue ?? "none",
            "transcript_restored": report?.restored == true ? "yes" : "no"
        ]
    }
}
