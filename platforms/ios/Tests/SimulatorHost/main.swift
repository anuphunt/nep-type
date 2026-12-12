import UIKit

final class ViewEditor: NepTypeDocumentEditing {
    let view: UITextView
    var markedWrites = 0
    var hideContext = false
    var contextBefore: String? { hideContext ? nil : (view.text as NSString).substring(to: view.selectedRange.location) }
    var contextAfter: String? { if hideContext { return nil }; let s = view.text as NSString; return s.substring(from: NSMaxRange(view.selectedRange)) }
    var hasSelection: Bool { view.selectedRange.length > 0 }
    let documentIdentifier: UUID?
    init(_ view: UITextView, documentIdentifier: UUID? = UUID()) { self.view = view; self.documentIdentifier = documentIdentifier }
    func setMarkedText(_ text: String, selectedRange: NSRange) { markedWrites += 1;  view.setMarkedText(text, selectedRange: selectedRange) }
    func unmarkText() { view.unmarkText() }
    func insertText(_ text: String) { view.insertText(text) }
    func deleteBackward() { view.deleteBackward() }
    func adjustTextPosition(byCharacterOffset offset: Int) {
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
        host.addChild(keyboard); keyboard.view.frame = CGRect(x: 0, y: 340, width: 380, height: 271); host.view.addSubview(keyboard.view); keyboard.didMove(toParent: host)
        window.rootViewController = host; window.makeKeyAndVisible(); self.window = window
        text.becomeFirstResponder()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { self.run(keyboard, text) }
    }

    func run(_ keyboard: KeyboardViewController, _ text: UITextView) {
        var results: [String: Bool] = [:]
        var metrics: [String: Double] = [:]
        let view = keyboard.view!
        func find(_ label: String, in view: UIView = keyboard.view) -> UIButton? {
            if let b = view as? UIButton, b.accessibilityLabel == label { return b }
            return view.subviews.lazy.compactMap { find(label, in: $0) }.first
        }
        func command(_ label: String, in root: UIView = keyboard.view) -> (UIButton, UIAction)? {
            if let button = root as? UIButton, let action = button.menu?.children.compactMap({ $0 as? UIAction }).first(where: { $0.title == label }) { return (button, action) }
            return root.subviews.lazy.compactMap { command(label, in: $0) }.first
        }
        func press(_ label: String) {
            if let button = find(label) { button.sendActions(for: .touchUpInside) }
            else if let (button, action) = command(label) { button.sendAction(action) }
            else { results["missing_" + label] = false }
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
        func size(_ width: CGFloat) { view.frame = CGRect(x: 0, y: 340, width: width, height: 271); view.setNeedsLayout(); view.layoutIfNeeded(); descendants(view).forEach { $0.layoutIfNeeded() } }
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
        func tap(_ label: String) { up(down(label)) }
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
                else { loading.view.frame = CGRect(x: 0, y: 0, width: width, height: 271); loading.view.setNeedsLayout(); loading.view.layoutIfNeeded() }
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
        clear(); press("Switch language"); press("Switch language"); write("ok"); press("Space"); press("Space"); textIs("double_space_english_full_stop", "ok. ")
        check("language_english", find("Switch language")?.accessibilityValue == "English")
        press("Delete"); press("Delete"); textIs("english_delete", "ok"); press("Switch language")

        // Delete, stale suggestion, paging
        clear(); write("ma"); press("Delete"); textIs("delete_one_letter", "m"); press("Delete"); textIs("delete_whole_word", ""); check("composition_ended", !keyboard.testHasComposition)
        clear("ab"); press("Delete"); textIs("ordinary_delete", "a")
        clear(); write("ma")
        let suggestion = find("Choose म")
        _ = suggestion?.beginTracking(FakeTouch(.zero, in: view), with: nil)
        press("n"); suggestion?.sendActions(for: .touchUpInside); textIs("suggestion_changed_under_finger_ignored", "man")
        check("paging_available", command("More suggestions") != nil)
        let oldMore = command("More suggestions")
        press("More suggestions"); check("page_advances", command("More suggestions")?.1.subtitle?.hasPrefix("Page 2") == true)
        let paged = descendants(view).compactMap { $0 as? UIButton }.first { $0.accessibilityTraits.contains(.selected) && !$0.isHidden }
        check("paged_selection_visible", paged != nil); let pagedWord = paged?.currentTitle ?? "?"
        if let (button, action) = oldMore { button.sendAction(action) }
        check("stale_page_tap_ignored", command("More suggestions")?.1.subtitle?.hasPrefix("Page 2") == true)
        press("Space"); textIs("space_accepts_visible_paged_choice", pagedWord + " ")

        // Symbols
        clear(); press("Numbers and symbols"); press("1"); press("2"); press("More symbols"); press("#"); press("Basic symbols"); press("Letters"); press("Space")
        textIs("symbols_kept", "12# ")
        clear(); press("Numbers and symbols"); press("1"); press("Space"); check("space_returns_to_letters", find("q") != nil)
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
        check("literal_disables_switch", find("Switch language")?.isEnabled == false); check("literal_no_suggestions", find("Choose ma") == nil && command("All Nepali") == nil)
        keyboard.testLiteralField = false; keyboard.textDidChange(nil)
        check("url_trait_is_literal", KeyboardViewController.requiresLiteralInput(secure: false, content: nil, keyboard: .URL))
        check("email_trait_is_literal", KeyboardViewController.requiresLiteralInput(secure: false, content: nil, keyboard: .emailAddress))
        check("secure_trait_is_literal", KeyboardViewController.requiresLiteralInput(secure: true, content: nil, keyboard: .default))
        check("normal_trait_allows_nepali", !KeyboardViewController.requiresLiteralInput(secure: false, content: nil, keyboard: .default))
        check("app_roman_box_is_literal", KeyboardViewController.requiresLiteralInput(secure: false, content: UITextContentType(rawValue: "app.neptype.roman-input"), keyboard: .default))
        check("other_content_type_allows_nepali", !KeyboardViewController.requiresLiteralInput(secure: false, content: .name, keyboard: .default))

        // Suggestions for a finished word
        func wait(_ seconds: Double = 0.5) { RunLoop.main.run(until: Date().addingTimeInterval(seconds)) }
        func caret(_ position: Int) { text.selectedRange = NSRange(location: position, length: 0); keyboard.textDidChange(text) }
        clear("mero namaste ramro"); caret(8)
        check("caret_roman_offers_spelling", find("Choose नमस्ते") != nil && find("Choose namaste")?.accessibilityTraits.contains(.selected) == true)
        press("Choose नमस्ते"); wait(); textIs("caret_roman_replaced", "mero नमस्ते ramro")
        check("caret_after_replacement", text.selectedRange.location == ("mero नमस्ते" as NSString).length)
        clear("घर पनि छ"); caret(5); check("caret_nepali_offers_other", find("Choose पानी") != nil)
        press("Choose पानी"); wait(); textIs("caret_nepali_replaced", "घर पानी छ")
        for (original, choice) in [("कम", "काम"), ("पनि", "पानी")] {
            clear(original); caret((original as NSString).length); press("Choose " + choice); wait(); textIs("caret_whole_document_" + choice, choice)
        }
        clear(); write("namaste"); press("Space"); caret(3); check("caret_typed_word_offers_roman", find("Choose namaste") != nil)
        press("Choose namaste"); wait(); textIs("caret_typed_word_back_to_roman", "namaste ")
        clear("ab  cd"); caret(3); check("caret_between_words_shows_nothing", find("Choose ab") == nil && find("Choose cd") == nil)
        clear("mero"); caret(2); text.selectedRange = NSRange(location: 0, length: 4); keyboard.textDidChange(text); check("selection_shows_nothing", find("Choose मेरो") == nil)
        clear("mero ghar"); caret(2); let staleChoice = find("Choose मेरो"); _ = staleChoice?.beginTracking(FakeTouch(.zero, in: view), with: nil); text.selectedRange = NSRange(location: 7, length: 0); keyboard.textDidChange(text); staleChoice?.sendActions(for: .touchUpInside); wait(); textIs("caret_moved_before_tap_changes_nothing", "mero ghar")
        clear("namaste"); caret(3); keyboard.testLiteralField = true; keyboard.textDidChange(nil); check("caret_literal_shows_nothing", find("Choose नमस्ते") == nil); keyboard.testLiteralField = false; keyboard.textDidChange(nil)
        clear("ghar namaste. ramro"); caret(7); press("Choose नमस्ते"); press("x"); press("Space"); wait(); textIs("keys_wait_for_replacement", "ghar नमस्ते. ramro")
        clear("mero"); caret(4); press("o"); check("typing_after_word_still_composes", keyboard.testHasComposition)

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
        clear("ab"); press("Switch language"); press("Switch language"); press("Move cursor left"); press("x"); press("Move cursor right"); press("y"); textIs("cursor_buttons", "axby")
        clear("a🙂b"); press("Move cursor left"); press("Move cursor left"); press("x"); textIs("cursor_crosses_emoji", "ax🙂b")
        clear("aकिब"); press("Move cursor left"); press("Move cursor left"); press("x"); textIs("cursor_crosses_devanagari", "axकिब")
        (keyboard.testEditor as? ViewEditor)?.hideContext = true
        let before = text.selectedRange; press("Move cursor left"); check("cursor_without_context_stays", text.selectedRange == before)
        (keyboard.testEditor as? ViewEditor)?.hideContext = false
        press("Switch language")
        let oldCursor = command("Move cursor left"); write("ma"); let caret = text.selectedRange
        if let (button, action) = oldCursor { button.sendAction(action) }
        check("stale_cursor_ignored", text.selectedRange == caret && keyboard.testHasComposition)

        // All Nepali
        func mode(in root: UIView = keyboard.view) -> UIButton? { descendants(root).first { $0.accessibilityIdentifier == "typing-mode" } as? UIButton }
        func language(in root: UIView = keyboard.view) -> String? { find("Switch language", in: root)?.accessibilityValue }
        clear(); check("mode_starts_nepali_en", mode()?.accessibilityValue == "Nepali + EN" && !(mode()?.isHidden ?? true))
        check("mode_label_not_a_control", mode()?.isUserInteractionEnabled == false)
        press("All Nepali"); check("all_nepali_on", command("All Nepali")?.1.state == .on && command("Nepali + EN")?.1.state == .off)
        check("all_nepali_named_in_bar", mode()?.accessibilityValue == "All Nepali")
        var session = InputSession(); session.setLanguage(.allNepali); _ = session.append("office")
        write("office"); check("mode_hidden_while_suggesting", mode()?.isHidden == true)
        press("Space"); textIs("all_nepali_space", (session.candidates.first ?? "") + " ")
        // The language key steps Nepali + EN -> All Nepali -> English -> Nepali + EN.
        press("Switch language"); check("all_nepali_to_english", language() == "English" && mode()?.accessibilityValue == "English")
        press("Switch language"); check("english_to_nepali_en", language() == "Nepali + EN" && mode()?.accessibilityValue == "Nepali + EN")
        press("Switch language"); check("nepali_en_to_all_nepali", language() == "All Nepali" && mode()?.accessibilityValue == "All Nepali")
        // A new keyboard (iOS reloads it often) starts in the mode last picked.
        let reloaded = KeyboardViewController(); reloaded.loadViewIfNeeded()
        check("all_nepali_survives_reload", language(in: reloaded.view) == "All Nepali")
        size(440); capture("neptype-native-keyboard-typing-mode.png"); size(380)
        press("Switch language"); check("bar_names_english", mode()?.accessibilityValue == "English")
        // Issue #19: English, once picked, survives a reload, and the key moves on to Nepali + EN.
        let reloadedEnglish = KeyboardViewController(); reloadedEnglish.loadViewIfNeeded()
        check("english_survives_reload", language(in: reloadedEnglish.view) == "English")
        find("Switch language", in: reloadedEnglish.view)?.sendActions(for: .touchUpInside)
        check("reloaded_english_steps_to_nepali_en", language(in: reloadedEnglish.view) == "Nepali + EN")
        let reloadedNepali = KeyboardViewController(); reloadedNepali.loadViewIfNeeded()
        check("leaving_english_survives_reload", language(in: reloadedNepali.view) == "Nepali + EN")
        reloadedNepali.testLiteralField = true; reloadedNepali.textDidChange(nil)
        let afterLiteral = KeyboardViewController(); afterLiteral.loadViewIfNeeded()
        check("literal_field_keeps_saved_language", language(in: afterLiteral.view) == "Nepali + EN")
        // This keyboard is still in English from before the reloads.
        check("open_keyboard_still_english", mode()?.accessibilityValue == "English")
        press("All Nepali"); check("menu_english_to_all_nepali", mode()?.accessibilityValue == "All Nepali")
        press("Nepali + EN"); check("menu_back_to_nepali_en", mode()?.accessibilityValue == "Nepali + EN")

        // Haptics: every press taps once with Full Access and the switch on, and typing is the same without.
        clear(); size(393); press("Nepali + EN")
        let tapSuite = "app.neptype.simulatorhost.taps", tapDefaults = UserDefaults(suiteName: tapSuite)!
        tapDefaults.removePersistentDomain(forName: tapSuite)
        let tapSettings = KeyTapSettings(defaults: tapDefaults)
        var taps = 0
        keyboard.keyTaps.testPlay = { taps += 1 }; keyboard.testKeyTapSettings = tapSettings
        func typed(_ labels: [String]) -> Int { taps = 0; for label in labels { up(down(label)) }; return taps }
        keyboard.testFullAccess = false; keyboard.refreshKeyTaps()
        check("no_taps_without_full_access", typed(["m", "a"]) == 0 && tapSettings.access == .off)
        clear(); keyboard.testFullAccess = true; keyboard.refreshKeyTaps()
        check("keyboard_notes_full_access", tapSettings.access == .on)
        check("one_tap_per_key", typed(["m", "a", "Space", "Delete", "Return"]) == 5)
        taps = 0; find("Switch language")?.sendActions(for: .touchDown); check("bar_button_taps", taps == 1)
        tapSettings.isEnabled = false; keyboard.refreshKeyTaps()
        check("no_taps_with_switch_off", typed(["m", "a"]) == 0)
        tapDefaults.removePersistentDomain(forName: tapSuite)
        keyboard.testFullAccess = false; keyboard.refreshKeyTaps()

        // Speed: full cost of each tap, including layout and drawing commit.
        clear(); size(393)
        var times: [Double] = []
        for word in ["mero", "namaste", "dhanyabaad", "kathmandu", "garnuhunchha", "kasto", "chha", "tapaailaai"] {
            for label in word.map(String.init) + ["Space"] {
                let touch = down(label)
                let start = DispatchTime.now().uptimeNanoseconds
                up(touch); view.layoutIfNeeded(); CATransaction.flush()
                times.append(Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6)
            }
        }
        times.sort()
        metrics.merge(["key_ms_median": times[times.count / 2], "key_ms_p95": times[times.count * 95 / 100], "key_ms_max": times.last!]) { $1 }
        // 8 ms on a developer Mac. Shared CI runners are slower, so CI passes its own budget
        // (simctl hands SIMCTL_CHILD_NEPTYPE_KEY_MS_BUDGET to the app as NEPTYPE_KEY_MS_BUDGET).
        let keyBudget = ProcessInfo.processInfo.environment["NEPTYPE_KEY_MS_BUDGET"].flatMap(Double.init) ?? 8
        metrics["key_ms_budget"] = keyBudget
        check("median_key_within_budget", metrics["key_ms_median"]! < keyBudget)
        let path = ProcessInfo.processInfo.environment["NEPTYPE_TEST_RESULT"] ?? NSTemporaryDirectory() + "neptype-simulator-host.json"
        let passed = results.values.allSatisfy { $0 }
        let payload: [String: Any] = ["checks": results, "count": results.count, "metrics": metrics, "passed": passed, "note": "UITextView-backed injected editor; not a system keyboard extension host"]
        do { let data = try JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted, .sortedKeys]); try data.write(to: URL(fileURLWithPath: path)); print(String(decoding: data, as: UTF8.self)) } catch { print("RESULT ERROR: \(error)") }
        exit(passed ? 0 : 1)
    }
}
