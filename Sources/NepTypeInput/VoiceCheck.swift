#if NEPTYPE_VOICE
import AppKit
import AVFoundation
import InputMethodKit
import NepaliCore
import VoiceDictation

/// `--voice-check`: voice typing through the real key handling, menu and document calls, with
/// stand-ins for the microphone, the model, the prompt and the clock. No setting, document or
/// input source of the person is used.
@MainActor final class VoiceCheck {
    /// One Mac with one text field.
    @MainActor final class Desk {
        let library = FakeLibrary(), capture = FakeCapture(), permission = FakePermission(), secure = FakeSecureInput()
        let schedule = FakeSchedule(), display = FakeDisplay()
        let document: DocumentProbe, controller: NepTypeInputController, voice: VoiceTyping
        final class Switch { var isOn = true }
        private static var count = 0
        let onOff = Switch()
        struct Call: Equatable { var raw, before, after: String, mode: TypingLanguage, flags: UInt32 }
        private(set) var calls: [Call] = []
        /// What the engine answers; nil: the words with a space after them.
        var result: ((Call) -> VoiceText)?

        init(_ text: String = "", caret: Int? = nil, select: Int = 0, mode: TypingLanguage = .nepali, installation: VoiceInstallation = VoiceInstallation(), display other: VoiceDisplay? = nil) {
            document = DocumentProbe(text, caret: caret ?? (text as NSString).length)
            document.caret.length = select
            // The mode is remembered for each app, so each field is in an app of its own.
            Desk.count += 1
            document.application = "local.neptype.voice-check.\(Desk.count)"
            controller = Desk.controller(document)
            voice = VoiceTyping(library: library, capture: capture, permission: permission, secureInput: secure, schedule: schedule,
                                display: other ?? display, installation: installation, switchedOn: { [onOff] in onOff.isOn })
            VoiceInput.typing = voice
            VoiceInput.modelIdentifier = "check-model"
            VoiceInput.convert = { [weak self] in
                guard let self else { return .none }
                let call = Call(raw: $0, before: $1, after: $2, mode: $3, flags: $4)
                calls.append(call)
                return result?(call) ?? .insert(text: call.raw + " ", asHeard: nil)
            }
            NepaliModePreference.shared.mode = mode == .english ? .nepali : mode
            controller.activateServer(document)
            if mode == .english { press("z", option: true) }
        }
        static func controller(_ document: DocumentProbe) -> NepTypeInputController {
            let controller = NepTypeInputController(server: VoiceCheck.server, delegate: nil, client: nil)!
            controller.clientForCheck = document
            return controller
        }

        static func event(_ text: String, code: UInt16, option: Bool = false, shift: Bool = false, command: Bool = false, characters: String? = nil, repeated: Bool = false) -> NSEvent {
            var flags: NSEvent.ModifierFlags = []
            if option { flags.insert(.option) }
            if shift { flags.insert(.shift) }
            if command { flags.insert(.command) }
            return NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0, context: nil,
                                    characters: characters ?? text, charactersIgnoringModifiers: text, isARepeat: repeated, keyCode: code)!
        }
        /// One key into `field`. An unhandled character is typed, as the app would do. True: handled.
        @discardableResult func press(_ text: String, code: UInt16 = 0, option: Bool = false, shift: Bool = false, characters: String? = nil, repeated: Bool = false, in field: DocumentProbe? = nil) -> Bool {
            let target = field ?? document, value = characters ?? text
            let used = controller.handle(Desk.event(text, code: code, option: option, shift: shift, characters: characters, repeated: repeated), client: target)
            if !used, ![36, 48, 51, 53].contains(code) { target.insertText(value, replacementRange: NSRange(location: NSNotFound, length: 0)) }
            schedule.settle()
            return used
        }
        @discardableResult func optionV(repeated: Bool = false) -> Bool { press("v", code: 9, option: true, characters: "√", repeated: repeated) }
        @discardableResult func escape() -> Bool { press("\u{1b}", code: 53) }
        @discardableResult func tab() -> Bool { press("\t", code: 48) }
        @discardableResult func enter() -> Bool { press("\r", code: 36) }
        @discardableResult func delete() -> Bool { press("\u{7f}", code: 51) }
        func type(_ text: String) { text.forEach { press(String($0), code: $0 == " " ? 49 : 0) } }

        func hear(_ level: Float, _ seconds: Double = 0.1) { capture.hear(level, seconds: seconds); schedule.settle() }
        /// One phrase and the pause after it.
        func say(_ text: String) { library.script(text: text); hear(1); hear(2) }
        /// A phrase the person has not finished.
        func begin(_ text: String) { library.script(text: text); hear(1) }
        func choose(_ title: String) {
            guard let item = item(title), let action = item.action else { return }
            _ = controller.perform(action, with: [kIMKCommandClientName as String: document])
            schedule.settle()
        }
        func item(_ title: String) -> NSMenuItem? { controller.menu().items.first { $0.title == title } }
        var voiceLines: [String] { controller.menu().items.map(\.title).filter { $0.lowercased().contains("voice") } }

        var text: String { document.text as String }
        var isOn: Bool { capture.isOn }
        var notice: String? { if case .notice(let text) = display.state { text } else { nil } }
        /// No call the library must not get, and no open microphone without a dictation.
        var clean: Bool { library.misuse.isEmpty && (voice.isActive || !capture.isOn) && document.marked.location == NSNotFound }
    }

    private static var server: IMKServer?
    private var passed = true
    private func check(_ name: String, _ value: Bool) {
        print("\(value ? "ok  " : "FAIL") \(name)")
        if !value { passed = false }
    }
    private func check(_ name: String, _ work: () -> Bool) { check(name, work()) }

    static func run(server: IMKServer) -> Int32 {
        self.server = server
        ShortcutHints.animationsEnabled = false
        ShortcutHints.idleRevealEnabled = false
        InputLearning.secure = { true }
        let suite = "local.neptype.test.voice." + UUID().uuidString
        guard let defaults = UserDefaults(suiteName: suite) else { return 2 }
        NepaliModePreference.shared = NepaliModePreference(defaults)
        NepaliDigitsPreference.shared = NepaliDigitsPreference(defaults)
        PurnabiramSpacePreference.shared = MacPurnabiramSpace(defaults)
        VoiceInput.settings = VoiceSettings(defaults)
        InputLearning.load(defaults)
        let checks = VoiceCheck()
        checks.starting(); checks.phrases(); checks.microphone(); checks.leaving(); checks.asHeard(); checks.keys()
        checks.menu(defaults); checks.settings(defaults); checks.permission(); checks.offering(); checks.panel()
        checks.practice(); checks.audio(); checks.engine(); checks.nothingStored(defaults)
        VoiceInput.typing = nil
        defaults.removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(at: FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Preferences/\(suite).plist"))
        print(checks.passed ? "Voice typing: all passed" : "Voice typing: FAILED")
        return checks.passed ? 0 : 1
    }

    // MARK: Turning on and off

    private func starting() {
        check("Option-V turns the microphone on and types nothing") {
            let desk = Desk("आज ")
            let used = desk.optionV()
            return used && desk.isOn && desk.text == "आज " && desk.display.state == .listening(VoicePartial(), speech: false)
        }
        check("a held Option-V turns it on once") {
            let desk = Desk()
            desk.optionV()
            let used = (0..<5).allSatisfy { _ in desk.optionV(repeated: true) }
            return used && desk.isOn && desk.capture.opened == 1 && desk.text.isEmpty
        }
        check("Option-V writes the phrase in progress") {
            let desk = Desk()
            desk.optionV()
            desk.begin("म भोलि office जान्छु")
            desk.optionV()
            return !desk.isOn && !desk.voice.isActive && desk.document.inserted == ["म भोलि office जान्छु "]
        }
        check("Option-V while the last phrase is written does nothing") {
            let desk = Desk()
            desk.optionV(); desk.begin("घर")
            desk.schedule.runsBackground = false
            desk.optionV()
            let used = desk.optionV()
            let opened = desk.capture.opened
            desk.schedule.runBackground()
            return used && opened == 1 && desk.text == "घर "
        }
        check("the menu item does the same") {
            let desk = Desk()
            desk.choose(VoiceWording.menuItem)
            let on = desk.isOn
            desk.begin("घर")
            desk.choose(VoiceWording.menuItem)
            return on && !desk.isOn && desk.text == "घर "
        }
        check("typing right after a start from the menu is held, not lost") {
            let desk = Desk()
            desk.choose(VoiceWording.menuItem)
            desk.begin("घर")
            desk.type("a")
            return desk.text.hasPrefix("घर ") && desk.text.count > 3 && !desk.isOn
        }
        check("other shortcuts are unchanged") {
            let desk = Desk()
            let shiftV = desk.press("V", code: 9, option: true, shift: true, characters: "◊")
            let typed = desk.text == "◊"
            let z = desk.press("z", code: 6, option: true, characters: "Ω")
            let english = desk.item("English")?.state == .on
            _ = desk.press("z", code: 6, option: true, characters: "Ω")
            let shiftZ = desk.press("Z", code: 6, option: true, shift: true, characters: "¸")
            return !shiftV && typed && z && english && shiftZ && desk.item("All Nepali")?.state == .on && desk.capture.opened == 0
        }
        check("a word being typed is finished first") {
            let desk = Desk()
            desk.type("namaste")
            desk.optionV()
            return desk.text == "नमस्ते" && desk.isOn
        }
        check("a letter after that word starts a new one") {
            let desk = Desk()
            desk.type("ghar")
            desk.optionV(); desk.escape()
            desk.type("ma ")
            return desk.text == "घरम "
        }
        check("nothing is loaded, asked or shown before first use") {
            let desk = Desk()
            desk.type("mero ghar ")
            _ = desk.controller.menu()
            return desk.library.loadCount == 0 && desk.permission.requests == 0 && desk.capture.opened == 0 && desk.display.history.isEmpty
        }
    }

    // MARK: Phrases in the document

    private func phrases() {
        check("two phrases with a pause are two inserts, the second after the first") {
            let desk = Desk("आज ")
            desk.optionV()
            desk.say("म घर")
            let still = desk.isOn && desk.document.inserted.count == 1
            desk.say("जान्छु")
            return still && desk.isOn && desk.document.inserted == ["म घर ", "जान्छु "] && desk.text == "आज म घर जान्छु "
                && desk.calls.map(\.before) == ["आज ", "आज म घर "]
        }
        check("speech during the hand-over is fed in order") {
            let desk = Desk()
            desk.optionV(); desk.begin("एक")
            desk.schedule.runsBackground = false
            desk.hear(2)
            for step in 1...5 { desk.capture.hear(1 + Float(step) / 100) }
            desk.schedule.runBackground(); desk.schedule.runBackground()
            return desk.library.sessions.count == 2 && desk.library.sessions[1].heard == [1.01, 1.02, 1.03, 1.04, 1.05]
        }
        check("stopping during a hand-over writes both") {
            let desk = Desk()
            desk.optionV(); desk.begin("एक")
            desk.schedule.runsBackground = false
            desk.hear(2)
            desk.library.script(text: "दुई")
            desk.capture.hear(1)
            desk.optionV()
            while desk.schedule.waitingBackground > 0 { desk.schedule.runBackground() }
            return desk.document.inserted == ["एक ", "दुई "] && !desk.voice.isActive && desk.display.state == .hidden
        }
        check("one insert, with the caret after it") {
            let desk = Desk("आज")
            desk.result = { _ in .insert(text: " म office जान्छु ", asHeard: nil) }
            desk.optionV(); desk.say("म office जान्छु")
            return desk.text == "आज म office जान्छु " && desk.document.inserted.count == 1 && desk.document.caret == NSRange(location: desk.document.text.length, length: 0)
        }
        check("a selection is replaced") {
            let desk = Desk("म भोलि आउँछु", caret: 2, select: 4)
            desk.result = { _ in .insert(text: "आज", asHeard: nil) }
            desk.optionV(); desk.say("आज")
            return desk.text == "म आज आउँछु" && desk.calls[0].before == "म " && desk.calls[0].after == " आउँछु"
        }
        check("the text around the caret is read when the phrase ends") {
            let desk = Desk("घर र पसल")
            desk.optionV(); desk.begin("ठूलो")
            desk.document.caret = NSRange(location: 3, length: 0)
            desk.hear(2)
            return desk.calls[0].before == "घर " && desk.calls[0].after == "र पसल" && desk.text == "घर ठूलो र पसल"
        }
        check("at most 64 characters around the caret are passed") {
            let desk = Desk(String(repeating: "क", count: 200), caret: 100)
            desk.optionV(); desk.say("ख")
            return desk.calls[0].before.count == 64 && desk.calls[0].after.count == 64
        }
        check("the mode is passed") {
            let desk = Desk(mode: .allNepali)
            desk.optionV(); desk.say("घर")
            return desk.calls[0].mode == .allNepali
        }
        check("an engine without a result inserts the words as heard, with no offer") {
            let desk = Desk()
            desk.result = { _ in .none }
            desk.optionV(); desk.say("म भोलि आउँछु")
            return desk.document.inserted == ["म भोलि आउँछु"] && !desk.display.asHeard
        }
        check("an app that hides its text: spaced from the phrase before, no offer") {
            let desk = Desk("कखग")
            desk.document.hidesText = true
            desk.result = { .insert(text: ($0.before.isEmpty ? "" : " ") + $0.raw, asHeard: "अरू") }
            desk.optionV(); desk.say("एक"); desk.say("दुई")
            return desk.calls.map(\.before) == ["", "एक"] && desk.document.inserted == ["एक", " दुई"] && !desk.display.asHeard
        }
        check("an app that says it is empty is treated the same") {
            let desk = Desk(), probe = ShortcutProbe()
            desk.result = { .insert(text: $0.raw + " ", asHeard: "अरू ") }
            let controller = NepTypeInputController(server: Self.server, delegate: nil, client: nil)!
            controller.clientForCheck = probe
            controller.activateServer(probe)
            _ = controller.handle(Desk.event("v", code: 9, option: true, characters: "√"), client: probe)
            desk.schedule.settle(); desk.say("एक")
            let offer = desk.display.asHeard
            desk.say("दुई")
            return !offer && !desk.display.asHeard && desk.calls.map(\.before) == ["", "एक "] && probe.inserted == ["एक ", "दुई "]
        }
        check("a letter after dictated text starts a new word") {
            let desk = Desk("।", caret: 0)
            desk.result = { _ in .insert(text: "घर", asHeard: nil) }
            desk.optionV(); desk.begin("घर"); desk.optionV()
            desk.type("ma ")
            return desk.text == "घरम ।"
        }
        check("also after voice typing was turned on again and dropped") {
            let desk = Desk()
            desk.result = { _ in .insert(text: "घर", asHeard: nil) }
            desk.optionV(); desk.begin("घर"); desk.optionV()
            desk.optionV(); desk.escape()
            desk.type("ma ")
            return desk.text == "घरम "
        }
        check("dictated text is not offered as a wrong word") {
            let desk = Desk()
            desk.type("ghar ")
            let before = desk.controller.reportForCheck
            desk.optionV(); desk.say("office"); desk.optionV()
            return desk.controller.reportForCheck == before && before.typed == "ghar"
        }
        check("words so far stay in the panel") {
            let desk = Desk("आज")
            desk.library.setPartial(VoicePartial(committed: "म भोलि", pending: "office"))
            desk.optionV(); desk.hear(1)
            desk.schedule.advance(0.3)
            let shown = desk.display.state == .listening(VoicePartial(committed: "म भोलि", pending: "office"), speech: true)
            let same = desk.text == "आज" && desk.document.marked.location == NSNotFound && desk.document.caret == NSRange(location: 2, length: 0)
            desk.escape()
            return shown && same && desk.document.inserted.isEmpty
        }
    }

    // MARK: The microphone turns off

    private func microphone() {
        check("eight seconds without speech") {
            let desk = Desk()
            desk.optionV(); desk.hear(0, 7.9)
            let on = desk.isOn
            desk.hear(0, 0.2)
            return on && !desk.isOn && desk.notice == VoiceWording.nothingHeard && desk.text.isEmpty
        }
        check("eight seconds after phrases") {
            let desk = Desk()
            desk.optionV(); desk.say("एक"); desk.say("दुई"); desk.hear(0, 8.1)
            return !desk.isOn && desk.notice == VoiceWording.off && desk.text == "एक दुई "
        }
        check("eight seconds counts sound held during a slow load") {
            let desk = Desk()
            desk.schedule.runsBackground = false
            desk.optionV(); desk.capture.hear(0, seconds: 8.1)
            let on = desk.isOn
            desk.schedule.runsBackground = true
            desk.schedule.settle()
            return on && !desk.isOn && desk.notice == VoiceWording.nothingHeard
        }
        check("the length limit writes the text and turns it off") {
            let desk = Desk()
            desk.optionV(); desk.hear(1)
            desk.library.script(text: "लामो", status: "limit")
            desk.hear(3)
            return desk.text == "लामो " && !desk.isOn && desk.notice == VoiceWording.off && desk.library.sessions.count == 1
        }
        check("a session with no speech after a phrase turns it off") {
            let desk = Desk()
            desk.optionV(); desk.say("एक")
            desk.library.script(text: "", status: "no_speech")
            desk.hear(1); desk.hear(2)
            return desk.text == "एक " && !desk.isOn && desk.notice == VoiceWording.off
        }
        check("five minutes, counted from the start, with a phrase in progress") {
            let desk = Desk()
            desk.optionV(); desk.hear(1)
            var phrases = 0
            while desk.schedule.now < 280 { desk.schedule.advance(20); desk.say("क"); phrases += 1 }
            desk.begin("अन्तिम")
            desk.schedule.advance(19.9)
            let on = desk.isOn
            desk.schedule.advance(0.2)
            return on && !desk.isOn && desk.text.hasSuffix("अन्तिम ") && desk.document.inserted.count == phrases + 1 && desk.notice == VoiceWording.offAfterFiveMinutes
        }
        check("the only device is gone") {
            let desk = Desk()
            desk.optionV(); desk.begin("घर")
            desk.capture.hasDevice = false
            desk.capture.change(); desk.schedule.settle()
            return !desk.isOn && desk.text == "घर "
        }
        check("a new audio format keeps the dictation") {
            let desk = Desk()
            desk.optionV(); desk.hear(1)
            desk.capture.rate = 24000
            desk.capture.change(); desk.schedule.settle()
            desk.hear(1.5)
            return desk.isOn && desk.capture.restarts == 1 && desk.library.sessions.count == 1 && desk.library.sessions[0].heard.count == 2
        }
        check("a late result, and a start while it still runs") {
            let desk = Desk()
            desk.optionV(); desk.begin("ढिलो")
            desk.schedule.runsBackground = false
            desk.optionV()
            desk.schedule.advance(15.1)
            let late = desk.notice == VoiceWording.couldNotFinish && !desk.isOn && desk.library.sessions[0].cancelled
            desk.optionV()
            let key = desk.notice == VoiceWording.stillStopping && !desk.isOn
            desk.choose(VoiceWording.menuItem)
            let menu = desk.notice == VoiceWording.stillStopping && !desk.isOn
            desk.schedule.runsBackground = true
            desk.schedule.settle()
            desk.optionV()
            return late && key && menu && desk.isOn && desk.text.isEmpty
        }
        check("an error of the library") {
            let desk = Desk()
            desk.optionV(); desk.say("एक"); desk.hear(-2)
            return !desk.isOn && desk.text == "एक " && desk.notice == VoiceWording.couldNotFinish
        }
        check("words so far are never written after an error or a late result") {
            let desk = Desk()
            desk.library.setPartial(VoicePartial(committed: "म भोलि"))
            desk.optionV(); desk.hear(1); desk.schedule.advance(0.3); desk.hear(-2)
            return desk.document.inserted.isEmpty
        }
        check("no microphone") {
            let desk = Desk()
            desk.capture.hasDevice = false
            desk.optionV()
            return desk.notice == VoiceWording.noMicrophone && desk.library.sessions.isEmpty && desk.library.loadCount == 0
        }
        check("a microphone that does not open") {
            let desk = Desk()
            desk.capture.failure = .busy
            desk.optionV()
            return !desk.isOn && desk.notice == VoiceWording.microphoneFailed && desk.library.sessions.isEmpty && desk.text.isEmpty
        }
        check("a microphone that gives no sound") {
            let desk = Desk()
            desk.optionV(); desk.schedule.advance(3.1)
            return !desk.isOn && desk.notice == VoiceWording.microphoneFailed && desk.text.isEmpty
        }
        check("speech during the model load is kept, also when turned off before it ends") {
            let desk = Desk()
            desk.schedule.runsBackground = false
            desk.library.script(text: "घर")
            desk.optionV()
            for step in 1...3 { desk.capture.hear(1 + Float(step) / 100) }
            desk.optionV()
            let writing = desk.display.state == .writing(microphone: false) && desk.text.isEmpty
            desk.schedule.runsBackground = true
            desk.schedule.settle()
            return writing && desk.library.sessions[0].heard == [1.01, 1.02, 1.03] && desk.text == "घर "
        }
        check("a load that fails is not tried again, and typing works") {
            [Int32(-4), -8].allSatisfy { code in
                let desk = Desk()
                desk.library.setLoadCode(code)
                desk.optionV()
                let told = desk.notice == VoiceWording.reinstall && !desk.isOn
                let line = desk.controller.menu().items.first { $0.title == VoiceAvailability.reinstall.menuLine }
                let used = desk.optionV()
                desk.type("namaste ")
                return told && !used && desk.library.loadCount == 1 && line?.isEnabled == false && line?.toolTip == "check-model (error \(code))"
                    && desk.text == "√नमस्ते "
            }
        }
        check("the microphone is closed before the text goes in") {
            let desk = Desk()
            var open = true
            desk.result = { [unowned desk] in open = desk.isOn; return .insert(text: $0.raw, asHeard: nil) }
            desk.optionV(); desk.begin("घर"); desk.optionV()
            return !open && desk.text == "घर"
        }
    }

    // MARK: Leaving the field, and secure input

    private func leaving() {
        check("Esc leaves the document and the selection as they were") {
            let desk = Desk("म भोलि", caret: 2, select: 4)
            desk.optionV(); desk.hear(1)
            let used = desk.escape()
            return used && desk.escape() == false && !desk.isOn && desk.text == "म भोलि" && desk.document.caret == NSRange(location: 2, length: 4) && desk.display.state == .hidden
        }
        check("Esc after a phrase keeps that phrase") {
            let desk = Desk()
            desk.optionV(); desk.say("एक"); desk.begin("दुई"); desk.escape()
            return desk.text == "एक " && !desk.isOn
        }
        check("Esc while a phrase is written cancels at once, and typed letters stay") {
            let desk = Desk()
            desk.optionV(); desk.begin("घर")
            desk.schedule.runsBackground = false
            desk.type("ma")
            desk.escape()
            let cancelled = desk.library.sessions[0].cancelled
            desk.schedule.runsBackground = true
            desk.schedule.settle()
            return cancelled && desk.text == "ma" && desk.document.inserted.isEmpty
        }
        check("another app: nothing is written anywhere") {
            let desk = Desk(), other = DocumentProbe("", caret: 0)
            other.identifier = "other"
            desk.optionV(); desk.begin("घर")
            desk.controller.deactivateServer(desk.document)
            let second = Desk.controller(other)
            second.activateServer(other)
            desk.schedule.settle()
            return !desk.isOn && desk.text.isEmpty && other.inserted.isEmpty && desk.notice == VoiceWording.stopped
        }
        check("another app that is activated first") {
            let desk = Desk(), other = DocumentProbe("", caret: 0)
            other.identifier = "other"
            desk.optionV(); desk.begin("घर"); desk.schedule.runsBackground = false
            desk.type("ma")
            Desk.controller(other).activateServer(other)
            desk.controller.deactivateServer(desk.document)
            desk.schedule.runsBackground = true; desk.schedule.settle()
            return !desk.isOn && desk.text == "ma" && other.inserted.isEmpty
        }
        check("a result after leaving is dropped, typed letters go where they were typed") {
            let desk = Desk(), other = DocumentProbe("", caret: 0)
            other.identifier = "other"
            desk.optionV(); desk.begin("घर")
            desk.schedule.runsBackground = false
            desk.type("ma")
            desk.controller.deactivateServer(desk.document)
            Desk.controller(other).activateServer(other)
            desk.schedule.runsBackground = true
            desk.schedule.settle()
            return desk.text == "ma" && other.inserted.isEmpty && desk.document.marked.location == NSNotFound
        }
        check("a key from another field ends it, and does not start it there") {
            let desk = Desk(), other = DocumentProbe("", caret: 0)
            other.identifier = "other"
            desk.optionV(); desk.begin("घर")
            _ = desk.press("a", in: other)
            desk.schedule.advance(10)
            return !desk.isOn && !desk.text.contains("घर") && !other.text.contains("घर") && desk.capture.opened == 1
        }
        check("a new object for the same field does not end it") {
            let desk = Desk()
            desk.optionV()
            let used = desk.press("v", code: 9, option: true, characters: "√", repeated: true, in: DocumentProbe("", caret: 0))
            return used && desk.isOn
        }
        check("secure input at the start") {
            let desk = Desk()
            desk.secure.isOn = true
            let used = desk.optionV()
            let key = desk.notice == VoiceWording.secure && desk.capture.opened == 0
            desk.choose(VoiceWording.menuItem)
            return used && key && desk.capture.opened == 0 && desk.notice == VoiceWording.secure && desk.text.isEmpty
        }
        check("secure input during a dictation") {
            let desk = Desk()
            desk.optionV(); desk.begin("घर")
            desk.secure.isOn = true
            desk.schedule.advance(1)
            return !desk.isOn && desk.text.isEmpty && desk.notice == VoiceWording.secure
        }
    }

    // MARK: Tab: as heard

    private func asHeard() {
        func offered(_ text: String = "आज") -> Desk {
            let desk = Desk(text)
            desk.result = { _ in .insert(text: " phone ", asHeard: " फोन ") }
            desk.optionV(); desk.say("फोन")
            return desk
        }
        check("Tab brings what was heard, and Tab again the words, with the microphone on") {
            let desk = offered()
            let offer = desk.display.asHeard && desk.text == "आज phone "
            let used = desk.tab(), heard = desk.text == "आज फोन " && desk.isOn
            desk.tab()
            return offer && used && heard && desk.text == "आज phone " && desk.isOn
        }
        check("the same after the microphone is off") {
            let desk = offered()
            desk.optionV()
            let shown = desk.display.asHeard && desk.notice == VoiceWording.off
            let used = desk.tab()
            return shown && used && desk.text == "आज फोन " && !desk.isOn
        }
        check("another key ends the offer and types") {
            let desk = offered()
            desk.optionV(); desk.type("m")
            return !desk.display.asHeard && desk.text == "आज phone m"
        }
        check("the next phrase ends it") {
            let desk = offered()
            desk.result = nil
            desk.say("घर")
            return !desk.display.asHeard && desk.text == "आज phone घर "
        }
        check("it ends after five seconds, and Tab is a key again") {
            let desk = offered()
            desk.optionV(); desk.schedule.advance(5.1)
            return !desk.display.asHeard && !desk.tab() && desk.text == "आज phone "
        }
        check("nothing is swapped after the caret moved") {
            let desk = offered()
            desk.optionV()
            desk.document.caret.location = 0
            return !desk.tab() && desk.text == "आज phone "
        }
        check("an offer in an empty field") { let desk = offered(""); return desk.display.asHeard && desk.tab() && desk.text == " फोन " }
        check("leaving the field after the microphone is off ends it") {
            let desk = offered()
            desk.optionV()
            desk.controller.deactivateServer(desk.document)
            return !desk.display.asHeard && desk.notice == VoiceWording.off
        }
        check("no offer when nothing changed") { let desk = Desk(); desk.optionV(); desk.say("घर"); return !desk.display.asHeard }
    }

    // MARK: Keys during a dictation

    private func keys() {
        /// Types while a phrase is being written, then lets it arrive.
        func during(_ phrase: String = "म भोलि", mode: TypingLanguage = .nepali, _ work: (Desk) -> Void) -> Desk {
            let desk = Desk(mode: mode)
            desk.optionV(); desk.begin(phrase)
            desk.schedule.runsBackground = false
            work(desk)
            desk.schedule.runsBackground = true
            desk.schedule.settle()
            return desk
        }
        check("a letter ends it and starts a word after the text") {
            let desk = Desk()
            desk.optionV(); desk.begin("म भोलि")
            desk.type("a")
            return !desk.isOn && desk.text == "म भोलि a" && desk.notice == nil
        }
        check("letters typed meanwhile are converted as typing") {
            let desk = during { $0.type("ghar ") }
            return desk.text == "म भोलि घर "
        }
        check("Return is not sent early") {
            let desk = Desk()
            desk.optionV(); desk.begin("म भोलि")
            let used = desk.enter()
            return used && desk.text == "म भोलि " && desk.notice == VoiceWording.keysNotApplied
        }
        check("characters around Return are kept, joined by one space") {
            let desk = during { $0.type("ma"); $0.enter(); $0.type("ghar") }
            return desk.text == "म भोलि म ghar" && desk.notice == VoiceWording.keysNotApplied
        }
        check("Delete corrects what was typed meanwhile") {
            let desk = during(mode: .nepali) { $0.type("helo"); $0.delete(); $0.type("lo") }
            return desk.text == "म भोलि hello" && desk.notice == nil
        }
        check("Delete with nothing typed leaves the text whole") {
            let desk = during { $0.delete(); $0.type("ma") }
            return desk.text == "म भोलि ma" && desk.notice == VoiceWording.keysNotApplied
        }
        check("an Option character is kept") {
            let desk = during { _ = $0.press("[", code: 33, option: true, characters: "“") }
            return desk.text == "म भोलि “"
        }
        check("letters survive when nothing was heard") {
            let desk = Desk()
            desk.optionV(); desk.type("k")
            return desk.text == "k" && !desk.isOn
        }
        check("characters keep their place around a mode key") {
            let desk = during { $0.type("ma"); $0.press("z", code: 6, option: true, characters: "Ω"); $0.type("ok ") }
            return desk.text == "म भोलि maok " && desk.item("English")?.state == .on && desk.calls[0].mode == .nepali
        }
        check("a mode chosen in the menu waits for the phrase") {
            let desk = Desk()
            desk.optionV(); desk.begin("म भोलि")
            desk.schedule.runsBackground = false
            desk.choose("English")
            let waits = !desk.isOn && desk.item("English")?.state == .off
            desk.schedule.runsBackground = true
            desk.schedule.settle()
            return waits && desk.text == "म भोलि " && desk.calls[0].mode == .nepali && desk.item("English")?.state == .on
        }
        check("the last of two modes chosen meanwhile counts") {
            let desk = during { $0.choose("English"); $0.choose("Nepali + EN") }
            return desk.text == "म भोलि " && desk.item("Nepali + EN")?.state == .on
        }
        check("choosing the mode that is on does not end it") {
            let desk = Desk()
            desk.optionV(); desk.choose("Nepali + EN")
            return desk.isOn
        }
        check("Option-Z while listening") {
            let desk = Desk()
            desk.optionV(); desk.begin("म भोलि")
            desk.press("z", code: 6, option: true, characters: "Ω")
            return !desk.isOn && desk.text == "म भोलि " && desk.item("English")?.state == .on
        }
    }

    // MARK: Menu, settings, permission

    private func menu(_ defaults: UserDefaults) {
        check("the menu has the voice item with the model as its tooltip, and the two settings") {
            let desk = Desk()
            return desk.voiceLines == ["Voice typing (Beta, Option-V)", "Voice: English words in English", "Voice: numbers as digits"]
                && desk.item(VoiceWording.menuItem)?.toolTip == "check-model" && desk.item(VoiceWording.menuItem)?.isEnabled == true
                && desk.item(VoiceWording.menuNumbers)?.state == .on && desk.item(VoiceWording.menuEnglishWords)?.state == .on
        }
        check("in English the menu names macOS Dictation and Option-V is not taken") {
            let desk = Desk(mode: .english)
            let used = desk.optionV()
            return !used && desk.text == "√" && desk.capture.opened == 0 && desk.voiceLines == [VoiceAvailability.englishMode.menuLine!]
        }
        check("switched off: one disabled line, no settings, Option-V types its character") {
            let desk = Desk()
            desk.onOff.isOn = false
            return !desk.optionV() && desk.text == "√" && desk.voiceLines == ["Voice typing (Beta) is off. Turn it on in NepType → Typing Settings."]
        }
        check("switched off while listening ends it as Option-V does") {
            let desk = Desk()
            desk.optionV(); desk.begin("घर")
            desk.onOff.isOn = false
            desk.schedule.advance(1.1)
            return !desk.isOn && desk.text == "घर "
        }
        check("the switch is on when it was never set") { VoiceSwitch(defaults).isOn }
    }

    private func settings(_ defaults: UserDefaults) {
        func flags(_ mode: TypingLanguage) -> UInt32? { let desk = Desk(mode: mode); desk.optionV(); desk.say("घर"); return desk.calls.first?.flags }
        let digits = NepaliDigitsPreference.shared
        check("3 in Nepali + EN, 7 in All Nepali") { flags(.nepali) == 3 && flags(.allNepali) == 7 }
        digits[.nepali] = true; digits[.allNepali] = false
        check("3 in All Nepali without Nepali digits, 7 in Nepali + EN with them") { flags(.allNepali) == 3 && flags(.nepali) == 7 }
        check("practice uses the Nepali + EN choice") {
            let practice = Practice(mode: .allNepali)
            practice.click(); practice.desk.say("5 जना")
            return practice.desk.calls.first?.flags == 7
        }
        digits[.nepali] = nil; digits[.allNepali] = nil
        PurnabiramSpacePreference.shared.isOn = true
        check("11 in Nepali + EN with a space before the purnabiram") { flags(.nepali) == 11 && Desk().item("Space before ।")?.state == .on }
        PurnabiramSpacePreference.shared.isOn = false
        check("one setting off is passed, and kept after a restart") {
            Desk().choose(VoiceWording.menuNumbers)
            let one = flags(.nepali) == 1 && !VoiceSettings(defaults).numbersAsDigits && Desk().item(VoiceWording.menuNumbers)?.state == .off
            Desk().choose(VoiceWording.menuNumbers); Desk().choose(VoiceWording.menuEnglishWords)
            let two = flags(.nepali) == 2 && !VoiceSettings(defaults).englishWords
            Desk().choose(VoiceWording.menuEnglishWords)
            return one && two && flags(.nepali) == 3
        }
    }

    private func permission() {
        check("the first use asks, and Allow does not open the microphone") {
            let desk = Desk()
            desk.permission.access = .undecided
            desk.optionV()
            let asked = desk.permission.requests == 1 && desk.capture.opened == 0
            desk.permission.answer(true)
            let ready = desk.notice == VoiceWording.ready && desk.capture.opened == 0
            desk.optionV()
            return asked && ready && desk.isOn
        }
        check("denied: the notice, the menu line that opens the settings, and typing as before") {
            let desk = Desk()
            desk.permission.access = .denied
            desk.optionV()
            let told = desk.notice == VoiceWording.denied && desk.capture.opened == 0 && desk.text.isEmpty && desk.permission.requests == 0
            var opened: URL?
            VoiceInput.open = { opened = $0 }
            desk.choose(VoiceWording.menuDenied)
            desk.type("namaste ")
            return told && opened == VoiceInput.microphoneSettings && desk.text == "नमस्ते " && desk.item(VoiceWording.menuItem) == nil
        }
    }

    private func offering() {
        func refused(_ change: (inout VoiceInstallation) -> Void, _ line: String) -> Bool {
            var installation = VoiceInstallation()
            change(&installation)
            let desk = Desk(installation: installation)
            let used = desk.optionV()
            let item = desk.item(line)
            return !used && desk.text == "√" && desk.voiceLines == [line] && item?.isEnabled == false && desk.capture.opened == 0 && desk.permission.requests == 0
        }
        check("a library or an architecture without voice typing") { refused({ $0.supported = false }, "Voice typing (Beta) isn't available on this Mac") }
        check("a macOS older than the voice minimum") { refused({ $0.minimumSystem = "14.0"; $0.system = [13, 6, 1] }, "Voice typing (Beta) needs macOS 14.0 or later") }
        check("a missing model or runtime library") { refused({ $0.filesPresent = false }, "Voice typing (Beta) isn't available. Reinstall NepType.") }
        let (_, installation) = SpeechLibrary.open()
        #if arch(arm64)
        check("this bundle is complete") { installation.supported && installation.filesPresent }
        #else
        check("this bundle is complete, or has voice typing off on Intel") {
            installation.supported ? installation.filesPresent : refused({ $0 = installation }, "Voice typing (Beta) isn't available on this Mac")
        }
        #endif
        check("a bundle without its files is not") {
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent("neptype-voice-check-\(UUID().uuidString).bundle")
            defer { try? FileManager.default.removeItem(at: folder) }
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            guard let empty = Bundle(url: folder) else { return false }
            return !SpeechLibrary.open(bundle: empty).installation.filesPresent
        }
        _ = SpeechLibrary.open() // the real path again
    }

    // MARK: Panel

    private func panel() {
        func content(_ state: VoicePanelState, _ asHeard: Bool = false) -> VoicePanel.Content { VoicePanel.content(state, asHeard: asHeard) }
        let words = VoicePartial(committed: "म भोलि", pending: "office")
        check("what each state shows") {
            content(.listening(VoicePartial(), speech: true)) == .init(microphone: true, speech: true, text: "Listening…")
                && content(.listening(words, speech: true)) == .init(microphone: true, speech: true, text: "म भोलि ", pending: "office")
                && content(.writing(microphone: true)) == .init(microphone: true, text: "Writing…") && content(.writing(microphone: false)) == .init(text: "Writing…")
                && content(.hidden, true) == .init(asHeard: true) && content(.hidden).isEmpty && content(.notice("x")) == .init(text: "x")
        }
        check("Beta and the keys") { VoiceWording.beta == "Beta" && VoiceWording.keys == "⌥V Done · Esc Cancel" && VoiceWording.ready == "Voice typing (Beta) is ready. Press Option-V to start." }
        let screen = NSRect(x: 0, y: 0, width: 1440, height: 900), size = NSSize(width: 340, height: 57)
        func origin(_ caret: NSRect) -> NSPoint { VoicePanel.origin(size: size, caret: caret, screens: [screen], main: screen) }
        check("under the caret, above it at the bottom, inside the screen, and at the bottom centre without a caret") {
            origin(NSRect(x: 200, y: 500, width: 1, height: 18)) == NSPoint(x: 200, y: 437) && origin(NSRect(x: 200, y: 20, width: 1, height: 18)) == NSPoint(x: 200, y: 44)
                && origin(NSRect(x: 1400, y: 500, width: 1, height: 18)) == NSPoint(x: 1100, y: 437) && origin(.zero) == NSPoint(x: 550, y: 40)
        }
        check("the last two lines of long words, and a notice whole") {
            let long = (1...80).map { "शब्द\($0)" }.joined(separator: " ")
            let shown = VoicePanelView.lines(content(.listening(VoicePartial(committed: long, pending: "अन्त"), speech: true))).first?.string ?? ""
            return shown.hasSuffix("शब्द80 अन्त") && shown.count < 120 && VoicePanelView.lines(content(.notice(long))).first?.string == long
        }
        check("the panel takes no focus and hides the word list") {
            let panel = VoicePanel(), desk = Desk(display: panel)
            desk.optionV()
            let shown = panel.isVisible && SharedPanel.covered && panel.content.microphone && NSApp.keyWindow == nil
            desk.escape()
            return shown && !panel.isVisible && !SharedPanel.covered
        }
        check("the microphone symbol goes with the microphone") {
            let desk = Desk()
            desk.optionV(); desk.begin("घर"); desk.schedule.runsBackground = false
            desk.hear(2)
            let between = desk.display.state == .writing(microphone: true)
            desk.optionV()
            let after = desk.display.state == .writing(microphone: false)
            desk.schedule.runsBackground = true; desk.schedule.settle()
            return between && after && desk.display.state == .hidden && desk.display.announcements == ["Voice typing on", "Voice typing off"]
        }
        check("a notice goes after four seconds or with the next key") {
            let desk = Desk()
            desk.optionV(); desk.hear(0, 8.1)
            let shown = desk.notice != nil
            desk.schedule.advance(4.1)
            let gone = desk.notice == nil
            desk.optionV(); desk.hear(0, 8.1); desk.type("a")
            return shown && gone && desk.notice == nil
        }
    }

    // MARK: Practice

    /// The app's window as the input method sees it.
    @MainActor private final class Practice {
        let desk: Desk, mark = VoicePracticeMark()
        var sent: [String] = [], front = VoicePracticeGate.Program(identifier: "local.check.app", team: "TEAM", valid: true), looked = 0
        var listener: PracticeListener!
        init(mode: TypingLanguage = .nepali, team: String? = "TEAM") {
            desk = Desk("", mode: mode)
            desk.document.application = "local.check.app"
            listener = PracticeListener(voice: desk.voice, app: "local.check.app", team: team, front: { [unowned self] in looked += 1; return front }, send: { [unowned self] in sent.append($0) })
        }
        func put(_ text: String) { desk.document.text = NSMutableString(string: text); desk.document.caret = NSRange(location: (text as NSString).length, length: 0) }
        func send(_ word: String, _ number: UInt64? = nil) { listener.receive("\(word) \(number ?? mark.number)"); desk.schedule.settle() }
        /// A click: the mark, the message, and the box emptied at the first answer.
        func click() { put(mark.text); send("start"); put("") }
        var words: [String] { sent.map { String($0.split(separator: " ")[0]) } }
    }

    private func practice() {
        func nothing(_ name: String, _ change: (Practice) -> Void) {
            check("a start without a click opens nothing: " + name) {
                let practice = Practice()
                practice.put(practice.mark.text)
                change(practice)
                let before = practice.desk.text
                practice.send("start")
                return practice.desk.capture.opened == 0 && practice.desk.permission.requests == 0 && practice.desk.text == before && practice.sent.isEmpty && practice.desk.display.history.isEmpty
            }
        }
        nothing("an empty box") { $0.put("") }
        nothing("the pad's own text") { $0.put("मेरो घर") }
        nothing("text around the mark") { $0.put($0.mark.text + " ") }
        nothing("a longer text") { $0.put(String(repeating: "क", count: 300)) }
        nothing("another app") { $0.desk.document.application = "com.example.other" }
        nothing("another app in front") { $0.front.identifier = "com.example.other" }
        nothing("another signature") { $0.front.team = "OTHER" }
        nothing("a broken signature") { $0.front.valid = false }
        nothing("no active field") { _ in VoiceInput.active = nil }
        check("without a mark the signature is not even looked up") { let practice = Practice(); practice.put("क"); practice.send("start"); return practice.looked == 0 }
        check("a local build has no Team ID and checks the identifier") {
            let practice = Practice(team: nil)
            practice.front = .init(identifier: "local.check.app", team: nil, valid: true)
            practice.click()
            return practice.desk.isOn
        }
        check("a used mark opens nothing") {
            let practice = Practice()
            practice.click(); practice.send("end"); practice.sent = []
            practice.click()
            return !practice.desk.isOn && practice.desk.capture.opened == 1 && practice.sent.isEmpty
        }
        check("a start repeated before the box is active starts once") {
            let practice = Practice()
            practice.put(practice.mark.text)
            VoiceInput.active = nil
            practice.send("start"); practice.send("start")
            let early = practice.sent.isEmpty
            VoiceInput.active = practice.desk.controller
            practice.send("start"); practice.send("start"); practice.send("start")
            return early && practice.desk.capture.opened == 1
        }
        for mode in [TypingLanguage.english, .allNepali] {
            check("one phrase in Nepali + EN with no text around it, whatever the mode (\(mode.rawValue))") {
                let practice = Practice(mode: mode)
                let saved = NepaliModePreference.shared.mode, item = practice.desk.controller.menu().items.first { $0.state == .on }?.title
                practice.click()
                practice.desk.say("म आज office जान्छु")
                return practice.desk.calls == [.init(raw: "म आज office जान्छु", before: "", after: "", mode: .nepali, flags: 3)] && practice.desk.document.inserted == ["म आज office जान्छु "]
                    && !practice.desk.isOn && !practice.desk.voice.isActive && practice.words == ["starting", "listening", "hearing", "writing", "text"]
                    && NepaliModePreference.shared.mode == saved && practice.desk.controller.menu().items.first { $0.state == .on }?.title == item
            }
        }
        check("no panel, notice or offer in a practice") {
            let practice = Practice()
            practice.desk.result = { _ in .insert(text: "phone", asHeard: "फोन") }
            practice.click(); practice.desk.schedule.advance(1); practice.desk.say("फोन")
            return practice.desk.display.history.isEmpty && !practice.desk.display.asHeard && practice.desk.display.announcements.isEmpty
        }
        check("a dictation in the pad after forged messages shows the panel") {
            let practice = Practice()
            practice.put("क"); practice.send("start"); practice.send("stop"); practice.send("end")
            practice.desk.optionV()
            practice.send("end")
            return practice.desk.isOn && practice.desk.display.state == .listening(VoicePartial(), speech: false)
        }
        check("end, stop and leaving") {
            let ended = Practice(); ended.click(); ended.desk.begin("घर"); ended.send("end")
            let left = Practice(); left.click(); left.desk.begin("घर"); left.desk.controller.deactivateServer(left.desk.document); left.desk.schedule.settle()
            let stopped = Practice(); stopped.click(); stopped.desk.begin("घर"); stopped.send("stop")
            return [ended, left].allSatisfy { !$0.desk.isOn && $0.desk.text.isEmpty && $0.words.last == "cancelled" } && stopped.desk.text == "घर " && stopped.words.last == "text"
        }
        check("the prompt, allowed and denied") {
            @MainActor func asked(_ allowed: Bool) -> [String] {
                let practice = Practice()
                practice.desk.permission.access = .undecided
                practice.click(); practice.desk.permission.answer(allowed)
                return practice.desk.capture.opened == 0 && practice.desk.display.history.isEmpty ? practice.words : []
            }
            let denied = Practice()
            denied.desk.permission.access = .denied
            denied.click(); denied.send("check", 7)
            return asked(true) == ["asking", "ready"] && asked(false) == ["asking", "denied"] && denied.sent == ["denied \(denied.mark.number)", "denied 7"]
        }
        func last(_ prepare: (Desk) -> Void = { _ in }, _ then: (Desk) -> Void = { _ in }) -> String? {
            let practice = Practice()
            prepare(practice.desk); practice.click(); then(practice.desk)
            practice.desk.schedule.runsBackground = true
            practice.desk.schedule.settle()
            return practice.desk.isOn || !practice.desk.display.history.isEmpty ? nil : practice.words.last
        }
        check("the word for each cause") {
            last({ $0.capture.hasDevice = false }) == "no_mic" && last({ $0.capture.failure = .busy }) == "mic_busy" && last({ $0.capture.failure = .noSound }) == "no_sound"
                && last({ $0.capture.failure = .failed }) == "failed" && last({ $0.secure.isOn = true }) == "secure" && last({ $0.library.setLoadCode(-4) }) == "unavailable"
                && last({ _ in }, { $0.hear(0, 8.1) }) == "nothing" && last({ _ in }, { $0.hear(-2) }) == "failed" && last({ $0.onOff.isOn = false }) == "unavailable"
        }
        check("a load that is late") { last({ $0.schedule.runsBackground = false }, { $0.capture.hear(1); $0.schedule.settle(); $0.voice.stopPractice(); $0.schedule.advance(15.1) }) == "failed" }
        check("a lost microphone, with and without words") {
            @MainActor func lost(_ text: String?) -> String? {
                last({ _ in }, {
                    if let text { $0.library.script(text: text) }
                    $0.hear(1); $0.capture.hasDevice = false; $0.capture.change(); $0.schedule.settle()
                })
            }
            return lost("घर") == "text" && lost(nil) == "mic_lost"
        }
        check("messages hold a known word and the number, and never the mark or the text") {
            let practice = Practice()
            practice.click(); practice.desk.say("म आज office जान्छु"); practice.send("check")
            return !practice.sent.isEmpty && practice.sent.allSatisfy { VoicePracticeMessage<VoicePracticeWord>($0) != nil && !$0.contains(practice.mark.secret) }
        }
    }

    // MARK: Sound, engine, and nothing stored

    private func audio() {
        func buffer(_ rate: Double, _ channels: AVAudioChannelCount) -> AVAudioPCMBuffer {
            let buffer = AVAudioPCMBuffer(pcmFormat: AVAudioFormat(standardFormatWithSampleRate: rate, channels: channels)!, frameCapacity: AVAudioFrameCount(rate / 10))!
            buffer.frameLength = buffer.frameCapacity
            for channel in 0..<Int(channels) { for frame in 0..<Int(buffer.frameLength) { buffer.floatChannelData![channel][frame] = channel == 0 ? 0.5 : 0.25 } }
            return buffer
        }
        for (rate, channels, value) in [(48000.0, 2, 0.375), (44100, 1, 0.5), (16000, 1, 0.5)] as [(Double, AVAudioChannelCount, Float)] {
            check("\(Int(rate)) Hz with \(channels) channel(s) stays at its rate as one channel") {
                let chunk = VoiceSamples.mono(buffer(rate, channels))
                return chunk.rate == rate && chunk.samples.count == Int(rate / 10) && chunk.samples.allSatisfy { $0 == value } && VoiceSamples.sessionRate(for: rate) == rate
            }
        }
        check("96000 Hz becomes 16000 samples a second") {
            let desk = Desk()
            desk.capture.rate = 96000
            desk.optionV(); desk.hear(1, 1)
            return desk.library.sessions[0].rate == 16000 && abs(desk.library.sessions[0].samples - 16000) <= 160
        }
        check("why a microphone does not open") {
            Microphone.reason(Int(kAudioDevicePermissionsError)) == .busy && Microphone.reason(Int(kAudioHardwareNotRunningError)) == .noSound && Microphone.reason(-1) == .failed
        }
    }

    private func engine() {
        check("through the real engine: spacing, English words and Nepali digits") {
            @MainActor func write(_ said: [String], _ mode: TypingLanguage, _ text: String = "") -> String {
                let desk = Desk(text, mode: mode)
                VoiceInput.convert = { VoiceText.convert($0, before: $1, after: $2, mode: $3, flags: $4) }
                desk.optionV(); said.forEach { desk.say($0) }
                return desk.text
            }
            let mixed = write(["म आज अफिस जान्छु", "घर"], .nepali, "नमस्ते"), nepali = write(["३ बजे"], .allNepali)
            let good = mixed.hasPrefix("नमस्ते म आज office जान्छु घर") && nepali.hasPrefix("३ बजे")
            if !good { print("     got \(mixed) and \(nepali)") }
            return good
        }
    }

    private func nothingStored(_ defaults: UserDefaults) {
        check("a dictation and a practice leave nothing in preferences or on the clipboard") {
            let board = NSPasteboard.general.changeCount, said = "अनौठोपरीक्षणवाक्य"
            let desk = Desk()
            desk.optionV(); desk.say(said); desk.optionV()
            let practice = Practice()
            practice.click(); practice.desk.say(said)
            defaults.synchronize()
            let stored = "\(defaults.dictionaryRepresentation())\(UserDefaults.standard.dictionaryRepresentation())"
            return desk.text.contains(said) && practice.desk.text.contains(said) && !stored.contains(said) && !stored.contains(practice.mark.secret) && NSPasteboard.general.changeCount == board
        }
    }

    // MARK: With the real library

    /// `--voice-check --transcribe FILE`: a recording through the real library, queue and session
    /// handling, in pieces the size the microphone gives. Prints what was heard, phrase by phrase.
    static func transcribe(_ path: String) -> Int32 {
        @MainActor final class Writer: VoiceHost {
            var phrases: [String] = []
            func voiceFinishWord() {}
            func voiceInsert(_ phrase: VoicePhrase) -> VoiceInsertion { phrases.append(phrase.transcript); return .inserted(text: phrase.transcript, asHeard: false) }
            func voiceSwapAsHeard() -> Bool { false }
            func voiceType(_ item: HeldItem) {}
        }
        // This compares words, not speed: the Intel slice under Rosetta can need longer than the
        // time after which voice typing gives up, which has checks of its own.
        final class Patient: VoiceSchedule {
            let real = SystemSchedule()
            @MainActor func after(_ seconds: Double, _ work: @escaping @MainActor @Sendable () -> Void) -> VoiceTimer { real.after(seconds * 10, work) }
            func background(_ work: @escaping @Sendable () -> Void) { real.background(work) }
            func main(_ work: @escaping @MainActor @Sendable () -> Void) { real.main(work) }
        }
        guard let file = try? AVAudioFile(forReading: URL(fileURLWithPath: path)) else { print("Cannot read the recording"); return 2 }
        let (library, installation) = SpeechLibrary.open(), capture = FakeCapture(), writer = Writer()
        capture.rate = file.processingFormat.sampleRate
        let voice = VoiceTyping(library: library, capture: capture, permission: FakePermission(), secureInput: FakeSecureInput(),
                                schedule: Patient(), display: FakeDisplay(), installation: installation, switchedOn: { true })
        let press = { voice.key(VoiceKey(.optionV), host: writer, english: false) }
        guard press() else { print("Voice typing is not complete in this bundle"); return 1 }
        let size = AVAudioFrameCount(capture.rate / 10)
        while let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: size), (try? file.read(into: buffer, frameCount: size)) != nil, buffer.frameLength > 0 {
            capture.hear(VoiceSamples.mono(buffer))
            RunLoop.main.run(until: Date())
        }
        let end = ProcessInfo.processInfo.systemUptime
        if voice.isActive { _ = press() }
        while voice.isActive, ProcessInfo.processInfo.systemUptime - end < 150 { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
        fputs(String(format: "%.2f s after the last sound\n", ProcessInfo.processInfo.systemUptime - end), stderr)
        writer.phrases.forEach { print($0) }
        return voice.loadFailure == nil && !voice.isActive ? 0 : 1
    }

    /// `--voice-check --pictures FOLDER`: the panel in light and dark, for a look at the drawing.
    static func pictures(_ folder: String) -> Int32 {
        let words = VoicePartial(committed: "म आज office", pending: "जान्छु")
        let states: [(String, VoicePanelState, Bool)] = [("listening", .listening(VoicePartial(), speech: false), false), ("words", .listening(words, speech: true), false),
            ("writing", .writing(microphone: true), false), ("stopping", .writing(microphone: false), false), ("as-heard", .hidden, true),
            ("words-as-heard", .listening(words, speech: true), true), ("ready", .notice(VoiceWording.ready), false), ("denied", .notice(VoiceWording.denied), false)]
        for (look, name) in [(NSAppearance.Name.aqua, "light"), (.darkAqua, "dark")] {
            let sheet = NSView(frame: .zero)
            sheet.appearance = NSAppearance(named: look)
            var y: CGFloat = 16
            for (_, state, asHeard) in states.reversed() {
                let view = VoicePanelView()
                view.content = VoicePanel.content(state, asHeard: asHeard)
                view.frame = NSRect(origin: NSPoint(x: 16, y: y), size: view.fittingSize)
                sheet.addSubview(view)
                y += view.frame.height + 14
            }
            sheet.frame = NSRect(x: 0, y: 0, width: 372, height: y)
            let window = NSWindow(contentRect: sheet.frame, styleMask: .borderless, backing: .buffered, defer: false)
            window.contentView = sheet
            guard let picture = sheet.bitmapImageRepForCachingDisplay(in: sheet.bounds) else { return 1 }
            sheet.cacheDisplay(in: sheet.bounds, to: picture)
            guard (try? picture.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: folder).appendingPathComponent("voice-panel-\(name).png"))) != nil else { return 1 }
        }
        return 0
    }
}
#endif
