import Foundation

// Stand-ins for the microphone, the model and the clock, for the unit tests and for the input
// method's --voice-check. Nothing else uses them.

/// Virtual time. Background work runs when `run` is called, or right away with `runsBackground`.
@MainActor public final class FakeSchedule: VoiceSchedule {
    private final class Timer: VoiceTimer {
        let due: Double, work: @MainActor @Sendable () -> Void
        var live = true
        init(_ due: Double, _ work: @escaping @MainActor @Sendable () -> Void) { self.due = due; self.work = work }
        func cancel() { live = false }
    }
    private final class Queues: @unchecked Sendable {
        let lock = NSLock()
        var background: [@Sendable () -> Void] = [], main: [@MainActor @Sendable () -> Void] = []
    }
    private nonisolated let queues = Queues()
    private var timers: [Timer] = []
    public private(set) var now = 0.0
    public var runsBackground = true
    public init() {}

    public func after(_ seconds: Double, _ work: @escaping @MainActor @Sendable () -> Void) -> VoiceTimer {
        let timer = Timer(now + seconds, work)
        timers.append(timer)
        return timer
    }
    public nonisolated func background(_ work: @escaping @Sendable () -> Void) { queues.lock.withLock { queues.background.append(work) } }
    public nonisolated func main(_ work: @escaping @MainActor @Sendable () -> Void) { queues.lock.withLock { queues.main.append(work) } }

    public var waitingBackground: Int { queues.lock.withLock { queues.background.count } }
    /// One piece of background work, and what it sends to the main thread.
    public func runBackground() {
        guard let work = queues.lock.withLock({ queues.background.isEmpty ? nil : queues.background.removeFirst() }) else { return }
        work()
        settle()
    }
    public func settle() {
        while true {
            if let work = queues.lock.withLock({ queues.main.isEmpty ? nil : queues.main.removeFirst() }) { work(); continue }
            guard runsBackground, waitingBackground > 0 else { return }
            queues.lock.withLock { queues.background.removeFirst() }()
        }
    }
    public func advance(_ seconds: Double) {
        let end = now + seconds
        settle()
        while let next = timers.filter({ $0.live && $0.due <= end + 1e-9 }).min(by: { $0.due < $1.due }) {
            now = max(now, next.due)
            next.live = false
            next.work()
            settle()
            timers.removeAll { !$0.live }
        }
        now = end
    }
}

@MainActor public final class FakeCapture: VoiceCapture {
    public var hasDevice = true, rate = 48000.0, failure: VoiceCaptureError?, restartFails = false
    public private(set) var isOn = false, opened = 0, restarts = 0
    private var receive: (@Sendable (VoiceChunk) -> Void)?, changed: (@MainActor @Sendable () -> Void)?
    public init() {}
    public func start(receive: @escaping @Sendable (VoiceChunk) -> Void, changed: @escaping @MainActor @Sendable () -> Void) throws {
        if let failure { throw failure }
        (self.receive, self.changed, isOn) = (receive, changed, true)
        opened += 1
    }
    public func restart() throws { restarts += 1; if restartFails { throw VoiceCaptureError.failed } }
    public func stop() { isOn = false; receive = nil }
    /// `seconds` of sound whose samples all have the value `level` (see FakeLibrary).
    public func hear(_ level: Float, seconds: Double = 0.1) {
        for _ in 0..<max(1, Int((seconds * 10).rounded())) { receive?(VoiceChunk(samples: [Float](repeating: level, count: Int(rate / 10)), rate: rate)) }
    }
    public func hear(_ chunk: VoiceChunk) { receive?(chunk) }
    public func change() { changed?() }
}

/// Understands made-up sound: the first sample of a buffer is the state `feed` returns for it, 0
/// to 3, or a negative error code. A fraction is kept, so a test can number its buffers.
public final class FakeLibrary: VoiceLibrary, @unchecked Sendable {
    public struct Session: Sendable { public var rate: UInt32, heard: [Float] = [], samples = 0, cancelled = false, finished = false, destroyed = false }
    private let lock = NSLock()
    private var all: [Session] = [], scripted: [String] = [], loads = 0, wrong: [String] = []
    private var loadCode: Int32 = 0, starts = true, words = VoicePartial()
    public init() {}

    public var sessions: [Session] { lock.withLock { all } }
    public var loadCount: Int { lock.withLock { loads } }
    /// Calls the real library must never get.
    public var misuse: [String] { lock.withLock { wrong } }
    public func setLoadCode(_ code: Int32) { lock.withLock { loadCode = code } }
    public func setStarts(_ on: Bool) { lock.withLock { starts = on } }
    public func setPartial(_ value: VoicePartial) { lock.withLock { words = value } }
    /// The result of each next `finish`, in order.
    public func script(text: String, status: String = "ok", code: Int = 0) {
        let data = try! JSONSerialization.data(withJSONObject: ["status": status, "code": code, "text": text])
        lock.withLock { scripted.append(String(decoding: data, as: UTF8.self)) }
    }

    private func use<T>(_ session: UnsafeMutableRawPointer, _ call: String, _ work: (inout Session) -> T) -> T {
        lock.withLock {
            let index = Int(bitPattern: session) - 1
            if all[index].destroyed { wrong.append(call + " after destroy") }
            return work(&all[index])
        }
    }
    public func load() -> Int32 { lock.withLock { loads += 1; return loadCode } }
    public func start(rate: UInt32) -> UnsafeMutableRawPointer? {
        lock.withLock {
            if all.contains(where: { !$0.destroyed }) { wrong.append("a second session") }
            guard starts else { return nil }
            all.append(Session(rate: rate))
            return UnsafeMutableRawPointer(bitPattern: all.count)
        }
    }
    public func feed(_ session: UnsafeMutableRawPointer, _ samples: [Float]) -> Int32 {
        use(session, "feed") { $0.heard.append(samples.first ?? 0); $0.samples += samples.count; return Int32((samples.first ?? 0).rounded(.down)) }
    }
    public func partial(_ session: UnsafeMutableRawPointer) -> String? {
        let words = lock.withLock { self.words }
        return use(session, "partial") { _ in
            String(decoding: try! JSONSerialization.data(withJSONObject: ["state": 1, "committed": words.committed, "pending": words.pending]), as: UTF8.self)
        }
    }
    public func finish(_ session: UnsafeMutableRawPointer) -> String? {
        let cancelled = use(session, "finish") { $0.finished = true; return $0.cancelled }
        if cancelled { return #"{"status":"cancelled","code":0,"text":""}"# }
        return lock.withLock { scripted.isEmpty ? #"{"status":"no_speech","code":0,"text":""}"# : scripted.removeFirst() }
    }
    public func cancel(_ session: UnsafeMutableRawPointer) { use(session, "cancel") { $0.cancelled = true } }
    public func destroy(_ session: UnsafeMutableRawPointer) { use(session, "destroy") { $0.destroyed = true } }
}

@MainActor public final class FakePermission: MicrophonePermission {
    public var access = MicrophoneAccess.allowed
    public private(set) var requests = 0
    private var answered: (@MainActor @Sendable (Bool) -> Void)?
    public init() {}
    public func request(_ answered: @escaping @MainActor @Sendable (Bool) -> Void) { requests += 1; self.answered = answered }
    public func answer(_ allowed: Bool) { access = allowed ? .allowed : .denied; answered?(allowed); answered = nil }
}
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
