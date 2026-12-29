import LocalAuthentication
import UIKit

/// Voice typing of the running app: the real library, microphone and port, put together once.
@MainActor enum AppVoice {
    static let shared = VoiceShared()
    static let model = VoiceModel(library: SpeechLibrary.shared, isSupported: SpeechLibrary.isSupported, identifier: SpeechLibrary.modelIdentifier,
                                  schedule: VoiceTime(), shared: shared, clock: { ProcessInfo.processInfo.systemUptime }) { SpeechLibrary.shared.unload() }
    static let permission = SystemMicrophonePermission()
    static let session: VoiceSessionModel = {
        let session = VoiceSessionModel(model: model, capture: Microphone(), permission: permission, surroundings: AppSurroundings())
        session.lastErrorCode = { SpeechLibrary.lastErrorCode }
        session.accessSeen = { KeyTapSettings().access == .on }
        session.hasPasscode = { LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) }
        return session
    }()
    /// This build and this device can do it, whatever the switch says.
    static let isSupported = SpeechLibrary.isSupported && VoiceShared.modelPresent()
    static var isOffered: Bool { isSupported && shared.isOn }
    static func practice() -> VoicePractice { VoicePractice(model: model, capture: Microphone(), permission: permission, session: session) }

    /// Once for each start of the app: a load that failed before may work now.
    static func appStarted() {
        shared.loadFailed = false
        VoiceActivity.endLeftovers()
        EndVoiceTypingIntent.end = { session.end(.person) }
    }
    /// neptype://voice. True when the voice screen is to be shown.
    static func opened(_ url: URL) -> Bool {
        guard url.scheme == VoiceLink.address.scheme, url.host == VoiceLink.address.host else { return false }
        guard isOffered else { shared.dropStamp(); return false }
        session.openedByAddress()
        return true
    }
}

@MainActor final class AppSurroundings: VoiceSurroundings {
    private var server: VoiceServer?, task = UIBackgroundTaskIdentifier.invalid

    func openPort(_ answer: @escaping @MainActor (VoiceLink.Request) -> VoiceLink.Reply) -> Bool {
        if server == nil { server = VoiceServer(answer) }
        return server!.open()
    }
    func closePort() { server?.close() }
    func keepRunning(_ expired: @escaping @MainActor () -> Void) {
        guard task == .invalid else { return }
        task = UIApplication.shared.beginBackgroundTask(withName: "voice typing") { [weak self] in
            MainActor.assumeIsolated { expired(); self?.stopRunning() }
        }
    }
    func stopRunning() {
        guard task != .invalid else { return }
        UIApplication.shared.endBackgroundTask(task)
        task = .invalid
    }
    func showActivity(_ on: Bool) { on ? VoiceActivity.show() : VoiceActivity.endLeftovers() }
    func hint() { VoiceLink.postHint() }
    var countsUse: Bool { AppAnalytics.shared.isEnabled }
    func count(_ fields: [String: String]) { AppAnalytics.shared.voiceDictation(fields) }
}
