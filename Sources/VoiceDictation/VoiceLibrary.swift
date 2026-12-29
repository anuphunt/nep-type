import Foundation

/// The voice library's calls (shared/include/neptype_voice.h), so the dictation can be tested
/// without a model or a microphone.
public protocol VoiceLibrary: AnyObject, Sendable {
    /// Loads the bundled model. 0, or an error code. Slow: never on the main thread.
    func load() -> Int32
    /// A session at 16000, 44100 or 48000 Hz, or nil on an error.
    func start(rate: UInt32) -> UnsafeMutableRawPointer?
    /// A state of 0 to 3, or an error code below 0.
    func feed(_ session: UnsafeMutableRawPointer, _ samples: [Float]) -> Int32
    func partial(_ session: UnsafeMutableRawPointer) -> String?
    /// Transcribes on the calling thread and returns the result as JSON.
    func finish(_ session: UnsafeMutableRawPointer) -> String?
    func cancel(_ session: UnsafeMutableRawPointer)
    func destroy(_ session: UnsafeMutableRawPointer)
}

/// What `feed` returns when it is not an error.
enum SpeechState {
    static let waiting: Int32 = 0, speech: Int32 = 1, endOfSpeech: Int32 = 2, limit: Int32 = 3
}

/// Text of the phrase being spoken. For the panel only, never for the document.
public struct VoicePartial: Equatable, Sendable {
    public var committed = "", pending = ""
    public init(committed: String = "", pending: String = "") { self.committed = committed; self.pending = pending }
}

enum VoiceResult: Equatable, Sendable {
    case text(String, limit: Bool), noSpeech, cancelled, error(Int32)

    init(json: String?) {
        guard let json, let value = try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any],
              let status = value["status"] as? String else { self = .error(0); return }
        let text = value["text"] as? String ?? ""
        switch status {
        case "ok", "limit":
            let blank = text.allSatisfy(\.isWhitespace)
            // The core never sends empty text here; if it did, nothing was said.
            self = blank ? .noSpeech : .text(text, limit: status == "limit")
        case "no_speech": self = .noSpeech
        case "cancelled": self = .cancelled
        default: self = .error((value["code"] as? NSNumber)?.int32Value ?? 0)
        }
    }
}

/// The only holder of a session pointer. Calls may come from three threads; `close` waits for
/// the ones in progress, so none reaches the library after the session is destroyed.
final class VoiceSession: @unchecked Sendable {
    private let library: VoiceLibrary
    private let pointer: UnsafeMutableRawPointer
    let rate: Double
    private let state = NSCondition()
    private var calls = 0, closed = false

    static func start(_ library: VoiceLibrary, rate: Double) -> VoiceSession? {
        library.start(rate: UInt32(rate)).map { VoiceSession(library, $0, rate) }
    }
    private init(_ library: VoiceLibrary, _ pointer: UnsafeMutableRawPointer, _ rate: Double) {
        self.library = library; self.pointer = pointer; self.rate = rate
    }

    /// The lock only counts; it is not held during the call, so `cancel` gets past `finish`.
    private func call<T>(_ work: (UnsafeMutableRawPointer) -> T) -> T? {
        state.lock()
        if closed { state.unlock(); return nil }
        calls += 1
        state.unlock()
        defer { state.lock(); calls -= 1; state.broadcast(); state.unlock() }
        return work(pointer)
    }

    /// nil once the session is closed.
    func feed(_ samples: [Float]) -> Int32? { call { library.feed($0, samples) } }
    func partial() -> VoicePartial? {
        guard let json = call({ library.partial($0) }) ?? nil,
              let value = try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any] else { return nil }
        return VoicePartial(committed: value["committed"] as? String ?? "", pending: value["pending"] as? String ?? "")
    }
    func finish() -> VoiceResult { VoiceResult(json: finishJSON()) }
    /// The whole result, for iOS, which also needs the length of the speech.
    func finishJSON() -> String? { call { library.finish($0) } ?? nil }
    func cancel() { call { library.cancel($0) } }

    /// On the voice queue, after `finish` has returned or in place of it.
    func close() {
        state.lock()
        if closed { state.unlock(); return }
        closed = true
        while calls > 0 { state.wait() }
        state.unlock()
        library.destroy(pointer)
    }
}
