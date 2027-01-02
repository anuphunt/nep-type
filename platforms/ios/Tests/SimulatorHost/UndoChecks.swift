import UIKit

/// Undo and redo of typing (#389) in a real text view: what the taps on Undo and Redo leave there.
/// How steps are made is in shared/fixtures/phone-undo-redo.json.
@MainActor struct UndoChecks {
    let keyboard: KeyboardViewController, text: UITextView
    let find: (String) -> UIButton?, press: (String) -> Void, glide: (String) -> Void, check: (String, Bool) -> Void

    private var editor: ViewEditor { keyboard.testEditor as! ViewEditor }
    private var now: String { text.text }
    private func wait(_ seconds: Double = 0.02) { RunLoop.main.run(until: Date().addingTimeInterval(seconds)) }
    private func write(_ string: String) { for char in string { press(String(char)) } }
    private func words(_ list: String...) { for word in list { write(word); press("Space") } }
    private func isShown(_ label: String) -> Bool { find(label).map { !$0.isHidden && $0.window != nil } ?? false }
    /// Undo and redo delete, wait for the app and then write.
    private func tap(_ label: String) {
        guard let button = find(label), !button.isHidden, button.isEnabled else { check("undo_no_button_\(label)_at_'\(now)'", false); print("BUTTON", find(label)?.isHidden as Any, keyboard.testHistory, descendantsShown()); return }
        button.sendActions(for: .touchUpInside)
        wait()
        let end = Date().addingTimeInterval(3)
        while keyboard.testChangingHistory, Date() < end { wait() }
        wait()
    }
    private func descendantsShown() -> [String] { find("Undo")!.superview!.subviews.filter { !$0.isHidden }.map { $0.accessibilityLabel ?? "\(type(of: $0))" } }
    private func clear(_ value: String = "", mode: String? = nil) {
        keyboard.testReset(); text.unmarkText()
        text.text = value; text.selectedRange = NSRange(location: (value as NSString).length, length: 0)
        keyboard.testEditor = ViewEditor(text)
        keyboard.testReset()
        if find("Letters") != nil { press("Letters") }
        if let mode { for _ in TypingMode.allCases where find("Typing mode")?.accessibilityValue != mode { press("Typing mode") } }
    }
    private func same(_ name: String, _ expected: String) {
        check("undo_" + name, now == expected)
        if now != expected { print("FAIL undo_\(name): '\(now)' expected '\(expected)'") }
    }

    func run() {
        let start = find("Typing mode")?.accessibilityValue
        clear(mode: "Nepali + EN")
        words("ma", "ghar")
        check("undo_off_shows_nothing", !isShown("Undo") && !keyboard.testHistory.known)
        keyboard.testUndoRedo = true
        steps(); chosen(); corrections(); others(); deletes(); marks(); fields(); safety(); bar()
        keyboard.testUndoRedo = nil
        clear(mode: start)
    }

    private func steps() {
        clear(mode: "Nepali + EN")
        check("undo_hidden_at_start", !isShown("Undo") && !isShown("Redo"))
        words("ma", "ghar", "janchu"); wait()
        let all = now
        check("undo_shown_between_words", isShown("Undo") && isShown("Redo") && find("Undo")!.isEnabled && !find("Redo")!.isEnabled)
        tap("Undo"); same("one_word", "म घर ")
        check("redo_after_undo", isShown("Undo") && find("Redo")!.isEnabled)
        tap("Undo"); tap("Undo"); same("all_words", "")
        check("undo_end_dims_undo", isShown("Undo") && !find("Undo")!.isEnabled && find("Redo")!.isEnabled)
        tap("Redo"); tap("Redo"); tap("Redo"); same("redo_all", all)
        tap("Undo"); write("k"); check("undo_hidden_while_typing", !isShown("Undo") && !isShown("Redo"))
        press("Space"); wait(); check("undo_new_word_ends_redo", !keyboard.testHistory.redo)
        // Two quick taps: the second waits for the first.
        clear("abc "); words("ma", "ghar")
        find("Undo")?.sendActions(for: .touchUpInside); find("Undo")?.sendActions(for: .touchUpInside); wait(0.5)
        same("two_quick_taps", "abc ")
        // A key pressed while the text is being taken back comes after it.
        clear(); words("ma", "ghar"); find("Undo")?.sendActions(for: .touchUpInside); write("ma"); wait(0.5); press("Space"); wait()
        same("key_during_undo", "म म ")
        clear("abc "); words("ma"); find("Undo")?.sendActions(for: .touchUpInside); press("Shift"); let shifted = find("Shift")?.accessibilityValue; wait(0.5)
        check("undo_keeps_shift_tapped_meanwhile", now == "abc " && shifted == "On" && find("Shift")?.accessibilityValue == "On"); press("Shift")
        clear(mode: "English"); words("one", "two"); tap("Undo"); same("english", "one "); tap("Undo"); same("english_all", "")
        clear(mode: "All Nepali"); words("ma", "ghar"); tap("Undo"); same("nepali_mode", "म ")
        clear(mode: "Traditional"); press("क"); press("म"); press("Space"); press("म"); press("Space"); tap("Undo"); same("traditional", "कम "); tap("Undo"); same("traditional_all", "")
        clear(mode: "Nepali + EN")
        // The line break and the word before it are one step.
        words("ma"); write("ghar"); press("Return"); wait(0.1); same("return_text", "म घर\n"); tap("Undo"); same("return_is_one_step", "म ")
        let name = "undo-paste", defaults = UserDefaults(suiteName: name)!; defaults.removePersistentDomain(forName: name)
        let board = FakeClipboard(); clear("abc "); keyboard.testClipboard = board; keyboard.testPasteDefaults = defaults; keyboard.testFullAccess = true
        keyboard.testRefreshPaste(); board.changeCount = 2; keyboard.testRefreshPaste(); check("undo_paste_chip_alone", isShown("Paste copied text"))
        find("Paste copied text")?.sendActions(for: .touchUpInside); wait(0.3); same("paste_text", "abc " + board.text!)
        tap("Undo"); same("paste", "abc ")
        board.changeCount = 3; clear("abc "); words("ma"); keyboard.testRefreshPaste(); wait()
        check("undo_before_paste_chip", isShown("Undo") && !isShown("Paste copied text"))
        keyboard.testClipboard = nil; keyboard.testPasteDefaults = nil; keyboard.testFullAccess = nil
    }

    private func chosen() {
        clear(mode: "Nepali + EN")
        words("ma"); write("ghar"); press("Choose ghar"); wait(); same("chosen_text", "म ghar ")
        tap("Undo"); same("chosen_suggestion", "म "); tap("Redo"); same("chosen_redo", "म ghar ")
        // A different spelling of a finished word: its alternatives show first, then Undo takes back only that.
        clear("घर "); words("ma"); tap("Undo"); same("text_from_before_stays", "घर ")
        // The same with another spelling of a finished word: right after it, and with the caret inside it.
        for (name, caret) in [("after", 5), ("inside", 3)] {
            clear("म ram"); text.selectedRange = NSRange(location: caret, length: 0); keyboard.selectionDidChange(nil); wait()
            press("Choose राम"); wait(0.3); press("Space"); wait(); same("other_spelling_\(name)_text", "म राम "); tap("Undo"); same("other_spelling_\(name)", "म ram")
            check("undo_other_spelling_caret_\(name)", text.selectedRange.location == 5)
        }
        // A mark takes the place of the space after a chosen word.
        clear("घर "); write("ma"); press("Choose म"); press("Numbers and symbols"); press(","); press("Letters"); press("Space"); wait(); same("chosen_and_comma", "घर म, "); tap("Undo"); same("comma_joins_word", "घर ")
        // Undo and Redo teach the keyboard nothing.
        func learned() -> String? { UserDefaults.standard.string(forKey: KeyboardViewController.learnedKey) }
        keyboard.testReloadLearned(forget: true); clear()
        for _ in 0..<2 { write("ghar"); press("Choose ghar") }
        wait(); let before = learned()
        tap("Undo"); tap("Undo"); tap("Redo"); tap("Redo")
        check("undo_teaches_nothing", learned() == before); keyboard.testReloadLearned(forget: true)
        // The next key acts on the text as it is.
        clear(); words("ghar", "ghar"); tap("Undo"); press("Space"); wait(); check("undo_then_space_is_no_full_stop", !now.contains("।") && now.hasPrefix("घर "))
        clear(); words("ghar", "ma"); tap("Undo"); press("Numbers and symbols"); press("."); press("Letters"); wait(); check("undo_then_full_stop", now.hasPrefix("घर") && !now.contains("म"))
        // A letter typed after a finished word takes it up again.
        clear("आज "); write("ghar"); press("Space"); press("Delete"); write("ma"); wait(0.4); press("Space"); wait(); let joined = now
        tap("Undo"); check("undo_taken_up_word", now.hasPrefix("आज ") && now != joined); tap("Redo"); same("taken_up_word_redo", joined)
    }

    /// Auto-correct keeps the corrected word marked while it can be restored.
    private func corrections() {
        UserDefaults.standard.set(true, forKey: KeyboardViewController.autoCorrectEnglishKey); keyboard.testAutocorrection = .yes
        clear(mode: "English"); words("teh", "cat"); same("corrected_text", "the cat ")
        tap("Undo"); same("after_correction", "the "); tap("Undo"); same("correction_is_one_step", "")
        tap("Redo"); same("correction_redo", "the ")
        clear(); words("see"); write("teh"); press("Space"); press("Restore teh"); press("Space"); wait(); same("restored_text", "see teh "); tap("Undo")
        check("undo_restored_word", now == "see the " || now == "see "); while find("Undo")?.isEnabled == true, isShown("Undo") { tap("Undo") }; same("restored_all", "")
        clear(); write("teh"); press("Space"); press("Delete"); press("Delete"); press("Space"); wait(); let left = now
        tap("Undo"); check("undo_delete_into_correction", now != left && "the ".hasPrefix(now)); while isShown("Undo"), find("Undo")!.isEnabled { tap("Undo") }; same("delete_into_correction_all", "")
        clear(); words("see"); write("teh"); press("Space"); press("Space"); wait(); same("corrected_double_space", "see the. "); tap("Undo"); same("corrected_double_space_is_one_step", "see ")
        tap("Redo"); same("corrected_double_space_redo", "see the. ")
        // The chip goes away by itself.
        clear(); write("teh"); press("Space"); keyboard.textDidChange(nil); wait(); tap("Undo"); same("chip_gone", "")
        keyboard.testAutocorrection = nil; UserDefaults.standard.set(false, forKey: KeyboardViewController.autoCorrectEnglishKey)
    }

    private func others() {
        keyboard.testAutocorrection = .default; keyboard.testSwipeDelay = 0; clear("abc ", mode: "English"); wait(0.2); keyboard.testSwipeOverride = { _, _, _ in ["hello", "help"] }
        glide("hello"); wait(0.1); let swiped = now
        check("undo_swipe_wrote", swiped == "abc hello "); press("Choose help"); wait(0.3); same("swipe_choice_text", "abc help ")
        write("a"); press("Space"); wait(); tap("Undo"); same("after_swipe", "abc help ")
        tap("Undo"); same("swipe_choice", swiped); tap("Undo"); same("swipe", "abc ")
        keyboard.testSwipeOverride = nil
        // The word being typed and the one swiped after it are two steps, and another choice is one.
        clear(mode: "Nepali + EN"); wait(0.2); write("ma"); glide("ghar"); let both = Date().addingTimeInterval(3)
        while keyboard.testSwipedWord == nil, Date() < both { wait() }
        let nepali = now; check("undo_nepali_swipe_wrote", nepali.hasPrefix("म ") && nepali.count > 3)
        if let other = keyboard.testSwipeChoices.dropFirst().first?.text {
            press("Choose \(other)"); wait(0.3); same("nepali_swipe_choice_text", "म \(other) ")
            // Undo shows once the swipe's choices are gone.
            write("ma"); press("Space"); wait(); tap("Undo"); same("after_nepali_swipe", "म \(other) ")
            tap("Undo"); same("nepali_swipe_choice", nepali)
        } else { check("undo_nepali_swipe_has_choices", false) }
        tap("Undo"); same("nepali_swipe", "म "); tap("Undo"); same("word_before_swipe", ""); tap("Redo"); tap("Redo"); same("redo_nepali_swipe", nepali)
        keyboard.testAutocorrection = nil
        clear(mode: "Nepali + EN"); words("ma"); write("kukur"); wait(0.2); press("Replace with emoji 🐶"); write("ma"); press("Space"); wait()
        same("emoji_text", "म 🐶 म "); tap("Undo"); tap("Undo"); same("emoji_is_one_step", "म "); tap("Redo"); same("emoji_redo", "म 🐶 ")
    }

    private func deletes() {
        clear(mode: "Nepali + EN"); words("ma", "ghar"); wait()
        for _ in 0..<3 { press("Delete") } // the space and the two letters
        wait(); let left = now
        check("undo_delete_took_text", left == "म ")
        tap("Undo"); same("delete_run", "म घर "); tap("Redo"); same("delete_run_redo", left)
        clear(); words("ma", "janchu"); wait()
        while !now.isEmpty { press("Delete") }
        tap("Undo"); same("delete_everything", "म जान्छु ")
        clear("आज घर जान्छु "); while now != "आज घर " { press("Delete") }; tap("Undo"); same("delete_older_text", "आज घर जान्छु ")
        clear("नमस्ते 👨‍👩‍👧 🇳🇵 "); while now != "नमस्ते " { press("Delete") }; tap("Undo"); same("delete_emoji", "नमस्ते 👨‍👩‍👧 🇳🇵 ")
        clear(); let long = "आज बिहान म बजार गएँ। त्यहाँ धेरै मान्छे थिए। मैले तरकारी र फलफूल किनेर घर फर्किएँ। "; text.text = long; text.selectedRange = NSRange(location: (long as NSString).length, length: 0)
        editor.maxBefore = 60; for _ in 0..<27 { press("Delete") }; while now.last != " " { press("Delete") }; tap("Undo"); same("delete_with_short_context", long)
    }

    private func marks() {
        clear(mode: "Nepali + EN"); write("ghar"); press("Choose घर"); press("Numbers and symbols"); press("?"); press("Space"); wait(); same("mark_text", "घर? ")
        tap("Undo"); same("mark_belongs_to_word", "")
        clear(); words("ma", "ghar"); press("Space"); same("double_space_text", "म घर। "); tap("Undo"); same("double_space_is_one_step", "म ")
    }

    private func fields() {
        clear(); words("ma"); keyboard.testLiteralField = true; press("k"); wait()
        check("undo_none_in_literal_field", !keyboard.testHistory.known && !isShown("Undo")); keyboard.testLiteralField = false
        clear(); words("ma"); keyboard.testEditor = ViewEditor(text); keyboard.textDidChange(nil); wait()
        check("undo_forgets_other_field", !keyboard.testHistory.undo && !isShown("Undo"))
        // The text before the caret still ends as it did.
        for (name, caret) in [("repeated", 3), ("start", 0)] {
            clear(); words("ghar", "ghar", "ghar"); wait(); text.selectedRange = NSRange(location: caret, length: 0); keyboard.selectionDidChange(nil); wait()
            check("undo_forgets_caret_\(name)", !keyboard.testHistory.known && !isShown("Undo") && now == "घर घर घर ")
        }
        clear(); editor.shortContext = true; words("ghar"); press("Return"); wait(0.1); words("ghar"); wait(); let lines = now, end = (lines as NSString).range(of: "\n").location
        check("undo_known_on_second_line", keyboard.testHistory.undo && end > 0 && lines.hasSuffix("\n" + lines.prefix { $0 != "\n" }))
        text.selectedRange = NSRange(location: end, length: 0); keyboard.selectionDidChange(nil); wait()
        check("undo_forgets_caret_same_line", !keyboard.testHistory.known && !isShown("Undo") && now == lines)
        clear(" घर"); text.selectedRange = NSRange(location: 0, length: 0); words("ma"); tap("Undo"); same("before_other_text", " घर"); tap("Redo"); same("redo_before_other_text", "म  घर")
        dictation()
        clear("abc "); words("ma", "ghar"); wait(); text.selectedRange = NSRange(location: 2, length: 0); keyboard.selectionDidChange(nil); wait()
        check("undo_forgets_moved_caret", !keyboard.testHistory.known && now == "abc म घर ")
        // Within the time in which the app may still be late.
        keyboard.testOwnEditGrace = 0.4
        clear("abc "); wait(0.45); words("ma", "ghar"); keyboard.testMoveCursor(-1); check("undo_forgets_space_cursor_at_once", !keyboard.testHistory.known)
        clear("abc "); wait(0.45); words("ma"); text.text = ""; keyboard.textDidChange(nil); wait(1.2); check("undo_forgets_sent_message", !keyboard.testHistory.known && !isShown("Undo"))
        clear("abc "); wait(0.45); editor.excludeMarked = true; words("ma"); write("ghar"); wait(0.5); press("Space"); wait(0.5)
        tap("Undo"); same("pause_inside_word", "abc म ")
        clear("abc "); wait(0.45); words("ma", "ghar"); tap("Undo"); same("right_after_typing", "abc म ")
        keyboard.testOwnEditGrace = 0
        clear("abc "); words("ma"); wait(); text.selectedRange = NSRange(location: 0, length: 3); keyboard.selectionDidChange(nil); wait()
        check("undo_forgets_selection", !keyboard.testHistory.known)
        clear(); words("ma"); keyboard.viewWillDisappear(false); check("undo_forgets_when_hidden", !keyboard.testHistory.known); keyboard.viewWillAppear(false)
    }

    /// Everything dictation writes and takes back goes through these calls of the keyboard.
    private func dictation() {
        clear("abc "); words("ma"); keyboard.voiceWillListen(); wait(); check("undo_forgets_when_dictation_starts", !keyboard.testHistory.known)
        for (name, write, left) in [("phrase", { editor.insertText("घर ") }, "abc म घर "), ("own_undo", { editor.deleteBackward() }, "abc म")] {
            clear("abc "); words("ma"); keyboard.voiceEdit(write); keyboard.voiceDidEdit(); wait()
            check("undo_forgets_dictation_\(name)", !keyboard.testHistory.known && !isShown("Undo") && now == left)
            press("Space"); wait(); tap("Undo"); same("dictation_\(name)_stays", left); check("undo_ends_at_dictation_\(name)", !keyboard.testHistory.undo)
        }
    }

    private func safety() {
        // The app shows other text than the keyboard left there.
        clear("abc "); words("ma", "ghar"); wait(); editor.shows = "something else "
        tap("Undo"); same("changed_text_is_left", "abc म घर "); check("undo_forgets_changed_text", !keyboard.testHistory.known && !isShown("Undo"))
        clear("abc "); words("ma", "ghar"); wait(); editor.hideContext = true
        tap("Undo"); same("silent_app_is_left", "abc म घर ")
        clear(); editor.hideContext = true; editor.saysText = true; words("ma"); wait(); check("undo_no_history_without_text", !keyboard.testHistory.undo)
        // The app takes no more deletes half way: the rest is not written over it.
        clear("abc "); words("ma", "namaste"); wait(); editor.deletesLeft = 2
        tap("Undo"); check("undo_stops_when_app_does", now.hasPrefix("abc म न") && !keyboard.testHistory.known)
        // The app ignores deletes: nothing is written.
        clear("abc "); words("ma", "ghar"); wait(); editor.deletesLeft = 0
        tap("Undo"); same("ignored_deletes", "abc म घर ")
        // The app writes other spaces than it was given.
        clear("abc "); editor.maxBefore = 8; words("ma", "ghar", "janchu"); tap("Undo"); same("short_context", "abc म घर ")
        clear("abc\n"); editor.sentenceBefore = true; words("ma", "ghar"); wait(); tap("Undo"); check("undo_line_context", now == "abc\nम ")
        clear("abc "); words("ma", "ghar"); wait(); 
        keyboard.testMoveCursor(-1); wait()
        check("undo_forgets_space_cursor", !keyboard.testHistory.known)
    }

    private func bar() {
        for width in [CGFloat(320), 375, 430] {
            keyboard.view.frame.size.width = width
            for mode in TypingMode.allCases {
                clear("abc ", mode: mode.name)
                if mode == .traditional { press("क"); press("Space") } else { words("ma") }
                wait(); keyboard.view.setNeedsLayout(); keyboard.view.layoutIfNeeded()
                let undo = find("Undo")!, redo = find("Redo")!, name = undo.superview!.subviews.compactMap { $0 as? UIButton }.first { $0.accessibilityLabel == "Typing mode" && !$0.isHidden }!, n = "_\(Int(width))_\(mode.shortName)"
                func rect(_ view: UIView) -> CGRect { view.convert(view.bounds, to: keyboard.view) }
                check("undo_bar_targets" + n, isShown("Undo") && rect(undo).width >= 44 && rect(redo).width >= 44 && rect(redo).minX >= rect(undo).maxX - 0.5)
                check("undo_bar_name_clear" + n, rect(name).minX >= rect(redo).maxX - 0.5
                    // The gear is at the right end, and the microphone key may come beside it.
                    && rect(name).maxX <= width - 6.5 - 88 + 0.5 && rect(name).width + 0.5 >= name.intrinsicContentSize.width && name.accessibilityValue == mode.name)
            }
        }
        keyboard.view.frame.size.width = 380
    }
}
