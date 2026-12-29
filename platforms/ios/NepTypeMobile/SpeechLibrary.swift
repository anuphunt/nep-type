import CNepTypeVoice
import Foundation

/// The voice library in the app, with the model of its bundle. Nothing is opened before `load`.
final class SpeechLibrary: VoiceLibrary {
    static let shared = SpeechLibrary()
    private let model = Bundle.main.bundlePath + "/" + VoiceShared.modelName

    /// False in a build without voice typing and in the Intel simulator.
    static var isSupported: Bool { neptype_voice_supported() == 1 && VoiceShared.architectureFits && VoiceShared.modelPresent() }
    static var modelIdentifier: String { String(cString: neptype_voice_model_id()) }
    static var lastErrorCode: Int32 { neptype_voice_last_error_code() }

    func load() -> Int32 { neptype_voice_load_path(model) }
    func unload() { neptype_voice_unload() }
    func start(rate: UInt32) -> UnsafeMutableRawPointer? { neptype_voice_session_start(rate) }
    func feed(_ session: UnsafeMutableRawPointer, _ samples: [Float]) -> Int32 {
        neptype_voice_session_feed_f32(session, samples, Int32(samples.count))
    }
    func partial(_ session: UnsafeMutableRawPointer) -> String? { Self.take(neptype_voice_session_partial(session)) }
    func finish(_ session: UnsafeMutableRawPointer) -> String? { Self.take(neptype_voice_session_finish(session)) }
    func cancel(_ session: UnsafeMutableRawPointer) { neptype_voice_session_cancel(session) }
    func destroy(_ session: UnsafeMutableRawPointer) { neptype_voice_session_destroy(session) }

    private static func take(_ text: UnsafeMutablePointer<CChar>?) -> String? {
        defer { neptype_voice_string_destroy(text) }
        return text.map { String(cString: $0) }
    }
}
