import UIKit

/// The shortcut buttons above the keys in a real text view: when they are shown, and what a tap leaves
/// in the text.
@MainActor struct ShortcutChecks {
    let keyboard: KeyboardViewController, text: UITextView
    let find: (String) -> UIButton?, press: (String) -> Void, size: (CGFloat) -> Void, capture: (String) -> Void, check: (String, Bool) -> Void
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("Shortcuts-host")

    private var now: String { text.text }
    private var strip: UIView { all(keyboard.view).first { $0.accessibilityIdentifier == "shortcuts" }! }
    private func all(_ view: UIView) -> [UIView] { [view] + view.subviews.flatMap(all) }
    private func wait(_ seconds: Double = 0.02) { RunLoop.main.run(until: Date().addingTimeInterval(seconds)) }
    private func write(_ string: String) { for char in string { press(String(char)) } }
    /// Two buttons are called Typing mode: the one in the middle of the bar and the chip at its start.
    private func isShown(_ label: String) -> Bool {
        all(keyboard.view).contains { view in view is UIButton && view.accessibilityLabel == label && !sequence(first: view, next: \.superview).contains { $0.isHidden } }
    }
    private var shown: Bool { !strip.isHidden && isShown("Shortcut, Name") }
    private func tap(_ label: String) { find("Shortcut, " + label)?.sendActions(for: .touchUpInside) }
    private func undo() {
        find("Undo")?.sendActions(for: .touchUpInside); wait()
        let end = Date().addingTimeInterval(3)
        while keyboard.testChangingHistory, Date() < end { wait() }
        wait()
    }
    private func mode(_ name: String) { for _ in TypingMode.allCases where find("Typing mode")?.accessibilityValue != name { press("Typing mode") } }
    private func clear(_ value: String = "") {
        keyboard.testReset(); text.unmarkText()
        text.text = value; text.selectedRange = NSRange(location: (value as NSString).length, length: 0)
        keyboard.testEditor = ViewEditor(text)
        keyboard.testReset()
    }
    private func same(_ name: String, _ expected: String) {
        check("shortcut_" + name, now == expected)
        if now != expected { print("FAIL shortcut_\(name): '\(now)' expected '\(expected)'") }
    }
    private func day(_ year: Int, _ month: Int, _ day: Int, minutes: Int = 720) -> Date {
        Calendar(identifier: .gregorian).date(from: DateComponents(year: year, month: month, day: day, minute: minutes))!
    }
    @discardableResult private func save(_ items: [(String, Shortcuts.Content)]) -> Shortcuts {
        try? FileManager.default.removeItem(at: folder)
        let app = Shortcuts(folder: folder)
        for item in items { check("shortcut_saved_\(item.0)", app.change(.add(.init(label: item.0, content: item.1))) == nil) }
        keyboard.testShortcuts = Shortcuts(folder: folder)
        return app
    }
    private static let samples: [(String, Shortcuts.Content)] = [
        ("Name", .text("Ram")), ("नमस्ते", .text("नमस्ते")), ("Email", .text("ram@example.com")), ("मिति", .date("bs-words")), ("Date", .date("ad-numbers"))]

    func run() {
        let start = find("Typing mode")?.accessibilityValue ?? "Nepali + EN"
        clear(); mode("Nepali + EN")
        check("no_shortcuts_no_strip", strip.isHidden && !isShown("Shortcut, Name"))
        keyboard.testNow = day(2026, 12, 26)
        keyboard.testShortcutsAllowed = true
        save(Self.samples)
        place(); fields(); exact(); unfinished(); boundary(); steps(); dates(); widths(); fast()
        keyboard.testNow = nil; keyboard.testShortcutsAllowed = nil; keyboard.testUndoRedo = nil
        try? FileManager.default.removeItem(at: folder)
        keyboard.testShortcuts = nil
        size(380); clear(); mode(start)
    }

    /// Last in the bar: anything else hides them.
    private func place() {
        clear(); check("shortcuts_in_an_empty_field", shown)
        check("shortcuts_beside_the_mode_chip", all(keyboard.view).contains { $0.accessibilityIdentifier == "typing-mode-chip" && !$0.isHidden })
        write("g"); check("shortcuts_hidden_while_typing", strip.isHidden)
        press("Space"); wait(); check("shortcuts_between_words", shown)
        clear("घर"); keyboard.selectionDidChange(nil); wait()
        if find("Choose घर").map({ !$0.isHidden }) == true { check("shortcuts_hidden_by_other_spellings", strip.isHidden) }
        clear("घर।"); keyboard.selectionDidChange(nil); wait(); check("shortcuts_hidden_by_full_stop_choices", strip.isHidden)
        let name = "shortcut-paste", defaults = UserDefaults(suiteName: name)!; defaults.removePersistentDomain(forName: name)
        let board = FakeClipboard(); clear(); keyboard.testClipboard = board; keyboard.testPasteDefaults = defaults; keyboard.testFullAccess = true
        keyboard.testRefreshPaste(); board.changeCount = 2; keyboard.testRefreshPaste()
        check("shortcuts_hidden_by_paste", isShown("Paste copied text") && strip.isHidden)
        keyboard.testClipboard = nil; keyboard.testPasteDefaults = nil; keyboard.testFullAccess = nil; keyboard.testRefreshPaste()
        clear(); check("shortcuts_back_after_paste", shown)
        // No suggestions to make room for.
        mode("Traditional"); clear(); press("क"); check("shortcuts_stay_in_traditional", shown)
        mode("English"); keyboard.testAutocorrection = .no; clear(); write("ram"); check("shortcuts_stay_without_suggestions", shown && now.hasSuffix("m"))
        keyboard.testAutocorrection = nil; mode("Nepali + EN"); clear()
    }

    private func fields() {
        keyboard.testLiteralField = true; clear(); write("a"); keyboard.textDidChange(nil)
        check("shortcuts_in_an_email_field", shown && isShown("Typing mode"))
        keyboard.view.layoutIfNeeded(); check("shortcuts_have_the_room_in_an_email_field", strip.frame.width > keyboard.view.bounds.width / 2)
        tap("Email"); same("email_field", "aram@example.com")
        keyboard.testShortcutsAllowed = false; keyboard.textDidChange(nil); clear()
        check("shortcuts_hidden_in_a_password_field", strip.isHidden && !isShown("Shortcut, Name"))
        tap("Name"); same("password_field_takes_nothing", "")
        keyboard.testLiteralField = false; keyboard.testShortcutsAllowed = true; keyboard.textDidChange(nil); clear()

        func allowed(_ keyboard: UIKeyboardType?, _ content: UITextContentType? = nil, secure: Bool = false) -> Bool { Shortcuts.allowed(secure: secure, content: content, keyboard: keyboard) }
        for (name, type) in [("default", UIKeyboardType.default), ("ascii", .asciiCapable), ("web", .webSearch), ("twitter", .twitter), ("marks", .numbersAndPunctuation), ("email", .emailAddress), ("link", .URL)] {
            check("shortcuts_field_\(name)", allowed(type) && !allowed(type, secure: true))
        }
        for (name, type) in [("number", UIKeyboardType.numberPad), ("phone", .phonePad), ("decimal", .decimalPad), ("ascii_number", .asciiCapableNumberPad)] { check("no_shortcuts_field_\(name)", !allowed(type)) }
        check("no_shortcuts_without_a_type", !allowed(nil))
        let refused: [UITextContentType] = [.password, .newPassword, .oneTimeCode, KeyboardViewController.romanInputContentType, .telephoneNumber, .creditCardNumber, .creditCardSecurityCode, .creditCardExpiration,
                                            .creditCardExpirationMonth, .creditCardExpirationYear, .creditCardType, .creditCardName, .creditCardGivenName, .creditCardMiddleName, .creditCardFamilyName]
        for content in refused { check("no_shortcuts_content_\(content.rawValue)", !allowed(.default, content)) }
        for content in [UITextContentType.name, .emailAddress, .URL, .username, .fullStreetAddress] { check("shortcuts_content_\(content.rawValue)", allowed(.default, content)) }
    }

    private func exact() {
        save([("Name", .text(" guNa eSewa 123।  ")), ("Next", .text("teh"))])
        for name in ["Nepali + EN", "All Nepali", "English", "Traditional"] {
            mode(name); clear("क "); tap("Name"); wait(); same("exact_\(name)", "क  guNa eSewa 123।  ")
            clear("one two"); text.selectedRange = NSRange(location: 4, length: 3); keyboard.selectionDidChange(nil); tap("Next"); same("over_selection_\(name)", "one teh")
        }
        mode("Nepali + EN"); save(Self.samples)
    }

    /// The button can be pressed before a word is started and let go after it.
    private func unfinished() {
        for (name, typed) in [("Nepali + EN", "घर"), ("All Nepali", "घर"), ("English", "ghar")] {
            mode(name); clear(); write("ghar")
            let stripView = strip; stripView.isHidden = false
            tap("Name"); wait(); same("after_unfinished_word_\(name)", typed + "Ram")
        }
        mode("Nepali + EN")
    }

    /// The text stays as saved, whatever comes right after it.
    private func boundary() {
        for (label, saved) in [("Name", "Ram"), ("नमस्ते", "नमस्ते"), ("Email", "ram@example.com")] {
            for (name, word) in [("Nepali + EN", "म"), ("All Nepali", "म")] {
                mode(name); clear(); tap(label); wait()
                check("shortcut_\(label)_no_other_spellings_\(name)", !strip.isHidden)
                write("ma"); press("Space"); wait(); same("\(label)_then_word_\(name)", saved + word + " ")
            }
            mode("Nepali + EN"); clear(); tap(label); wait(); tap("Name"); wait(); same("\(label)_then_another", saved + "Ram")
        }
        // Correction changes only the word typed after it.
        let before = UserDefaults.standard.object(forKey: KeyboardViewController.autoCorrectEnglishKey)
        UserDefaults.standard.set(true, forKey: KeyboardViewController.autoCorrectEnglishKey); keyboard.testAutocorrection = .default
        mode("English"); clear(); tap("Name"); wait(); check("shortcut_no_english_words_for_it", !strip.isHidden)
        write("teh"); press("Space"); wait(); same("then_corrected_word", "Ramthe ")
        clear(); write("teh"); press("Space"); wait(); check("shortcuts_hidden_by_the_restore_offer", now == "the " && isShown("Restore teh") && strip.isHidden)
        clear(); UserDefaults.standard.set(before, forKey: KeyboardViewController.autoCorrectEnglishKey); keyboard.testAutocorrection = nil
        // The space at its end is not taken for a full stop.
        mode("Nepali + EN"); save([("Name", .text("नाम "))]); clear(); tap("Name"); wait()
        press("Numbers and symbols"); press("."); press("Letters"); wait(); same("keeps_its_space", "नाम ।")
        save(Self.samples)
        // After the caret has been elsewhere the word is like any other.
        clear(); tap("नमस्ते"); wait(); text.selectedRange = NSRange(location: 0, length: 0); keyboard.selectionDidChange(nil); wait()
        text.selectedRange = NSRange(location: (now as NSString).length, length: 0); keyboard.selectionDidChange(nil); wait()
        write("m"); wait(1); check("shortcut_word_taken_up_later", keyboard.testHasComposition && text.markedTextRange.flatMap { text.text(in: $0) }.map { $0.count > 1 } == true)
        clear()
    }

    private func steps() {
        keyboard.testUndoRedo = true; clear(); mode("Nepali + EN")
        write("ma"); press("Space"); wait()
        check("shortcuts_beside_undo_and_redo", shown && isShown("Undo") && isShown("Redo"))
        tap("नमस्ते"); wait(); same("undo_text", "म नमस्ते")
        check("shortcuts_and_undo_after_a_tap", shown && isShown("Undo"))
        undo(); same("undo_one_step", "म ")
        find("Redo")?.sendActions(for: .touchUpInside); wait(0.3); same("redo", "म नमस्ते")
        clear(); write("ghar"); strip.isHidden = false; tap("Name"); wait(); undo(); same("undo_keeps_the_word", "घर")
        keyboard.testUndoRedo = nil; clear()
    }

    private func dates() {
        clear(); tap("मिति"); same("nepali_date", "२०८३ पुस ११"); clear(); tap("Date"); same("english_date", "2026-12-26")
        // Shown before midnight, tapped after it, at the new year.
        keyboard.testNow = day(2026, 4, 13, minutes: 1439); keyboard.viewWillAppear(false); clear()
        keyboard.testNow = day(2026, 4, 14, minutes: 0); tap("मिति"); same("date_at_the_tap", "२०८३ वैशाख १")
        // The last day of the table, and the day after it.
        keyboard.testNow = day(2027, 4, 13); keyboard.viewWillAppear(false); clear(); check("shortcut_last_day_shown", isShown("Shortcut, मिति"))
        keyboard.testNow = day(2027, 4, 14); tap("मिति"); same("no_date_after_the_table", "")
        check("shortcut_without_a_date_goes", find("Shortcut, मिति") == nil && isShown("Shortcut, Date") && shown)
        keyboard.testNow = day(2026, 12, 26); keyboard.viewWillAppear(false); check("shortcut_date_is_back", isShown("Shortcut, मिति"))
        // Changed in the app since the buttons were drawn.
        let app = Shortcuts(folder: folder); check("shortcut_changed_in_the_app", app.change(.replace(0, .init(label: "Name", content: .text("Sita")))) == nil)
        clear(); tap("Name"); same("changed_types_nothing", ""); tap("Name"); same("changed_then_types", "Sita")
        save(Self.samples); clear()
    }

    private func widths() {
        save((1...20).map { ("Label \($0) नमस्ते", .text("\($0)")) })
        for history in [false, true] {
            keyboard.testUndoRedo = history; clear(); mode("Nepali + EN")
            if history { write("ma"); press("Space"); wait() }
            for width in [CGFloat(320), 375, 440, 667] {
                size(width); let tag = "\(Int(width))_\(history)"
                let bar = strip.superview!
                let places = bar.subviews.filter { !$0.isHidden && ($0 is UIButton || $0 === strip) && $0.bounds.width > 0 }.map(\.frame).sorted { $0.minX < $1.minX }
                check("shortcuts_no_overlap_\(tag)", !strip.isHidden && zip(places, places.dropFirst()).allSatisfy { $0.maxX <= $1.minX + 0.5 } && places.last!.maxX <= bar.bounds.width + 0.5)
                let scroll = strip as! UIScrollView, buttons = all(strip).compactMap { $0 as? UIButton }
                check("shortcuts_room_\(tag)", scroll.bounds.width >= 44 && buttons.count == 20 && buttons.allSatisfy { $0.bounds.width >= 44 && $0.bounds.width <= scroll.bounds.width && $0.bounds.height == bar.bounds.height })
                check("shortcuts_scroll_\(tag)", scroll.contentSize.width > scroll.bounds.width)
                if !places.isEmpty, strip.isHidden || scroll.bounds.width < 44 { print("STRIP \(tag) \(strip.isHidden) \(places)") }
            }
        }
        keyboard.testUndoRedo = nil
        let scroll = strip as! UIScrollView
        scroll.contentOffset.x = 80; keyboard.testEditor = ViewEditor(text); keyboard.textDidChange(nil)
        check("shortcuts_start_again_in_another_field", scroll.contentOffset.x == 0)
        save(Self.samples)
        size(375); clear(); capture("neptype-shortcuts-375.png"); size(440); capture("neptype-shortcuts-440.png"); size(380)
    }

    private func fast() {
        save((1...20).map { ("Shortcut \($0)", .text("\($0)")) })
        let budget = ProcessInfo.processInfo.environment["NEPTYPE_KEY_MS_BUDGET"].flatMap(Double.init) ?? 8
        var times: [Double] = []
        for word in ["mero", "namaste", "ma", "office", "janchu", "kasto", "chha"] {
            clear()
            for label in word.map(String.init) + ["Space"] {
                let start = CACurrentMediaTime(); find(label)?.sendActions(for: .touchUpInside); keyboard.view.layoutIfNeeded()
                times.append((CACurrentMediaTime() - start) * 1000); keyboard.testFinishConversion()
            }
        }
        times.sort()
        print("shortcut key ms: median \(times[times.count / 2]), p95 \(times[times.count * 95 / 100])")
        check("shortcuts_key_within_budget", times[times.count * 95 / 100] < budget)
    }
}
