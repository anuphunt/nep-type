import XCTest
@testable import VoiceDictation

@MainActor private final class Stage: VoicePracticeStage {
    var sent: [String] = [], states: [VoicePracticeScreen.State] = [], box = "", isOpen = false, keyboardIsSelected = true, switches = true, restored = 0
    func openBox() { box = ""; isOpen = true }
    func setMark(_ mark: String?) { box = mark ?? "" }
    func closeBox() { box = ""; isOpen = false }
    func selectKeyboard() { keyboardIsSelected = switches }
    func restoreKeyboard() { restored += 1 }
    func send(_ request: VoicePracticeRequest, number: UInt64) { sent.append("\(request.rawValue) \(number)") }
    func show(_ state: VoicePracticeScreen.State) { states.append(state) }
    var words: [String] { sent.map { String($0.split(separator: " ")[0]) } }
}

@MainActor final class VoicePracticeScreenTests: XCTestCase {
    private var stage = Stage(), clock = FakeSchedule()
    private lazy var screen = VoicePracticeScreen(stage: stage, schedule: clock)
    override func setUp() async throws { await MainActor.run { stage = Stage(); clock = FakeSchedule(); screen = VoicePracticeScreen(stage: stage, schedule: clock) } }

    /// The input method's word for the latest try.
    private func answer(_ words: VoicePracticeWord...) {
        let number = UInt64(stage.sent.last!.split(separator: " ")[1])!
        words.forEach { screen.received(VoicePracticeMessage($0, number: number)) }
    }

    func testNothingIsSentBeforeTheFirstClick() {
        screen.becameActive(); screen.otherKey(); screen.escape(); screen.lostFocus()
        XCTAssertFalse(screen.insert("क"))
        clock.advance(10)
        screen.close()
        XCTAssertEqual(stage.sent, [])
        XCTAssertEqual(stage.restored, 0)
        XCTAssertEqual(stage.states, [])
    }

    func testOnePhrase() {
        screen.click()
        XCTAssertEqual(screen.state, .preparing)
        let mark = VoicePracticeMark(stage.box)
        XCTAssertNotNil(mark)
        clock.advance(1)
        XCTAssertGreaterThanOrEqual(stage.sent.count, 4, "repeated until the first answer")
        XCTAssertEqual(Set(stage.sent), ["start \(mark!.number)"], "the secret is in no message")
        XCTAssertFalse(screen.insert("क"), "nothing is taken before an answer")
        answer(.starting)
        XCTAssertEqual(stage.box, "", "the mark goes at the first answer")
        let count = stage.sent.count
        answer(.listening, .hearing, .writing)
        XCTAssertTrue(screen.insert("म आज office जान्छु"))
        XCTAssertFalse(screen.insert("दुई"), "one insert a try")
        answer(.text)
        clock.advance(60)
        XCTAssertEqual(stage.states, [.preparing, .listening(speech: false), .listening(speech: true), .writing, .success("म आज office जान्छु")])
        XCTAssertEqual(stage.sent.count, count)
        XCTAssertFalse(screen.insert("तीन"))
    }

    func testTheWordBeforeTheTextAndEachAlone() {
        screen.click(); answer(.starting, .writing, .text)
        XCTAssertEqual(screen.state, .writing)
        XCTAssertTrue(screen.insert("घर"))
        XCTAssertEqual(screen.state, .success("घर"))
        screen.click()
        XCTAssertFalse(stage.box.contains("घर"))
        answer(.starting, .writing, .text)
        clock.advance(2.1)
        XCTAssertEqual(screen.state, .failed(.unknown), "text without an insert")
        screen.click(); answer(.starting, .listening)
        XCTAssertTrue(screen.insert("घर"))
        clock.advance(2.1)
        XCTAssertEqual(screen.state, .failed(.unknown), "an insert that no word confirms")
    }

    func testEveryWordHasItsState() {
        let ends: [VoicePracticeWord: VoicePracticeScreen.State] = [
            .ready: .start, .cancelled: .start, .nothing: .quiet, .denied: .microphoneOff, .unavailable: .unavailable, .failed: .failed(.unknown),
            .noMicrophone: .failed(.noMicrophone), .microphoneLost: .failed(.microphoneLost), .microphoneBusy: .failed(.microphoneBusy),
            .noSound: .failed(.noSound), .lowMemory: .failed(.lowMemory), .secure: .failed(.secure)]
        XCTAssertEqual(ends.count + 6, VoicePracticeWord.allCases.count, "the other six are steps of a try")
        for (word, state) in ends {
            let stage = Stage(), screen = VoicePracticeScreen(stage: stage, schedule: clock)
            screen.click()
            let number = VoicePracticeMark(stage.box)!.number
            screen.received(VoicePracticeMessage(word, number: number &+ 1))
            XCTAssertEqual(screen.state, .preparing, "another try's word")
            screen.received(VoicePracticeMessage(word, number: number))
            XCTAssertEqual(screen.state, state)
            XCTAssertFalse(stage.isOpen)
            XCTAssertEqual(stage.box, "")
        }
    }

    func testNoAnswer() {
        screen.click()
        clock.advance(5.1)
        XCTAssertEqual(screen.state, .failed(.unknown))
        XCTAssertEqual(stage.words.last, "end")
        XCTAssertEqual(stage.box, "")
        let count = stage.sent.count
        clock.advance(5)
        XCTAssertEqual(stage.sent.count, count)
        screen.click()
        XCTAssertEqual(screen.state, .preparing)
    }

    func testAnInputMethodThatEndsWhileWriting() {
        screen.click(); answer(.starting, .listening)
        screen.click()
        XCTAssertEqual(stage.words.last, "stop")
        clock.advance(20.1)
        XCTAssertEqual(screen.state, .failed(.unknown))
    }

    func testTheKeyboardIsSelectedAndGivenBack() {
        stage.keyboardIsSelected = false
        screen.click()
        XCTAssertEqual(stage.words, ["start"])
        screen.close()
        XCTAssertEqual(stage.restored, 1)
        screen.close()
        XCTAssertEqual(stage.restored, 1)
    }

    func testAKeyboardThatIsSelectedLateOrNever() {
        stage.keyboardIsSelected = false; stage.switches = false
        screen.click()
        clock.advance(1)
        XCTAssertEqual(stage.sent, [], "no mark and no message before the keyboard is there")
        XCTAssertEqual(stage.box, "")
        stage.keyboardIsSelected = true
        clock.advance(0.3)
        XCTAssertEqual(stage.words.first, "start")
        answer(.starting, .nothing)
        stage.keyboardIsSelected = false
        screen.click()
        clock.advance(3.1)
        XCTAssertEqual(screen.state, .failed(.keyboard))
    }

    func testKeysDuringATry() {
        screen.click()
        screen.otherKey()
        XCTAssertEqual(Set(stage.words), ["start"], "no try to stop yet")
        answer(.starting, .listening)
        screen.otherKey()
        XCTAssertEqual(stage.words.last, "stop")
        answer(.nothing)
        let count = stage.sent.count
        screen.otherKey(); screen.escape()
        XCTAssertEqual(stage.sent.count, count, "no try, no message")
        XCTAssertEqual(screen.state, .quiet)
        screen.click(); answer(.starting, .listening)
        screen.escape()
        XCTAssertEqual(stage.words.last, "end")
        XCTAssertEqual(screen.state, .start)
        XCTAssertFalse(screen.insert("ढिलो"))
    }

    func testLeaving() {
        screen.click(); answer(.starting, .listening)
        screen.lostFocus()
        XCTAssertEqual(stage.words.last, "end")
        XCTAssertEqual(screen.state, .start)
        screen.click()
        screen.lostFocus()
        XCTAssertEqual(stage.box, "", "the mark is not left behind")
        screen.click(); answer(.starting, .writing)
        screen.close()
        XCTAssertEqual(stage.words.last, "end")
        XCTAssertFalse(stage.isOpen)
    }

    func testThePromptTakesTheFocus() {
        screen.click(); answer(.asking)
        screen.lostFocus()
        XCTAssertEqual(screen.state, .preparing)
        clock.advance(60)
        answer(.ready)
        XCTAssertEqual(screen.state, .start)
        XCTAssertEqual(Set(stage.words), ["start"])
        screen.click(); answer(.asking, .denied)
        XCTAssertEqual(screen.state, .microphoneOff)
    }

    func testAllowedLaterInSystemSettings() {
        screen.click(); answer(.denied)
        screen.click()
        XCTAssertEqual(screen.state, .microphoneOff)
        screen.becameActive()
        clock.advance(1)
        XCTAssertGreaterThanOrEqual(stage.words.filter { $0 == "check" }.count, 4)
        answer(.denied)
        XCTAssertEqual(screen.state, .microphoneOff)
        screen.becameActive()
        answer(.ready)
        XCTAssertEqual(screen.state, .start)
        let count = stage.sent.count
        clock.advance(6)
        XCTAssertEqual(stage.sent.count, count)
        screen.click(); answer(.denied); screen.becameActive()
        clock.advance(5.1)
        XCTAssertEqual(screen.state, .start, "no answer: the next click finds out")
    }

    func testWhenTheScreenOpensByItself() {
        let suite = "local.neptype.test.\(UUID().uuidString)", defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let offer = VoicePracticeOffer(defaults)
        XCTAssertFalse(offer.opens(after: .notAdded, asked: true))
        XCTAssertFalse(offer.opensNow(keyboardReady: true), "an update opens nothing")
        XCTAssertFalse(offer.opens(after: .later, asked: false))
        XCTAssertFalse(offer.opensNow(keyboardReady: false))
        XCTAssertTrue(offer.opensNow(keyboardReady: true))
        offer.shown()
        XCTAssertFalse(offer.opensNow(keyboardReady: true))
        XCTAssertFalse(offer.opens(after: .ready, asked: false), "once by itself")
        XCTAssertTrue(offer.opens(after: .ready, asked: true))
        XCTAssertFalse(offer.opens(after: .later, asked: false))
        XCTAssertFalse(offer.opensNow(keyboardReady: true))
        XCTAssertFalse(offer.opens(after: .later, asked: true))
        XCTAssertTrue(offer.opensNow(keyboardReady: true))
        defaults.removePersistentDomain(forName: suite)
        XCTAssertTrue(offer.opens(after: .ready, asked: false))
    }

    func testWhatTheCarriedInputMethodAllows() throws {
        let app = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".app"), files = FileManager.default
        defer { try? files.removeItem(at: app) }
        for folder in ["Resources", "Frameworks"] { try files.createDirectory(at: app.appendingPathComponent("Contents/" + folder), withIntermediateDirectories: true) }
        func info(_ values: [String: Any]) throws {
            try PropertyListSerialization.data(fromPropertyList: values, format: .xml, options: 0).write(to: app.appendingPathComponent("Contents/Info.plist"))
        }
        func answer(_ architecture: String, _ major: Int = 14) -> VoiceAvailability {
            VoiceInstallation(inputMethod: app, architecture: architecture, system: OperatingSystemVersion(majorVersion: major, minorVersion: 1, patchVersion: 0))
                .availability(loadFailed: false, switchedOn: true, english: false)
        }
        XCTAssertEqual(answer("arm64"), .notOnThisMac)
        try info(["NepTypeVoiceArchitectures": ["arm64", "x86_64"], "NepTypeVoiceMinimumSystem": "14.0"])
        XCTAssertEqual(answer("arm64"), .reinstall)
        try Data([1]).write(to: app.appendingPathComponent("Contents/Resources/voice-model.bin"))
        XCTAssertEqual(answer("arm64"), .offered)
        XCTAssertEqual(answer("arm64", 13), .needsSystem("14.0"))
        XCTAssertEqual(answer("x86_64"), .reinstall)
        try Data([1]).write(to: app.appendingPathComponent("Contents/Frameworks/libcactus.dylib"))
        XCTAssertEqual(answer("x86_64"), .offered)
        try info(["NepTypeVoiceArchitectures": ["arm64"]])
        XCTAssertEqual(answer("x86_64"), .notOnThisMac)
    }

    /// The same comparison as `shared/voice/check.py texts --platform mac`.
    func testTheTextsAreTheSharedOnes() throws {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../shared/voice/strings.json")
        let shared = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
        let texts = try XCTUnwrap((shared["texts"] as? [String: [String: String]])?["en"]), only = try XCTUnwrap(shared["only"] as? [String: [String]])
        let mac = texts.filter { only[$0.key]?.contains("mac") ?? true }.mapValues { text in
            VoicePracticeText.values.reduce(text) { $0.replacingOccurrences(of: "{\($1.key)}", with: $1.value) }
        }
        XCTAssertEqual(VoicePracticeText.all, mac)
        for cause in VoicePracticeScreen.Cause.allCases { XCTAssertNotNil(VoicePracticeText.notice(.failed(cause))) }
        XCTAssertEqual(VoiceWording.menuEnglishWords, "Voice: " + texts["settings_loanwords"]!)
        XCTAssertEqual(VoiceWording.menuNumbers, "Voice: " + texts["settings_digits"]!.lowercased())
    }
}
