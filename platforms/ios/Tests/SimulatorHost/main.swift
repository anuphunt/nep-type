import UIKit

final class ViewEditor: NepTypeDocumentEditing {
    let view: UITextView
    var markedWrites = 0
    var hideContext = false
    /// What Safari gave a real keyboard on iOS 27: text after the caret stops at the end of the
    /// sentence, and there is none at the end of a line.
    var shortContext = false
    /// Messages gives only the current sentence before the caret too, and just "\n" at a line start.
    var sentenceBefore = false
    /// Safari also counts offsets in letters, and refuses a move past either end of the text.
    var countsLetters = false
    var contextBefore: String? {
        if hideContext { return nil }
        let all = (view.text as NSString).substring(to: view.selectedRange.location)
        guard sentenceBefore, let last = all.last else { return all }
        if last.isNewline { return "\n" }
        var sentence = ""
        let line = String(all.reversed().prefix { !$0.isNewline }.reversed())
        line.enumerateSubstrings(in: line.startIndex..., options: .bySentences) { _, _, range, _ in sentence = String(line[range]) }
        return sentence
    }
    var contextAfter: String? { if hideContext { return nil }; let s = view.text as NSString; let rest = s.substring(from: NSMaxRange(view.selectedRange))
        guard shortContext else { return rest }
        var sentence: String?
        let line = String(rest.prefix { !$0.isNewline })
        line.enumerateSubstrings(in: line.startIndex..., options: .bySentences) { _, _, range, stop in sentence = String(line[range]); stop = true }
        return sentence
    }
    var hasSelection: Bool { view.selectedRange.length > 0 }
    let documentIdentifier: UUID?
    init(_ view: UITextView, documentIdentifier: UUID? = UUID()) { self.view = view; self.documentIdentifier = documentIdentifier }
    func setMarkedText(_ text: String, selectedRange: NSRange) { markedWrites += 1;  view.setMarkedText(text, selectedRange: selectedRange) }
    func unmarkText() { view.unmarkText() }
    func insertText(_ text: String) { view.insertText(text) }
    func deleteBackward() { view.deleteBackward() }
    func adjustTextPosition(byCharacterOffset offset: Int) {
        if countsLetters {
            let text = view.text!, caret = String.Index(utf16Offset: NSMaxRange(view.selectedRange), in: text)
            guard let target = text.index(caret, offsetBy: offset, limitedBy: offset < 0 ? text.startIndex : text.endIndex) else { return }
            view.selectedRange = NSRange(location: target.utf16Offset(in: text), length: 0)
            return
        }
        guard let current = view.selectedTextRange?.end,
              let target = view.position(from: current, offset: offset),
              let selection = view.textRange(from: target, to: target) else { return }
        view.selectedTextRange = selection
    }
}

/// Delivers an event the moment the controller first asks for its proxy, which
/// is how a host can reach a keyboard that is still loading.
nonisolated(unsafe) var duringProxyRead: (() -> Void)?
extension UIInputViewController {
    @objc var testProxy: UITextDocumentProxy { let event = duringProxyRead; duringProxyRead = nil; event?(); return testProxy }
}

/// UIKit has no public way to synthesize touches; the key grid only reads these.
/// Counts reads of the text: only a tap on the paste chip may read it.
final class FakeClipboard: NepTypeClipboard {
    var changeCount = 1
    var hasStrings = true
    var text: String? = "Meeting at 5 — नमस्ते 🙏"
    private(set) var reads = 0
    var string: String? { reads += 1; return text }
}

final class FakeTouch: UITouch {
    var point: CGPoint
    private let root: UIView
    private let time: TimeInterval
    init(_ point: CGPoint, in root: UIView) { self.point = point; self.root = root; time = ProcessInfo.processInfo.systemUptime; super.init() }
    override func location(in view: UIView?) -> CGPoint { root.convert(point, to: view) }
    override var timestamp: TimeInterval { time }
}

@main final class TestApp: UIResponder, UIApplicationDelegate {
    func application(_ application: UIApplication, configurationForConnecting session: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: nil, sessionRole: session.role)
        configuration.delegateClass = HostScene.self
        return configuration
    }
}

final class HostScene: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        let window = UIWindow(windowScene: scene as! UIWindowScene)
        let host = UIViewController(); host.overrideUserInterfaceStyle = .dark; host.view.backgroundColor = .systemBackground
        let text = UITextView(frame: CGRect(x: 20, y: 90, width: 340, height: 180)); text.font = .systemFont(ofSize: 24)
        text.inputView = UIView(); text.autocorrectionType = .no
        host.view.addSubview(text)
        let keyboard = KeyboardViewController(); keyboard.testAutoCapitalization = UITextAutocapitalizationType.none; keyboard.testEditor = ViewEditor(text); keyboard.testOwnEditGrace = 0
        keyboard.testLiteralField = false
        host.addChild(keyboard); keyboard.view.frame = CGRect(x: 0, y: 340, width: 380, height: 253); host.view.addSubview(keyboard.view); keyboard.didMove(toParent: host)
        window.rootViewController = host; window.makeKeyAndVisible(); self.window = window
        text.becomeFirstResponder()
        // A timer, not the main queue: work the keyboard sends to that queue must arrive while a check waits.
        Timer.scheduledTimer(withTimeInterval: 0.6, repeats: false) { _ in self.run(keyboard, text) }
    }

    func run(_ keyboard: KeyboardViewController, _ text: UITextView) {
        var results: [String: Bool] = [:]
        var metrics: [String: Double] = [:]
        let view = keyboard.view!
        func find(_ label: String, in view: UIView = keyboard.view) -> UIButton? {
            if let b = view as? UIButton, b.accessibilityLabel == label { return b }
            return view.subviews.lazy.compactMap { find(label, in: $0) }.first
        }
        func press(_ label: String) {
            if let button = find(label) { button.sendActions(for: .touchUpInside) }
            else { results["missing_" + label] = false }
            keyboard.testFinishConversion()
        }
        func write(_ string: String) { for char in string { press(String(char)) } }
        func check(_ name: String, _ passed: Bool) { results[name] = passed }
        func textIs(_ name: String, _ expected: String) {
            check(name, text.text == expected)
            if text.text != expected { print("FAIL \(name): '\(text.text ?? "")' expected '\(expected)'") }
        }
        func clear(_ value: String = "") {
            keyboard.testReset(); text.unmarkText()
            text.text = value; text.selectedRange = NSRange(location: (value as NSString).length, length: 0)
            keyboard.testReset()
        }
        func descendants(_ view: UIView) -> [UIView] { [view] + view.subviews.flatMap(descendants) }
        func size(_ width: CGFloat) { view.frame = CGRect(x: 0, y: 340, width: width, height: 253); view.setNeedsLayout(); view.layoutIfNeeded(); descendants(view).forEach { $0.layoutIfNeeded() } }
        func rect(_ v: UIView) -> CGRect { v.convert(v.bounds, to: view) }
        func fits(_ width: CGFloat) -> Bool {
            size(width)
            return descendants(view).compactMap { $0 as? UIButton }.filter { !$0.isHidden }.allSatisfy { rect($0).minX >= -1 && rect($0).maxX <= width + 1 && rect($0).width > 0 }
        }
        func capture(_ name: String) {
            size(view.bounds.width)
            let image = UIGraphicsImageRenderer(size: view.bounds.size).image { _ in view.drawHierarchy(in: view.bounds, afterScreenUpdates: true) }
            try? image.pngData()?.write(to: URL(fileURLWithPath: NSTemporaryDirectory() + name))
        }
        let grid = descendants(view).first { String(describing: type(of: $0)).contains("KeyGridView") }!
        func down(_ point: CGPoint) -> FakeTouch { let t = FakeTouch(point, in: view); grid.touchesBegan([t], with: nil); return t }
        func down(_ label: String) -> FakeTouch { if find(label) == nil { print("FAIL missing key \(label)"); fflush(stdout); exit(1) }; return down(CGPoint(x: rect(find(label)!).midX, y: rect(find(label)!).midY)) }
        func up(_ touch: FakeTouch) { grid.touchesEnded([touch], with: nil) }
        func tap(_ label: String) { up(down(label)); keyboard.testFinishConversion() }
        func popup() -> UIView? { descendants(view).first { String(describing: type(of: $0)).contains("KeyPopup") && !$0.isHidden } }
        func first(_ word: String) -> String { var s = InputSession(); _ = s.append(word); return s.candidates.first ?? "" }

        // Events that arrive while the keyboard is loading
        let original = class_getInstanceMethod(UIInputViewController.self, #selector(getter: UIInputViewController.textDocumentProxy))!
        let hooked = class_getInstanceMethod(UIInputViewController.self, #selector(getter: UIInputViewController.testProxy))!
        method_exchangeImplementations(original, hooked)
        for width in [CGFloat(390), 800, 0] {
            let loading = KeyboardViewController()
            duringProxyRead = { [unowned loading] in
                if width == 0 { loading.textDidChange(nil); loading.selectionDidChange(nil) }
                else { loading.view.frame = CGRect(x: 0, y: 0, width: width, height: 253); loading.view.setNeedsLayout(); loading.view.layoutIfNeeded() }
            }
            loading.loadViewIfNeeded()
            check("survives_event_while_loading_\(Int(width))", find("q", in: loading.view) != nil || find("Q", in: loading.view) != nil)
        }
        method_exchangeImplementations(original, hooked)

        // UIKit's own proxy with no document attached
        text.resignFirstResponder()
        let detached = KeyboardViewController(); detached.loadViewIfNeeded()
        for label in ["m", "M", "Space", "Return", "Delete"] { find(label, in: detached.view)?.sendActions(for: .touchUpInside) }
        check("survives_keys_without_document", true)
        // UIKit delivers those keys a moment later; let them go before a field is active again.
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        text.becomeFirstResponder()

        // Layout
        check("controls_fit_narrow_width", fits(320)); check("controls_fit_wide_width", fits(430))
        for width in [CGFloat(320), 393, 430] {
            size(width)
            let q = find("q")!, a = find("a")!, s = find("s")!, z = find("z")!, x = find("x")!, space = find("Space")!, shift = find("Shift")!, delete = find("Delete")!, numbers = find("Numbers and symbols")!, enter = find("Return")!
            let pitch = rect(s).minX - rect(a).minX, n = "_\(Int(width))"
            check("home_row_stagger" + n, abs(rect(a).minX - rect(q).minX - pitch / 2) < 0.5)
            check("letter_keys_same_width" + n, abs(q.bounds.width - a.bounds.width) < 0.5 && abs(q.bounds.width - z.bounds.width) < 0.5)
            check("third_row_centered" + n, abs((rect(z).midX + rect(x).midX + 5 * pitch) / 2 - width / 2) < 0.5)
            check("spacebar_is_largest" + n, space.bounds.width > numbers.bounds.width * 1.6 && space.bounds.width > enter.bounds.width * 1.6)
            check("shift_delete_align" + n, abs(rect(shift).minY - rect(delete).minY) < 0.5 && abs(rect(shift).minX - rect(q).minX) < 0.5)
            check("bottom_row_aligned" + n, abs(rect(space).midY - rect(numbers).midY) < 0.5 && abs(rect(space).midY - rect(enter).midY) < 0.5)
        }
        size(440); capture("neptype-native-keyboard-dark.png")
        press("Shift"); capture("neptype-native-keyboard-shift.png"); clear()
        keyboard.overrideUserInterfaceStyle = .light; capture("neptype-native-keyboard-light.png")
        check("light_appearance", find("q")?.titleColor(for: .normal)?.resolvedColor(with: keyboard.traitCollection) == .black)
        keyboard.overrideUserInterfaceStyle = .unspecified
        size(380)

        // Keys stay on screen while typing
        let m = find("m")!, space = find("Space")!
        write("namaste")
        check("keys_survive_typing", find("m") === m && find("Space") === space && m.window != nil)
        textIs("roman_marked", "namaste")
        check("top_suggestion_selected", find("Choose " + first("namaste"))?.accessibilityTraits.contains(.selected) == true)
        check("roman_offered", find("Choose namaste") != nil)
        size(440); capture("neptype-native-keyboard-suggestions.png"); size(380)
        press("Space"); textIs("space_inserts_top_suggestion", first("namaste") + " ")
        check("top_suggestion_is_nepali", first("namaste") == "नमस्ते")
        write("mero"); press("Choose mero"); textIs("roman_is_one_tap", "नमस्ते mero ")
        press("Space"); textIs("space_after_tapped_suggestion_not_doubled", "नमस्ते mero ")
        clear(); write("ma"); press("Return"); textIs("return_inserts_top_suggestion", first("ma") + "\n")
        clear(); write("office"); press("Space"); textIs("engine_default_kept_for_english", first("office") + " ")
        clear(); write("namaste"); press("Choose नमस्ते"); press("Numbers and symbols"); press("?")
        textIs("punctuation_replaces_automatic_space", "नमस्ते?")

        // All suggestions behind the chevron
        clear()
        let wasOnSymbols = find("Letters") != nil
        if wasOnSymbols { press("Letters") }
        let chevron = descendants(view).first { $0.accessibilityIdentifier == "all-suggestions-button" } as? UIButton
        check("all_suggestions_chevron_hidden_without_word", chevron?.isHidden == true)
        var lookup = InputSession(); _ = lookup.append("afnai")
        let others = lookup.candidates.filter { $0 != "afnai" }
        write("afnai")
        check("all_suggestions_chevron_shown_when_some_hidden", others.count > 2 && chevron?.isHidden == false)
        press("Show all \(others.count + 1) suggestions")
        let panel = keyboard.candidatePanel
        check("all_suggestions_panel_lists_every_suggestion", panel?.values == ["afnai"] + others)
        check("all_suggestions_panel_hides_keys", grid.isHidden && panel?.window != nil)
        size(440); capture("neptype-native-keyboard-all-suggestions.png"); size(380)
        if let last = others.last, let button = panel.flatMap({ find("Choose " + last, in: $0) }) {
            button.sendActions(for: .touchUpInside)
            textIs("all_suggestions_choice_inserted", last + " ")
        } else { check("all_suggestions_choice_inserted", false) }
        check("all_suggestions_panel_closes_after_choice", keyboard.candidatePanel == nil && !grid.isHidden)
        clear(); write("afnai"); press("Show all \(others.count + 1) suggestions"); press("Hide all suggestions")
        check("all_suggestions_chevron_closes_panel", keyboard.candidatePanel == nil && !grid.isHidden)
        textIs("all_suggestions_close_keeps_typing", "afnai")
        clear()

        // Wrong word? at the end of the list. Nothing is saved until Save report.
        do {
            var saved: [[String: String]] = [], accepts = true
            keyboard.testSaveReport = { saved.append($0); return accepts }
            func label(_ text: String) -> Bool { keyboard.reportPanel.map { descendants($0).contains { ($0 as? UILabel)?.text?.contains(text) == true } } == true }
            func tap(_ title: String) {
                let button = keyboard.reportPanel.flatMap { descendants($0).compactMap { $0 as? UIButton }.first { $0.currentTitle == title || $0.accessibilityLabel == title } }
                check("report_has_\(title)", button != nil)
                button?.sendActions(for: .touchUpInside)
            }
            func open(_ word: String) {
                clear(); write(word)
                chevron?.sendActions(for: .touchUpInside)
                (descendants(view).first { $0.accessibilityIdentifier == "report-word" } as? UIButton)?.sendActions(for: .touchUpInside)
            }
            let short = ["ma", "ko", "ra", "cha", "timi", "ghar"].filter { word in
                var lookup = InputSession(); _ = lookup.append(word); return lookup.candidates.count <= 3
            }
            check("chevron_for_every_nepali_word", ["ma", "ghar", "jharna"].allSatisfy { clear(); write($0); return chevron?.isHidden == false })
            metrics["words_with_few_suggestions"] = Double(short.count)
            let top = first("jharna")
            open("jharna")
            view.layoutIfNeeded()
            check("report_covers_the_keys", keyboard.reportPanel?.frame == view.bounds && grid.isHidden && keyboard.candidatePanel == nil)
            check("report_names_the_word", label("You typed jharna and got \(top). What should it be?"))
            size(390); capture("neptype-native-keyboard-report.png"); size(380)
            let chips = keyboard.reportPanel.map { descendants($0).compactMap { ($0 as? UIButton)?.currentTitle } } ?? []
            let other = chips.first { $0 != top && ($0.unicodeScalars.first?.value ?? 0) > 0x900 } ?? ""
            check("report_offers_other_spellings", !other.isEmpty && !chips.contains(top) && !chips.contains("jharna"))
            tap(other); check("report_waits_for_send", saved.isEmpty)
            tap("Save report")
            var fields = saved.last ?? [:]; fields["version"] = nil
            check("report_saves_only_what_it_shows", saved.count == 1 && fields == ["kind": "word", "platform": "ios", "mode": "mixed", "typed": "jharna", "gave": top, "expected": other, "choices": fields["choices"] ?? ""])
            check("report_keeps_the_choices", (fields["choices"] ?? "").split(separator: "\n").map(String.init).contains(other))
            check("report_thanks", label("Open the NepType app to check your report and send it."))
            size(390); capture("neptype-native-keyboard-report-thanks.png"); size(380)
            tap("Done"); check("report_closes_to_the_keys", keyboard.reportPanel == nil && !grid.isHidden)
            textIs("report_keeps_the_text", "jharna")
            press("Space"); textIs("typing_goes_on_after_report", top + " ")
            open("jharna"); tap("None of these"); tap("Save report")
            check("report_none_of_these", saved.last?["expected"] == nil && saved.last?["comment"] == "None of the suggestions")
            tap("Done")
            accepts = false
            open("jharna"); tap("Save report"); check("report_says_when_not_saved", label("Your report was not saved") && !label("धन्यवाद"))
            tap("Done")
            let before = saved.count
            open("jharna"); tap("Close report"); check("closed_report_saves_nothing", saved.count == before && keyboard.reportPanel == nil)
            open("jharna"); keyboard.testLiteralField = true; keyboard.textDidChange(nil)
            check("password_field_closes_report", keyboard.reportPanel == nil && chevron?.isHidden == true); keyboard.testLiteralField = nil
            clear("झर्न"); keyboard.textDidChange(nil)
            chevron?.sendActions(for: .touchUpInside)
            check("no_report_when_typed_letters_unknown", descendants(view).first { $0.accessibilityIdentifier == "report-word" } == nil)
            chevron?.sendActions(for: .touchUpInside)
            keyboard.testSaveReport = nil
            clear()
        }
        if wasOnSymbols { press("Numbers and symbols") }

        // Purnabiram after a Nepali word, and remembered spellings need two choices
        do {
            let wasSymbols = find("Letters") != nil
            if wasSymbols { press("Letters") }
            func dot() { press("Numbers and symbols"); press("."); press("Letters") }
            let ghar = first("ghar")
            clear(); write("ghar"); dot(); press("Space"); textIs("purnabiram_typed_in_word", ghar + "। ")
            clear(); write("ghar"); press("Choose " + ghar); dot(); textIs("purnabiram_after_chosen_suggestion", ghar + "।")
            clear(); write("ghar"); press("Space"); dot(); textIs("purnabiram_after_space", ghar + "।")
            check("purnabiram_offers_full_stop", find("Choose ।")?.accessibilityTraits.contains(.selected) == true && find("Choose .") != nil)
            press("Choose ."); textIs("purnabiram_becomes_full_stop", ghar + ".")
            press("Choose ।"); textIs("full_stop_becomes_purnabiram", ghar + "।")
            press("Space"); check("full_stop_choice_gone_after_space", find("Choose .") == nil)
            clear("डा"); dot(); textIs("short_form_keeps_full_stop", "डा.")
            check("short_form_offers_purnabiram", find("Choose .")?.accessibilityTraits.contains(.selected) == true && find("Choose ।") != nil)
            clear("वि.सं "); dot(); textIs("short_form_full_stop_replaces_space", "वि.सं.")
            clear(); write("office"); dot(); press("Space"); textIs("full_stop_after_english", "office. ")
            clear("३"); dot(); textIs("full_stop_after_nepali_digit", "३.")
            clear("ok "); dot(); textIs("full_stop_after_english_space", "ok .")
            var afnai = InputSession(); _ = afnai.append("afnai")
            let top = afnai.candidates[0], other = afnai.candidates.first { $0 != top && $0 != "afnai" }!
            clear(); write("afnai"); press("Choose " + top); clear()
            write("afnai"); press("Show all \(afnai.candidates.count) suggestions")
            if let b = keyboard.candidatePanel.flatMap({ find("Choose " + other, in: $0) }) { b.sendActions(for: .touchUpInside) }
            clear(); write("afnai"); press("Space"); textIs("one_choice_does_not_replace_first", top + " ")
            write("afnai"); press("Show all \(afnai.candidates.count) suggestions")
            if let b = keyboard.candidatePanel.flatMap({ find("Choose " + other, in: $0) }) { b.sendActions(for: .touchUpInside) }
            clear(); write("afnai"); press("Space"); textIs("second_choice_comes_first", other + " ")
            clear(); write("afnai"); press("Show all \(afnai.candidates.count) suggestions")
            if let b = keyboard.candidatePanel.flatMap({ find("Choose " + top, in: $0) }) { b.sendActions(for: .touchUpInside) }
            clear(); write("afnai"); press("Space"); textIs("engine_choice_restores_first", top + " ")
            clear()
            if wasSymbols { press("Numbers and symbols") }
        }
        press("Letters")

        // Multi-touch
        clear(); var t1 = down("a"); let t2 = down("m"); up(t1); up(t2); textIs("overlapping_fingers_keep_both_letters", "am")
        clear(); t1 = down("k"); tap("h"); up(t1); textIs("late_release_not_repeated", "kh")
        clear(); tap("b"); t1 = down("c"); view.layoutIfNeeded(); up(t1); textIs("held_key_survives_suggestions", "bc")
        clear(); t1 = down("m"); let s1 = down("Space"); up(t1); up(s1); textIs("letter_then_space_overlap", first("m") + " ")
        clear()
        let gap = CGPoint(x: (rect(find("g")!).maxX + rect(find("h")!).minX) / 2 - 1, y: rect(find("g")!).midY)
        up(down(gap)); textIs("gap_between_keys_types_nearest", "g")
        clear(); up(down(CGPoint(x: 1, y: rect(find("a")!).midY))); textIs("edge_of_home_row_types_a", "a")
        clear(); up(down(CGPoint(x: rect(find("t")!).midX, y: rect(find("t")!).maxY + 4))); textIs("gap_between_rows_types_nearest", "t")
        clear(); t1 = down("e"); check("popup_shows_letter", popup() != nil && (popup()!.subviews.first as? UILabel)?.text == "e" && rect(popup()!).minY >= 0)
        up(t1); check("popup_hides", popup() == nil)
        clear(); t1 = down("w"); grid.touchesCancelled([t1], with: nil); textIs("cancelled_touch_types_nothing", "")

        // Shift and caps lock
        clear(); check("shift_off", find("Shift")?.accessibilityValue == "Off")
        tap("Shift"); check("shift_on", find("Shift")?.accessibilityValue == "On"); tap("N"); tap("a"); textIs("shift_types_one_capital", "Na")
        clear(); tap("Shift"); tap("Shift"); check("double_tap_caps_lock", find("Shift")?.accessibilityValue == "Caps lock")
        tap("N"); tap("A"); textIs("caps_lock_stays", "NA"); tap("Shift"); check("caps_lock_off", find("Shift")?.accessibilityValue == "Off")
        clear(); keyboard.testAutoCapitalization = .sentences; keyboard.textDidChange(nil)
        check("host_sentence_capitalization", find("Q") != nil)
        press("Shift"); check("shift_overrides_capitalization", find("q") != nil)
        clear(); keyboard.textDidChange(nil); press("M"); write("ero"); textIs("sentence_capitalizes_first_only", "Mero")
        press("Space"); textIs("capitalized_word_still_converts", "मेरो ")
        keyboard.testAutoCapitalization = UITextAutocapitalizationType.none

        // Double space
        clear(); write("ma"); press("Space"); press("Space"); textIs("double_space_nepali_full_stop", first("ma") + "। ")
        clear(); press("Typing mode"); press("Typing mode"); write("ok"); press("Space"); press("Space"); textIs("double_space_english_full_stop", "ok. ")
        check("language_english", find("Typing mode")?.accessibilityValue == "English")
        press("Delete"); press("Delete"); textIs("english_delete", "ok"); press("Typing mode")

        // Delete, stale suggestion, paging
        clear(); write("ma"); press("Delete"); textIs("delete_one_letter", "m"); press("Delete"); textIs("delete_whole_word", ""); check("composition_ended", !keyboard.testHasComposition)
        clear("ab"); press("Delete"); textIs("ordinary_delete", "a")
        clear(); write("ma")
        let suggestion = find("Choose म")
        _ = suggestion?.beginTracking(FakeTouch(.zero, in: view), with: nil)
        press("n"); suggestion?.sendActions(for: .touchUpInside); textIs("suggestion_changed_under_finger_ignored", "man")
        func shown() -> [String] { descendants(view).compactMap { $0 as? UIButton }.filter { !$0.isHidden && $0.accessibilityLabel?.hasPrefix("Choose ") == true }.compactMap(\.currentTitle) }
        let firstPage = shown()
        keyboard.testChangePage(by: 1); check("page_advances", shown() != firstPage && shown().first == firstPage.first)
        let paged = descendants(view).compactMap { $0 as? UIButton }.first { $0.accessibilityTraits.contains(.selected) && !$0.isHidden }
        check("paged_selection_visible", paged != nil); let pagedWord = paged?.currentTitle ?? "?"
        press("Space"); textIs("space_accepts_visible_paged_choice", pagedWord + " ")

        // Symbols
        clear(); press("Numbers and symbols"); press("1"); press("2"); press("More symbols"); press("#"); press("Basic symbols"); press("Letters"); press("Space")
        textIs("symbols_kept", "12# ")
        clear(); press("Numbers and symbols"); press("1"); press("Space"); check("space_returns_to_letters", find("q") != nil)
        clear(); press("Numbers and symbols"); size(380)
        let heldSpaceOnSymbols = down("Space"), overlappingSymbol = down("@")
        up(heldSpaceOnSymbols); up(overlappingSymbol)
        textIs("roman_overlapping_space_keeps_original_symbol", " @")
        check("roman_overlapping_space_returns_to_letters", find("q") != nil)
        press("Numbers and symbols"); press("More symbols"); check("symbols_fit_narrow", fits(320)); size(380); clear()
        press("Letters"); write("ma"); press("Numbers and symbols"); press("More symbols"); press("€"); textIs("non_ascii_symbol_accepts_word", first("ma") + "€"); press("Letters")

        // Host changes never lock the keyboard
        clear(); write("ma"); keyboard.textDidChange(text); write("n"); textIs("own_edit_echo_keeps_word", "man")
        check("echo_keeps_composition", keyboard.testHasComposition)
        text.selectedRange = NSRange(location: 0, length: 0); keyboard.textDidChange(text)
        check("caret_move_ends_word", !keyboard.testHasComposition); textIs("caret_move_keeps_text", "man")
        write("k"); check("typing_continues_after_caret_move", keyboard.testHasComposition && text.text == "kman")
        clear("x "); write("ma"); text.unmarkText(); text.selectedRange = NSRange(location: 0, length: 0)
        press("Space"); textIs("silent_caret_move_does_not_rewrite", " x ma")
        clear(); write("ma"); keyboard.viewWillDisappear(false); textIs("dismissal_keeps_roman", "ma"); check("dismissal_ends_word", !keyboard.testHasComposition)

        // Another field never receives the earlier word
        for (name, shared) in [("other_document", false), ("same_document", true)] {
            clear()
            let id = UUID(); keyboard.testEditor = ViewEditor(text, documentIdentifier: id); write("ma")
            let other = UITextView(frame: CGRect(x: 20, y: 270, width: 340, height: 50)); other.inputView = UIView()
            text.superview?.addSubview(other); other.text = "target"; other.becomeFirstResponder(); other.selectedRange = NSRange(location: 6, length: 0)
            let editor = ViewEditor(other, documentIdentifier: shared ? id : UUID()); keyboard.testEditor = editor
            press("Space")
            check(name + "_only_gets_space", other.text == "target "); check(name + "_old_text_kept", text.text == "ma"); check(name + "_no_marked_write", editor.markedWrites == 0)
            keyboard.testEditor = ViewEditor(text); other.removeFromSuperview(); text.becomeFirstResponder()
        }
        for label in ["Space", "Delete"] {
            clear(); write("ma")
            let secret = UITextView(frame: CGRect(x: 20, y: 270, width: 340, height: 50)); secret.inputView = UIView()
            text.superview?.addSubview(secret); secret.text = "secret"; secret.becomeFirstResponder(); secret.selectedRange = NSRange(location: 6, length: 0)
            let editor = ViewEditor(secret); keyboard.testEditor = editor; keyboard.testLiteralField = true
            press(label)
            check("protected_field_\(label)", secret.text == (label == "Space" ? "secret " : "secre") && editor.markedWrites == 0)
            keyboard.testLiteralField = false; keyboard.testEditor = ViewEditor(text); secret.removeFromSuperview(); text.becomeFirstResponder()
        }
        clear(); keyboard.testLiteralField = true; keyboard.textDidChange(nil); write("ma"); textIs("literal_field_types_letters", "ma")
        check("literal_disables_switch", find("Typing mode")?.isEnabled == false && mode()?.isEnabled == false && chip()?.isHidden == true); check("literal_no_suggestions", find("Choose ma") == nil)
        check("literal_hides_settings", find("Keyboard settings")?.isHidden == true); press("Keyboard settings"); check("literal_blocks_settings", keyboard.settingsPanel == nil)
        keyboard.testLiteralField = false; keyboard.textDidChange(nil)
        check("url_trait_is_literal", KeyboardViewController.requiresLiteralInput(secure: false, content: nil, keyboard: .URL))
        check("email_trait_is_literal", KeyboardViewController.requiresLiteralInput(secure: false, content: nil, keyboard: .emailAddress))
        check("secure_trait_is_literal", KeyboardViewController.requiresLiteralInput(secure: true, content: nil, keyboard: .default))
        check("normal_trait_allows_nepali", !KeyboardViewController.requiresLiteralInput(secure: false, content: nil, keyboard: .default))
        check("app_roman_box_is_literal", KeyboardViewController.requiresLiteralInput(secure: false, content: UITextContentType(rawValue: "app.neptype.roman-input"), keyboard: .default))
        check("other_content_type_allows_nepali", !KeyboardViewController.requiresLiteralInput(secure: false, content: .name, keyboard: .default))

        // Suggestions for a finished word
        func wait(_ seconds: Double = 0.5) { RunLoop.main.run(until: Date().addingTimeInterval(seconds)) }
        // Waits until the keyboard has finished, so a slow machine does not fail the check; gives up after a few seconds.
        func waitUntil(_ timeout: Double = 4, _ done: () -> Bool) {
            let end = Date().addingTimeInterval(timeout)
            while !done() && Date() < end { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }
        }
        func caret(_ position: Int) { text.selectedRange = NSRange(location: position, length: 0); keyboard.textDidChange(text) }
        clear("mero namaste ramro"); caret(8)
        check("caret_roman_offers_spelling", find("Choose नमस्ते") != nil && find("Choose namaste")?.accessibilityTraits.contains(.selected) == true)
        press("Choose नमस्ते"); waitUntil { text.text == "mero नमस्ते ramro" }; textIs("caret_roman_replaced", "mero नमस्ते ramro")
        check("caret_after_replacement", text.selectedRange.location == ("mero नमस्ते" as NSString).length)
        clear("घर पनि छ"); caret(5); check("caret_nepali_offers_other", find("Choose पानी") != nil)
        press("Choose पानी"); waitUntil { text.text == "घर पानी छ" }; textIs("caret_nepali_replaced", "घर पानी छ")
        // A chevron tap while the chosen word is still being written opens the list once it is done (#223).
        do {
            func chevron() -> UIButton? { descendants(view).first { $0.accessibilityIdentifier == "all-suggestions-button" } as? UIButton }
            clear("घर पनि छ"); caret(5)
            check("chevron_tap_during_replacement_visible", chevron()?.isHidden == false)
            press("Choose पानी"); chevron()?.sendActions(for: .touchUpInside)
            check("chevron_tap_during_replacement_not_dropped_early", keyboard.candidatePanel == nil)
            waitUntil { text.text == "घर पानी छ" && keyboard.candidatePanel != nil }
            check("chevron_tap_during_replacement_opens_list", text.text == "घर पानी छ" && keyboard.candidatePanel != nil)
            if keyboard.candidatePanel != nil { press("Hide all suggestions") }
            clear("घर पनि छ"); caret(5)
            press("Choose पानी"); chevron()?.sendActions(for: .touchUpInside); chevron()?.sendActions(for: .touchUpInside)
            waitUntil { text.text == "घर पानी छ" }; wait(0.2)
            check("chevron_double_tap_during_replacement_cancels", keyboard.candidatePanel == nil)
        }
        for (original, choice) in [("कम", "काम"), ("पनि", "पानी")] {
            clear(original); caret((original as NSString).length); press("Choose " + choice); waitUntil { text.text == choice }; textIs("caret_whole_document_" + choice, choice)
        }
        clear(); write("namaste"); press("Space"); caret(3); check("caret_typed_word_offers_roman", find("Choose namaste") != nil)
        press("Choose namaste"); waitUntil { text.text == "namaste " }; textIs("caret_typed_word_back_to_roman", "namaste ")
        clear("ab  cd"); caret(3); check("caret_between_words_shows_nothing", find("Choose ab") == nil && find("Choose cd") == nil)
        clear("mero"); caret(2); text.selectedRange = NSRange(location: 0, length: 4); keyboard.textDidChange(text); check("selection_shows_nothing", find("Choose मेरो") == nil)
        clear("mero ghar"); caret(2); let staleChoice = find("Choose मेरो"); _ = staleChoice?.beginTracking(FakeTouch(.zero, in: view), with: nil); text.selectedRange = NSRange(location: 7, length: 0); keyboard.textDidChange(text); staleChoice?.sendActions(for: .touchUpInside); wait(); textIs("caret_moved_before_tap_changes_nothing", "mero ghar")
        clear("namaste"); caret(3); keyboard.testLiteralField = true; keyboard.textDidChange(nil); check("caret_literal_shows_nothing", find("Choose नमस्ते") == nil); keyboard.testLiteralField = false; keyboard.textDidChange(nil)
        clear("ghar namaste. ramro"); caret(7); press("Choose नमस्ते"); press("x"); press("Space"); waitUntil { text.text == "ghar नमस्ते. ramro" }; textIs("keys_wait_for_replacement", "ghar नमस्ते. ramro")
        clear("mero"); caret(4); press("o"); waitUntil { text.text == "meroo" && keyboard.testHasComposition }; check("typing_after_word_still_composes", keyboard.testHasComposition); textIs("typing_after_word_keeps_letters", "meroo")

        // Correcting a letter in a finished word converts the whole word (issue 85)
        func marked() -> String { text.markedTextRange.flatMap { text.text(in: $0) } ?? "" }
        clear("ma mail"); caret(7); press("e"); waitUntil { marked() == "maile" && find("Choose मैले") != nil }
        check("correct_marks_whole_word", marked() == "maile"); check("correct_suggests_whole_word", find("Choose मैले") != nil)
        press("Choose मैले"); textIs("correct_replaces_whole_word", "ma मैले ")
        clear("male gare"); caret(2); press("i"); waitUntil { marked() == "maile" }
        check("correct_middle_keeps_caret", marked() == "maile" && text.selectedRange.location == 3)
        press("i"); textIs("correct_middle_next_letter", "maiile gare"); press("Delete"); textIs("correct_middle_delete", "maile gare")
        press("Choose मैले"); textIs("correct_middle_replaced", "मैले gare")
        clear("मले गरे"); caret(1); press("i"); waitUntil { marked() == "maile" }; check("correct_nepali_word", marked() == "maile"); press("Space"); textIs("correct_nepali_space_accepts", "मैले गरे")
        clear("मैल"); caret(3); press("e"); wait(); press("Space"); textIs("correct_nepali_end", "मैले ")
        clear("घर"); caret(2); press("m"); press("a"); press("Space"); wait(); textIs("keys_wait_for_corrected_word", "घरमा ")
        clear("कम"); caret(2); press("m"); wait(); press("a"); press("Space"); textIs("correct_keeps_nepali_spelling", "कममा ")
        clear("male"); caret(2); press("i"); wait(); press("Numbers and symbols"); press(","); textIs("correct_punctuation_finishes_word", "मैले,"); press("Letters")
        clear("ghar"); caret(0); write("mero"); press("Space"); textIs("new_word_before_word", "मेरो ghar")
        clear("x aile"); caret(2); press("m"); check("first_letter_offers_whole_word", find("Choose मैले") != nil)
        press("Choose मैले"); waitUntil { text.text == "x मैले" }; textIs("first_letter_joins_word", "x मैले")
        clear("me@gmil.com"); caret(5); press("a"); wait(); textIs("correct_email_types_letter", "me@gmail.com"); check("correct_email_not_converted", !keyboard.testHasComposition)
        clear("ma "); caret(3); press("e"); check("after_space_starts_new_word", marked() == "e")
        clear("male x"); caret(2); press("i"); text.selectedRange = NSRange(location: 6, length: 0); wait(0.8); check("caret_moved_during_correction_keeps_word", text.text.contains("male"))

        // Whole words offered before they are fully typed (#122)
        do {
            let predictionRow = descendants(view).first { $0.accessibilityIdentifier == "prediction-row" }!
            func completion() -> UIButton? { descendants(predictionRow).compactMap { $0 as? UIButton }.first { !$0.isHidden && $0.accessibilityLabel?.hasPrefix("Complete as ") == true } }
            func offered(_ letters: String) -> [String] { Transliterator().completions(for: letters, language: .nepali) }
            func bar() -> [String] { descendants(predictionRow).compactMap { $0 as? UIButton }.filter { !$0.isHidden && ["Choose ", "Complete as "].contains(where: ($0.accessibilityLabel ?? "").hasPrefix) }.compactMap(\.currentTitle) }
            let spellingKeys = [KeyboardViewController.spellingsKey, KeyboardViewController.pendingSpellingsKey]
            func savedSpellings() -> [NSDictionary] { spellingKeys.map { (UserDefaults.standard.dictionary(forKey: $0) ?? [:]) as NSDictionary } }
            let savedBefore = savedSpellings()
            func selectedButton() -> UIButton? {
                descendants(predictionRow).compactMap { $0 as? UIButton }.first { !$0.isHidden && $0.accessibilityTraits.contains(.selected) }
            }
            let predictionsStack = predictionRow.subviews.compactMap { $0 as? UIStackView }.first ?? predictionRow
            func selectedCentred() -> Bool {
                view.layoutIfNeeded()
                guard let button = selectedButton() else { return false }
                return abs(rect(button).midX - rect(predictionsStack).midX) < 1.5
            }
            func dividersHidden() -> [Bool] {
                descendants(predictionRow).filter { $0.accessibilityIdentifier == "suggestion-divider" }.map(\.isHidden)
            }
            func expectedDividers(_ visible: Int) -> [Bool] {
                visible >= 3 ? [false, false] : visible == 2 ? [false, true] : [true, true]
            }
            clear(); press("Shift"); press("N")
            check("first_letter_selected_word", selectedButton()?.accessibilityLabel == "Choose N")
            check("first_letter_selected_centred", selectedCentred())
            check("first_letter_offers_alternatives", bar().count == 3)
            check("dividers_show_between_three_choices", dividersHidden() == expectedDividers(bar().count))
            clear(); write("namas")
            check("word_selected_centred", selectedButton()?.accessibilityLabel == "Choose " + first("namas") && selectedCentred())
            check("dividers_follow_visible_choices", dividersHidden() == expectedDividers(bar().count))
            wait(0.2); check("dividers_follow_completion", dividersHidden() == expectedDividers(bar().count))
            clear()
            // Every bar keeps its highlighted word in the middle, not only while typing (#188).
            func selected() -> String? { selectedButton()?.accessibilityLabel }
            clear("mero namaste ramro"); caret(8)
            check("caret_roman_selected_centred", selected() == "Choose namaste" && selectedCentred())
            clear("घर पनि छ"); caret(5)
            check("caret_word_selected_centred", selected() == "Choose पनि" && selectedCentred())
            keyboard.testChangePage(by: 1)
            check("caret_word_stays_centred_on_next_page", selected() == "Choose पनि" && selectedCentred())
            clear(); write("ghar"); press("Space"); press("Numbers and symbols"); press("."); press("Letters")
            check("full_stop_selected_centred", selected() == "Choose ।" && selectedCentred())
            check("full_stop_choices_order", bar() == [".", "।"] && dividersHidden() == expectedDividers(2))
            clear("मेरो "); write("namas"); wait(0.2); completion()?.sendActions(for: .touchUpInside)
            check("undo_row_selected_centred", selected() == "Choose नमस्ते" && selectedCentred())
            check("undo_row_typed_word_left", bar().first == "“namas”")
            clear()
            for (letters, word) in [("namas", "नमस्ते"), ("dhany", "धन्यवाद"), ("bho", "भोलि"), ("pari", "परिवार")] {
                check("completion_offered_\(letters)", offered(letters).contains(word))
                clear(); write(letters)
                let spellings = bar(); wait(0.2)
                let best = offered(letters).first ?? "?"
                check("completion_third_slot_\(letters)", bar() == Array(spellings.prefix(2)) + [best])
                keyboard.testChangePage(by: 1); check("completion_moves_spelling_to_next_page_\(letters)", bar().dropFirst().first == spellings.last); keyboard.testChangePage(by: -1)
                if let button = completion() { button.sendActions(for: .touchUpInside) }
                textIs("completion_tap_writes_word_and_space_\(letters)", best + " ")
                press("Space"); textIs("completion_space_not_doubled_\(letters)", best + " ")
            }
            check("completions_not_saved_as_spellings", savedSpellings() == savedBefore)
            clear(); write("namas"); wait(0.2); let all = descendants(view).first { $0.accessibilityIdentifier == "all-suggestions-button" } as? UIButton
            all?.sendActions(for: .touchUpInside)
            check("completions_last_in_all_suggestions", keyboard.candidatePanel?.values.suffix(offered("namas").count) == offered("namas")[...])
            if let button = keyboard.candidatePanel.flatMap({ find("Complete as नमस्ते", in: $0) }) { button.sendActions(for: .touchUpInside) }
            textIs("completion_chosen_from_all_suggestions", "नमस्ते ")
            // Only a tap writes one.
            clear(); write("namas"); wait(0.2); press("Space"); textIs("space_never_writes_completion", first("namas") + " ")
            clear(); write("namas"); wait(0.2); press("Return"); textIs("return_never_writes_completion", first("namas") + "\n")
            clear(); write("namas"); wait(0.2); press("Numbers and symbols"); press(","); press("Space"); textIs("punctuation_never_writes_completion", first("namas") + ", ")
            // A wrong tap, with the space and after deleting it.
            for deleted in [false, true] {
                let n = deleted ? "_without_space" : ""
                clear("मेरो "); write("namas"); wait(0.2); completion()?.sendActions(for: .touchUpInside)
                if deleted { press("Delete") }
                check("typed_letters_stay_on_offer" + n, find("Choose namas") != nil)
                press("Choose namas"); wait(); textIs("typed_letters_come_back" + n, "मेरो namas"); check("typed_letters_compose_again" + n, marked() == "namas")
                press("t"); press("e"); press("Space"); textIs("typing_goes_on_after_undo" + n, "मेरो नमस्ते ")
            }
            clear(); write("namas"); wait(0.2); completion()?.sendActions(for: .touchUpInside); press("Choose namas"); press("t"); press("e"); wait(); textIs("keys_wait_for_typed_letters", "namaste")
            clear(); write("namas"); wait(0.2); completion()?.sendActions(for: .touchUpInside); write("ma"); press("Space"); check("typed_letters_gone_after_next_word", find("Choose namas") == nil)
            clear("घर ram"); caret(0); write("namas"); wait(0.2); check("no_completion_before_a_word", completion() == nil)
            clear("नमस"); press("t"); wait(0.5); check("no_completion_while_editing_a_word", keyboard.testHasComposition && completion() == nil)
            clear("namt"); caret(3); press("a"); wait(0.5); check("no_completion_inside_a_word", keyboard.testHasComposition && completion() == nil)
            // A letter typed against a completed word keeps the whole word.
            clear(); write("pari"); wait(0.2); let family = offered("pari").first ?? ""; completion()?.sendActions(for: .touchUpInside); press("Delete"); press("k"); press("o"); wait(); press("Space")
            textIs("letter_after_completed_word_keeps_it", family + "को ")
            // Nothing in protected fields or in English.
            clear(); keyboard.testLiteralField = true; keyboard.textDidChange(nil); write("namas"); wait(0.2); check("no_completion_in_literal_field", completion() == nil); textIs("literal_field_keeps_letters", "namas")
            keyboard.testLiteralField = false; keyboard.textDidChange(nil)
            clear(); press("Typing mode"); write("namas"); wait(0.2); check("completion_in_all_nepali", completion() != nil); clear()
            press("Typing mode"); write("namas"); wait(0.2); check("no_completion_in_english", completion() == nil); clear(); press("Typing mode")
            // English mode: words for the word before the caret. Nothing changes until a tap.
            func choices() -> [String] { descendants(predictionRow).compactMap { $0 as? UIButton }.filter { !$0.isHidden }.compactMap { $0.accessibilityLabel }.filter { $0.hasPrefix("Choose ") } }
            // The host field turns autocorrection off, which hides suggestions as Apple's keyboard does.
            press("Typing mode"); press("Typing mode"); write("teh"); check("english_nothing_without_autocorrection", choices().isEmpty)
            keyboard.testAutocorrection = .default
            check("english_mode_for_suggestions", find("Typing mode")?.accessibilityValue == "English")
            clear(); write("teh"); check("english_offers_typed_word_and_fix", choices().prefix(2) == ["Choose the", "Choose teh"])
            check("english_typed_word_selected_centred", selected() == "Choose teh" && selectedCentred())
            press("Space"); textIs("english_space_keeps_typed_word", "teh ")
            clear(); write("teh"); press("Choose the"); wait(); textIs("english_tap_replaces_word", "the ")
            check("english_typed_word_stays_on_offer", find("Choose teh") != nil)
            press("Choose teh"); wait(); textIs("english_wrong_tap_undone", "teh")
            check("english_suggestions_after_undo", find("Choose the") != nil)
            press("Choose teh"); textIs("english_typed_word_tap_adds_space", "teh ")
            clear(); write("dont"); press("Choose don't"); wait(); press("Numbers and symbols"); press("."); press("Letters")
            textIs("english_stop_replaces_automatic_space", "don't.")
            clear(); write("goi"); press("Choose going"); wait(); write("hom"); check("english_next_word_offered", find("Choose home") != nil)
            clear("see you tomo"); check("english_word_before_caret", find("Choose tomorrow") != nil)
            clear("hello"); caret(2); check("english_nothing_inside_word", choices().isEmpty)
            clear("me@exa"); check("english_nothing_in_email_text", choices().isEmpty)
            clear("https://nep"); check("english_nothing_in_link", choices().isEmpty)
            clear(); keyboard.testLiteralField = true; keyboard.textDidChange(nil); write("teh"); check("english_nothing_in_literal_field", choices().isEmpty)
            keyboard.testLiteralField = false; keyboard.textDidChange(nil)
            keyboard.testAutocorrection = nil
            clear(); press("Typing mode"); check("english_back_to_nepali_en", find("Typing mode")?.accessibilityValue == "Nepali + EN")
            // An answer for older letters is dropped.
            clear(); write("namas"); press("Delete"); press("Delete"); press("Delete"); press("Delete"); wait(0.2); check("late_completion_dropped", completion() == nil)
            // A country or an animal suggests its emoji, which takes the place of the word (issue 105).
            func emojiShown() -> String? { descendants(keyboard.view).compactMap { $0 as? UIButton }.first { $0.accessibilityIdentifier == "emoji-suggestion" && !$0.isHidden }?.currentTitle }
            clear(); write("kukur"); wait(0.2); check("emoji_suggested", emojiShown() == "🐶" && find("Choose कुकुर") != nil)
            press("Replace with emoji 🐶"); wait(); textIs("emoji_replaces_word", "🐶 ")
            press("Choose kukur"); wait(); textIs("emoji_typed_letters_come_back", "kukur")
            clear(); write("nepal"); wait(0.2); check("emoji_flag_suggested", emojiShown() == "🇳🇵"); press("Space"); textIs("space_never_writes_emoji", "नेपाल ")
            clear(); write("namaste"); wait(0.2); check("emoji_greeting_suggested", emojiShown() == "🙏")
            // With only two suggestions the emoji takes the empty third cell instead of its spot by the chevron.
            let emojiButton = descendants(keyboard.view).compactMap { $0 as? UIButton }.first { $0.accessibilityIdentifier == "emoji-suggestion" && !$0.isHidden }
            check("emoji_in_empty_last_cell", emojiButton?.superview?.accessibilityIdentifier != "prediction-row" && emojiButton?.superview != nil)
            clear(); write("ghar"); wait(0.2); check("no_emoji_for_other_words", emojiShown() == nil)
            // Only the word Space would write is looked up: chin writes छिन, not चीन.
            clear(); write("chin"); wait(0.2); check("no_emoji_from_later_spellings", emojiShown() == nil)
            clear(); keyboard.testLiteralField = true; keyboard.textDidChange(nil); write("kukur"); wait(0.2); check("no_emoji_in_literal_field", emojiShown() == nil)
            keyboard.testLiteralField = false; keyboard.textDidChange(nil); clear()
            clear(); write("namas"); wait(0.2); size(440); capture("neptype-native-keyboard-completion.png")
            keyboard.overrideUserInterfaceStyle = .light; capture("neptype-native-keyboard-completion-light.png"); keyboard.overrideUserInterfaceStyle = .unspecified; size(380)
            clear()
            check("typed_part_ends_at_whole_letter", Completions.typedPart(of: "नमस्ते", spellings: ["नमस", "नमास"]) == "नम" && Completions.typedPart(of: "नमस्ते", spellings: ["नमस्त"]) == "नम" && Completions.typedPart(of: "परिवार", spellings: ["परि"]) == "परि")
            check("centred_suggestion_moves_selected_word", Completions.centered(["N", "न", "न्"], selected: "N") == ["न", "N", "न्"])
            check("centred_suggestion_keeps_selected_word", Completions.centered(["namas", "नमस", "नमस्ते"], selected: "नमस") == ["namas", "नमस", "नमस्ते"])
            check("centred_suggestion_handles_duplicates", Completions.centered(["a", "N", "N", "c"], selected: "N") == ["a", "N", "c"])
            check("centred_suggestion_handles_small_and_absent", Completions.centered(["N"], selected: "N") == ["N"] && Completions.centered(["a", "b"], selected: "missing") == ["a", "b"] && Completions.centered([], selected: "N").isEmpty)
            check("centred_suggestion_moves_later_selection", Completions.centered(["a", "c", "N"], selected: "N") == ["a", "N", "c"])
            check("prediction_slots_centre_single_suggestion", Completions.valueIndex(at: 0, count: 1) == nil && Completions.valueIndex(at: 1, count: 1) == 0 && Completions.valueIndex(at: 2, count: 1) == nil && Completions.valueIndex(at: 0, count: 2) == 0 && Completions.valueIndex(at: 1, count: 2) == 1 && Completions.valueIndex(at: 2, count: 2) == nil)
            let tap = TappedCompletion(value: "नमस्ते", typed: "namas")
            check("typed_letters_only_beside_word", tap.written(before: "मेरो नमस्ते ", after: "") == "नमस्ते " && tap.written(before: "नमस्ते", after: "।") == "नमस्ते" && tap.written(before: "कनमस्ते ", after: nil) == nil && tap.written(before: "नमस्ते", after: "हरू") == nil && tap.written(before: "नमस्ते घर", after: nil) == nil)
        }

        // Hold Space to move the cursor
        clear("नमस्ते ab"); caret(9)
        let hold = down("Space")
        RunLoop.main.run(until: Date().addingTimeInterval(0.6))
        let start = hold.point
        hold.point = CGPoint(x: start.x - 19, y: start.y); grid.touchesMoved([hold], with: nil); wait(0.15)
        check("hold_space_moves_left", text.selectedRange.location == 7)
        hold.point = CGPoint(x: start.x - 28, y: start.y); grid.touchesMoved([hold], with: nil); wait(0.15)
        hold.point = CGPoint(x: start.x - 37, y: start.y); grid.touchesMoved([hold], with: nil); wait(0.15)
        check("hold_space_crosses_nepali", text.selectedRange.location < 6 && text.selectedRange.location > 0)
        tap("q"); up(hold); textIs("hold_space_types_nothing", "नमस्ते ab")
        check("hold_space_restores_keys", find("q")?.titleLabel?.alpha == 1)
        clear(); write("ma"); tap("Space"); textIs("quick_space_still_types", first("ma") + " ")
        clear(); write("ma"); let composeHold = down("Space"); RunLoop.main.run(until: Date().addingTimeInterval(0.6)); up(composeHold); textIs("hold_space_finishes_word", first("ma"))

        clear("नमस्ते abcdefgh"); caret(("नमस्ते abcdefgh" as NSString).length)
        let flick = down("Space"); wait(0.6); let flickX = flick.point.x
        for x in stride(from: 9, through: 81, by: 9) { flick.point.x = flickX - CGFloat(x); grid.touchesMoved([flick], with: nil) }
        up(flick); wait(0.2); check("quick_slide_moves_all_the_way", text.selectedRange.location == ("नमस्ते" as NSString).length)

        // Hold Space and slide up or down to change line
        func slide(_ points: [CGPoint]) {
            let finger = down("Space"); wait(0.6)
            let origin = finger.point
            for point in points { finger.point = CGPoint(x: origin.x + point.x, y: origin.y + point.y); grid.touchesMoved([finger], with: nil); wait(0.2) }
            up(finger)
        }
        let lines = "नमस्ते साथी\nab\n\nOk. मेरो नाम 🙂 हो। राम"
        func line() -> Int { (text.text as NSString).substring(to: text.selectedRange.location).filter { $0 == "\n" }.count }
        func atLetter() -> Bool { text.text.indices.contains { $0.utf16Offset(in: text.text) == text.selectedRange.location } || text.selectedRange.location == (text.text as NSString).length }
        func slideLines(_ count: Int) { slide([CGPoint(x: 0, y: CGFloat(count) * 27)]); wait(0.3 * Double(abs(count))) }
        let end = (lines as NSString).length
        let usualEditor = keyboard.testEditor
        for (name, short, letters) in [("", false, false), ("_messages", true, false), ("_safari", true, true), ("_web_full_context", false, true)] {
            let host = ViewEditor(text); host.shortContext = short; host.sentenceBefore = name == "_messages"; host.countsLetters = letters
            keyboard.testEditor = host
            clear(lines); caret(end)
            slideLines(-1); check("slide_up_to_empty_line" + name, line() == 2)
            slideLines(-1); check("slide_up_reaches_line_above" + name, line() == 1 && atLetter())
            slideLines(-3); check("slide_up_past_first_line_goes_to_start" + name, text.selectedRange.location == 0)
            slideLines(1); check("slide_down_reaches_line_below" + name, line() == 1 && text.selectedRange.location == 12)
            slideLines(2); check("slide_down_crosses_empty_line" + name, line() == 3 && atLetter())
            slideLines(1); check("slide_down_past_last_line_goes_to_end" + name, text.selectedRange.location == end)
            slide([CGPoint(x: 0, y: -80), CGPoint(x: 0, y: -80), CGPoint(x: 0, y: -80), CGPoint(x: 0, y: -80), CGPoint(x: 0, y: 1), CGPoint(x: 0, y: 1), CGPoint(x: 0, y: 1), CGPoint(x: 0, y: 1)])
            check("slide_keeps_column_across_short_lines" + name, line() == 3 && abs(text.selectedRange.location - end) <= 2 && atLetter())
            caret(("नमस्ते" as NSString).length); slide([CGPoint(x: 20, y: 15)]); check("sideways_drift_keeps_line" + name, line() == 0 && text.selectedRange.location > ("नमस्ते" as NSString).length)
            caret(("नमस्ते साथी" as NSString).length); slide([CGPoint(x: 19, y: 0)]); check("slide_right_crosses_line_break" + name, text.selectedRange.location == ("नमस्ते साथी\na" as NSString).length)
            slide([CGPoint(x: -28, y: 0)]); wait(0.3); check("slide_left_crosses_line_break" + name, text.selectedRange.location == ("नमस्ते सा" as NSString).length)
            check("slides_change_no_text" + name, text.text == lines)
        }
        for word in ["नमस्ते", "गर्छु", "🙂👋🏽", "हाहाहाहा", "ab"] {
            for (name, letters) in [("", false), ("_web", true)] {
                let host = ViewEditor(text); host.shortContext = true; host.countsLetters = letters; keyboard.testEditor = host
                clear("क " + word + " ख"); caret(("क " + word as NSString).length); slide([CGPoint(x: -9 * word.count - 1, y: 0)]); wait(0.3)
                check("slide_left_over_" + word + name, text.selectedRange.location == 2)
                keyboard.testEditor = { let fresh = ViewEditor(text); fresh.shortContext = true; fresh.countsLetters = letters; return fresh }()
                slide([CGPoint(x: 9 * word.count + 1, y: 0)]); wait(0.3)
                check("slide_right_over_" + word + name, text.selectedRange.location == ("क " + word as NSString).length)
            }
        }
        // Learning how an app counts must also work on the only letter of a line.
        let single = ViewEditor(text); single.shortContext = true; single.sentenceBefore = true; keyboard.testEditor = single
        clear("नमस्ते साथी\nमा"); caret(("नमस्ते साथी\nमा" as NSString).length)
        slide([CGPoint(x: -10, y: 0)]); wait(0.3); check("slide_left_over_only_letter_of_line", text.selectedRange.location == 12)
        slide([CGPoint(x: -19, y: 0)]); wait(0.3); check("slide_left_after_line_start_probe", text.selectedRange.location == 9)
        keyboard.testEditor = usualEditor
        var lands = true
        for position in lines.indices.map({ $0.utf16Offset(in: lines) }) {
            for direction in [-1, 1] {
                var move = LineMove(direction, column: nil, width: 300), at = position
                while !move.finished {
                    let hop = move.next(before: (lines as NSString).substring(to: at), after: (lines as NSString).substring(from: at), readable: true)
                    at = min(max(0, at + hop.text.utf16.count * hop.direction), end)
                }
                if at != end, !lines.indices.contains(where: { $0.utf16Offset(in: lines) == at }) { lands = false }
            }
        }
        check("line_move_lands_between_letters", lands)
        let paragraph = String(repeating: "मेरो नाम राम हो ", count: 12)
        let half = (paragraph as NSString).length / 2
        var wrapped = LineMove(-1, column: nil, width: 300)
        let wrappedHop = wrapped.next(before: (paragraph as NSString).substring(to: half), after: (paragraph as NSString).substring(from: half), readable: true)
        check("wrapped_paragraph_moves_one_line", wrapped.finished && wrappedHop.direction < 0 && (16...70).contains(wrappedHop.text.utf16.count))
        (keyboard.testEditor as? ViewEditor)?.hideContext = true
        clear("नमस्ते"); caret(6); slideLines(-1); check("slide_line_without_context_stays", text.selectedRange.location == 6)
        (keyboard.testEditor as? ViewEditor)?.hideContext = false

        // Emoji
        UserDefaults.standard.removeObject(forKey: "neptype.keyboard.recentEmoji"); UserDefaults.standard.removeObject(forKey: "neptype.keyboard.emojiTones")
        clear(); size(390)
        func emojiGrid() -> UICollectionView? { keyboard.emojiPanel.flatMap { panel in descendants(panel).compactMap { $0 as? UICollectionView }.first } }
        func pick(_ emoji: String) {
            guard let grid = emojiGrid(), let path = keyboard.emojiPanel?.indexPath(showing: emoji) else { results["missing_emoji_" + emoji] = false; return }
            grid.delegate?.collectionView?(grid, didSelectItemAt: path)
        }
        tap("Emoji"); size(390)
        check("emoji_panel_opens_full_size", keyboard.emojiPanel?.frame == view.bounds && grid.isHidden)
        check("emoji_no_recents_at_first", find("Recent", in: keyboard.emojiPanel!) == nil)
        check("emoji_grid_filled", (emojiGrid()?.visibleCells.count ?? 0) >= 30)
        capture("neptype-native-keyboard-emoji.png")
        pick("😀"); textIs("emoji_inserted", "😀")
        press("Flags"); size(390); check("flags_start_with_nepal", emojiGrid()?.visibleCells.contains { $0.accessibilityLabel == "🇳🇵" } == true)
        pick("🇳🇵"); textIs("flag_inserted", "😀🇳🇵")
        find("Delete", in: keyboard.emojiPanel!)?.sendActions(for: .touchDown); find("Delete", in: keyboard.emojiPanel!)?.sendActions(for: .touchUpInside)
        textIs("emoji_delete_removes_whole_flag", "😀")
        press("People"); size(390)
        keyboard.emojiPanel?.showTones(at: IndexPath(item: 0, section: 1)); check("skin_tones_offered", find("👋🏽") != nil)
        press("👋🏽"); textIs("skin_tone_inserted", "😀👋🏽")
        pick("👋🏽"); textIs("skin_tone_remembered", "😀👋🏽👋🏽")
        keyboard.emojiPanel?.showTones(at: IndexPath(item: 0, section: 0)); check("no_tones_for_smileys", find("😀🏽") == nil)
        press("Letters"); check("emoji_returns_to_letters", keyboard.emojiPanel == nil && !grid.isHidden && find("q") != nil)
        check("tone_after_presentation_selector", EmojiMemory.applying(tone: 1, to: "☝️") == "☝🏻" && EmojiMemory.applying(tone: 3, to: "👩‍❤️‍👨") == "👩🏽‍❤️‍👨🏽")
        clear(); write("maya"); tap("Emoji"); size(390); check("recents_shown", find("Recent") != nil); pick("❤️")
        textIs("emoji_accepts_word_first", first("maya") + "❤️"); press("Letters"); write("ma"); press("Space"); textIs("typing_after_emoji", first("maya") + "❤️" + first("ma") + " ")
        tap("Emoji"); keyboard.didReceiveMemoryWarning(); check("memory_warning_closes_emoji", keyboard.emojiPanel == nil && !grid.isHidden)
        tap("Emoji"); check("emoji_fits_narrow", fits(320)); check("emoji_fits_landscape", fits(800)); size(390)
        keyboard.testLiteralField = true; keyboard.textDidChange(nil); check("literal_field_closes_emoji", keyboard.emojiPanel == nil && find("Emoji")?.isEnabled == false)
        tap("Emoji"); check("literal_field_blocks_emoji", keyboard.emojiPanel == nil); keyboard.testLiteralField = false; keyboard.textDidChange(nil)
        let opening = DispatchTime.now().uptimeNanoseconds; tap("Emoji"); size(390); CATransaction.flush()
        metrics["emoji_open_ms"] = Double(DispatchTime.now().uptimeNanoseconds - opening) / 1e6; press("Letters")
        check("emoji_key_layout", rect(find("Emoji")!).width >= 38 && rect(find("Emoji")!).minX > rect(find("Numbers and symbols")!).maxX)
        size(380)

        // Cursor controls
        clear("ab"); press("Typing mode"); press("Typing mode"); keyboard.testMoveCursor(-1); press("x"); keyboard.testMoveCursor(1); press("y"); textIs("cursor_moves", "axby")
        clear("a🙂b"); keyboard.testMoveCursor(-1); keyboard.testMoveCursor(-1); press("x"); textIs("cursor_crosses_emoji", "ax🙂b")
        clear("aकिब"); keyboard.testMoveCursor(-1); keyboard.testMoveCursor(-1); press("x"); textIs("cursor_crosses_devanagari", "axकिब")
        (keyboard.testEditor as? ViewEditor)?.hideContext = true
        let before = text.selectedRange; keyboard.testMoveCursor(-1); check("cursor_without_context_stays", text.selectedRange == before)
        (keyboard.testEditor as? ViewEditor)?.hideContext = false
        press("Typing mode")
        write("ma"); let caret = text.selectedRange; keyboard.testMoveCursor(-1)
        check("cursor_stays_in_word", text.selectedRange == caret && keyboard.testHasComposition)

        // All Nepali
        func mode(in root: UIView = keyboard.view) -> UIButton? { descendants(root).first { $0.accessibilityIdentifier == "typing-mode" } as? UIButton }
        func chip() -> UIButton? { descendants(keyboard.view).first { $0.accessibilityIdentifier == "typing-mode-chip" } as? UIButton }
        func notice() -> UIButton? { descendants(keyboard.view).first { $0.accessibilityIdentifier == "mode-notice" } as? UIButton }
        func language(in root: UIView = keyboard.view) -> String? { find("Typing mode", in: root)?.accessibilityValue }
        clear(); check("mode_starts_nepali_en", mode()?.accessibilityValue == "Nepali + EN" && !(mode()?.isHidden ?? true))
        check("mode_and_gear_shown", mode()?.isUserInteractionEnabled == true && find("Keyboard settings")?.isHidden == false)
        let fresh = KeyboardViewController(); fresh.loadViewIfNeeded()
        check("no_dividers_behind_mode", descendants(fresh.view).filter { $0.accessibilityIdentifier == "suggestion-divider" }.map(\.isHidden) == [true, true])
        check("mode_centred", abs(rect(mode()!).midX - view.bounds.midX) < 1)
        press("Typing mode")
        check("all_nepali_named_in_bar", mode()?.accessibilityValue == "All Nepali")
        var session = InputSession(); session.setLanguage(.allNepali); _ = session.append("office")
        write("office"); check("mode_hidden_while_suggesting", mode()?.isHidden == true && find("Keyboard settings")?.isHidden == true)
        press("Keyboard settings"); check("settings_wait_for_the_word", keyboard.settingsPanel == nil && keyboard.testHasComposition)
        press("Space"); textIs("all_nepali_space", (session.candidates.first ?? "") + " ")
        // While there are suggestions, the short mode name and ⇄ stay at the start of the bar (#194).
        clear(); write("ma")
        check("chip_shows_while_typing", chip()?.isHidden == false && chip()?.currentTitle == "ने" && chip()?.currentImage != nil && chip()?.isEnabled == true)
        chip()?.sendActions(for: .touchUpInside); textIs("chip_keeps_the_word", "म")
        check("chip_switches_mode", mode()?.accessibilityValue == "English" && notice()?.currentTitle == "English" && notice()?.alpha == 1)
        let hostAutocorrection = keyboard.testAutocorrection; keyboard.testAutocorrection = .default
        clear(); write("teh"); check("chip_in_english", chip()?.isHidden == false && chip()?.currentTitle == "EN")
        keyboard.testAutocorrection = hostAutocorrection
        clear(); press("Typing mode"); write("ma"); check("chip_in_nepali_en", chip()?.isHidden == false && chip()?.currentTitle == "ने+EN")
        clear(); press("Typing mode"); check("chip_hidden_when_bar_idle", chip()?.isHidden == true && mode()?.accessibilityValue == "All Nepali")
        // The mode name steps Nepali + EN -> All Nepali -> English -> Nepali + EN.
        press("Typing mode"); check("all_nepali_to_english", language() == "English" && mode()?.accessibilityValue == "English")
        press("Typing mode"); check("english_to_nepali_en", language() == "Nepali + EN" && mode()?.accessibilityValue == "Nepali + EN")
        press("Typing mode"); check("nepali_en_to_all_nepali", language() == "All Nepali" && mode()?.accessibilityValue == "All Nepali")
        // A new keyboard (iOS reloads it often) starts in the mode last picked.
        let reloaded = KeyboardViewController(); reloaded.loadViewIfNeeded()
        check("all_nepali_survives_reload", language(in: reloaded.view) == "All Nepali")
        size(440); capture("neptype-native-keyboard-typing-mode.png"); size(380)
        press("Typing mode"); check("bar_names_english", mode()?.accessibilityValue == "English")
        // Issue #19: English, once picked, survives a reload, and the mode name moves on to Nepali + EN.
        let reloadedEnglish = KeyboardViewController(); reloadedEnglish.loadViewIfNeeded()
        check("english_survives_reload", language(in: reloadedEnglish.view) == "English")
        find("Typing mode", in: reloadedEnglish.view)?.sendActions(for: .touchUpInside)
        check("reloaded_english_steps_to_nepali_en", language(in: reloadedEnglish.view) == "Nepali + EN")
        let reloadedNepali = KeyboardViewController(); reloadedNepali.loadViewIfNeeded()
        check("leaving_english_survives_reload", language(in: reloadedNepali.view) == "Nepali + EN")
        reloadedNepali.testLiteralField = true; reloadedNepali.textDidChange(nil)
        let afterLiteral = KeyboardViewController(); afterLiteral.loadViewIfNeeded()
        check("literal_field_keeps_saved_language", language(in: afterLiteral.view) == "Nepali + EN")
        // This keyboard is still in English from before the reloads.
        check("open_keyboard_still_english", mode()?.accessibilityValue == "English")

        // Settings (#109)
        clear("ab "); press("Keyboard settings"); size(380)
        check("settings_cover_the_keys", keyboard.settingsPanel?.frame == view.bounds && grid.isHidden)
        func chosen(_ label: String) -> Bool { keyboard.settingsPanel.flatMap { descendants($0).compactMap { $0 as? UIButton }.first { $0.currentTitle == label } }?.accessibilityTraits.contains(.selected) == true }
        func choose(_ label: String) { keyboard.settingsPanel.flatMap { descendants($0).compactMap { $0 as? UIButton }.first { $0.currentTitle == label } }?.sendActions(for: .touchUpInside) }
        func haptics() -> UISwitch? { keyboard.settingsPanel.flatMap { descendants($0).compactMap { $0 as? UISwitch }.first { $0.accessibilityIdentifier == "keyboard-haptics" } } }
        func preview(in panel: SettingsPanel?) -> UISwitch? { panel.flatMap { descendants($0).compactMap { $0 as? UISwitch }.first { $0.accessibilityIdentifier == "keyboard-key-preview" } } }
        check("settings_show_mode", chosen("English"))
        // iOS sends a keyboard no touches where it draws nothing, so the space around the gear and ✕ must not be fully clear.
        check("keyboard_background_takes_touches", (keyboard.view.backgroundColor?.cgColor.alpha ?? 0) >= 0.01)
        // Picking a mode goes straight back to the keys and names the new mode over them (#195).
        choose("All Nepali"); check("settings_change_mode", keyboard.settingsPanel == nil && !grid.isHidden && mode()?.accessibilityValue == "All Nepali")
        check("settings_mode_notice", notice()?.currentTitle == "All Nepali" && notice()?.alpha == 1 && notice()?.isUserInteractionEnabled == false)
        check("settings_mode_saved", KeyboardViewController.savedLanguage == .allNepali)
        press("Keyboard settings"); check("settings_show_new_mode", chosen("All Nepali") && !chosen("English"))
        choose("Nepali + EN"); check("settings_back_to_nepali_en", mode()?.accessibilityValue == "Nepali + EN" && keyboard.settingsPanel == nil)
        press("Keyboard settings"); check("settings_fit_narrow", fits(320)); size(380)
        press("Close settings"); check("settings_close", keyboard.settingsPanel == nil && !grid.isHidden); textIs("settings_keep_text", "ab ")
        press("Keyboard settings"); keyboard.testLiteralField = true; keyboard.textDidChange(nil); check("literal_field_closes_settings", keyboard.settingsPanel == nil)
        keyboard.testLiteralField = false; keyboard.textDidChange(nil)

        // Key preview (#88): the enlarged letter above a pressed key follows the switch.
        clear(); size(393)
        check("preview_on_by_default", KeyboardViewController.savedKeyPreview)
        var previewTouch = down("e"); check("preview_shows_by_default", popup() != nil); up(previewTouch)
        clear(); press("Keyboard settings")
        check("settings_show_key_preview", preview(in: keyboard.settingsPanel)?.isOn == true)
        preview(in: keyboard.settingsPanel)?.isOn = false
        preview(in: keyboard.settingsPanel)?.sendActions(for: .valueChanged)
        check("settings_turn_key_preview_off", !KeyboardViewController.savedKeyPreview)
        press("Close settings")
        clear(); previewTouch = down("a"); check("preview_off_hides_popup", popup() == nil)
        up(previewTouch); textIs("preview_off_still_types", "a")
        let reloadedPreview = KeyboardViewController(); reloadedPreview.loadViewIfNeeded()
        find("Keyboard settings", in: reloadedPreview.view)?.sendActions(for: .touchUpInside)
        check("reloaded_preview_switch_off", preview(in: reloadedPreview.settingsPanel)?.isOn == false)
        clear(); press("Keyboard settings")
        check("settings_keep_key_preview_off", preview(in: keyboard.settingsPanel)?.isOn == false)
        preview(in: keyboard.settingsPanel)?.isOn = true
        preview(in: keyboard.settingsPanel)?.sendActions(for: .valueChanged)
        check("settings_turn_key_preview_on", KeyboardViewController.savedKeyPreview)
        press("Close settings")
        clear(); previewTouch = down("e"); check("preview_on_shows_again", popup() != nil); up(previewTouch)
        UserDefaults.standard.removeObject(forKey: KeyboardViewController.keyPreviewKey)

        // Nepali digits (#25): on by default and only typed in All Nepali; the switch shows the same choice and works in every mode.
        UserDefaults.standard.removeObject(forKey: KeyboardViewController.nepaliDigitsKey)
        func digitsSwitch(in panel: SettingsPanel?) -> UISwitch? { panel.flatMap { descendants($0).compactMap { $0 as? UISwitch }.first { $0.accessibilityIdentifier == "keyboard-nepali-digits" } } }
        // The digit keys left to right, as on screen; checks their order, not only that they exist.
        func digitRow() -> [UIButton] {
            descendants(keyboard.view).compactMap { $0 as? UIButton }
                .filter { $0.window != nil && ($0.accessibilityLabel ?? "").count == 1 && ($0.accessibilityLabel!.first!.isNumber) }
                .sorted { $0.convert($0.bounds, to: nil).minX < $1.convert($1.bounds, to: nil).minX }
        }
        func keysShow(_ digits: String) -> Bool { digitRow().compactMap(\.accessibilityLabel).joined() == digits }
        func tapDigitKey(_ position: Int) { digitRow()[position].sendActions(for: .touchUpInside) }
        func flipDigits(_ on: Bool) { digitsSwitch(in: keyboard.settingsPanel)?.isOn = on; digitsSwitch(in: keyboard.settingsPanel)?.sendActions(for: .valueChanged) }
        func captureScreen(_ name: String) {
            // The text and the keyboard, without the empty space above the text.
            let window = view.window!, top: CGFloat = 80, format = UIGraphicsImageRendererFormat(); format.scale = 2
            let image = UIGraphicsImageRenderer(size: CGSize(width: window.bounds.width, height: view.frame.maxY - top), format: format).image { _ in
                window.drawHierarchy(in: window.bounds.offsetBy(dx: 0, dy: -top), afterScreenUpdates: true)
            }
            try? image.pngData()?.write(to: URL(fileURLWithPath: NSTemporaryDirectory() + name))
        }
        clear(); size(393); check("digits_start_in_nepali_en", mode()?.accessibilityValue == "Nepali + EN")
        press("Numbers and symbols"); check("digits_off_in_nepali_en", keysShow("1234567890") && find("३") == nil)
        press("3"); press("Space"); textIs("digits_ascii_in_nepali_en", "3 ")
        press("Keyboard settings")
        check("settings_digits_named", digitsSwitch(in: keyboard.settingsPanel)?.accessibilityLabel == "Nepali digits (१२३)")
        check("settings_digits_default_on", digitsSwitch(in: keyboard.settingsPanel).map { $0.isOn && $0.isEnabled } == true)
        choose("All Nepali"); press("Keyboard settings")
        check("settings_digits_same_in_all_nepali", digitsSwitch(in: keyboard.settingsPanel)?.isOn == true && KeyboardViewController.savedNepaliDigits == nil)
        choose("Nepali + EN"); press("Keyboard settings")
        check("settings_digits_same_in_nepali_en", digitsSwitch(in: keyboard.settingsPanel)?.isOn == true && KeyboardViewController.savedNepaliDigits == nil)
        size(393)
        // The switch is the last row: scroll to it, as a person would, for the picture.
        if let scroll = keyboard.settingsPanel.flatMap({ descendants($0).compactMap { $0 as? UIScrollView }.first }) {
            scroll.contentOffset.y = max(0, scroll.contentSize.height - scroll.bounds.height)
        }
        capture("neptype-nepali-digits-settings.png"); choose("All Nepali")
        check("digits_mode_change_saves_nothing", KeyboardViewController.savedNepaliDigits == nil)
        clear(); press("Numbers and symbols"); check("all_nepali_digit_keys", keysShow("१२३४५६७८९०") && find("3") == nil)
        press("३"); press("Space"); write("baje"); press("Space"); textIs("all_nepali_3_baje", "३ बजे ")
        // The first key of the row is 1 and types १, the last is 0 and types ०.
        clear(); press("Numbers and symbols"); tapDigitKey(0); tapDigitKey(9); press("Space"); textIs("digit_row_order_types_its_digit", "१० ")
        clear(); press("Numbers and symbols"); for key in ["२", "०", "८", "३", "/", "०", "८", "/", "२", "९"] { press(key) }
        check("all_nepali_date_marked", text.text == "२०८३/०८/२९" && keyboard.testHasComposition)
        check("digit_roman_offered", find("Choose 2083/08/29") != nil)
        captureScreen("neptype-nepali-digits-all-nepali.png")
        press("Space"); textIs("all_nepali_date", "२०८३/०८/२९ ")
        clear(); press("Numbers and symbols"); press("५"); press("Letters"); write("kg"); press("Space"); textIs("all_nepali_unit_stays_ascii", "5kg ")
        clear(); press("Numbers and symbols"); press("५"); press("Choose 5"); textIs("digit_roman_choice_kept", "5 "); press("Letters")
        keyboard.testLiteralField = true; keyboard.textDidChange(nil)
        clear(); press("Numbers and symbols"); check("literal_field_ascii_digit_keys", keysShow("1234567890"))
        press("3"); textIs("literal_field_types_ascii_digit", "3"); press("Letters")
        keyboard.testLiteralField = false; keyboard.textDidChange(nil)
        // Flipped off in All Nepali: saved, and it holds in Nepali + EN and back in All Nepali.
        clear(); press("Keyboard settings"); flipDigits(false)
        check("settings_digits_flip_saved", KeyboardViewController.savedNepaliDigits == false)
        choose("Nepali + EN"); press("Keyboard settings"); choose("All Nepali"); press("Keyboard settings")
        check("settings_digits_choice_holds", digitsSwitch(in: keyboard.settingsPanel)?.isOn == false && KeyboardViewController.savedNepaliDigits == false)
        press("Close settings")
        clear(); press("Numbers and symbols"); check("all_nepali_digits_off", keysShow("1234567890"))
        press("3"); press("Space"); textIs("all_nepali_digits_off_types_ascii", "3 ")
        // Turned back on from Nepali + EN: that mode still shows and types 0-9, and so does English.
        clear(); press("Keyboard settings"); choose("Nepali + EN"); press("Keyboard settings"); flipDigits(true)
        check("settings_digits_on_saved", KeyboardViewController.savedNepaliDigits == true)
        check("settings_digits_usable_in_nepali_en", digitsSwitch(in: keyboard.settingsPanel).map { $0.isOn && $0.isEnabled } == true)
        press("Close settings")
        clear(); press("Numbers and symbols"); check("nepali_en_digits_stay_ascii", keysShow("1234567890") && find("५") == nil)
        captureScreen("neptype-nepali-digits-nepali-en.png")
        press("5"); press("Space"); textIs("nepali_en_types_ascii_digit", "5 ")
        clear(); press("Keyboard settings"); choose("English"); press("Keyboard settings")
        check("settings_digits_usable_in_english", digitsSwitch(in: keyboard.settingsPanel).map { $0.isOn && $0.isEnabled } == true)
        press("Close settings")
        clear(); press("Numbers and symbols"); check("english_digit_keys_ascii", keysShow("1234567890"))
        press("7"); press("Space"); textIs("english_types_ascii_digit", "7 ")
        // A choice made in English is what All Nepali then uses.
        clear(); press("Keyboard settings"); flipDigits(false); choose("All Nepali")
        clear(); press("Numbers and symbols"); check("digits_off_from_english_holds", keysShow("1234567890")); press("Letters")
        clear(); press("Keyboard settings"); choose("English"); press("Keyboard settings"); flipDigits(true); choose("All Nepali")
        clear(); press("Numbers and symbols"); check("digits_on_from_english_holds", keysShow("१२३४५६७८९०")); press("Letters")
        let reloadedDigits = KeyboardViewController(); reloadedDigits.loadViewIfNeeded()
        find("Keyboard settings", in: reloadedDigits.view)?.sendActions(for: .touchUpInside)
        check("reloaded_digits_saved_on", KeyboardViewController.savedNepaliDigits == true && KeyboardViewController.nepaliDigits(.allNepali))
        clear(); press("Keyboard settings"); choose("Nepali + EN")
        UserDefaults.standard.removeObject(forKey: KeyboardViewController.nepaliDigitsKey)
        check("digits_back_to_default", KeyboardViewController.savedNepaliDigits == nil && mode()?.accessibilityValue == "Nepali + EN")

        // Expected tap positions transcribed independently from Anup’s Gboard 18.6.5
        // reference in PR #183. The moves away from MPP are intentional.
        let referenceLayers: [(NepaliKeyLayout, NepaliKeyLayout.Layer, [[String]])] = [
            (.phonetic, .letters, [
                ["ट", "ौ", "े", "र", "त", "य", "ु", "ि", "ो", "प", "इ"],
                ["ा", "स", "द", "उ", "ग", "ह", "ज", "क", "ल", "ए", "ॐ"],
                ["ष", "ड", "च", "व", "ब", "न", "म", "्"],
            ]),
            (.phonetic, .shifted, [
                ["ठ", "औ", "ै", "ृ", "थ", "ञ", "ू", "ी", "ओ", "फ", "ई"],
                ["आ", "श", "ध", "ऊ", "घ", "अ", "झ", "ख", "॥", "ऐ", "ः"],
                ["ऋ", "ढ", "छ", "ँ", "भ", "ण", "ं", "ङ"],
            ]),
            (.traditional, .letters, [
                ["ट", "ध", "भ", "च", "त", "थ", "ग", "ष", "य", "उ", "इ"],
                ["ब", "क", "म", "ा", "न", "ज", "व", "प", "ि", "स", "ु"],
                ["श", "ह", "अ", "ख", "द", "ल", "े", "्", "र"],
            ]),
            (.traditional, .shifted, [
                ["त्त", "\u{0921}\u{094D}\u{0922}", "ऐ", "द्ध", "ट्ट", "ठ", "ऊ", "क्ष", "इ", "ए", "ृ"],
                ["आ", "ङ्", "\u{0921}\u{094D}\u{0921}", "ँ", "द्द", "झ", "ो", "फ", "ी", "ट्ठ", "ू"],
                ["क्", "ह्म", "ऋ", "ॐ", "ौ", "द्य", "ं", "ङ", "ै"],
            ]),
        ]
        let numberReference = [
            ["१", "२", "३", "४", "५", "६", "७", "८", "९", "०"],
            ["@", "#", "रु.", "_", "&", "-", "+", "(", ")", "/"],
            ["*", "\"", "'", ":", ";", "!", "?"],
        ]
        for (layout, layer, expected) in referenceLayers {
            let actual = layout.rows(for: layer)
            check("\(layout.rawValue)_\(layer)_gboard_row_counts", actual.map(\.count) == expected.map(\.count))
        }
        let essential = "अ आ इ ई उ ऊ ऋ ए ऐ ओ औ क ख ग घ ङ च छ ज झ ञ ट ठ ड ढ ण त थ द ध न प फ ब भ म य र ल व श ष स ह ा ि ी ु ू ृ े ै ो ौ ं ँ ः ् ़ ।"
        let required = Set(essential.unicodeScalars.split(separator: " ").map { String(String.UnicodeScalarView($0)) })
        for layout in [NepaliKeyLayout.phonetic, .traditional] {
            let layers: [NepaliKeyLayout.Layer] = [.letters, .shifted, .symbols, .supplemental]
            let tapOutputs = Set(layers.flatMap { layout.rows(for: $0).flatMap { $0 } })
            check("\(layout.rawValue)_every_essential_character_is_reachable", required.isSubset(of: tapOutputs))
            check("\(layout.rawValue)_valid_tap_outputs",
                  tapOutputs.allSatisfy { !$0.isEmpty && !$0.unicodeScalars.contains("\u{FFFD}") })
        }
        check("matra_keycap_shows_dotted_circle", NepaliKeyLayout.keycap(for: "ि") == "◌ि")
        check("conjunct_keycap_does_not_change_text", NepaliKeyLayout.keycap(for: "क्ष") == "क्ष")

        // Direct Nepali layouts: select via the real settings control, then type in UITextView.
        func chooseLayout(_ layout: NepaliKeyLayout) {
            let picker = keyboard.settingsPanel.flatMap {
                descendants($0).compactMap { $0 as? UISegmentedControl }
                    .first { $0.accessibilityIdentifier == "keyboard-nepali-layout" }
            }
            check("layout_picker_\(layout.rawValue)", picker != nil)
            picker?.selectedSegmentIndex = NepaliKeyLayout.allCases.firstIndex(of: layout)!
            picker?.sendActions(for: .valueChanged)
        }
        clear()
        check("layout_defaults_to_roman", KeyboardViewController.savedNepaliLayout == .roman)
        UserDefaults.standard.set("not-a-layout", forKey: KeyboardViewController.nepaliLayoutKey)
        check("invalid_saved_layout_falls_back_to_roman", KeyboardViewController.savedNepaliLayout == .roman)
        UserDefaults.standard.removeObject(forKey: KeyboardViewController.nepaliLayoutKey)
        press("Keyboard settings"); chooseLayout(.phonetic); press("Close settings")
        check("phonetic_is_active", mode()?.accessibilityValue == "Phonetic" && fits(320))
        size(380)
        check("phonetic_uses_its_key_positions", find("ट") != nil && find("q") == nil)
        for key in ["न", "म", "स", "◌्", "त", "◌े"] { tap(key) }
        textIs("phonetic_types_namaste_directly", "नमस्ते")
        check("direct_typing_does_not_start_a_composition", !keyboard.testHasComposition && mode()?.isHidden == false)
        press("Space")
        press("Shift"); press("आ"); press("न")
        textIs("phonetic_shift_is_one_shot", "नमस्ते आन")
        press("Return"); textIs("direct_return", "नमस्ते आन\n")
        press("Delete"); textIs("direct_delete", "नमस्ते आन")
        clear(); press("Shift")
        size(380)
        let shiftedTap = down("आ"), nextTap = down("ण")
        up(shiftedTap); up(nextTap)
        textIs("direct_one_shot_shift_handles_overlapping_taps", "आन")

        press("Typing mode")
        check("direct_mode_can_switch_to_english", mode()?.accessibilityValue == "English" && find("q") != nil)
        press("Typing mode")
        check("direct_mode_returns_from_english", mode()?.accessibilityValue == "Phonetic")
        clear()
        press("क"); press("◌ि")
        check("direct_prebase_vowel_is_stored_after_consonant", text.text.unicodeScalars.map(\.value) == [0x0915, 0x093F])
        press("क"); press("◌्")
        let nonJoiner = find("◌्")?.accessibilityCustomActions?.first { $0.name == "Zero-width non-joiner" }
        check("non_joiner_has_accessible_alternate", nonJoiner.flatMap { action in action.actionHandler?(action) } == true)
        press("ष")
        textIs("direct_non_joiner_is_inserted_not_its_label", "किक्\u{200C}ष")
        clear()
        press("Numbers and symbols"); press("More symbols"); press("Punctuation"); press("क्ष")
        check("direct_conjunct_key_inserts_consonant_halant_consonant", text.text.unicodeScalars.map(\.value) == [0x0915, 0x094D, 0x0937])
        press("Letters")
        press("Keyboard settings"); chooseLayout(.traditional); press("Close settings")
        clear()
        check("traditional_is_active", mode()?.accessibilityValue == "Traditional" && fits(320))
        size(380)
        check("traditional_uses_different_positions", find("ट") != nil && find("ध") != nil)
        for key in ["न", "◌े", "प", "◌ा", "ल"] { tap(key) }
        textIs("traditional_types_nepal_directly", "नेपाल")
        press("इ"); press("Numbers and symbols"); press("१")
        textIs("traditional_additional_letters_and_digits", "नेपालइ१")
        press("More symbols"); press("Punctuation"); press(":")
        textIs("direct_layout_keeps_ordinary_punctuation", "नेपालइ१:")
        press("Letters")
        let staleNepaliKey = find("क")
        keyboard.testLiteralField = true
        staleNepaliKey?.sendActions(for: .touchUpInside)
        keyboard.textDidChange(nil)
        check("literal_field_forces_latin_despite_direct_layout", find("q") != nil && find("क") == nil)
        press("q"); textIs("literal_field_rejects_stale_nepali_key", "नेपालइ१:q")
        keyboard.testLiteralField = false; keyboard.textDidChange(nil)
        check("direct_layout_returns_after_literal_field", find("क") != nil && find("q") == nil)
        let reloadedLayout = KeyboardViewController()
        reloadedLayout.testLiteralField = false
        reloadedLayout.loadViewIfNeeded()
        check("direct_layout_survives_keyboard_reload", find("क", in: reloadedLayout.view) != nil)

        func switchLayout(_ layout: NepaliKeyLayout) {
            press("Keyboard settings"); chooseLayout(layout); press("Close settings")
        }
        // Find the visible route for each individual scalar, then send actual key actions.
        // Splitting at scalars exercises matras and halants instead of relying on conjunct shortcuts.
        func typeDirectScalars(_ value: String, layout: NepaliKeyLayout) {
            for scalar in value.unicodeScalars {
                let letter = String(scalar)
                if letter == " " { press("Space"); continue }
                let keycap = NepaliKeyLayout.keycap(for: letter)
                if find(keycap) != nil { press(keycap); continue }
                if layout.rows(for: .shifted).joined().contains(letter) {
                    press("Shift"); press(keycap)
                } else {
                    press("Numbers and symbols"); press("More symbols"); press("Punctuation"); press(keycap); press("Letters")
                }
            }
        }
        func exactScalars(_ name: String, _ expected: String) {
            let actualScalars = text.text.unicodeScalars.map(\.value)
            let expectedScalars = expected.unicodeScalars.map(\.value)
            check(name, actualScalars == expectedScalars)
            if actualScalars != expectedScalars { print("FAIL \(name): \(actualScalars) expected \(expectedScalars)") }
        }
        // Drive the actual touch decoder by row and column. No key title lookup here.
        func directPoint(row: Int, column: Int, count: Int, columns: CGFloat = 11) -> CGPoint {
            size(320)
            let y = Set(grid.subviews.compactMap { ($0 as? UIButton).map { $0.frame.midY } }).sorted()[row]
            let fullWidth = grid.bounds.width
            let pitch = (fullWidth - 13 + 6) / columns
            let offset = CGFloat(column) - CGFloat(count - 1) / 2
            // Reference phone screenshots give a ~8.6%-width pitch on the shorter third row.
            let x = fullWidth / 2 + offset * (row == 2 ? fullWidth * 0.086 : pitch)
            return grid.convert(CGPoint(x: x, y: y), to: view)
        }
        func verifyPositions(_ layout: NepaliKeyLayout, _ layer: NepaliKeyLayout.Layer, _ rows: [[String]]) {
            switchLayout(layout)
            for (row, symbols) in rows.enumerated() {
                for (column, expected) in symbols.enumerated() {
                    clear()
                    if layer == .shifted { press("Shift") }
                    if layer == .symbols { press("Numbers and symbols") }
                    let offset = row == 2 ? 1 : 0
                    up(down(directPoint(row: row, column: column + offset, count: symbols.count + 2 * offset, columns: layer == .symbols ? 10 : 11)))
                    exactScalars("\(layout.rawValue)_\(layer)_r\(row + 1)_c\(column + 1)", expected)
                    if layer == .symbols { press("Letters") }
                }
            }
        }
        func holdDirectKey(_ point: CGPoint, choosing index: Int? = nil) -> Bool {
            let touch = down(point)
            wait(0.46)
            guard let menu = descendants(view).first(where: { $0.accessibilityIdentifier == "direct-alternates-popup" && !$0.isHidden }) as? UIStackView else {
                grid.touchesCancelled([touch], with: nil)
                return false
            }
            if let index {
                guard menu.arrangedSubviews.indices.contains(index) else {
                    grid.touchesCancelled([touch], with: nil)
                    return false
                }
                let target = rect(menu.arrangedSubviews[index])
                touch.point = CGPoint(x: target.midX, y: target.midY)
                grid.touchesMoved([touch], with: nil)
            }
            up(touch)
            return true
        }
        for (layout, layer, reference) in referenceLayers { verifyPositions(layout, layer, reference) }
        for layout in [NepaliKeyLayout.phonetic, .traditional] {
            verifyPositions(layout, .symbols, numberReference)
            let top = layout.rows(for: .letters)[0]
            for (column, digit) in "१२३४५६७८९०".enumerated() {
                clear()
                check("\(layout.rawValue)_digit_popup_\(column)", holdDirectKey(directPoint(row: 0, column: column, count: top.count)))
                exactScalars("\(layout.rawValue)_digit_hold_\(column)", String(digit))
            }
            clear()
            check("\(layout.rawValue)_ascii_digit_popup", holdDirectKey(directPoint(row: 0, column: 0, count: top.count), choosing: 1))
            exactScalars("\(layout.rawValue)_ascii_digit_hold", "1")
            clear()
            let count = layout.rows(for: .letters)[2].count
            check("\(layout.rawValue)_joiner_popup", holdDirectKey(directPoint(row: 2, column: 8, count: count + 2), choosing: 1))
            exactScalars("\(layout.rawValue)_joiner_hold_writes_no_label", "\u{200C}")
        }
        switchLayout(.traditional)
        for (column, expected) in [(0, "ञ"), (1, "ई"), (2, "घ"), (4, "छ"), (5, "ट"), (6, "ठ"), (7, "ड"), (8, "ढ"), (9, "ण"), (10, "ओ")] {
            clear(); press("Shift")
            check("traditional_shift_hold_menu_\(column)", holdDirectKey(directPoint(row: 0, column: column, count: 11)))
            exactScalars("traditional_shift_hold_output_\(column)", expected)
        }
        for (column, expected) in [(6, "़"), (8, "श्र")] {
            clear(); press("Shift")
            check("traditional_third_row_hold_\(column)", holdDirectKey(directPoint(row: 2, column: column + 1, count: 11)))
            exactScalars("traditional_third_row_hold_output_\(column)", expected)
        }
        size(380)
        for layout in [NepaliKeyLayout.phonetic, .traditional] {
            switchLayout(layout)
            for (name, phrase) in [
                ("nepal", "नेपाल"),
                ("kathmandu", "काठमाडौं"),
                ("student", "विद्यार्थी"),
                ("capital_sentence", "काठमाडौं नेपालको राजधानी हो।"),
                ("student_sentence", "विद्यार्थीले ज्ञान र प्रविधिबारे पढ्यो।"),
                ("matras", "का कि की कु कू कृ के कै को कौ"),
                ("conjuncts", "क्ष त्र ज्ञ क्क न्त म्प र्क क्र श्र द्य"),
                ("nasals_and_nukta", "कं कँ कः ड़ ढ़"),
            ] {
                clear()
                typeDirectScalars(phrase, layout: layout)
                exactScalars("\(layout.rawValue)_exact_\(name)", phrase)
            }
        }
        for layout in [NepaliKeyLayout.phonetic, .traditional] {
            switchLayout(layout); clear()
            press("Numbers and symbols")
            check("\(layout.rawValue)_mixed_mode_shows_numerals_on_keycaps",
                  "०१२३४५६७८९".allSatisfy { digit in find(String(digit))?.currentTitle == String(digit) } &&
                  find("1") == nil)
            size(380)
            for digit in "०१२३४५६७८९" { tap(String(digit)) }
            exactScalars("\(layout.rawValue)_exact_nepali_digits_in_default_mode", "०१२३४५६७८९")
            // NepType also keeps extra punctuation and missing letters on a separate page.
            press("More symbols"); press("Punctuation"); write(".,?!:;।॥")
            exactScalars("\(layout.rawValue)_supplemental_punctuation_shared_page_is_literal", "०१२३४५६७८९.,?!:;।॥")
            press("Letters")
            check("\(layout.rawValue)_symbols_returns_to_nepali_letters", find("क") != nil)
            clear(); press("Typing mode"); press("Numbers and symbols"); write("0123456789")
            exactScalars("\(layout.rawValue)_english_mode_retains_ascii_digits", "0123456789")
            press("Letters"); press("Typing mode")
        }
        switchLayout(.traditional)
        clear()
        typeDirectScalars("ने", layout: .traditional)
        switchLayout(.phonetic)
        typeDirectScalars("पाल", layout: .phonetic)
        exactScalars("switching_layout_midword_preserves_exact_buffer", "नेपाल")

        // Direct layouts keep Nepali digits whether mixed or All Nepali is selected.
        clear(); press("Keyboard settings"); choose("All Nepali"); press("Keyboard settings"); flipDigits(true); press("Close settings")
        for layout in [NepaliKeyLayout.phonetic, .traditional] {
            switchLayout(layout); clear()
            press("Numbers and symbols")
            write("०१२३४५६७८९")
            exactScalars("\(layout.rawValue)_exact_nepali_digits", "०१२३४५६७८९")
            press("Letters")
        }
        clear(); press("Keyboard settings"); choose("Nepali + EN")
        UserDefaults.standard.removeObject(forKey: KeyboardViewController.nepaliDigitsKey)

        clear(); press("Keyboard settings"); chooseLayout(.roman); press("Close settings")
        write("namaste"); press("Space")
        textIs("roman_transliteration_still_works_after_direct_layout", "नमस्ते ")

        // Haptics: every press taps once with Full Access and the switch on, and typing is the same without.
        clear(); size(393)
        let tapSuite = "app.neptype.simulatorhost.taps", tapDefaults = UserDefaults(suiteName: tapSuite)!
        tapDefaults.removePersistentDomain(forName: tapSuite)
        let tapSettings = KeyTapSettings(defaults: tapDefaults)
        var taps = 0
        keyboard.keyTaps.testPlay = { taps += 1 }; keyboard.testKeyTapSettings = tapSettings
        func typed(_ labels: [String]) -> Int { taps = 0; for label in labels { up(down(label)) }; return taps }
        keyboard.testFullAccess = false; keyboard.refreshKeyTaps()
        check("no_taps_without_full_access", typed(["m", "a"]) == 0 && tapSettings.access == .off)
        clear(); press("Keyboard settings"); check("haptics_switch_off_without_full_access", haptics()?.isOn == false)
        size(393); capture("neptype-native-keyboard-settings-no-access.png")
        // Turning it on explains Full Access in place of the settings, and the switch stays off.
        func inPanel(_ id: String) -> UIView? { keyboard.settingsPanel.flatMap { descendants($0).first { $0.accessibilityIdentifier == id } } }
        haptics()?.isOn = true; haptics()?.sendActions(for: .valueChanged)
        check("haptics_on_shows_full_access", inPanel("keyboard-full-access") != nil && haptics()?.isOn == false && taps == 0)
        size(393); capture("neptype-native-keyboard-full-access.png")
        (inPanel("keyboard-full-access-not-now") as? UIButton)?.sendActions(for: .touchUpInside)
        check("full_access_not_now", inPanel("keyboard-full-access") == nil && haptics() != nil)
        var settingsOpens = 0
        keyboard.testOpenSettings = { done in settingsOpens += 1; done(false) }
        tapSettings.isEnabled = false
        haptics()?.isOn = true; haptics()?.sendActions(for: .valueChanged)
        (inPanel("keyboard-full-access-settings") as? UIButton)?.sendActions(for: .touchUpInside)
        check("full_access_opens_settings", settingsOpens == 1 && tapSettings.isEnabled)
        check("full_access_refused_steps", (inPanel("keyboard-full-access-steps") as? UILabel)?.text?.hasPrefix("Open the Settings app") == true)
        keyboard.testOpenSettings = nil
        press("Close settings")
        clear(); keyboard.testFullAccess = true; keyboard.refreshKeyTaps()
        check("keyboard_notes_full_access", tapSettings.access == .on)
        check("one_tap_per_key", typed(["m", "a", "Space", "Delete", "Return"]) == 5)
        clear(); taps = 0; find("Typing mode")?.sendActions(for: .touchDown); check("bar_button_taps", taps == 1)
        press("Keyboard settings"); size(393); capture("neptype-native-keyboard-settings.png")
        haptics()?.isOn = false; haptics()?.sendActions(for: .valueChanged)
        check("settings_turn_haptics_off", !tapSettings.isEnabled); taps = 0; find("Close settings")?.sendActions(for: .touchDown); check("haptics_off_at_once", taps == 0)
        haptics()?.isOn = true; haptics()?.sendActions(for: .valueChanged); check("settings_turn_haptics_on", tapSettings.isEnabled && taps == 1)
        press("Close settings")
        tapSettings.isEnabled = false; keyboard.refreshKeyTaps()
        check("no_taps_with_switch_off", typed(["m", "a"]) == 0)
        // Keyboard days: one note per day, only with Full Access, and never anything typed.
        let days = KeyboardDays(defaults: tapDefaults)
        keyboard.testKeyboardDays = days; keyboard.testFullAccess = false; keyboard.refreshKeyTaps()
        clear(); _ = typed(["m", "a"]); check("no_day_noted_without_full_access", days.waiting.isEmpty)
        keyboard.testFullAccess = true; keyboard.refreshKeyTaps()
        check("no_day_noted_before_typing", days.waiting.isEmpty)
        clear(); _ = typed(["m", "a", "Space", "m"]); check("one_day_noted_for_many_keys", days.waiting.count == 1)
        keyboard.testKeyboardDays = nil
        tapDefaults.removePersistentDomain(forName: tapSuite)
        keyboard.testFullAccess = false; keyboard.refreshKeyTaps()

        // Paste the last copy (#208). The text is read only when the chip is tapped.
        clear(); size(393)
        let pasteSuite = "app.neptype.simulatorhost.paste", pasteDefaults = UserDefaults(suiteName: pasteSuite)!
        pasteDefaults.removePersistentDomain(forName: pasteSuite)
        let board = FakeClipboard()
        keyboard.testClipboard = board; keyboard.testPasteDefaults = pasteDefaults; keyboard.testFullAccess = true
        keyboard.testRefreshPaste()
        let pasteChip = find("Paste copied text")
        func pasteShown() -> Bool { pasteChip?.isHidden == false }
        check("paste_chip_exists", pasteChip != nil)
        check("paste_not_offered_for_copy_before_first_run", !pasteShown())
        board.changeCount = 2; keyboard.testRefreshPaste()
        check("paste_offered_after_new_copy", pasteShown())
        check("paste_offer_reads_no_text", board.reads == 0)
        if let chip = pasteChip, let mode = descendants(view).first(where: { $0.accessibilityIdentifier == "typing-mode" }) {
            check("paste_left_of_mode_name", rect(chip).maxX <= rect(mode).minX)
            size(320); check("paste_left_of_mode_name_320", rect(chip).maxX <= rect(mode).minX && rect(chip).minX >= 0); size(393)
        }
        pasteChip?.sendActions(for: .touchUpInside)
        check("paste_chip_hides_on_tap", !pasteShown())
        waitUntil { text.text == board.text }
        textIs("paste_inserts_copy", board.text!)
        check("paste_reads_text_once", board.reads == 1)
        keyboard.testRefreshPaste(); check("pasted_copy_not_offered_again", !pasteShown())
        clear(); board.changeCount = 3; keyboard.testRefreshPaste(); check("next_copy_offered", pasteShown())
        write("ma"); check("typing_hides_paste", !pasteShown())
        press("Delete"); press("Delete"); keyboard.testRefreshPaste()
        check("typed_over_copy_not_offered_again", !pasteShown() && text.text == "")
        board.changeCount = 4; keyboard.testLiteralField = true; keyboard.textDidChange(nil)
        check("no_paste_in_password_field", !pasteShown())
        keyboard.testLiteralField = false; keyboard.textDidChange(nil); check("paste_back_after_password_field", pasteShown())
        keyboard.testFullAccess = false; keyboard.testRefreshPaste(); check("no_paste_without_full_access", !pasteShown())
        keyboard.testFullAccess = true; board.hasStrings = false; board.changeCount = 5; keyboard.testRefreshPaste()
        check("no_paste_for_copy_without_text", !pasteShown())
        check("paste_checks_read_no_text", board.reads == 1)
        var offer = PasteOffer(count: 1, seenAt: 1000, used: 0)
        check("offer_within_five_minutes", offer.offers(hasText: true, now: 1299))
        check("offer_ends_after_five_minutes", !offer.offers(hasText: true, now: 1301) && offer.remaining(now: 1301) == nil)
        offer.observe(count: 1, now: 2000); check("same_copy_keeps_its_time", !offer.offers(hasText: true, now: 2000))
        offer.observe(count: 2, now: 2000); check("new_copy_starts_new_time", offer.offers(hasText: true, now: 2100))
        offer.use(); check("used_copy_not_offered", !offer.offers(hasText: true, now: 2100))
        check("clock_moved_back_offers_nothing", !PasteOffer(count: 2, seenAt: 5000, used: 1).offers(hasText: true, now: 4000))
        keyboard.testClipboard = nil; keyboard.testPasteDefaults = nil; keyboard.testFullAccess = false
        pasteDefaults.removePersistentDomain(forName: pasteSuite)
        keyboard.refreshKeyTaps(); clear()

        // Letters show at once; converting them runs behind (#222). A slow phone is a long
        // conversion here, and `quick` types without waiting for it.
        func quick(_ string: String) { for char in string { find(char == " " ? "Space" : String(char))?.sendActions(for: .touchUpInside) } }
        let sentences = ["mero ghar kathmandu ma chha ", "tapaailaai kasto chha ", "nana nana na ", "aaja farkinchhu bhanera chhutchha ", "dhanyabaad sathi "]
        for mode in ["", "all_nepali_"] {
            if !mode.isEmpty { clear(); press("Typing mode") }
            let steady = sentences.map { sentence -> String in
                clear(); for char in sentence { press(char == " " ? "Space" : String(char)) }
                return text.text
            }
            for (index, sentence) in sentences.enumerated() {
                keyboard.testConversionDelay = 0.03
                clear(); quick(sentence); textIs("\(mode)fast_sentence_\(index)", steady[index])
                // Keys a moment apart land before, during and after a conversion.
                clear(); for (step, char) in sentence.enumerated() { quick(String(char)); wait([0, 0.01, 0.04][step % 3]) }
                textIs("\(mode)uneven_sentence_\(index)", steady[index]); keyboard.testConversionDelay = 0
            }
        }
        press("Typing mode"); press("Typing mode")
        check("fast_tests_back_in_nepali_en", find("Typing mode")?.accessibilityValue != "English")
        keyboard.testConversionDelay = 0.15
        clear(); let typedAt = DispatchTime.now().uptimeNanoseconds; quick("namaste")
        check("letters_show_before_conversion", text.text == "namaste" && keyboard.testConverting && DispatchTime.now().uptimeNanoseconds - typedAt < 150_000_000)
        waitUntil { !keyboard.testConverting }; check("suggestions_follow_fast_letters", find("Choose नमस्ते") != nil); textIs("conversion_leaves_typed_letters", "namaste")
        clear(); quick("namaste "); textIs("space_waits_for_last_letter", first("namaste") + " ")
        clear(); quick("na"); wait(0.02); quick(" na"); wait(0.2); quick(" "); textIs("old_conversion_not_used_for_next_word", first("na") + " " + first("na") + " ")
        clear(); quick("mama"); wait(0.02); for _ in 0..<4 { find("Delete")?.sendActions(for: .touchUpInside) }; textIs("fast_delete_whole_word", "")
        wait(0.3); textIs("deleted_word_stays_deleted", ""); check("deleted_word_not_converting", !keyboard.testConverting && !keyboard.testHasComposition && find("Choose mama") == nil)
        clear(); quick("namastek"); wait(0.02); find("Delete")?.sendActions(for: .touchUpInside); textIs("fast_delete_one_letter", "namaste"); quick(" "); textIs("space_after_fast_delete", first("namaste") + " ")
        clear(); write("gha"); quick("r"); find("Delete")?.sendActions(for: .touchUpInside); check("suggestions_back_after_fast_delete", find("Choose " + first("gha")) != nil)
        clear(); write("ma"); let under = find("Choose म"); quick("n"); under?.sendActions(for: .touchUpInside); textIs("older_suggestion_ignored_while_converting", "man")
        clear(); quick("man"); text.selectedRange = NSRange(location: 1, length: 0); keyboard.textDidChange(text); wait(0.3)
        textIs("caret_move_while_converting_keeps_text", "man"); check("caret_move_while_converting_ends_word", text.selectedRange.location == 1 && !keyboard.testConverting)
        clear(); quick("ghar"); find("Return")?.sendActions(for: .touchUpInside); textIs("return_waits_for_last_letter", first("ghar") + "\n")
        clear(); quick("ghar"); press("Numbers and symbols"); press("?"); press("Letters"); let fastMark = text.text; keyboard.testConversionDelay = 0
        clear(); write("ghar"); press("Numbers and symbols"); press("?"); press("Letters"); check("mark_waits_for_last_letter", fastMark == text.text); keyboard.testConversionDelay = 0.15
        clear(); quick("ma"); keyboard.viewWillDisappear(false); wait(0.3); textIs("dismissal_while_converting_keeps_roman", "ma")
        // A field that turns literal ends the word as it does after slow typing.
        let literal = [false, true].map { fast -> String in
            clear(); if fast { quick("ma") } else { write("ma") }
            keyboard.testLiteralField = true; keyboard.textDidChange(text); quick("x"); wait(0.3)
            defer { keyboard.testLiteralField = false }
            return text.text
        }
        check("literal_field_while_converting", literal[0] == literal[1] && !keyboard.testConverting)
        keyboard.testConversionDelay = 0

        // Speed: full cost of each tap, including layout and drawing commit.
        clear(); size(393)
        var times: [Double] = [], letters: [Double] = []
        for word in ["mero", "namaste", "dhanyabaad", "kathmandu", "garnuhunchha", "kasto", "chha", "tapaailaai"] {
            for label in word.map(String.init) + ["Space"] {
                let touch = down(label)
                let start = DispatchTime.now().uptimeNanoseconds
                up(touch); view.layoutIfNeeded(); CATransaction.flush()
                times.append(Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6)
                if label != "Space" { letters.append(times.last!) }
                keyboard.testFinishConversion()
            }
        }
        times.sort()
        letters.sort()
        metrics.merge(["letter_ms_median": letters[letters.count / 2], "letter_ms_p95": letters[letters.count * 95 / 100], "letter_ms_max": letters.last!]) { $1 }
        metrics.merge(["key_ms_median": times[times.count / 2], "key_ms_p95": times[times.count * 95 / 100], "key_ms_max": times.last!]) { $1 }
        // 8 ms on a developer Mac. Shared CI runners are slower, so CI passes its own budget
        // (simctl hands SIMCTL_CHILD_NEPTYPE_KEY_MS_BUDGET to the app as NEPTYPE_KEY_MS_BUDGET).
        let keyBudget = ProcessInfo.processInfo.environment["NEPTYPE_KEY_MS_BUDGET"].flatMap(Double.init) ?? 8
        metrics["key_ms_budget"] = keyBudget
        check("median_key_within_budget", metrics["key_ms_median"]! < keyBudget)
        // Slow words must not hold a letter back either (#222).
        check("slow_letters_within_budget", metrics["letter_ms_p95"]! < keyBudget)
        // English mode looks up suggestions on every key; it must stay as quick as Nepali.
        clear(); press("Typing mode"); press("Typing mode"); keyboard.testAutocorrection = .default
        var english: [Double] = []
        for word in ["see", "you", "tomorrow", "definately", "becuase", "thanks", "whatsapp", "everyone"] {
            for label in word.map(String.init) + ["Space"] {
                let touch = down(label)
                let start = DispatchTime.now().uptimeNanoseconds
                up(touch); view.layoutIfNeeded(); CATransaction.flush()
                english.append(Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6)
            }
        }
        english.sort()
        metrics.merge(["english_key_ms_median": english[english.count / 2], "english_key_ms_p95": english[english.count * 95 / 100], "english_key_ms_max": english.last!]) { $1 }
        check("english_median_key_within_budget", metrics["english_key_ms_median"]! < keyBudget)
        keyboard.testAutocorrection = nil; clear(); press("Typing mode")
        let path = ProcessInfo.processInfo.environment["NEPTYPE_TEST_RESULT"] ?? NSTemporaryDirectory() + "neptype-simulator-host.json"
        let passed = results.values.allSatisfy { $0 }
        let payload: [String: Any] = ["checks": results, "count": results.count, "metrics": metrics, "passed": passed, "note": "UITextView-backed injected editor; not a system keyboard extension host"]
        do { let data = try JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted, .sortedKeys]); try data.write(to: URL(fileURLWithPath: path));
            // The full results are in the file; a long printout stalls `simctl launch --console`.
            print("\(results.count) checks, failed: \(results.filter { !$0.value }.keys.sorted())") } catch { print("RESULT ERROR: \(error)") }
        exit(passed ? 0 : 1)
    }
}
