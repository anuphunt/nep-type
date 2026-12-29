import UIKit

func views(_ view: UIView) -> [UIView] { [view] + view.subviews.flatMap(views) }
func shown(_ view: UIView) -> [UIView] { view.isHidden ? [] : [view] + view.subviews.flatMap(shown) }

/// The keyboard's row, panel and settings, and the app's screens, drawn for real.
@MainActor final class ScreenChecks {
    let window: UIWindow, check: (String, Bool) -> Void
    private var globe = false
    private let hello = "नमस्ते", isPad = UIDevice.current.userInterfaceIdiom == .pad
    private var isSmall: Bool { window.bounds.width == 375 && window.bounds.height == 667 }
    init(_ window: UIWindow, _ check: @escaping (String, Bool) -> Void) { self.window = window; self.check = check }

    private func pass(_ seconds: Double = 0.05) { RunLoop.main.run(until: Date() + seconds) }
    private func find(_ id: String, in root: UIView? = nil) -> UIView? { shown(root ?? window).last { $0.accessibilityIdentifier == id } }
    private func tap(_ id: String, in root: UIView? = nil) { (find(id, in: root) as? UIControl)?.sendActions(for: .touchUpInside) }
    private func words(_ root: UIView? = nil) -> String { shown(root ?? window).compactMap { ($0 as? UILabel)?.text }.joined(separator: "\n") }
    private func shot(_ name: String, _ view: UIView? = nil) {
        let view = view ?? window
        view.layoutIfNeeded()
        let image = UIGraphicsImageRenderer(size: view.bounds.size).image { context in
            // iOS draws what is behind a keyboard.
            (window.traitCollection.userInterfaceStyle == .dark ? UIColor(white: 0.17, alpha: 1) : UIColor(white: 0.83, alpha: 1)).setFill()
            context.fill(view.bounds)
            view.drawHierarchy(in: view.bounds, afterScreenUpdates: true)
        }
        try? image.pngData()?.write(to: URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("voice-\(name).png"))
    }

    func run() {
        let getter = class_getInstanceMethod(UIInputViewController.self, #selector(getter: UIInputViewController.needsInputModeSwitchKey))!
        let block: @convention(block) (AnyObject) -> Bool = { [unowned self] _ in MainActor.assumeIsolated { self.globe } }
        method_setImplementation(getter, imp_implementationWithBlock(block))
        rows(); keyboard(); fields()
        practice(); guide(); overTheGuide(); voiceScreen(); card(); large()
    }

    // MARK: The keyboard

    private let settings = [KeyboardViewController.nepaliLayoutKey, KeyboardViewController.nepaliModeKey, KeyboardViewController.englishKey,
                            KeyboardViewController.nepaliDigitsKey, KeyboardViewController.purnabiramSpaceKey, "voiceEnglishWords", "voiceNumbersAsDigits"]
    private func make(_ r: Rig, home: Bool, width: CGFloat) -> (KeyboardViewController, UIView) {
        let host = UIViewController(), keyboard = KeyboardViewController()
        host.view.backgroundColor = UIColor(white: 0.13, alpha: 1)
        keyboard.testVoice = r.keyboard; keyboard.testEditor = r.editor; keyboard.testVoiceAllowed = true; keyboard.testVoiceTraits = "t"
        keyboard.testHomeButton = home; keyboard.testFullAccess = true; keyboard.testLiteralField = false; keyboard.testOwnEditGrace = 0
        keyboard.testOpenApp = { [weak r] url, done in r?.host.opened.append(url); done(true) }
        window.rootViewController = host
        host.addChild(keyboard)
        keyboard.view.frame = CGRect(x: 0, y: 100, width: width, height: 253)
        host.view.addSubview(keyboard.view)
        keyboard.didMove(toParent: host)
        keyboard.view.layoutIfNeeded()
        pass()
        return (keyboard, keyboard.view)
    }
    private func bottom(_ view: UIView) -> [(String, CGRect)] {
        let keys = shown(view).compactMap { $0 as? UIButton }
        guard let space = keys.first(where: { $0.accessibilityLabel == "Space" }) else { return [] }
        let y = space.convert(space.bounds, to: view).midY
        return keys.map { ($0.accessibilityLabel ?? "", $0.convert($0.bounds, to: view)) }.filter { abs($0.1.midY - y) < 1 }.sorted { $0.1.minX < $1.1.minX }
    }

    private func rows() {
        for layout in ["roman", "traditional"] {
            UserDefaults.standard.set(layout, forKey: KeyboardViewController.nepaliLayoutKey)
            for (width, home) in [(320, true), (375, true), (320, false), (393, false), (430, false), (820, false), (667, true), (956, false)] as [(CGFloat, Bool)] {
                for globe in [false, true] {
                    self.globe = globe
                    let r = Rig(), (keyboard, view) = make(r, home: home, width: width), name = "row_\(layout)_\(Int(width))_\(home ? "home" : "tall")_\(globe ? "globe" : "none")"
                    let row = bottom(view), letter = (width - 13 - 54) / 10
                    let labels = row.map(\.0)
                    check(name + "_key", labels.contains("Voice typing, Beta") && keyboard.hasDictationKey)
                    check(name + "_space", row.first { $0.0 == "Space" }!.1.width >= 63.9)
                    check(name + "_widths", row.allSatisfy { $0.1.width >= letter - 0.1 } && row.first!.1.minX >= 0 && row.last!.1.maxX <= width)
                    check(name + "_no_overlap", zip(row, row.dropFirst()).allSatisfy { $0.1.maxX <= $1.1.minX + 0.1 })
                    let voice = labels.firstIndex(of: "Voice typing, Beta") ?? 0, emoji = labels.firstIndex(of: "Emoji") ?? 0
                    if home {
                        check(name + "_place", voice == 2 && emoji == (globe ? 3 : 1))
                        if width == 375, globe { let frame = row[voice].1; check(name + "_like_apple", abs(frame.minX - 98.5) <= 1 && abs(frame.maxX - 129.5) <= 1) }
                    } else { check(name + "_place", emoji == voice - 1 && labels[voice + 1] == "Space") }
                    let end = row.last!.1
                    keyboard.testVoiceAllowed = false; keyboard.testReset(); view.layoutIfNeeded()
                    let without = bottom(view)
                    check(name + "_without", !without.contains { $0.0 == "Voice typing, Beta" } && !keyboard.hasDictationKey && abs(without.last!.1.minX - end.minX) < 0.1 && abs(without.last!.1.width - end.width) < 0.1)
                }
            }
        }
        settings.forEach(UserDefaults.standard.removeObject)
        globe = false
    }

    private func keyboard() {
        let home = !isPad && window.bounds.height / window.bounds.width < 1.9, width = min(window.bounds.width, 440)
        globe = home
        func at(_ r: Rig) -> (KeyboardViewController, UIView) { make(r, home: home, width: width) }
        var r = Rig(), (keyboard, view) = at(r)
        shot("keyboard-key", view)
        window.overrideUserInterfaceStyle = .light; pass(0.1); shot("keyboard-key-light", view); window.overrideUserInterfaceStyle = .dark; pass(0.1)
        tap("voice-key", in: view); r.settle()
        check("panel_opening", r.host.opened.count == 1 && words(view).contains(VoiceKeyboard.Text.swipeBack)); shot("panel-swipe-back", view)
        tap("voice-cancel", in: view); pass(); check("panel_cancel", keyboard.voicePanel == nil && find("voice-key", in: view) != nil)

        r = Rig(); (keyboard, view) = at(r); r.startSession(); tap("voice-key", in: view); r.wait(0.5)
        r.library.setPartial(.init(committed: "आज बिहान म ", pending: "बजार")); r.capture.hear(1, seconds: 1); r.wait(0.5); view.layoutIfNeeded()
        check("panel_listening", words(view).contains("आज बिहान म बजार") && find("voice-level", in: view) != nil); shot("panel-listening", view)
        window.overrideUserInterfaceStyle = .light; pass(0.1); shot("panel-listening-light", view); window.overrideUserInterfaceStyle = .dark; pass(0.1)
        let done = find("voice-done", in: view)!, cancel = find("voice-cancel", in: view)!, microphone = find("voice-microphone", in: view)!
        check("panel_buttons_in_the_row", [done, cancel, microphone].allSatisfy { $0.bounds.width >= 28 && $0.bounds.height >= 34 } && cancel.frame.maxX < microphone.frame.minX && microphone.frame.maxX < done.frame.minX)
        check("panel_globe", shown(keyboard.voicePanel!).contains { $0.accessibilityLabel == "Next keyboard" || ($0 as? UIButton)?.accessibilityLabel?.lowercased().contains("keyboard") == true } == globe)
        check("panel_covers_the_keys", view.hitTest(CGPoint(x: width / 2, y: 90), with: nil).map { $0.isDescendant(of: keyboard.voicePanel!) } == true)
        r.schedule.runsBackground = false; r.library.script(text: hello); r.capture.hear(2); r.wait(0.4)
        check("panel_writing", words(view).contains("Writing…")); shot("panel-writing", view)
        r.schedule.runsBackground = true; r.wait(1); tap("voice-done", in: view); r.wait(1); view.layoutIfNeeded()
        check("bar_undo", r.editor.text == "नमस्ते " && find("voice-undo", in: view) != nil && find("voice-key", in: view)?.accessibilityValue == "On"); shot("bar-undo", view)
        tap("voice-undo", in: view); r.wait(2); check("bar_undo_tap", r.editor.text.isEmpty && find("voice-undo", in: view) == nil)
        tap("voice-key", in: view); r.wait(0.5); r.say("म अफिस जान्छु"); tap("voice-microphone", in: view); r.wait(1)
        check("bar_as_heard", find("voice-as-heard", in: view) != nil); shot("bar-as-heard", view)
        // A key press ends the offer.
        (shown(view).compactMap { $0 as? UIButton }.first { $0.accessibilityLabel == "Space" })?.sendActions(for: .touchUpInside); pass(0.1)
        check("key_ends_undo", find("voice-undo", in: view) == nil)
        tap("voice-key", in: view); r.wait(0.5); r.capture.hear(0, seconds: 8.2); r.wait(0.5); check("panel_nothing_heard", words(view).contains(VoiceKeyboard.Text.nothingHeard)); shot("panel-nothing-heard", view)
        r.wait(5); r.library.script(text: hello); tap("voice-key", in: view); r.wait(0.5); r.capture.hear(1); r.keyboard.disappeared(); r.wait(1); r.keyboard.appeared(); r.wait(0.5); view.layoutIfNeeded()
        check("bar_held", find("voice-insert", in: view) != nil && !words(view).contains(hello)); shot("bar-held", view)
        tap("voice-insert", in: view); r.settle(); check("bar_held_tap", r.editor.text.hasSuffix("नमस्ते "))

        r = Rig(); (keyboard, view) = at(r); keyboard.testFullAccess = false; keyboard.testOpenSettings = { $0(false) }
        tap("voice-key", in: view); r.settle(); view.layoutIfNeeded(); check("panel_full_access", words(view).contains(VoiceKeyboard.Text.needsAccess) && r.host.opened.isEmpty); shot("panel-full-access", view)
        tap("voice-open-settings", in: view); pass(); check("panel_full_access_steps", words(view).contains(VoiceKeyboard.Text.accessSteps)); shot("panel-full-access-steps", view)
        tap("voice-not-now", in: view); pass(); check("panel_not_now", keyboard.voicePanel == nil)

        // A page opened between the tap and the app's answer
        func press(_ label: String) { shown(view).compactMap { $0 as? UIButton }.first { $0.accessibilityLabel == label }?.sendActions(for: .touchUpInside); keyboard.testFinishConversion() }
        for page in ["emoji", "settings", "report"] {
            r = Rig(); (keyboard, view) = at(r); r.startSession()
            keyboard.testAutoCapitalization = UITextAutocapitalizationType.none; keyboard.testReset()
            if page == "report" { "jharna".forEach { press(String($0)) } }
            tap("voice-key", in: view)
            switch page {
            case "emoji": press("Emoji")
            case "settings": (shown(view).compactMap { $0 as? UIButton }.first { $0.accessibilityLabel?.lowercased().contains("settings") == true })?.sendActions(for: .touchUpInside)
            default: (shown(view).compactMap { $0 as? UIButton }.first { $0.accessibilityLabel?.hasPrefix("Show all") == true })?.sendActions(for: .touchUpInside); tap("report-word", in: view)
            }
            check("page_open_\(page)", find("voice-key", in: view) == nil && keyboard.voicePanel == nil)
            r.wait(0.5); check("one_panel_over_\(page)", views(view).filter { $0 is VoicePanel }.count == 1 && r.isListening)
            tap("voice-done", in: view); r.wait(1); check("no_panel_after_\(page)", !views(view).contains { $0 is VoicePanel } && find("voice-key", in: view) != nil)
        }

        // Settings
        func flags(_ mode: String?, _ values: [String: Any]) -> UInt32 {
            settings.forEach(UserDefaults.standard.removeObject)
            if let mode { UserDefaults.standard.set(mode, forKey: KeyboardViewController.nepaliModeKey) }
            for (key, value) in values { UserDefaults.standard.set(value, forKey: key) }
            let r = Rig(), (keyboard, _) = at(r)
            return keyboard.voiceFlags
        }
        let all = TypingLanguage.allNepali.rawValue, digits = KeyboardViewController.nepaliDigitsKey
        check("flags_default", flags(nil, [:]) == 3)
        check("flags_one_off", flags(nil, ["voiceNumbersAsDigits": false]) == 1 && flags(nil, ["voiceEnglishWords": false]) == 2 && flags(nil, ["voiceNumbersAsDigits": false, "voiceEnglishWords": false]) == 0)
        check("flags_nepali_digits", flags(all, [digits: true]) == 7 && flags(all, [digits: false]) == 3 && flags(nil, [digits: true]) == 3)
        check("flags_traditional", flags(all, [digits: false, KeyboardViewController.nepaliLayoutKey: "traditional"]) == 7)
        check("flags_full_stop", flags(nil, [KeyboardViewController.purnabiramSpaceKey: true]) == 11)
        settings.forEach(UserDefaults.standard.removeObject)
        InputSession.purnabiramSpace = false
        r = Rig(); (keyboard, view) = at(r); r.startSession(); r.keyboard.hostReturned(); r.keyboard.disappeared(); r.keyboard.appeared(); r.settle()
        (shown(view).compactMap { $0 as? UIButton }.first { $0.accessibilityLabel?.lowercased().contains("settings") == true })?.sendActions(for: .touchUpInside); pass(0.1); view.layoutIfNeeded()
        check("settings_group", words(view).contains("Voice typing (Beta)") && find("keyboard-voice-note", in: view) != nil && find("keyboard-voice-end", in: view) != nil)
        if let note = find("keyboard-voice-note", in: view) {
            let scroll = sequence(first: note, next: \.superview).first { $0 is UIScrollView } as? UIScrollView
            scroll.map { $0.contentOffset.y = max(0, $0.contentSize.height - $0.bounds.height) }; pass(0.1); shot("keyboard-settings", view)
        }
        if let toggle = find("keyboard-voice-digits", in: view) as? UISwitch ?? find("keyboard-voice-digits", in: view).flatMap({ views($0).first { $0 is UISwitch } as? UISwitch }) {
            toggle.isOn = false; toggle.sendActions(for: .valueChanged); check("settings_switch", UserDefaults.standard.object(forKey: "voiceNumbersAsDigits") as? Bool == false)
        } else { check("settings_switch", false) }
        tap("keyboard-voice-end", in: view); r.wait(1); check("settings_end", r.session.state == .off)
        settings.forEach(UserDefaults.standard.removeObject)
        r = Rig(); r.shared.isOn = false; r.restartKeyboard(); (keyboard, view) = at(r)
        check("switched_off_no_key", find("voice-key", in: view) == nil && !keyboard.hasDictationKey)
        (shown(view).compactMap { $0 as? UIButton }.first { $0.accessibilityLabel?.lowercased().contains("settings") == true })?.sendActions(for: .touchUpInside); pass(0.1)
        check("switched_off_no_group", !words(view).contains("Voice typing"))
        UserDefaults.standard.set(true, forKey: KeyboardViewController.englishKey); r = Rig(); (keyboard, view) = at(r)
        check("english_no_key", find("voice-key", in: view) == nil && !keyboard.hasDictationKey)
        settings.forEach(UserDefaults.standard.removeObject)
        globe = false
    }

    private func fields() {
        typealias K = KeyboardViewController
        func allowed(_ content: UITextContentType?, _ keyboard: UIKeyboardType? = .default, secure: Bool = false) -> Bool { K.voiceAllowed(secure: secure, content: content, keyboard: keyboard) }
        check("field_ordinary", allowed(nil) && allowed(.name) && allowed(nil, .twitter))
        check("field_secure", !allowed(nil, secure: true) && !allowed(.password) && !allowed(.oneTimeCode))
        check("field_unknown", !allowed(nil, .some(.numbersAndPunctuation)) && !K.voiceAllowed(secure: false, content: nil, keyboard: nil))
        check("field_kinds", [UITextContentType.emailAddress, .URL, .username, .telephoneNumber, .postalCode, .creditCardNumber, .creditCardSecurityCode, .creditCardExpiration].allSatisfy { !allowed($0) })
        check("field_keyboards", [UIKeyboardType.emailAddress, .URL, .numberPad, .phonePad, .decimalPad].allSatisfy { !allowed(nil, $0) })
        check("field_practice", !allowed(UITextContentType(rawValue: "app.neptype.typing-practice")))

        // UIKit's own text views: the refused move leaves the caret and the text alone.
        let host = UIViewController(), long = UITextView(frame: CGRect(x: 0, y: 60, width: 300, height: 100)), short = UITextField(frame: CGRect(x: 0, y: 200, width: 300, height: 40))
        window.rootViewController = host
        for view in [long, short] as [UIView & UITextInput] {
            host.view.addSubview(view); (view as UIView).becomeFirstResponder()
            view.insertText("म घर office मा")
            view.selectedTextRange = view.position(from: view.beginningOfDocument, offset: 3).flatMap { view.textRange(from: $0, to: $0) }
            let before = view.selectedTextRange
            if let caret = view.selectedTextRange?.end, view.position(from: caret, offset: 1_000_000) != nil { check("refused_move_\(type(of: view))", view is UITextField || view is UITextView) }
            check("refused_move_keeps_caret_\(type(of: view))", view.selectedTextRange == before)
        }
        window.endEditing(true)
    }

    // MARK: The app

    private func present(_ controller: UIViewController) {
        let root = UIViewController(); root.view.backgroundColor = Graphite.background
        window.rootViewController = root
        root.present(controller, animated: false); pass(0.15); controller.view.layoutIfNeeded()
    }
    /// Nothing is cut off at the sides and every button is a finger wide.
    private func fits(_ name: String, _ root: UIView, scrolls: Bool = false) {
        root.layoutIfNeeded()
        guard let scroll = shown(root).first(where: { ["voice-scroll", "keyboard-setup-scroll"].contains($0.accessibilityIdentifier) }) as? UIScrollView else { check(name + "_page", false); return }
        check(name + "_width", scroll.contentSize.width <= scroll.bounds.width + 1)
        if !scrolls { check(name + "_no_scrolling", scroll.contentSize.height <= scroll.bounds.height + 0.5); if scroll.contentSize.height > scroll.bounds.height { print("INFO", name, scroll.contentSize.height, scroll.bounds.height) } }
        let buttons = shown(root).compactMap { $0 as? UIButton }.filter { $0.accessibilityIdentifier?.hasPrefix("voice") == true }
        check(name + "_buttons", !buttons.isEmpty && buttons.allSatisfy { $0.bounds.height >= 40 && $0.bounds.width >= 40 && $0.accessibilityLabel ?? $0.configuration?.title ?? $0.title(for: .normal) != nil })
        check(name + "_badge_whole", shown(root).compactMap { $0 as? UILabel }.filter { $0.text == "Beta" }.allSatisfy { $0.bounds.width >= $0.intrinsicContentSize.width - 0.5 })
        check(name + "_labels", shown(root).compactMap { $0 as? UILabel }.allSatisfy { label in
            let frame = label.convert(label.bounds, to: root)
            return frame.minX >= -1 && frame.maxX <= root.bounds.width + 1
        })
    }

    private struct Page { let rig: Rig, practice: VoicePractice, controller: VoicePracticeViewController, taps: KeyTapSettings }
    private var trips: [VoicePracticePage.Trip] = []
    private func open(access: Bool = false, _ prepare: (Rig) -> Void = { _ in }) -> Page {
        let r = Rig(); prepare(r)
        let taps = KeyTapSettings(defaults: r.appOwn); if access { taps.noteFullAccess() }
        let practice = VoicePractice(model: r.model, capture: r.capture, permission: r.permission, session: r.session)
        let controller = VoicePracticeViewController(practice: practice, keyTaps: taps) { [unowned self] in self.trips.append($0) }
        present(controller)
        return Page(rig: r, practice: practice, controller: controller, taps: taps)
    }
    private func listening(access: Bool = false) -> Page {
        let page = open(access: access); tap("voice-practice-microphone"); page.rig.settle(); page.rig.capture.hear(1); page.rig.settle(); page.controller.view.layoutIfNeeded(); return page
    }
    private func practice() {
        let texts = VoiceTexts(); var tops: Set<Int> = []
        func state(_ name: String, _ page: Page, _ parts: [String], beta: Bool = true, scrolls: Bool = false) {
            page.controller.view.layoutIfNeeded(); pass()
            let all = words(page.controller.view)
            for part in parts { check("practice_page_\(name)_\(part)", all.contains(texts[part])) }
            check("practice_page_\(name)_beta", all.contains("Beta") == beta)
            check("practice_page_\(name)_access", all.contains("Full Access") == (name == "success"))
            fits("practice_page_" + name, page.controller.view, scrolls: scrolls)
            if let title = find("voice-practice-title", in: page.controller.view) { tops.insert(Int(title.convert(title.bounds, to: window).minY)) }
            shot("practice-" + name)
        }
        var page = open(); state("start", page, ["title", "instruction", "say_this", "sentence", "start", "text_box", "privacy", "not_now"])
        page.rig.schedule.runsBackground = false; tap("voice-practice-microphone"); state("getting-ready", page, ["title", "getting_ready"])
        check("practice_page_busy_button", find("voice-practice-microphone")?.isUserInteractionEnabled == false)
        page = listening(); pass(0.2); state("listening", page, ["title", "listening", "privacy"])
        check("practice_page_stop_label", find("voice-practice-microphone")?.accessibilityLabel == texts["stop_label"])
        if let halo = find("voice-practice-halo") { check("practice_page_halo", (halo.layer.animationKeys() ?? []).isEmpty == UIAccessibility.isReduceMotionEnabled) } else { check("practice_page_halo", false) }
        page.rig.schedule.runsBackground = false; page.rig.library.script(text: "म आज अफिस जान्छु"); page.rig.capture.hear(2); page.rig.settle(); state("writing", page, ["title", "writing"])
        page.rig.schedule.runsBackground = true; page.rig.settle(); state("success", page, ["success_title", "success_text", "use_title", "try_again", "done", "open_settings"], beta: false)
        check("practice_page_result", (find("voice-practice-text").map { words($0) } ?? "").contains("office")); check("practice_page_row", find("voice-bottom-row")?.accessibilityLabel?.contains("microphone") == true)
        trips = []; tap("voice-practice-settings"); check("practice_page_trip", trips == [.access])
        page.taps.noteFullAccess(); NotificationCenter.default.post(name: UIApplication.didBecomeActiveNotification, object: nil); pass(); state("success-access-on", page, ["success_title", "use_title", "try_again", "done"], beta: false)
        check("practice_page_no_settings", find("voice-practice-settings") == nil)
        tap("voice-practice-again"); pass(); check("practice_page_again", page.practice.state == .start && find("voice-practice-text") == nil)
        page = open(); tap("voice-practice-microphone"); page.rig.settle(); page.rig.capture.hear(0, seconds: 8.2); page.rig.settle(); state("quiet", page, ["quiet_title", "quiet_tip_phone", "quiet_again"])
        page = open { $0.permission.access = .denied }; state("microphone-off", page, ["title", "mic_off_title", "mic_off_text", "open_settings", "not_now"]); trips = []; tap("voice-practice-settings"); check("practice_page_microphone_trip", trips == [.microphone])
        page = open { $0.library.setLoadCode(-1) }; tap("voice-practice-microphone"); page.rig.settle(); state("unavailable", page, ["unavailable_title", "unavailable_text", "not_now"])
        page = open { $0.capture.failure = .busy }; tap("voice-practice-microphone"); page.rig.settle(); state("in-use", page, ["mic_busy_title", "mic_busy_tip", "quiet_again"])
        page = open { $0.capture.failure = .noSound }; tap("voice-practice-microphone"); page.rig.settle(); state("no-sound", page, ["no_sound_title", "no_sound_tip"])
        page = listening(); NotificationCenter.default.post(name: UIApplication.didReceiveMemoryWarningNotification, object: nil); state("low-memory", page, ["low_memory_title", "low_memory_tip"])
        page = listening(); page.rig.library.script(text: "", status: "error", code: -4); page.rig.capture.hear(2); page.rig.settle(); state("failed", page, ["failed_title", "quiet_again"])
        check("practice_page_title_stays", tops.count == 1)
        page = listening(); tap("voice-practice-not-now"); pass(0.8); page.rig.settle(); check("practice_page_leaving", !page.rig.capture.isOn && window.rootViewController?.presentedViewController == nil && page.rig.unloadCount == 1)
    }

    private func guide() {
        func make(_ hasVoice: Bool, _ start: KeyboardSetupViewController.Stage?) -> (Rig, KeyboardSetupViewController, KeyboardSetup, KeyTapSettings) {
            let r = Rig(), setup = KeyboardSetup(defaults: r.appOwn, activeModes: { 2 }), taps = KeyTapSettings(defaults: r.appOwn)
            let guide = KeyboardSetupViewController(setup: setup, keyTaps: taps, start: start, hasVoice: hasVoice,
                                                    practice: { VoicePractice(model: r.model, capture: r.capture, permission: r.permission, session: r.session) }, openSettings: {}, onChange: {})
            present(guide)
            return (r, guide, setup, taps)
        }
        var (r, guide, _, taps) = make(true, .report)
        let marks = { (find: UIView?) in (find as? UIStackView)?.arrangedSubviews.count }
        check("guide_seven_pages", marks(find("keyboard-setup-progress")) == 7)
        tap("keyboard-setup-forward"); pass(0.4); check("guide_voice_page", guide.stage == .voice && words(guide.view).contains("Try voice typing") && r.permission.requests == 0 && r.library.loadCount == 0)
        fits("guide_voice", guide.view); shot("guide-voice")
        tap("voice-practice-microphone"); r.settle(); r.capture.hear(1); r.settle(); tap("keyboard-setup-forward"); pass(0.4); r.settle()
        check("guide_forward_while_listening", guide.stage == .privacy && !r.capture.isOn && r.library.sessions[0].cancelled)
        tap("keyboard-setup-back"); pass(0.4); check("guide_back", guide.stage == .voice)
        tap("voice-practice-microphone"); r.settle(); r.capture.hear(1); r.settle(); r.library.script(text: hello); r.capture.hear(2); r.settle()
        check("guide_next", words(guide.view).contains("Next")); tap("voice-practice-settings")
        check("guide_trip_asks_once", taps.access == .waiting); tap("voice-practice-next"); pass(0.4); check("guide_after_next", guide.stage == .privacy)
        (r, guide, _, taps) = make(false, .report)
        check("guide_six_pages", marks(find("keyboard-setup-progress")) == 6); tap("keyboard-setup-forward"); pass(0.4); check("guide_without_voice", guide.stage == .privacy)
        tap("keyboard-setup-back"); pass(0.4); check("guide_without_voice_back", guide.stage == .report)
        (r, guide, _, taps) = make(false, .voice); check("guide_voice_page_gone", guide.stage == .privacy)

        // Trips to Settings that iOS answers by ending the app
        var time = 0.0
        let trip = KeyboardSetup(defaults: Rig().appOwn, activeModes: { 2 }, now: { Date(timeIntervalSince1970: 1_800_000_000 + time) })
        check("trip_none", trip.claimVoiceTrip() == nil)
        trip.startVoiceTrip(.guideMicrophone); time += 5000; check("trip_guide_microphone", trip.claimVoiceTrip() == .guideMicrophone && trip.claimVoiceTrip() == nil)
        trip.startVoiceTrip(.guideAccess); check("trip_guide_access", trip.claimVoiceTrip() == .guideAccess)
        trip.startVoiceTrip(.settingsMicrophone); time += 599; check("trip_settings_microphone", trip.claimVoiceTrip() == .settingsMicrophone)
        trip.startVoiceTrip(.settingsMicrophone); time += 601; check("trip_too_old", trip.claimVoiceTrip() == nil)
        trip.startVoiceTrip(.settingsAccess); check("trip_settings_access", trip.claimVoiceTrip() == nil)
        trip.startVoiceTrip(.guideAccess); trip.endVoiceTrip(); check("trip_normal_return", trip.claimVoiceTrip() == nil)
    }

    /// The keyboard opened the app for the first time: the voice screen takes the place of the guide.
    private func overTheGuide() {
        let r = Rig(), welcome = WelcomeViewController(setupDefaults: r.appOwn, keyboardSetup: KeyboardSetup(defaults: r.appOwn, activeModes: { 2 }), openPrompts: false)
        window.rootViewController = welcome; pass(1)
        check("first_launch_guide", welcome.presentedViewController is KeyboardSetupViewController)
        welcome.showVoiceScreen(); pass(1)
        check("voice_screen_over_the_guide", welcome.presentedViewController is VoiceScreen && welcome.presentedViewController?.isBeingDismissed == false)
        welcome.showVoiceScreen(); pass(0.2); check("voice_screen_once", welcome.presentedViewController is VoiceScreen && welcome.presentedViewController?.presentedViewController == nil)
        tap("voice-close"); pass(1.2); check("voice_screen_closes_to_the_app", welcome.presentedViewController == nil)
        welcome.dismiss(animated: false); pass(0.1)
    }

    private func voiceScreen() {
        func make(_ prepare: (Rig) -> Void) -> (Rig, VoiceScreen) { let r = Rig(); prepare(r); let screen = VoiceScreen(session: r.session) { [unowned self] in self.trips.append($0) }; present(screen); return (r, screen) }
        func state(_ name: String, _ screen: UIViewController, _ parts: [String]) {
            pass(0.1); let all = words(screen.view); for part in parts { check("voice_screen_\(name): \(part)", all.contains(part)) }
            check("voice_screen_\(name)_beta", all.contains("Beta")); fits("voice_screen_" + name, screen.view); shot("screen-" + name)
        }
        var (r, screen) = make { $0.permission.access = .undecided; $0.session.start() }
        state("explanation", screen, ["Your voice is turned into text on this device. No sound is saved or sent.", "Continue"].filter { $0 != "Continue" }); check("voice_screen_asks_after_continue", r.permission.requests == 0)
        tap("voice-continue"); check("voice_screen_continue", r.permission.requests == 1); r.permission.answer(false); state("refused", screen, ["Allow the microphone in Settings"]); trips = []; tap("voice-settings"); check("voice_screen_settings", trips == [.microphone])
        r.permission.access = .allowed; r.session.becameActive(); r.settle(); state("listening", screen, ["NepType is listening", "Turn off the microphone when not used for"])
        check("voice_screen_one_hour", (find("voice-length") as? UISegmentedControl)?.selectedSegmentIndex == 2 && find("voice-swipe") == nil)
        if let length = find("voice-length") as? UISegmentedControl { length.selectedSegmentIndex = 0; length.sendActions(for: .valueChanged); check("voice_screen_length", r.session.minutes == 5) }
        pass(0.1); tap("voice-end"); state("off", screen, ["Voice typing"]); check("voice_screen_end", r.session.state == .off && !r.capture.isOn)
        (r, screen) = make { $0.shared.stampHandOff(); $0.session.openedByAddress(); $0.settle() }; state("from-keyboard", screen, ["NepType is listening", "Swipe right along the bottom edge to go back to your app"])
        (r, screen) = make { $0.session.accessSeen = { false }; $0.session.start() }; state("full-access", screen, ["Allow Full Access"]); trips = []; tap("voice-settings"); check("voice_screen_access_trip", trips == [.access])
        tap("voice-access-continue"); r.settle(); pass(0.1); check("voice_screen_access_continue", r.session.state == .on)
        (r, screen) = make { $0.library.setLoadCode(-1); $0.session.start(); $0.settle() }; state("failed", screen, ["Voice typing isn’t available right now"])
        (r, screen) = make { $0.schedule.runsBackground = false; $0.session.start() }; state("starting", screen, ["Getting ready…"].filter { _ in false })
        tap("voice-close"); pass(0.8); check("voice_screen_close", window.rootViewController?.presentedViewController == nil)
    }

    private func card() {
        let r = Rig(); var opened: [String] = [], changes = 0
        let host = UIViewController(), card = VoiceCard(shared: r.shared, changed: { changes += 1 }, practice: { opened.append("practice") }, start: { opened.append("start") })
        host.view.backgroundColor = Graphite.background; window.rootViewController = host
        card.frame = CGRect(x: 16, y: 80, width: min(440, window.bounds.width) - 32, height: 10); card.frame.size.height = card.systemLayoutSizeFitting(CGSize(width: card.frame.width, height: 0), withHorizontalFittingPriority: .required, verticalFittingPriority: .fittingSizeLevel).height
        host.view.addSubview(card); pass(0.1); shot("card", card)
        check("card_texts", words(card).contains("Voice typing") && words(card).contains("Beta") && words(card).contains(VoiceTexts.settingsTrigger))
        tap("voice-practice-open"); tap("voice-start-open"); check("card_rows", opened == ["practice", "start"])
        let toggle = find("voice-switch") as! UISwitch; check("card_default_on", toggle.isOn)
        toggle.isOn = false; toggle.sendActions(for: .valueChanged); check("card_off", !r.shared.isOn && changes == 1 && find("voice-practice-open") == nil && find("voice-start-open") == nil)
        let off = VoiceShared(defaults: Rig().group, onByDefault: false); check("default_off", !off.isOn); off.isOn = true; check("choice_wins", off.isOn)
        // The licences
        let notices = VoiceNoticesViewController(); present(notices)
        check("notices", VoiceNoticesViewController.files.allSatisfy { Bundle.main.url(forResource: $0, withExtension: "txt") != nil } && (notices.view as? UITextView)?.text.contains("Apache License") == true)
    }

    /// The largest text most people choose: all of it can be reached.
    private func large() {
        window.traitOverrides.preferredContentSizeCategory = .accessibilityExtraLarge
        var page = open(); pass(0.1); fits("large_practice_start", page.controller.view, scrolls: true); shot("large-practice-start")
        page = listening(); page.rig.library.script(text: hello); page.rig.capture.hear(2); page.rig.settle(); pass(0.1); fits("large_practice_success", page.controller.view, scrolls: true); shot("large-practice-success")
        if let scroll = find("voice-scroll") as? UIScrollView { check("large_practice_room", scroll.bounds.height >= 120) }
        for (name, prepare) in [("explanation", { (r: Rig) in r.permission.access = .undecided; r.session.start() }), ("listening", { r in r.shared.stampHandOff(); r.session.openedByAddress(); r.settle() })] {
            let r = Rig(); prepare(r); let screen = VoiceScreen(session: r.session) { _ in }; present(screen); fits("large_screen_" + name, screen.view, scrolls: true); shot("large-screen-" + name)
            if let scroll = find("voice-scroll") as? UIScrollView { check("large_screen_room_" + name, scroll.bounds.height >= 120) }
        }
        window.traitOverrides.remove(UITraitPreferredContentSizeCategory.self)
    }
}
