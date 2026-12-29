import ActivityKit
import AppIntents

/// In the Dynamic Island and on the Lock Screen while a voice session is on. In the app and in the
/// extension that draws it; the extension has no other code of NepType.
struct VoiceActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {}
}

/// End, from anywhere. iOS runs it in the app, which holds the microphone.
struct EndVoiceTypingIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "End voice typing"
    static let isDiscoverable = false
    /// Set by the app; the extension only draws the button.
    @MainActor static var end: () -> Void = {}
    func perform() async throws -> some IntentResult {
        await MainActor.run { Self.end() }
        return .result()
    }
}

@MainActor enum VoiceActivity {
    private static var current: Activity<VoiceActivityAttributes>?
    static func show() {
        guard current?.activityState != .active, ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        endLeftovers()
        current = try? Activity.request(attributes: VoiceActivityAttributes(), content: .init(state: .init(), staleDate: nil))
    }
    /// Also one that a stopped app left behind.
    static func endLeftovers() {
        current = nil
        // Listed now, so that one shown after this call stays.
        let old = Activity<VoiceActivityAttributes>.activities
        Task { for activity in old { await activity.end(nil, dismissalPolicy: .immediate) } }
    }
}
