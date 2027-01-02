import UIKit

/// The keys at one side of the keyboard (#421): where they go, and that typing follows them.
@MainActor struct OneHandedChecks {
    let keyboard: KeyboardViewController, text: UITextView
    let grid: UIView
    let find: (String) -> UIButton?, press: (String) -> Void, size: (CGFloat) -> Void, glide: (String) -> Void
    let down: (CGPoint) -> FakeTouch, capture: (String) -> Void, check: (String, Bool) -> Void

    private var view: UIView { keyboard.view }
    private var defaults: UserDefaults { .standard }
    private var saved: OneHanded { .saved() }
    private var arrow: UIButton { views.first { $0.accessibilityIdentifier == "full-width-keyboard" } as! UIButton }
    private var views: [UIView] { descendants(view) }
    private var bar: UIView { views.first { $0.accessibilityIdentifier == "prediction-row" }! }
    private func descendants(_ view: UIView) -> [UIView] { [view] + view.subviews.flatMap(descendants) }
    private func rect(_ v: UIView) -> CGRect { v.convert(v.bounds, to: view) }
    private func wait(_ seconds: Double = 0.02) { RunLoop.main.run(until: Date().addingTimeInterval(seconds)) }
    private func waitUntil(_ done: () -> Bool) { let end = Date().addingTimeInterval(4); while !done(), Date() < end { wait() } }
    private func up(_ touch: FakeTouch) { grid.touchesEnded([touch], with: nil) }
    private func middle(_ label: String) -> CGPoint { let r = rect(find(label)!); return CGPoint(x: r.midX, y: r.midY) }
    private func tap(_ point: CGPoint) { up(down(point)); keyboard.testFinishConversion() }
    private func mode(_ name: String) { for _ in TypingMode.allCases where find("Typing mode")?.accessibilityValue != name { press("Typing mode") } }
    private func clear(_ value: String = "") {
        keyboard.testReset(); text.unmarkText()
        text.text = value; text.selectedRange = NSRange(location: (value as NSString).length, length: 0)
        keyboard.testReset()
    }
    private func choice(_ side: OneHanded) -> UIButton? {
        keyboard.settingsPanel.flatMap { descendants($0).first { $0.accessibilityIdentifier == "keyboard-one-handed-\(side.rawValue)" } } as? UIButton
    }
    private func choose(_ side: OneHanded) {
        clear(); press("Keyboard settings") // which do not open during a word
        choice(side)?.sendActions(for: .touchUpInside)
        if keyboard.settingsPanel != nil { press("Close settings") }
        size(view.bounds.width)
        if saved != side { check("one_handed_not_chosen_\(side.rawValue)", false) }
    }
    /// The keys that can be seen, and whether all are inside the grid.
    private func keysAre(_ left: CGFloat, _ right: CGFloat) -> Bool {
        let keys = descendants(grid).compactMap { $0 as? UIButton }.filter { !$0.isHidden && $0.bounds.width > 0 }
        return !grid.isHidden && abs(rect(grid).minX - left) < 0.5 && abs(rect(grid).maxX - right) < 0.5
            && keys.count > 20 && keys.allSatisfy { rect($0).minX >= left - 0.5 && rect($0).maxX <= right + 0.5 }
    }

    /// Any iPhone simulator can run these: the layout goes by this screen and not the simulator's own.
    private let phone = CGSize(width: 393, height: 852)

    func run() {
        let before = defaults.string(forKey: OneHanded.key), start = find("Typing mode")?.accessibilityValue
        let appear = { keyboard.viewWillAppear(false); size(view.bounds.width) }
        keyboard.testAutocorrection = .default; keyboard.testSwipeOverride = nil; keyboard.testSwipeDelay = 0
        keyboard.testScreen = phone
        defaults.removeObject(forKey: OneHanded.key); appear()
        clear(); size(393); mode("Nepali + EN")
        choosing(); pages(); typing(); arrows(); lines(); widths(); remembered(appear)
        defaults.set(before, forKey: OneHanded.key); keyboard.testScreen = nil; keyboard.testAutocorrection = nil
        size(380); appear(); clear()
        if let start { mode(start) }
    }

    private func choosing() {
        let barAtFullWidth = rect(bar), height = rect(grid).height
        check("one_handed_off_at_first", saved == .off && keysAre(0, 393) && arrow.isHidden)
        press("Keyboard settings"); size(393)
        check("one_handed_setting_shows_off", choice(.off)?.accessibilityTraits.contains(.selected) == true && choice(.left)?.accessibilityTraits.contains(.selected) == false)
        check("one_handed_setting_names", OneHanded.allCases.allSatisfy { choice($0)?.accessibilityLabel == "One-handed keyboard, \($0.name)" })
        choice(.off)?.sendActions(for: .touchUpInside)
        check("one_handed_current_choice_does_nothing", keyboard.settingsPanel != nil && saved == .off)
        choice(.left)?.sendActions(for: .touchUpInside); size(393)
        check("one_handed_left", keyboard.settingsPanel == nil && saved == .left && keysAre(0, 320) && rect(bar) == barAtFullWidth && rect(grid).height == height)
        capture("neptype-one-handed-left.png")
        choose(.right)
        check("one_handed_right", saved == .right && keysAre(73, 393) && rect(bar) == barAtFullWidth && rect(grid).height == height)
        capture("neptype-one-handed-right.png")
        choose(.off)
        check("one_handed_off_in_settings", saved == .off && keysAre(0, 393) && arrow.isHidden)
        // The ends of Apple's top key row, measured from its own keyboard at each width.
        func topRow(_ left: CGFloat, _ right: CGFloat) -> Bool { abs(rect(find("q")!).minX - left) < 0.5 && abs(rect(find("p")!).maxX - right) < 0.5 }
        for (width, height) in [(375, 667), (402, 874), (440, 956)] as [(CGFloat, CGFloat)] {
            keyboard.testScreen = CGSize(width: width, height: height)
            choose(.left); size(width); check("one_handed_left_as_apple_\(Int(width))", topRow(4, 316))
            choose(.right); size(width); check("one_handed_right_as_apple_\(Int(width))", topRow(width - 318, width - 4) && abs(rect(find("w")!).width - 26) < 0.1)
            choose(.off); size(width); check("one_handed_off_margins_\(Int(width))", topRow(6.5, width - 6.5))
        }
        keyboard.testScreen = phone; size(393)
    }

    private func pages() {
        for (side, left, right) in [(OneHanded.left, 0, 320), (.right, 73, 393)] as [(OneHanded, CGFloat, CGFloat)] {
            let name = "one_handed_\(side.rawValue)_"
            choose(side)
            for typing in TypingMode.allCases {
                mode(typing.name); size(393)
                check(name + "keys_\(typing.name)", keysAre(left, right))
            }
            mode("Traditional"); size(393); capture("neptype-one-handed-\(side.rawValue)-traditional.png")
            mode("Nepali + EN")
            UserDefaults.standard.set(true, forKey: KeyboardViewController.numberRowKey); keyboard.viewWillAppear(false)
            size(393); check(name + "number_row", find("1").map { rect($0).minX >= left } == true && find("0").map { rect($0).maxX <= right } == true && keysAre(left, right))
            UserDefaults.standard.removeObject(forKey: KeyboardViewController.numberRowKey); keyboard.viewWillAppear(false); size(393)
            press("Numbers and symbols"); size(393); check(name + "numbers", keysAre(left, right) && !arrow.isHidden)
            press("More symbols"); size(393); check(name + "symbols", keysAre(left, right)); press("Letters")
            keyboard.testLiteralField = true; keyboard.textDidChange(nil); size(393)
            check(name + "password_field", keysAre(left, right) && !arrow.isHidden)
            keyboard.testLiteralField = false; keyboard.textDidChange(nil); size(393)

            tap(middle("Emoji")); size(393)
            check(name + "emoji_full_width", keyboard.emojiPanel.map { rect($0).width == 393 } == true && arrow.isHidden && grid.isHidden)
            press("Letters"); size(393)
            check(name + "after_emoji", keyboard.emojiPanel == nil && keysAre(left, right) && !arrow.isHidden)
            press("Keyboard settings"); size(393)
            check(name + "settings_full_width", keyboard.settingsPanel.map { rect($0).width == 393 } == true && arrow.isHidden && grid.isHidden)
            check(name + "shown_in_settings", choice(side)?.accessibilityTraits.contains(.selected) == true)
            capture("neptype-one-handed-\(side.rawValue)-settings.png")
            press("Close settings"); size(393)
            check(name + "after_settings", keysAre(left, right) && !arrow.isHidden)

            clear(); for letter in "pani" { tap(middle(String(letter))) }
            (views.first { $0.accessibilityIdentifier == "all-suggestions-button" } as? UIButton)?.sendActions(for: .touchUpInside); size(393)
            let list = views.first { String(describing: type(of: $0)).contains("CandidatePanel") && !$0.isHidden }
            check(name + "all_suggestions_as_wide_as_keys", list.map { abs(rect($0).minX - left) < 0.5 && abs(rect($0).maxX - right) < 0.5 } == true)
            capture("neptype-one-handed-\(side.rawValue)-list.png")
            clear(); size(393)
        }
        choose(.off)
    }

    private func typing() {
        let previews = defaults.object(forKey: KeyboardViewController.keyPreviewKey)
        for (side, edge, past) in [(OneHanded.left, "p", CGFloat(6)), (.right, "q", -6)] {
            let name = "one_handed_\(side.rawValue)_"
            choose(side); mode("English"); clear()
            let touch = down(middle("a"))
            let popup = views.first { String(describing: type(of: $0)).contains("KeyPopup") && !$0.isHidden }
            check(name + "preview_over_key", popup.map { rect($0).minX <= middle("a").x && rect($0).maxX >= middle("a").x && rect($0).minX >= 0 && rect($0).maxX <= 393 } == true)
            up(touch); keyboard.testFinishConversion()
            check(name + "tap", text.text == "a")
            // The key with a menu that is nearest the empty space.
            let (letter, digit) = side == .left ? ("उ", "०") : ("ट", "१")
            mode("Traditional"); size(393); clear()
            let key = rect(find(letter)!), held = down(middle(letter)); wait(0.46)
            let menu = views.first { $0.accessibilityIdentifier == "direct-alternates-popup" && !$0.isHidden }.map(rect)
            check(name + "held_menu", menu.map { $0.minX >= 0 && $0.maxX <= 393 && $0.minX <= key.midX && $0.maxX >= key.midX && $0.maxY <= key.minY } == true)
            up(held); keyboard.testFinishConversion()
            check(name + "held_menu_types", text.text == digit)
            // A Roman letter at the same edge, pressed in the space beside it that still counts as the key.
            mode("Nepali + EN"); size(393); clear()
            let letterKey = rect(find(edge)!), beside = down(CGPoint(x: side == .left ? letterKey.maxX + past : letterKey.minX + past, y: letterKey.midY)); wait(0.46)
            beside.point.x += 1; grid.touchesMoved([beside], with: nil)
            let digits = views.first { $0.accessibilityIdentifier == "direct-alternates-popup" && !$0.isHidden }.map(rect)
            if side == .left {
                let image = UIGraphicsImageRenderer(size: view.bounds.size).image { _ in view.drawHierarchy(in: view.bounds, afterScreenUpdates: true) }
                try? image.pngData()?.write(to: URL(fileURLWithPath: NSTemporaryDirectory() + "neptype-letter-digits-one-handed.png"))
            }
            check(name + "letter_digits", digits.map { $0.minX >= 0 && $0.maxX <= 393 && $0.minX <= letterKey.midX && $0.maxX >= letterKey.midX } == true)
            up(beside); keyboard.testFinishConversion()
            check(name + "letter_digits_type", text.text == (edge == "p" ? "0" : "1"))
            mode("English"); size(393)
            clear(); wait(0.3) // UIKit reports the cleared text late, which would drop the swipe
            glide("world"); waitUntil { text.text == "world " }
            check(name + "swipe", text.text == "world ")
            UserDefaults.standard.set(true, forKey: KeyboardViewController.numberRowKey); keyboard.viewWillAppear(false); size(393)
            clear(); wait(0.3)
            glide("world"); waitUntil { text.text == "world " }
            check(name + "swipe_under_the_number_row", text.text == "world ")
            UserDefaults.standard.removeObject(forKey: KeyboardViewController.numberRowKey); keyboard.viewWillAppear(false); size(393)

            clear(); let row = middle(edge).y, side = past > 0 ? rect(grid).maxX : rect(grid).minX
            let point = CGPoint(x: side + past, y: row), beyond = CGPoint(x: side + past * 1.6, y: row)
            check(name + "past_edge_reaches_keys", view.hitTest(point, with: nil).map { $0.isDescendant(of: grid) } == true)
            tap(point); check(name + "past_edge_types_\(edge)", text.text == edge)
            check(name + "further_reaches_no_key", view.hitTest(beyond, with: nil).map { $0.isDescendant(of: grid) } != true)
            let corner = CGPoint(x: past > 0 ? 380 : 13, y: rect(grid).minY + 4)
            check(name + "empty_space_does_nothing", view.hitTest(corner, with: nil).map { !$0.isDescendant(of: grid) && !($0 is UIControl) } != false)
        }
        defaults.set(previews, forKey: KeyboardViewController.keyPreviewKey)
        choose(.off); check("one_handed_no_slack_when_off", view.hitTest(CGPoint(x: -4, y: middle("q").y), with: nil) == nil)
    }

    private func arrows() {
        for side in [OneHanded.left, .right] {
            let name = "one_handed_\(side.rawValue)_arrow_"
            choose(side); mode("Nepali + EN"); clear()
            let frame = rect(arrow)
            check(name + "size", !arrow.isHidden && frame.width >= 44 && frame.height >= 44 && !frame.intersects(rect(grid)) && frame.minX >= 0 && frame.maxX <= 393 && frame.minY > rect(bar).maxY)
            check(name + "name", arrow.accessibilityLabel == "Full-width keyboard")
            check(name + "direction", arrow.image(for: .normal).map { "\($0)".contains(side == .left ? "chevron.right" : "chevron.left") } == true)
            check(name + "is_hit", view.hitTest(CGPoint(x: frame.midX, y: frame.midY), with: nil) === arrow)
            for letter in "namas" { tap(middle(String(letter))) }
            touchArrow(); size(393)
            check(name + "full_width", saved == .off && keysAre(0, 393) && arrow.isHidden)
            check(name + "keeps_word", keyboard.testHasComposition)
            for letter in "te" { tap(middle(String(letter))) }
            press("Space"); check(name + "word_goes_on", text.text == "नमस्ते ")
        }
        // A word that is still being worked out when the arrow is tapped.
        choose(.right); mode("English"); clear(); wait(0.3) // UIKit reports the cleared text late, which would drop the swipe
        keyboard.testSwipeDelay = 0.25
        glide("world"); touchArrow(); size(393)
        check("one_handed_arrow_before_swipe_result", text.text == "" && saved == .off)
        waitUntil { text.text == "world " }; keyboard.testSwipeDelay = 0
        check("one_handed_arrow_keeps_swiped_word", text.text == "world " && keyboard.testSwipedWord == "world")
        check("one_handed_arrow_keeps_swipe_choices", descendants(bar).contains { !$0.isHidden && $0.accessibilityLabel?.hasPrefix("Choose ") == true && $0.accessibilityLabel != "Choose world" })

        choose(.left); clear()
        let swipe = down(middle("w"))
        for letter in ["o", "r"] { swipe.point = middle(letter); grid.touchesMoved([swipe], with: nil) }
        touchArrow(); check("one_handed_arrow_ignored_in_swipe", saved == .left && !arrow.isHidden)
        grid.touchesCancelled([swipe], with: nil); wait(0.1)
        clear("one two"); let space = down(middle("Space")); wait(0.6)
        space.point.x -= 30; grid.touchesMoved([space], with: nil)
        touchArrow(); check("one_handed_arrow_ignored_in_cursor_move", saved == .left)
        up(space); wait(0.1); touchArrow()
        check("one_handed_arrow_after_cursor_move", saved == .off && text.text == "one two")
        // The last steps of a quick slide are still to come when the arrow is tapped.
        choose(.left); clear("one two three four"); let slide = down(middle("Space")); wait(0.6)
        for _ in 0..<2 { slide.point.x -= 45; grid.touchesMoved([slide], with: nil) }
        up(slide); let lifted = text.selectedRange.location
        touchArrow(); size(393); waitUntil { text.selectedRange.location == 8 }; wait(0.1)
        check("one_handed_arrow_lets_cursor_finish", lifted > 8 && text.selectedRange == NSRange(location: 8, length: 0) && saved == .off && text.text == "one two three four")
        size(393); clear()
    }
    private func touchArrow() { arrow.sendActions(for: .touchDown); arrow.sendActions(for: .touchUpInside) }

    private func lines() {
        let value = "नमस्ते साथी\nab\n\nOk. मेरो नाम 🙂 हो। राम राम भन्नुहोस् है साथी"
        var places: [OneHanded: [Int]] = [:]
        for side in OneHanded.allCases where side == saved || { choose(side); return true }() {
            clear(value); keyboard.textDidChange(text); size(393)
            places[side] = [-1, -1, 1].map { count in
                let finger = down(middle("Space")); wait(0.6)
                finger.point.y += CGFloat(count) * 27; grid.touchesMoved([finger], with: nil); wait(0.4); up(finger); wait(0.3)
                return text.selectedRange.location
            }
        }
        check("one_handed_lines_as_full_width", places[.off] == places[.left] && places[.off] == places[.right] && Set(places[.off] ?? []).count > 1)
        if places[.off] != places[.left] || places[.off] != places[.right] { print("LINES", places) }
        choose(.off); clear()
    }

    private func widths() {
        choose(.right)
        size(800); size(800)
        check("one_handed_wide_layout_full_width", keysAre(0, 800) && arrow.isHidden && saved == .right)
        press("Keyboard settings"); size(800)
        check("one_handed_wide_setting_dimmed", choice(.right)?.accessibilityTraits.contains(.selected) == true && OneHanded.allCases.allSatisfy { choice($0)?.isEnabled == false && choice($0)?.accessibilityTraits.contains(.notEnabled) == true })
        size(393); size(393)
        check("one_handed_setting_back_when_upright", OneHanded.allCases.allSatisfy { choice($0)?.isEnabled == true && choice($0)?.accessibilityTraits.contains(.notEnabled) == false })
        press("Close settings"); size(393)
        check("one_handed_back_when_upright", keysAre(73, 393) && !arrow.isHidden)

        keyboard.testScreen = CGSize(width: 320, height: 568)
        for width in [CGFloat(320), 568] {
            size(width); size(width)
            check("one_handed_narrow_screen_full_width_\(Int(width))", keysAre(0, width) && arrow.isHidden && saved == .right)
            press("Keyboard settings"); size(width)
            check("one_handed_narrow_screen_no_setting_\(Int(width))", keyboard.settingsPanel != nil && choice(.off) == nil)
            press("Close settings")
        }
        keyboard.testScreen = CGSize(width: 375, height: 667); size(375); size(375)
        check("one_handed_smallest_screen", keysAre(55, 375) && rect(arrow).width >= 44 && !rect(arrow).intersects(rect(grid)))
        capture("neptype-one-handed-right-375.png")
        keyboard.testScreen = CGSize(width: 440, height: 956); size(440); size(440)
        check("one_handed_largest_screen", keysAre(120, 440) && !arrow.isHidden); capture("neptype-one-handed-right-440.png")
        keyboard.testScreen = phone; size(393); size(393)
        let pad = SettingsPanel(barHeight: 44, mode: .nepali, haptics: .off, keyPreview: true)
        check("one_handed_no_setting_when_not_offered", !descendants(pad).contains { $0.accessibilityIdentifier?.hasPrefix("keyboard-one-handed") == true })
    }

    private func remembered(_ appear: () -> Void) {
        choose(.left)
        let second = KeyboardViewController(); second.testEditor = keyboard.testEditor; second.testLiteralField = false; second.testScreen = phone
        second.view.frame = CGRect(x: 0, y: 0, width: 393, height: second.testPreferredHeight); second.view.layoutIfNeeded(); second.view.setNeedsLayout(); second.view.layoutIfNeeded()
        let keys = descendants(second.view).first { type(of: $0) == type(of: grid) }!
        check("one_handed_second_keyboard", keys.frame.minX == 0 && keys.frame.width == 320)
        defaults.set("right", forKey: OneHanded.key); appear()
        check("one_handed_reads_choice_when_shown", keysAre(73, 393))
        defaults.set("middle", forKey: OneHanded.key); appear()
        check("one_handed_unknown_is_off", keysAre(0, 393) && arrow.isHidden)
        defaults.removeObject(forKey: OneHanded.key); appear()
    }
}
