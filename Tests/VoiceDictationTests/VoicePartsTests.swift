import AVFoundation
import XCTest
@testable import VoiceDictation

final class VoicePartsTests: XCTestCase {
    private func buffer(_ rate: Double, channels: AVAudioChannelCount, seconds: Double = 1) -> AVAudioPCMBuffer {
        let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: channels)!
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(rate * seconds))!
        buffer.frameLength = buffer.frameCapacity
        for channel in 0..<Int(channels) {
            for frame in 0..<Int(buffer.frameLength) { buffer.floatChannelData![channel][frame] = channel == 0 ? 0.5 : -0.25 }
        }
        return buffer
    }

    func testMixdownKeepsTheRateAndAveragesTheChannels() {
        let stereo = VoiceSamples.mono(buffer(48000, channels: 2))
        XCTAssertEqual(stereo.samples.count, 48000)
        XCTAssertEqual(stereo.samples[100], 0.125)
        XCTAssertEqual(VoiceSamples.sessionRate(for: stereo.rate), 48000)
        let mono = VoiceSamples.mono(buffer(44100, channels: 1))
        XCTAssertEqual(mono.samples.count, 44100)
        XCTAssertEqual(VoiceSamples.sessionRate(for: mono.rate), 44100)
        XCTAssertEqual(VoiceSamples.sessionRate(for: 16000), 16000)
    }

    func testOtherRatesBecome16kHzAcrossBuffers() throws {
        for rate in [96000.0, 24000, 8000] {
            XCTAssertEqual(VoiceSamples.sessionRate(for: rate), 16000)
            let converter = try XCTUnwrap(RateConverter(from: rate, to: 16000))
            let chunk = VoiceSamples.mono(buffer(rate, channels: 1, seconds: 0.1)).samples
            var samples: [Float] = []
            for _ in 0..<10 { samples += converter.convert(chunk) }
            XCTAssertEqual(Double(samples.count), 16000, accuracy: 160, "\(rate)")
            XCTAssertEqual(samples[8000], 0.5, accuracy: 0.01, "no gap where two buffers meet")
        }
    }

    func testKeysAreReadFromEvents() {
        func kind(_ code: UInt16, _ text: String, _ plain: String, _ mods: NSEvent.ModifierFlags = []) -> VoiceKey.Kind {
            VoiceKey(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: mods, timestamp: 0, windowNumber: 0, context: nil,
                                      characters: text, charactersIgnoringModifiers: plain, isARepeat: false, keyCode: code)!).kind
        }
        XCTAssertEqual(kind(9, "√", "v", .option), .optionV)
        XCTAssertEqual(kind(9, "◊", "V", [.option, .shift]), .text("◊"))
        XCTAssertEqual(kind(9, "v", "v", .command), .other)
        XCTAssertEqual(kind(33, "“", "[", .option), .text("“"))
        XCTAssertEqual(kind(14, "", "e", .option), .other, "a dead key")
        XCTAssertEqual(kind(53, "\u{1b}", "\u{1b}"), .escape)
        XCTAssertEqual(kind(48, "\t", "\t"), .tab)
        XCTAssertEqual(kind(48, "\u{19}", "\u{19}", .shift), .other)
        XCTAssertEqual(kind(36, "\r", "\r"), .enter)
        XCTAssertEqual(kind(76, "\u{3}", "\u{3}", .numericPad), .enter)
        XCTAssertEqual(kind(36, "\r", "\r", .command), .other)
        XCTAssertEqual(kind(51, "\u{7f}", "\u{7f}"), .delete)
        XCTAssertEqual(kind(51, "\u{7f}", "\u{7f}", .option), .other)
        XCTAssertEqual(kind(123, "\u{f702}", "\u{f702}", [.numericPad, .function]), .other)
        XCTAssertEqual(kind(49, " ", " "), .text(" "))
    }

    func testSettingsAndSwitchAreOnUntilChanged() throws {
        let name = "local.neptype.voice-test.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let settings = VoiceSettings(defaults), power = VoiceSwitch(defaults)
        XCTAssertTrue(power.isOn)
        XCTAssertEqual(settings.flags(nepaliDigits: false, purnabiramSpace: false), 3)
        XCTAssertEqual(settings.flags(nepaliDigits: true, purnabiramSpace: false), 7)
        XCTAssertEqual(settings.flags(nepaliDigits: false, purnabiramSpace: true), 11)
        settings.numbersAsDigits = false
        XCTAssertEqual(settings.flags(nepaliDigits: false, purnabiramSpace: false), 1)
        settings.numbersAsDigits = true
        settings.englishWords = false
        XCTAssertEqual(VoiceSettings(defaults).flags(nepaliDigits: false, purnabiramSpace: false), 2)
        power.isOn = false
        XCTAssertFalse(VoiceSwitch(defaults).isOn)
    }

    func testPracticeMessagesHoldOneWordAndANumber() {
        for word in VoicePracticeWord.allCases {
            let message = VoicePracticeMessage(word, number: 42)
            XCTAssertEqual(message.value, "\(word.rawValue) 42")
            XCTAssertEqual(VoicePracticeMessage<VoicePracticeWord>(message.value), message)
        }
        for bad in [nil, "", "text", "text 1 म", "secret 1", "text x", "text  1"] {
            XCTAssertNil(VoicePracticeMessage<VoicePracticeWord>(bad), bad ?? "nil")
        }
    }

    func testOnlyAMarkInTheRealAppStartsAPractice() {
        let app = "com.neptype.mac", team = "TEAM123456"
        var gate = VoicePracticeGate(app: app, team: team)
        let mark = VoicePracticeMark(), front = VoicePracticeGate.Program(identifier: app, team: team, valid: true)
        XCTAssertEqual(VoicePracticeMark(mark.text), mark)
        for text in [nil, "", "ma office janchu", mark.text + " ", "x" + mark.text, String(mark.text.dropLast())] {
            XCTAssertEqual(gate.check(text: text, client: app, front: front), .refused, text ?? "nil")
        }
        XCTAssertEqual(gate.check(text: mark.text, client: "org.example.other", front: front), .refused)
        for other in [VoicePracticeGate.Program(identifier: "org.example.other", team: team, valid: true),
                      .init(identifier: app, team: "OTHER12345", valid: true), .init(identifier: app, team: nil, valid: true),
                      .init(identifier: app, team: team, valid: false)] {
            XCTAssertEqual(gate.check(text: mark.text, client: app, front: other), .refused)
        }
        XCTAssertEqual(gate.check(text: mark.text, client: app, front: front), .accepted(mark.number))
        XCTAssertEqual(gate.check(text: mark.text, client: app, front: front), .again(mark.number))
        var local = VoicePracticeGate(app: "local.app", team: nil)
        XCTAssertEqual(local.check(text: mark.text, client: "local.app", front: .init(identifier: "local.app", team: nil, valid: true)), .accepted(mark.number))
    }

    /// Run with `swift test --sanitize=thread` as well: three threads, while sessions end.
    func testNoCallReachesADestroyedSession() {
        let library = FakeLibrary()
        for _ in 0..<200 {
            let feed = VoiceFeed(rate: 16000), session = VoiceSession.start(library, rate: 16000)!
            let group = DispatchGroup()
            feed.open(session, last: false)
            for work in [{ for _ in 0..<20 { feed.receive(VoiceChunk(samples: [1, 1], rate: 16000)) } },
                         { for _ in 0..<20 { _ = feed.partial } },
                         { feed.cancel() }] as [@Sendable () -> Void] { DispatchQueue.global().async(group: group, execute: work) }
            feed.pause()
            _ = session.finish()
            session.close()
            feed.forget()
            group.wait()
        }
        XCTAssertEqual(library.misuse, [])
        XCTAssertTrue(library.sessions.allSatisfy(\.destroyed))
    }
}
