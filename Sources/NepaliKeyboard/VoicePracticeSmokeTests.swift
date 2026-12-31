import AppKit
#if NEPTYPE_VOICE
import VoiceDictation

/// Stands in for the input method: it answers in the test's words and writes into the box.
@MainActor private final class FakePracticeLink: VoicePracticeLink {
    var received: ((String?) -> Void)?
    var sent: [String] = [], keyboardIsSelected = false, switches = true, restored = 0
    func send(_ value: String) { sent.append(value) }
    func selectKeyboard() { keyboardIsSelected = switches }
    func restoreKeyboard() { restored += 1; keyboardIsSelected = false }
    func answer(_ words: VoicePracticeWord...) {
        let number = sent.last.map { String($0.split(separator: " ")[1]) } ?? "1"
        words.forEach { received?("\($0.rawValue) \(number)") }
    }
    var words: [String] { sent.map { String($0.split(separator: " ")[0]) } }
}
#endif

@MainActor extension AppDelegate {
    /// The practice screen, its place in setup, and the settings entry. Without voice typing: that
    /// none of it is there.
    func voiceSmokeChecks(destination: String, check: (String, Bool) -> Void, capture: (NSView, String) -> Void) {
        #if NEPTYPE_VOICE
        let suite = "local.neptype.voice-practice-test.\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: suite) else { check("voice_test_suite", false); return }
        let padText = input.string, padOutput = output.string, board = NSPasteboard.general.changeCount
        let link = FakePracticeLink()
        var ready = true
        (makePracticeLink, keyboardIsReady) = ({ link }, { ready })
        (voiceSwitch, voiceOffer) = (VoiceSwitch(defaults), VoicePracticeOffer(defaults))
        defer {
            (voiceSwitch, voiceOffer) = (nil, nil)
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Preferences/\(suite).plist"))
        }
        check("voice_not_with_missing_files", !voiceCanRun(in: URL(fileURLWithPath: destination)))
        func notOfferedChecks() {
            let could = voiceCanRun
            voiceCanRun = false
            defer { voiceCanRun = could }
            modeInfoPopover?.performClose(nil); modeInfoPopover = nil
            settingsAction(nil)
            check("not_offered_no_voice_in_settings", settingsHaveNoVoice)
            defaults.removeObject(forKey: VoicePracticeOffer.seenKey); defaults.set(true, forKey: VoicePracticeOffer.pendingKey)
            finishSetup(.ready, asked: false); openWaitingPractice()
            check("not_offered_no_practice", voicePractice == nil)
            check("not_offered_about_text", !Self.aboutText(version: "1", voice: voiceCanRun).lowercased().contains("voice"))
            modeInfoPopover?.performClose(nil)
        }
        #if !arch(arm64)
        // The build turns voice typing off on Intel Macs.
        if !voiceCanRun { notOfferedChecks(); return }
        #endif
        check("voice_can_run_here", voiceCanRun)

        // When it opens.
        openWaitingPractice()
        check("practice_not_after_an_update", voicePractice == nil)
        finishSetup(.notAdded, asked: true)
        check("practice_not_without_the_keyboard", voicePractice == nil)
        voiceSwitch?.isOn = false
        finishSetup(.ready, asked: false)
        check("practice_not_when_switched_off", voicePractice == nil)
        voiceSwitch?.isOn = true
        finishSetup(.later, asked: false)
        ready = false; openWaitingPractice()
        check("practice_waits_for_the_keyboard", voicePractice == nil)
        ready = true; openWaitingPractice()
        check("practice_opens_later", voicePractice != nil)
        voicePractice?.window.close()
        finishSetup(.ready, asked: false); openWaitingPractice()
        check("practice_opens_once", voicePractice == nil)
        check("practice_left_without_a_click_sends_nothing", link.sent.isEmpty && link.restored == 0)
        practiceVoiceTyping(nil)
        guard let practice = voicePractice else { check("practice_from_settings", false); return }
        check("practice_from_settings", true)

        // One try after another, by the keys a person presses.
        func press(_ text: String, _ code: UInt16 = 0, _ flags: NSEvent.ModifierFlags = []) {
            guard let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: practice.window.windowNumber, context: nil,
                                               characters: text, charactersIgnoringModifiers: flags == .option ? "v" : text, isARepeat: false, keyCode: code) else { return }
            practice.window.sendEvent(event)
        }
        func optionV() { press("√", 9, .option) }
        func write(_ text: String) { practice.box.insertText(text, replacementRange: NSRange(location: NSNotFound, length: 0)) }
        func texts(_ view: NSView) -> [String] {
            view.subviews.filter { !$0.isHidden }.flatMap { ($0 as? NSTextField).map { [$0.stringValue] } ?? ($0 as? NSButton).map { [$0.title] } ?? texts($0) }
        }
        var shown: Set<String> = []
        func screen(_ name: String, _ state: VoicePracticeScreen.State, _ keys: [String], button: String?) {
            practice.window.contentView!.layoutSubtreeIfNeeded()
            let now = Set(texts(practice.window.contentView!).filter { !$0.isEmpty })
            shown.formUnion(now)
            let view = practice.window.contentView!, parts = view.subviews.filter { !$0.isHidden && $0 !== practice.microphone }
            // Everything is inside the window, and no two boxes, texts or buttons cover each other.
            // Labels have 2 empty points on each side.
            let frames = view.subviews.filter { !$0.isHidden && ($0 is NSTextField || $0 is NSButton) }.map { $0.frame.insetBy(dx: $0 is NSTextField ? 2 : $0 === practice.microphone ? VoicePracticeMicrophone.margin : 0, dy: $0 === practice.microphone ? VoicePracticeMicrophone.margin : 0) }
            let apart = frames.indices.allSatisfy { a in frames.indices.allSatisfy { a >= $0 || !frames[a].intersects(frames[$0]) } }
            let inside = apart && parts.allSatisfy { view.bounds.contains($0.frame) }
            check("practice_\(name)_state", practice.screen.state == state)
            check("practice_\(name)_texts", now == Set(keys.map { VoicePracticeText[$0] }))
            check("practice_\(name)_fits", inside)
            check("practice_\(name)_button", practice.microphone.isHidden == (button == nil) && button.map { practice.microphone.accessibilityLabel() == VoicePracticeText[$0] } ?? true)
            capture(view, "practice-\(name).png")
        }
        let top = ["title", "instruction", "say_this", "sentence"], foot = ["privacy", "not_now"], empty = top + ["text_box"] + foot
        screen("start", .start, empty + ["start"], button: "start_label")
        // Voice practice follows the app appearance and repaints in place.
        let savedMotion = AppearanceMotion.overrideForTesting
        AppearanceMotion.overrideForTesting = true
        let voiceDark = appearance.resolvedDark
        appearance.set(.light, in: window, animated: false)
        practice.window.contentView!.layoutSubtreeIfNeeded()
        check("practice_light_appearance", practice.window.appearance?.name == .aqua && practice.screen.state == .start)
        capture(practice.window.contentView!, "practice-start-light.png")
        appearance.set(.dark, in: window, animated: false)
        practice.window.contentView!.layoutSubtreeIfNeeded()
        check("practice_dark_appearance", practice.window.appearance?.name == .darkAqua && practice.screen.state == .start)
        capture(practice.window.contentView!, "practice-start-dark.png")
        appearance.set(voiceDark ? .dark : .light, in: window, animated: false)
        // A theme switch while practice is open fades both the pad and the practice window.
        AppearanceMotion.overrideForTesting = false
        appearance.set(.dark, in: window, animated: false)
        changeAppearance(.light, from: appearanceControl)
        let practiceFading = practice.window.contentView?.subviews.contains { $0 is AppearanceFadeOverlay } == true
        let padFading = window.contentView?.subviews.contains { $0 is AppearanceFadeOverlay } == true
        check("practice_theme_change_fades", practiceFading && padFading)
        let fadeDeadline = Date().addingTimeInterval(2.6)
        while practice.window.contentView?.subviews.contains(where: { $0 is AppearanceFadeOverlay }) == true && Date() < fadeDeadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.03))
        }
        check("practice_theme_fade_cleans", !(practice.window.contentView?.subviews.contains { $0 is AppearanceFadeOverlay } ?? true)
              && !(window.contentView?.subviews.contains { $0 is AppearanceFadeOverlay } ?? true))
        appearance.set(voiceDark ? .dark : .light, in: window, animated: false)
        AppearanceMotion.overrideForTesting = savedMotion
        press("m"); press("a"); write("क"); practice.box.paste(nil); practice.box.setMarkedText("क", selectedRange: NSRange(location: 1, length: 0), replacementRange: NSRange(location: NSNotFound, length: 0))
        check("practice_box_takes_no_typing", practice.box.string.isEmpty && link.sent.isEmpty)
        press("\t", 48)
        let leaveFocused = (practice.window.firstResponder as? NSButton)?.title == VoicePracticeText["not_now"]
        press("\t", 48)
        check("practice_tab_reaches_every_button", leaveFocused && practice.window.firstResponder === practice.microphone)
        practice.window.showsFocus = false
        press(" ", 49)
        check("practice_space_works_the_button", link.words.last == "start" && practice.screen.state == .preparing)
        check("practice_selects_the_keyboard", link.keyboardIsSelected)
        check("practice_mark_in_the_box", VoicePracticeMark(practice.box.string) != nil && practice.window.firstResponder === practice.box)
        check("practice_mark_is_unseen", practice.box.isMarked && practice.box.accessibilityValue() == "" && !practice.box.isAccessibilityElement()
              && practice.box.textStorage?.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor == .clear)
        check("practice_mark_in_no_message", !link.sent.contains { $0.contains(VoicePracticeMark(practice.box.string)?.secret ?? "neptype") })
        write("क")
        check("practice_box_waits_for_the_answer", VoicePracticeMark(practice.box.string) != nil)
        link.answer(.starting)
        check("practice_mark_gone_at_the_answer", practice.box.string.isEmpty)
        screen("getting-ready", .preparing, empty + ["getting_ready"], button: "getting_ready")
        link.answer(.listening)
        screen("listening", .listening(speech: false), empty + ["listening"], button: "stop_label")
        link.answer(.hearing)
        capture(practice.window.contentView!, "practice-hearing.png")
        press("m")
        check("practice_key_stops_and_types_nothing", link.words.last == "stop" && practice.box.string.isEmpty)
        link.answer(.writing)
        screen("writing", .writing, empty + ["writing"], button: "writing")
        let sentence = VoicePracticeText["sentence"]
        write(sentence); write("दुई"); link.answer(.text)
        let success = ["success_title", "success_text", "try_again", "use_title", "use_text"]
        screen("success", .success(sentence), success + ["done"], button: nil)
        check("practice_one_insert", practice.box.string == sentence && !practice.box.isEditable && !practice.box.isSelectable)
        check("practice_text_goes_nowhere_else", input.string == padText && output.string == padOutput && NSPasteboard.general.changeCount == board
              && !"\(defaults.dictionaryRepresentation())\(UserDefaults.standard.dictionaryRepresentation())".contains(sentence))
        check("practice_announces_the_result", practice.announced.last == "It works. " + sentence && practice.announced.contains(VoicePracticeText["listening"]))

        // The same with three lines, also in the narrowest window.
        let long = "म आज office जान्छु, अनि भोलि बिहान meeting छ। त्यसपछि घर फर्केर साथीलाई फोन गर्छु र बेलुका सँगै खाना खान्छौँ।"
        optionV()
        check("practice_box_emptied_for_another_try", !practice.box.string.contains(sentence))
        link.answer(.starting, .listening); write(long); link.answer(.text)
        practice.window.setContentSize(NSSize(width: 420, height: 436))
        screen("success-narrow", .success(long), success + ["done"], button: nil)
        check("practice_three_lines_without_scrolling", practice.box.enclosingScrollView!.frame.height >= practice.box.frame.height)
        practice.window.setContentSize(NSSize(width: 480, height: 436))

        func fails(_ name: String, _ word: VoicePracticeWord, _ state: VoicePracticeScreen.State, _ keys: [String]) {
            if case .microphoneOff = practice.screen.state { link.answer(.ready) }
            optionV(); link.answer(word)
            screen(name, state, top + ["quiet_again"] + foot + keys, button: "start_label")
        }
        fails("nothing-heard", .nothing, .quiet, ["quiet_title", "quiet_tip_computer"])
        for cause in VoicePracticeScreen.Cause.allCases where cause != .keyboard && cause != .unknown {
            fails(cause.rawValue.replacingOccurrences(of: "_", with: "-"), VoicePracticeWord(rawValue: cause.rawValue)!, .failed(cause), [cause.rawValue + "_title", cause.rawValue + "_tip"])
        }
        fails("failed", .failed, .failed(.unknown), ["failed_title"])
        optionV(); link.answer(.asking); practice.windowDidResignKey(Notification(name: NSWindow.didResignKeyNotification))
        check("practice_prompt_keeps_the_try", practice.screen.state == .preparing)
        link.answer(.denied)
        screen("microphone-off", .microphoneOff, top + foot + ["mic_off_title", "mic_off_text", "open_settings"], button: nil)
        practice.windowDidBecomeKey(Notification(name: NSWindow.didBecomeKeyNotification))
        link.answer(.ready)
        check("practice_allowed_later", link.words.last == "check" && practice.screen.state == .start)
        optionV(); link.answer(.unavailable)
        screen("unavailable", .unavailable, ["title", "say_this", "sentence", "unavailable_title", "unavailable_text"] + foot, button: nil)
        optionV()
        check("practice_no_try_when_unavailable", practice.screen.state == .unavailable)
        practice.window.close()
        check("practice_gives_the_keyboard_back", link.restored == 1 && voicePractice == nil && practice.box.string.isEmpty)

        // In setup, left while listening, and a keyboard that macOS does not select.
        voiceOffer = VoicePracticeOffer(defaults); defaults.removeObject(forKey: VoicePracticeOffer.seenKey)
        finishSetup(.ready, asked: false)
        if let setup = voicePractice {
            setup.screen.click(); link.answer(.starting, .listening)
            setup.box.insertText(sentence, replacementRange: NSRange(location: NSNotFound, length: 0)); link.answer(.text)
            setup.window.contentView!.layoutSubtreeIfNeeded()
            check("practice_next_in_setup", texts(setup.window.contentView!).contains(VoicePracticeText["next"]))
            shown.formUnion(texts(setup.window.contentView!))
            capture(setup.window.contentView!, "practice-success-setup.png")
            setup.screen.click(); link.answer(.starting, .listening)
            setup.window.close()
            check("practice_closing_ends_the_try", link.words.last == "end")
        } else { check("practice_next_in_setup", false) }
        link.switches = false
        openPractice(inSetup: false)
        if let other = voicePractice {
            other.screen.click()
            let end = Date().addingTimeInterval(5)
            while other.screen.state == .preparing, Date() < end { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }
            other.window.contentView!.layoutSubtreeIfNeeded()
            shown.formUnion(texts(other.window.contentView!))
            check("practice_keyboard_not_selected", other.screen.state == .failed(.keyboard))
            capture(other.window.contentView!, "practice-keyboard.png")
            other.window.close()
        }

        // Typing Settings.
        window.makeKeyAndOrderFront(nil)
        modeInfoPopover?.performClose(nil); modeInfoPopover = nil
        settingsAction(nil)
        if let entry = voiceEntry, let content = modeInfoPopover?.contentViewController?.view {
            content.layoutSubtreeIfNeeded()
            check("voice_settings_on", entry.toggle.state == .on && !entry.practice.isHidden && !entry.how.isHidden)
            shown.formUnion(texts(entry)); shown.formUnion([entry.how.stringValue])
            capture(content, "settings-voice-on.png")
            let voiceMotion = AppearanceMotion.overrideForTesting
            AppearanceMotion.overrideForTesting = true
            appearance.set(.light, in: window, animated: false)
            content.layoutSubtreeIfNeeded()
            capture(content, "settings-voice-on-light.png")
            appearance.set(.dark, in: window, animated: false)
            content.layoutSubtreeIfNeeded()
            capture(content, "settings-voice-on-dark.png")
            AppearanceMotion.overrideForTesting = voiceMotion
            let high = modeInfoPopover!.contentSize.height
            entry.toggle.performClick(nil)
            content.layoutSubtreeIfNeeded()
            check("voice_settings_off", !VoiceSwitch(defaults).isOn && entry.practice.isHidden && entry.how.isHidden && modeInfoPopover!.contentSize.height < high)
            capture(content, "settings-voice-off.png")
            entry.toggle.performClick(nil)
            check("voice_settings_on_again", VoiceSwitch(defaults).isOn && !entry.practice.isHidden)
        } else { check("voice_settings_on", false) }

        // For shared/voice/check.py: the texts that were really on screen. The menu has the two
        // choices, and the buttons' spoken names are checked above.
        let spoken: Set = ["start_label", "stop_label", "beta"], menu: Set = ["settings_loanwords", "settings_digits"]
        let missing = VoicePracticeText.all.filter { !menu.contains($0.key) && !spoken.contains($0.key) && !shown.contains($0.value) }.map(\.key).sorted()
        if !missing.isEmpty { print("Texts not shown:", missing) }
        check("voice_every_text_shown", missing.isEmpty)
        let payload: [String: Any] = ["values": VoicePracticeText.values, "texts": VoicePracticeText.all.filter { !missing.contains($0.key) }]
        do { try JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted, .sortedKeys]).write(to: URL(fileURLWithPath: destination).appendingPathComponent("voice-texts.json")) }
        catch { check("voice_texts_written", false) }
        let about = Self.aboutText(version: "1", voice: true)
        check("about_text", about.contains("voice typing (Beta)") && about.contains("check for and download updates") && about.contains("Keyboard setup adds NepType") && !about.contains("No network requests"))
        notOfferedChecks()
        #else
        settingsAction(nil)
        check("no_voice_in_settings", settingsHaveNoVoice)
        let about = Self.aboutText(version: "1", voice: false)
        check("about_text", !about.lowercased().contains("voice") && about.contains("check for and download updates") && !about.contains("No network requests"))
        #endif
        modeInfoPopover?.performClose(nil)
    }

    private var settingsHaveNoVoice: Bool {
        func words(_ view: NSView) -> [String] { ((view as? NSTextField).map { [$0.stringValue] } ?? (view as? NSButton).map { [$0.title] } ?? []) + view.subviews.flatMap(words) }
        return modeInfoPopover?.contentViewController.map { !words($0.view).contains { $0.lowercased().contains("voice") } } == true
    }
}
