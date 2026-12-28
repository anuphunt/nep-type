#if NEPTYPE_VOICE
import AppKit
import AVFoundation
import Carbon
import NepaliCore
import Security
import VoiceDictation

/// Voice typing of this process: one dictation at a time, for whichever app is active.
@MainActor enum VoiceInput {
    static var typing: VoiceTyping?
    /// The controller of the active app.
    static weak var active: NepTypeInputController?
    static var settings = VoiceSettings(.standard)
    static var modelIdentifier = ""
    /// Transcript, text before and after, mode and flags to what goes in. Replaced in --voice-check.
    static var convert: (String, String, String, TypingLanguage, UInt32) -> VoiceText = {
        VoiceText.convert($0, before: $1, after: $2, mode: $3, flags: $4)
    }
    private static var practice: PracticeListener?

    static func start() {
        let (library, installation) = SpeechLibrary.open()
        modelIdentifier = SpeechLibrary.modelIdentifier
        let voice = VoiceTyping(library: library, capture: Microphone(), permission: SystemPermission(), secureInput: SystemSecureInput(),
                                schedule: SystemSchedule(), display: VoicePanel(), installation: installation,
                                switchedOn: { VoiceSwitch.shared()?.isOn ?? true })
        typing = voice
        let center = DistributedNotificationCenter.default()
        let listener = PracticeListener(voice: voice, app: Bundle.main.object(forInfoDictionaryKey: "NepTypeAppIdentifier") as? String ?? "",
                                        team: PracticeListener.signature(of: nil).team, front: PracticeListener.frontProgram) {
            center.postNotificationName(VoicePracticeChannel.states, object: $0, userInfo: nil, deliverImmediately: true)
        }
        practice = listener
        center.addObserver(listener, selector: #selector(PracticeListener.received(_:)), name: VoicePracticeChannel.requests, object: nil,
                           suspensionBehavior: .deliverImmediately)
    }

    /// Which model is in this build, and why it did not load, for a bug report.
    static var toolTip: String { modelIdentifier + (typing?.loadFailure.map { " (error \($0))" } ?? "") }

    static let microphoneSettings = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")!
    static var open: (URL) -> Void = { NSWorkspace.shared.open($0) }
    static func openMicrophoneSettings() { open(microphoneSettings) }
}

/// The input method's side of the practice screen. A message is only a hint to look: the
/// microphone opens for a mark in the box of the genuine app, and for nothing else.
@MainActor final class PracticeListener: NSObject {
    private let voice: VoiceTyping, front: () -> VoicePracticeGate.Program, send: (String) -> Void
    private var gate: VoicePracticeGate
    /// The try that is running or was the last.
    private var number: UInt64?

    init(voice: VoiceTyping, app: String, team: String?, front: @escaping () -> VoicePracticeGate.Program, send: @escaping (String) -> Void) {
        (self.voice, self.front, self.send) = (voice, front, send)
        gate = VoicePracticeGate(app: app, team: team)
    }

    @objc nonisolated func received(_ notification: Notification) {
        let value = notification.object as? String
        DispatchQueue.main.async { MainActor.assumeIsolated { self.receive(value) } }
    }

    func receive(_ value: String?) {
        guard let message = VoicePracticeMessage<VoicePracticeRequest>(value) else { return }
        switch message.word {
        case .check: send(VoicePracticeMessage(voice.practiceState, number: message.number).value)
        case .stop: if message.number == number { voice.stopPractice() }
        case .end: if message.number == number { voice.endPractice() }
        case .start:
            guard let host = VoiceInput.active else { return }
            let field = host.voicePracticeField()
            // Looking up a signature takes a moment, so only with a mark in the box.
            guard VoicePracticeMark(field.text) != nil,
                  case .accepted(let number) = gate.check(text: field.text, client: field.application, front: front()) else { return }
            self.number = number
            voice.practise(host: host) { [send] in send(VoicePracticeMessage($0, number: number).value) }
        }
    }

    static func frontProgram() -> VoicePracticeGate.Program {
        guard let app = NSWorkspace.shared.frontmostApplication else { return .init(identifier: nil, team: nil, valid: false) }
        let signature = signature(of: app.processIdentifier)
        return .init(identifier: app.bundleIdentifier, team: signature.team, valid: signature.valid)
    }
    /// The Team ID of a running program, nil for this one or without one.
    static func signature(of process: pid_t?) -> (team: String?, valid: Bool) {
        var code: SecCode?, file: SecStaticCode?, info: CFDictionary?
        let found = process.map { SecCodeCopyGuestWithAttributes(nil, [kSecGuestAttributePid: $0] as CFDictionary, [], &code) } ?? SecCodeCopySelf([], &code)
        guard found == errSecSuccess, let code else { return (nil, false) }
        let valid = SecCodeCheckValidity(code, [], nil) == errSecSuccess
        guard SecCodeCopyStaticCode(code, [], &file) == errSecSuccess, let file,
              SecCodeCopySigningInformation(file, SecCSFlags(rawValue: kSecCSSigningInformation), &info) == errSecSuccess else { return (nil, false) }
        return ((info as? [String: Any])?[kSecCodeInfoTeamIdentifier as String] as? String, valid)
    }
}

/// The default microphone, open only during a dictation. Nothing of the sound is stored.
@MainActor final class Microphone: VoiceCapture {
    private var engine: AVAudioEngine?, observer: NSObjectProtocol?
    /// Counts the engines that were closed.
    private var closed = 0
    private var receive: (@Sendable (VoiceChunk) -> Void)?, changed: (@MainActor @Sendable () -> Void)?

    var hasDevice: Bool { AVCaptureDevice.default(for: .audio) != nil }
    var rate: Double { prepared().inputNode.outputFormat(forBus: 0).sampleRate }

    private func prepared() -> AVAudioEngine {
        if let engine { return engine }
        let new = AVAudioEngine()
        engine = new
        return new
    }

    func start(receive: @escaping @Sendable (VoiceChunk) -> Void, changed: @escaping @MainActor @Sendable () -> Void) throws {
        (self.receive, self.changed) = (receive, changed)
        try run()
    }
    /// A new engine takes the new device and its format.
    func restart() throws {
        close()
        try run()
    }

    private func run() throws {
        guard let receive, let changed else { throw VoiceCaptureError.failed }
        let engine = prepared(), input = engine.inputNode, format = input.outputFormat(forBus: 0)
        // Without a working device the format is empty, and a tap on it stops the process.
        guard format.sampleRate > 0, format.channelCount > 0 else { throw hasDevice ? VoiceCaptureError.noSound : .noDevice }
        // Both run on other threads, so neither may belong to the main one.
        let tap: @Sendable (AVAudioPCMBuffer, AVAudioTime) -> Void = { buffer, _ in receive(VoiceSamples.mono(buffer)) }
        // The engine waits for the observer, so taking it apart in here can lock up. By the time
        // the main thread gets to it, this engine may be closed.
        let turn = closed
        observer = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: nil) { @Sendable [weak self] _ in
            DispatchQueue.main.async { [weak self] in
                MainActor.assumeIsolated { if self?.closed == turn { changed() } }
            }
        }
        input.installTap(onBus: 0, bufferSize: AVAudioFrameCount(format.sampleRate / 10), format: format, block: tap)
        do {
            engine.prepare()
            try engine.start()
        } catch {
            close()
            throw Self.reason((error as NSError).code)
        }
    }

    nonisolated static func reason(_ code: Int) -> VoiceCaptureError {
        switch OSStatus(truncatingIfNeeded: code) {
        case kAudioDevicePermissionsError: .busy // another app took the device for itself
        case kAudioHardwareNotRunningError, kAudioHardwareNotReadyError: .noSound
        case kAudioHardwareBadDeviceError: .noDevice
        default: .failed
        }
    }

    private func close() {
        closed += 1
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
        if let engine {
            engine.inputNode.removeTap(onBus: 0)
            engine.stop()
        }
        engine = nil
    }
    func stop() {
        close()
        (receive, changed) = (nil, nil)
    }
}

@MainActor final class SystemPermission: MicrophonePermission {
    var access: MicrophoneAccess {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: .allowed
        case .notDetermined: .undecided
        default: .denied
        }
    }
    func request(_ answered: @escaping @MainActor @Sendable (Bool) -> Void) {
        AVCaptureDevice.requestAccess(for: .audio) { @Sendable allowed in
            DispatchQueue.main.async { MainActor.assumeIsolated { answered(allowed) } }
        }
    }
}
@MainActor final class SystemSecureInput: SecureInput { var isOn: Bool { IsSecureEventInputEnabled() } }

/// The main run loop and one serial queue.
final class SystemSchedule: VoiceSchedule {
    @MainActor private final class Alarm: VoiceTimer {
        private var timer: Timer?
        init(_ seconds: Double, _ work: @escaping @MainActor @Sendable () -> Void) {
            let timer = Timer(timeInterval: seconds, repeats: false) { @Sendable _ in MainActor.assumeIsolated { work() } }
            // Also while a menu is open.
            RunLoop.main.add(timer, forMode: .common)
            self.timer = timer
        }
        func cancel() { timer?.invalidate(); timer = nil }
    }
    private let queue = DispatchQueue(label: "app.neptype.voice", qos: .userInitiated)
    @MainActor func after(_ seconds: Double, _ work: @escaping @MainActor @Sendable () -> Void) -> VoiceTimer { Alarm(seconds, work) }
    func background(_ work: @escaping @Sendable () -> Void) { queue.async(execute: work) }
    func main(_ work: @escaping @MainActor @Sendable () -> Void) { DispatchQueue.main.async { MainActor.assumeIsolated { work() } } }
}
#endif
