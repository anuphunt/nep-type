import Foundation
import CNepTypeEngine

/// What a voice transcript is inserted as between the text before and after the caret. The
/// spacing and the words are the engine's; nothing here changes them.
public enum VoiceText: Equatable, Sendable {
    /// `text` goes in exactly as it is. `asHeard`: the same with the transcript's own words,
    /// only when the engine changed one.
    case insert(text: String, asHeard: String?)
    /// The engine gave nothing. A transcript that is not blank is then inserted as it is, so
    /// that nothing said is lost.
    case none

    /// Flags are the bits of `neptype_engine_voice_text`; the ones an engine does not know are ignored.
    public static func convert(_ transcript: String, before: String, after: String, mode: TypingLanguage, flags: UInt32) -> VoiceText {
        _ = RustEngine.ready
        guard let result = neptype_engine_voice_text(engine.handle, transcript, before, after, Int32(RustEngine.mode(mode)), flags) else { return .none }
        defer { neptype_result_destroy(result) }
        guard let output = neptype_result_output(result) else { return .none }
        let heard = neptype_result_candidate_count(result) > 0 ? neptype_result_candidate(result, 0).map { String(cString: $0) } : nil
        return .insert(text: String(cString: output), asHeard: heard)
    }

    /// The engine serializes calls on a handle, so one serves the process.
    private final class Engine: @unchecked Sendable { let handle = neptype_engine_create(nil) }
    private static let engine = Engine()
}
