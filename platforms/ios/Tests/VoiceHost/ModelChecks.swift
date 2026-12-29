import AVFoundation
import UIKit

/// The voice library and the model the app ships, through the practice recorder, on recorded sound.
@MainActor final class ModelChecks {
    let check: (String, Bool) -> Void
    init(_ check: @escaping (String, Bool) -> Void) { self.check = check }

    private func until(_ seconds: Double, _ done: () -> Bool) -> Bool {
        let end = Date() + seconds
        while !done(), Date() < end { RunLoop.main.run(until: Date() + 0.01) }
        return done()
    }
    private func sound(_ file: URL) -> VoiceChunk? {
        guard let audio = try? AVAudioFile(forReading: file), let buffer = AVAudioPCMBuffer(pcmFormat: audio.processingFormat, frameCapacity: AVAudioFrameCount(audio.length)),
              (try? audio.read(into: buffer)) != nil else { return nil }
        return VoiceSamples.mono(buffer)
    }
    /// Everything in the app's folder but the pictures of the screens. The system writes its own files in the last three.
    static func files(_ ignored: [String] = ["SplashBoard", "Saved Application State", "Preferences"]) -> [String: Data] {
        let home = URL(fileURLWithPath: NSHomeDirectory())
        var found: [String: Data] = [:]
        for case let file as URL in FileManager.default.enumerator(at: home, includingPropertiesForKeys: [.isRegularFileKey])! {
            guard (try? file.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true, file.pathExtension != "png",
                  !ignored.contains(where: { file.path.contains("/\($0)/") }) else { continue }
            found[file.path.replacingOccurrences(of: home.path, with: "")] = (try? Data(contentsOf: file)) ?? Data()
        }
        return found
    }

    static var settings: NSDictionary { (UserDefaults.standard.persistentDomain(forName: Bundle.main.bundleIdentifier!) ?? [:]) as NSDictionary }

    func run() {
        // What both programs were told in every other check is in no file and in no setting.
        let said = ["नमस्ते", "अफिस", "म आज office जान्छु"], kept = Self.files(["SplashBoard"])
        for (file, data) in kept {
            for words in said where data.range(of: Data(words.utf8)) != nil || data.range(of: words.data(using: .utf16LittleEndian)!) != nil || data.range(of: words.data(using: .utf16BigEndian)!) != nil {
                print("INFO words are in \(file)"); check("nothing_said_is_in_a_file", false)
            }
        }
        check("nothing_said_is_in_a_file", true)

        guard SpeechLibrary.isSupported else { check("real_library", false); return }
        let before = Self.files(), settings = Self.settings
        let r = Rig(), capture = FakeCapture(), time = VoiceTime()
        let model = VoiceModel(library: SpeechLibrary.shared, isSupported: true, identifier: SpeechLibrary.modelIdentifier, schedule: time, shared: r.shared,
                               clock: { ProcessInfo.processInfo.systemUptime }) { SpeechLibrary.shared.unload() }
        let practice = VoicePractice(model: model, capture: capture, permission: r.permission, session: r.session)
        practice.open()
        let folder = Bundle.main.bundleURL.appendingPathComponent("fixtures")
        let recordings = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil))?.filter { $0.pathExtension == "wav" } ?? []
        let words = (try? JSONDecoder().decode([String: String].self, from: Data(contentsOf: folder.appendingPathComponent("speech.json")))) ?? [:]
        check("real_recordings", words.count >= 2 && recordings.count >= words.count + 10)
        for file in recordings.sorted(by: { $0.path < $1.path }) {
            let name = file.deletingPathExtension().lastPathComponent
            guard let chunk = sound(file) else { check("real_\(name)_read", false); continue }
            capture.rate = chunk.rate
            practice.tap()
            guard until(20, { capture.isOn }) else { check("real_\(name)_ready", false); continue }
            // As from a microphone, only faster.
            var start = 0
            while start < chunk.samples.count, capture.isOn {
                let end = min(chunk.samples.count, start + Int(chunk.rate / 10))
                capture.hear(VoiceChunk(samples: Array(chunk.samples[start..<end]), rate: chunk.rate))
                RunLoop.main.run(until: Date() + 0.002)
                start = end
            }
            if practice.state == .listening { practice.tap() }
            check("real_\(name)_ends", until(20) { !practice.state.isTrying })
            if let reference = words[name] {
                var text = ""
                if case .success(let got) = practice.state { text = got }
                func letters(_ text: String) -> Set<String> { Set(text.split { !$0.isLetter }.map(String.init)) }
                let share = Double(letters(reference).intersection(letters(text)).count) / Double(max(1, letters(reference).count))
                print("INFO \(name): \(Int(share * 100))% of the words"); check("real_\(name)_recognised", share >= 0.4)
                practice.tryAgain()
            } else if case .success(let text) = practice.state { print("INFO \(name) gave \(text.count) letters"); check("real_\(name)_no_text", false); practice.tryAgain() } else { check("real_\(name)_no_text", true) }
        }
        practice.leave()
        var unloaded = false
        time.background { DispatchQueue.main.async { MainActor.assumeIsolated { unloaded = true } } }
        check("real_unload", until(5) { unloaded })
        let after = Self.files(), changed = Set(before.keys).union(after.keys).filter { before[$0] != after[$0] }.sorted()
        if !changed.isEmpty { print("INFO changed files: \(changed)") }
        check("real_library_leaves_no_file", changed.isEmpty)
        check("real_library_changes_no_setting", settings == Self.settings)
    }
}
