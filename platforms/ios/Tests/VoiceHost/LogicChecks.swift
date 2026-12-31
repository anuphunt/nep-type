import ActivityKit
import AVFoundation
import UIKit

private final class LastError: @unchecked Sendable { var code: Int32 = -4 }

/// The whole way from the microphone key to the text, without a model, a microphone or a second program.
@MainActor struct LogicChecks {
    let check: (String, Bool) -> Void
    private let hello = "नमस्ते", home = "म घर जान्छु"
    /// The engine leaves a space after a phrase.
    private let helloIn = "नमस्ते ", homeIn = "म घर जान्छु "

    func run() { handOff(); dictation(); fields(); endings(); held(); undo(); failures(); session(); counting(); practice(); model(); small() }

    private func handOff() {
        var r = Rig()
        r.keyboard.tapped(); r.settle()
        check("handoff_opens_app", r.host.opened == [URL(string: "neptype://voice")!] && r.keyboard.panel == .swipeBack)
        check("handoff_note_without_text", r.own.object(forKey: "voiceHandOffTime") != nil)
        r.keyboard.hostLeft(); r.keyboard.disappeared()
        r.session.openedByAddress(); r.settle()
        check("handoff_session_on", r.session.state == .on && r.session.fromKeyboard && r.surroundings.activity && r.capture.isOn)
        r.keyboard.appeared(); r.wait(0.5)
        check("handoff_listens_on_return", r.isListening && r.link.count(.start) == 2)
        r.say(hello)
        check("handoff_inserts", r.editor.text == helloIn && r.editor.inserts.count == 1)
        r.keyboard.done(); r.wait(1)
        check("done_shows_keys", r.keyboard.panel == .none && !r.session.isDictating && r.session.state == .on)
        r.keyboard.disappeared(); r.keyboard.appeared(); r.wait(3)
        check("no_second_start_by_itself", !r.isListening && r.link.count(.start) == 2)

        r = Rig(); r.keyboard.tapped(); r.settle(); r.session.openedByAddress(); r.wait(1)
        check("session_ready_before_the_app_is_seen", !r.isListening)
        r.keyboard.hostLeft(); r.wait(0.3); r.keyboard.hostReturned(); r.wait(0.5)
        check("starts_once_on_return", r.isListening)

        r = Rig(); r.keyboard.tapped(); r.settle(); r.session.openedByAddress(); r.settle(); r.restartKeyboard(); r.wait(0.5)
        check("restarted_keyboard_listens", r.isListening)
        r = Rig("abc"); r.keyboard.tapped(); r.settle(); r.session.openedByAddress(); r.settle()
        r.keyboard.disappeared(); r.editor.document = UUID(); r.keyboard.appeared(); r.wait(0.5)
        check("new_identifier_same_field", r.isListening)
        for (name, text, listens) in [("same", "abc", true), ("other", "other", false)] {
            r = Rig("abc"); r.keyboard.tapped(); r.settle(); r.session.openedByAddress(); r.settle()
            r.keyboard.disappeared(); r.editor.document = nil; r.editor.set(text); r.newKeyboard(); r.wait(0.6); r.editor.document = UUID(); r.wait(2)
            check("new_keyboard_object_\(name)_text", r.isListening == listens && (listens || r.keyboard.panel == .none))
        }
        check("text_at_the_tap_not_stored", { let r = Rig("abcxyz"); r.keyboard.tapped(); r.settle(); return !r.stored.contains("abcxyz") }())
        r = Rig("abc"); r.keyboard.tapped(); r.settle(); r.session.openedByAddress(); r.settle()
        r.editor.document = UUID(); r.restartKeyboard(); r.wait(3)
        check("new_identifier_restarted_keyboard", !r.isListening && r.keyboard.panel == .none)
        r = Rig("abc"); r.keyboard.tapped(); r.settle(); r.session.openedByAddress(); r.settle()
        r.keyboard.disappeared(); r.editor.document = UUID(); r.editor.set("other"); r.keyboard.appeared(); r.wait(3)
        check("different_field_after_the_trip", !r.isListening && r.keyboard.panel == .none && r.own.object(forKey: "voiceHandOffTime") == nil)
        r = Rig("abc"); r.keyboard.tapped(); r.settle(); r.session.openedByAddress(); r.settle()
        r.keyboard.disappeared(); r.host.fits = false; r.keyboard.appeared(); r.wait(3)
        check("secure_field_after_the_trip", !r.isListening && r.keyboard.panel == .none)

        r = Rig("abc"); r.keyboard.tapped(); r.settle(); r.session.openedByAddress(); r.settle()
        let document = r.editor.document
        r.keyboard.disappeared(); r.editor.document = nil; r.keyboard.appeared(); r.wait(0.8)
        check("late_identifier_waits", r.keyboard.panel == .swipeBack)
        r.editor.document = document; r.wait(0.6)
        check("late_identifier_listens", r.isListening)
        r = Rig("abc"); r.keyboard.tapped(); r.settle(); r.session.openedByAddress(); r.settle()
        r.keyboard.disappeared(); r.editor.document = nil; r.keyboard.appeared(); r.wait(2)
        check("identifier_never_comes", r.keyboard.panel == .none && r.own.object(forKey: "voiceHandOffTime") == nil)
        r.keyboard.tapped(); r.wait(2)
        check("no_start_without_identifier", !r.isListening && r.link.count(.start) == 1)
        r = Rig("abc"); r.keyboard.tapped(); r.settle(); r.session.openedByAddress(); r.settle()
        r.keyboard.disappeared(); r.editor.document = UUID(); r.editor.set(""); r.keyboard.appeared(); r.wait(0.7); r.editor.set("abc"); r.wait(0.7)
        check("late_field_listens", r.isListening)

        r = Rig(); r.host.opens = false; r.keyboard.tapped(); r.settle()
        check("open_refused", r.keyboard.panel == .openFailed && r.own.object(forKey: "voiceHandOffTime") == nil && !r.shared.takeStamp())
        r = Rig(); r.keyboard.tapped(); r.settle(); r.keyboard.cancel()
        check("cancel_drops_stamp", r.keyboard.panel == .none && !r.shared.takeStamp())
        r = Rig(); r.keyboard.tapped(); r.settle(); r.keyboard.disappeared(); r.session.openedByAddress(); r.settle(); r.wait(181); r.keyboard.appeared(); r.wait(2)
        check("three_minutes_later_no_start", !r.isListening)
        r = Rig(); r.keyboard.tapped(); r.settle(); r.keyboard.keyPressed(); r.session.openedByAddress(); r.settle(); r.newKeyboard(); r.wait(2)
        check("key_press_ends_the_handoff", !r.isListening && r.keyboard.panel == .none && r.link.count(.start) == 1 && r.own.object(forKey: "voiceHandOffTime") == nil)
        r = Rig(); r.keyboard.tapped(); r.settle(); r.keyboard.disappeared(); r.keyboard.appeared(); r.wait(2)
        check("back_without_session_or_answer", r.message == VoiceKeyboard.Text.unavailable)
        r.wait(4); check("message_goes", r.keyboard.panel == .none)
        r = Rig(); r.permission.access = .undecided; r.keyboard.tapped(); r.settle(); r.session.openedByAddress(); r.settle(); r.keyboard.disappeared(); r.keyboard.appeared(); r.wait(2)
        check("unfinished_steps_no_message", r.keyboard.panel == .none && r.session.state == .needsPermission && r.permission.requests == 0)
        r = Rig(); r.permission.access = .denied; r.keyboard.tapped(); r.settle(); r.session.openedByAddress(); r.settle(); r.keyboard.disappeared(); r.keyboard.appeared(); r.wait(1)
        check("refused_microphone_message", r.message == VoiceKeyboard.Text.unavailable && !r.capture.isOn)
        r = Rig(); r.host.access = false; r.keyboard.tapped(); r.settle()
        check("needs_full_access", r.keyboard.panel == .needsAccess(steps: false) && r.link.sent.isEmpty == false && r.link.count(.start) == 0)
        r.keyboard.showAccessSteps(); check("access_steps_when_settings_refused", r.keyboard.panel == .needsAccess(steps: true))
        r.keyboard.dismissPanel(); check("not_now", r.keyboard.panel == .none)

        // The address
        r = Rig(); r.session.openedByAddress(); r.settle()
        check("link_without_stamp", r.session.state == .off && !r.capture.isOn)
        r.shared.stampHandOff(); r.wait(31); r.session.openedByAddress(); r.settle()
        check("old_stamp", r.session.state == .off)
        r.shared.stampHandOff(); r.session.openedByAddress(); r.settle(); r.session.end(.person); r.wait(40); r.session.openedByAddress(); r.settle()
        check("stamp_used_once", r.session.state == .off)
        r = Rig(); r.shared.isOn = false; r.shared.stampHandOff(); r.session.openedByAddress(); r.settle()
        check("switched_off_link", r.session.state == .off && !r.shared.takeStamp())
        NotificationCenter.default.post(name: VoiceLink.hinted, object: nil); r.wait(1)
        check("forged_hint_starts_nothing", !r.isListening && !r.capture.isOn)
    }

    private func dictation() {
        var r = Rig(); r.listen()
        check("no_text_while_speaking", { r.library.setPartial(.init(committed: "नम", pending: "स्")); r.capture.hear(1, seconds: 1); r.wait(0.4); return r.editor.text.isEmpty && r.keyboard.panel == .listening(.init(level: 10, words: "नमस्", writing: false)) }())
        r.say(hello); r.say("तिमी कहाँ छौ"); r.say(home)
        check("three_phrases_in_order", r.editor.inserts.count == 3 && r.editor.text.contains("तिमी कहाँ छौ") && r.editor.text.hasSuffix(homeIn) && r.isListening)
        check("one_library_session_each", r.library.sessions.count == 4 && r.library.sessions.prefix(3).allSatisfy { $0.finished && $0.destroyed } && r.library.misuse.isEmpty)
        check("haptic_on_start", r.host.taps == 1)
        r.keyboard.tapped(); r.wait(1); check("second_tap_is_done", r.keyboard.panel == .none)

        // Sound across a phrase boundary: none is lost and none comes twice.
        r = Rig(); r.listen(); r.schedule.runsBackground = false
        r.library.script(text: hello); r.library.script(text: home)
        r.capture.hear(1.01); r.capture.hear(2.02); r.settle()
        for value in [1.03, 1.04, 1.05] as [Float] { r.capture.hear(value) }
        r.schedule.runsBackground = true; r.wait(1)
        r.capture.hear(1.06); r.capture.hear(2.07); r.wait(2)
        check("no_sound_lost_between_phrases", r.library.sessions.flatMap(\.heard) == [1.01, 2.02, 1.03, 1.04, 1.05, 1.06, 2.07] && r.editor.inserts.count == 2)

        r = Rig(); r.listen(); r.speak(hello); r.keyboard.cancel(); r.wait(2)
        check("cancel_drops_a_ready_phrase", r.editor.text.isEmpty && r.keyboard.panel == .none && r.session.state == .on)
        r = Rig(); r.listen(); r.say(hello); r.capture.hear(1, seconds: 1); r.keyboard.cancel(); r.wait(2)
        check("cancel_keeps_inserted", r.editor.text == helloIn && r.library.sessions.last?.cancelled == true)

        // Done while the previous phrase is still being recognised
        r = Rig(); r.listen(); r.schedule.runsBackground = false
        r.library.script(text: hello); r.library.script(text: home)
        r.capture.hear(1); r.capture.hear(2); r.settle(); r.capture.hear(1.5); r.keyboard.done(); r.wait(0.4)
        check("writing_shown", { if case .listening(let state) = r.keyboard.panel { return state.writing }; return false }())
        r.capture.hear(1.6); r.schedule.runsBackground = true; r.wait(2)
        check("done_during_finish_keeps_sound", r.editor.inserts.count == 2 && r.library.sessions.last?.heard == [1.5] && r.keyboard.panel == .none)

        r = Rig(); r.listen(); r.schedule.runsBackground = false; r.library.script(text: hello)
        r.capture.hear(1); r.capture.hear(2); r.settle(); r.keyboard.cancel(); r.settle()
        r.keyboard.tapped(); r.wait(0.5)
        check("quick_new_dictation_listens", r.isListening)
        r.capture.hear(1.25); r.schedule.runsBackground = true; r.settle(); r.capture.hear(2); r.wait(2)
        check("quick_new_dictation_text", r.editor.text == helloIn && r.library.sessions[1].heard == [1.25, 2] && r.library.misuse.isEmpty)

        r = Rig(); r.listen(); r.capture.hear(0, seconds: 8.1); r.wait(0.5)
        check("silence_from_the_start", r.message == VoiceKeyboard.Text.nothingHeard && r.session.state == .on)
        r = Rig(); r.listen(); r.say(hello); r.capture.hear(0, seconds: 8.1); r.wait(0.5)
        check("eight_seconds_of_silence", r.keyboard.panel == .none && r.editor.text == helloIn && r.keyboard.bar == .undo(asHeard: nil))
        r = Rig(); r.listen(); r.capture.hear(1); r.capture.hear(2); r.wait(1)
        check("noise_is_not_speech", r.message == VoiceKeyboard.Text.nothingHeard)
        r = Rig(); r.listen(); r.library.script(text: hello, status: "limit"); r.capture.hear(3); r.wait(2)
        check("phrase_limit", r.editor.text == helloIn && r.message == VoiceKeyboard.Text.stopped && r.session.state == .on)
        r = Rig(); r.listen(); r.library.script(text: "", status: "error", code: -5); r.capture.hear(1); r.capture.hear(2); r.wait(1)
        check("library_error", r.message == VoiceKeyboard.Text.unavailable && !r.capture.isOn && r.session.state == .off)
        r.keyboard.tapped(); r.settle(); check("tap_after_library_error_opens_the_app", r.host.opened.count == 1)
        check("library_error_event", r.surroundings.events.last?["ended_by"] == "error" && r.surroundings.events.last?["error_code"] == "-5")
        Self.events += r.surroundings.events

        // Steady noise for ten minutes
        r = Rig(); r.listen()
        for _ in 0..<600 where r.capture.isOn { r.capture.hear(1, seconds: 1); r.wait(1) }
        check("cap_time", !r.capture.isOn && (299...303).contains(r.schedule.now))
        check("cap_message", r.message == VoiceKeyboard.Text.stopped)
        check("cap_ends_the_session", r.session.state == .off)
        check("cap_event", { r.wait(80); return r.surroundings.events.map { $0["ended_by"] } == ["time_cap"] }())
        Self.events += r.surroundings.events

        r = Rig(); r.listen(); r.schedule.runsBackground = false; r.library.script(text: hello); r.capture.hear(1); r.capture.hear(2); r.wait(21)
        check("twenty_seconds", r.message == VoiceKeyboard.Text.unavailable && r.session.state == .off && r.library.sessions[0].cancelled)
        r.keyboard.tapped(); r.wait(1); check("tap_after_failure_is_busy", !r.isListening && r.library.sessions.count == 1 && r.message == VoiceKeyboard.Text.unavailable && r.host.opened.isEmpty)
        // The app was opened while that call ran, and it has returned since.
        r.session.start(); check("start_while_stuck", r.session.state == .failed); r.schedule.runsBackground = true; r.settle(); r.keyboard.tapped(); r.settle()
        check("tap_after_the_call_opens_the_app", r.host.opened.count == 1)
        r.schedule.runsBackground = true; r.wait(40); check("late_text_is_dropped", r.editor.text.isEmpty && !r.model.isStuck)

        r = Rig(); r.listen(); r.link.isDead = true; r.wait(4)
        check("app_stopped", r.message == VoiceKeyboard.Text.stopped)
        r = Rig(); r.listen(); r.keyboard.disappeared(); r = Rig(); r.listen()
        r.session.model.clock().isFinite ? r.link.isDead = true : (); r.wait(4)
        check("heartbeat_stops_listening", !r.session.isDictating && r.session.state == .on)

        r = Rig(); r.startSession(); r.keyboard.tapped(); r.keyboard.tapped(); r.wait(0.5)
        check("double_tap_starts_once", r.isListening && r.link.count(.start) == 1)
        for hide in [{ (k: VoiceKeyboard) in k.disappeared() }, { $0.hostLeft() }] {
            r = Rig(); r.startSession(); r.keyboard.tapped(); hide(r.keyboard); r.wait(1)
            check("hidden_before_the_start", !r.isListening && !r.session.isDictating && r.keyboard.panel == .none && r.session.state == .on)
            r.keyboard.appeared(); r.settle(); r.keyboard.tapped(); r.wait(0.5); check("tap_after_that_listens", r.isListening)
        }
        // The phone locks: the keyboard goes first, then the session.
        for back in ["appears", "host returns", "new object"] {
            r = Rig(); r.listen(); r.capture.hear(1); back == "host returns" ? r.keyboard.hostLeft() : r.keyboard.disappeared(); r.settle(); r.session.end(.interrupted); r.wait(60)
            check("lock_message_only_on_return", r.message == nil)
            switch back { case "appears": r.keyboard.appeared(); case "host returns": r.keyboard.hostReturned(); default: r.newKeyboard() }
            r.settle()
            check("lock_message_on_return", r.message == VoiceKeyboard.Text.stopped && r.keyboard.bar == .none)
        }
        r = Rig(); r.listen(); r.keyboard.disappeared(); r.wait(5); r.keyboard.appeared(); r.settle(); check("no_lock_message_in_a_session", r.keyboard.panel == .none)
    }

    private func fields() {
        // Safari: the keyboard hears nothing of the other box.
        var r = Rig("one"); r.editor.boxes.append(.init(text: "two", selection: 3..<3)); r.editor.isLate = true; r.listen()
        r.say(hello)
        let first = r.editor.text
        r.editor.focus = 1; r.speak(home); r.wait(4)
        check("other_box_gets_nothing", r.editor.boxes[1].text == "two" && r.editor.boxes[0].text == first && !r.isListening)
        check("other_box_is_offered_the_text", r.keyboard.bar == .held)
        r.keyboard.insertHeld(); r.settle()
        check("offered_text_goes_in_on_tap", r.editor.boxes[1].text.hasSuffix(homeIn) && r.editor.inserts.count == 2)
        r = Rig("one"); r.editor.boxes.append(.init(text: "two", selection: 3..<3)); r.editor.isLate = true; r.listen(); r.speak(home); r.editor.focus = 1; r.wait(4)
        check("other_box_after_the_phrase", r.editor.boxes[1].text == "two")

        r = Rig("abc"); r.listen(); r.capture.hear(1); r.library.script(text: hello); r.editor.document = UUID(); r.keyboard.fieldChanged(); r.wait(2)
        check("another_document", r.editor.text == "abc" && !r.isListening && r.keyboard.bar == .held)
        r = Rig("abc"); r.listen(); r.editor.boxes[0].traits = "other"; r.keyboard.fieldChanged(); r.wait(1)
        check("another_field_in_the_document", !r.isListening)
        r = Rig("abc"); r.listen(); r.capture.hear(1); r.host.fits = false; r.keyboard.fieldChanged(); r.wait(2)
        check("field_turns_secure", r.keyboard.panel == .none && r.library.sessions[0].cancelled && r.keyboard.bar == .none && r.editor.text == "abc")
        r = Rig("abc"); r.listen(); r.capture.hear(1); r.host.language = .english; r.keyboard.modeChanged(); r.wait(2)
        check("english_while_listening", r.keyboard.panel == .none && !r.session.isDictating)
        r = Rig(); r.listen(); r.library.script(text: hello); r.capture.hear(1); r.shared.isOn = false; r.session.switchChanged()
        check("switched_off_closes_the_microphone", !r.capture.isOn)
        r.wait(2); check("switched_off_while_listening", r.editor.text == helloIn && !r.isListening && !r.keyboard.offersKey && r.session.state == .off)
        r.wait(80); check("switched_off_event", r.surroundings.events.map { $0["ended_by"] } == ["person"])

        r = Rig("abc def"); r.editor.boxes[0].selection = 4..<7; r.listen(); r.wait(2)
        check("selection_kept_until_the_phrase", r.editor.boxes[0].selection == 4..<7 && r.editor.moves == 0)
        r.say(hello); check("selection_replaced", r.editor.text == "abc " + helloIn && r.editor.moves > 0)
        r.keyboard.done(); r.wait(1); r.keyboard.undo(); r.wait(2)
        check("undo_restores_selection_text", r.editor.text == "abc def")
        r = Rig(); r.editor.isSilent = true; r.listen(); r.say(hello); r.say(home)
        check("host_reports_no_text", r.editor.inserts.count == 2)
        r.keyboard.done(); r.wait(1); let silent = r.editor.text; r.keyboard.undo(); r.wait(1)
        check("no_undo_without_text", r.editor.text == silent && r.keyboard.bar == .none)
        r = Rig("abc"); r.listen(); let document = r.editor.document; r.editor.document = nil; r.speak(hello); r.wait(1)
        check("identifier_missing_waits", r.editor.inserts.isEmpty && r.isListening)
        r.editor.document = document; r.wait(1); check("identifier_back", r.editor.inserts.count == 1 && r.isListening)
        r = Rig("म  छु"); r.editor.boxes[0].selection = 2..<2; r.listen(); r.say("घरमा"); check("middle_of_text", r.editor.text.contains("म घरमा") && r.editor.text.hasSuffix("छु"))
        check("composed_word_left", r.host.composed == 1)

        // A lost answer: the phrase is taken again, and goes in once.
        r = Rig(); r.listen(); var lost = 0
        r.link.losesReply = { if $0.op == .take, lost == 0 { lost += 1; return true }; return false }
        r.say(hello); check("take_reply_lost", lost == 1 && r.editor.inserts == [helloIn])
        r = Rig(); r.listen(); r.link.losesReply = { $0.op == .ack }; r.say(hello); r.wait(2); check("ack_reply_lost", r.editor.inserts == [helloIn])
        r = Rig(); r.listen(); let answer = r.surroundings.port!
        check("old_id_is_refused", !answer(.init(op: .stop, id: "old")).accepted && !answer(.init(op: .cancel, id: "old")).accepted && r.session.isDictating)
        check("start_while_busy", answer(.init(op: .start, id: "other")).failure == .busy)
    }

    private func endings() {
        func ends(_ name: String, _ kind: String, _ act: (Rig) -> Void) {
            let r = Rig(); r.listen(); r.library.script(text: hello); r.capture.hear(1, seconds: 1); r.wait(0.3)
            act(r); r.wait(2)
            check("ends_\(name)", r.session.state == .off && !r.capture.isOn && !r.surroundings.activity && r.editor.text == helloIn)
            r.wait(80)
            check("ends_\(name)_unloads", r.unloadCount == 1 && r.surroundings.port == nil && r.surroundings.expired == nil)
            check("ends_\(name)_event", r.surroundings.events.count == 1 && r.surroundings.events[0]["ended_by"] == kind)
            Self.events += r.surroundings.events
        }
        let center = NotificationCenter.default
        ends("by_person", "person") { $0.session.end(.person) }
        ends("from_keyboard", "person") { $0.keyboard.endSession() }
        ends("call", "interrupted") { _ in center.post(name: AVAudioSession.interruptionNotification, object: nil, userInfo: [AVAudioSessionInterruptionTypeKey: AVAudioSession.InterruptionType.began.rawValue]) }
        ends("route", "interrupted") { _ in center.post(name: AVAudioSession.routeChangeNotification, object: nil, userInfo: [AVAudioSessionRouteChangeReasonKey: AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue]) }
        ends("lock", "interrupted") { _ in center.post(name: UIApplication.protectedDataWillBecomeUnavailableNotification, object: nil) }
        ends("media_reset", "interrupted") { _ in center.post(name: AVAudioSession.mediaServicesWereResetNotification, object: nil) }

        var r = Rig(); r.listen(); center.post(name: UIApplication.didReceiveMemoryWarningNotification, object: nil); r.wait(1)
        check("memory_during_dictation", r.session.state == .on)
        r.keyboard.done(); r.wait(1); center.post(name: UIApplication.didReceiveMemoryWarningNotification, object: nil); r.wait(1)
        check("memory_when_idle", r.session.state == .off)
        // The background task ends while text waits.
        r = Rig(); r.listen(); r.library.script(text: hello); r.capture.hear(1); r.keyboard.disappeared(); r.settle(); r.session.end(.interrupted); r.wait(1)
        check("text_waits_after_the_end", r.surroundings.port?(.init(op: .status)).waiting == 1)
        r.surroundings.expired?(); r.settle()
        check("text_gone_with_the_task", r.surroundings.port == nil && r.unloadCount == 1)
        r = Rig(); r.listen(); r.schedule.runsBackground = false; r.library.script(text: hello); r.capture.hear(1); r.capture.hear(2); r.settle()
        r.session.end(.person); r.surroundings.expired?(); r.settle()
        check("model_stays_during_a_call", r.unloadCount == 0)
        r.schedule.runsBackground = true; r.settle(); check("model_goes_after_the_call", r.unloadCount == 1 && r.library.misuse.isEmpty)
    }

    private func held() {
        func hold(_ phrases: [String]) -> Rig {
            let r = Rig("abc "); r.listen()
            for phrase in phrases { r.library.script(text: phrase) }
            r.editor.document = nil
            for _ in phrases { r.capture.hear(1); r.capture.hear(2); r.settle() }
            r.keyboard.disappeared(); r.wait(1); r.editor.document = UUID()
            return r
        }
        var r = hold([hello, home]); r.keyboard.appeared(); r.wait(1)
        check("held_offered", r.keyboard.bar == .held && r.editor.inserts.isEmpty)
        r.keyboard.insertHeld(); r.settle()
        check("held_is_one_edit", r.editor.inserts.count == 1 && r.editor.text.contains(hello) && r.editor.text.hasSuffix(homeIn) && r.keyboard.bar == .undo(asHeard: nil))
        r.keyboard.undo(); r.wait(3); check("held_undo_is_one_step", r.editor.text == "abc ")
        r = hold([hello]); r.restartKeyboard(); r.wait(1); check("held_after_restart", r.keyboard.bar == .held)
        r.keyboard.insertHeld(); r.wait(70); check("held_event_after_restart", r.surroundings.events.map { $0["outcome"] } == ["kept"])
        r = hold([hello]); r.keyboard.appeared(); r.wait(1); var lost = 0
        r.link.losesReply = { if $0.op == .take, lost == 0 { lost += 1; return true }; return false }
        r.keyboard.insertHeld(); r.settle(); check("held_offered_again", r.keyboard.bar == .held && r.editor.inserts.isEmpty)
        r.keyboard.insertHeld(); r.settle(); check("held_second_try", r.editor.inserts == [helloIn])
        r = hold([hello]); r.restartKeyboard(); r.wait(1)
        r.keyboard.dismissHeld(); r.wait(12); check("held_dismissed", r.keyboard.bar == .none && r.surroundings.port?(.init(op: .status)).waiting == 0)
        r = hold([hello]); r.keyboard.appeared(); r.wait(320); check("held_too_old", r.keyboard.bar == .none)
        r = hold([hello]); r.keyboard.appeared(); r.wait(1); r.session.end(.person); r.wait(1); check("held_not_after_the_session", r.keyboard.bar == .none)
        r = hold([hello]); r.keyboard.appeared(); r.wait(1); r.link.isDead = true; r.wait(12); check("held_app_stopped", r.keyboard.bar == .none)
        r = hold([hello]); r.host.fits = false; r.keyboard.appeared(); r.wait(1); check("held_not_in_secure_field", r.keyboard.bar == .none)
        r = hold([hello]); r.host.language = .english; r.keyboard.appeared(); r.wait(1); check("held_not_in_english", r.keyboard.bar == .none)
        r.host.language = .nepali; r.keyboard.modeChanged(); r.wait(1); check("held_back_in_nepali", r.keyboard.bar == .held)
        r = hold([hello]); r.keyboard.appeared(); r.wait(1); r.keyboard.tapped(); r.wait(1); r.say(home)
        check("held_replaced_by_a_new_dictation", r.editor.inserts.count == 1 && r.editor.text.hasSuffix(homeIn))
    }

    private func undo() {
        var r = Rig("abc "); r.listen(); r.say(hello); r.say(home); r.keyboard.done(); r.wait(1)
        r.keyboard.undo(); r.wait(3); check("undo_last_phrase", r.editor.text == "abc " + helloIn && r.keyboard.bar == .undo(asHeard: nil))
        r.keyboard.undo(); r.wait(3); check("undo_first_phrase", r.editor.text == "abc " && r.keyboard.bar == .none)
        let long = "आज बिहान म बजार गएँ। त्यहाँ धेरै मान्छे थिए। मैले तरकारी र फलफूल किनेर घर फर्किएँ।"
        r = Rig("abc "); r.listen(); r.say(long); r.keyboard.done(); r.wait(1); r.keyboard.undo(); r.wait(5)
        check("undo_long_phrase", r.editor.text == "abc ")
        r = Rig("abc "); r.editor.shown = 12; r.listen(); r.say(long); r.keyboard.done(); r.wait(1); r.keyboard.undo(); r.wait(5)
        check("undo_with_short_context", r.editor.text == "abc ")
        r = Rig(); r.listen(); r.say(hello); r.keyboard.done(); r.wait(1); r.keyboard.keyPressed(); check("key_hides_undo", r.keyboard.bar == .none)
        r = Rig(); r.listen(); r.say(hello); r.keyboard.done(); r.wait(1); r.editor.boxes[0].selection = 1..<1; r.keyboard.fieldChanged(); check("cursor_move_hides_undo", r.keyboard.bar == .none && r.editor.text == helloIn)
        r = Rig(); r.listen(); r.say(hello); r.keyboard.done(); r.wait(1); r.editor.set("changed"); r.keyboard.undo(); r.wait(1)
        check("changed_text_is_left", r.editor.text == "changed")
        for (name, from, to) in [("ordinary", "\u{A0}", " "), ("no_break", " ", "\u{A0}")] {
            r = Rig(); r.editor.insertText("abc" + to); r.editor.rewrites = { $0.replacingOccurrences(of: from, with: to) }; r.host.flags = 11
            r.listen(); r.say("म घर जान्छु।"); r.say("तिमी कहाँ छौ।")
            check("spaces_turned_\(name)", r.isListening && r.editor.inserts.count == 3 && r.editor.inserts[1].contains("\u{A0}।") && !r.editor.text.contains(from))
            r.keyboard.done(); r.wait(1); r.keyboard.undo(); r.wait(3); check("undo_spaces_turned_\(name)", r.editor.text.contains("जान्छु") && !r.editor.text.contains("तिमी"))
            r.keyboard.undo(); r.wait(3); check("undo_all_spaces_turned_\(name)", r.editor.text == "abc" + to && r.keyboard.bar == .none)
        }
        // Another box is tapped in the moment a phrase goes in: that phrase only.
        for (name, other) in [("before", FakeEditor.Box(text: "two", selection: 3..<3)), ("after", FakeEditor.Box(text: "two", selection: 0..<0))] {
            r = Rig("one"); r.editor.boxes.append(other); r.editor.isLate = true; r.listen()
            r.editor.onInsert = { [editor = r.editor] in editor.focus = 1 }
            r.say(hello); r.wait(4); r.say(home); r.wait(4)
            check("other_box_in_the_same_moment_\(name)", r.editor.inserts.count == 1 && !r.isListening)
        }
        // A busy web page answers late.
        r = Rig("abc "); r.editor.slow = 2; r.listen(); r.say(hello); r.wait(2); r.say(home); r.wait(2)
        check("late_answer_after_a_phrase", r.isListening && r.editor.inserts.count == 2)
        r.editor.old = ("abc ", r.editor.moves + 2); r.say(hello); r.wait(2)
        check("late_answer_before_a_phrase", r.isListening && r.editor.inserts.count == 3)
        r = Rig("abc "); r.editor.slow = 99; r.listen(); r.say(hello); r.wait(3); r.say(home); r.wait(3)
        check("no_answer_stops", !r.isListening && r.editor.inserts.count == 1)
        // The words as heard
        r = Rig(); r.listen(); let spoken = "म अफिस जान्छु"; r.say(spoken); r.keyboard.done(); r.wait(1)
        if case .undo(let words?) = r.keyboard.bar {
            check("english_word_in_english", r.editor.text.contains("office"))
            r.keyboard.useAsHeard(); r.wait(3); check("words_as_heard", r.editor.text == words && r.keyboard.bar == .undo(asHeard: nil))
            r.wait(70); check("restored_event", r.surroundings.events.last?["transcript_restored"] == "yes")
        } else { check("words_as_heard_offered", false) }
        // The app ignores deletes: nothing is written over the phrase.
        r = Rig("abc "); r.listen(); r.say(spoken); r.keyboard.done(); r.wait(1); r.editor.keepsText = true
        let there = r.editor.text; r.keyboard.useAsHeard(); r.wait(3)
        check("ignored_deletes_leave_the_text", r.editor.text == there && r.editor.inserts.count == 1 && r.keyboard.bar == .none)
        for before in ["abc\n", "\n"] {
            r = Rig(before); r.editor.dropsEmptyLine = true; r.listen(); r.say(spoken); r.keyboard.done(); r.wait(1); r.keyboard.useAsHeard(); r.wait(3)
            check("words_as_heard_after_a_dropped_line_break_\(before.count)", r.editor.text == before.dropLast() + r.editor.inserts.last! && r.editor.inserts.count == 2 && r.keyboard.bar == .undo(asHeard: nil))
        }
        r = Rig(); r.host.flags = 0; r.listen(); r.say(spoken); check("word_rules_off", r.editor.text == spoken + " ")
    }

    private func failures() {
        var r = Rig(); r.library.setLoadCode(-3); r.keyboard.tapped(); r.settle(); r.session.openedByAddress(); r.settle(); r.keyboard.disappeared(); r.keyboard.appeared(); r.wait(1)
        check("load_failure", r.session.state == .failed && !r.capture.isOn && r.shared.loadFailed && !r.keyboard.offersKey)
        r.wait(40); check("load_failure_closes_port", r.surroundings.port == nil)
        r.keyboard.disappeared(); r.shared.loadFailed = false; r.keyboard.appeared(); check("key_back_after_app_start", r.keyboard.offersKey)
        r = Rig(); r.library.setLoadCode(-3); r.startSession(); r.library.setLoadCode(0); r.startSession()
        check("load_works_again", r.session.state == .on && !r.model.hasFailed && !r.shared.loadFailed)
        r = Rig(); r.library.setLoadCode(-3); r.schedule.runsBackground = false; r.session.start(); check("activity_before_the_load", r.surroundings.activity)
        r.schedule.runsBackground = true; r.settle(); check("no_activity_after_a_failed_load", !r.surroundings.activity)
        r = Rig(); r.startSession(); r.surroundings.activity = false; r.session.becameActive(); check("activity_when_in_front", r.surroundings.activity)
        r = Rig(); r.schedule.runsBackground = false; r.session.start(); r.wait(21)
        check("load_takes_too_long", r.session.state == .failed && !r.capture.isOn)
        r = Rig(supported: false); r.session.start(); r.settle(); check("unsupported", r.session.state == .failed && r.library.loadCount == 0 && !r.capture.isOn)
        r = Rig(); r.capture.failure = .busy; r.session.start(); r.settle(); check("microphone_in_use", r.session.state == .failed && !r.surroundings.activity)
        r = Rig(); r.surroundings.opensPort = false; r.session.start(); r.settle(); check("no_port_no_session", r.session.state == .failed && !r.capture.isOn)
        r = Rig(); r.listen(); r.library.setStarts(false); r.say(hello); r.wait(1); check("no_library_session", r.session.state == .off && !r.capture.isOn)
        // The number is there only until something else runs on the main thread.
        r = Rig(); let last = LastError(); r.session.lastErrorCode = { last.code }; r.startSession(); r.library.setStarts(false); r.schedule.runsBackground = false
        _ = r.surroundings.port?(.init(op: .start, id: "a")); r.schedule.main { last.code = 0 }; r.schedule.runBackground()
        check("error_number_read_at_once", r.surroundings.events.last?["error_code"] == "-4")
        r = Rig(); r.listen(); r.capture.change(); check("format_change_restarts", r.capture.restarts == 1 && r.session.state == .on)
        r.capture.restartFails = true; r.capture.change(); check("format_change_fails", r.session.state == .off)
        check("no_reason_stored", !r.stored.contains("failure"))
    }

    private func session() {
        var r = Rig(); r.startSession(); check("default_length", r.session.minutes == 60)
        r.wait(3590); check("on_before_the_hour", r.session.state == .on); r.wait(20); check("off_after_the_hour", r.session.state == .off && !r.capture.isOn)
        r = Rig(); r.session.minutes = 5; r.startSession(); r.wait(200); r.keyboard.tapped(); r.wait(1); r.say(hello); r.keyboard.done(); r.wait(200)
        check("dictation_restarts_the_clock", r.session.state == .on); r.wait(120); check("five_minutes", r.session.state == .off)
        // Without a passcode nothing tells of a lock.
        r = Rig(); r.session.hasPasscode = { false }; r.startSession(); r.wait(290); r.keyboard.tapped(); r.wait(1); r.say(hello); r.keyboard.done(); r.wait(290)
        check("no_passcode_still_on", r.session.noPasscode && r.session.state == .on); r.wait(15); check("no_passcode_five_minutes", r.session.state == .off && !r.capture.isOn && r.session.minutes == 60)
        r = Rig(); r.startSession(); r.wait(1000); r.session.hasPasscode = { false }; check("passcode_there", r.session.state == .on); r.wait(65); check("passcode_removed", r.session.state == .off)
        r = Rig(); r.session.hasPasscode = { false }; r.startSession(); r.wait(100); r.session.hasPasscode = { true }; r.wait(900); check("passcode_added", r.session.state == .on && !r.session.noPasscode)
        r = Rig(); r.session.minutes = 15; r.startSession(); NotificationCenter.default.post(name: UIApplication.didEnterBackgroundNotification, object: nil)
        r.wait(890); check("on_in_the_background", r.session.state == .on); r.wait(20); check("fifteen_minutes_in_the_background", r.session.state == .off && !r.capture.isOn)
        r = Rig(); r.surroundings.system = AppSurroundings(); r.listen(); r.say(hello)
        check("works_without_a_live_activity", Activity<VoiceActivityAttributes>.activities.isEmpty && r.session.state == .on && r.editor.text == helloIn)
        r = Rig(); r.startSession(); r.capture.hear(1, seconds: 3); r.wait(1)
        check("sound_outside_a_dictation", r.library.sessions.isEmpty)
        r.keyboard.tapped(); r.wait(0.5); r.keyboard.done(); r.wait(1); let count = r.library.sessions.flatMap(\.heard).count
        r.capture.hear(1, seconds: 2); check("no_sound_after_done", r.library.sessions.flatMap(\.heard).count == count)
        for rate in [24000.0, 96000] {
            r = Rig(); r.capture.rate = rate; r.listen(); r.capture.hear(1, seconds: 1); r.settle()
            check("input_rate_\(Int(rate))", r.library.sessions.last.map { $0.rate == 16000 && (14000...16400).contains($0.samples) } == true)
        }
        r = Rig(); r.permission.access = .undecided; r.session.start(); check("asks_only_after_continue", r.permission.requests == 0)
        r.session.askPermission(); r.permission.answer(true); r.settle(); check("permission_given", r.session.state == .on)
        r = Rig(); r.permission.access = .undecided; r.session.start(); r.session.askPermission(); r.permission.answer(false); r.settle()
        check("permission_refused", r.session.state == .refused); r.permission.access = .allowed; r.session.becameActive(); r.settle(); check("allowed_in_settings", r.session.state == .on)
        r = Rig(); r.session.accessSeen = { false }; r.startSession(); check("access_step", r.session.state == .needsAccess && !r.capture.isOn)
        r.session.skipAccess(); r.settle(); check("access_step_continue", r.session.state == .on)
        r = Rig(); r.session.accessSeen = { false }; r.shared.stampHandOff(); r.session.openedByAddress(); r.settle(); check("no_access_step_from_the_keyboard", r.session.state == .on)
        check("one_load", r.library.loadCount == 1)
    }

    private func counting() {
        var r = Rig(); r.listen(); r.say(hello); r.say(home); r.say("ठीक छ"); r.keyboard.done(); r.wait(70)
        let event = r.surroundings.events.first ?? [:]
        check("one_event_for_three_phrases", r.surroundings.events.count == 1 && event["phrases"] == "2-5" && event["ended_by"] == "person" && event["outcome"] == "kept" && event["edited_share"] == "0")
        check("event_fields", event["rules_enabled"] == "both" && event["mode"] == "nepali_en" && event["platform"] == "ios" && event["first_use_load"] == "under 2 s")
        Self.events += r.surroundings.events
        r.keyboard.tapped(); r.wait(1); r.say(hello); r.keyboard.done(); r.wait(70)
        check("second_dictation_event", r.surroundings.events.count == 2 && r.surroundings.events[1]["first_use_load"] == "not a first use")
        r = Rig(); r.listen(); r.say(hello); r.keyboard.done(); r.wait(1); r.keyboard.undo(); r.wait(70); check("undone_event", r.surroundings.events.first?["outcome"] == "undone")
        r = Rig(); r.listen(); r.say(hello); r.keyboard.done(); r.wait(1); r.keyboard.disappeared(); r.wait(5); check("cannot_tell_event", r.surroundings.events.first?["outcome"] == "unknown")
        r = Rig(); r.listen(); r.capture.hear(0, seconds: 8.1); r.wait(2); check("nothing_inserted_event", r.surroundings.events.first.map { $0["outcome"] == "none" && $0["phrases"] == "0" && $0["ended_by"] == "silence" } == true)
        Self.events += r.surroundings.events
        r = Rig(); r.surroundings.countsUse = false; r.listen(); r.say(hello); r.keyboard.done(); r.wait(80); check("analytics_off", r.surroundings.events.isEmpty && r.link.count(.report) == 0)
        r = Rig(); r.surroundings.countsUse = false; r.listen(); r.say(hello); r.keyboard.done(); r.wait(1); r.surroundings.countsUse = true; r.wait(80); check("analytics_off_then_on", r.surroundings.events.isEmpty)
        r = Rig(); r.listen(); r.say(hello); r.link.isDead = true; r.wait(120); check("report_never_comes", r.surroundings.events.count == 1 && r.surroundings.events[0]["outcome"] == "unknown")
        Self.events += r.surroundings.events
        check("nothing_said_is_stored", !r.stored.contains(hello))
        r = Rig(); r.host.language = .allNepali; r.host.flags = 7; r.listen(); r.say(home); r.keyboard.done(); r.wait(70)
        check("all_nepali_event", r.surroundings.events.map { $0["mode"] } == ["all_nepali"]); Self.events += r.surroundings.events
        // Part of the first phrase is deleted in the app while the second is spoken.
        for spoken in [true, false] {
            r = Rig(); r.listen(); r.say(home); r.capture.hear(1); r.editor.set("म घर "); r.keyboard.fieldChanged()
            if spoken { r.library.script(text: hello); r.capture.hear(2); r.wait(4); r.keyboard.dismissHeld() } else { r.keyboard.done() }
            r.wait(75)
            let event = r.surroundings.events.first ?? [:]
            check("changed_while_dictating_\(spoken)", r.surroundings.events.count == 1 && event["outcome"] == "edited" && event["edited_share"] == "31-60%" && r.editor.text == "म घर ")
            Self.events += r.surroundings.events
        }
        // Only the cursor moves into the phrase.
        r = Rig(); r.listen(); r.say(home); r.editor.boxes[0].selection = 4..<4; r.keyboard.fieldChanged(); r.keyboard.done(); r.wait(75)
        check("cursor_move_is_no_edit", r.surroundings.events.map { $0["outcome"] } == ["unknown"] && r.editor.text.hasPrefix(home))
        check("events_of_every_kind", Set(Self.events.compactMap { $0["ended_by"] }).isSuperset(of: ["person", "silence", "error", "interrupted", "time_cap"]) && Set(Self.events.compactMap { $0["mode"] }).count == 2)
        // In the background after midnight UTC: not a new day of using the app.
        var time = ISO8601DateFormatter().date(from: "2026-11-02T23:59:50Z")!, sent: [String] = []
        let usual = AppAnalytics.shared
        AppAnalytics.shared = AppAnalytics(defaults: r.appOwn, now: { time }, keyboardDays: KeyboardDays(defaults: r.appOwn, now: { time }), send: { name, _, _ in sent.append(name) })
        AppAnalytics.shared.becameActive(); time += 20; AppSurroundings().count(Self.events[0])
        check("event_after_midnight_is_no_open", sent == ["neptype_ios_app_opened", "voice_dictation"])
        AppAnalytics.shared.capture(.helpOpened); check("other_event_after_midnight_is_an_open", sent.suffix(2) == ["neptype_ios_app_opened", "neptype_ios_help_opened"])
        AppAnalytics.shared = usual
        for event in Self.events { check("filter_keeps_all_fields", event.allSatisfy { field, value in AppAnalytics.sanitized(event: "voice_dictation", properties: event)?[field] as? String == value }) }
        var wrong = Self.events[0]; wrong["outcome"] = hello; wrong["words"] = "17"; wrong["model_id"] = "x"; wrong["extra"] = "1"
        let safe = AppAnalytics.sanitized(event: "voice_dictation", properties: wrong) ?? [:]
        check("filter_drops_unknown_values", ["outcome", "words", "model_id", "extra"].allSatisfy { safe[$0] == nil } && safe["mode"] != nil)
        let judge = { (all: String, left: String, deletes: Int, before: String?) in let (a, b) = VoiceKeyboard.judge(all, left: left, deletes: deletes, before: before); return "\(a.rawValue) \(b.rawValue)" }
        check("judge", judge("abcdefghij", "abcdefghij", 0, "x abcdefghij more") == "kept 0" && judge("abcdefghij", "abcdefghij", 2, "abcdefgh") == "edited 11-30%"
              && judge("abcdefghij", "abcdefghij", 12, "x") == "deleted over 60%" && judge("abc", "", 0, "") == "undone over 60%" && judge("abc", "abc", 0, nil) == "unknown unknown"
              && judge("abcdefgh\u{A0}। ", "abcdefgh\u{A0}। ", 0, "abcdefgh । more") == "kept 0")
    }
    static var events: [[String: String]] = []

    private func practice() {
        func make(_ r: Rig) -> VoicePractice { let p = VoicePractice(model: r.model, capture: r.capture, permission: r.permission, session: r.session); p.open(); return p }
        var r = Rig(), p = make(r)
        check("practice_asks_nothing", p.state == .start && r.library.loadCount == 0 && r.permission.requests == 0)
        r.schedule.runsBackground = false; p.tap(); check("practice_getting_ready", p.state == .gettingReady && !r.capture.isOn)
        r.schedule.runBackground(); check("practice_microphone_after_load", r.capture.isOn && p.state == .gettingReady)
        r.schedule.runsBackground = true; r.capture.hear(1); r.settle(); check("practice_listens_after_sound", p.state == .listening)
        r.library.script(text: "म आज अफिस जान्छु"); r.capture.hear(2); r.settle()
        check("practice_text", { if case .success(let text) = p.state { return text.contains("office") }; return false }() && !r.capture.isOn)
        check("practice_starts_nothing_else", r.session.state == .off && r.surroundings.port == nil && r.surroundings.activities == 0 && r.surroundings.events.isEmpty)
        NotificationCenter.default.post(name: UIApplication.didEnterBackgroundNotification, object: nil)
        check("practice_result_stays", { if case .success = p.state { return true }; return false }())
        p.tryAgain(); p.tap(); r.settle(); r.capture.hear(1); r.settle(); r.library.script(text: "अर्को कुरा"); p.tap(); r.settle()
        check("practice_other_words", p.state == .success("अर्को कुरा "))
        p.leave(); r.settle(); check("practice_unloads", r.unloadCount >= 1 && p.state == .start); check("practice_stores_nothing", !r.stored.contains("अर्को"))

        func listening() -> (Rig, VoicePractice) { let r = Rig(), p = make(r); p.tap(); r.settle(); r.capture.hear(1); r.settle(); return (r, p) }
        (r, p) = listening(); p.leave(); r.settle(); check("practice_next_while_listening", !r.capture.isOn && r.library.sessions[0].cancelled && r.library.sessions[0].destroyed && r.unloadCount == 1)
        (r, p) = listening(); NotificationCenter.default.post(name: UIApplication.didEnterBackgroundNotification, object: nil); r.settle(); check("practice_home_screen", p.state == .start && !r.capture.isOn && r.unloadCount == 1)
        for (name, note) in [("call", Notification(name: AVAudioSession.interruptionNotification, userInfo: [AVAudioSessionInterruptionTypeKey: AVAudioSession.InterruptionType.began.rawValue])),
                             ("new_device", Notification(name: AVAudioSession.routeChangeNotification, userInfo: [AVAudioSessionRouteChangeReasonKey: AVAudioSession.RouteChangeReason.newDeviceAvailable.rawValue])),
                             ("lost_device", Notification(name: AVAudioSession.routeChangeNotification, userInfo: [AVAudioSessionRouteChangeReasonKey: AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue])),
                             ("lock", Notification(name: UIApplication.protectedDataWillBecomeUnavailableNotification))] {
            (r, p) = listening(); NotificationCenter.default.post(note); r.settle()
            check("practice_\(name)", p.state == .start && !r.capture.isOn && r.library.sessions[0].cancelled && r.library.sessions[0].destroyed)
        }
        r = Rig(); p = make(r); p.tap(); r.settle(); r.capture.hear(0, seconds: 8.2); r.settle(); check("practice_quiet", p.state == .quiet && !r.capture.isOn)
        (r, p) = listening(); r.capture.hear(2); r.settle(); check("practice_no_speech", p.state == .quiet)
        (r, p) = listening(); r.library.script(text: hello, status: "limit"); r.capture.hear(3); r.settle(); check("practice_limit", p.state == .success(helloIn))
        (r, p) = listening(); r.library.script(text: "", status: "error", code: -4); r.capture.hear(2); r.settle(); check("practice_error", p.state == .failed(.unknown))
        p.tap(); r.settle(); r.capture.hear(1); r.settle(); check("practice_again_without_load", p.state == .listening && r.library.loadCount == 1)
        r = Rig(); r.capture.failure = .busy; p = make(r); p.tap(); r.settle(); check("practice_microphone_in_use", p.state == .failed(.busy))
        r.capture.failure = .noSound; p.tap(); r.settle(); check("practice_no_sound_system", p.state == .failed(.noSound))
        r = Rig(); p = make(r); p.tap(); r.settle(); r.wait(21); check("practice_no_first_sound", p.state == .failed(.noSound) && !r.capture.isOn)
        (r, p) = listening(); NotificationCenter.default.post(name: UIApplication.didReceiveMemoryWarningNotification, object: nil); r.settle(); check("practice_low_memory", p.state == .failed(.lowMemory) && r.unloadCount == 1)
        r = Rig(); r.library.setLoadCode(-2); p = make(r); p.tap(); r.settle(); check("practice_load_failure", p.state == .unavailable && !r.capture.isOn)
        r = Rig(); r.schedule.runsBackground = false; p = make(r); p.tap(); r.wait(21); check("practice_slow_load", p.state == .unavailable)
        r = Rig(); r.permission.access = .undecided; p = make(r); p.tap(); check("practice_asks_on_tap", r.permission.requests == 1); r.permission.answer(false); check("practice_refused", p.state == .microphoneOff)
        r.permission.access = .allowed; NotificationCenter.default.post(name: UIApplication.didBecomeActiveNotification, object: nil); check("practice_allowed_in_settings", p.state == .start)
        (r, p) = listening(); r.schedule.runsBackground = false; r.library.script(text: hello); r.capture.hear(2); r.settle(); check("practice_writing", p.state == .writing)
        r.wait(21); check("practice_text_too_late", p.state == .failed(.unknown) && r.model.isStuck); p.tap(); check("practice_busy_library", p.state == .failed(.unknown))
        p.leave(); check("practice_model_stays_during_call", r.unloadCount == 0); r.schedule.runsBackground = true; r.settle(); check("practice_unload_after_call", r.unloadCount == 1 && !r.model.isStuck && r.library.misuse.isEmpty)
        // With a session
        r = Rig(); r.startSession(); p = make(r); p.tap(); r.settle(); r.capture.hear(1); r.settle()
        check("practice_in_a_session", p.state == .listening && r.library.loadCount == 1); check("dictation_while_practising", r.surroundings.port?(.init(op: .start, id: "x")).failure == .busy)
        p.leave(); r.settle(); check("session_keeps_the_model", r.session.state == .on && r.unloadCount == 0)
        r = Rig(); r.listen(); p = make(r); p.tap(); check("practice_during_dictation", p.state == .failed(.unknown) && r.session.isDictating)
    }

    private func model() {
        let r = Rig(), p = VoicePractice(model: r.model, capture: FakeCapture(), permission: r.permission, session: r.session); p.open()
        r.schedule.runsBackground = false; r.session.start(); r.settle(); p.tap(); r.settle(); r.schedule.runsBackground = true; r.settle()
        check("two_wait_for_one_load", r.session.state == .on && r.library.loadCount == 1 && p.state == .gettingReady)
        p.leave(); r.settle(); check("one_leaves", r.unloadCount == 0); r.session.end(.person); r.wait(40); check("both_left", r.unloadCount == 1)
    }

    private func small() {
        check("agree", VoiceKeyboard.agree("abc def", "def", end: true) && !VoiceKeyboard.agree("abc", "xbc", end: true) && VoiceKeyboard.agree(nil, "", end: true) && !VoiceKeyboard.agree("a", "", end: true))
        check("built_in_microphone", Microphone.preferred([.bluetoothHFP, .builtInMic]) == 1 && Microphone.preferred([.bluetoothHFP]) == nil)
        let r = Rig(); r.listen(); r.say(hello); r.keyboard.done(); r.wait(1); r.keyboard.keyPressed(); r.host.language = .english; r.keyboard.modeChanged()
        check("hint_after_a_dictation", r.keyboard.bar == .hint(VoiceKeyboard.Text.hintBelow)); r.keyboard.dismissHint(); r.restartKeyboard(); check("hint_once", r.keyboard.bar == .none)
        let n = Rig(); n.host.language = .english; n.keyboard.modeChanged(); check("no_hint_without_dictation", n.keyboard.bar == .none)
        func english(_ prepare: (Rig) -> Void = { _ in }) -> Rig {
            let r = Rig(); r.listen(); r.say(hello); r.keyboard.done(); r.wait(1); r.keyboard.keyPressed(); prepare(r); r.host.language = .english; r.keyboard.modeChanged(); return r
        }
        var h = english(); h.keyboard.keyPressed(); check("key_hides_hint", h.keyboard.bar == .none)
        h = english(); h.keyboard.disappeared(); check("hiding_hides_hint", h.keyboard.bar == .none); h.keyboard.appeared(); h.settle(); check("hint_not_again", h.keyboard.bar == .none)
        h = english { $0.keyboard.systemMicrophoneBelow = false }; check("hint_other_phones", h.keyboard.bar == .hint("For English dictation, use the microphone on Apple's keyboard"))
        h = english { $0.host.fits = false }; check("no_hint_without_the_key", h.keyboard.bar == .none); h.host.fits = true; h.keyboard.fieldChanged(); check("hint_later", h.keyboard.bar == .hint(VoiceKeyboard.Text.hintBelow))

        // A build or a phone without voice typing
        let without = Rig(installed: false); without.startSession(); without.keyboard.tapped(); without.wait(1)
        check("not_installed", !without.keyboard.isAvailable && !without.keyboard.offersKey && !without.isListening && without.keyboard.panel == .none)
        let files = FileManager.default, app = files.temporaryDirectory.appendingPathComponent("Fake.app"), inside = app.appendingPathComponent("PlugIns/Fake.appex"), file = app.appendingPathComponent(VoiceShared.modelName)
        try? files.createDirectory(at: inside, withIntermediateDirectories: true)
        let bundles = [app, inside].compactMap { Bundle(url: $0) }
        check("model_missing", bundles.count == 2 && !bundles.contains { VoiceShared.modelPresent($0) })
        files.createFile(atPath: inside.appendingPathComponent(VoiceShared.modelName).path, contents: Data()); check("model_in_the_keyboard_does_not_count", !VoiceShared.modelPresent(bundles[1]))
        files.createFile(atPath: file.path, contents: Data()); check("model_present", bundles.allSatisfy { VoiceShared.modelPresent($0) })
        try? files.removeItem(at: app)

        // The app's own link, model and settings. The microphone was never asked for here, so nothing opens it.
        AppVoice.shared.loadFailed = true; AppVoice.appStarted(); check("app_start_clears_the_failure", !AppVoice.shared.loadFailed)
        check("other_addresses", !AppVoice.opened(URL(string: "neptype://other")!) && !AppVoice.opened(URL(string: "other://voice")!))
        let address = URL(string: "neptype://voice/start?minutes=5&text=abc&start=1#on")!
        check("rest_of_the_address_starts_nothing", AppVoice.opened(address) && AppVoice.session.state == .off)
        AppVoice.shared.stampHandOff()
        check("rest_of_the_address_is_ignored", AppVoice.opened(address) && AppVoice.session.fromKeyboard && AppVoice.session.state == .needsPermission && AppVoice.session.minutes == 60)
        AppVoice.shared.isOn = false; AppVoice.session.switchChanged(); AppVoice.shared.isOn = true
        // The real message port, inside one program
        let server = VoiceServer(name: "voicehost.port") { VoiceLink.Reply(accepted: $0.op == .start, id: $0.id) }, port = VoiceAppPort(name: "voicehost.port")
        var answers: [VoiceLink.Reply?] = []
        func ask() { let count = answers.count; port.send(.init(op: .start, id: "a")) { answers.append($0) }; let end = Date() + 3; while answers.count == count, Date() < end { RunLoop.main.run(until: Date() + 0.02) } }
        ask(); check("no_port", answers.last == .some(nil)); server.open(); ask(); check("real_port", answers.last??.accepted == true && answers.last??.id == "a")
        server.close(); ask(); check("closed_port", answers.last == .some(nil)); server.open(); ask(); check("port_opened_again", answers.last??.id == "a"); server.close()
    }
}
