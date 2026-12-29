import Foundation

// Stand-ins for what only the Mac dictation has. The rest are in VoiceFakes.swift, which iOS shares.

@MainActor public final class FakeSecureInput: SecureInput { public var isOn = false; public init() {} }

@MainActor public final class FakeDisplay: VoiceDisplay {
    public private(set) var state = VoicePanelState.hidden, asHeard = false, history: [VoicePanelState] = [], announcements: [String] = []
    public init() {}
    public func show(_ state: VoicePanelState, asHeard: Bool, host: VoiceHost?) {
        if state != self.state { history.append(state) }
        (self.state, self.asHeard) = (state, asHeard)
    }
    public func announce(_ text: String) { announcements.append(text) }
}
