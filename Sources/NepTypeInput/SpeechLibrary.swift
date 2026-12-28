#if NEPTYPE_VOICE
import CNepTypeVoice
import Foundation
import VoiceDictation

/// The voice library in this binary, with the model and the Intel runtime library of this bundle.
final class SpeechLibrary: VoiceLibrary {
    private let model: String

    /// Reads only what the bundle says and holds; nothing is opened before the first `load`.
    static func open(bundle: Bundle = .main) -> (library: SpeechLibrary, installation: VoiceInstallation) {
        let model = bundle.bundlePath + "/Contents/Resources/voice-model.bin"
        var installation = VoiceInstallation()
        #if arch(arm64)
        let architecture = "arm64"
        #else
        let architecture = "x86_64"
        #endif
        // Checks that the file is there; on Apple silicon it does nothing.
        let runtime = neptype_voice_set_runtime_library(bundle.bundlePath + "/Contents/Frameworks/libcactus.dylib")
        let architectures = bundle.object(forInfoDictionaryKey: "NepTypeVoiceArchitectures") as? [String] ?? []
        installation.supported = neptype_voice_supported() == 1 && architectures.contains(architecture)
        installation.minimumSystem = bundle.object(forInfoDictionaryKey: "NepTypeVoiceMinimumSystem") as? String ?? "13.0"
        let system = ProcessInfo.processInfo.operatingSystemVersion
        installation.system = [system.majorVersion, system.minorVersion, system.patchVersion]
        installation.filesPresent = runtime == 0 && FileManager.default.isReadableFile(atPath: model)
        return (SpeechLibrary(model: model), installation)
    }
    private init(model: String) { self.model = model }

    static var modelIdentifier: String { String(cString: neptype_voice_model_id()) }

    func load() -> Int32 { neptype_voice_load_path(model) }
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

    /// `--voice-check --require-model`: this slice loads the bundled model through the real
    /// library. Prints the model's identifier last. Needs no input method connection. Status 3:
    /// this build turns voice typing off for this slice.
    static func checkModel() -> Int32 {
        let (library, installation) = open()
        guard installation.supported else { print("Voice typing is turned off in this slice"); return 3 }
        guard installation.filesPresent else { print("Voice typing is not complete in this bundle"); return 1 }
        let code = library.load()
        guard code == 0 else { print("The voice model did not load: \(code)"); return 1 }
        guard let session = library.start(rate: 48000) else { print("No voice session: \(neptype_voice_last_error_code())"); return 1 }
        defer { library.destroy(session) }
        guard library.feed(session, [Float](repeating: 0, count: 48000)) == 0, let result = library.finish(session), result.contains("no_speech") else {
            print("A second of silence did not end as no speech"); return 1
        }
        print(modelIdentifier)
        return 0
    }
}
#endif
