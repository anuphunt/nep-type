import UIKit
import Darwin

final class ViewEditor: NepTypeDocumentEditing {
    let view: UITextView
    var markedWrites = 0
    /// Every write with the run-loop pass it was made in: iOS joins insertions made together.
    var writes: [(text: String, pass: Int)] = []
    var onWrite: ((String) -> Void)?
    nonisolated(unsafe) static var pass = 0
    private func wrote(_ text: String) { writes.append((text, Self.pass)); onWrite?(text) }
    var hideContext = false
    /// What Safari gave a real keyboard on iOS 27: text after the caret stops at the end of the
    /// sentence, and there is none at the end of a line.
    var shortContext = false
    /// Messages gives only the current sentence before the caret too, and just "\n" at a line start.
    var sentenceBefore = false
    /// Safari also counts offsets in letters, and refuses a move past either end of the text.
    var countsLetters = false
    /// Models Apple's proxy, which leaves marked text out of contextBefore/After.
    var excludeMarked = false
    /// Models a host that cannot retain a marked boundary and unmarks it at once.
    var dropMarkedText = false
    /// Models the real UIKit proxy: insertText right after unmarkText replaces the still-marked word.
    var replaceMarkedAfterUnmark = false
    private var staleUnmarked: String?
    /// Models a short/clipped context before the caret.
    var maxBefore: Int?
    /// The app takes this many deletes more.
    var deletesLeft = Int.max
    /// A field with text the app does not show.
    var saysText = false
    /// What the app says is before the caret, whatever is there.
    var shows: String?
    var hasText: Bool { saysText || !view.text.isEmpty }
    var inserts: [String] = []
    var deletes = 0
    var marks: [String] = []
    var unmarks = 0

    private var markedRange: NSRange? {
        guard let range = view.markedTextRange else { return nil }
        let start = view.offset(from: view.beginningOfDocument, to: range.start)
        let end = view.offset(from: view.beginningOfDocument, to: range.end)
        return NSRange(location: start, length: max(0, end - start))
    }
    private func clippedBefore(_ text: String) -> String {
        guard let maxBefore else { return text }
        return String(text.suffix(maxBefore))
    }
    var contextBefore: String? {
        if hideContext { return nil }
        if let shows { return shows }
        var location = view.selectedRange.location
        if excludeMarked, let mark = markedRange { location = min(location, mark.location) }
        let all = (view.text as NSString).substring(to: location)
        guard sentenceBefore, let last = all.last else { return clippedBefore(all) }
        if last.isNewline { return clippedBefore("\n") }
        var sentence = ""
        let line = String(all.reversed().prefix { !$0.isNewline }.reversed())
        line.enumerateSubstrings(in: line.startIndex..., options: .bySentences) { _, _, range, _ in sentence = String(line[range]) }
        return clippedBefore(sentence)
    }
    var contextAfter: String? {
        if hideContext { return nil }
        let s = view.text as NSString
        var start = NSMaxRange(view.selectedRange)
        if excludeMarked, let mark = markedRange { start = max(start, NSMaxRange(mark)) }
        let rest = s.substring(from: min(start, s.length))
        guard shortContext else { return rest }
        var sentence: String?
        let line = String(rest.prefix { !$0.isNewline })
        line.enumerateSubstrings(in: line.startIndex..., options: .bySentences) { _, _, range, stop in sentence = String(line[range]); stop = true }
        return sentence
    }
    var hasSelection: Bool { view.selectedRange.length > 0 }
    var markedText: String? { view.markedTextRange.flatMap { view.text(in: $0) } ?? "" }
    let documentIdentifier: UUID?
    init(_ view: UITextView, documentIdentifier: UUID? = UUID()) { self.view = view; self.documentIdentifier = documentIdentifier }
    func setMarkedText(_ text: String, selectedRange: NSRange) {
        markedWrites += 1
        marks.append(text)
        view.setMarkedText(text, selectedRange: selectedRange)
        if dropMarkedText { view.unmarkText() }
        staleUnmarked = nil
        wrote("mark:" + text)
    }
    func unmarkText() {
        unmarks += 1
        if replaceMarkedAfterUnmark, let marked = markedText, !marked.isEmpty { staleUnmarked = marked }
        view.unmarkText()
    }
    func insertText(_ text: String) {
        inserts.append(text)
        if replaceMarkedAfterUnmark, let stale = staleUnmarked, !stale.isEmpty {
            staleUnmarked = nil
            if (contextBefore ?? "").hasSuffix(stale) {
                for _ in stale { view.deleteBackward() }
            }
        } else {
            staleUnmarked = nil
        }
        view.insertText(text); wrote(text)
    }
    func deleteBackward() {
        deletes += 1
        staleUnmarked = nil
        guard deletesLeft > 0 else { return }
        deletesLeft -= 1
        view.deleteBackward(); wrote("delete")
    }
    func adjustTextPosition(byCharacterOffset offset: Int) {
        staleUnmarked = nil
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

/// Simulates UIKit's proxy when it cannot report the marked text (or after host loss).
final class NilMarkedEditor: NepTypeDocumentEditing {
    let base: ViewEditor
    var reportsMarkedText = true
    init(_ base: ViewEditor) { self.base = base }
    var documentIdentifier: UUID? { base.documentIdentifier }
    var contextBefore: String? { base.contextBefore }
    var contextAfter: String? { base.contextAfter }
    var hasSelection: Bool { base.hasSelection }
    var markedText: String? { reportsMarkedText ? base.markedText : nil }
    func setMarkedText(_ text: String, selectedRange: NSRange) { base.setMarkedText(text, selectedRange: selectedRange) }
    func unmarkText() { base.unmarkText() }
    func insertText(_ text: String) { base.insertText(text) }
    func deleteBackward() { base.deleteBackward() }
    func adjustTextPosition(byCharacterOffset offset: Int) { base.adjustTextPosition(byCharacterOffset: offset) }
}

/// Simulates a host still reporting the pre-edit context once after an insertion.
final class StaleContextAfterInsertEditor: NepTypeDocumentEditing {
    let base: ViewEditor
    var armStale = false
    private var staleBefore: String?
    init(_ base: ViewEditor) { self.base = base }
    var documentIdentifier: UUID? { base.documentIdentifier }
    var contextBefore: String? {
        if let stale = staleBefore { staleBefore = nil; return stale }
        return base.contextBefore
    }
    var contextAfter: String? { base.contextAfter }
    var hasSelection: Bool { base.hasSelection }
    var markedText: String? { base.markedText }
    func setMarkedText(_ text: String, selectedRange: NSRange) { base.setMarkedText(text, selectedRange: selectedRange) }
    func unmarkText() { base.unmarkText() }
    func insertText(_ text: String) {
        if armStale, text.hasSuffix(" ") {
            staleBefore = base.contextBefore
            armStale = false
        }
        base.insertText(text)
    }
    func deleteBackward() { base.deleteBackward() }
    func adjustTextPosition(byCharacterOffset offset: Int) { base.adjustTextPosition(byCharacterOffset: offset) }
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

func memoryFootprint() -> (resident: UInt64, footprint: UInt64) {
    var info = task_vm_info_data_t()
    var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
    let status: kern_return_t = withUnsafeMutablePointer(to: &info) { pointer in
        pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
            task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
        }
    }
    return status == KERN_SUCCESS ? (info.resident_size, info.phys_footprint) : (0, 0)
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
    /// Stands in for the App Group folder the app and the keyboard share.
    static let myWordsFolder = FileManager.default.temporaryDirectory.appendingPathComponent("MyWords-host")
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        let window = UIWindow(windowScene: scene as! UIWindowScene)
        let host = UIViewController(); host.overrideUserInterfaceStyle = .dark; host.view.backgroundColor = .systemBackground
        let text = UITextView(frame: CGRect(x: 20, y: 90, width: 340, height: 180)); text.font = .systemFont(ofSize: 24)
        text.inputView = UIView(); text.autocorrectionType = .no
        host.view.addSubview(text)
        // Earlier behavior tests isolate the new default; the autocorrect block below
        // removes the key again to verify the real absent-key default (on).
        UserDefaults.standard.set(false, forKey: KeyboardViewController.autoCorrectEnglishKey)
        let keyboard = KeyboardViewController(); keyboard.testAutoCapitalization = UITextAutocapitalizationType.none; keyboard.testEditor = ViewEditor(text); keyboard.testOwnEditGrace = 0
        keyboard.testLiteralField = false
        try? FileManager.default.removeItem(at: Self.myWordsFolder)
        keyboard.testMyWords = MyWords(folder: Self.myWordsFolder)
        host.addChild(keyboard); keyboard.view.frame = CGRect(x: 0, y: 340, width: 380, height: keyboard.testPreferredHeight); host.view.addSubview(keyboard.view); keyboard.didMove(toParent: host)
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
        func selectMode(_ name: String) {
            for _ in TypingMode.allCases where find("Typing mode")?.accessibilityValue != name { press("Typing mode") }
            check("mode_reached_\(name)", find("Typing mode")?.accessibilityValue == name)
        }
        func check(_ name: String, _ passed: Bool) {
            results[name] = passed
            if !passed {
                let marked = text.markedTextRange.flatMap { text.text(in: $0) } ?? ""
                print("CHECK FAIL \(name): text='\(text.text ?? "")' marked='\(marked)' caret=\(text.selectedRange)")
            }
        }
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
        func size(_ width: CGFloat) { view.frame = CGRect(x: 0, y: 340, width: width, height: keyboard.testPreferredHeight); view.setNeedsLayout(); view.layoutIfNeeded(); descendants(view).forEach { $0.layoutIfNeeded() } }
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
        func tap(_ label: String) { grid.layoutIfNeeded(); up(down(label)); keyboard.testFinishConversion() }
        func popup() -> UIView? { descendants(view).first { String(describing: type(of: $0)).contains("KeyPopup") && !$0.isHidden } }
        func first(_ word: String) -> String { var s = InputSession(); _ = s.append(word); return s.candidates.first ?? "" }

        /// One finger over the keys of a word.
        func glide(_ word: String) {
            let points = word.map { char in rect(find(String(char)) ?? find(char.uppercased())!) }.map { CGPoint(x: $0.midX, y: $0.midY) }
            let touch = down(points[0])
            for (from, to) in zip(points, points.dropFirst()) {
                for step in 1...5 {
                    touch.point = CGPoint(x: from.x + (to.x - from.x) * CGFloat(step) / 5, y: from.y + (to.y - from.y) * CGFloat(step) / 5)
                    grid.touchesMoved([touch], with: nil)
                }
            }
            up(touch)
        }

        // Events that arrive while the keyboard is loading
        let original = class_getInstanceMethod(UIInputViewController.self, #selector(getter: UIInputViewController.textDocumentProxy))!
        let hooked = class_getInstanceMethod(UIInputViewController.self, #selector(getter: UIInputViewController.testProxy))!
        method_exchangeImplementations(original, hooked)
        for width in [CGFloat(390), 800, 0] {
            let loading = KeyboardViewController()
            duringProxyRead = { [unowned loading] in
                if width == 0 { loading.textDidChange(nil); loading.selectionDidChange(nil) }
                else { loading.view.frame = CGRect(x: 0, y: 0, width: width, height: loading.testPreferredHeight); loading.view.setNeedsLayout(); loading.view.layoutIfNeeded() }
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
        // iOS draws the panel in the window's style, so the keys must follow it and never pin their own.
        let keyText = { find("q")?.titleColor(for: .normal)?.resolvedColor(with: keyboard.traitCollection) }
        check("appearance_not_pinned", keyboard.overrideUserInterfaceStyle == .unspecified && keyText() == .white)
        keyboard.parent?.overrideUserInterfaceStyle = .light; keyboard.parent?.updateTraitsIfNeeded(); keyboard.updateTraitsIfNeeded()
        check("appearance_follows_parent", keyboard.overrideUserInterfaceStyle == .unspecified && keyText() == .black)
        keyboard.parent?.overrideUserInterfaceStyle = .dark; keyboard.parent?.updateTraitsIfNeeded(); keyboard.updateTraitsIfNeeded()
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
        // Keys after a Return wait for a later turn of the main queue, which a busy Mac can take longer to
        // reach than any fixed wait. Typing on before it holds back every key of the checks below.
        clear(); write("ma"); press("Return")
        let returnEnd = Date().addingTimeInterval(5)
        while keyboard.testChangingHistory && Date() < returnEnd { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
        check("return_lets_go_of_the_next_keys", !keyboard.testChangingHistory)
        textIs("return_inserts_top_suggestion", first("ma") + "\n")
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
            check("report_saves_only_what_it_shows", saved.count == 1 && fields == ["kind": "word", "platform": "ios", "mode": "mixed", "typed": "jharna", "gave": top, "expected": other, "choices": fields["choices"] ?? "", "words": String(EngineWords.revision)])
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

            // My words: the list, its row under the suggestions, and the panel.
            let store = MyWords(folder: Self.myWordsFolder)
            func save(_ entries: [String: String]) {
                // The app does this in its own process, so this one still has its own list.
                let mine = MyWords.current
                store.load()
                for entry in store.entries { _ = store.change(removing: entry.roman) }
                for (roman, word) in entries { _ = store.change(saving: .init(roman: roman, word: word)) }
                MyWords.current = mine
                keyboard.viewWillAppear(false); keyboard.viewDidAppear(false)
            }
            func row(_ id: String) -> UIButton? { descendants(view).first { $0.accessibilityIdentifier == id && !$0.isHidden } as? UIButton }
            func list(_ word: String) { clear(); write(word); chevron?.sendActions(for: .touchUpInside) }
            func panelButton(_ title: String) -> UIButton? {
                keyboard.addWordPanel.flatMap { descendants($0).compactMap { $0 as? UIButton }.first { $0.currentTitle == title || $0.accessibilityLabel == title } }
            }
            func inPanel(_ title: String) {
                check("add_panel_has_\(title)", panelButton(title) != nil)
                panelButton(title)?.sendActions(for: .touchUpInside)
            }
            func texts(_ view: UIView?) -> [String] { view.map { descendants($0).compactMap { ($0 as? UILabel)?.text } } ?? [] }
            let access = keyboard.testFullAccess, plain = first("neptype")
            var opened: [URL] = [], opens = true
            keyboard.testOpenApp = { opened.append($0); $1(opens) }
            keyboard.testFullAccess = true
            save([:])
            list("neptype")
            check("add_word_row", row("my-word")?.accessibilityLabel == "Add word" && row("report-word") != nil)
            check("add_word_above_report", (row("my-word")?.frame.maxY ?? 1000) <= (row("report-word")?.frame.minY ?? 0) + 0.5)
            size(390); capture("neptype-native-keyboard-my-words-row.png")
            row("my-word")?.sendActions(for: .touchUpInside); view.layoutIfNeeded()
            check("add_panel_covers_the_keys", keyboard.addWordPanel?.frame == view.bounds && grid.isHidden && keyboard.candidatePanel == nil)
            check("add_panel_title", texts(keyboard.addWordPanel).contains("Add neptype"))
            check("add_panel_ends_with_letters_and_other", Array(keyboard.addWordPanel.map { descendants($0).compactMap { ($0 as? UIButton)?.currentTitle } }?.filter { !$0.isEmpty && $0 != "Save" }.suffix(2) ?? []) == ["“neptype”", "Other…"])
            check("add_panel_waits_for_a_choice", panelButton("Save")?.isEnabled == false)
            capture("neptype-native-keyboard-add-word.png"); size(380)
            inPanel("Close"); check("add_panel_closes", keyboard.addWordPanel == nil && !grid.isHidden && MyWords.current.isEmpty)
            textIs("add_panel_close_keeps_the_text", "neptype")
            chevron?.sendActions(for: .touchUpInside); row("my-word")?.sendActions(for: .touchUpInside)
            inPanel("neptype"); check("add_panel_save_ready", panelButton("Save")?.isEnabled == true)
            inPanel("Save")
            check("saved_from_the_keyboard", MyWords.current == ["neptype": "neptype"] && keyboard.addWordPanel == nil && !grid.isHidden)
            textIs("saving_writes_nothing", "neptype")
            press("Space"); textIs("saved_word_is_typed", "neptype ")
            // The app's changes arrive the next time the keyboard appears.
            save(["neptype": "नेप्टाइप", "iphone": "iPhone"])
            clear(); write("neptype"); press("Space"); textIs("list_from_the_app", "नेप्टाइप ")
            clear(); write("neptypema"); press("Space"); textIs("ending_on_a_saved_word", "नेप्टाइपमा ")
            clear(); write("iphone"); press("Space"); textIs("saved_english_word", "iPhone ")
            clear(); write("iphoneko"); press("Space"); textIs("ending_on_a_saved_english_word", "iPhoneको ")
            // Edit word, and no report, wherever the word comes from the list.
            opened = []
            list("neptypema"); check("edit_word_row", row("my-word")?.accessibilityLabel == "Edit word" && row("report-word") == nil)
            row("my-word")?.sendActions(for: .touchUpInside)
            check("edit_opens_the_app_without_the_word", opened.map(\.absoluteString) == ["neptype://my-words"])
            check("edit_hands_over_the_spelling_once", store.takeWaiting() == "neptype" && store.takeWaiting() == nil)
            textIs("edit_keeps_the_text", "neptypema")
            clear("नेप्टाइपमा"); keyboard.textDidChange(nil); chevron?.sendActions(for: .touchUpInside)
            if keyboard.candidatePanel != nil { check("edit_word_for_a_finished_word", row("my-word")?.accessibilityLabel == "Edit word" && row("report-word") == nil) }
            // A word this keyboard did not type: its suggestions have the word saved for ram.
            save(["ram": "रामु"])
            if keyboard.candidatePanel != nil { chevron?.sendActions(for: .touchUpInside) }
            clear("राम"); keyboard.textDidChange(nil)
            check("arrow_for_a_word_typed_elsewhere", chevron?.isHidden == false && keyboard.candidatePanel == nil)
            chevron?.sendActions(for: .touchUpInside)
            check("edit_word_for_a_word_typed_elsewhere", keyboard.candidatePanel != nil && row("my-word")?.accessibilityLabel == "Edit word" && row("report-word") == nil)
            save(["neptype": "नेप्टाइप", "iphone": "iPhone"])
            keyboard.testSaveReport = { saved.append($0); return true }
            let withList = saved.count
            open("jharna"); tap(other); tap("Save report"); tap("Done")
            check("report_for_another_word_is_the_same", saved.count == withList + 1 && saved.last == saved.first)
            keyboard.testSaveReport = nil
            // Another word than those offered.
            opened = []
            list("sujal"); row("my-word")?.sendActions(for: .touchUpInside); inPanel("Other…")
            check("other_opens_the_app", opened.map(\.absoluteString) == ["neptype://my-words"] && keyboard.addWordPanel == nil && store.takeWaiting() == "sujal")
            opens = false
            list("sujal"); row("my-word")?.sendActions(for: .touchUpInside); inPanel("Other…")
            check("refused_link_shows_the_steps", texts(keyboard.addWordPanel).contains("NepType → ⚙\u{FE0E} → My words") && panelButton("Open NepType") != nil)
            inPanel("Close"); _ = store.takeWaiting()
            // A save that fails says so, and keeps the panel.
            let blocked = Self.myWordsFolder.appendingPathComponent("my-words.json"), kept = try? Data(contentsOf: blocked)
            list("sujal"); row("my-word")?.sendActions(for: .touchUpInside); inPanel("sujal")
            try? FileManager.default.removeItem(at: blocked); try? FileManager.default.createDirectory(at: blocked, withIntermediateDirectories: false)
            inPanel("Save"); check("failed_save_says_so", texts(keyboard.addWordPanel).contains("Not saved") && keyboard.addWordPanel != nil)
            try? FileManager.default.removeItem(at: blocked); try? kept?.write(to: blocked)
            inPanel("Close"); save(["neptype": "नेप्टाइप", "iphone": "iPhone"])
            // Without Full Access the list still types; the panel only shows where My words is.
            keyboard.testFullAccess = false; opens = true; opened = []
            clear(); write("neptype"); press("Space"); textIs("list_without_full_access", "नेप्टाइप ")
            list("sujal"); row("my-word")?.sendActions(for: .touchUpInside)
            check("no_access_panel", Set(texts(keyboard.addWordPanel)) == ["Add sujal", "NepType → ⚙\u{FE0E} → My words", "Open NepType"] && panelButton("Save") == nil)
            size(390); capture("neptype-native-keyboard-add-word-no-access.png"); size(380)
            inPanel("Open NepType"); check("no_access_opens_the_app", opened.map(\.absoluteString) == ["neptype://my-words"] && store.takeWaiting() == nil)
            keyboard.testFullAccess = true
            // Where My words has no part.
            clear(); keyboard.testLiteralField = true; keyboard.textDidChange(nil); write("neptype")
            textIs("password_field_ignores_the_list", "neptype")
            check("no_word_row_in_a_password_field", chevron?.isHidden == true); keyboard.testLiteralField = false; keyboard.textDidChange(nil)
            list("sujal"); row("my-word")?.sendActions(for: .touchUpInside); keyboard.testLiteralField = true; keyboard.textDidChange(nil)
            check("password_field_closes_add_panel", keyboard.addWordPanel == nil); keyboard.testLiteralField = false; keyboard.textDidChange(nil)
            selectMode("English"); clear(); write("neptype"); press("Space"); textIs("english_mode_keeps_the_letters", "neptype ")
            clear(); write("neptype"); chevron?.sendActions(for: .touchUpInside); check("no_word_row_in_english", row("my-word") == nil)
            if keyboard.candidatePanel != nil { chevron?.sendActions(for: .touchUpInside) }
            clear(); selectMode("Nepali + EN")
            save([:]); clear(); write("neptype"); press("Space"); textIs("an_empty_list_changes_nothing", plain + " ")
            keyboard.testOpenApp = nil; keyboard.testFullAccess = access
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
            clear(); write("ma"); press("Space"); write("office"); press("Choose office"); dot(); textIs("purnabiram_after_tapped_english", "म office।")
            press("Space"); write("coffee"); dot(); press("Space"); textIs("purnabiram_ends_the_sentence", "म office। coffee. ")
            clear("म office\u{a0}"); dot(); textIs("purnabiram_replaces_no_break_space", "म office।")
            func pick() { write("pani"); keyboard.testChangePage(by: 1) }
            clear(); pick(); press("Space"); let picked = String((text.text as String? ?? "").dropLast())
            check("paged_choice_differs", picked != first("pani") && picked != "pani")
            clear(); pick(); dot(); textIs("purnabiram_after_paged_choice", picked + "।")
            clear(); pick(); press("Numbers and symbols"); press(","); press("Letters"); press("Space"); write("office"); dot(); press("Space")
            textIs("comma_after_paged_choice_keeps_the_sentence", picked + ", office। ")
            clear("३"); dot(); textIs("full_stop_after_nepali_digit", "३.")
            clear("ok "); dot(); textIs("full_stop_after_english_space", "ok .")
            clear(); dot(); check("lone_full_stop_offers_purnabiram_first", find("Choose ।")?.accessibilityTraits.contains(.selected) == true && find("Choose .") != nil)
            press("Space"); textIs("lone_full_stop_becomes_purnabiram", "। ")
            clear(); dot(); press("Choose ."); check("lone_full_stop_can_stay", (text.text ?? "").hasPrefix("."))
            clear(); dot(); dot(); press("Space"); textIs("lone_ellipsis_stays", ".. ")
            // "Space before ।": off at first, then one no-break space before each purnabiram.
            UserDefaults.standard.removeObject(forKey: KeyboardViewController.purnabiramSpaceKey)
            func spaceSwitch() -> UISwitch? { keyboard.settingsPanel.flatMap { descendants($0).compactMap { $0 as? UISwitch }.first { $0.accessibilityIdentifier == "keyboard-purnabiram-space" } } }
            func flipSpace(_ on: Bool) { press("Keyboard settings"); spaceSwitch()?.isOn = on; spaceSwitch()?.sendActions(for: .valueChanged); press("Close settings") }
            let spaced = "\u{a0}।"
            clear(); press("Keyboard settings")
            check("purnabiram_space_starts_off", spaceSwitch()?.isOn == false && spaceSwitch()?.isEnabled == true && spaceSwitch()?.accessibilityLabel == "Space before ।" && !KeyboardViewController.savedPurnabiramSpace)
            press("Close settings"); flipSpace(true); check("purnabiram_space_saved", KeyboardViewController.savedPurnabiramSpace)
            InputSession.purnabiramSpace = false
            KeyboardViewController().loadViewIfNeeded(); check("purnabiram_space_loaded_again", InputSession.purnabiramSpace)
            clear(); write("ghar"); dot(); press("Space"); textIs("purnabiram_space_typed_in_word", ghar + spaced + " ")
            clear(); write("ghar"); press("Choose " + ghar); dot(); textIs("purnabiram_space_after_chosen_suggestion", ghar + spaced)
            clear(ghar); dot(); textIs("purnabiram_space_after_word", ghar + spaced)
            check("purnabiram_space_choices_shown_without_it", find("Choose ।")?.accessibilityTraits.contains(.selected) == true && find("Choose .") != nil)
            press("Choose ."); textIs("purnabiram_space_goes_with_the_mark", ghar + ".")
            press("Choose ।"); textIs("purnabiram_space_comes_back", ghar + spaced)
            clear(); pick(); dot(); textIs("purnabiram_space_after_paged_choice", picked + spaced)
            press("Space"); write("office"); dot(); press("Space"); textIs("purnabiram_space_ends_the_sentence", picked + spaced + " office. ")
            clear(); write("ma"); press("Space"); press("Space"); textIs("purnabiram_space_double_space", first("ma") + spaced + " ")
            clear("ok "); dot(); textIs("purnabiram_space_not_after_english", "ok .")
            // The Roman word typed for a word is still offered when the mark was written with it.
            clear(); write("gharr"); let remembered = first("gharr"); press("Numbers and symbols"); press("."); press("Letters"); press("Space")
            text.selectedRange = NSRange(location: (remembered as NSString).length, length: 0); keyboard.textDidChange(text)
            check("purnabiram_space_keeps_the_typed_roman", find("Choose gharr") != nil)
            // Flipped in another app's copy of the keyboard: read again when this one shows.
            clear(); UserDefaults.standard.set(false, forKey: KeyboardViewController.purnabiramSpaceKey)
            keyboard.viewWillAppear(false); check("purnabiram_space_read_again_on_appear", !InputSession.purnabiramSpace)
            UserDefaults.standard.set(true, forKey: KeyboardViewController.purnabiramSpaceKey)
            keyboard.viewWillAppear(false); check("purnabiram_space_read_again_on_appear_on", InputSession.purnabiramSpace)
            clear(); flipSpace(false); check("purnabiram_space_turned_off", !KeyboardViewController.savedPurnabiramSpace)
            clear(); write("ghar"); dot(); press("Space"); textIs("purnabiram_space_off_again", ghar + "। ")
            UserDefaults.standard.removeObject(forKey: KeyboardViewController.purnabiramSpaceKey)
            keyboard.testReloadLearned(forget: true)
            func learnedTable() -> String? { UserDefaults.standard.string(forKey: KeyboardViewController.learnedKey) }
            clear(); write("ghar"); press("Choose ghar"); check("roman_tap_with_nothing_learned_stores_nothing", learnedTable() == nil)
            for _ in 0..<2 { clear(); write("ghar"); press("Choose " + ghar) }
            check("taps_on_the_first_suggestion_store_nothing", learnedTable() == nil)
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
            clear(); write("afnai"); press("Space"); textIs("one_stray_choice_keeps_learned_first", other + " ")
            clear(); write("afnai"); press("Show all \(afnai.candidates.count) suggestions")
            if let b = keyboard.candidatePanel.flatMap({ find("Choose " + top, in: $0) }) { b.sendActions(for: .touchUpInside) }
            clear(); write("afnai"); press("Space"); textIs("repeated_engine_choice_restores_first", top + " ")
            // A learned Nepali word for an English spelling gives way to the Roman word again.
            keyboard.testReloadLearned(forget: true)
            for _ in 0..<2 { clear(); write("bus"); press("Choose बस") }
            clear(); write("bus"); press("Space"); textIs("learned_word_for_english_spelling_comes_first", "बस ")
            for _ in 0..<2 { clear(); write("bus"); press("Choose bus") }
            clear(); write("bus"); press("Space"); textIs("roman_taps_bring_the_typed_word_back", "bus ")
            // Spellings saved by an earlier version keep their place.
            keyboard.testReloadLearned(forget: true)
            UserDefaults.standard.set(["afnai": other], forKey: KeyboardViewController.spellingsKey)
            UserDefaults.standard.set(["ghar": "घार"], forKey: KeyboardViewController.pendingSpellingsKey)
            keyboard.testReloadLearned()
            clear(); write("afnai"); press("Space"); textIs("earlier_saved_spelling_comes_first", other + " ")
            clear(); write("ghar"); press("Space"); textIs("earlier_pending_spelling_still_waits", ghar + " ")
            check("earlier_spellings_moved_to_the_table", learnedTable()?.contains("afnai") == true && learnedTable()?.contains("ghar") == true
                  && UserDefaults.standard.object(forKey: KeyboardViewController.spellingsKey) == nil
                  && UserDefaults.standard.object(forKey: KeyboardViewController.pendingSpellingsKey) == nil)
            keyboard.testReloadLearned(forget: true)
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
        wait(0.3); up(t1); check("popup_hides", popup() == nil && find("e")?.isHighlighted == false)

        // A quick tap still shows its preview and pressed colour when the touch starts and ends
        // in one run-loop turn, as iOS can deliver it at the screen edges (#451).
        func shows(_ label: String) -> Bool { popup().map { ($0.subviews.first as? UILabel)?.text == label } == true }
        func looksPressed(_ label: String) -> Bool { find(label).map { $0.isHighlighted && $0.backgroundColor == pressedFill } == true }
        t1 = down("e"); let pressedFill = find("e")?.backgroundColor; up(t1); waitUntil { popup() == nil }
        check("pressed_fill_differs", pressedFill != nil && pressedFill != find("e")?.backgroundColor)
        for label in "qwertyuiopasdfghjklzxcvbnm".map(String.init) {
            clear(); let start = Date(); up(down(label))
            check("quick_tap_shows_\(label)", shows(label) && looksPressed(label))
            waitUntil { popup() == nil }
            check("quick_tap_look_ends_\(label)", popup() == nil && find(label)?.isHighlighted == false && Date().timeIntervalSince(start) >= 0.095)
        }
        for label in ["q", "p"] {
            // Held back: the touch is older than the shortest look by the time the keyboard gets it.
            clear(); t1 = FakeTouch(CGPoint(x: rect(find(label)!).midX, y: rect(find(label)!).midY), in: view); wait(0.15)
            grid.touchesBegan([t1], with: nil); up(t1); keyboard.testFinishConversion()
            check("held_back_tap_shows_\(label)", shows(label) && looksPressed(label)); textIs("held_back_tap_types_\(label)_at_once", label)
        }
        for label in ["Shift", "Delete"] {
            clear(); up(down(label)); check("quick_tap_presses_\(label)", looksPressed(label))
            waitUntil { find(label)?.isHighlighted == false }; check("quick_tap_releases_\(label)", find(label)?.isHighlighted == false)
        }
        tap("Shift"); if find("Shift")?.accessibilityValue != "Off" { tap("Shift") }
        clear(); for label in ["q", "w", "p"] { up(down(label)) }; keyboard.testFinishConversion()
        textIs("quick_taps_keep_order", "qwp"); check("quick_taps_preview_newest", shows("p") && ["q", "w", "p"].allSatisfy(looksPressed))
        waitUntil { popup() == nil }; check("quick_taps_all_release", popup() == nil && ["q", "w", "p"].allSatisfy { find($0)?.isHighlighted == false })
        clear(); up(down("q")); wait(0.05); t1 = down("q"); wait(0.3)
        check("second_press_outlives_first_look", shows("q") && looksPressed("q")); up(t1); check("long_press_hides_at_once", popup() == nil && !looksPressed("q"))
        keyboard.testFinishConversion(); textIs("same_key_twice_types_twice", "qq")
        clear(); t1 = down("q"); grid.touchesCancelled([t1], with: nil); check("cancelled_touch_hides_at_once", popup() == nil && !looksPressed("q"))
        clear(); up(down("q")); tap("Numbers and symbols"); let hiddenPageKey = descendants(view).contains { ($0 as? UIButton)?.accessibilityLabel == "q" }
        waitUntil { popup() == nil }; check("page_switch_ends_preview", !hiddenPageKey && popup() == nil)
        tap("Letters"); check("page_switch_leaves_key_released", find("q")?.isHighlighted == false && popup() == nil)
        // Settings open only between words; Space ends the word and leaves the preview of q.
        clear(); up(down("q")); up(down("Space")); keyboard.testFinishConversion(); let previewLeft = shows("q"); press("Keyboard settings")
        check("settings_end_preview_at_once", previewLeft && keyboard.settingsPanel != nil && popup() == nil && find("q")?.isHighlighted == false && find("Space")?.isHighlighted == false); press("Close settings")
        clear(); up(down("q")); keyboard.viewWillDisappear(false); check("hidden_keyboard_ends_preview_at_once", popup() == nil && !looksPressed("q")); keyboard.viewWillAppear(false)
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
        clear(); write("namaste"); press("Space"); press("Space"); textIs("double_space_nepali_vowel_sign", first("namaste") + "। ")
        clear(); selectMode("English"); write("ok"); press("Space"); press("Space"); textIs("double_space_english_full_stop", "ok. ")
        check("language_english", find("Typing mode")?.accessibilityValue == "English")
        press("Delete"); press("Delete"); textIs("english_delete", "ok"); press("Typing mode")
        clear(); press("Numbers and symbols"); press("5"); press("Space"); press("Space"); textIs("double_space_skips_number", "5  ")
        func symbol(_ value: String) { press("Numbers and symbols"); press(value); press("Letters") }
        for (name, close) in [("parenthesis", ")"), ("quote", "\"")] {
            clear(); write("ma"); symbol(close); press("Space"); press("Space"); textIs("double_space_nepali_\(name)", first("ma") + close + "। ")
            check("double_space_\(name)_caret_at_end", text.selectedRange == NSRange(location: text.text.utf16.count, length: 0))
            press("Delete"); press("Delete"); textIs("double_space_\(name)_delete", first("ma") + close)
            selectMode("English"); clear(); write("ok"); symbol(close); press("Space"); press("Space"); textIs("double_space_english_\(name)", "ok" + close + ". ")
            clear(); symbol("5"); symbol(close); press("Space"); press("Space"); textIs("double_space_number_\(name)", "5" + close + "  ")
            selectMode("Nepali + EN")
        }
        clear("घर x"); text.selectedRange = NSRange(location: 2, length: 0); keyboard.textDidChange(text); press("Space"); press("Space")
        check("double_space_mid_text", text.text == "घर।  x" && text.selectedRange.location == 4)
        selectMode("All Nepali"); clear(); press("Numbers and symbols"); press("३"); press("Space"); press("Space"); textIs("double_space_skips_nepali_number", "३  ")
        selectMode("Nepali + EN")
        clear(); write("ghar"); press("Choose " + first("ghar")); press("Space"); press("Space"); textIs("double_space_after_suggestion", first("ghar") + "। ")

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
            func savedSpellings() -> String? { UserDefaults.standard.string(forKey: KeyboardViewController.learnedKey) }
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
            clear(); write("namas"); wait(0.2); press("Return"); wait(0.05); textIs("return_never_writes_completion", first("namas") + "\n")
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
            clear(); selectMode("All Nepali"); write("namas"); wait(0.2); check("completion_in_all_nepali", completion() != nil); clear()
            selectMode("English"); write("namas"); wait(0.2); check("no_completion_in_english", completion() == nil); clear(); selectMode("Nepali + EN")
            // English mode: words for the word before the caret. Nothing changes until a tap.
            func choices() -> [String] { descendants(predictionRow).compactMap { $0 as? UIButton }.filter { !$0.isHidden }.compactMap { $0.accessibilityLabel }.filter { $0.hasPrefix("Choose ") } }
            // The host field turns autocorrection off, which hides suggestions as Apple's keyboard does.
            selectMode("English"); write("teh"); check("english_nothing_without_autocorrection", choices().isEmpty)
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
            // Only the word Space would write is looked up: bheda writes भेद, not भेडा.
            clear(); write("bheda"); wait(0.2); check("no_emoji_from_later_spellings", emojiShown() == nil)
            clear(); keyboard.testLiteralField = true; keyboard.textDidChange(nil); write("kukur"); wait(0.2); check("no_emoji_in_literal_field", emojiShown() == nil)
            keyboard.testLiteralField = false; keyboard.textDidChange(nil); clear()
            // English mode suggests the emoji for the word typed (issue 282).
            selectMode("English")
            check("english_emoji_mode", find("Typing mode")?.accessibilityValue == "English")
            clear(); write("dog"); wait(0.2)
            check("english_emoji_without_word_suggestions", emojiShown() == "🐶" && choices().isEmpty)
            keyboard.testAutocorrection = .default
            clear(); write("dog"); wait(0.2)
            check("english_emoji_keeps_word_suggestions", emojiShown() == "🐶" && choices().contains("Choose dog"))
            press("Replace with emoji 🐶"); wait()
            textIs("english_emoji_replaces_word", "🐶 ")
            check("english_emoji_word_stays_on_offer", find("Choose dog") != nil)
            press("Choose dog"); wait()
            textIs("english_emoji_word_comes_back", "dog")
            check("english_emoji_suggested_after_undo", emojiShown() == "🐶")
            clear(); write("nepal"); wait(0.2)
            check("english_emoji_shown_without_suggestions", emojiShown() == "🇳🇵")
            press("Space"); textIs("english_space_never_writes_emoji", "nepal ")
            clear("me@nepal"); check("english_no_emoji_in_email_text", emojiShown() == nil)
            clear("https://nepal"); check("english_no_emoji_in_link", emojiShown() == nil)
            clear(); keyboard.testLiteralField = true; keyboard.textDidChange(nil); write("dog"); wait(0.2)
            check("english_no_emoji_in_literal_field", emojiShown() == nil)
            keyboard.testLiteralField = false; keyboard.textDidChange(nil)
            keyboard.testAutocorrection = nil
            clear(); press("Typing mode")
            check("english_emoji_back_to_nepali_en", find("Typing mode")?.accessibilityValue == "Nepali + EN")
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
        selectMode("English"); clear("ab"); keyboard.testMoveCursor(-1); press("x"); keyboard.testMoveCursor(1); press("y"); textIs("cursor_moves", "axby")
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
        check("chip_switches_mode", mode()?.accessibilityValue == "Traditional" && notice() == nil)
        selectMode("English")
        let hostAutocorrection = keyboard.testAutocorrection; keyboard.testAutocorrection = .default
        clear(); write("teh"); check("chip_in_english", chip()?.isHidden == false && chip()?.currentTitle == "EN")
        keyboard.testAutocorrection = hostAutocorrection
        clear(); press("Typing mode"); write("ma"); check("chip_in_nepali_en", chip()?.isHidden == false && chip()?.currentTitle == "ने+EN")
        clear(); press("Typing mode"); check("chip_hidden_when_bar_idle", chip()?.isHidden == true && mode()?.accessibilityValue == "All Nepali")
        // The mode name steps English -> Nepali + EN -> All Nepali -> Traditional -> English.
        press("Typing mode"); check("all_nepali_to_traditional", language() == "Traditional" && mode()?.accessibilityValue == "Traditional" && find("क") != nil && find("q") == nil)
        press("Typing mode"); check("traditional_to_english", language() == "English" && mode()?.accessibilityValue == "English" && find("q") != nil)
        press("Typing mode"); check("english_to_nepali_en", language() == "Nepali + EN" && mode()?.accessibilityValue == "Nepali + EN")
        press("Typing mode"); check("nepali_en_to_all_nepali", language() == "All Nepali" && mode()?.accessibilityValue == "All Nepali")
        // A new keyboard (iOS reloads it often) starts in the mode last picked.
        let reloaded = KeyboardViewController(); reloaded.loadViewIfNeeded()
        check("all_nepali_survives_reload", language(in: reloaded.view) == "All Nepali")
        size(440); capture("neptype-native-keyboard-typing-mode.png"); size(380)
        selectMode("English"); check("bar_names_english", mode()?.accessibilityValue == "English")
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
        // Picking a mode goes straight back to the keys without a popup over them (#195, #283).
        choose("All Nepali"); check("settings_change_mode", keyboard.settingsPanel == nil && !grid.isHidden && mode()?.accessibilityValue == "All Nepali")
        check("settings_no_mode_notice", notice() == nil)
        check("settings_mode_saved", KeyboardViewController.savedMode == .allNepali)
        press("Keyboard settings"); check("settings_show_new_mode", chosen("All Nepali") && !chosen("English"))
        choose("Nepali + EN"); check("settings_back_to_nepali_en", mode()?.accessibilityValue == "Nepali + EN" && keyboard.settingsPanel == nil)
        press("Keyboard settings"); check("settings_fit_narrow", fits(320)); size(380)
        press("Close settings"); check("settings_close", keyboard.settingsPanel == nil && !grid.isHidden); textIs("settings_keep_text", "ab ")
        press("Keyboard settings"); keyboard.testLiteralField = true; keyboard.textDidChange(nil); check("literal_field_closes_settings", keyboard.settingsPanel == nil)
        keyboard.testLiteralField = false; keyboard.textDidChange(nil)

        // A newer version noted by the app (#266): a dot on the gear and a first row in the settings.
        for (version, other, newer) in [("0.1.10", "0.1.9", true), ("0.2.0", "0.2", false), ("0.1.5", "0.1.6", false), ("", "0.1.6", false), ("0.1.7b", "0.1.6", false), ("0.1.", "0.1", false)] {
            check("newer_\(version)_than_\(other)", UpdateNotice.isNewer(version, than: other) == newer)
        }
        let noticeSuite = "app.neptype.simulatorhost.notice", noticeDefaults = UserDefaults(suiteName: noticeSuite)!
        noticeDefaults.removePersistentDomain(forName: noticeSuite)
        func updateDot() -> Bool { descendants(view).first { $0.accessibilityIdentifier == "keyboard-update-dot" }?.isHidden == false }
        func updateRow() -> UIView? { keyboard.settingsPanel.flatMap { descendants($0).first { $0.accessibilityIdentifier == "keyboard-update" } } }
        func appear(_ saved: String?, _ notice: UpdateNotice) { notice.save(saved); keyboard.testUpdateNotice = notice; keyboard.viewWillAppear(false) }
        let notice = UpdateNotice(defaults: noticeDefaults, installed: "0.1.6"), gearWithDot = "Keyboard settings, update available"
        clear(); size(393); appear("0.1.7", notice)
        check("update_dot_and_name", updateDot() && find(gearWithDot) != nil && find("Keyboard settings") == nil)
        capture("neptype-keyboard-update-dot.png")
        press(gearWithDot); size(393); capture("neptype-keyboard-update-row.png")
        check("update_row_text", updateRow().map { descendants($0).compactMap { ($0 as? UILabel)?.text } } == ["New version 0.1.7 available", "Open the NepType app to update."])
        check("update_row_comes_first", (updateRow()?.superview as? UIStackView)?.arrangedSubviews.first === updateRow())
        check("update_row_has_no_button", updateRow().map { row in !descendants(row).contains { $0 is UIControl } } == true)
        check("update_row_fits_narrow", fits(320) && updateRow().map { rect($0).minX >= 0 && rect($0).maxX <= 320 } == true); size(393)
        press("Close settings")
        for (name, saved, source) in [("none", nil, notice), ("installed", "0.1.6", notice), ("unreadable", "0.1.7", UpdateNotice(defaults: nil, installed: "0.1.6"))] {
            appear(saved, source)
            check("no_update_dot_\(name)", !updateDot() && find("Keyboard settings") != nil)
            press("Keyboard settings"); check("no_update_row_\(name)", keyboard.settingsPanel != nil && updateRow() == nil); press("Close settings")
        }
        noticeDefaults.removePersistentDomain(forName: noticeSuite); keyboard.testUpdateNotice = nil; size(380)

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
        up(previewTouch); check("preview_off_quick_tap_keeps_colour", popup() == nil && find("a")?.isHighlighted == true); textIs("preview_off_still_types", "a")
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

        // Show Lowercase Keys (#316): off keeps capitals drawn while typing still follows Shift.
        func lowercaseSwitch(in panel: SettingsPanel?) -> UISwitch? { panel.flatMap { descendants($0).compactMap { $0 as? UISwitch }.first { $0.accessibilityIdentifier == "keyboard-show-lowercase-keys" } } }
        func setLowercase(_ on: Bool) {
            press("Keyboard settings")
            let toggle = lowercaseSwitch(in: keyboard.settingsPanel)
            toggle?.isOn = on; toggle?.sendActions(for: .valueChanged)
            press("Close settings")
        }
        do {
            let settingKey = KeyboardViewController.showLowercaseKeysKey
            UserDefaults.standard.removeObject(forKey: settingKey)
            func grey(_ color: UIColor?, _ style: UIUserInterfaceStyle) -> CGFloat {
                var red: CGFloat = -1
                color?.resolvedColor(with: UITraitCollection(userInterfaceStyle: style)).getRed(&red, green: nil, blue: nil, alpha: nil)
                return red
            }
            func shiftFilled() -> Bool { grey(find("Shift")?.backgroundColor, .light) != grey(find("Space")?.backgroundColor, .light) }
            func shiftShows(_ value: String, _ symbol: String, filled: Bool) -> Bool {
                // A tapped Shift looks pressed for a moment (#451); its own fill shows after that.
                waitUntil { find("Shift")?.isHighlighted == false }
                return find("Shift")?.accessibilityValue == value && find("Shift")?.accessibilityIdentifier == symbol && shiftFilled() == filled
            }
            func allCapitals() -> Bool { "QWERTYUIOPASDFGHJKLZXCVBNM".allSatisfy { find(String($0))?.currentTitle == String($0) } && find("q") == nil }
            func look() -> [CGRect] {
                size(393)
                guard let q = find("Q"), let label = q.titleLabel else { return [] }
                return [q.frame, label.frame, CGRect(x: 0, y: 0, width: label.font.pointSize, height: 0)]
            }
            func keys(_ letters: String) { for letter in letters { tap(find(String(letter)) != nil ? String(letter) : letter.uppercased()) } }
            /// Shift off, Shift on inside a word (a capital first letter means nothing in Nepali), caps lock, then the host's capitals.
            func outcomes() -> [String] {
                var texts: [String] = []
                clear(); keys("gane"); press("Space"); texts.append(text.text)
                clear(); keys("ga"); tap("Shift"); keys("ne"); press("Space"); texts.append(text.text)
                clear(); tap("Shift"); tap("Shift"); keys("ta"); press("Space"); texts.append(text.text); tap("Shift")
                for (before, capitals) in [("Hello ", .words), ("Hello ", .allCharacters), ("", .sentences)] as [(String, UITextAutocapitalizationType)] {
                    clear(before); keyboard.testAutoCapitalization = capitals; keyboard.textDidChange(nil); keys("mero"); press("Space"); texts.append(text.text)
                }
                keyboard.testAutoCapitalization = UITextAutocapitalizationType.none; clear(); keyboard.textDidChange(nil)
                return texts
            }
            clear(); press("Keyboard settings")
            check("lowercase_keys_on_by_default", lowercaseSwitch(in: keyboard.settingsPanel)?.isOn == true)
            check("lowercase_keys_row_fits_narrow", fits(320) && lowercaseSwitch(in: keyboard.settingsPanel).map { rect($0).maxX <= 320 && rect($0).minX > 160 } == true)
            size(393); press("Close settings")
            check("lowercase_keys_on_ipad", lowercaseSwitch(in: SettingsPanel(barHeight: 44, mode: .nepali, haptics: .unavailable, keyPreview: true)) != nil)
            tap("Shift"); check("lowercase_on_shift_keeps_its_fill", shiftShows("On", "shift.fill", filled: false))
            let capitalLook = look(); clear(); check("lowercase_on_shows_lowercase", find("q") != nil && find("Q") == nil)

            setLowercase(false)
            check("lowercase_off_draws_capitals", allCapitals() && !KeyboardViewController.savedShowLowercaseKeys)
            check("lowercase_off_capital_size_and_place", !capitalLook.isEmpty && look() == capitalLook)
            check("lowercase_off_shift_off", shiftShows("Off", "shift", filled: false))
            let held = down("A"); check("lowercase_off_preview_is_capital", popup().map { descendants($0).contains { ($0 as? UILabel)?.text == "A" } } == true)
            up(held); keyboard.testFinishConversion(); textIs("lowercase_off_types_lowercase", "a")
            clear(); tap("Shift"); check("lowercase_off_shift_on", allCapitals() && shiftShows("On", "shift.fill", filled: true))
            for style in [UIUserInterfaceStyle.light, .dark] {
                func luminance(_ value: CGFloat) -> CGFloat { value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4) }
                func contrast(_ a: UIColor?, _ b: UIColor?) -> CGFloat {
                    let values = [luminance(grey(a, style)), luminance(grey(b, style))]
                    return (values.max()! + 0.05) / (values.min()! + 0.05)
                }
                let fill = find("Shift")?.backgroundColor
                check("active_shift_visible_\(style == .dark ? "dark" : "light")", contrast(fill, KeyboardColors.key) >= 3 && contrast(fill, KeyboardColors.text) >= 3)
            }
            tap("T"); check("lowercase_off_shift_is_one_shot", allCapitals() && shiftShows("Off", "shift", filled: false)); textIs("lowercase_off_shift_types_capital", "T")
            clear(); tap("Shift"); tap("Shift"); tap("T"); check("lowercase_off_caps_lock", allCapitals() && shiftShows("Caps lock", "capslock.fill", filled: true)); tap("Shift")
            for (name, capitals) in [("words", .words), ("all_characters", .allCharacters)] as [(String, UITextAutocapitalizationType)] {
                clear("Hello "); keyboard.testAutoCapitalization = capitals; keyboard.textDidChange(nil)
                check("lowercase_off_host_capitals_\(name)", shiftShows("On", "shift.fill", filled: true))
            }
            clear(); keyboard.testAutoCapitalization = .sentences; keyboard.textDidChange(nil)
            check("lowercase_off_sentence_start", allCapitals() && shiftShows("On", "shift.fill", filled: true))
            tap("M"); check("lowercase_off_after_sentence_start", allCapitals() && shiftShows("Off", "shift", filled: false)); textIs("lowercase_off_sentence_capital", "M")
            // The host now asks for capitals, but Shift has not been redrawn.
            keyboard.testAutoCapitalization = UITextAutocapitalizationType.none; clear("Hello "); keyboard.testAutoCapitalization = .allCharacters
            check("shift_not_redrawn_yet", shiftShows("Off", "shift", filled: false))
            tap("M"); textIs("typing_matches_what_shift_showed", "Hello m")
            keyboard.testAutoCapitalization = UITextAutocapitalizationType.none; clear(); keyboard.textDidChange(nil)

            press("Numbers and symbols"); check("lowercase_off_keeps_symbols", find("1")?.currentTitle == "1" && find("Q") == nil)
            tap("1"); textIs("lowercase_off_types_digit", "1"); press("Letters")
            let reloaded = KeyboardViewController(); reloaded.loadViewIfNeeded()
            find("Keyboard settings", in: reloaded.view)?.sendActions(for: .touchUpInside)
            check("lowercase_off_survives_reload", find("Q", in: reloaded.view) != nil && find("q", in: reloaded.view) == nil && lowercaseSwitch(in: reloaded.settingsPanel)?.isOn == false)

            // The same keys type the same text in every mode, whatever is drawn on them.
            for name in ["Nepali + EN", "All Nepali", "English", "Literal"] {
                clear()
                if name != "Literal" { selectMode(name) }
                func literal(_ on: Bool) { keyboard.testLiteralField = on; keyboard.textDidChange(nil) }
                setLowercase(true); literal(name == "Literal"); let on = outcomes(); literal(false)
                setLowercase(false); literal(name == "Literal")
                check("lowercase_off_capitals_\(name)", allCapitals())
                let off = outcomes(); literal(false)
                check("lowercase_off_same_text_\(name)", on == off)
                if on != off { print("FAIL \(name): on \(on) off \(off)") }
                if ["English", "Literal"].contains(name) { check("lowercase_off_follows_shift_\(name)", off == ["gane ", "gaNe ", "TA ", "Hello Mero ", "Hello MERO ", "Mero "]) }
                else { check("lowercase_off_follows_shift_\(name)", off[0] != off[1] && off[1] == "गणे ") }
                if name == "English" {
                    let correctKey = KeyboardViewController.autoCorrectEnglishKey
                    let savedCorrect = UserDefaults.standard.object(forKey: correctKey), hostCorrect = keyboard.testAutocorrection
                    UserDefaults.standard.set(true, forKey: correctKey); keyboard.testAutocorrection = .default
                    for on in [true, false] {
                        clear(); setLowercase(on)
                        keys("teh"); press("Space"); textIs("lowercase_\(on ? "on" : "off")_corrects", "the ")
                        clear(); tap("Shift"); keys("teh"); press("Space"); textIs("lowercase_\(on ? "on" : "off")_corrects_capital", "The ")
                    }
                    UserDefaults.standard.set(savedCorrect, forKey: correctKey); keyboard.testAutocorrection = hostCorrect; clear()
                }
            }

            clear(); selectMode("Traditional")
            check("lowercase_off_keeps_traditional", find("क") != nil && find("Q") == nil)
            press("Shift"); check("lowercase_off_keeps_traditional_shift", find("आ") != nil && shiftShows("On", "shift.fill", filled: false))
            press("आ"); textIs("lowercase_off_traditional_types", "आ")
            clear(); selectMode("Nepali + EN")

            // Changed after text is typed: the text stays and the next letter follows Shift.
            for on in [true, false] {
                for shifted in [false, true] {
                    clear(); setLowercase(!on); keys("ghar"); press("Space"); let written = text.text!
                    if shifted { tap("Shift") }
                    setLowercase(on); keys("t")
                    textIs("lowercase_turned_\(on ? "on" : "off")_after_text_shift_\(shifted ? "on" : "off")", written + (shifted ? "T" : "t"))
                }
            }
            clear(); press("Shift"); setLowercase(true)
            check("lowercase_back_on", find("Q") != nil && shiftShows("On", "shift.fill", filled: false))
            wait(0.35); press("Shift"); check("lowercase_back_on_follows_shift", find("q") != nil && find("Q") == nil)
            wait(0.35); press("Shift"); setLowercase(false); check("lowercase_off_fills_shift_at_once", shiftShows("On", "shift.fill", filled: true))
            clear(); setLowercase(true)

            // Turned off in another app's copy of the keyboard.
            clear(); UserDefaults.standard.set(false, forKey: settingKey); keyboard.viewWillAppear(false)
            check("lowercase_off_from_another_copy", allCapitals())
            press("Shift"); check("lowercase_off_from_another_copy_shift", shiftShows("On", "shift.fill", filled: true)); clear()
            press("Keyboard settings"); check("lowercase_off_from_another_copy_switch", lowercaseSwitch(in: keyboard.settingsPanel)?.isOn == false); press("Close settings")
            setLowercase(true); UserDefaults.standard.removeObject(forKey: settingKey); clear(); size(380)
        }

        // Number row above the letters, off by default.
        func numberRowSwitch(in panel: SettingsPanel?) -> UISwitch? { panel.flatMap { descendants($0).compactMap { $0 as? UISwitch }.first { $0.accessibilityIdentifier == "keyboard-number-row" } } }
        func setNumberRow(_ on: Bool) {
            if keyboard.settingsPanel == nil { press("Keyboard settings") }
            numberRowSwitch(in: keyboard.settingsPanel)?.isOn = on
            numberRowSwitch(in: keyboard.settingsPanel)?.sendActions(for: .valueChanged)
            if keyboard.settingsPanel != nil { press("Close settings") }
            size(view.bounds.width)
        }
        UserDefaults.standard.removeObject(forKey: KeyboardViewController.numberRowKey)
        keyboard.viewWillAppear(false); size(393)
        check("number_row_off_by_default", find("1") == nil && find("q") != nil && !KeyboardViewController.savedNumberRow)
        press("Keyboard settings")
        check("number_row_setting_named", numberRowSwitch(in: keyboard.settingsPanel)?.accessibilityLabel == "Number row" && numberRowSwitch(in: keyboard.settingsPanel)?.isOn == false)
        keyboard.overrideUserInterfaceStyle = .light
        for width in [320, 430] as [CGFloat] { size(width); capture("neptype-number-row-settings-\(Int(width)).png") }
        press("Close settings"); setNumberRow(true); size(393)
        check("number_row_turned_on", find("1") != nil && find("0") != nil && find("q") != nil && rect(find("1")!).maxY <= rect(find("q")!).minY + 0.5)
        size(320); capture("neptype-number-row-nepali-en-320.png")
        size(430); capture("neptype-number-row-nepali-en-430.png")
        selectMode("English"); size(393); capture("neptype-number-row-english-393.png")
        selectMode("All Nepali"); check("number_row_all_nepali_digits", find("१") != nil && find("q") != nil)
        size(393); capture("neptype-number-row-all-nepali-393.png")
        selectMode("Traditional"); check("number_row_traditional", find("१") != nil && find("ट") != nil && find("q") == nil)
        size(393); capture("neptype-number-row-traditional-393.png")
        selectMode("Nepali + EN")
        clear(); press("3"); press("Space"); textIs("number_row_nepali_en_tap", "3 ")
        // A tapped digit never ends the Roman word, so names, file types and addresses stay whole.
        for word in ["ghar2", "covid19", "mp3"] { clear(); write(word); press("Space"); textIs("number_row_keeps_\(word)", word + " ") }
        clear(); write("ram123"); press("Numbers and symbols"); press("@"); press("Letters"); write("gmail"); press("Numbers and symbols"); press("."); press("Letters"); write("com")
        press("Space"); textIs("number_row_keeps_an_email_address", "ram123@gmail.com "); clear()
        selectMode("English"); clear(); write("office"); press("2"); textIs("number_row_after_english_word", "office2")
        selectMode("All Nepali"); clear(); press("३"); press("Space"); textIs("number_row_all_nepali_tap", "३ ")
        clear(); write("covid"); check("number_row_ascii_inside_a_roman_word", find("1") != nil && find("१") == nil)
        write("19"); press("Space"); textIs("number_row_all_nepali_keeps_covid19", "covid19 "); check("number_row_nepali_again_after_the_word", find("१") != nil && find("1") == nil)
        selectMode("Traditional"); clear(); press("१"); textIs("number_row_traditional_tap", "१")
        selectMode("Nepali + EN")
        setNumberRow(false)
        check("number_row_off_hides_digits", find("1") == nil && find("q") != nil)
        check("number_row_off_saved", KeyboardViewController.savedNumberRow == false)
        setNumberRow(true)
        check("number_row_on_again", find("1") != nil && find("q") != nil)
        size(667); check("number_row_hidden_on_a_phone_on_its_side", find("1") == nil && find("q") != nil); size(393)
        check("number_row_back_when_upright", find("1") != nil && rect(find("1")!).maxY <= rect(find("q")!).minY + 0.5)
        keyboard.overrideUserInterfaceStyle = .unspecified
        setNumberRow(false); UserDefaults.standard.removeObject(forKey: KeyboardViewController.numberRowKey)
        size(380); clear()

        // The mode decides what a digit key types: ०–९ in All Nepali and Traditional, 0–9 in the others.
        // A held digit key types the same digit in the other script. A choice saved by the removed
        // Nepali digits switch is ignored.
        let removedDigitsKey = "neptype.keyboard.nepaliDigits"
        UserDefaults.standard.removeObject(forKey: removedDigitsKey)
        // The digit keys left to right, as on screen; checks their order, not only that they exist.
        func digitRow() -> [UIButton] {
            descendants(keyboard.view).compactMap { $0 as? UIButton }
                .filter { $0.window != nil && ($0.accessibilityLabel ?? "").count == 1 && ($0.accessibilityLabel!.first!.isNumber) }
                .sorted { $0.convert($0.bounds, to: nil).minX < $1.convert($1.bounds, to: nil).minX }
        }
        func keysShow(_ digits: String) -> Bool { digitRow().compactMap(\.accessibilityLabel).joined() == digits }
        func tapDigitKey(_ position: Int) { digitRow()[position].sendActions(for: .touchUpInside) }
        func captureScreen(_ name: String) {
            // The text and the keyboard, without the empty space above the text.
            let window = view.window!, top: CGFloat = 80, format = UIGraphicsImageRendererFormat(); format.scale = 2
            let image = UIGraphicsImageRenderer(size: CGSize(width: window.bounds.width, height: view.frame.maxY - top), format: format).image { _ in
                window.drawHierarchy(in: window.bounds.offsetBy(dx: 0, dy: -top), afterScreenUpdates: true)
            }
            try? image.pngData()?.write(to: URL(fileURLWithPath: NSTemporaryDirectory() + name))
        }
        func heldChoices() -> [String] {
            let menu = descendants(view).first { $0.accessibilityIdentifier == "direct-alternates-popup" && !$0.isHidden } as? UIStackView
            return menu?.arrangedSubviews.compactMap { ($0 as? UILabel)?.text } ?? []
        }
        /// The small digit in the corner of a digit key, if it shows one.
        func cornerHint(_ label: String) -> String? {
            find(label).flatMap { descendants($0).compactMap { $0 as? UILabel }.first { $0.accessibilityIdentifier == "key-corner-hint" && !$0.isHidden }?.text }
        }
        /// Holds a digit key until its choice shows, then lifts. Returns what it offered.
        func holdDigit(_ label: String) -> [String] {
            let touch = down(label); wait(0.46)
            let offered = heldChoices()
            up(touch); keyboard.testFinishConversion()
            return offered
        }
        clear(); size(393); check("digits_start_in_nepali_en", mode()?.accessibilityValue == "Nepali + EN")
        press("Numbers and symbols"); check("digits_off_in_nepali_en", keysShow("1234567890") && find("३") == nil)
        press("3"); press("Space"); textIs("digits_ascii_in_nepali_en", "3 ")
        // Held in Nepali + EN, a digit key types its Nepali digit as text; the next tap is 0–9 again.
        clear(); press("Numbers and symbols")
        check("nepali_en_corner_shows_nepali_digit", cornerHint("3") == "३" && cornerHint("0") == "०")
        check("nepali_en_hold_offers_nepali_digit", holdDigit("3") == ["३"]); textIs("nepali_en_hold_types_nepali_digit", "३")
        press("0"); textIs("nepali_en_tap_after_hold_stays_ascii", "३0"); press("Letters")
        clear(); press("Numbers and symbols"); press("2"); press("0")
        check("nepali_en_hold_after_digits_offered", holdDigit("8") == ["८"]); textIs("nepali_en_hold_after_typed_digits", "20८"); press("Letters")
        clear(); write("ghar"); press("Numbers and symbols")
        check("nepali_en_hold_after_word_offered", holdDigit("2") == ["२"]); textIs("nepali_en_hold_after_word", "घर२"); press("Letters")
        // VoiceOver has the same choice as an action on the key.
        clear(); press("Numbers and symbols")
        let digitAction = find("3")?.accessibilityCustomActions?.first
        check("nepali_en_digit_action_named", digitAction?.name == "३" && find("3")?.accessibilityHint == "Hold for ३.")
        check("nepali_en_digit_action_runs", digitAction.flatMap { $0.actionHandler?($0) } == true); textIs("nepali_en_digit_action_types", "३"); press("Letters")
        for width in [320, 430] as [CGFloat] {
            clear(); size(width); press("Numbers and symbols")
            let held = down("3"); wait(0.46); capture("neptype-held-digit-nepali-en-\(Int(width)).png")
            grid.touchesCancelled([held], with: nil); press("Letters")
        }
        clear(); size(393); press("Keyboard settings")
        check("settings_have_no_digits_switch", !descendants(keyboard.settingsPanel!).contains { $0.accessibilityIdentifier == "keyboard-nepali-digits" })
        choose("All Nepali")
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
        // Held in All Nepali, a digit key types 0–9 as text, also after Nepali digits.
        clear(); press("Numbers and symbols")
        check("all_nepali_corner_shows_ascii_digit", cornerHint("३") == "3")
        check("all_nepali_hold_offers_ascii_digit", holdDigit("३") == ["3"]); press("Space"); textIs("all_nepali_hold_types_ascii_digit", "3 ")
        clear(); press("Numbers and symbols"); press("१"); press("२")
        check("all_nepali_hold_after_digits_offered", holdDigit("३") == ["3"]); textIs("all_nepali_hold_after_nepali_digits", "१२3")
        let heldInAllNepali = down("४"); wait(0.46); capture("neptype-held-digit-all-nepali.png")
        grid.touchesCancelled([heldInAllNepali], with: nil); press("Letters")
        keyboard.testLiteralField = true; keyboard.textDidChange(nil)
        clear(); press("Numbers and symbols"); check("literal_field_ascii_digit_keys", keysShow("1234567890"))
        check("literal_field_hold_offers_nothing", holdDigit("3").isEmpty && find("3")?.accessibilityCustomActions == nil && cornerHint("3") == nil)
        textIs("literal_field_types_ascii_digit", "3"); press("Letters")
        keyboard.testLiteralField = false; keyboard.textDidChange(nil)
        // Turned off in an earlier version, the switch no longer changes what the keys type.
        UserDefaults.standard.set(false, forKey: removedDigitsKey); keyboard.viewWillAppear(false)
        clear(); press("Numbers and symbols"); check("all_nepali_ignores_digits_saved_off", keysShow("१२३४५६७८९०"))
        press("३"); press("Space"); textIs("all_nepali_types_nepali_digit_with_digits_saved_off", "३ ")
        UserDefaults.standard.set(true, forKey: removedDigitsKey); keyboard.viewWillAppear(false)
        clear(); selectMode("Nepali + EN"); press("Numbers and symbols"); check("nepali_en_ignores_digits_saved_on", keysShow("1234567890") && find("५") == nil)
        captureScreen("neptype-nepali-digits-nepali-en.png")
        press("5"); press("Space"); textIs("nepali_en_types_ascii_digit", "5 ")
        UserDefaults.standard.removeObject(forKey: removedDigitsKey)
        // English holds type ०–९ too, after the word being typed.
        clear(); selectMode("English"); press("Numbers and symbols"); check("english_digit_keys_ascii", keysShow("1234567890"))
        press("7"); textIs("english_types_ascii_digit", "7"); clear()
        check("english_corner_shows_nepali_digit", cornerHint("7") == "७" && find("7")?.accessibilityCustomActions?.first?.name == "७")
        check("english_hold_offers_nepali_digit", holdDigit("7") == ["७"]); textIs("english_hold_types_nepali_digit", "७"); press("Letters")
        clear(); write("office"); press("Numbers and symbols"); _ = holdDigit("2"); textIs("english_hold_after_word", "office२"); press("Letters")
        keyboard.testLiteralField = true; keyboard.textDidChange(nil)
        clear(); press("Numbers and symbols"); check("english_literal_field_hold_offers_nothing", holdDigit("3").isEmpty && cornerHint("3") == nil); textIs("english_literal_field_types_ascii_digit", "3"); press("Letters")
        keyboard.testLiteralField = false; keyboard.textDidChange(nil)
        // The number row holds the same digits.
        UserDefaults.standard.set(true, forKey: KeyboardViewController.numberRowKey); keyboard.viewWillAppear(false); size(393)
        clear(); write("office"); check("number_row_english_hold_offers_nepali_digit", cornerHint("2") == "२" && holdDigit("2") == ["२"]); textIs("number_row_english_hold_after_word", "office२")
        clear(); selectMode("Nepali + EN"); write("ghar"); _ = holdDigit("2"); textIs("number_row_hold_ends_the_word", first("ghar") + "२")
        clear(); selectMode("All Nepali"); check("number_row_all_nepali_hold_offers_ascii_digit", holdDigit("५") == ["5"]); textIs("number_row_all_nepali_hold_types_ascii_digit", "5")
        UserDefaults.standard.removeObject(forKey: KeyboardViewController.numberRowKey); keyboard.viewWillAppear(false)
        clear(); selectMode("Nepali + EN"); size(393)

        // Held, the letters q to p type the digits 1 to 0 while no number row shows them.
        do {
            func middle(_ label: String) -> CGPoint { CGPoint(x: rect(find(label)!).midX, y: rect(find(label)!).midY) }
            func move(_ touch: FakeTouch, _ x: CGFloat, _ y: CGFloat = 0) {
                touch.point = CGPoint(x: touch.point.x + x, y: touch.point.y + y); grid.touchesMoved([touch], with: nil)
            }
            /// Holds a letter, slides to one of its digits and lifts.
            func holdLetter(_ label: String, sliding digit: String) {
                let touch = down(label); wait(0.46)
                if let menu = descendants(view).first(where: { $0.accessibilityIdentifier == "direct-alternates-popup" && !$0.isHidden }),
                   let cell = descendants(menu).first(where: { ($0 as? UILabel)?.text == digit }) {
                    touch.point = CGPoint(x: rect(cell).midX, y: rect(cell).midY); grid.touchesMoved([touch], with: nil)
                }
                up(touch); keyboard.testFinishConversion()
            }
            func actions(_ label: String) -> [String] { find(label)?.accessibilityCustomActions?.map(\.name) ?? [] }
            func trailShows() -> Bool { descendants(view).contains { String(describing: type(of: $0)).contains("SwipeTrailView") && !$0.isHidden } }
            let letters = "qwertyuiop".map(String.init)

            clear()
            check("letter_digits_nepali_en_corners", letters.compactMap(cornerHint).joined() == "1234567890")
            check("letter_digits_only_on_the_top_row", "asdfghjklzxcvbnm".allSatisfy { cornerHint(String($0)) == nil && actions(String($0)).isEmpty })
            check("letter_digits_nepali_en_offers_both", holdDigit("e") == ["3", "३"]); textIs("letter_digits_nepali_en_lift", "3")
            clear(); holdLetter("e", sliding: "३"); textIs("letter_digits_nepali_en_slide", "३")
            clear(); _ = holdDigit("q"); _ = holdDigit("p"); textIs("letter_digits_edges", "10")
            clear(); check("letter_digits_none_on_a", holdDigit("a").isEmpty); textIs("letter_digits_a_still_types", "a")
            clear(); tap("e"); textIs("letter_digits_tap_types_the_letter", "e")
            clear(); tap("Shift"); check("letter_digits_shift_offers_the_same", holdDigit("E") == ["3", "३"]); textIs("letter_digits_shift_types_the_same", "3")

            // The digit key's own digit stays in the word; the other script ends it.
            clear(); write("covid"); _ = holdDigit("q"); _ = holdDigit("o"); press("Space"); textIs("letter_digits_keep_covid19", "covid19 ")
            clear(); write("ghar"); holdLetter("w", sliding: "२"); textIs("letter_digits_other_script_ends_the_word", "घर२")

            // Small movements keep the digit above the key, also where the finger lies under the other one.
            // Swipe typing is on here, as for most people: without it a drift changes the key before the digits open.
            let hostAutocorrection = keyboard.testAutocorrection; keyboard.testAutocorrection = .default; keyboard.textDidChange(nil); clear()
            var touch: FakeTouch, beside = ""
            for (index, letter) in letters.dropLast().enumerated() {
                clear(); touch = down(CGPoint(x: rect(find(letter)!).maxX + 2, y: middle(letter).y))
                // The letter model can give the gap to the next key.
                guard find(letter)?.isHighlighted == true else { grid.touchesCancelled([touch], with: nil); continue }
                wait(0.46); move(touch, 1); up(touch); keyboard.testFinishConversion(); beside += text.text == String(index + 1) ? "+" : "-"
            }
            check("letter_digits_jitter_beside_the_key", beside.contains("+") && !beside.contains("-"))
            for (name, x, y) in [("left", -35, 0), ("right", 35, 0), ("down", 0, 35)] as [(String, CGFloat, CGFloat)] {
                clear(); touch = down("w"); move(touch, x, y); wait(0.46); move(touch, 1); up(touch); textIs("letter_digits_drift_\(name)", "2")
            }
            clear(); touch = down("e"); wait(0.46); move(touch, 0, 100); up(touch); textIs("letter_digits_slide_away_types_nothing", "")
            clear(); touch = down("e"); wait(0.46); move(touch, 34); move(touch, -32); up(touch); textIs("letter_digits_slide_back", "3")

            // Once open, the digits take the finger: no swipe and no trail.
            clear(); touch = down("e"); wait(0.46); check("letter_digits_replace_the_preview", popup() == nil && heldChoices().count == 2)
            for _ in 0..<5 { move(touch, 7) }
            check("letter_digits_slide_draws_no_trail", !trailShows()); up(touch); wait(0.3); textIs("letter_digits_slide_writes_no_word", "३")
            keyboard.testAutocorrection = hostAutocorrection; keyboard.textDidChange(nil)

            // VoiceOver has the same choices, and a double tap still types the letter.
            clear(); check("letter_digits_actions", actions("e") == ["3", "३"] && find("e")?.accessibilityHint == "Hold for 3 or ३.")
            check("letter_digits_action_runs", find("e")?.accessibilityCustomActions?.last.flatMap { $0.actionHandler?($0) } == true); textIs("letter_digits_action_types", "३")
            clear(); write("covid"); _ = find("q")?.accessibilityCustomActions?.first.flatMap { $0.actionHandler?($0) }; press("Space"); textIs("letter_digits_action_stays_in_the_word", "covid1 ")
            clear(); _ = find("e")?.accessibilityActivate(); keyboard.testFinishConversion(); textIs("letter_digits_activation_types_the_letter", "e")

            // 375 points is an iPhone SE, 440 a Pro Max.
            for width in [375, 440] as [CGFloat] {
                clear(); size(width); keyboard.overrideUserInterfaceStyle = .light; wait(0.05); capture("neptype-letter-digits-nepali-en-\(Int(width)).png")
                let held = down("e"); wait(0.46); capture("neptype-letter-digits-held-\(Int(width)).png"); grid.touchesCancelled([held], with: nil)
            }
            tap("Shift"); size(320); capture("neptype-letter-digits-capitals-320.png"); tap("Shift")
            keyboard.overrideUserInterfaceStyle = .unspecified; size(393)

            // All Nepali has ०–९ under the finger, and 0–9 inside a Roman word.
            clear(); selectMode("All Nepali"); size(393)
            check("letter_digits_all_nepali_corners", letters.compactMap(cornerHint).joined() == "१२३४५६७८९०")
            check("letter_digits_all_nepali_offers_both", holdDigit("e") == ["३", "3"]); textIs("letter_digits_all_nepali_lift", "३")
            clear(); holdLetter("e", sliding: "3"); press("Space"); textIs("letter_digits_all_nepali_slide", "3 ")
            clear(); write("mp"); check("letter_digits_ascii_inside_a_roman_word", cornerHint("e") == "3" && holdDigit("e") == ["3", "३"]); press("Space"); textIs("letter_digits_all_nepali_keep_mp3", "mp3 ")
            // The letters are still waiting to be converted when the finger lifts.
            clear(); keyboard.testConversionDelay = 0.8; up(down("m")); up(down("p")); touch = down("e"); wait(0.46); let shown = heldChoices().first; up(touch)
            keyboard.testConversionDelay = 0; keyboard.testFinishConversion(); press("Space")
            print("quick letters showed \(shown ?? "nothing")"); textIs("letter_digits_after_quick_letters", "mp3 ")
            clear(); keyboard.overrideUserInterfaceStyle = .light; for width in [375, 440] as [CGFloat] { size(width); capture("neptype-letter-digits-all-nepali-\(Int(width)).png") }; keyboard.overrideUserInterfaceStyle = .unspecified; size(393)

            // Literal fields and English offer 0–9 only.
            keyboard.testLiteralField = true; keyboard.textDidChange(nil)
            clear(); check("letter_digits_literal_field", holdDigit("e") == ["3"] && cornerHint("e") == "3" && actions("e") == ["3"]); textIs("letter_digits_literal_field_types", "3")
            keyboard.testLiteralField = false; keyboard.textDidChange(nil)
            clear(); selectMode("English"); size(393)
            check("letter_digits_english_offers_one", holdDigit("e") == ["3"] && actions("e") == ["3"]); textIs("letter_digits_english_types", "3")
            clear(); write("office"); _ = holdDigit("w"); textIs("letter_digits_english_after_a_word", "office2")
            clear(); keyboard.overrideUserInterfaceStyle = .light; for width in [375, 440] as [CGFloat] { size(width); capture("neptype-letter-digits-english-\(Int(width)).png") }; keyboard.overrideUserInterfaceStyle = .unspecified; size(393)

            // A swipe that lasts longer than a hold stays a swipe.
            keyboard.testAutocorrection = .default; keyboard.textDidChange(nil)
            clear(); wait(0.3); let path = "world".map { middle(String($0)) }
            touch = down(path[0]); for target in path.dropFirst() {
                let from = touch.point; for step in 1...5 { touch.point = CGPoint(x: from.x + (target.x - from.x) * CGFloat(step) / 5, y: from.y + (target.y - from.y) * CGFloat(step) / 5); grid.touchesMoved([touch], with: nil) }
                wait(0.15)
            }
            check("letter_digits_slow_swipe_opens_nothing", heldChoices().isEmpty); up(touch); waitUntil { text.text == "world " }; textIs("letter_digits_slow_swipe_writes_its_word", "world ")
            clear(); wait(0.3); touch = down("w"); move(touch, 60, 20); wait(0.46)
            check("letter_digits_resting_swipe_opens_nothing", heldChoices().isEmpty); grid.touchesCancelled([touch], with: nil)
            keyboard.testAutocorrection = hostAutocorrection; keyboard.textDidChange(nil); clear()

            // The digits open without the key preview too.
            UserDefaults.standard.set(false, forKey: KeyboardViewController.keyPreviewKey); keyboard.viewWillAppear(false)
            clear(); check("letter_digits_without_key_preview", holdDigit("e") == ["3"])
            UserDefaults.standard.removeObject(forKey: KeyboardViewController.keyPreviewKey); keyboard.viewWillAppear(false)

            // They come and go with the number row, at once when the phone turns.
            clear(); selectMode("Nepali + EN"); setNumberRow(true); size(393)
            func none() -> Bool { letters.allSatisfy { cornerHint($0) == nil && actions($0).isEmpty } }
            check("letter_digits_gone_with_the_row", find("1") != nil && none() && holdDigit("e").isEmpty); textIs("letter_digits_letter_types_with_the_row", "e")
            clear(); size(667); check("letter_digits_on_its_side", find("1") == nil && cornerHint("e") == "3" && holdDigit("e") == ["3", "३"])
            clear(); size(393); check("letter_digits_gone_when_upright", find("1") != nil && none())
            setNumberRow(false); UserDefaults.standard.removeObject(forKey: KeyboardViewController.numberRowKey)
            check("letter_digits_back_without_the_row", cornerHint("e") == "3" && actions("e") == ["3", "३"]); clear(); size(393)
        }

        // Expected tap positions transcribed independently from Anup’s Gboard 18.6.5
        // reference in PR #183. The moves away from MPP are intentional.
        let referenceLayers: [(NepaliKeyLayout.Layer, [[String]])] = [
            (.letters, [
                ["ट", "ध", "भ", "च", "त", "थ", "ग", "ष", "य", "उ", "इ"],
                ["ब", "क", "म", "ा", "न", "ज", "व", "प", "ि", "स", "ु"],
                ["श", "ह", "अ", "ख", "द", "ल", "े", "्", "र"],
            ]),
            (.shifted, [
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
        for (layer, expected) in referenceLayers {
            let actual = NepaliKeyLayout.rows(for: layer)
            check("traditional_\(layer)_gboard_row_counts", actual.map(\.count) == expected.map(\.count))
        }
        let essential = "अ आ इ ई उ ऊ ऋ ए ऐ ओ औ क ख ग घ ङ च छ ज झ ञ ट ठ ड ढ ण त थ द ध न प फ ब भ म य र ल व श ष स ह ा ि ी ु ू ृ े ै ो ौ ं ँ ः ् ़ ।"
        let required = Set(essential.unicodeScalars.split(separator: " ").map { String(String.UnicodeScalarView($0)) })
        let layers: [NepaliKeyLayout.Layer] = [.letters, .shifted, .symbols, .supplemental]
        let tapOutputs = Set(layers.flatMap { NepaliKeyLayout.rows(for: $0).flatMap { $0 } })
        check("traditional_every_essential_character_is_reachable", required.isSubset(of: tapOutputs))
        check("traditional_valid_tap_outputs",
              tapOutputs.allSatisfy { !$0.isEmpty && !$0.unicodeScalars.contains("\u{FFFD}") })
        check("matra_keycap_shows_dotted_circle", NepaliKeyLayout.keycap(for: "ि") == "◌ि")
        check("conjunct_keycap_does_not_change_text", NepaliKeyLayout.keycap(for: "क्ष") == "क्ष")

        // Traditional is a typing mode: chosen in the bar or the settings, like the others.
        clear()
        let savedMode = UserDefaults.standard.string(forKey: KeyboardViewController.nepaliModeKey)
        UserDefaults.standard.removeObject(forKey: KeyboardViewController.nepaliModeKey)
        check("new_install_starts_in_nepali_en", KeyboardViewController.savedMode == .nepali)
        UserDefaults.standard.set("not-a-mode", forKey: KeyboardViewController.nepaliModeKey)
        check("unknown_saved_mode_reads_nepali_en", KeyboardViewController.savedMode == .nepali)
        UserDefaults.standard.set(savedMode, forKey: KeyboardViewController.nepaliModeKey)
        check("mode_short_names", TypingMode.allCases.map(\.shortName) == ["EN", "ने+EN", "ने", "कख"])
        press("Keyboard settings")
        check("settings_have_no_layout_picker", !descendants(keyboard.settingsPanel!).contains { $0.accessibilityIdentifier == "keyboard-nepali-layout" })
        for width in [CGFloat(320), 393, 440] {
            size(width)
            let names = descendants(keyboard.settingsPanel!).compactMap { $0 as? UIButton }.filter { button in TypingMode.allCases.contains { $0.name == button.currentTitle } }
            check("settings_offer_four_modes_\(Int(width))", names.compactMap(\.currentTitle) == TypingMode.allCases.map(\.name))
            check("settings_mode_names_readable_\(Int(width))", names.allSatisfy { button in
                let label = button.titleLabel!, natural = (button.currentTitle! as NSString).size(withAttributes: [.font: label.font!]).width
                return natural * label.minimumScaleFactor <= label.bounds.width + 0.5 && label.bounds.width <= button.bounds.width
            })
        }
        size(380)
        choose("Traditional")
        check("settings_choose_traditional", keyboard.settingsPanel == nil && !grid.isHidden && find("क") != nil && KeyboardViewController.savedMode == .traditional)
        // Only a change to or from Traditional leaves the page and Shift.
        press("Shift"); press("Shift")
        check("traditional_shift_locks", find("आ") != nil)
        press("Numbers and symbols"); press("More symbols"); press("Punctuation"); press("Typing mode")
        check("leaving_traditional_shows_plain_letters", mode()?.accessibilityValue == "English" && find("q")?.currentTitle == "q" && find("Letters") == nil)
        selectMode("Nepali + EN"); press("Numbers and symbols"); press("Typing mode")
        check("other_modes_keep_the_page", mode()?.accessibilityValue == "All Nepali" && find("Letters") != nil)
        press("Typing mode")
        check("entering_traditional_shows_letters", mode()?.accessibilityValue == "Traditional" && find("क") != nil && find("Letters") == nil)
        selectMode("All Nepali"); clear(); write("ghar")
        chip()?.sendActions(for: .touchUpInside); keyboard.testFinishConversion()
        check("switching_writes_the_word_first", mode()?.accessibilityValue == "Traditional" && !keyboard.testHasComposition)
        press("क"); textIs("traditional_continues_after_the_word", "घरक")
        clear("घर।"); keyboard.textDidChange(nil); wait(0.1)
        check("traditional_offers_no_marks", !descendants(keyboard.view).contains { ($0 as? UIButton)?.isHidden == false && ($0.accessibilityLabel ?? "").hasPrefix("Choose ") })
        clear()
        check("traditional_is_active", mode()?.accessibilityValue == "Traditional" && fits(320))
        size(380)
        // No label on any Traditional page touches its key's edges or is cut off.
        func crowdedKeys() -> [String] {
            grid.subviews.compactMap { $0 as? UIButton }.compactMap { button in
                guard !button.isHidden, let label = button.titleLabel, let title = button.currentTitle, !title.isEmpty else { return nil }
                let frame = label.convert(label.bounds, to: button)
                let natural = (title as NSString).size(withAttributes: [.font: label.font!]).width
                let clear = frame.minX >= 1.5 && button.bounds.width - frame.maxX >= 1.5
                return clear && natural * label.minimumScaleFactor <= frame.width + 0.5 ? nil : title
            }
        }
        func checkLabels(_ page: String, _ width: CGFloat) {
            size(width)
            let crowded = crowdedKeys()
            check("labels_clear_of_edges_\(page)_\(Int(width))", crowded.isEmpty)
            if !crowded.isEmpty { print("FAIL crowded \(page) \(width): \(crowded)") }
        }
        for width in [CGFloat(320), 375, 393] {
            checkLabels("letters", width)
            press("Shift"); checkLabels("shift", width); clear()
            press("Numbers and symbols"); checkLabels("numbers", width)
            press("More symbols"); checkLabels("more", width)
            press("Punctuation"); checkLabels("punctuation", width); press("Letters")
        }
        size(380)
        check("traditional_uses_its_key_positions", find("ट") != nil && find("q") == nil)
        clear(); keyboard.testAutoCapitalization = .sentences; keyboard.textDidChange(nil)
        check("traditional_sentence_start_shows_plain_letters", find("ट") != nil && find("त्त") == nil && find("Shift")?.accessibilityValue == "Off")
        keyboard.testAutoCapitalization = UITextAutocapitalizationType.none; keyboard.textDidChange(nil)
        for key in ["न", "म", "स", "◌्", "त", "◌े"] { tap(key) }
        textIs("traditional_types_namaste_directly", "नमस्ते")
        check("direct_typing_does_not_start_a_composition", !keyboard.testHasComposition && mode()?.isHidden == false)
        press("Space")
        press("Shift"); press("आ"); press("न")
        textIs("traditional_shift_is_one_shot", "नमस्ते आन")
        press("Return"); textIs("direct_return", "नमस्ते आन\n")
        press("Delete"); textIs("direct_delete", "नमस्ते आन")
        clear(); press("Shift")
        size(380)
        let shiftedTap = down("आ"), nextTap = down("द्द")
        up(shiftedTap); up(nextTap)
        textIs("direct_one_shot_shift_handles_overlapping_taps", "आन")

        press("Typing mode")
        check("direct_mode_can_switch_to_english", mode()?.accessibilityValue == "English" && find("q") != nil)
        selectMode("Traditional")
        check("direct_mode_returns_from_english", mode()?.accessibilityValue == "Traditional")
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
        clear()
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

        // Find the visible route for each individual scalar, then send actual key actions.
        // Splitting at scalars exercises matras and halants instead of relying on conjunct shortcuts.
        func typeDirectScalars(_ value: String) {
            for scalar in value.unicodeScalars {
                let letter = String(scalar)
                if letter == " " { press("Space"); continue }
                let keycap = NepaliKeyLayout.keycap(for: letter)
                if find(keycap) != nil { press(keycap); continue }
                if NepaliKeyLayout.rows(for: .shifted).joined().contains(letter) {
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
            let rowsY = Set(grid.subviews.compactMap { ($0 as? UIButton).map { $0.frame.midY } }).sorted()
            // A number row sits above the letters; Traditional checks still mean the letter rows.
            let y = rowsY[row + (rowsY.count == 5 ? 1 : 0)]
            let fullWidth = grid.bounds.width
            let pitch = (fullWidth - 13 + 6) / columns
            let offset = CGFloat(column) - CGFloat(count - 1) / 2
            // Reference phone screenshots give a ~8.6%-width pitch on the shorter third row.
            let x = fullWidth / 2 + offset * (row == 2 ? fullWidth * 0.086 : pitch)
            return grid.convert(CGPoint(x: x, y: y), to: view)
        }
        func verifyPositions(_ layer: NepaliKeyLayout.Layer, _ rows: [[String]]) {
            for (row, symbols) in rows.enumerated() {
                for (column, expected) in symbols.enumerated() {
                    clear()
                    if layer == .shifted { press("Shift") }
                    if layer == .symbols { press("Numbers and symbols") }
                    let offset = row == 2 ? 1 : 0
                    up(down(directPoint(row: row, column: column + offset, count: symbols.count + 2 * offset, columns: layer == .symbols ? 10 : 11)))
                    exactScalars("traditional_\(layer)_r\(row + 1)_c\(column + 1)", expected)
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
        for (layer, reference) in referenceLayers { verifyPositions(layer, reference) }
        verifyPositions(.symbols, numberReference)
        let top = NepaliKeyLayout.rows(for: .letters)[0]
        // Letter holds offer digits only while the number row is off.
        size(320)
        for (column, digit) in "१२३४५६७८९०".enumerated() {
            clear()
            check("traditional_digit_popup_\(column)", holdDirectKey(directPoint(row: 0, column: column, count: top.count)))
            exactScalars("traditional_digit_hold_\(column)", String(digit))
        }
        clear()
        check("traditional_ascii_digit_popup", holdDirectKey(directPoint(row: 0, column: 0, count: top.count), choosing: 1))
        exactScalars("traditional_ascii_digit_hold", "1")
        clear(); let leaving = down(directPoint(row: 0, column: 0, count: top.count)); wait(0.46)
        leaving.point.y += 100; grid.touchesMoved([leaving], with: nil); up(leaving); exactScalars("traditional_slide_away_types_nothing", "")
        UserDefaults.standard.set(true, forKey: KeyboardViewController.numberRowKey)
        keyboard.viewWillAppear(false); size(320)
        check("traditional_number_row_hides_letter_digit_hold", !holdDirectKey(directPoint(row: 0, column: 0, count: top.count)))
        clear(); check("traditional_number_row_hold_offers_ascii", holdDigit("१") == ["1"]); textIs("traditional_number_row_hold_types_ascii", "1")
        clear(); UserDefaults.standard.removeObject(forKey: KeyboardViewController.numberRowKey)
        keyboard.viewWillAppear(false); size(320)
        let count = NepaliKeyLayout.rows(for: .letters)[2].count
        check("traditional_joiner_popup", holdDirectKey(directPoint(row: 2, column: 8, count: count + 2), choosing: 1))
        exactScalars("traditional_joiner_hold_writes_no_label", "\u{200C}")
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
            typeDirectScalars(phrase)
            exactScalars("traditional_exact_\(name)", phrase)
        }
        clear()
        press("Numbers and symbols")
        check("traditional_mixed_mode_shows_numerals_on_keycaps",
              "०१२३४५६७८९".allSatisfy { digit in find(String(digit))?.currentTitle == String(digit) } &&
              find("1") == nil)
        size(380)
        for digit in "०१२३४५६७८९" { tap(String(digit)) }
        exactScalars("traditional_exact_nepali_digits_in_default_mode", "०१२३४५६७८९")
        clear()
        check("traditional_number_page_corner_shows_ascii_digit", cornerHint("३") == "3" && find("३")?.accessibilityCustomActions?.first?.name == "3")
        check("traditional_number_page_hold_offers_ascii_digit", holdDigit("३") == ["3"]); textIs("traditional_number_page_hold_types_ascii_digit", "3")
        clear("घर"); press("."); textIs("traditional_symbols_page_full_stop_as_is", "घर.")
        clear("०१२३४५६७८९")
        // NepType also keeps extra punctuation and missing letters on a separate page.
        press("More symbols"); press("Punctuation"); write(".,?!:;।॥")
        exactScalars("traditional_supplemental_punctuation_shared_page_is_literal", "०१२३४५६७८९.,?!:;।॥")
        // "Space before ।" for the । key: one no-break space after text, only the mark anywhere else.
        InputSession.purnabiramSpace = true
        for (name, before, after) in [("word", "घर", "घर\u{a0}।"), ("space", "घर ", "घर\u{a0}।"), ("two_spaces", "घर  ", "घर  ।"), ("start", "", "।"), ("purnabiram", "घर।", "घर।।")] {
            clear(before); press("।"); textIs("purnabiram_space_key_after_\(name)", after)
        }
        InputSession.purnabiramSpace = false
        clear("घर "); press("।"); textIs("purnabiram_key_as_is_when_off", "घर ।")
        press("Letters")
        check("traditional_symbols_returns_to_nepali_letters", find("क") != nil)
        clear(); press("Typing mode"); press("Numbers and symbols"); write("0123456789")
        exactScalars("traditional_english_mode_retains_ascii_digits", "0123456789")
        press("Letters"); selectMode("Traditional")
        clear()
        typeDirectScalars("ने")
        selectMode("All Nepali"); selectMode("Traditional")
        typeDirectScalars("पाल")
        exactScalars("switching_mode_midword_preserves_exact_buffer", "नेपाल")

        // Traditional types Nepali digits even when the removed digits switch was saved off.
        UserDefaults.standard.set(false, forKey: removedDigitsKey)
        clear()
        press("Numbers and symbols")
        write("०१२३४५६७८९")
        exactScalars("traditional_exact_nepali_digits", "०१२३४५६७८९")
        press("Letters")
        UserDefaults.standard.removeObject(forKey: removedDigitsKey)

        clear(); selectMode("Nepali + EN")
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
            if !mode.isEmpty { clear(); selectMode("All Nepali") }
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
        clear(); selectMode("Nepali + EN")
        check("fast_tests_back_in_nepali_en", find("Typing mode")?.accessibilityValue == "Nepali + EN")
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
        clear(); quick("ghar"); find("Return")?.sendActions(for: .touchUpInside); wait(0.05); textIs("return_waits_for_last_letter", first("ghar") + "\n")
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

        // English autocorrect (change english-autocorrect, tasks 2.2-2.7)
        do {
            func reset(_ value: String = "") {
                if find("Letters") != nil { press("Letters") }
                clear(value)
            }
            func setTypingMode(_ name: String) {
                reset()
                for _ in 0..<4 where mode()?.accessibilityValue != name { press("Typing mode") }
                check("set_typing_mode_\(name)", mode()?.accessibilityValue == name)
                reset()
            }
            func setAutoCorrect(_ on: Bool) {
                UserDefaults.standard.set(on, forKey: KeyboardViewController.autoCorrectEnglishKey)
            }
            func currentMarked() -> String {
                text.markedTextRange.flatMap { text.text(in: $0) } ?? ""
            }
            func expectedEnglish(_ before: String, mode: TypingLanguage = .english) -> EnglishWord? {
                let state = Transliterator().seedLineState(before: before, clippedBefore: false)
                return Transliterator().englishSuggestions(before: before, after: "", mode: mode, clippedBefore: false, lineState: state)
            }
            func expectedNepali(_ word: String, mode: TypingLanguage = .nepali) -> String {
                var session = InputSession()
                session.setLanguage(mode)
                _ = session.append(word)
                return session.candidates.first ?? word
            }
            func expectedNepaliSequence(_ words: [String]) -> String {
                var session = InputSession()
                session.setLanguage(.nepali)
                var output = ""
                for word in words {
                    _ = session.append(word)
                    output += (session.candidates.first ?? word) + " "
                    _ = session.commit(keepContext: true, keepLiteralState: true)
                }
                return output
            }
            func slotButtons() -> [(value: String, selected: Bool, x: CGFloat)] {
                let row = descendants(view).first { $0.accessibilityIdentifier == "prediction-row" }!
                view.layoutIfNeeded()
                return descendants(row).compactMap { $0 as? UIButton }
                    .filter {
                        guard !$0.isHidden else { return false }
                        let label = $0.accessibilityLabel ?? ""
                        return label.hasPrefix("Choose ") || label.hasPrefix("Restore ")
                    }
                    .map {
                        let label = $0.accessibilityLabel ?? ""
                        let prefix = label.hasPrefix("Restore ") ? "Restore " : "Choose "
                        return (String(label.dropFirst(prefix.count)), $0.accessibilityTraits.contains(.selected), rect($0).midX)
                    }
                    .sorted { $0.x < $1.x }
            }
            func slots() -> [String] { slotButtons().map(\.value) }
            func selectedSlot() -> String? { slotButtons().first { $0.selected }?.value }
            func restoreChipChecks(_ name: String, word: String = "teh", compact: Bool = true, truncated: Bool = false) {
                guard let chip = find("Restore " + word) else {
                    check(name + "_exists", false)
                    return
                }
                view.layoutIfNeeded()
                let row = descendants(view).first { $0.accessibilityIdentifier == "prediction-row" }!
                let modeChipView = descendants(row).first { $0.accessibilityIdentifier == "typing-mode-chip" }
                let chipRect = rect(chip), rowRect = rect(row)
                let visibleChoices = descendants(row).compactMap { $0 as? UIButton }.filter {
                    !$0.isHidden && (($0.accessibilityLabel ?? "").hasPrefix("Choose ") || ($0.accessibilityLabel ?? "").hasPrefix("Complete as "))
                }
                check(name + "_single_value", slots() == [word] && selectedSlot() == word && visibleChoices.isEmpty)
                check(name + "_bar_and_screen_center", abs(chipRect.midX - rowRect.midX) < 1.5 && abs(chipRect.midX - rect(view).midX) < 1.5)
                check(name + "_label_selected", chip.accessibilityLabel == "Restore " + word && chip.accessibilityTraits.contains(.selected) && chip.accessibilityValue == "Selected")
                check(name + "_hint", (chip.accessibilityHint ?? "").lowercased().contains("restore"))
                check(name + "_icon", chip.currentImage != nil)
                check(name + "_unquoted_original", chip.currentTitle == word && chip.currentTitle != "“" + word + "”")
                check(name + "_pill_style", chip.layer.cornerRadius >= 14 && abs(chip.layer.cornerRadius - chipRect.height / 2) < 1 && chip.layer.borderWidth > 0 && chip.backgroundColor != nil && chip.backgroundColor != .clear)
                check(name + "_compact_height", chipRect.height > 20 && chipRect.height < rowRect.height && chipRect.height <= 32)
                if let modeChipView, !modeChipView.isHidden {
                    check(name + "_mode_chip_visible", modeChipView.frame.width > 0 && rect(modeChipView).minX < chipRect.midX)
                    check(name + "_no_mode_chip_overlap", chipRect.minX >= rect(modeChipView).maxX + 4 && chipRect.maxX <= rowRect.maxX - 4)
                } else {
                    check(name + "_mode_chip_visible", false)
                }
                if compact {
                    check(name + "_compact_width", chipRect.width < rowRect.width / 3 && chipRect.width <= ceil(chip.intrinsicContentSize.width) + 1 && chipRect.width < 130)
                }
                if truncated {
                    let font = chip.titleLabel?.font ?? UIFont.systemFont(ofSize: 17, weight: .medium)
                    let neededText = ceil((word as NSString).size(withAttributes: [.font: font]).width)
                    let maxText = chipRect.width - 24 - 16 - 5
                    check(name + "_capped_width", chipRect.width < chip.intrinsicContentSize.width - 1)
                    check(name + "_ellipsis", chip.titleLabel?.lineBreakMode == .byTruncatingTail && (chip.titleLabel?.frame.width ?? 0) < neededText && maxText > 0)
                    check(name + "_fits_bar", chipRect.minX >= rowRect.minX && chipRect.maxX <= rowRect.maxX)
                }
            }
            func pressSymbol(_ value: String) {
                ensureLetters: do {
                    if find("Letters") != nil { press("Letters") }
                }
                press("Numbers and symbols"); press(value); press("Letters")
            }
            func pressBoundary(_ value: String) {
                if value == " " { press("Space") }
                else if value == "\n" { press("Return") }
                else { pressSymbol(value) }
            }
            func typeKeys(_ string: String) {
                for char in string {
                    let value = String(char)
                    if value == " " { press("Space") }
                    else if ",.!?;:)".contains(value) { pressSymbol(value) }
                    else { press(value) }
                }
            }
            func host() -> ViewEditor { keyboard.testEditor as! ViewEditor }
            func placeCaret(_ position: Int) {
                text.selectedRange = NSRange(location: position, length: 0)
                keyboard.textDidChange(text)
            }

            keyboard.testLiteralField = false
            keyboard.testAutocorrection = .default
            keyboard.testAutoCapitalization = UITextAutocapitalizationType.none
            keyboard.testEditor = ViewEditor(text)
            UserDefaults.standard.removeObject(forKey: KeyboardViewController.autoCorrectEnglishKey)

            // Auto-correct English defaults on when the key is absent.
            check("autocorrect_default_on", KeyboardViewController.savedAutoCorrectEnglish)
            setTypingMode("English")
            reset(); write("teh")
            let englishDefault = expectedEnglish("teh")!
            let defaultRunner = englishDefault.suggestions.first { $0 != "the" && $0 != "teh" } ?? ""
            check("english_default_on_slots", slots() == (defaultRunner.isEmpty ? ["teh", "the"] : ["teh", "the", defaultRunner]))
            check("english_default_on_fix_selected", selectedSlot() == "the")
            press("Space"); textIs("english_default_on_space_corrects", "the ")
            check("english_default_on_restore", find("Restore teh") != nil)
            press("Restore teh"); wait()
            reset()

            // The Space that corrected a word is the first of a double Space.
            for name in ["English", "Nepali + EN"] {
                setTypingMode(name)
                reset(); write("teh"); press("Space"); press("Space"); textIs("double_space_corrected_\(name)", "the. ")
                check("double_space_corrected_done_\(name)", currentMarked() == "" && find("Restore teh") == nil && text.selectedRange.location == 5)
                press("Delete"); textIs("double_space_corrected_delete_\(name)", "the."); press("Delete"); textIs("double_space_corrected_delete_again_\(name)", "the")
                reset(); write("teh"); press("Space"); press("Space"); press("Space"); textIs("double_space_corrected_third_\(name)", "the.  ")
                reset(); write("teh"); press("Space"); wait(0.6); press("Space"); textIs("double_space_corrected_slow_\(name)", "the  ")
                reset(); write("teh"); press("Choose the"); press("Space"); textIs("double_space_tapped_correction_swallows_\(name)", "the ")
                press("Space"); textIs("double_space_tapped_correction_\(name)", "the. ")
            }
            setTypingMode("English"); reset()

            // Off preserves existing English suggestions and Nepali + EN Session layout/conversion.
            setAutoCorrect(false)
            setTypingMode("English")
            reset(); write("teh")
            check("english_off_slots", slots().prefix(2) == ["teh", "the"] || slots().contains("teh"))
            check("english_off_typed_selected", selectedSlot() == "teh")
            check("english_off_fix_tappable", slots().contains("the"))
            press("Space"); textIs("english_off_space_keeps_typed", "teh ")
            check("english_off_no_restore", find("Restore teh") == nil && (selectedSlot() == nil || currentMarked() == ""))
            setTypingMode("Nepali + EN")
            let nepaliTeh = expectedNepali("teh")
            reset(); write("teh")
            check("nepali_en_off_existing_selected", selectedSlot() == nepaliTeh && selectedSlot() != "the")
            check("nepali_en_off_no_english_correction_slot", find("Choose the") == nil)
            press("Space"); textIs("nepali_en_off_space_existing", nepaliTeh + " ")

            // Settings panel row: named, default on when absent, and stores the choice.
            setTypingMode("Nepali + EN")
            UserDefaults.standard.removeObject(forKey: KeyboardViewController.autoCorrectEnglishKey)
            reset(); press("Keyboard settings")
            let autoSwitch = keyboard.settingsPanel.flatMap { descendants($0).compactMap { $0 as? UISwitch }.first { $0.accessibilityIdentifier == "keyboard-auto-correct-english" } }
            check("settings_autocorrect_named", autoSwitch?.accessibilityLabel == "Auto-correct English")
            check("settings_autocorrect_default_on", autoSwitch?.isOn == true)
            check("settings_autocorrect_absent_on", KeyboardViewController.savedAutoCorrectEnglish)
            size(393); size(320); check("settings_autocorrect_fits_narrow", fits(320)); size(380)
            autoSwitch?.isOn = false; autoSwitch?.sendActions(for: .valueChanged)
            check("settings_autocorrect_saves_off", !KeyboardViewController.savedAutoCorrectEnglish)
            press("Close settings")
            setAutoCorrect(true)

            // A corrected word from My words: no arrow while the bar has only "Restore", as its list is empty.
            let ownWords = MyWords(folder: Self.myWordsFolder), others = MyWords.current
            check("saved_the", ownWords.change(saving: .init(roman: "the", word: "ठे"), replacing: true) == nil)
            MyWords.current = others; keyboard.viewWillAppear(false); keyboard.viewDidAppear(false)
            setTypingMode("Nepali + EN")
            reset(); write("teh"); press("Space"); press("Delete")
            let arrow = descendants(view).first { $0.accessibilityIdentifier == "all-suggestions-button" }
            check("no_arrow_beside_restore", text.text == "the" && find("Restore teh") != nil && arrow?.isHidden == true)
            check("removed_the", ownWords.change(removing: "the") == nil)
            keyboard.viewWillAppear(false); keyboard.viewDidAppear(false); reset()

            // Typing over selected text replaces it in both modes, with correction off or on.
            func selectText(_ value: String, _ location: Int, _ length: Int) {
                reset(value)
                text.selectedRange = NSRange(location: location, length: length)
                keyboard.textDidChange(text)
            }
            setTypingMode("English"); setAutoCorrect(false)
            selectText("hello world", 0, 6); press("Space"); textIs("selection_english_off_space", " world")
            selectText("hello world", 0, 5); press("Return"); wait(0.1); textIs("selection_english_off_return", "\n world")
            selectText("hello world", 0, 5); pressSymbol("."); textIs("selection_english_off_dot", ". world")
            selectText("hello world", 0, 5); press("t"); textIs("selection_english_off_letter", "t world")
            setAutoCorrect(true)
            selectText("hello world", 0, 6); press("Space"); textIs("selection_english_on_space", " world")
            selectText("hello world", 0, 5); press("Return"); wait(0.1); textIs("selection_english_on_return", "\n world")
            selectText("hello world", 0, 5); press("t"); textIs("selection_english_on_letter", "t world")
            check("selection_english_on_letter_marked", currentMarked() == "t")
            selectText("hello world", 0, 5); pressSymbol("."); textIs("selection_english_on_dot", ". world")
            setTypingMode("Nepali + EN"); setAutoCorrect(false)
            selectText("hello world", 0, 6); press("Space"); textIs("selection_nepali_off_space", " world")
            selectText("hello world", 0, 5); press("Return"); wait(0.1); textIs("selection_nepali_off_return", "\n world")
            selectText("hello world", 0, 5); pressSymbol("."); textIs("selection_nepali_off_dot", ". world")
            selectText("hello world", 0, 5); press("k")
            check("selection_nepali_off_letter_replaces", text.text.hasSuffix(" world") && !text.text.hasPrefix("hello"))
            setAutoCorrect(true)
            selectText("hello world", 0, 6); press("Space"); textIs("selection_nepali_space", " world")
            selectText("hello world", 0, 5); press("Return"); wait(0.1); textIs("selection_nepali_return", "\n world")
            selectText("hello world", 0, 5); pressSymbol("."); textIs("selection_nepali_dot", ". world")
            selectText("hello world", 0, 5); press("k")
            check("selection_nepali_letter_replaces", text.text.hasSuffix(" world") && !text.text.hasPrefix("hello"))

            // Return commits correction then sends the newline on its own (#258).
            setTypingMode("English"); setAutoCorrect(true)
            let retHost = ViewEditor(text); keyboard.testEditor = retHost
            reset(); retHost.writes = []; write("teh"); press("Return"); wait(0.3)
            textIs("english_return_corrects", "the\n")
            check("english_return_newline_alone", retHost.writes.filter { $0.text.contains("\n") }.map(\.text) == ["\n"])
            setTypingMode("Nepali + EN"); setAutoCorrect(true)
            reset(); retHost.writes = []; write("teh"); press("Return"); wait(0.4)
            textIs("nepali_en_return_corrects", "the\n")
            check("nepali_en_return_newline_alone", retHost.writes.filter { $0.text.contains("\n") }.map(\.text) == ["\n"])
            // Return in search/send still sends the line break alone with Auto-correct English off.
            setAutoCorrect(false)
            setTypingMode("English")
            reset(); retHost.writes = []; write("hd"); press("Return"); wait(0.3)
            textIs("english_return_off_typed", "hd\n")
            check("english_return_off_newline_alone", retHost.writes.filter { $0.text.contains("\n") }.map(\.text) == ["\n"])
            setTypingMode("Nepali + EN")
            let ghar = first("ghar")
            reset(); retHost.writes = []; write("ghar"); press("Return"); wait(0.4)
            textIs("nepali_en_return_off_word", ghar + "\n")
            check("nepali_en_return_off_newline_alone", retHost.writes.filter { $0.text.contains("\n") }.map(\.text) == ["\n"])
            setAutoCorrect(true)
            keyboard.testEditor = ViewEditor(text)

            // English with Auto-correct English on: exact pending slots, marked word, single spanning edits, restore, suppression.
            setTypingMode("English")
            reset(); write("teh")
            let englishTeh = expectedEnglish("teh")!
            let runnerUp = englishTeh.suggestions.first { $0 != "the" && $0 != "teh" } ?? ""
            check("english_on_exact_slots", slots() == (runnerUp.isEmpty ? ["teh", "the"] : ["teh", "the", runnerUp]))
            check("english_on_middle_selected", selectedSlot() == "the")
            check("english_on_midword_marked_not_rewritten", text.text == "teh" && currentMarked() == "teh")
            let eHost = host()
            let eDeletes = eHost.deletes, eInserts = eHost.inserts.count, eMarks = eHost.marks.count
            press("Space")
            textIs("english_on_space_corrects", "the ")
            check("english_on_boundary_marked", currentMarked() == "the ")
            check("english_on_single_mark_no_delete", eHost.deletes == eDeletes && eHost.inserts.count == eInserts && eHost.marks.count == eMarks + 1 && eHost.marks.last == "the ")
            restoreChipChecks("english_restore_chip")
            press("Restore teh"); wait()
            textIs("english_on_restore_space_no_space", "teh")
            check("english_on_restore_one_insert_no_delete", eHost.inserts.count == eInserts + 1 && eHost.inserts.last == "teh" && eHost.deletes == eDeletes && currentMarked() == "")
            check("english_on_restored_suppressed_layout", selectedSlot() == "teh" && slots().contains("the"))
            press("Space"); textIs("english_on_restored_space_typed", "teh ")
            write("teh")
            check("english_on_suppressed_word_not_pending", selectedSlot() == "teh" && slots().contains("the"))
            press("Space"); textIs("english_on_suppressed_word_space_typed", "teh teh ")

            // Tapping the highlighted correction or the typed word in English.
            reset(); write("teh"); press("Choose the"); wait()
            check("english_on_tap_correction_enters_restore", text.text == "the " && currentMarked() == "the " && find("Restore teh") != nil)
            restoreChipChecks("english_tap_restore_chip")
            reset(); write("teh"); press("Choose teh"); wait()
            textIs("english_on_tap_typed_keeps_word", "teh ")
            check("english_on_tap_typed_no_mark", currentMarked() == "")

            // Nepali + EN with Auto-correct English on: exact slots, tap choices, paging, suppression.
            setTypingMode("Nepali + EN")
            let bestTeh = expectedNepali("teh")
            reset(); write("teh")
            check("nepali_en_on_exact_slots", slots() == ["teh", "the", bestTeh])
            check("nepali_en_on_middle_selected", selectedSlot() == "the")
            check("nepali_en_on_marked_roman", currentMarked() == "teh" && keyboard.testHasComposition)
            let nHost = host()
            let nDeletes = nHost.deletes, nInserts = nHost.inserts.count, nMarks = nHost.marks.count
            press("Space")
            textIs("nepali_en_on_space_corrects", "the ")
            check("nepali_en_on_composition_cleared_restore_marked", currentMarked() == "the " && !keyboard.testHasComposition && find("Restore teh") != nil)
            restoreChipChecks("nepali_en_restore_chip")
            check("nepali_en_on_single_mark_no_delete", nHost.deletes == nDeletes && nHost.inserts.count == nInserts && nHost.marks.count == nMarks + 1 && nHost.marks.last == "the ")
            press("Restore teh"); wait()
            textIs("nepali_en_on_restore_space_no_space", "teh")
            check("nepali_en_on_restore_one_insert", nHost.inserts.count == nInserts + 1 && nHost.inserts.last == "teh" && nHost.deletes == nDeletes)
            press("Space"); write("teh")
            check("nepali_en_on_suppressed_session_layout", selectedSlot() != "the" && find("Choose the") == nil && keyboard.testHasComposition)
            press("Space"); textIs("nepali_en_on_suppressed_space_existing", "teh " + bestTeh + " ")

            reset(); write("teh"); press("Choose the"); wait()
            check("nepali_en_on_tap_correction_restore", text.text == "the " && currentMarked() == "the " && !keyboard.testHasComposition && find("Restore teh") != nil)
            restoreChipChecks("nepali_en_tap_restore_chip")
            press("Restore teh"); wait(); textIs("nepali_en_on_tap_restore", "teh")
            reset(); write("teh"); press("Choose teh"); wait()
            textIs("nepali_en_on_tap_typed_keeps_word", "teh ")
            check("nepali_en_on_tap_typed_ends_composition", currentMarked() == "" && !keyboard.testHasComposition)
            reset(); write("teh"); press("Choose " + bestTeh); waitUntil { text.text == bestTeh + " " }
            textIs("nepali_en_on_best_nepali_cancels_correction", bestTeh + " ")
            reset(); write("teh")
            check("nepali_en_on_pending_before_paging", selectedSlot() == "the")
            keyboard.testChangePage(by: 1)
            check("nepali_en_on_paging_cancels_pending", selectedSlot() != "the" && find("Choose the") == nil)
            press("Space")
            check("nepali_en_on_paged_space_not_english", text.text != "the " && text.text.hasSuffix(" "))

            let nepaliRunnerUp = expectedEnglish("teh", mode: .nepali)?.suggestions.first { $0 != "the" && $0 != "teh" } ?? ""
            reset(); write("teh")
            var runnerReachable = slots().contains(nepaliRunnerUp)
            for _ in 0..<40 where !runnerReachable {
                keyboard.testChangePage(by: 1)
                runnerReachable = slots().contains(nepaliRunnerUp)
            }
            check("nepali_en_runner_up_reachable_by_paging", !nepaliRunnerUp.isEmpty && runnerReachable)
            if runnerReachable {
                press("Choose " + nepaliRunnerUp); wait()
                check("nepali_en_runner_up_paged_tap_commits", text.text == nepaliRunnerUp + " " && find("Restore teh") != nil && currentMarked() == nepaliRunnerUp + " ")
            } else {
                check("nepali_en_runner_up_paged_tap_commits", false)
            }
            reset(); write("teh")
            let more = descendants(view).first { $0.accessibilityIdentifier == "all-suggestions-button" } as? UIButton
            more?.sendActions(for: .touchUpInside)
            wait(0.2)
            check("nepali_en_runner_up_in_all_suggestions", keyboard.candidatePanel?.values.contains(nepaliRunnerUp) == true)
            if let button = keyboard.candidatePanel.flatMap({ find("Choose " + nepaliRunnerUp, in: $0) }) {
                button.sendActions(for: .touchUpInside); wait()
                check("nepali_en_runner_up_all_suggestions_tap_commits", text.text == nepaliRunnerUp + " " && find("Restore teh") != nil && currentMarked() == nepaliRunnerUp + " ")
            } else {
                check("nepali_en_runner_up_all_suggestions_tap_commits", false)
                if keyboard.candidatePanel != nil { press("Hide all suggestions") }
            }

            // Issue #354: a word Nepali + EN keeps in English also offers its English suggestions.
            if keyboard.candidatePanel != nil { press("Hide all suggestions") }
            setTypingMode("Nepali + EN"); setAutoCorrect(true)
            var itsSession = InputSession()
            itsSession.setLanguage(.nepali)
            _ = itsSession.append("its")
            let itsNepali = itsSession.candidates.first { $0 != "its" } ?? ""
            check("nepali_en_english_engine_names_choice", expectedEnglish("its", mode: .nepali)?.nepaliEnglish == ["it's"] && expectedEnglish("pani", mode: .nepali)?.nepaliEnglish == [])
            check("nepali_en_english_pages", Completions.englishPage("its", spellings: ["क", "ख", "ग"], completions: ["घ", "ङ"], offers: ["it's"], page: 0) == ["its", "क", "it's"]
                && Completions.englishPage("its", spellings: ["क", "ख", "ग"], completions: ["घ", "ङ"], offers: ["it's"], page: 1) == ["its", "घ", "ख"]
                && Completions.englishPage("its", spellings: ["क", "ख", "ग"], completions: ["घ", "ङ"], offers: ["it's"], page: 2) == ["its", "ग"]
                && Completions.englishPageCount(spellings: ["क", "ख", "ग"], completions: ["घ"]) == 3
                && Completions.centered(["its", "क", "it's"], selected: "क") == ["its", "क", "it's"]
                && Completions.englishOffers(["its", "it's", "it's", "क", ""], roman: "its", listed: ["क"]) == ["it's"])
            reset(); write("its")
            check("nepali_en_english_slot", !itsNepali.isEmpty && slots() == [itsNepali, "its", "it's"] && selectedSlot() == "its")
            check("nepali_en_english_still_composing", currentMarked() == "its" && keyboard.testHasComposition)
            press("Space"); textIs("nepali_en_english_space_keeps_typed", "its ")
            for boundary in ["\n", "."] {
                reset(); write("its"); pressBoundary(boundary); wait(0.4) // Return is written a moment later.
                check("nepali_en_english_boundary_keeps_typed_" + (boundary == "." ? "stop" : "return"), text.text.hasPrefix("its") && !text.text.contains("it's") && find("Restore its") == nil)
            }
            reset(); write("its"); press("Choose it's"); wait()
            check("nepali_en_english_tap_writes", text.text == "it's " && !keyboard.testHasComposition && find("Restore its") != nil)
            press("Restore its"); wait(); textIs("nepali_en_english_tap_restores", "its")
            reset(); write("its"); keyboard.testChangePage(by: 1)
            check("nepali_en_english_next_page_is_nepali", slots().first == "its" && slots().count > 1 && !slots().contains("it's") && !slots().contains("itself") && selectedSlot() != "its")
            let selectedBeforeSpace = selectedSlot()
            press("Space"); check("nepali_en_english_paged_space_writes_nepali", text.text == (selectedBeforeSpace ?? "") + " ")
            reset(); write("its"); keyboard.testChangePage(by: 1)
            keyboard.testChangePage(by: -1)
            check("nepali_en_english_page_back", slots() == [itsNepali, "its", "it's"] && selectedSlot() == "its")
            (descendants(view).first { $0.accessibilityIdentifier == "all-suggestions-button" } as? UIButton)?.sendActions(for: .touchUpInside)
            wait(0.2)
            let itsAll = keyboard.candidatePanel?.values ?? []
            check("nepali_en_english_all_suggestions", itsAll.prefix(2) == ["its", "it's"] && itsAll.contains(itsNepali))
            if keyboard.candidatePanel != nil { press("Hide all suggestions") }
            for (typed, offered) in [("well", "we'll"), ("were", "we're")] {
                reset(); write(typed)
                check("nepali_en_english_slot_" + typed, slots().last == offered && selectedSlot() == typed)
                press("Space"); textIs("nepali_en_english_space_keeps_" + typed, typed + " ")
            }
            // After punctuation the session starts fresh: the English slot follows the session's own
            // first choice, never the host text before the word.
            reset(); typeKeys("hello, "); write("london")
            check("nepali_en_english_slot_follows_session_choice", keyboard.testHasComposition && (selectedSlot() == "london") == (find("Choose London") != nil))
            // Roman Nepali words, the setting off and a suggestions-off field keep today's bar.
            for typed in ["pani", "sita", "khaen", "hel", "the", "time", "office"] {
                let guesses = expectedEnglish(typed, mode: .nepali)?.suggestions ?? []
                reset(); write(typed)
                check("nepali_en_no_english_slot_" + typed, !guesses.isEmpty && slots().allSatisfy { !guesses.contains($0) })
            }
            setAutoCorrect(false)
            reset(); write("its")
            check("nepali_en_english_slot_off_with_setting", find("Choose it's") == nil && selectedSlot() == "its")
            setAutoCorrect(true); keyboard.testAutocorrection = .no
            reset(); write("its")
            check("nepali_en_english_slot_off_in_no_autocorrect_field", find("Choose it's") == nil && keyboard.testHasComposition)
            keyboard.testAutocorrection = .default
            setTypingMode("All Nepali")
            reset(); write("its")
            check("all_nepali_no_english_slot", find("Choose it's") == nil)
            setTypingMode("Nepali + EN")
            reset(); write("teh")
            check("nepali_en_pending_layout_kept", slots() == ["teh", "the", bestTeh] && selectedSlot() == "the")
            reset()

            // Existing Devanagari text beside the first typed word suppresses correction in Nepali + EN.
            setTypingMode("Nepali + EN"); setAutoCorrect(true)
            reset("म घर "); placeCaret(("म घर " as NSString).length)
            write("teh")
            check("existing_devanagari_context_no_pending", selectedSlot() != "the" && find("Choose the") == nil)

            // A literal after a marked English word must commit both together. The simulator
            // UITextView applies unmarkText at once, so this host replaces the still-marked
            // word if insertText follows unmarkText, as the real UIKit proxy can.
            let staleLiteralHost = ViewEditor(text)
            staleLiteralHost.replaceMarkedAfterUnmark = true
            keyboard.testEditor = staleLiteralHost
            func typeLiteral(_ value: String) {
                if find("Letters") != nil { press("Letters") }
                press("Numbers and symbols")
                if find(value) == nil { press("More symbols") }
                press(value)
                press("Letters")
            }
            setTypingMode("English"); setAutoCorrect(true)
            reset(); write("it"); typeLiteral("'")
            check("english_apostrophe_stays_marked", text.text == "it'" && currentMarked() == "it'")
            let slashInserts = staleLiteralHost.inserts.count, slashUnmarks = staleLiteralHost.unmarks
            typeLiteral("/")
            textIs("english_apostrophe_slash_keeps_word", "it'/")
            check("english_apostrophe_slash_single_insert", staleLiteralHost.inserts.count == slashInserts + 1 && staleLiteralHost.inserts.last == "it'/" && staleLiteralHost.unmarks == slashUnmarks && currentMarked() == "")
            press("Delete")
            textIs("english_apostrophe_slash_delete_only_slash", "it'")
            reset(); write("app"); typeLiteral("'"); typeLiteral("/")
            textIs("english_app_apostrophe_slash_keeps_word", "app'/")
            reset(); write("it"); typeLiteral("/")
            textIs("english_plain_slash_keeps_word", "it/")
            reset(); write("it"); typeLiteral("'"); typeLiteral("1")
            textIs("english_apostrophe_digit_keeps_word", "it'1")
            reset(); write("it"); typeLiteral("'"); typeLiteral("@")
            textIs("english_apostrophe_at_keeps_word", "it'@")
            reset(); write("it"); typeLiteral("'")
            tap("Emoji"); pick("😀")
            textIs("english_apostrophe_emoji_keeps_word", "it'😀")
            press("Letters")
            setTypingMode("Nepali + EN"); setAutoCorrect(true)
            reset(); write("app"); typeLiteral("'"); typeLiteral("/")
            textIs("nepali_en_app_apostrophe_slash_joins_composition", "app'/")
            keyboard.testEditor = ViewEditor(text)
            setTypingMode("English"); setAutoCorrect(true)
            reset()

            // Emoji and paste preserve an active English word and any restore span as typed.
            setTypingMode("English"); setAutoCorrect(true)
            reset(); write("teh")
            tap("Emoji"); pick("😀")
            textIs("english_emoji_preserves_word", "teh😀")
            check("english_emoji_ends_composition", currentMarked() == "" && !keyboard.testHasComposition)
            press("Letters")
            reset(); write("teh"); press("Space")
            tap("Emoji"); pick("😀")
            textIs("english_emoji_after_restore_keeps_corrected", "the 😀")
            check("english_emoji_after_restore_clears_chip", find("Restore teh") == nil && currentMarked() == "")
            press("Letters")
            let englishPasteSuite = "app.neptype.simulatorhost.english-paste"
            let englishPasteDefaults = UserDefaults(suiteName: englishPasteSuite)!
            englishPasteDefaults.removePersistentDomain(forName: englishPasteSuite)
            let englishBoard = FakeClipboard(); englishBoard.text = "🙂"
            keyboard.testClipboard = englishBoard; keyboard.testPasteDefaults = englishPasteDefaults; keyboard.testFullAccess = true
            keyboard.testRefreshPaste(); englishBoard.changeCount = 2; keyboard.testRefreshPaste()
            setTypingMode("English"); setAutoCorrect(true); reset(); write("teh")
            let englishPasteChip = find("Paste copied text")
            englishPasteChip?.sendActions(for: .touchUpInside)
            waitUntil { text.text == "teh🙂" }
            textIs("english_paste_preserves_word", "teh🙂")
            check("english_paste_ends_composition", currentMarked() == "" && !keyboard.testHasComposition)
            keyboard.testClipboard = nil; keyboard.testPasteDefaults = nil; keyboard.testFullAccess = false
            englishPasteDefaults.removePersistentDomain(forName: englishPasteSuite)

            // Boundaries in both modes: correction + boundary stays marked, restore uses one edit.
            setAutoCorrect(true)
            let boundaryCases: [(String, String)] = [(" ", "space"), (",", "comma"), (".", "dot"), ("!", "bang"), ("?", "query"), (";", "semi"), (":", "colon"), (")", "rparen")]
            for (modeName, modeKey) in [("English", "english"), ("Nepali + EN", "nepali_en")] {
                setTypingMode(modeName)
                for (boundary, boundaryName) in boundaryCases {
                    reset(); let h = host(); let d0 = h.deletes
                    write("teh")
                    check("boundary_\(modeKey)_\(boundaryName)_pending", selectedSlot() == "the")
                    pressBoundary(boundary)
                    let expected = "the" + boundary
                    check("boundary_\(modeKey)_\(boundaryName)_text", text.text == expected)
                    check("boundary_\(modeKey)_\(boundaryName)_marked", currentMarked() == expected)
                    check("boundary_\(modeKey)_\(boundaryName)_no_delete", h.deletes == d0)
                    check("boundary_\(modeKey)_\(boundaryName)_offers_restore", find("Restore teh") != nil && slots() == ["teh"])
                    let i0 = h.inserts.count
                    press("Restore teh"); wait()
                    let restored = "teh" + (boundary == " " ? "" : boundary)
                    check("boundary_\(modeKey)_\(boundaryName)_restored", text.text == restored)
                    check("boundary_\(modeKey)_\(boundaryName)_single_insert", h.inserts.count == i0 + 1 && h.inserts.last == restored && h.deletes == d0)
                }
            }

            // Named restore scenarios: punctuation/newline preserved, Space space removed; Delete boundary updates mark.
            setTypingMode("English")
            reset(); write("dont"); pressSymbol(".")
            check("restore_punct_typed", text.text == "don't." && find("Restore dont") != nil)
            restoreChipChecks("restore_punct_chip", word: "dont")
            press("Restore dont"); wait(); textIs("restore_punct_preserves_mark", "dont.")
            reset(); write("teh"); press("Return"); wait()
            textIs("return_newline_corrected", "the\n")
            check("return_newline_no_restore", find("Restore teh") == nil)
            for (_, boundaryName, presser) in [(" ", "space", { press("Space") }), (".", "dot", { pressSymbol(".") })] {
                reset(); write("teh"); presser()
                press("Delete")
                check("delete_boundary_\(boundaryName)_text", text.text == "the")
                check("delete_boundary_\(boundaryName)_marked", currentMarked() == "the")
                check("delete_boundary_\(boundaryName)_keeps_offer", find("Restore teh") != nil && slots() == ["teh"])
                let deleteHost = host(); let deleteDeletes = deleteHost.deletes, deleteInserts = deleteHost.inserts.count
                press("Delete")
                check("delete_second_\(boundaryName)_edits_word", text.text == "th")
                check("delete_second_\(boundaryName)_clears_offer", find("Restore teh") == nil && currentMarked() == "")
                check("delete_second_\(boundaryName)_single_span_edit", deleteHost.deletes == deleteDeletes && deleteHost.inserts.count == deleteInserts + 1 && deleteHost.inserts.last == "th")
            }
            reset(); write("i"); press("Space")
            check("single_character_restore_ready", text.text == "I " && find("Restore i") != nil && currentMarked() == "I ")
            press("Delete")
            check("delete_boundary_single_character", text.text == "I" && currentMarked() == "I" && find("Restore i") != nil)
            let singleHost = host(); let singleDeletes = singleHost.deletes, singleUnmarks = singleHost.unmarks
            press("Delete")
            check("delete_second_single_character", text.text == "" && currentMarked() == "" && find("Restore i") == nil && singleHost.deletes == singleDeletes + 1 && singleHost.unmarks == singleUnmarks)
            reset(); write("teh"); press("Space")
            let editHost = host(); let editDeletes = editHost.deletes, editUnmarks = editHost.unmarks
            write("x")
            check("edit_after_correction_clears_restore", text.text == "the x" && currentMarked() == "x" && find("Restore teh") == nil && editHost.deletes == editDeletes && editHost.unmarks == editUnmarks && editHost.inserts.last == "the ")
            reset(); write("teh"); press("Space")
            let literalHost = host(); let literalInserts = literalHost.inserts.count, literalUnmarks = literalHost.unmarks
            keyboard.testLiteralField = true
            press("Space")
            keyboard.testLiteralField = false
            check("literal_field_restore_release_does_not_insert_span", text.text == "the  " && literalHost.unmarks == literalUnmarks + 1 && Array(literalHost.inserts.dropFirst(literalInserts)) == [" "])
            reset(); write("teh"); press("Space")
            let autoffHost = host(); let autoffInserts = autoffHost.inserts.count, autoffUnmarks = autoffHost.unmarks
            keyboard.testAutocorrection = .no
            press("Space")
            keyboard.testAutocorrection = .default
            check("autocorrection_off_restore_release_does_not_insert_span", text.text == "the  " && autoffHost.unmarks == autoffUnmarks + 1 && Array(autoffHost.inserts.dropFirst(autoffInserts)) == [" "])
            reset(); write("teh"); press("Space"); write("caravan")
            check("english_next_word_after_correction", text.text == "the caravan" && currentMarked() == "caravan" && find("Restore teh") == nil)
            setTypingMode("Nepali + EN"); setAutoCorrect(true)
            reset(); write("teh"); press("Space"); let nepaliNextHost = host(); write("caravan")
            check("nepali_en_next_word_after_correction", text.text == "the caravan" && find("Restore teh") == nil && nepaliNextHost.inserts.last == "the ")
            setTypingMode("English"); setAutoCorrect(true)

            // Host loss/change/selection/caret/document safety without deletion or replacement.
            for (modeName, modeKey) in [("English", "english"), ("Nepali + EN", "nepali_en")] {
                setTypingMode(modeName); setAutoCorrect(true)
                reset(); write("teh"); text.unmarkText(); keyboard.textDidChange(text)
                check("lost_mark_\(modeKey)_pending_cleared", selectedSlot() != "the")
                let lHost = host(); let lDeletes = lHost.deletes
                press("Space")
                check("lost_mark_\(modeKey)_no_rewrite", text.text == "teh " && lHost.deletes == lDeletes)
            }
            setTypingMode("English"); setAutoCorrect(true)
            reset(); write("teh"); text.setMarkedText("zzz", selectedRange: NSRange(location: 3, length: 0))
            let changedHost = host(); let changedDeletes = changedHost.deletes
            press("Space")
            check("changed_mark_before_space_untouched", text.text == "zzz" && changedHost.deletes == changedDeletes)
            reset(); write("teh"); text.selectedRange = NSRange(location: 0, length: 3); keyboard.textDidChange(text)
            press("Space")
            check("selection_before_space_replaces", text.text == " ")
            reset(); write("teh"); text.unmarkText(); text.selectedRange = NSRange(location: 0, length: 0); keyboard.textDidChange(text)
            let movedHost = host(); let movedDeletes = movedHost.deletes
            press("Space")
            check("caret_move_before_space_no_rewrite", text.text == " teh" && movedHost.deletes == movedDeletes)

            // Document change leaves the old word alone and only types the boundary into the active field.
            reset(); write("teh")
            let oldDocumentText = text.text ?? ""
            let other = UITextView(frame: CGRect(x: 20, y: 270, width: 340, height: 50)); other.inputView = UIView()
            text.superview?.addSubview(other); other.text = "target"; other.becomeFirstResponder(); other.selectedRange = NSRange(location: 6, length: 0)
            keyboard.testEditor = ViewEditor(other)
            press("Space")
            check("document_change_old_word_untouched", text.text == oldDocumentText && oldDocumentText == "teh")
            check("document_change_new_field_gets_space", other.text == "target ")
            keyboard.testEditor = ViewEditor(text); other.removeFromSuperview(); text.becomeFirstResponder()

            // Restore safety: host cannot retain the marked boundary, unmarks/changes it, or reports an external change.
            setTypingMode("English"); setAutoCorrect(true)
            let dropHost = ViewEditor(text); keyboard.testEditor = dropHost
            reset(); write("teh"); dropHost.dropMarkedText = true; press("Space")
            check("host_cannot_retain_boundary_text", text.text == "the " && currentMarked() == "")
            check("host_cannot_retain_boundary_clears_restore", find("Restore teh") == nil)
            dropHost.dropMarkedText = false

            reset(); write("teh"); press("Space")
            let staleHost = host(); let staleInserts = staleHost.inserts.count
            let staleRestoreButton = find("Restore teh")
            text.unmarkText()
            staleRestoreButton?.sendActions(for: .touchUpInside); wait()
            check("lost_restore_span_no_insert", staleHost.inserts.count == staleInserts && text.text == "the " && find("Restore teh") == nil)

            reset(); write("teh"); press("Space")
            let externalHost = host(); let externalDeletes = externalHost.deletes, externalInserts = externalHost.inserts.count
            keyboard.textDidChange(text)
            check("external_callback_clears_restore_without_rewrite", find("Restore teh") == nil && text.text == "the " && externalHost.deletes == externalDeletes && externalHost.inserts.count == externalInserts && currentMarked() == "")
            write("x")
            check("external_callback_next_word_preserves_text", text.text == "the x" && currentMarked() == "x")

            reset(); write("teh"); press("Space")
            text.setMarkedText("other", selectedRange: NSRange(location: 5, length: 0)); keyboard.textDidChange(text)
            check("changed_restore_span_clears_restore_untouched", text.text == "other" && find("Restore teh") == nil)

            // A host whose proxy cannot report marked text fails closed instead of rewriting text.
            let nilBase = ViewEditor(text); let nilMarked = NilMarkedEditor(nilBase); keyboard.testEditor = nilMarked
            setTypingMode("English"); setAutoCorrect(true)
            reset(); write("teh")
            check("nil_marked_initial_composition_pending", selectedSlot() == "the" && text.text == "teh")
            nilMarked.reportsMarkedText = false
            let nilCompDeletes = nilBase.deletes
            keyboard.textDidChange(text)
            press("Space")
            check("nil_marked_composition_host_loss_no_rewrite", text.text == "teh " && nilBase.deletes == nilCompDeletes && find("Restore teh") == nil)
            nilMarked.reportsMarkedText = true
            reset(); write("teh"); press("Space")
            check("nil_marked_restore_offered", text.text == "the " && find("Restore teh") != nil)
            let nilRestoreDeletes = nilBase.deletes
            nilMarked.reportsMarkedText = false
            keyboard.textDidChange(text)
            check("nil_marked_restore_host_loss_untouched", text.text == "the " && nilBase.deletes == nilRestoreDeletes && currentMarked() == "" && find("Restore teh") == nil)

            // A still-held but unconfirmed mark is released before emoji/paste and restore-ending keys.
            nilMarked.reportsMarkedText = true
            reset(); write("teh"); nilMarked.reportsMarkedText = false
            tap("Emoji"); pick("😀")
            textIs("nil_marked_emoji_preserves_word", "teh😀")
            check("nil_marked_emoji_clears_span", currentMarked() == "" && !keyboard.testHasComposition)
            press("Letters")
            let nilPasteSuite = "app.neptype.simulatorhost.nil-marked-paste"
            let nilPasteDefaults = UserDefaults(suiteName: nilPasteSuite)!
            nilPasteDefaults.removePersistentDomain(forName: nilPasteSuite)
            let nilBoard = FakeClipboard(); nilBoard.text = "🙂"
            keyboard.testClipboard = nilBoard; keyboard.testPasteDefaults = nilPasteDefaults; keyboard.testFullAccess = true
            keyboard.testRefreshPaste(); nilBoard.changeCount = 2; keyboard.testRefreshPaste()
            nilMarked.reportsMarkedText = true
            reset(); write("teh"); nilMarked.reportsMarkedText = false
            find("Paste copied text")?.sendActions(for: .touchUpInside)
            waitUntil { text.text == "teh🙂" }
            textIs("nil_marked_paste_preserves_word", "teh🙂")
            check("nil_marked_paste_clears_span", currentMarked() == "" && !keyboard.testHasComposition)
            keyboard.testClipboard = nil; keyboard.testPasteDefaults = nil; keyboard.testFullAccess = false
            nilPasteDefaults.removePersistentDomain(forName: nilPasteSuite)
            nilMarked.reportsMarkedText = true
            reset(); write("teh"); press("Space")
            nilMarked.reportsMarkedText = false
            press("Delete")
            check("nil_marked_restore_delete_releases_span", text.text == "the" && currentMarked() == "" && find("Restore teh") == nil)
            nilMarked.reportsMarkedText = true
            reset(); write("teh"); press("Space")
            nilMarked.reportsMarkedText = false
            press("x")
            check("nil_marked_restore_next_key_releases_span", text.text == "the x" && currentMarked() == "" && !keyboard.testHasComposition && find("Restore teh") == nil)

            // A lost Nepali + EN composition choice tap releases the held span and keeps the typed word.
            setTypingMode("Nepali + EN"); setAutoCorrect(true)
            nilMarked.reportsMarkedText = true
            reset(); write("teh")
            let nilRunner = expectedEnglish("teh", mode: .nepali)?.suggestions.first { $0 != "the" && $0 != "teh" } ?? ""
            var nilRunnerFound = slots().contains(nilRunner)
            for _ in 0..<40 where !nilRunnerFound {
                keyboard.testChangePage(by: 1)
                nilRunnerFound = slots().contains(nilRunner)
            }
            check("nil_marked_runner_reachable", nilRunnerFound)
            nilMarked.reportsMarkedText = false
            press("Choose " + nilRunner)
            check("nil_marked_choice_preserves_typed_word", text.text == "teh" && currentMarked() == "" && !keyboard.testHasComposition && find("Restore teh") == nil)

            // Sentence auto-capitalization and manual choices with marked text excluded from host context.
            let excluded = ViewEditor(text); excluded.excludeMarked = true; keyboard.testEditor = excluded
            setTypingMode("English"); setAutoCorrect(true)
            reset(); write("goi")
            check("excluded_context_hides_marked_word", excluded.contextBefore?.hasSuffix("goi") == false)
            press("Choose going"); wait(); textIs("excluded_suggestion_tap_commits", "going ")
            check("excluded_suggestion_tap_offers_typed", find("Choose goi") != nil)
            press("Choose goi"); wait(); textIs("excluded_typed_tap_restores", "goi")
            reset(); write("teh")
            check("excluded_context_teh_pending", slots() == ["teh", "the", runnerUp] && selectedSlot() == "the")
            press("Space"); textIs("excluded_context_space_corrects", "the ")
            press("Restore teh"); wait(); textIs("excluded_context_restore", "teh")

            reset(); keyboard.testAutoCapitalization = .sentences
            excluded.excludeMarked = true
            reset("Hello. "); placeCaret(("Hello. " as NSString).length)
            write("Teh")
            check("excluded_sentence_capitalization_pending", selectedSlot() == "The" && text.text == "Hello. Teh")
            press("Space"); textIs("excluded_sentence_capitalization_corrects", "Hello. The ")
            write("q")
            check("excluded_sentence_next_word_not_capitalized", text.text == "Hello. The q" && currentMarked() == "q" && find("Choose q") != nil)
            keyboard.testAutoCapitalization = UITextAutocapitalizationType.none

            // Sentence-clipped/short-context hosts still correct ordinary and existing text; visible backtick suppresses.
            let clipped = ViewEditor(text); clipped.sentenceBefore = true; clipped.shortContext = true; keyboard.testEditor = clipped
            setTypingMode("English"); setAutoCorrect(true)
            clipped.maxBefore = 24
            reset("an existing ordinary message with no code "); placeCaret(("an existing ordinary message with no code " as NSString).length)
            write("teh")
            check("clipped_existing_pending", selectedSlot() == "the")
            press("Space"); textIs("clipped_existing_corrects", "an existing ordinary message with no code the ")
            reset(); typeKeys("hello there. "); write("teh")
            check("clipped_multisentence_pending", selectedSlot() == "the")
            press("Space"); textIs("clipped_multisentence_corrects", "hello there. the ")
            clipped.maxBefore = nil
            reset("existing `open "); write("teh")
            check("visible_backtick_no_pending", selectedSlot() != "the")
            press("Space"); textIs("visible_backtick_suppresses", "existing `open teh ")

            // Fresh-field long inline code typed through the keyboard stays protected even when context is clipped.
            clipped.maxBefore = 24
            reset()
            text.insertText("`"); keyboard.textDidChange(text)
            let longCode = String(repeating: "abcdefghij", count: 6)
            write(longCode); press("Space")
            write("teh")
            check("long_code_no_pending", selectedSlot() != "the")
            press("Space")
            check("long_code_protected", text.text.hasSuffix("teh ") && !text.text.contains(" the "))
            clipped.maxBefore = nil
            text.insertText("`"); keyboard.textDidChange(text); press("Space")
            write("teh")
            check("after_code_closed_pending", selectedSlot() == "the")
            press("Space")
            check("after_code_closed_corrects", text.text.hasSuffix("` the "))

            // Deleting a newline from an open code line still re-seeds the visible backtick parity.
            reset("`code \n")
            press("Delete")
            textIs("newline_delete_code_text", "`code ")
            write("teh")
            check("newline_delete_open_code_no_pending", selectedSlot() != "the")
            press("Space"); textIs("newline_delete_open_code_protected", "`code teh ")

            // Protected words, names, places, chat words and lowercase days stay safe in both modes.
            for (modeName, modeKey) in [("English", "english"), ("Nepali + EN", "nepali_en")] {
                setTypingMode(modeName); setAutoCorrect(true)
                for word in ["sita", "binod", "didi", "jasto", "kathmandu", "nepal", "nepali", "pokhara", "pani", "ramesh", "suresh", "dipesh", "monday", "tuesday", "december"] {
                    reset(); write(word)
                    if modeKey == "english" {
                        check("protected_english_\(word)_not_pending", selectedSlot() == nil || selectedSlot() == word)
                        press("Space")
                        check("protected_english_\(word)_stays_typed", text.text == word + " ")
                    } else {
                        check("protected_nepali_en_\(word)_not_pending", selectedSlot() != "the" && !slots().contains("world"))
                        let expected = expectedNepali(word)
                        press("Space")
                        check("protected_nepali_en_\(word)_existing_conversion", text.text == expected + " ")
                    }
                }
            }
            setTypingMode("Nepali + EN"); setAutoCorrect(true)
            reset(); write("ma"); press("Space"); write("ghar"); press("Space"); write("wrold")
            check("nepali_en_context_wrold_no_pending", selectedSlot() != "world")
            press("Space")
            check("nepali_en_context_wrold_existing", text.text == expectedNepaliSequence(["ma", "ghar", "wrold"]))
            setTypingMode("English"); setAutoCorrect(true)
            reset(); write("ma"); press("Space"); write("ghar"); press("Space"); write("wrold")
            check("english_context_wrold_pending", selectedSlot() == "world")
            press("Space"); textIs("english_context_wrold_corrects", "ma ghar world ")

            // Positive contractions, I, and case-preserving corrections in both modes.
            for (modeName, modeKey) in [("English", "english"), ("Nepali + EN", "nepali_en")] {
                setTypingMode(modeName); setAutoCorrect(true)
                for (typed, corrected) in [("teh", "the"), ("dont", "don't"), ("i", "I")] {
                    reset(); write(typed)
                    check("positive_\(modeKey)_\(typed)_pending", selectedSlot() == corrected)
                    press("Space")
                    check("positive_\(modeKey)_\(typed)_corrects", text.text == corrected + " ")
                }
            }
            setTypingMode("English"); setAutoCorrect(true)
            reset(); press("Shift"); press("T"); write("eh")
            check("case_Teh_pending", selectedSlot() == "The")
            press("Space"); textIs("case_Teh_corrects", "The ")
            reset(); press("Shift"); press("D"); write("ont")
            check("case_Dont_pending", selectedSlot() == "Don't")
            press("Space"); textIs("case_Dont_corrects", "Don't ")

            // Protected/literal fields, autocorrection-off fields and All Nepali.
            setTypingMode("English"); setAutoCorrect(true)
            keyboard.testLiteralField = true; keyboard.textDidChange(nil)
            reset(); write("teh")
            check("literal_english_no_mark_or_pending", currentMarked() == "" && selectedSlot() == nil)
            press("Space"); textIs("literal_english_types_literally", "teh ")
            keyboard.testLiteralField = false; keyboard.textDidChange(nil)
            setTypingMode("Nepali + EN"); setAutoCorrect(true)
            keyboard.testLiteralField = true; keyboard.textDidChange(nil)
            reset(); write("teh")
            check("literal_nepali_no_composition", currentMarked() == "" && !keyboard.testHasComposition)
            press("Space"); textIs("literal_nepali_types_literally", "teh ")
            keyboard.testLiteralField = false; keyboard.textDidChange(nil)

            setTypingMode("English"); setAutoCorrect(true); keyboard.testAutocorrection = .no
            reset(); write("teh")
            check("no_autocorrect_english_no_mark_or_pending", currentMarked() == "" && slots().isEmpty)
            press("Space"); textIs("no_autocorrect_english_literal", "teh ")
            setTypingMode("Nepali + EN"); keyboard.testAutocorrection = .no
            reset(); write("teh")
            check("no_autocorrect_nepali_en_still_composes", currentMarked() == "teh" && keyboard.testHasComposition && selectedSlot() != "the")
            let noAutoExpected = expectedNepali("teh")
            press("Space"); textIs("no_autocorrect_nepali_en_converts", noAutoExpected + " ")
            keyboard.testAutocorrection = .default

            setTypingMode("All Nepali"); setAutoCorrect(true)
            reset(); write("teh")
            let allTop = expectedNepali("teh", mode: .allNepali)
            check("all_nepali_no_english_pending", selectedSlot() != "the" && !slots().contains("the"))
            press("Space"); textIs("all_nepali_existing_conversion", allTop + " ")

            // Long original words keep the pill compact with ellipsis and never meet the mode chip.
            for (modeName, modeKey) in [("English", "english"), ("Nepali + EN", "nepali_en")] {
                setTypingMode(modeName); setAutoCorrect(true); size(320)
                let prefix = modeKey == "nepali_en" ? "the " : ""
                reset(prefix); write("characteristicallyy")
                check("long_restore_\(modeKey)_pending", selectedSlot() == "characteristically")
                press("Space")
                restoreChipChecks("long_restore_\(modeKey)_chip", word: "characteristicallyy", compact: false, truncated: true)
                press("Restore characteristicallyy"); wait()
                check("long_restore_\(modeKey)_restores", text.text == prefix + "characteristicallyy")
            }
            size(380)

            // Setting off again hides correction/pending/restore while keeping suggestions and Nepali + EN behavior.
            setAutoCorrect(false)
            setTypingMode("English")
            reset(); write("teh")
            check("setting_off_english_typed_center", selectedSlot() == "teh" && slots().contains("the"))
            press("Space"); textIs("setting_off_english_space_typed", "teh ")
            check("setting_off_no_restore", find("Restore teh") == nil)
            setTypingMode("Nepali + EN")
            reset(); write("teh")
            check("setting_off_nepali_en_existing", selectedSlot() == nepaliTeh && find("Choose the") == nil)
            press("Space"); textIs("setting_off_nepali_en_existing_conversion", nepaliTeh + " ")

            // Correction and restore each stay one edit over the owned marked span: no
            // multi-call committed-text deletion. UIKit's host Undo/Redo is host-controlled;
            // the injected UITextView undo manager throws on marked-text edits in this harness,
            // so Undo/Redo remains a documented manual check rather than an automated undo call.
            setTypingMode("English"); setAutoCorrect(true)
            reset(); write("teh"); let undoHost = host(); let undoDeletes = undoHost.deletes
            press("Space")
            check("correction_single_edit_before_host_undo_check", text.text == "the " && undoHost.deletes == undoDeletes)
            let undoInserts = undoHost.inserts.count
            press("Restore teh"); wait()
            check("restore_single_edit_before_host_undo_check", text.text == "teh" && undoHost.deletes == undoDeletes && undoHost.inserts.count == undoInserts + 1)

            keyboard.testAutoCapitalization = UITextAutocapitalizationType.none
            keyboard.testAutocorrection = .default
            keyboard.testLiteralField = false
            keyboard.testEditor = ViewEditor(text)
            setAutoCorrect(false)
            setTypingMode("Nepali + EN")
            reset()
        }
        // Return reaches a page as Enter only when its line break is written on its own (#258).
        let passes = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.beforeTimers.rawValue, true, 0) { _, _ in ViewEditor.pass += 1 }
        CFRunLoopAddObserver(CFRunLoopGetMain(), passes, .commonModes)
        let returnEditor = keyboard.testEditor
        let recorder = ViewEditor(text); keyboard.testEditor = recorder
        func tap(_ labels: String...) { for label in labels { find(label)?.sendActions(for: .touchUpInside) } }
        func startReturn() { clear(); recorder.writes = [] }
        func lineBreaksAlone(_ count: Int) -> Bool {
            let breaks = recorder.writes.filter { $0.text.contains("\n") }
            return breaks.count == count && breaks.allSatisfy { one in one.text == "\n" && recorder.writes.filter { $0.pass == one.pass }.count == 1 }
        }
        let ghar = first("ghar")
        startReturn(); quick("ghar"); tap("Return"); wait(0.2); textIs("return_after_word", ghar + "\n"); check("return_is_written_alone", lineBreaksAlone(1))
        startReturn(); quick("ghar"); tap("Return", "Return"); wait(0.2); textIs("return_twice", ghar + "\n\n"); check("each_return_is_written_alone", lineBreaksAlone(2))
        startReturn(); quick("ghar"); tap("Return"); quick("m"); wait(0.2); textIs("letter_after_return", ghar + "\nm"); check("return_is_not_joined_with_next_letter", lineBreaksAlone(1))
        startReturn(); quick("ghar"); tap("Return"); quick("ma"); tap("Return"); quick("na "); wait(0.3)
        textIs("keys_after_return_stay_in_order", ghar + "\n" + first("ma") + "\n" + first("na") + " "); check("returns_in_fast_typing_are_alone", lineBreaksAlone(2))
        startReturn(); quick("ghar"); tap("Return", "Return", "Delete"); wait(0.2); textIs("delete_after_two_returns", ghar + "\n")
        startReturn(); recorder.onWrite = { if $0 == "\n" { recorder.onWrite = nil; DispatchQueue.main.async { quick("a") } } }
        quick("ghar"); tap("Return"); quick("m"); wait(0.2); textIs("key_pressed_while_keys_wait_goes_last", ghar + "\nma")
        // A waiting letter that changes the finished word; the next keys arrive during the change.
        func settled(_ labels: [String]) -> String { startReturn(); for label in labels { press(label); wait(0.4) }; return text.text }
        let changed = settled(["g", "h", "a", "r", "Return", "Delete", "m", "a", "Space"])
        startReturn(); recorder.onWrite = { if $0 == "delete", recorder.writes.filter({ $0.text == "delete" }).count == 2 { recorder.onWrite = nil; tap("Space") } }
        quick("ghar"); tap("Return", "Delete"); quick("ma"); wait(1); recorder.onWrite = nil
        textIs("waiting_letter_changes_finished_word", changed)
        // Return and a letter pressed while a finished word is being taken up.
        let takenUp = settled(["g", "h", "a", "r", "Space", "Delete", "m", "Return", "x"])
        startReturn(); for label in ["g", "h", "a", "r", "Space", "Delete"] { press(label); wait(0.4) }
        tap("m", "Return", "x"); wait(1); textIs("return_while_word_is_taken_up", takenUp); check("return_after_taken_up_word_is_alone", lineBreaksAlone(1))
        // The line break and the keys behind it never reach another field.
        startReturn(); quick("ghar"); tap("Return", "Return"); quick("m"); keyboard.testLiteralField = true; wait(0.2); textIs("waiting_keys_not_written_to_protected_field", ghar)
        quick("x"); textIs("protected_field_types_after_dropped_keys", ghar + "x"); keyboard.testLiteralField = false
        let nextView = UITextView(frame: text.frame); nextView.inputView = UIView(); let nextField = ViewEditor(nextView)
        startReturn(); quick("ghar"); tap("Return", "Return"); quick("m"); keyboard.testEditor = nextField; wait(0.2)
        check("waiting_keys_not_written_to_next_field", text.text == ghar && nextView.text.isEmpty)
        quick("ma "); wait(0.2); check("next_field_types_after_dropped_keys", nextView.text == first("ma") + " "); nextView.text = ""
        keyboard.testEditor = recorder; startReturn(); recorder.onWrite = { if $0 == "\n" { recorder.onWrite = nil; keyboard.testEditor = nextField } }
        quick("ghar"); tap("Return"); quick("m"); wait(0.2); check("letter_dropped_when_field_changes_after_return", text.text == ghar + "\n" && nextView.text.isEmpty)
        keyboard.testEditor = recorder; clear(); selectMode("English")
        check("return_english_mode", find("Typing mode")?.accessibilityValue == "English")
        quick("hd"); tap("Return"); wait(0.1); textIs("return_in_english_immediate", "hd\n"); press("Typing mode")
        keyboard.testEditor = returnEditor; CFRunLoopRemoveObserver(CFRunLoopGetMain(), passes, .commonModes)
        // Swipe typing: gesture, trail, alternatives, guards, autocorrect integration.
        do {
            func setAutoCorrect(_ on: Bool) { UserDefaults.standard.set(on, forKey: KeyboardViewController.autoCorrectEnglishKey) }
            func currentMarked() -> String { text.markedTextRange.flatMap { text.text(in: $0) } ?? "" }
            func trail() -> UIView? { descendants(view).first { String(describing: type(of: $0)).contains("SwipeTrailView") } }
            func trailVisible() -> Bool { trail()?.isHidden == false }
            func swipeButtons() -> [(value: String, selected: Bool, button: UIButton)] {
                let row = descendants(view).first { $0.accessibilityIdentifier == "prediction-row" }!
                return descendants(row).compactMap { $0 as? UIButton }.filter {
                    guard !$0.isHidden else { return false }
                    return ($0.accessibilityLabel ?? "").hasPrefix("Choose ")
                }.map { button in
                    (String((button.accessibilityLabel ?? "").dropFirst("Choose ".count)),
                     button.accessibilityTraits.contains(.selected), button)
                }
            }
            func swipeChoices() -> [String] { swipeButtons().map(\.value) }
            func swipeSelected() -> String? { swipeButtons().first { $0.selected }?.value }
            func keyButton(_ char: Character) -> UIButton {
                let lower = String(char).lowercased(), upper = String(char).uppercased()
                return find(lower) ?? find(upper) ?? find(String(char))!
            }
            func swipeWord(_ word: String, capture name: String? = nil, cancel: Bool = false, afterThreshold: (() -> Void)? = nil) {
                let first = rect(keyButton(word.first!))
                let touch = down(CGPoint(x: first.midX, y: first.midY))
                func move(_ to: CGPoint) {
                    let from = touch.point
                    for step in 1...5 {
                        let fraction = CGFloat(step) / 5
                        touch.point = CGPoint(x: from.x + (to.x - from.x) * fraction, y: from.y + (to.y - from.y) * fraction)
                        grid.touchesMoved([touch], with: nil)
                    }
                }
                var previous: Character?
                var fired = false
                for char in word {
                    let target = rect(keyButton(char))
                    let center = CGPoint(x: target.midX, y: target.midY)
                    if previous == char {
                        let r: CGFloat = 8
                        for point in [CGPoint(x: center.x + r, y: center.y), CGPoint(x: center.x + r, y: center.y - r),
                                      CGPoint(x: center.x - r, y: center.y - r), CGPoint(x: center.x - r, y: center.y + r),
                                      CGPoint(x: center.x + r, y: center.y + r), center] {
                            move(point)
                            if !fired, afterThreshold != nil { fired = true; afterThreshold?() }
                        }
                    } else if previous != nil {
                        move(center)
                        if !fired, afterThreshold != nil { fired = true; afterThreshold?() }
                    }
                    previous = char
                }
                if let name { capture(name) }
                if cancel { grid.touchesCancelled([touch], with: nil) } else { up(touch) }
            }
            func swipeSwitch() -> UISwitch? {
                keyboard.settingsPanel.flatMap { descendants($0).compactMap { $0 as? UISwitch }.first { $0.accessibilityIdentifier == "keyboard-swipe-typing" } }
            }
            func setSwipe(_ on: Bool) {
                if keyboard.settingsPanel == nil { clear(); press("Keyboard settings") }
                if let toggle = swipeSwitch(), toggle.isOn != on { toggle.isOn = on; toggle.sendActions(for: .valueChanged) }
                press("Close settings")
                clear()
            }
            func setEnglishMode() {
                if find("Letters") != nil { press("Letters") }
                clear()
                for _ in 0..<4 where mode()?.accessibilityValue != "English" { press("Typing mode") }
                clear()
            }
            func drag(_ from: Character, to: Character, steps: Int = 5, release: Bool = true) -> FakeTouch {
                let a = rect(keyButton(from)), b = rect(keyButton(to))
                let touch = down(CGPoint(x: a.midX, y: a.midY))
                let start = touch.point, end = CGPoint(x: b.midX, y: b.midY)
                for step in 1...steps {
                    let f = CGFloat(step) / CGFloat(steps)
                    touch.point = CGPoint(x: start.x + (end.x - start.x) * f, y: start.y + (end.y - start.y) * f)
                    grid.touchesMoved([touch], with: nil)
                }
                if release { up(touch) }
                return touch
            }

            keyboard.testLiteralField = false
            keyboard.testAutoCapitalization = UITextAutocapitalizationType.none
            keyboard.testAutocorrection = .default
            keyboard.testEditor = ViewEditor(text)
            UserDefaults.standard.removeObject(forKey: KeyboardViewController.swipeTypingKey)
            keyboard.testSwipeDelay = 0
            keyboard.testSwipeOverride = nil
            keyboard.testSwipeFails = false
            setAutoCorrect(false)
            setEnglishMode()
            size(380)
            check("swipe_default_on", KeyboardViewController.savedSwipeTyping)
            check("swipe_warmed_before_first_glide", keyboard.testSwipeWarmCount > 0)
            wait(0.05)

            // Settings switch: off stops trail/decode/warm and restores English slide-to-key; on warms again.
            clear(); press("Keyboard settings")
            check("swipe_setting_present_default_on", swipeSwitch()?.isOn == true && swipeSwitch()?.accessibilityLabel == "Swipe typing")
            let warmBeforeOff = keyboard.testSwipeWarmCount
            swipeSwitch()?.isOn = false; swipeSwitch()?.sendActions(for: .valueChanged)
            check("swipe_setting_off_saved", !KeyboardViewController.savedSwipeTyping)
            press("Close settings")
            let decodeBeforeOff = keyboard.testSwipeDecodeCount
            clear(); let offDrag = drag("w", to: "t", release: false)
            check("swipe_off_no_trail", !trailVisible())
            up(offDrag); wait(0.05)
            textIs("swipe_off_english_slide_to_key", "t")
            check("swipe_off_no_decode", keyboard.testSwipeDecodeCount == decodeBeforeOff)
            check("swipe_off_no_warm", keyboard.testSwipeWarmCount == warmBeforeOff)
            let warmBeforeOn = keyboard.testSwipeWarmCount
            setSwipe(true)
            check("swipe_setting_on_saved", KeyboardViewController.savedSwipeTyping)
            check("swipe_on_warms_again", keyboard.testSwipeWarmCount > warmBeforeOn)
            wait(0.05)

            // Host suggestions off: no eligibility, trail, decode or warm; enabling in eligible English warms.
            keyboard.testAutocorrection = .no
            keyboard.textDidChange(nil)
            wait(0.05)
            check("swipe_suggestions_off_ineligible", !keyboard.testSwipeEligible)
            let warmBeforeSuggestOff = keyboard.testSwipeWarmCount
            let decodeBeforeSuggestOff = keyboard.testSwipeDecodeCount
            clear("I")
            let suggestOffGlide = down(CGPoint(x: rect(keyButton("w")).midX, y: rect(keyButton("w")).midY))
            for char in "orld" {
                let target = rect(keyButton(char)); suggestOffGlide.point = CGPoint(x: target.midX, y: target.midY)
                grid.touchesMoved([suggestOffGlide], with: nil)
            }
            check("swipe_suggestions_off_no_trail", !trailVisible())
            up(suggestOffGlide); wait(0.15)
            check("swipe_suggestions_off_no_decode", keyboard.testSwipeDecodeCount == decodeBeforeSuggestOff)
            check("swipe_suggestions_off_no_warm", keyboard.testSwipeWarmCount == warmBeforeSuggestOff)
            setSwipe(false)
            let warmBeforeSuggestOffOn = keyboard.testSwipeWarmCount
            setSwipe(true)
            check("swipe_suggestions_off_turning_on_no_warm", keyboard.testSwipeWarmCount == warmBeforeSuggestOffOn && !keyboard.testSwipeEligible)
            keyboard.testAutocorrection = .default
            keyboard.textDidChange(nil)
            wait(0.05)
            check("swipe_suggestions_on_warms_eligible_english", keyboard.testSwipeEligible && keyboard.testSwipeWarmCount > warmBeforeSuggestOffOn)
            wait(0.05)

            // A new mode warms its own lists once.
            let warmBeforeNepali = keyboard.testSwipeWarmCount
            press("Typing mode")
            check("swipe_nepali_mode_selected", mode()?.accessibilityValue == "Nepali + EN")
            check("swipe_nepali_mode_warms", keyboard.testSwipeEligible && keyboard.testSwipeWarmCount == warmBeforeNepali + 1)
            setEnglishMode()
            wait(0.05)
            // All Nepali was passed on the way. English was warm already.
            check("swipe_returning_to_english_warms_nothing", keyboard.testSwipeEligible && keyboard.testSwipeWarmCount == warmBeforeNepali + 2)
            wait(0.05)

            // Common word, trail while active, popup cancelled at threshold, no leading key.
            clear()
            var popupAtThreshold: UIView?
            var trailAtThreshold = false
            swipeWord("hello", capture: "neptype-native-keyboard-swipe-trail.png") {
                popupAtThreshold = popup()
                trailAtThreshold = trailVisible()
            }
            waitUntil { text.text == "hello " }
            check("swipe_hello_inserted", text.text == "hello ")
            check("swipe_hello_selected", swipeSelected() == "hello" && swipeChoices().contains("hello"))
            check("swipe_popup_cancelled_at_threshold", popupAtThreshold == nil)
            check("swipe_trail_visible_while_gliding", trailAtThreshold)
            check("swipe_trail_not_accessible", trail()?.isAccessibilityElement == false && trail()?.accessibilityElementsHidden == true)
            let trailView = trail()
            size(440); capture("neptype-native-keyboard-swipe.png"); size(380)
            wait(0.25)
            check("swipe_trail_fades_after_lift", trailView?.isHidden == true)

            // Leading space only follows non-whitespace text and skips opening brackets/quotes.
            clear("hello,"); swipeWord("world"); waitUntil { text.text == "hello, world " }
            textIs("swipe_leading_space_after_punctuation", "hello, world ")
            clear("I"); swipeWord("am"); waitUntil { text.text == "I am " }
            textIs("swipe_leading_space_after_letter", "I am ")
            clear("hi "); swipeWord("world"); waitUntil { text.text == "hi world " }
            textIs("swipe_no_extra_space_after_space", "hi world ")
            clear("hi\n"); swipeWord("world"); waitUntil { text.text == "hi\nworld " }
            textIs("swipe_no_extra_space_after_newline", "hi\nworld ")
            for (delimiter, name) in [("(", "paren"), ("[", "bracket"), ("{", "brace"), ("\"", "double_quote"), ("'", "single_quote")] {
                clear(delimiter); swipeWord("world"); waitUntil { text.text == delimiter + "world " }
                textIs("swipe_no_leading_space_after_" + name, delimiter + "world ")
            }
            clear("say \""); swipeWord("world"); waitUntil { text.text == "say \"world " }
            textIs("swipe_no_leading_space_after_opening_quote_word", "say \"world ")
            clear("(\""); swipeWord("world"); waitUntil { text.text == "(\"world " }
            textIs("swipe_no_leading_space_after_quote_after_bracket", "(\"world ")
            clear("\"hello\""); swipeWord("world"); waitUntil { text.text == "\"hello\" world " }
            textIs("swipe_leading_space_after_closing_quote", "\"hello\" world ")
            clear("dogs'"); swipeWord("world"); waitUntil { text.text == "dogs' world " }
            textIs("swipe_leading_space_after_apostrophe", "dogs' world ")
            clear("hello,"); swipeWord("world"); waitUntil { text.text == "hello, world " }
            if let alt = swipeChoices().first(where: { $0 != "world" }) {
                press("Choose " + alt); waitUntil { text.text == "hello, " + alt + " " }
                textIs("swipe_replacement_preserves_leading_space", "hello, " + alt + " ")
                press("Numbers and symbols"); press("."); press("Letters")
                textIs("swipe_replacement_leading_space_then_stop", "hello, " + alt + ".")
            } else { check("swipe_replacement_leading_space_available", false) }

            // Short drag below threshold types the pressed key, not the neighbour or a swipe.
            let decodeBeforeShort = keyboard.testSwipeDecodeCount
            clear(); _ = drag("w", to: "e")
            wait(0.1)
            textIs("swipe_below_threshold_types_original", "w")
            check("swipe_below_threshold_no_decode", keyboard.testSwipeDecodeCount == decodeBeforeShort)
            check("swipe_below_threshold_no_trail", !trailVisible())

            // Moving around inside the starting key does not start a glide even past the length threshold.
            clear()
            let jitterDecodeBefore = keyboard.testSwipeDecodeCount
            let wFrame = rect(keyButton("w"))
            let jitterTouch = down(CGPoint(x: wFrame.midX, y: wFrame.midY))
            for dx: CGFloat in [8, -8, 8, -8, 8] {
                jitterTouch.point = CGPoint(x: wFrame.midX + dx, y: wFrame.midY + 4)
                grid.touchesMoved([jitterTouch], with: nil)
            }
            check("swipe_jitter_inside_key_no_trail", !trailVisible())
            up(jitterTouch); wait(0.05)
            textIs("swipe_jitter_inside_key_types_letter", "w")
            check("swipe_jitter_inside_key_no_decode", keyboard.testSwipeDecodeCount == jitterDecodeBefore)

            // A memory warning cancels a glide but leaves held keys alone.
            clear(); let warnedLetter = down("a"); keyboard.didReceiveMemoryWarning(); up(warnedLetter); wait(0.05)
            textIs("memory_warning_keeps_held_letter", "a")
            clear(String(repeating: "a", count: 200)); let warnedDelete = down("Delete"); wait(0.1)
            keyboard.didReceiveMemoryWarning()
            let lengthAtWarning = text.text.count
            waitUntil { text.text.count < lengthAtWarning }
            check("memory_warning_keeps_delete_repeating", text.text.count < lengthAtWarning)
            up(warnedDelete); wait(0.05)
            clear(); let warnedGlide = drag("w", to: "t", release: false)
            check("memory_warning_glide_trail", trailVisible())
            keyboard.didReceiveMemoryWarning()
            check("memory_warning_cancels_glide", !trailVisible())
            up(warnedGlide); wait(0.05)
            textIs("memory_warning_glide_types_nothing", "")

            // Literal fields keep slide-to-key and never show a trail or decode.
            clear(); keyboard.testLiteralField = true; keyboard.textDidChange(nil)
            let decodeBeforeLiteral = keyboard.testSwipeDecodeCount
            let literalDrag = drag("w", to: "t", release: false)
            check("swipe_literal_no_trail", !trailVisible())
            up(literalDrag); wait(0.05)
            textIs("swipe_literal_slide_to_key", "t")
            check("swipe_literal_no_decode", keyboard.testSwipeDecodeCount == decodeBeforeLiteral)
            keyboard.testLiteralField = false; keyboard.textDidChange(nil)

            // Active glide owns the grid and ignores a second finger; preemption works before threshold.
            clear()
            let glide = down(CGPoint(x: rect(keyButton("w")).midX, y: rect(keyButton("w")).midY))
            for char in "orld" {
                let target = rect(keyButton(char))
                glide.point = CGPoint(x: target.midX, y: target.midY)
                grid.touchesMoved([glide], with: nil)
            }
            check("swipe_glide_active_before_second_finger", trailVisible())
            let second = down("a")
            up(second)
            up(glide)
            waitUntil { text.text?.hasSuffix(" ") == true }
            check("swipe_active_ignores_extra_finger", text.text == "world " || text.text == "word " || text.text == "wood ")
            clear()
            let firstFinger = down(CGPoint(x: rect(keyButton("w")).midX, y: rect(keyButton("w")).midY))
            firstFinger.point.x += 10; grid.touchesMoved([firstFinger], with: nil)
            let secondFinger = down("a")
            up(firstFinger); up(secondFinger); wait(0.05)
            textIs("swipe_preempt_before_threshold", "wa")

            // Alternatives: tap to replace, re-replace, selected no-op, paging and all suggestions.
            setAutoCorrect(true); keyboard.testAutocorrection = .default
            clear(); swipeWord("hello"); waitUntil { text.text == "hello " }
            let firstAlternatives = swipeChoices().filter { $0 != "hello" }
            check("swipe_alternatives_shown", firstAlternatives.count >= 1)
            if let alt = firstAlternatives.first {
                press("Choose " + alt); waitUntil { text.text == alt + " " }
                check("swipe_alternative_replaces", text.text == alt + " ")
                check("swipe_alternative_previous_available", swipeChoices().contains("hello") && swipeSelected() == alt)
                press("Choose " + alt); wait(0.1)
                check("swipe_selected_tap_no_duplicate", text.text == alt + " ")
                if let secondAlt = swipeChoices().first(where: { $0 != alt }) {
                    press("Choose " + secondAlt); waitUntil { text.text == secondAlt + " " }
                    check("swipe_alternative_switch_again", text.text == secondAlt + " ")
                }
            }
            clear(); swipeWord("hello"); waitUntil { text.text == "hello " }
            let firstPageChoices = swipeChoices()
            keyboard.testChangePage(by: 1); wait(0.05)
            check("swipe_paging_changes_choices", swipeChoices() != firstPageChoices && swipeSelected() == "hello")
            if let pagedAlt = swipeChoices().first(where: { $0 != "hello" }) {
                press("Choose " + pagedAlt); waitUntil { text.text == pagedAlt + " " }
                check("swipe_paged_alternative_replaces", text.text == pagedAlt + " ")
            }
            clear(); swipeWord("hello"); waitUntil { text.text == "hello " }
            if let more = descendants(view).first(where: { $0.accessibilityIdentifier == "all-suggestions-button" }) as? UIButton, !more.isHidden {
                more.sendActions(for: .touchUpInside); wait(0.05)
                check("swipe_all_suggestions_opens", keyboard.candidatePanel != nil)
                if let allAlt = swipeChoices().first(where: { $0 != "hello" }) {
                    press("Choose " + allAlt); waitUntil { text.text == allAlt + " " }
                    check("swipe_all_suggestions_choose", text.text == allAlt + " ")
                }
                if keyboard.candidatePanel != nil { press("Hide all suggestions") }
            } else { check("swipe_all_suggestions_available", false) }

            // Punctuation replaces automatic space after swipe and after replacement.
            clear(); swipeWord("world"); waitUntil { text.text == "world " }
            press("Numbers and symbols"); press("."); press("Letters")
            textIs("swipe_stop_replaces_space", "world.")
            clear(); swipeWord("world"); waitUntil { text.text == "world " }
            if let alt = swipeChoices().first(where: { $0 != "world" }) {
                press("Choose " + alt); waitUntil { text.text == alt + " " }
                press("Numbers and symbols"); press("."); press("Letters")
                textIs("swipe_alternative_stop_replaces_space", alt + ".")
            }
            clear(); swipeWord("world"); waitUntil { text.text == "world " }
            press("Delete"); wait(0.05)
            textIs("swipe_delete_clears_alternatives", "world")
            check("swipe_delete_clears_bar", keyboard.testSwipedWord == nil)
            clear(); swipeWord("world"); waitUntil { text.text == "world " }
            press("a"); wait(0.05)
            check("swipe_then_type_clears_alternatives", text.text?.hasPrefix("world a") == true)
            press("Delete"); press("Delete")
            clear(); swipeWord("world"); waitUntil { text.text == "world " }
            press("Space"); wait(0.05)
            textIs("swipe_then_space_no_double", "world ")
            clear(); swipeWord("world"); waitUntil { text.text == "world " }
            press("Return"); wait(0.05)
            textIs("swipe_then_return", "world \n")
            check("swipe_return_clears_state", keyboard.testSwipedWord == nil)

            // Existing ASCII, number, emoji and Devanagari text before the caret stays intact.
            clear("123 😀 नमस्ते "); swipeWord("world"); waitUntil { text.text == "123 😀 नमस्ते world " }
            textIs("swipe_preserves_existing_text", "123 😀 नमस्ते world ")

            // Capitalization, proper names, one-shot Shift and Caps Lock.
            clear(); press("Shift"); swipeWord("hello"); waitUntil { text.text == "Hello " }
            textIs("swipe_one_shot_shift_title", "Hello ")
            check("swipe_one_shot_shift_resets", find("Shift")?.accessibilityValue == "Off")
            swipeWord("hello"); waitUntil { text.text == "Hello hello " }
            textIs("swipe_after_shift_lowercase", "Hello hello ")
            clear(); press("Shift"); press("Shift")
            check("swipe_caps_lock_on", find("Shift")?.accessibilityValue == "Caps lock")
            swipeWord("hello"); waitUntil { text.text == "HELLO " }
            textIs("swipe_caps_lock_upper", "HELLO ")
            check("swipe_caps_lock_stays", find("Shift")?.accessibilityValue == "Caps lock")
            press("Shift")
            clear(); setLowercase(false); swipeWord("hello"); waitUntil { text.text == "hello " }
            textIs("swipe_drawn_capitals_shift_off", "hello ")
            clear(); press("Shift"); swipeWord("hello"); waitUntil { text.text == "Hello " }
            textIs("swipe_drawn_capitals_shift_on", "Hello ")
            clear(); setLowercase(true); UserDefaults.standard.removeObject(forKey: KeyboardViewController.showLowercaseKeysKey)
            clear(); swipeWord("iphone"); waitUntil { text.text?.hasSuffix(" ") == true }
            textIs("swipe_proper_name_iphone", "iPhone ")
            clear(); swipeWord("nepal"); waitUntil { text.text?.hasSuffix(" ") == true }
            textIs("swipe_proper_name_nepal", "Nepal ")
            clear(); swipeWord("dont"); waitUntil { text.text?.hasSuffix(" ") == true }
            textIs("swipe_contraction", "don't ")
            for (typed, pair) in [("its", ["its", "it's"]), ("well", ["well", "we'll"]),
                                  ("were", ["were", "we're"]), ("hell", ["hell", "he'll"]),
                                  ("shell", ["shell", "she'll"])] {
                clear(); swipeWord(typed); waitUntil { text.text?.hasSuffix(" ") == true }
                let choices = swipeChoices()
                check("swipe_shared_key_" + typed, pair.allSatisfy { choices.contains($0) })
            }
            clear(); keyboard.testAutoCapitalization = .sentences; swipeWord("world"); waitUntil { text.text == "World " }
            textIs("swipe_sentence_autocapitalization", "World ")
            keyboard.testAutoCapitalization = UITextAutocapitalizationType.none
            check("swipe_choices_accessibility", swipeButtons().first(where: { $0.selected })?.button.accessibilityLabel == "Choose World" && swipeButtons().first(where: { $0.selected })?.button.accessibilityValue == "Selected")
            clear(); swipeWord("hello"); waitUntil { text.text == "hello " }
            if let alt = swipeButtons().first(where: { !$0.selected }) {
                check("swipe_alternative_accessible_activate", alt.button.accessibilityActivate())
                waitUntil { text.text == alt.value + " " }
                check("swipe_alternative_activated", text.text == alt.value + " ")
            }

            // Delayed results are dropped after typing, a newer glide, caret move-away-and-back and field change.
            setAutoCorrect(false)
            keyboard.testSwipeDelay = 0.25
            clear(); swipeWord("world"); press("a"); wait(0.5)
            check("swipe_stale_after_typing", text.text?.hasPrefix("a") == true && !(text.text?.contains("world") ?? true))
            clear(); swipeWord("world"); swipeWord("hello"); wait(0.8)
            check("swipe_second_glide_wins", text.text == "hello ")
            clear("abc"); text.selectedRange = NSRange(location: 3, length: 0); keyboard.textDidChange(text)
            swipeWord("world")
            text.selectedRange = NSRange(location: 0, length: 0); keyboard.textDidChange(text)
            text.selectedRange = NSRange(location: 3, length: 0); keyboard.textDidChange(text)
            wait(0.5)
            textIs("swipe_stale_after_caret_away_and_back", "abc")
            clear(); swipeWord("world")
            let originalEditor = keyboard.testEditor!
            keyboard.testEditor = ViewEditor(text, documentIdentifier: UUID())
            wait(0.5)
            textIs("swipe_stale_after_field_change", "")
            keyboard.testEditor = originalEditor
            keyboard.testSwipeDelay = 0
            wait(0.05)

            // A new key touch-down (held letter or Delete) invalidates a pending result immediately.
            keyboard.testSwipeDelay = 0.25
            clear(); swipeWord("world"); let heldKey = down("a")
            wait(0.5)
            textIs("swipe_stale_after_key_down", "")
            up(heldKey); wait(0.05)
            clear(); swipeWord("world"); let heldDelete = down("Delete")
            wait(0.5)
            textIs("swipe_stale_after_delete_down", "")
            up(heldDelete); wait(0.05)
            keyboard.testSwipeDelay = 0
            wait(0.05)

            // Field, literal and mode changes during an active glide cancel it and clear its trail.
            clear()
            let fieldGlide = down(CGPoint(x: rect(keyButton("w")).midX, y: rect(keyButton("w")).midY))
            for char in "orld" {
                let target = rect(keyButton(char)); fieldGlide.point = CGPoint(x: target.midX, y: target.midY)
                grid.touchesMoved([fieldGlide], with: nil)
            }
            check("swipe_active_field_glide_trail", trailVisible())
            keyboard.testEditor = ViewEditor(text, documentIdentifier: UUID())
            keyboard.textDidChange(nil); wait(0.1)
            check("swipe_field_change_cancels_active_glide", !trailVisible())
            up(fieldGlide); wait(0.2)
            textIs("swipe_field_change_active_glide_no_insert", "")
            keyboard.testEditor = ViewEditor(text)
            keyboard.textDidChange(nil); wait(0.05)
            clear()
            let literalGlide = down(CGPoint(x: rect(keyButton("w")).midX, y: rect(keyButton("w")).midY))
            for char in "orld" {
                let target = rect(keyButton(char)); literalGlide.point = CGPoint(x: target.midX, y: target.midY)
                grid.touchesMoved([literalGlide], with: nil)
            }
            keyboard.testLiteralField = true
            keyboard.textDidChange(nil); wait(0.1)
            check("swipe_literal_change_cancels_active_glide", !trailVisible())
            up(literalGlide); wait(0.2)
            textIs("swipe_literal_change_active_glide_no_insert", "")
            keyboard.testLiteralField = false
            keyboard.textDidChange(nil); wait(0.05)
            clear()
            let modeGlide = down(CGPoint(x: rect(keyButton("w")).midX, y: rect(keyButton("w")).midY))
            for char in "orld" {
                let target = rect(keyButton(char)); modeGlide.point = CGPoint(x: target.midX, y: target.midY)
                grid.touchesMoved([modeGlide], with: nil)
            }
            check("swipe_active_mode_glide_trail", trailVisible())
            press("Typing mode"); wait(0.1)
            check("swipe_mode_change_cancels_active_glide", !trailVisible() && mode()?.accessibilityValue == "Nepali + EN")
            up(modeGlide); wait(0.2)
            textIs("swipe_mode_change_active_glide_no_insert", "")
            setEnglishMode(); wait(0.05)

            // Page switches clear swipe choices and stale results, and the bar hides off letters.
            clear(); swipeWord("world"); waitUntil { text.text == "world " }
            check("swipe_before_symbols_visible", swipeSelected() == "world")
            press("Numbers and symbols"); wait(0.05)
            check("swipe_symbols_clears_choice", keyboard.testSwipedWord == nil && swipeChoices().isEmpty)
            press("Letters")
            clear(); keyboard.testSwipeDelay = 0.25
            swipeWord("world"); press("Numbers and symbols"); press("Letters"); wait(0.5)
            textIs("swipe_stale_after_symbols_toggle", "")
            keyboard.testSwipeDelay = 0
            wait(0.05)

            // A delayed host echo of our own insert must not drop a second swipe already decoding.
            keyboard.testOwnEditGrace = 0.4
            keyboard.testSwipeDelay = 0.25
            clear(); swipeWord("hello"); waitUntil { text.text == "hello " }
            swipeWord("world")
            keyboard.textDidChange(nil)
            waitUntil { text.text == "hello world " }
            textIs("swipe_fast_second_survives_own_edit_echo", "hello world ")
            keyboard.testSwipeDelay = 0
            keyboard.testOwnEditGrace = 0
            wait(0.05)

            // Empty and failed decoding change nothing and clear the trail.
            clear(); keyboard.testSwipeOverride = { _, _, _ in [] }; swipeWord("world"); wait(0.2)
            textIs("swipe_empty_no_insert", "")
            check("swipe_empty_no_bar", swipeChoices().isEmpty)
            wait(0.2); check("swipe_empty_trail_cleared", !trailVisible())
            clear(); keyboard.testSwipeOverride = nil; keyboard.testSwipeFails = true; swipeWord("world"); wait(0.2)
            textIs("swipe_failure_no_insert", "")
            wait(0.2); check("swipe_failure_trail_cleared", !trailVisible())
            keyboard.testSwipeFails = false

            // Typed English composition + swipe: commit typed word as typed + space, no correction/restore.
            setAutoCorrect(true); keyboard.testAutocorrection = .default
            clear(); write("teh")
            check("swipe_comp_ready", currentMarked() == "teh" && swipeSelected() == "the")
            swipeWord("world"); waitUntil { text.text == "teh world " }
            textIs("swipe_comp_commits_typed_as_typed", "teh world ")
            check("swipe_comp_no_restore", find("Restore teh") == nil && currentMarked() == "")
            check("swipe_comp_bar_precedence", swipeSelected() == "world" && swipeChoices().contains("world"))
            clear(); write("i")
            swipeWord("am"); waitUntil { text.text == "i am " }
            textIs("swipe_standalone_i_committed_as_typed", "i am ")
            clear(); write("i"); press("Space"); waitUntil { text.text == "I " }
            textIs("space_after_standalone_i_still_capitalizes", "I ")
            let staleBase = ViewEditor(text)
            let staleEditor = StaleContextAfterInsertEditor(staleBase)
            keyboard.testEditor = staleEditor
            clear(); write("teh"); staleEditor.armStale = true
            swipeWord("world"); waitUntil { text.text == "teh world " }
            textIs("swipe_composition_commit_ignores_stale_context", "teh world ")
            keyboard.testEditor = ViewEditor(text); wait(0.05)
            // Cancelled, empty and failed glides leave the composition and pending correction untouched.
            for (name, setup) in [("cancel", 0), ("empty", 1), ("failure", 2)] {
                clear(); write("teh")
                if setup == 0 {
                    swipeWord("hello", cancel: true)
                } else if setup == 1 {
                    keyboard.testSwipeOverride = { _, _, _ in [] }; swipeWord("hello"); keyboard.testSwipeOverride = nil
                } else {
                    keyboard.testSwipeFails = true; swipeWord("hello"); keyboard.testSwipeFails = false
                }
                wait(0.2)
                check("swipe_comp_untouched_\(name)", currentMarked() == "teh" && swipeSelected() == "the" && text.text == "teh")
            }
            // Restore chip + swipe: corrected word stays, restore dismissed, swipe bar wins.
            clear(); write("teh"); press("Space")
            check("swipe_restore_ready", text.text == "the " && find("Restore teh") != nil)
            let swipeRestoreHost = keyboard.testEditor as! ViewEditor
            let swipeRestoreUnmarks = swipeRestoreHost.unmarks, swipeRestoreInserts = swipeRestoreHost.inserts.count
            swipeWord("world"); waitUntil { text.text == "the world " }
            textIs("swipe_restore_dismissed_keeps_corrected", "the world ")
            check("swipe_restore_removed", find("Restore teh") == nil && swipeSelected() == "world")
            check("swipe_restore_single_span_commit", swipeRestoreHost.unmarks == swipeRestoreUnmarks && Array(swipeRestoreHost.inserts.dropFirst(swipeRestoreInserts)) == ["the ", "world "])
            for (name, setup) in [("cancel", 0), ("empty", 1)] {
                clear(); write("teh"); press("Space")
                if setup == 0 {
                    swipeWord("hello", cancel: true)
                } else {
                    keyboard.testSwipeOverride = { _, _, _ in [] }; swipeWord("hello"); keyboard.testSwipeOverride = nil
                }
                wait(0.2)
                check("swipe_restore_untouched_\(name)", text.text == "the " && find("Restore teh") != nil)
            }
            // A forced swiped word that typed autocorrect would change is inserted exactly, with no restore chip.
            clear(); keyboard.testSwipeOverride = { _, _, _ in ["teh", "the"] }
            swipeWord("hello"); waitUntil { text.text == "teh " }
            textIs("swipe_word_not_autocorrected", "teh ")
            check("swipe_word_no_restore", find("Restore teh") == nil && swipeSelected() == "teh" && Set(swipeChoices()) == Set(["teh", "the"]))
            keyboard.testSwipeOverride = nil

            // Cancellation on panel open and view disappearance discards an active glide without writing.
            clear(); write("teh")
            let panelGlide = down(CGPoint(x: rect(keyButton("h")).midX, y: rect(keyButton("h")).midY))
            for char in "ello" {
                let target = rect(keyButton(char)); panelGlide.point = CGPoint(x: target.midX, y: target.midY)
                grid.touchesMoved([panelGlide], with: nil)
            }
            check("swipe_panel_glide_active", trailVisible())
            let decodeBeforePanel = keyboard.testSwipeDecodeCount
            press("Emoji"); wait(0.2)
            check("swipe_panel_clears_trail", !trailVisible())
            up(panelGlide); wait(0.2)
            check("swipe_panel_discards_glide", currentMarked() == "teh" && keyboard.testSwipeDecodeCount == decodeBeforePanel && text.text == "teh")
            press("Letters")
            clear(); write("teh")
            let hideGlide = down(CGPoint(x: rect(keyButton("h")).midX, y: rect(keyButton("h")).midY))
            for char in "ello" {
                let target = rect(keyButton(char)); hideGlide.point = CGPoint(x: target.midX, y: target.midY)
                grid.touchesMoved([hideGlide], with: nil)
            }
            keyboard.viewWillDisappear(false); wait(0.2)
            check("swipe_hide_discards_glide", currentMarked() == "" || text.text == "teh")
            up(hideGlide)
            keyboard.viewWillAppear(false); wait(0.05)

            // Memory footprint with the swipe index loaded and a trail active (simulator host).
            keyboard.testEditor = ViewEditor(text); setAutoCorrect(false); setEnglishMode()
            clear(); let memoryIdle = memoryFootprint()
            let memoryGlide = down(CGPoint(x: rect(keyButton("h")).midX, y: rect(keyButton("h")).midY))
            for char in "ello" {
                let target = rect(keyButton(char)); memoryGlide.point = CGPoint(x: target.midX, y: target.midY)
                grid.touchesMoved([memoryGlide], with: nil)
            }
            let memoryTrail = memoryFootprint()
            check("swipe_memory_measured", memoryIdle.footprint > 0 && memoryTrail.footprint > 0)
            metrics["swipe_memory_idle_footprint_bytes"] = Double(memoryIdle.footprint)
            metrics["swipe_memory_trail_footprint_bytes"] = Double(memoryTrail.footprint)
            metrics["swipe_memory_idle_resident_bytes"] = Double(memoryIdle.resident)
            metrics["swipe_memory_trail_resident_bytes"] = Double(memoryTrail.resident)
            metrics["swipe_memory_trail_delta_bytes"] = Double(Int64(memoryTrail.footprint) - Int64(memoryIdle.footprint))
            grid.touchesCancelled([memoryGlide], with: nil); wait(0.1)
            // Light appearance trail snapshot.
            keyboard.overrideUserInterfaceStyle = .light
            let lightGlide = down(CGPoint(x: rect(keyButton("h")).midX, y: rect(keyButton("h")).midY))
            for char in "ello" {
                let target = rect(keyButton(char)); lightGlide.point = CGPoint(x: target.midX, y: target.midY)
                grid.touchesMoved([lightGlide], with: nil)
            }
            check("swipe_light_trail_visible", trailVisible())
            capture("neptype-native-keyboard-swipe-trail-light.png")
            grid.touchesCancelled([lightGlide], with: nil)
            keyboard.overrideUserInterfaceStyle = .unspecified
            // Repeated swipes must not terminate the host or grow memory without bound.
            clear(); let repeatBefore = memoryFootprint().footprint
            for _ in 0..<10 {
                swipeWord("hello"); waitUntil { text.text == "hello " }
                clear()
            }
            let repeatAfter = memoryFootprint().footprint
            check("swipe_repeated_no_termination", text.text == "" && keyboard.testSwipedWord == nil)
            check("swipe_repeated_memory_bounded", Int64(repeatAfter) - Int64(repeatBefore) < 32 * 1024 * 1024)
            metrics["swipe_memory_after_repeat_footprint_bytes"] = Double(repeatAfter)
            metrics["swipe_memory_repeat_delta_bytes"] = Double(Int64(repeatAfter) - Int64(repeatBefore))

            // Swiping in All Nepali and Nepali + EN.
            keyboard.testReloadLearned(forget: true)
            // iOS reports each edit late, so these swipes use the keyboard's real grace period.
            func swiped(_ word: String) {
                wait(0.1); keyboard.testOwnEditGrace = nil
                let before = text.text; swipeWord(word); waitUntil { text.text != before && keyboard.testSwipedWord != nil }
                wait(0.1); keyboard.testOwnEditGrace = 0
            }
            func useMode(_ name: String) { clear(); selectMode(name); clear(); wait(0.05) }
            func bar() -> [String] { swipeChoices() }
            func symbol(_ value: String) {
                press("Numbers and symbols"); if find(value) == nil { press("More symbols") }
                press(value); press("Letters")
            }
            func moveCaret(_ position: Int) { text.selectedRange = NSRange(location: position, length: 0); keyboard.textDidChange(text) }
            func tapInAll(_ word: String) {
                (descendants(view).first { $0.accessibilityIdentifier == "all-suggestions-button" } as? UIButton)?.sendActions(for: .touchUpInside)
                if let panel = keyboard.candidatePanel, let button = find("Choose " + word, in: panel) { button.sendActions(for: .touchUpInside) }
                else { check("all_suggestions_has_\(word)", false) }
            }
            for name in ["Nepali + EN", "All Nepali"] {
                useMode(name)
                var gliding = false, typed = ""
                swipeWord("mero") { gliding = trailVisible(); typed = text.text }
                waitUntil { text.text == "मेरो " }
                check("nepali_swipe_one_glide_\(name)", gliding && typed.isEmpty && text.text == "मेरो ")
                for short in ["ma", "ho", "cha", "le", "ra"] {
                    clear(); let decodes = keyboard.testSwipeDecodeCount
                    swiped(short)
                    check("nepali_swipe_short_\(short)_\(name)", keyboard.testSwipeDecodeCount == decodes + 1 && text.text.hasSuffix(" "))
                }
            }

            // Where swiping is not available a drag slides from key to key.
            func slides(_ name: String) {
                let from = CGPoint(x: rect(keyButton("w")).midX, y: rect(keyButton("w")).midY), to = CGPoint(x: rect(keyButton("t")).midX, y: from.y)
                slides(name, from, to, expected: "t")
            }
            func slides(_ name: String, _ from: CGPoint, _ to: CGPoint, expected: String) {
                let decodes = keyboard.testSwipeDecodeCount, warms = keyboard.testSwipeWarmCount, before = text.text!
                let touch = down(from)
                for step in 1...5 { touch.point.x = from.x + (to.x - from.x) * CGFloat(step) / 5; grid.touchesMoved([touch], with: nil) }
                check("\(name)_no_trail", !trailVisible())
                up(touch); keyboard.testFinishConversion(); wait(0.1)
                check("\(name)_slides", text.text.count == before.count + 1 && text.text.contains(expected))
                check("\(name)_no_decode_or_warm", keyboard.testSwipeDecodeCount == decodes && keyboard.testSwipeWarmCount == warms)
            }
            let wPoint = CGPoint(x: rect(keyButton("w")).midX, y: rect(keyButton("w")).midY), tPoint = CGPoint(x: rect(keyButton("t")).midX, y: rect(keyButton("t")).midY)
            keyboard.testLiteralField = true; keyboard.textDidChange(nil); clear(); slides("nepali_swipe_literal")
            keyboard.testLiteralField = false; keyboard.textDidChange(nil)
            // A choice saved as off before Nepali swiping existed covers these modes too.
            UserDefaults.standard.set(false, forKey: KeyboardViewController.swipeTypingKey); keyboard.textDidChange(nil); clear()
            check("nepali_swipe_saved_off_stays_off", !KeyboardViewController.savedSwipeTyping && !keyboard.testSwipeEligible)
            slides("nepali_swipe_off")
            UserDefaults.standard.set(true, forKey: KeyboardViewController.swipeTypingKey); keyboard.textDidChange(nil); clear()
            selectMode("Traditional"); clear()
            up(down(tPoint)); wait(0.1); let traditional = text.text!; clear()
            slides("nepali_swipe_traditional", wPoint, tPoint, expected: traditional)
            useMode("All Nepali")
            // The caret is inside a word taken up again.
            clear("namaste"); moveCaret(3); press("a"); wait(0.3)
            check("nepali_swipe_inside_word_ready", keyboard.testHasComposition && !keyboard.testSwipeEligible)
            slides("nepali_swipe_inside_word")

            // A word being typed is finished first.
            clear(); write("mero"); swiped("ghar"); textIs("nepali_swipe_after_typed_word", "मेरो घर ")
            clear(); symbol("("); swiped("ghar"); textIs("nepali_swipe_after_bracket", "(घर ")
            clear(); symbol("\""); swiped("ghar"); textIs("nepali_swipe_after_quote", "\"घर ")
            clear(); write("pani"); keyboard.testChangePage(by: 1); let paged = swipeSelected() ?? "?"
            swiped("ghar"); check("nepali_swipe_writes_paged_choice", paged != "पनि" && text.text == paged + " घर ")
            clear(); keyboard.testConversionDelay = 0.2
            for letter in "mero" { up(down(String(letter))) }
            check("nepali_swipe_letters_still_converting", keyboard.testConverting)
            swiped("ghar"); keyboard.testConversionDelay = 0
            textIs("nepali_swipe_keeps_quick_letters", "मेरो घर ")
            clear("राम।"); swiped("ghar"); textIs("nepali_swipe_space_after_purnabiram", "राम। घर ")
            keyboard.testAutoCapitalization = .sentences; useMode("Nepali + EN")
            check("nepali_swipe_capital_ready", find("Q") != nil)
            swiped("mero"); check("nepali_swipe_capital_resets", text.text == "मेरो " && find("q") != nil)
            keyboard.testAutoCapitalization = UITextAutocapitalizationType.none; clear()
            swiped("ma"); swiped("office"); swiped("janchu"); textIs("nepali_swipe_mixed_sentence", "म office जान्छु ")

            // Swiping a spelling from My words writes its word, which no report may carry.
            let swipeWords = MyWords(folder: Self.myWordsFolder), wordsBefore = MyWords.current
            check("nepali_swipe_saved", swipeWords.change(saving: .init(roman: "office", word: "OFFICE-2"), replacing: true) == nil)
            MyWords.current = wordsBefore; keyboard.viewWillAppear(false); keyboard.viewDidAppear(false)
            func editsAndNeverReports(_ name: String) {
                (descendants(view).first { $0.accessibilityIdentifier == "all-suggestions-button" } as? UIButton)?.sendActions(for: .touchUpInside)
                let rows = descendants(view).filter { ["my-word", "report-word"].contains($0.accessibilityIdentifier) && !$0.isHidden }
                check(name, keyboard.candidatePanel != nil && rows.map(\.accessibilityLabel) == ["Edit word"])
                (descendants(view).first { $0.accessibilityIdentifier == "all-suggestions-button" } as? UIButton)?.sendActions(for: .touchUpInside)
            }
            clear(); swiped("office"); textIs("nepali_swipe_word_from_my_words", "OFFICE-2 ")
            editsAndNeverReports("nepali_swipe_my_word_not_reported")
            clear("ghar"); moveCaret(0); swiped("office"); textIs("nepali_swipe_my_word_before_a_word", "OFFICE-2 ghar")
            editsAndNeverReports("nepali_swipe_my_word_before_a_word_not_reported")
            clear(); swiped("office"); tapInAll("अफिस"); waitUntil { text.text == "अफिस " }; textIs("nepali_swipe_my_word_replaced", "अफिस ")
            editsAndNeverReports("nepali_swipe_replaced_my_word_not_reported")
            check("nepali_swipe_unsaved", swipeWords.change(removing: "office") == nil)
            keyboard.viewWillAppear(false); keyboard.viewDidAppear(false); clear()

            // English corrections in Nepali + EN never touch the word before a swipe.
            setAutoCorrect(true); clear(); write("teh")
            check("nepali_swipe_correction_ready", currentMarked() == "teh" && swipeSelected() == "the")
            swiped("world"); textIs("nepali_swipe_keeps_uncorrected_word", "teh world ")
            check("nepali_swipe_no_restore_chip", find("Restore teh") == nil && currentMarked().isEmpty)
            clear(); write("teh"); press("Space")
            check("nepali_swipe_restore_ready", text.text == "the " && find("Restore teh") != nil)
            swiped("world"); textIs("nepali_swipe_keeps_corrected_word", "the world ")
            check("nepali_swipe_restore_gone", find("Restore teh") == nil)
            setAutoCorrect(false); useMode("All Nepali")

            // The next word follows the swiped one, and going back finds its letters.
            swiped("tato"); write("pani"); check("nepali_swipe_context_for_typing", swipeSelected() == "पानी")
            clear(); swiped("janchu"); check("nepali_swipe_writes_janchhu", text.text == "जान्छु ")
            press("Delete"); textIs("nepali_swipe_delete_takes_the_space", "जान्छु")
            keyboard.textDidChange(text); check("nepali_swipe_back_into_word", bar().contains("janchu"))

            // Late results are dropped, with the word being typed as it was.
            keyboard.testSwipeDelay = 0.2
            clear(); swipeWord("ghar"); selectMode("English"); wait(0.4); textIs("nepali_swipe_stale_after_mode", "")
            useMode("All Nepali")
            clear(); write("mero"); swipeWord("ghar"); press("m"); wait(0.4)
            check("nepali_swipe_stale_after_typed_word_changes", text.text == "merom" && currentMarked() == "merom")
            clear("राम "); swipeWord("ghar"); moveCaret(0); wait(0.4); textIs("nepali_swipe_stale_after_caret_move", "राम ")
            let nepaliEditor = keyboard.testEditor!, otherField = UITextView()
            clear(); swipeWord("ghar"); keyboard.testEditor = ViewEditor(otherField, documentIdentifier: UUID()); keyboard.textDidChange(nil); wait(0.4)
            check("nepali_swipe_stale_after_field_change", text.text.isEmpty && otherField.text.isEmpty)
            keyboard.testEditor = nepaliEditor; keyboard.textDidChange(nil)
            keyboard.testSwipeDelay = 0
            for name in ["cancel", "empty", "failure"] {
                clear(); write("mero"); let offered = bar()
                if name == "empty" { keyboard.testSwipeOverride = { _, _, _ in [] } }
                keyboard.testSwipeFails = name == "failure"
                swipeWord("ghar", cancel: name == "cancel"); wait(0.2)
                keyboard.testSwipeOverride = nil; keyboard.testSwipeFails = false
                check("nepali_swipe_\(name)_keeps_typed_word", currentMarked() == "mero" && text.text == "mero" && bar() == offered && offered.contains("मेरो"))
            }

            // Another choice takes the place of the swiped word.
            keyboard.testOwnEditGrace = nil; clear(); wait(0.1); swipeWord("pani"); waitUntil { text.text == "पनि " }
            keyboard.textDidChange(text); check("nepali_swipe_late_notice_keeps_choices", bar().contains("पानी"))
            wait(0.5); keyboard.testOwnEditGrace = 0
            clear(); swiped("pani"); check("nepali_swipe_first_page", swipeSelected() == "पनि" && bar().contains("पानी"))
            let labels = swipeButtons()
            check("nepali_swipe_labels", labels.count == 3 && labels.filter(\.selected).map(\.value) == ["पनि"] && labels.allSatisfy { $0.button.accessibilityLabel == "Choose " + $0.value })
            press("Choose पानी"); waitUntil { text.text == "पानी " }; textIs("nepali_swipe_replaces", "पानी ")
            let third = keyboard.testSwipeChoices.last { $0.text != "पनि" && $0.text != "पानी" }?.text ?? "?"
            tapInAll(third); waitUntil { text.text == third + " " }; textIs("nepali_swipe_replaces_twice", third + " ")
            clear(); swiped("janchu"); tapInAll("janchu"); waitUntil { text.text == "janchu " }; textIs("nepali_swipe_back_to_roman", "janchu ")
            clear(); swiped("tato")
            if let other = keyboard.testSwipeChoices.first(where: { $0.roman != "tato" && $0.text != $0.roman }) {
                tapInAll(other.text); waitUntil { text.text == other.text + " " }
                write("pani"); let afterSwipe = bar()
                clear(); write(other.roman); if swipeSelected() == other.text { press("Space") } else { tapInAll(other.text) }
                write("pani"); check("nepali_swipe_replacement_context", afterSwipe == bar() && afterSwipe.contains("पनि"))
                check("nepali_swipe_replaced_word_plays_no_part", swipeSelected() != "पानी")
            } else { check("nepali_swipe_replacement_available", false) }
            func stop() { press("Numbers and symbols"); press("."); press("Letters") }
            clear(); write("janchu"); press("Choose जान्छु"); stop(); let tapped = text.text!
            clear(); swiped("janchu"); stop(); textIs("nepali_swipe_full_stop", tapped); check("nepali_swipe_full_stop_is_purnabiram", tapped == "जान्छु।")
            clear(); swiped("pani"); keyboard.testEditor = ViewEditor(otherField, documentIdentifier: UUID())
            press("Choose पानी"); wait(0.2)
            check("nepali_swipe_replacement_given_up", text.text == "पनि " && otherField.text.isEmpty)
            keyboard.testEditor = nepaliEditor; keyboard.textDidChange(nil)

            // Learning: a tap is a pick with the choice's own letters, and going on is a use.
            func reports(_ work: () -> Void) -> [String] { keyboard.testLearnReports = []; work(); return keyboard.testLearnReports }
            clear(); swiped("pani")
            check("nepali_swipe_pick", reports { press("Choose पानी"); waitUntil { text.text == "पानी " } } == ["pani पानी pick"])
            clear(); swiped("pani"); press("Choose पानी"); waitUntil { text.text == "पानी " }
            clear(); swiped("pani"); textIs("nepali_swipe_learned_word_first", "पानी ")
            check("nepali_swipe_one_use", reports { swiped("ghar") } == ["pani पानी use"])
            clear(); swiped("pani")
            check("nepali_swipe_no_use_after_replacement", reports { press("Choose पनि"); waitUntil { text.text == "पनि " }; press("Space") } == ["pani पनि pick"])
            clear(); swiped("pani"); check("nepali_swipe_no_use_after_delete", reports { press("Delete"); press("Space") }.isEmpty)
            clear(); swiped("pani"); keyboard.testLiteralField = true
            check("nepali_swipe_no_report_where_nothing_is_learned", reports { press("a") }.isEmpty)
            keyboard.testLiteralField = false; keyboard.textDidChange(nil)
            keyboard.testReloadLearned(forget: true)
            size(440); clear(); swiped("janchu"); capture("neptype-native-keyboard-swipe-nepali.png"); size(380)
            setEnglishMode()

            setSwipe(true)
            keyboard.testAutoCapitalization = UITextAutocapitalizationType.none
            keyboard.testAutocorrection = nil
            keyboard.testEditor = ViewEditor(text)
            setAutoCorrect(false)
            setEnglishMode()
            wait(0.1)

        }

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

        // My words with a full list (500 entries) must stay within the same budget.
        do {
            let full = MyWords(folder: Self.myWordsFolder)
            let letters = Array("abcdefghijklmnopqrstuvwxyz").map(String.init)
            for index in 0..<500 { _ = full.change(saving: .init(roman: "zz" + letters[index / 26] + letters[index % 26], word: "शब्द")) }
            check("full_list_saved", MyWords.current.count == 500 && full.change(saving: .init(roman: "ram", word: "राम")) == .full)
            keyboard.viewWillAppear(false); keyboard.viewDidAppear(false)
            var withList: [Double] = []
            for word in ["namaste", "ma", "office", "janchu", "bholi", "zzaa", "zzaama"] {
                clear()
                for character in word {
                    let start = CACurrentMediaTime(); find(String(character))?.sendActions(for: .touchUpInside)
                    withList.append((CACurrentMediaTime() - start) * 1000); keyboard.testFinishConversion()
                }
            }
            withList.sort()
            metrics.merge(["my_words_key_ms_median": withList[withList.count / 2], "my_words_key_ms_p95": withList[withList.count * 95 / 100]]) { $1 }
            check("full_list_key_within_budget", metrics["my_words_key_ms_median"]! < keyBudget && metrics["my_words_key_ms_p95"]! < keyBudget)
            try? FileManager.default.removeItem(at: Self.myWordsFolder)
            keyboard.viewWillAppear(false); keyboard.viewDidAppear(false); clear()
            check("removed_list_is_empty", MyWords.current.isEmpty)
        }

        // English and Nepali + EN with Auto-correct English off and on: median/p95/max,
        // existing key budget, and at most 1.0 ms more on the on median.
        struct KeyTiming {
            let median: Double
            let p95: Double
            let max: Double
            let values: [Double]
        }
        func timing(_ samples: [Double]) -> KeyTiming {
            let sorted = samples.sorted()
            return KeyTiming(median: sorted[sorted.count / 2], p95: sorted[sorted.count * 95 / 100], max: sorted.last ?? 0, values: sorted)
        }
        func setting(_ on: Bool) {
            if on { UserDefaults.standard.set(true, forKey: KeyboardViewController.autoCorrectEnglishKey) }
            else { UserDefaults.standard.removeObject(forKey: KeyboardViewController.autoCorrectEnglishKey) }
        }
        func modeForTiming(_ name: String) {
            if find("Letters") != nil { press("Letters") }
            clear()
            for _ in 0..<4 where mode()?.accessibilityValue != name { press("Typing mode") }
            clear()
        }
        func measureKeys(_ words: [String]) -> [Double] {
            keyboard.testAutocorrection = .default
            if find("Letters") != nil { press("Letters") }
            clear()
            // Warm the engine/bar paths without recording samples.
            for label in "warm".map(String.init) { let touch = down(label); up(touch); view.layoutIfNeeded(); CATransaction.flush(); keyboard.testFinishConversion() }
            clear()
            var samples: [Double] = []
            for word in words {
                for label in word.map(String.init) + ["Space"] {
                    let touch = down(label)
                    let start = DispatchTime.now().uptimeNanoseconds
                    up(touch); view.layoutIfNeeded(); CATransaction.flush()
                    samples.append(Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6)
                    keyboard.testFinishConversion()
                }
            }
            return samples
        }
        func record(_ name: String, _ samples: [Double]) -> KeyTiming {
            let result = timing(samples)
            metrics.merge(["\(name)_ms_median": result.median, "\(name)_ms_p95": result.p95, "\(name)_ms_max": result.max]) { $1 }
            return result
        }
        /// Off and on in turns: a busy machine can slow one whole round by more than the 1 ms allowed between them.
        func measureInTurns(_ words: [String]) -> (off: [Double], on: [Double]) {
            var off: [Double] = [], on: [Double] = []
            for round in 0..<6 {
                for turn in round % 2 == 0 ? [false, true] : [true, false] {
                    setting(turn)
                    if turn { on += measureKeys(words) } else { off += measureKeys(words) }
                }
            }
            setting(true)
            return (off, on)
        }
        func withinBudget(_ samples: [Double], extraDelay: Double = 0) -> Bool {
            let result = timing(samples)
            return result.median + extraDelay < keyBudget && result.p95 + extraDelay < keyBudget
        }
        let englishWords = ["see", "you", "tomorrow", "teh", "dont", "definately", "becuase", "thanks", "whatsapp", "everyone", "hello", "world", "keyboard", "typing", "morning", "message", "because", "definitely", "people", "should", "today"]
        let nepaliEnWords = ["ma", "ghar", "kathmandu", "namaste", "teh", "office", "sita", "janchu"]
        modeForTiming("English")
        let english = measureInTurns(englishWords)
        let englishOff = record("english_off", english.off), englishOn = record("english_on", english.on)
        metrics.merge(["english_key_ms_median": englishOn.median, "english_key_ms_p95": englishOn.p95, "english_key_ms_max": englishOn.max]) { $1 }
        check("english_off_median_within_budget", englishOff.median < keyBudget)
        check("english_off_p95_within_budget", englishOff.p95 < keyBudget)
        check("english_on_median_within_budget", englishOn.median < keyBudget)
        check("english_on_p95_within_budget", englishOn.p95 < keyBudget)
        check("english_on_median_within_1ms_of_off", englishOn.median - englishOff.median <= 1.0)
        check("english_median_key_within_budget", englishOn.median < keyBudget)
        modeForTiming("Nepali + EN")
        let nepaliEn = measureInTurns(nepaliEnWords)
        let nepaliEnOff = record("nepali_en_off", nepaliEn.off), nepaliEnOn = record("nepali_en_on", nepaliEn.on)
        check("nepali_en_off_median_within_budget", nepaliEnOff.median < keyBudget)
        check("nepali_en_off_p95_within_budget", nepaliEnOff.p95 < keyBudget)
        check("nepali_en_on_median_within_budget", nepaliEnOn.median < keyBudget)
        check("nepali_en_on_p95_within_budget", nepaliEnOn.p95 < keyBudget)
        check("nepali_en_on_median_within_1ms_of_off", nepaliEnOn.median - nepaliEnOff.median <= 1.0)
        // A simulated delay on the on path must fail the same budget gate.
        let simulatedDelay = keyBudget
        metrics["simulated_delay_ms"] = simulatedDelay
        metrics["simulated_delay_english_on_ms_median"] = englishOn.median + simulatedDelay
        check("simulated_delay_english_on_fails_budget", !withinBudget(englishOn.values, extraDelay: simulatedDelay))
        check("simulated_delay_nepali_en_on_fails_budget", !withinBudget(nepaliEnOn.values, extraDelay: simulatedDelay))
        print(String(format: "metrics english off=%.2f/%.2f on=%.2f/%.2f nepali_en off=%.2f/%.2f on=%.2f/%.2f budget=%.2f",
                     englishOff.median, englishOff.p95, englishOn.median, englishOn.p95,
                     nepaliEnOff.median, nepaliEnOff.p95, nepaliEnOn.median, nepaliEnOn.p95, keyBudget))
        keyboard.testAutocorrection = nil
        setting(false)
        if find("Letters") != nil { press("Letters") }
        clear()
        UndoChecks(keyboard: keyboard, text: text, find: { find($0) }, press: press, glide: glide, check: check).run()
        ShortcutChecks(keyboard: keyboard, text: text, find: { find($0) }, press: press, size: size, capture: capture, check: check).run()
        OneHandedChecks(keyboard: keyboard, text: text, grid: grid, find: { find($0) }, press: press, size: size, glide: glide,
                        down: { down($0) }, capture: capture, check: check).run()
        let path = ProcessInfo.processInfo.environment["NEPTYPE_TEST_RESULT"] ?? NSTemporaryDirectory() + "neptype-simulator-host.json"
        let passed = results.values.allSatisfy { $0 }
        let payload: [String: Any] = ["checks": results, "count": results.count, "metrics": metrics, "passed": passed, "note": "UITextView-backed injected editor; not a system keyboard extension host"]
        do { let data = try JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted, .sortedKeys]); try data.write(to: URL(fileURLWithPath: path));
            // The full results are in the file; a long printout stalls `simctl launch --console`.
            print("\(results.count) checks, failed: \(results.filter { !$0.value }.keys.sorted())") } catch { print("RESULT ERROR: \(error)") }
        exit(passed ? 0 : 1)
    }
}
