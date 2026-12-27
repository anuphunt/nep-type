import AVFoundation

/// One captured buffer: one channel at the microphone's own rate.
public struct VoiceChunk: Equatable, Sendable {
    public var samples: [Float], rate: Double
    public init(samples: [Float], rate: Double) { self.samples = samples; self.rate = rate }
}

public enum VoiceCaptureError: Error, Equatable { case noDevice, busy, noSound, failed }

/// The microphone.
@MainActor public protocol VoiceCapture: AnyObject {
    var hasDevice: Bool { get }
    /// The rate of the input as it is now.
    var rate: Double { get }
    /// `receive` is called from the capture thread, one buffer at a time. `changed` is called when
    /// the system changed the audio configuration, which stops the engine.
    func start(receive: @escaping @Sendable (VoiceChunk) -> Void, changed: @escaping @MainActor @Sendable () -> Void) throws
    /// Continues in the new format after `changed`.
    func restart() throws
    /// Closes the microphone. No buffer arrives after this returns.
    func stop()
}

public enum MicrophoneAccess: Sendable { case undecided, allowed, denied }

@MainActor public protocol MicrophonePermission: AnyObject {
    var access: MicrophoneAccess { get }
    func request(_ answered: @escaping @MainActor @Sendable (Bool) -> Void)
}

@MainActor public protocol SecureInput: AnyObject { var isOn: Bool { get } }

public enum VoiceSamples {
    /// The rate a session starts at for a microphone: its own where the library takes it.
    public static func sessionRate(for rate: Double) -> Double { [16000, 44100, 48000].contains(rate) ? rate : 16000 }

    /// The mean of all channels, at the buffer's rate.
    public static func mono(_ buffer: AVAudioPCMBuffer) -> VoiceChunk {
        let rate = buffer.format.sampleRate, frames = Int(buffer.frameLength), channels = Int(buffer.format.channelCount)
        guard frames > 0, channels > 0, let data = buffer.floatChannelData else { return VoiceChunk(samples: [], rate: rate) }
        let interleaved = buffer.format.isInterleaved
        func sample(_ channel: Int, _ frame: Int) -> Float {
            interleaved ? data[0][frame * channels + channel] : data[channel][frame]
        }
        if channels == 1 { return VoiceChunk(samples: Array(UnsafeBufferPointer(start: data[0], count: frames)), rate: rate) }
        let mixed = (0..<frames).map { frame in (0..<channels).reduce(Float(0)) { $0 + sample($1, frame) } / Float(channels) }
        return VoiceChunk(samples: mixed, rate: rate)
    }
}

/// Converts one stream of buffers, keeping the filter's state between them.
final class RateConverter {
    let from: Double, to: Double
    private let converter: AVAudioConverter, input: AVAudioFormat, output: AVAudioFormat

    init?(from: Double, to: Double) {
        guard let input = AVAudioFormat(standardFormatWithSampleRate: from, channels: 1),
              let output = AVAudioFormat(standardFormatWithSampleRate: to, channels: 1),
              let converter = AVAudioConverter(from: input, to: output) else { return nil }
        // Without priming nothing is held back at the start, so the length comes out right.
        converter.primeMethod = .none
        (self.from, self.to, self.converter, self.input, self.output) = (from, to, converter, input, output)
    }

    func convert(_ samples: [Float]) -> [Float] {
        guard !samples.isEmpty, let source = AVAudioPCMBuffer(pcmFormat: input, frameCapacity: AVAudioFrameCount(samples.count)),
              let target = AVAudioPCMBuffer(pcmFormat: output, frameCapacity: AVAudioFrameCount(Double(samples.count) * to / from) + 64)
        else { return [] }
        source.frameLength = source.frameCapacity
        samples.withUnsafeBufferPointer { source.floatChannelData![0].update(from: $0.baseAddress!, count: samples.count) }
        // The converter calls this on the same thread, before convert returns.
        nonisolated(unsafe) var pending: AVAudioPCMBuffer? = source
        var error: NSError?
        converter.convert(to: target, error: &error) { _, status in
            guard let next = pending else { status.pointee = .noDataNow; return nil }
            pending = nil
            status.pointee = .haveData
            return next
        }
        return Array(UnsafeBufferPointer(start: target.floatChannelData![0], count: Int(target.frameLength)))
    }
}

/// Takes the captured buffers of one dictation to the session that is open, in order. While none
/// is open they wait in memory: during the model load, and between two phrases.
/// The lock is held while feeding, which only copies, so there is one feeder at a time.
final class VoiceFeed: @unchecked Sendable {
    enum Event: Equatable, Sendable { case firstAudio, endOfSpeech, limit, silence, failed(Int32) }

    static let silenceLimit = 8.0
    private let lock = NSLock()
    /// Set before the microphone opens. Called with the lock held, so it only passes the event on.
    var event: @Sendable (Event) -> Void = { _ in }
    private var held: [VoiceChunk] = [], converter: RateConverter?
    private var session: VoiceSession?
    private var accepting = false, last = false, closed = false, cancelled = false, heardAudio = false
    private var rate: Double, state: Int32 = 0
    /// Samples fed to the open session before any speech; nil once there was speech.
    private var quiet: Int?

    init(rate: Double) { self.rate = rate }

    /// From the capture thread.
    func receive(_ chunk: VoiceChunk) {
        guard !chunk.samples.isEmpty else { return }
        lock.lock(); defer { lock.unlock() }
        if closed { return }
        rate = chunk.rate
        if !heardAudio { heardAudio = true; event(.firstAudio) }
        if accepting, held.isEmpty { feed(chunk) } else { held.append(chunk) }
    }

    /// The rate for a session that would start now.
    var nextRate: Double { lock.withLock { VoiceSamples.sessionRate(for: held.first?.rate ?? rate) } }
    var hasHeld: Bool { lock.withLock { !held.isEmpty } }
    var isCancelled: Bool { lock.withLock { cancelled } }
    var isSpeech: Bool { lock.withLock { state == SpeechState.speech } }
    var partial: VoicePartial? { lock.withLock { accepting ? session : nil }?.partial() }

    /// Opens `session` and gives it what was held. `last`: the microphone is off and all that is
    /// left is one phrase, whatever pauses are in it. One buffer per lock, so capture never waits long.
    func open(_ session: VoiceSession, last: Bool) {
        lock.lock()
        self.session = session
        (accepting, self.last, state, quiet, converter) = (!cancelled, last, 0, 0, nil)
        if cancelled { session.cancel() }
        lock.unlock()
        while lock.withLock({
            guard accepting, !held.isEmpty else { return false }
            feed(held.removeFirst())
            return true
        }) {}
    }

    private func feed(_ chunk: VoiceChunk) {
        guard let session else { return }
        var samples = chunk.samples
        if chunk.rate != session.rate {
            if converter?.from != chunk.rate { converter = RateConverter(from: chunk.rate, to: session.rate) }
            samples = converter?.convert(samples) ?? []
        }
        guard let next = session.feed(samples) else { return }
        if next < 0 { accepting = false; event(.failed(next)); return }
        quiet = next == SpeechState.waiting ? quiet.map { $0 + samples.count } : nil
        state = next
        if next == SpeechState.limit { accepting = false; event(.limit) }
        else if last { return }
        else if next == SpeechState.endOfSpeech { accepting = false; event(.endOfSpeech) }
        else if let quiet, Double(quiet) >= Self.silenceLimit * session.rate { accepting = false; event(.silence) }
    }

    /// Stops feeding, so that later buffers are held for the next session.
    func pause() { lock.withLock { accepting = false; state = 0 } }
    /// Reports `firstAudio` once more, for a microphone that was opened again.
    func awaitAudio() { lock.withLock { heardAudio = false } }
    /// The microphone is off: a buffer still on its way is not kept.
    func close() { lock.withLock { closed = true } }
    func dropHeld() { lock.withLock { held = [] } }
    /// After the session was closed.
    func forget() { lock.withLock { session = nil } }

    /// From the main thread, also while `finish` runs.
    func cancel() {
        let session = lock.withLock {
            (accepting, closed, cancelled, held) = (false, true, true, [])
            return self.session
        }
        session?.cancel()
    }
}
