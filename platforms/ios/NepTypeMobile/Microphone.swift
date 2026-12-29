import AVFoundation
import UIKit

/// The microphone of a voice session or of a practice, always the built-in one.
@MainActor final class Microphone: VoiceCapture {
    private var engine = AVAudioEngine()
    private var receive: (@Sendable (VoiceChunk) -> Void)?
    private var observer: NSObjectProtocol?
    /// A practice can run during a voice session. The audio session is for both, so the last one ends it.
    private static var running = 0

    var hasDevice: Bool { AVAudioSession.sharedInstance().isInputAvailable }
    var rate: Double { engine.inputNode.outputFormat(forBus: 0).sampleRate }

    /// Bluetooth headphones would otherwise drop to call quality.
    static func preferred(_ inputs: [AVAudioSession.Port]) -> Int? { inputs.firstIndex(of: .builtInMic) }

    func start(receive: @escaping @Sendable (VoiceChunk) -> Void, changed: @escaping @MainActor @Sendable () -> Void) throws {
        let audio = AVAudioSession.sharedInstance()
        do {
            // Music goes on, through the speaker or headphones it was on.
            try audio.setCategory(.playAndRecord, mode: .default, options: [.mixWithOthers, .defaultToSpeaker, .allowBluetoothA2DP])
            try? audio.setAllowHapticsAndSystemSoundsDuringRecording(true)
            try? audio.setPreferredSampleRate(48000)
            try audio.setActive(true)
        } catch let error as NSError {
            let busy: [AVAudioSession.ErrorCode] = [.insufficientPriority, .cannotInterruptOthers, .isBusy, .siriIsRecording]
            throw busy.contains { $0.rawValue == error.code } ? VoiceCaptureError.busy : .noSound
        }
        if let inputs = audio.availableInputs, let index = Self.preferred(inputs.map(\.portType)) { try? audio.setPreferredInput(inputs[index]) }
        // One from before a reset of iOS's media services no longer works.
        engine = AVAudioEngine()
        self.receive = receive
        Self.running += 1
        observer = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { _ in
            MainActor.assumeIsolated { changed() }
        }
        try restart()
    }

    func restart() throws {
        guard let receive else { return }
        let input = engine.inputNode, format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { throw VoiceCaptureError.noSound }
        input.removeTap(onBus: 0)
        input.installTap(onBus: 0, bufferSize: AVAudioFrameCount(format.sampleRate / 10), format: format) { buffer, _ in receive(VoiceSamples.mono(buffer)) }
        engine.prepare()
        do { try engine.start() } catch { throw VoiceCaptureError.noSound }
    }

    func stop() {
        guard receive != nil else { return }
        observer.map(NotificationCenter.default.removeObserver)
        observer = nil
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        receive = nil
        Self.running -= 1
        if Self.running == 0 { try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) }
    }
}

@MainActor final class SystemMicrophonePermission: MicrophonePermission {
    var access: MicrophoneAccess {
        switch AVAudioApplication.shared.recordPermission {
        case .granted: return .allowed
        case .denied: return .denied
        default: return .undecided
        }
    }
    func request(_ answered: @escaping @MainActor @Sendable (Bool) -> Void) {
        AVAudioApplication.requestRecordPermission { allowed in DispatchQueue.main.async { answered(allowed) } }
    }
}
