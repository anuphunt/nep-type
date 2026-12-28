import XCTest
@testable import VoiceDictation

/// Writes phrases and typed characters into one string, in the order they come.
@MainActor private final class Field: VoiceHost {
    var text = "", mode = "Nepali", finishedWords = 0, asHeard = false, refuses = false, swaps = 0, phrases: [VoicePhrase] = []
    func voiceFinishWord() { finishedWords += 1 }
    func voiceInsert(_ phrase: VoicePhrase) -> VoiceInsertion {
        if refuses { return .refused }
        phrases.append(phrase)
        text += "[\(phrase.transcript)]"
        return .inserted(text: phrase.transcript, asHeard: asHeard)
    }
    func voiceSwapAsHeard() -> Bool { swaps += 1; return asHeard }
    func voiceType(_ item: HeldItem) {
        switch item {
        case .text(let value): text += mode == "Nepali" ? value : value.uppercased()
        case .key: XCTFail("the tests hold no events")
        }
    }
}

@MainActor private final class Desk {
    let library = FakeLibrary(), capture = FakeCapture(), permission = FakePermission(), secure = FakeSecureInput()
    let schedule = FakeSchedule(), display = FakeDisplay(), field = Field()
    var installation = VoiceInstallation(), on = true
    lazy var voice = VoiceTyping(library: library, capture: capture, permission: permission, secureInput: secure, schedule: schedule,
                                 display: display, installation: installation, switchedOn: { [unowned self] in on })
    var notice: String? { if case .notice(let text) = display.state { text } else { nil } }

    @discardableResult func press(_ kind: VoiceKey.Kind, repeated: Bool = false, english: Bool = false) -> Bool {
        defer { schedule.settle() }
        return voice.key(VoiceKey(kind, isRepeat: repeated, event: nil), host: field, english: english)
    }
    func type(_ text: String) { text.forEach { press(.text(String($0))) } }
    func hear(_ level: Float, seconds: Double = 0.1) { capture.hear(level, seconds: seconds); schedule.settle() }
    /// One phrase and the pause after it.
    func say(_ text: String) { library.script(text: text); hear(1); hear(2) }
}

@MainActor final class VoiceTypingTests: XCTestCase {
    private var desk = Desk()
    override func setUp() async throws { desk = await Desk() }
    override func tearDown() async throws {
        await MainActor.run {
            XCTAssertEqual(desk.library.misuse, [])
            XCTAssertEqual(desk.capture.isOn, desk.voice.isActive && desk.display.announcements.last == VoiceWording.announceOn)
        }
    }

    func testTwoPhrasesWithOneKey() {
        XCTAssertEqual(desk.library.loadCount, 0, "nothing is loaded before first use")
        XCTAssertTrue(desk.press(.optionV))
        XCTAssertEqual(desk.display.state, .listening(VoicePartial(), speech: false))
        XCTAssertEqual(desk.field.finishedWords, 1)
        desk.say("एक")
        XCTAssertTrue(desk.capture.isOn, "the microphone stays on between phrases")
        desk.say("दुई")
        XCTAssertEqual(desk.field.text, "[एक][दुई]")
        XCTAssertEqual(desk.field.phrases.map(\.previous), [nil, "एक"])
        XCTAssertEqual(desk.library.loadCount, 1)
        XCTAssertEqual(desk.library.sessions.map(\.rate), [48000, 48000, 48000])
    }

    func testOptionVEndsAndWritesThePhraseInProgress() {
        desk.press(.optionV)
        XCTAssertTrue(desk.press(.optionV, repeated: true), "a repeat is used up")
        XCTAssertTrue(desk.capture.isOn, "and changes nothing")
        desk.library.script(text: "म भोलि")
        desk.hear(1)
        desk.press(.optionV)
        XCTAssertEqual(desk.field.text, "[म भोलि]")
        XCTAssertFalse(desk.voice.isActive)
        XCTAssertEqual(desk.display.state, .hidden)
        XCTAssertEqual(desk.display.announcements, [VoiceWording.announceOn, VoiceWording.announceOff])
    }

    func testOptionVWhileThePhraseIsWrittenDoesNothing() {
        desk.press(.optionV)
        desk.library.script(text: "घर")
        desk.hear(1)
        desk.schedule.runsBackground = false
        desk.press(.optionV)
        XCTAssertEqual(desk.display.state, .writing(microphone: false))
        XCTAssertTrue(desk.press(.optionV))
        XCTAssertEqual(desk.capture.opened, 1)
        desk.schedule.runBackground()
        XCTAssertEqual(desk.field.text, "[घर]")
    }

    func testSpeechWhileAPhraseIsWrittenIsKeptInOrder() {
        desk.press(.optionV)
        desk.library.script(text: "एक"); desk.library.script(text: "दुई")
        desk.schedule.runsBackground = false
        desk.hear(1); desk.hear(2)
        XCTAssertEqual(desk.display.state, .writing(microphone: true))
        for level in [1.125, 1.25, 1.375] as [Float] { desk.hear(level) }
        desk.press(.optionV) // stop in the middle of the hand-over
        desk.schedule.runsBackground = true
        desk.schedule.settle()
        XCTAssertEqual(desk.field.text, "[एक][दुई]")
        XCTAssertEqual(desk.library.sessions[1].heard, [1.125, 1.25, 1.375])
    }

    func testAPauseInsideTheLastHeldAudioStaysOnePhrase() {
        desk.schedule.runsBackground = false
        desk.press(.optionV)
        desk.library.script(text: "एक"); desk.library.script(text: "दुई")
        for level in [1, 2, 1.5, 2, 1.25] as [Float] { desk.hear(level) }
        desk.press(.optionV)
        desk.schedule.runsBackground = true
        desk.schedule.settle()
        XCTAssertEqual(desk.field.text, "[एक][दुई]")
        XCTAssertEqual(desk.library.sessions.map(\.heard), [[1, 2], [1.5, 2, 1.25]])
    }

    func testAudioDuringTheModelLoadIsKept() {
        desk.schedule.runsBackground = false
        desk.press(.optionV)
        desk.library.script(text: "घर")
        for step in 0..<30 { desk.hear(1 + Float(step) / 64) }
        XCTAssertEqual(desk.library.sessions.count, 0)
        desk.press(.optionV) // off again before the model is ready
        XCTAssertEqual(desk.display.state, .writing(microphone: false))
        desk.schedule.runsBackground = true
        desk.schedule.settle()
        XCTAssertEqual(desk.library.sessions[0].heard, (0..<30).map { 1 + Float($0) / 64 })
        XCTAssertEqual(desk.field.text, "[घर]")
    }

    func testEightSecondsOfAudioWithoutSpeech() {
        desk.press(.optionV)
        desk.hear(0, seconds: 7.9)
        desk.schedule.advance(20)
        XCTAssertTrue(desk.capture.isOn, "counted in audio, not in time")
        desk.hear(0)
        XCTAssertFalse(desk.voice.isActive)
        XCTAssertEqual(desk.notice, VoiceWording.nothingHeard)
        desk.schedule.advance(4)
        XCTAssertEqual(desk.display.state, .hidden)

        desk.press(.optionV)
        desk.say("एक")
        desk.hear(0, seconds: 8)
        XCTAssertEqual(desk.notice, VoiceWording.off)
        XCTAssertEqual(desk.field.text, "[एक]")
    }

    func testEightSecondsCountsAudioHeldDuringASlowLoad() {
        desk.schedule.runsBackground = false
        desk.press(.optionV)
        desk.hear(0, seconds: 8)
        desk.schedule.runsBackground = true
        desk.schedule.settle()
        XCTAssertEqual(desk.notice, VoiceWording.nothingHeard)
    }

    func testPhraseLimitWritesTheTextAndTurnsOff() {
        desk.press(.optionV)
        desk.library.script(text: "लामो", status: "limit")
        desk.schedule.runsBackground = false
        desk.hear(1); desk.hear(3); desk.hear(1)
        desk.schedule.runsBackground = true
        desk.schedule.settle()
        XCTAssertEqual(desk.field.text, "[लामो]")
        XCTAssertEqual(desk.library.sessions.count, 1, "no new session, held audio dropped")
        XCTAssertEqual(desk.notice, VoiceWording.off)
    }

    func testASessionWithNoSpeechAfterAPhraseTurnsOff() {
        desk.press(.optionV)
        desk.say("एक")
        desk.library.script(text: "", status: "no_speech")
        desk.hear(1); desk.hear(2)
        XCTAssertEqual(desk.field.text, "[एक]")
        XCTAssertEqual(desk.notice, VoiceWording.off)
        XCTAssertEqual(desk.library.sessions.count, 2)
    }

    func testFiveMinutesIsCountedFromTheStart() {
        desk.press(.optionV)
        desk.hear(0)
        for _ in 0..<14 { desk.schedule.advance(20); desk.say("क") }
        desk.library.script(text: "अन्तिम")
        desk.hear(1)
        desk.schedule.advance(19.9)
        XCTAssertTrue(desk.capture.isOn)
        desk.schedule.advance(0.2)
        XCTAssertFalse(desk.capture.isOn)
        XCTAssertTrue(desk.field.text.hasSuffix("[अन्तिम]"))
        XCTAssertEqual(desk.notice, VoiceWording.offAfterFiveMinutes)
    }

    func testMicrophoneLostWritesWhatWasHeard() {
        desk.press(.optionV)
        desk.library.script(text: "आधा")
        desk.hear(1)
        desk.capture.hasDevice = false
        desk.capture.change()
        desk.schedule.settle()
        XCTAssertEqual(desk.field.text, "[आधा]")
        XCTAssertFalse(desk.voice.isActive)
    }

    func testAChangedFormatKeepsTheSessionAndConverts() {
        desk.press(.optionV)
        desk.hear(1)
        desk.capture.rate = 24000
        desk.capture.change()
        desk.hear(1, seconds: 1)
        XCTAssertEqual(desk.capture.restarts, 1)
        XCTAssertEqual(desk.library.sessions.count, 1)
        XCTAssertEqual(Double(desk.library.sessions[0].samples), 4800 + 48000, accuracy: 480)
        desk.library.script(text: "एक")
        desk.hear(2.5, seconds: 0.3) // converting blends the made-up values where they change
        XCTAssertEqual(desk.library.sessions.last?.rate, 16000, "the next session starts at a rate for the new format")
        desk.capture.restartFails = true
        desk.capture.change()
        desk.schedule.settle()
        XCTAssertFalse(desk.voice.isActive, "capture that cannot go on counts as a lost device")
    }

    func testAMicrophoneThatGivesNothingAfterAChange() {
        desk.press(.optionV)
        desk.library.script(text: "आधा")
        desk.hear(1)
        desk.capture.change()
        desk.hear(1)
        desk.schedule.advance(3)
        XCTAssertTrue(desk.capture.isOn, "sound came again")
        desk.capture.change()
        desk.schedule.advance(3)
        XCTAssertFalse(desk.capture.isOn)
        XCTAssertEqual(desk.field.text, "[आधा]", "a lost device: what was heard is written")
        desk.press(.optionV)
        desk.capture.change()
        desk.schedule.advance(3)
        XCTAssertEqual(desk.notice, VoiceWording.microphoneFailed, "no sound since the start")
    }

    func testEscDropsThePhraseInProgressOnly() {
        desk.press(.optionV)
        desk.say("एक")
        desk.library.script(text: "दुई")
        desk.hear(1)
        XCTAssertTrue(desk.press(.escape))
        XCTAssertEqual(desk.field.text, "[एक]")
        XCTAssertEqual(desk.display.state, .hidden)
        XCTAssertTrue(desk.library.sessions[1].cancelled && desk.library.sessions[1].destroyed)
        XCTAssertFalse(desk.press(.escape), "and is the app's again")
    }

    func testEscWhileFinishWaitsCancelsAtOnceAndKeepsTypedLetters() {
        desk.press(.optionV)
        desk.library.script(text: "एक")
        desk.hear(1)
        desk.schedule.runsBackground = false
        desk.type("ma")
        desk.press(.escape)
        XCTAssertTrue(desk.library.sessions[0].cancelled, "from the main thread, before finish returned")
        XCTAssertEqual(desk.field.text, "ma")
        desk.schedule.runBackground()
        XCTAssertEqual(desk.field.text, "ma")
        XCTAssertTrue(desk.library.sessions[0].destroyed)
    }

    func testLateResultAndTheNextStart() {
        desk.press(.optionV)
        desk.library.script(text: "ढिलो")
        desk.hear(1)
        desk.schedule.runsBackground = false
        desk.press(.optionV)
        desk.schedule.advance(14.9)
        XCTAssertTrue(desk.voice.isActive)
        desk.schedule.advance(0.2)
        XCTAssertEqual(desk.notice, VoiceWording.couldNotFinish)
        XCTAssertTrue(desk.library.sessions[0].cancelled)
        XCTAssertTrue(desk.press(.optionV))
        XCTAssertEqual(desk.notice, VoiceWording.stillStopping)
        XCTAssertEqual(desk.capture.opened, 1)
        desk.schedule.runBackground()
        XCTAssertEqual(desk.field.text, "")
        desk.schedule.runsBackground = true
        desk.press(.optionV)
        XCTAssertTrue(desk.capture.isOn, "works again once the library has returned")
    }

    func testStoppingDoesNotGiveALateResultMoreTime() {
        desk.press(.optionV)
        desk.schedule.runsBackground = false
        desk.library.script(text: "एक")
        desk.hear(1); desk.hear(2)
        desk.schedule.advance(10)
        desk.press(.optionV)
        desk.schedule.advance(5.1)
        XCTAssertEqual(desk.notice, VoiceWording.couldNotFinish)
    }

    func testLibraryErrors() {
        desk.press(.optionV)
        desk.hear(-6)
        XCTAssertEqual(desk.notice, VoiceWording.couldNotFinish)
        desk.press(.optionV)
        desk.library.script(text: "", status: "error", code: -6)
        desk.hear(1); desk.hear(2)
        XCTAssertEqual(desk.notice, VoiceWording.couldNotFinish)
        desk.library.setStarts(false)
        desk.press(.optionV)
        XCTAssertEqual(desk.notice, VoiceWording.couldNotFinish)
        XCTAssertEqual(desk.field.text, "")
        XCTAssertEqual(desk.voice.availability(english: false), .offered, "only a failed load ends the offer")
    }

    func testALoadThatFailsIsNotTriedAgain() {
        desk.library.setLoadCode(-8)
        desk.press(.optionV)
        XCTAssertEqual(desk.notice, VoiceWording.reinstall)
        XCTAssertEqual(desk.voice.loadFailure, -8)
        XCTAssertEqual(desk.voice.availability(english: false), .reinstall)
        XCTAssertFalse(desk.press(.optionV), "Option-V is the app's again")
        XCTAssertEqual(desk.library.loadCount, 1)
    }

    // MARK: Typed keys

    func testALetterEndsTheDictationAndComesAfterTheText() {
        desk.press(.optionV)
        desk.library.script(text: "म भोलि")
        desk.hear(1)
        XCTAssertTrue(desk.press(.text("a")))
        XCTAssertEqual(desk.field.text, "[म भोलि]a")
        XCTAssertNil(desk.notice)
        XCTAssertFalse(desk.press(.text("b")))
    }

    func testKeysThatTypeNothing() {
        func dictate(_ keys: () -> Void) -> (text: String, notice: String?) {
            desk.field.text = ""
            desk.press(.optionV)
            desk.library.script(text: "घर")
            desk.hear(1)
            desk.schedule.runsBackground = false
            keys()
            desk.schedule.runsBackground = true
            desk.schedule.settle()
            return (desk.field.text, desk.notice)
        }
        let told = VoiceWording.keysNotApplied
        var got = dictate { desk.type("ma"); desk.press(.enter); desk.type("ghar") }
        XCTAssertEqual(got.text, "[घर]ma ghar"); XCTAssertEqual(got.notice, told)
        got = dictate { desk.type("helo"); desk.press(.delete); desk.type("lo") }
        XCTAssertEqual(got.text, "[घर]hello"); XCTAssertNil(got.notice)
        got = dictate { desk.press(.delete); desk.type("ma") }
        XCTAssertEqual(got.text, "[घर]ma"); XCTAssertEqual(got.notice, told)
        got = dictate { desk.press(.enter) }
        XCTAssertEqual(got.text, "[घर]"); XCTAssertEqual(got.notice, told)
        got = dictate { desk.type("ma "); desk.press(.tab); desk.press(.enter); desk.type("“") }
        XCTAssertEqual(got.text, "[घर]ma “")
        got = dictate { desk.type("a"); desk.press(.other); desk.type("b") }
        XCTAssertEqual(got.text, "[घर]ab"); XCTAssertEqual(got.notice, told)
    }

    func testAModeChangeKeepsItsPlace() {
        desk.press(.optionV)
        desk.library.script(text: "घर")
        desk.hear(1)
        desk.schedule.runsBackground = false
        desk.type("ma")
        let field = desk.field
        desk.voice.changeMode { field.mode = "English" }
        desk.type("ok")
        XCTAssertEqual(field.mode, "Nepali")
        desk.schedule.runsBackground = true
        desk.schedule.settle()
        XCTAssertEqual(field.text, "[घर]maOK")
        desk.voice.changeMode { field.mode = "Nepali" }
        XCTAssertEqual(field.mode, "Nepali", "at once when idle")
    }

    func testTypedLettersSurviveWhenNothingWasHeard() {
        desk.press(.optionV)
        desk.type("k")
        XCTAssertEqual(desk.field.text, "k")
        XCTAssertEqual(desk.notice, VoiceWording.nothingHeard)
    }

    // MARK: Where the text goes

    func testLeavingTheFieldDropsThePhraseAndKeepsTheLetters() {
        desk.press(.optionV)
        desk.library.script(text: "एक")
        desk.hear(1)
        desk.schedule.runsBackground = false
        desk.type("ma")
        desk.voice.clientLost(canWrite: true)
        XCTAssertEqual(desk.field.text, "ma")
        desk.schedule.runBackground()
        XCTAssertEqual(desk.field.text, "ma")
        XCTAssertEqual(desk.notice, VoiceWording.stopped)
    }

    func testAnotherFieldNeverGetsTheText() {
        desk.press(.optionV)
        desk.library.script(text: "एक")
        desk.hear(1)
        let other = Field()
        XCTAssertFalse(desk.voice.key(VoiceKey(.text("a")), host: other, english: false), "its key is its own")
        desk.schedule.settle()
        XCTAssertEqual(desk.field.text + other.text, "")
        XCTAssertFalse(desk.capture.isOn)
    }

    func testAFieldThatRefusesEndsTheDictation() {
        desk.press(.optionV)
        desk.field.refuses = true
        desk.say("एक")
        XCTAssertEqual(desk.notice, VoiceWording.stopped)
    }

    func testSecureInput() {
        desk.secure.isOn = true
        XCTAssertTrue(desk.press(.optionV), "never a dead key")
        XCTAssertEqual(desk.notice, VoiceWording.secure)
        XCTAssertEqual(desk.capture.opened, 0)
        XCTAssertEqual(desk.field.finishedWords, 0)
        desk.secure.isOn = false
        desk.press(.optionV)
        desk.hear(1)
        desk.secure.isOn = true
        desk.schedule.advance(1)
        XCTAssertEqual(desk.notice, VoiceWording.secure)
        XCTAssertFalse(desk.capture.isOn)
        desk.secure.isOn = false
        desk.press(.optionV)
        desk.secure.isOn = true
        desk.say("एक") // before the next check
        XCTAssertEqual(desk.field.text, "")
    }

    // MARK: As heard

    func testAsHeardIsForTheLatestPhrase() {
        desk.field.asHeard = true
        desk.press(.optionV)
        desk.say("एक")
        XCTAssertTrue(desk.display.asHeard)
        XCTAssertTrue(desk.press(.tab))
        XCTAssertTrue(desk.press(.tab))
        XCTAssertEqual(desk.field.swaps, 2)
        XCTAssertTrue(desk.capture.isOn, "Tab does not end the dictation")
        desk.field.asHeard = false
        desk.say("दुई")
        XCTAssertFalse(desk.display.asHeard)
        desk.field.asHeard = true
        desk.library.script(text: "तीन")
        desk.hear(1)
        desk.press(.optionV)
        XCTAssertTrue(desk.display.asHeard, "also after the microphone is off")
        XCTAssertTrue(desk.press(.tab))
        XCTAssertFalse(desk.press(.text("a")))
        XCTAssertFalse(desk.display.asHeard)
        XCTAssertFalse(desk.press(.tab), "another key ended it")
    }

    func testAsHeardEndsAfterFiveSeconds() {
        desk.field.asHeard = true
        desk.press(.optionV)
        desk.library.script(text: "एक")
        desk.hear(1)
        desk.press(.optionV)
        desk.schedule.advance(5)
        XCTAssertFalse(desk.display.asHeard)
        XCTAssertFalse(desk.press(.tab))
    }

    func testAnOfferEndsUnderANotice() {
        desk.field.asHeard = true
        desk.press(.optionV)
        desk.say("एक")
        desk.schedule.advance(2)
        desk.press(.optionV)
        XCTAssertEqual(desk.notice, VoiceWording.off)
        XCTAssertTrue(desk.display.asHeard)
        desk.schedule.advance(3)
        XCTAssertEqual(desk.notice, VoiceWording.off)
        XCTAssertFalse(desk.display.asHeard)
    }

    // MARK: Permission and devices

    func testTheAnswerToThePromptDoesNotOpenTheMicrophone() {
        desk.permission.access = .undecided
        desk.type("ma")
        XCTAssertEqual(desk.permission.requests, 0)
        desk.press(.optionV)
        XCTAssertEqual(desk.permission.requests, 1)
        XCTAssertFalse(desk.capture.isOn)
        desk.permission.answer(true)
        XCTAssertEqual(desk.notice, VoiceWording.ready)
        XCTAssertEqual(desk.capture.opened, 0)
        desk.permission.access = .denied
        desk.press(.optionV)
        XCTAssertEqual(desk.notice, VoiceWording.denied)
        XCTAssertTrue(desk.voice.isDenied)
        XCTAssertEqual(desk.capture.opened, 0)
    }

    func testMicrophonesThatDoNotWork() {
        desk.capture.hasDevice = false
        desk.press(.optionV)
        XCTAssertEqual(desk.notice, VoiceWording.noMicrophone)
        desk.capture.hasDevice = true
        desk.capture.failure = .failed
        desk.press(.optionV)
        XCTAssertEqual(desk.notice, VoiceWording.microphoneFailed)
        XCTAssertEqual(desk.library.sessions.count, 0)
        desk.capture.failure = nil
        desk.press(.optionV)
        desk.schedule.advance(3)
        XCTAssertEqual(desk.notice, VoiceWording.microphoneFailed, "open, but silent as in no buffers at all")
        XCTAssertFalse(desk.capture.isOn)
    }

    // MARK: Panel, switch, availability

    func testPartialTextIsOnlyShown() {
        desk.press(.optionV)
        desk.hear(1)
        desk.schedule.advance(0.25)
        XCTAssertEqual(desk.display.state, .listening(VoicePartial(), speech: true), "heard, though there is no text")
        desk.library.setPartial(VoicePartial(committed: "म भोलि", pending: "office"))
        desk.schedule.advance(0.25)
        XCTAssertEqual(desk.display.state, .listening(VoicePartial(committed: "म भोलि", pending: "office"), speech: true))
        desk.press(.escape)
        XCTAssertEqual(desk.field.text, "")
    }

    func testTheSwitchEndsADictationAsOptionVDoes() {
        desk.press(.optionV)
        desk.library.script(text: "एक")
        desk.hear(1)
        desk.on = false
        desk.schedule.advance(1)
        XCTAssertEqual(desk.field.text, "[एक]")
        XCTAssertFalse(desk.press(.optionV))
    }

    func testTheMenuItemDoesTheSame() {
        desk.voice.toggle(host: desk.field, english: false)
        desk.schedule.settle()
        desk.library.script(text: "एक")
        desk.hear(1)
        desk.voice.toggle(host: desk.field, english: false)
        desk.schedule.settle()
        XCTAssertEqual(desk.field.text, "[एक]")
        desk.voice.toggle(host: desk.field, english: true)
        XCTAssertFalse(desk.voice.isActive)
    }

    func testAvailability() {
        var mac = VoiceInstallation()
        func line(loadFailed: Bool = false, on: Bool = true, english: Bool = false) -> VoiceAvailability {
            mac.availability(loadFailed: loadFailed, switchedOn: on, english: english)
        }
        XCTAssertEqual(line(), .offered)
        XCTAssertNil(line().menuLine)
        XCTAssertEqual(line(on: false), .switchedOff)
        XCTAssertEqual(line(on: false, english: true), .englishMode)
        XCTAssertEqual(line(loadFailed: true, on: false), .reinstall)
        mac.minimumSystem = "14.0"
        XCTAssertEqual(line(on: false).menuLine, "Voice typing (Beta) needs macOS 14.0 or later")
        mac.system = [14, 0]
        XCTAssertEqual(line(), .offered)
        mac.filesPresent = false
        XCTAssertEqual(line(), .reinstall)
        mac.supported = false
        XCTAssertEqual(line(), .notOnThisMac)
        XCTAssertFalse(desk.press(.optionV, english: true), "Option-V is the app's in English mode")
    }

    // MARK: Practice

    func testPracticeIsOnePhraseWithoutThePanel() {
        var words: [VoicePracticeWord] = []
        desk.field.asHeard = true
        desk.voice.practise(host: desk.field) { words.append($0) }
        desk.schedule.settle()
        desk.library.script(text: "म आज office जान्छु")
        desk.hear(0); desk.hear(1)
        desk.schedule.advance(0.25)
        desk.hear(2)
        XCTAssertEqual(words, [.starting, .listening, .hearing, .writing, .text])
        XCTAssertEqual(desk.field.phrases, [VoicePhrase(transcript: "म आज office जान्छु", previous: nil, practice: true)])
        XCTAssertFalse(desk.voice.isActive)
        XCTAssertEqual(desk.field.finishedWords, 0)
        XCTAssertEqual(desk.display.history, [])
        XCTAssertFalse(desk.display.asHeard)
        XCTAssertEqual(desk.display.announcements, [])
    }

    func testPracticeResults() {
        func result(_ setUp: () -> Void = {}, _ then: () -> Void = {}) -> VoicePracticeWord? {
            desk = Desk()
            setUp()
            var last: VoicePracticeWord?
            desk.voice.practise(host: desk.field) { last = $0 }
            desk.schedule.settle()
            then()
            desk.schedule.settle()
            XCTAssertEqual(desk.display.history, [])
            return last
        }
        XCTAssertEqual(result({ desk.permission.access = .undecided }), .asking)
        XCTAssertEqual(result({ desk.permission.access = .undecided }, { desk.permission.answer(true) }), .ready)
        XCTAssertEqual(result({ desk.permission.access = .undecided }, { desk.permission.answer(false) }), .denied)
        XCTAssertEqual(result({ desk.permission.access = .denied }), .denied)
        XCTAssertEqual(result({ desk.capture.hasDevice = false }), .noMicrophone)
        XCTAssertEqual(result({ desk.capture.failure = .busy }), .microphoneBusy)
        XCTAssertEqual(result({ desk.capture.failure = .noSound }), .noSound)
        XCTAssertEqual(result({ desk.capture.failure = .failed }), .failed)
        XCTAssertEqual(result({ desk.secure.isOn = true }), .secure)
        XCTAssertEqual(result({ desk.library.setLoadCode(-4) }), .unavailable)
        XCTAssertEqual(result({}, { desk.hear(0, seconds: 8) }), .nothing)
        XCTAssertEqual(result({}, { desk.hear(1); desk.voice.stopPractice() }), .nothing)
        XCTAssertEqual(result({}, { desk.hear(-6) }), .failed)
        XCTAssertEqual(result({}, { desk.hear(1); desk.voice.endPractice() }), .cancelled)
        XCTAssertEqual(result({}, { desk.voice.clientLost(canWrite: true) }), .cancelled)
        XCTAssertEqual(result({}, { desk.hear(1); desk.capture.hasDevice = false; desk.capture.change() }), .microphoneLost)
        XCTAssertEqual(result({}, { desk.library.script(text: "घर"); desk.hear(1); desk.capture.hasDevice = false; desk.capture.change() }), .text)
        XCTAssertEqual(result({ desk.schedule.runsBackground = false }, { desk.hear(1); desk.voice.stopPractice(); desk.schedule.advance(15) }), .failed,
                       "a load still running 15 seconds after listening ended")
    }
}
