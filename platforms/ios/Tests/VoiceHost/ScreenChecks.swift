import UIKit

func views(_ view: UIView) -> [UIView] { [view] + view.subviews.flatMap(views) }
func shown(_ view: UIView) -> [UIView] { view.isHidden ? [] : [view] + view.subviews.flatMap(shown) }

/// UIKit's own text boxes, with the NepType keyboard as theirs: it writes through iOS's real proxy.
private final class LongBox: UITextView {
    var keyboard: UIInputViewController?
    override var inputViewController: UIInputViewController? { keyboard }
}
private final class ShortBox: UITextField {
    var keyboard: UIInputViewController?
    override var inputViewController: UIInputViewController? { keyboard }
}

private final class HeldTouch: UITouch {
    var point: CGPoint
    private let root: UIView
    init(_ point: CGPoint, in root: UIView) { self.point = point; self.root = root; super.init() }
    override func location(in view: UIView?) -> CGPoint { root.convert(point, to: view) }
    override var timestamp: TimeInterval { ProcessInfo.processInfo.systemUptime }
}

/// The keyboard's row, panel and settings, and the app's screens, drawn for real.
@MainActor final class ScreenChecks {
    let window: UIWindow, check: (String, Bool) -> Void
    private var globe = false, globeTaps = 0
    private let hello = "नमस्ते", isPad = UIDevice.current.userInterfaceIdiom == .pad
    /// The bar ends 6.5 points from the edge, which a 3x screen draws half a pixel further right.
    private let halfPixel = 0.5 / UIScreen.main.scale + 0.01
    private var isSmall: Bool { window.bounds.width == 375 && window.bounds.height == 667 }
    init(_ window: UIWindow, _ check: @escaping (String, Bool) -> Void) { self.window = window; self.check = check }

    private func pass(_ seconds: Double = 0.05) { RunLoop.main.run(until: Date() + seconds) }
    private func find(_ id: String, in root: UIView? = nil) -> UIView? { shown(root ?? window).last { $0.accessibilityIdentifier == id } }
    private func tap(_ id: String, in root: UIView? = nil) { (find(id, in: root) as? UIControl)?.sendActions(for: .touchUpInside) }
    private func words(_ root: UIView? = nil) -> String { shown(root ?? window).compactMap { ($0 as? UILabel)?.text }.joined(separator: "\n") }
    /// What VoiceOver says for a button.
    private func said(_ id: String) -> String? { (find(id) as? UIButton).flatMap { $0.accessibilityLabel ?? $0.configuration?.title } }
    private func isHeader(_ id: String, in root: UIView? = nil) -> Bool { find(id, in: root)?.accessibilityTraits.contains(.header) == true }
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
        let list = class_getInstanceMethod(UIInputViewController.self, #selector(UIInputViewController.handleInputModeList(from:with:)))!
        let tapped: @convention(block) (AnyObject, AnyObject?, AnyObject?) -> Void = { [unowned self] _, _, _ in MainActor.assumeIsolated { self.globeTaps += 1 } }
        method_setImplementation(list, imp_implementationWithBlock(tapped))
        rows(); emojiBesideTheWords(); besideTheMicrophone(); undoBesideTheMicrophone(); shortcutsBesideTheMicrophone(); heldKeys(); besideOneHandedKeys(); keyboard(); fields(); realProxy()
        practice(); guide(); overTheGuide(); afterARestart(); voiceScreen(); card(); large()
    }

    // MARK: The keyboard

    private let settings = [KeyboardViewController.nepaliModeKey, KeyboardViewController.englishKey,
                            "neptype.keyboard.nepaliDigits", KeyboardViewController.purnabiramSpaceKey, "voiceEnglishWords", "voiceNumbersAsDigits"]
    private func make(_ r: Rig, home: Bool, width: CGFloat) -> (KeyboardViewController, UIView) {
        let host = UIViewController(), keyboard = KeyboardViewController()
        host.view.backgroundColor = UIColor(white: 0.13, alpha: 1)
        keyboard.testVoice = r.keyboard; keyboard.testEditor = r.editor; keyboard.testVoiceAllowed = true; keyboard.testVoiceTraits = "t"
        keyboard.testHomeButton = home; keyboard.testFullAccess = true; keyboard.testLiteralField = false; keyboard.testOwnEditGrace = 0
        keyboard.testOpenApp = { [weak r] url, done in r?.host.opened.append(url); done(true) }
        window.rootViewController = host
        host.addChild(keyboard)
        keyboard.view.frame = CGRect(x: 0, y: 100, width: width, height: keyboard.testPreferredHeight)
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

    private func buttons(_ view: UIView) -> [(String, CGRect)] {
        shown(view).compactMap { $0 as? UIButton }.map { ($0.accessibilityLabel ?? "", $0.convert($0.bounds, to: view)) }
    }
    private func buttons(_ view: UIView, letter: String) -> UIButton? { shown(view).compactMap { $0 as? UIButton }.first { $0.accessibilityLabel == letter } }

    /// The buttons that can be seen in the bar do not touch each other.
    private func barIsClear(_ view: UIView) -> Bool {
        let bar = buttons(view).filter { $0.1.midY < 38 && $0.1.width > 0 }.map { $0.1.insetBy(dx: 0.1, dy: 0.1) }
        return bar.count > 1 && bar.indices.allSatisfy { one in bar.indices.allSatisfy { one == $0 || !bar[one].intersects(bar[$0]) } }
    }

    private func rows() {
        for typing in [TypingMode.nepali, .traditional] {
            UserDefaults.standard.set(typing.rawValue, forKey: KeyboardViewController.nepaliModeKey)
            for (width, home) in [(320, true), (375, true), (320, false), (393, false), (430, false), (820, false), (667, true), (956, false)] as [(CGFloat, Bool)] {
                for globe in [false, true] {
                    self.globe = globe
                    let r = Rig(), (keyboard, view) = make(r, home: home, width: width), name = "row_\(typing.rawValue)_\(Int(width))_\(home ? "home" : "tall")_\(globe ? "globe" : "none")"
                    let row = bottom(view), letter = (width - 13 - 54) / 10
                    let labels = row.map(\.0)
                    let voice = find("voice-key", in: view).map { $0.convert($0.bounds, to: view) } ?? .zero
                    let gear = buttons(view).first { $0.0.hasPrefix("Keyboard settings") }?.1 ?? .zero, mode = buttons(view).first { $0.0 == "Typing mode" }?.1 ?? .zero
                    check(name + "_key", voice != .zero && !labels.contains("Voice typing, Beta") && keyboard.hasDictationKey)
                    check(name + "_top_right", voice.width >= 44 && abs(voice.maxX - (width - 6.5)) < halfPixel && voice.maxY < row.first!.1.minY - 100)
                    check(name + "_beside_the_gear", abs(gear.maxX - voice.minX) < 0.1 && mode.maxX <= gear.minX + 0.1 && mode.minX >= 0)
                    if let button = shown(view).compactMap({ $0 as? UIButton }).first(where: { $0.accessibilityLabel == "Typing mode" }) {
                        check(name + "_mode_whole", button.bounds.width >= button.intrinsicContentSize.width - halfPixel)
                        if width >= 430 { check(name + "_mode_centered", abs(mode.midX - width / 2) < 2 * halfPixel) }
                    }
                    check(name + "_space", row.first { $0.0 == "Space" }!.1.width >= 63.9)
                    check(name + "_widths", row.allSatisfy { $0.1.width >= letter - 0.1 } && row.first!.1.minX >= 0 && row.last!.1.maxX <= width)
                    check(name + "_no_overlap", zip(row, row.dropFirst()).allSatisfy { $0.1.maxX <= $1.1.minX + 0.1 })
                    keyboard.testVoiceAllowed = false; keyboard.testReset(); view.layoutIfNeeded()
                    let without = bottom(view), end = buttons(view).first { $0.0.hasPrefix("Keyboard settings") }?.1.maxX ?? 0
                    check(name + "_without", find("voice-key", in: view) == nil && abs(end - (width - 6.5)) < halfPixel && !keyboard.hasDictationKey && without.map(\.0) == labels && zip(without, row).allSatisfy { $0.1 == $1.1 })
                    guard typing == .nepali else { continue }
                    keyboard.testVoiceAllowed = true; keyboard.testAutoCapitalization = UITextAutocapitalizationType.none; keyboard.testReset()
                    for letter in "mero" { buttons(view, letter: String(letter))?.sendActions(for: .touchUpInside) }
                    keyboard.testFinishConversion(); view.layoutIfNeeded()
                    let typed = find("voice-key", in: view).map { $0.convert($0.bounds, to: view) }
                    check(name + "_stays_while_typing", typed == voice && !buttons(view).contains { $0.0.hasPrefix("Keyboard settings") } && find("all-suggestions-button", in: view) != nil && barIsClear(view))
                    if width == 320, !globe { shot("keyboard-typing-320-\(home ? "home" : "tall")", view) }
                }
            }
        }
        settings.forEach(UserDefaults.standard.removeObject)
        globe = false
    }

    /// Beside the microphone the emoji gives way to three words, but only where they would be too narrow.
    private func emojiBesideTheWords() {
        UserDefaults.standard.set(TypingMode.nepali.rawValue, forKey: KeyboardViewController.nepaliModeKey)
        globe = false
        var choices: [[String]] = []
        for (word, count, width, voice, wanted) in [("kukur", 3, 320, true, false), ("kukur", 3, 375, true, false), ("kukur", 3, 430, true, true),
                                                    ("kukur", 3, 320, false, true), ("namaste", 2, 320, true, true)] as [(String, Int, CGFloat, Bool, Bool)] {
            let (keyboard, view) = make(Rig(), home: false, width: width)
            keyboard.testVoiceAllowed = voice; keyboard.testAutoCapitalization = UITextAutocapitalizationType.none; keyboard.testReset()
            for letter in word { buttons(view, letter: String(letter))?.sendActions(for: .touchUpInside) }
            keyboard.testFinishConversion(); view.layoutIfNeeded()
            let words = buttons(view).filter { $0.0.hasPrefix("Choose ") }.sorted { $0.1.minX < $1.1.minX }.map(\.0)
            if word == "kukur" { choices.append(words) }
            check("emoji_\(word)_\(Int(width))_\(voice ? "voice" : "none")", words.count == count && (find("emoji-suggestion", in: view) != nil) == wanted && (find("voice-key", in: view) != nil) == voice && (count < 3 || find("all-suggestions-button", in: view) != nil) && barIsClear(view))
        }
        check("same_words_beside_the_microphone", choices.allSatisfy { $0 == choices[0] })
        // The keyboard turns while a word is typed.
        let (keyboard, view) = make(Rig(), home: false, width: 430)
        keyboard.testAutoCapitalization = UITextAutocapitalizationType.none; keyboard.testReset()
        for letter in "kukur" { buttons(view, letter: String(letter))?.sendActions(for: .touchUpInside) }
        keyboard.testFinishConversion(); view.layoutIfNeeded()
        for (width, wanted) in [(430, true), (320, false), (430, true)] as [(CGFloat, Bool)] {
            view.frame.size.width = width; view.setNeedsLayout(); view.layoutIfNeeded()
            check("emoji_after_turning_\(Int(width))", (find("emoji-suggestion", in: view) != nil) == wanted && barIsClear(view))
        }
    }

    /// Close is beside the microphone and not in its place, and what voice typing offers fits before the gear.
    private func besideTheMicrophone() {
        func frame(_ found: UIView?, _ view: UIView) -> CGRect { found.map { $0.convert($0.bounds, to: view) } ?? .zero }
        for width in [320, 430] as [CGFloat] {
            for page in ["settings", "report", "add"] {
                let (keyboard, view) = make(Rig(), home: false, width: width), name = "close_\(page)_\(Int(width))"
                keyboard.testAutoCapitalization = UITextAutocapitalizationType.none; keyboard.testReset()
                let microphone = frame(find("voice-key", in: view), view)
                if page == "settings" {
                    shown(view).compactMap { $0 as? UIButton }.first { $0.accessibilityLabel?.hasPrefix("Keyboard settings") == true }?.sendActions(for: .touchUpInside)
                } else {
                    for letter in "jharna" { buttons(view, letter: String(letter))?.sendActions(for: .touchUpInside) }
                    keyboard.testFinishConversion(); tap("all-suggestions-button", in: view); tap(page == "report" ? "report-word" : "my-word", in: view)
                }
                view.layoutIfNeeded()
                let panel: UIView? = page == "settings" ? keyboard.settingsPanel : page == "report" ? keyboard.reportPanel : keyboard.addWordPanel
                func close() -> CGRect { frame(panel.flatMap { shown($0).first { $0.accessibilityLabel?.hasPrefix("Close") == true } }, view) }
                let title = panel.flatMap { shown($0).compactMap { $0 as? UILabel }.first { $0.accessibilityTraits.contains(.header) } }
                check(name, close().width > 43.9 && abs(close().maxX - microphone.minX) < 0.1)
                check(name + "_title", title.map { $0.bounds.width >= $0.intrinsicContentSize.width - halfPixel && $0.bounds.height < 60 && $0.convert($0.bounds, to: view).maxX <= close().minX + 0.1 } == true)
                shot("page-\(page)-\(Int(width))", view)
                keyboard.testVoiceAllowed = false; keyboard.testReset(); view.layoutIfNeeded()
                check(name + "_without", abs(close().maxX - (width - 6.5)) < halfPixel)
            }
            var r = Rig(), (_, view) = make(r, home: false, width: width)
            r.listen(); r.library.script(text: hello); r.capture.hear(1); r.keyboard.disappeared(); r.wait(1); r.keyboard.appeared(); r.wait(0.5); view.layoutIfNeeded()
            func whole(_ id: String) -> Bool { find(id, in: view).map { $0.bounds.width >= $0.intrinsicContentSize.width - halfPixel } == true }
            func gear() -> CGFloat { buttons(view).first { $0.0.hasPrefix("Keyboard settings") }?.1.minX ?? 0 }
            let insert = frame(find("voice-insert", in: view), view)
            check("held_fits_\(Int(width))", whole("voice-insert") && insert.minX >= 6 && whole("voice-bar-close") && frame(find("voice-bar-close", in: view), view).maxX <= gear() + 0.1 && barIsClear(view))
            shot("bar-held-\(Int(width))", view)
            r = Rig(); (_, view) = make(r, home: false, width: width)
            r.listen(); r.say(hello); r.keyboard.done(); r.wait(1); view.layoutIfNeeded()
            check("undo_in_the_middle_\(Int(width))", whole("voice-undo") && abs(frame(find("voice-undo", in: view), view).midX - width / 2) < 2 * halfPixel && barIsClear(view))
            shot("bar-undo-\(Int(width))", view)
            r = Rig(); (_, view) = make(r, home: false, width: width)
            r.listen(); r.say("म अफिस जान्छु"); r.keyboard.done(); r.wait(1); view.layoutIfNeeded()
            check("as_heard_fits_\(Int(width))", whole("voice-undo") && (whole("voice-as-heard") || width == 320) && frame(find("voice-as-heard", in: view), view).maxX <= gear() + 0.1 && barIsClear(view))
            shot("bar-as-heard-\(Int(width))", view)
        }
    }

    /// Undo and Redo, the mode's name, the gear and the microphone fit in the bar together.
    private func undoBesideTheMicrophone() {
        for typing in TypingMode.allCases where typing != .english {
            UserDefaults.standard.set(typing.rawValue, forKey: KeyboardViewController.nepaliModeKey)
            for width in [320, 375, 430] as [CGFloat] {
                let (keyboard, view) = make(Rig(), home: false, width: width), name = "undo_bar_\(typing.shortName)_\(Int(width))"
                keyboard.testUndoRedo = true; keyboard.testAutoCapitalization = UITextAutocapitalizationType.none; keyboard.testReset()
                // A space on its own: the stand-in field shows no word that is still being typed.
                buttons(view, letter: "Space")?.sendActions(for: .touchUpInside)
                pass(0.5); view.setNeedsLayout(); view.layoutIfNeeded()
                let bar = shown(view).compactMap { $0 as? UIButton }.filter { $0.convert($0.bounds, to: view).midY < 38 }
                let ends = bar.map { ($0.accessibilityLabel ?? "", $0.convert($0.bounds, to: view)) }.sorted { $0.1.minX < $1.1.minX }
                let mode = bar.first { $0.accessibilityLabel == "Typing mode" }
                check(name, ends.map(\.0) == ["Undo", "Redo", "Typing mode", "Keyboard settings", "Voice typing, Beta"] && barIsClear(view)
                    && ends.allSatisfy { $0.1.width >= 43.9 } && abs(ends.last!.1.maxX - (width - 6.5)) < halfPixel)
                check(name + "_name", mode.map { $0.bounds.width >= $0.intrinsicContentSize.width - halfPixel && $0.accessibilityValue == typing.name } == true)
                if typing == .nepali { shot("bar-history-\(Int(width))", view) }
            }
        }
        settings.forEach(UserDefaults.standard.removeObject)
    }

    /// Shortcuts fit beside the microphone, and what voice typing has to say takes their place.
    private func shortcutsBesideTheMicrophone() {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("Shortcuts-voice")
        try? FileManager.default.removeItem(at: folder)
        let list = Shortcuts(folder: folder)
        for index in 1...20 { _ = list.change(.add(.init(label: "Shortcut \(index)", content: .text("Ram")))) }
        func make(_ r: Rig, _ width: CGFloat) -> (KeyboardViewController, UIView) {
            let (keyboard, view) = self.make(r, home: false, width: width)
            keyboard.testShortcutsAllowed = true; keyboard.testShortcuts = Shortcuts(folder: folder); view.layoutIfNeeded()
            return (keyboard, view)
        }
        func frame(_ found: UIView?, _ view: UIView) -> CGRect { found.map { $0.convert($0.bounds, to: view) } ?? .zero }
        func strip(_ view: UIView) -> CGRect { frame(find("shortcuts", in: view), view) }
        for width in [320, 375, 440] as [CGFloat] {
            for history in [false, true] {
                let (keyboard, view) = make(Rig(), width), name = "shortcuts_bar_\(Int(width))_\(history)"
                keyboard.testUndoRedo = history; keyboard.testAutoCapitalization = UITextAutocapitalizationType.none; keyboard.testReset()
                if history { buttons(view, letter: "Space")?.sendActions(for: .touchUpInside); pass(0.5) }
                view.setNeedsLayout(); view.layoutIfNeeded()
                let others = buttons(view).filter { $0.1.midY < 38 && $0.1.width > 0 && !$0.0.hasPrefix("Shortcut,") }
                let microphone = frame(find("voice-key", in: view), view)
                // Even the narrowest phone has room for one beside Undo, Redo and the microphone.
                let first = frame(find("shortcut-0", in: view), view)
                check(name + "_button", first.width >= 43.9 && first.minX >= strip(view).minX - 0.1 && first.maxX <= strip(view).maxX + 0.1)
                check(name, microphone.width >= 44 && strip(view).width >= 44 && others.allSatisfy { !$0.1.insetBy(dx: 0.1, dy: 0.1).intersects(strip(view)) })
                shot("bar-shortcuts-\(history ? "history-" : "")\(Int(width))", view)
            }
        }
        let r = Rig(), (_, view) = make(r, 375)
        r.listen(); r.say(hello); r.keyboard.done(); r.wait(1); view.layoutIfNeeded()
        check("shortcuts_hidden_by_voice_undo", find("voice-undo", in: view) != nil && find("shortcuts", in: view) == nil)
        tap("voice-undo", in: view); r.wait(2); view.layoutIfNeeded()
        check("shortcuts_back_after_voice_undo", find("voice-undo", in: view) == nil && find("shortcuts", in: view) != nil)
        r.listen(); r.library.script(text: hello); r.capture.hear(1); r.keyboard.disappeared(); r.wait(1); r.keyboard.appeared(); r.wait(0.5); view.layoutIfNeeded()
        check("shortcuts_hidden_by_held_words", find("voice-insert", in: view) != nil && find("shortcuts", in: view) == nil)
        try? FileManager.default.removeItem(at: folder)
    }

    /// The microphone is outside the grid but keeps its rules for a finger that is still down.
    private func heldKeys() {
        func start() -> (Rig, KeyboardViewController, UIView, UIView, UIControl) {
            let r = Rig(), (keyboard, view) = make(r, home: false, width: 393)
            keyboard.testAutoCapitalization = UITextAutocapitalizationType.none; keyboard.testReset(); r.startSession()
            return (r, keyboard, view, views(view).first { String(describing: type(of: $0)).contains("KeyGridView") }!, find("voice-key", in: view) as! UIControl)
        }
        func down(_ letter: String, _ view: UIView, _ grid: UIView) -> HeldTouch {
            let frame = buttons(view).first { $0.0 == letter }!.1, touch = HeldTouch(CGPoint(x: frame.midX, y: frame.midY), in: view)
            grid.touchesBegan([touch], with: nil); return touch
        }
        // Traditional writes each letter at once, so the text shows whether it was lost.
        UserDefaults.standard.set(TypingMode.traditional.rawValue, forKey: KeyboardViewController.nepaliModeKey)
        for order in ["before", "after"] {
            let (r, keyboard, view, grid, key) = start()
            var finger: HeldTouch?
            if order == "before" { finger = down("म", view, grid) }
            key.sendActions(for: .touchDown)
            if order == "after" { finger = down("म", view, grid) }
            key.sendActions(for: .touchUpInside); r.wait(0.5)
            check("letter_held_\(order)_the_microphone", finger != nil && r.isListening && r.editor.text == "म")
            keyboard.voice.cancel(); r.wait(1)
        }
        settings.forEach(UserDefaults.standard.removeObject)
        let (r, keyboard, view, grid, key) = start(), finger = down("Space", view, grid)
        // Held, Space moves the cursor. A swipe has no microphone beside it: it is for English only.
        pass(0.6); key.sendActions(for: .touchDown); grid.touchesEnded([finger], with: nil)
        key.sendActions(for: .touchUpInside); r.wait(0.5)
        check("microphone_during_a_cursor_move", r.editor.text.isEmpty && !r.isListening && keyboard.voicePanel == nil)
        key.sendActions(for: .touchUpInside); r.wait(0.5)
        check("microphone_after_a_cursor_move", r.isListening)
        keyboard.voice.cancel(); r.wait(1)
    }

    /// With the keys at one side (#421) the panel is full width, and Cancel and Done stay over the same keys.
    private func besideOneHandedKeys() {
        guard !isPad, OneHanded.fits(screen: window.bounds.size) else { return }
        let width = min(window.bounds.width, window.bounds.height)
        for side in [OneHanded.left, .right] {
            for hasGlobe in [false, true] {
                globe = hasGlobe; side.save()
                let r = Rig(), (keyboard, view) = make(r, home: false, width: width), name = "voice_one_handed_\(side.rawValue)_\(hasGlobe ? "globe" : "none")"
                view.setNeedsLayout(); view.layoutIfNeeded()
                let keys = bottom(view).map(\.1), left = side == .left ? 0 : width - 320
                r.listen(); view.layoutIfNeeded()
                func frame(_ id: String) -> CGRect { find(id, in: view).map { $0.convert($0.bounds, to: view) } ?? .zero }
                let cancel = frame("voice-cancel"), done = frame("voice-done")
                check(name + "_page", keyboard.voicePanel?.frame.width == width && find("full-width-keyboard", in: view) == nil)
                check(name + "_buttons", keys.count > 3 && abs(cancel.minX - keys.first!.minX) < 0.5 && abs(done.maxX - keys.last!.maxX) < 0.5 && abs(cancel.maxX - keys[hasGlobe ? 0 : 1].maxX) < 0.5 && abs(done.minX - keys[2].minX) < 0.5
                    && cancel.minX >= left && done.maxX <= left + 320 && abs(cancel.midY - keys.first!.midY) < 1)
                if !hasGlobe { shot("one-handed-\(side.rawValue)", view) }
                tap("voice-cancel", in: view); r.wait(1); pass(); view.layoutIfNeeded()
                check(name + "_after", keyboard.voicePanel == nil && find("full-width-keyboard", in: view) != nil && zip(bottom(view), keys).allSatisfy { $0.1 == $1 })
                guard !hasGlobe else { continue }
                // Unlike a key press, the arrow leaves the offer to undo.
                r.listen(); r.say("म अफिस जान्छु"); tap("voice-microphone", in: view); r.wait(1); view.layoutIfNeeded()
                let offered = find("voice-undo", in: view) != nil, arrow = find("full-width-keyboard", in: view) as? UIControl
                arrow?.sendActions(for: .touchDown); arrow?.sendActions(for: .touchUpInside); pass(0.1); view.layoutIfNeeded()
                check(name + "_arrow_keeps_undo", offered && arrow != nil && OneHanded.saved() == .off && find("voice-undo", in: view) != nil)
            }
        }
        OneHanded.off.save(); globe = false
    }

    private func keyboard() {
        let home = !isPad && window.bounds.height / window.bounds.width < 1.9, width = min(window.bounds.width, 440)
        globe = home
        func at(_ r: Rig) -> (KeyboardViewController, UIView) { make(r, home: home, width: width) }
        var r = Rig(), (keyboard, view) = at(r)
        shot("keyboard-key", view)
        window.overrideUserInterfaceStyle = .light; pass(0.1); shot("keyboard-key-light", view); window.overrideUserInterfaceStyle = .dark; pass(0.1)
        tap("voice-key", in: view); r.settle()
        check("panel_opening", r.host.opened.count == 1 && words(view).contains(home ? "Come back here when the microphone is on." : "Swipe back here when the microphone is on.")); shot("panel-swipe-back", view)
        tap("voice-cancel", in: view); pass(); check("panel_cancel", keyboard.voicePanel == nil && find("voice-key", in: view) != nil)

        r = Rig(); (keyboard, view) = at(r); r.startSession(); tap("voice-key", in: view); r.wait(0.5)
        r.library.setPartial(.init(committed: "आज बिहान म ", pending: "बजार")); r.capture.hear(1, seconds: 1); r.wait(0.5); view.layoutIfNeeded()
        check("panel_listening", words(view).contains("आज बिहान म बजार") && find("voice-level", in: view) != nil); shot("panel-listening", view)
        window.overrideUserInterfaceStyle = .light; pass(0.1); shot("panel-listening-light", view); window.overrideUserInterfaceStyle = .dark; pass(0.1)
        let done = find("voice-done", in: view)!, cancel = find("voice-cancel", in: view)!, microphone = find("voice-microphone", in: view)!
        check("panel_buttons_in_the_row", [done, cancel, microphone].allSatisfy { $0.bounds.width >= 28 && $0.bounds.height >= 34 } && cancel.frame.maxX < done.frame.minX && microphone.frame.maxY < done.frame.minY)
        check("panel_microphone_place", abs(microphone.frame.maxX - (width - 6.5)) < halfPixel && find("voice-level", in: view).map { !$0.convert($0.bounds, to: view).intersects(microphone.frame) } == true && find("voice-text", in: view).map { !$0.convert($0.bounds, to: view).intersects(microphone.frame) } == true)
        check("panel_globe", shown(keyboard.voicePanel!).contains { $0.accessibilityLabel == "Next keyboard" || ($0 as? UIButton)?.accessibilityLabel?.lowercased().contains("keyboard") == true } == globe)
        check("panel_labels", said("voice-cancel") == "Cancel" && said("voice-done") == "Done" && said("voice-microphone") == "Voice typing, Beta")
        check("panel_covers_the_keys", view.hitTest(CGPoint(x: width / 2, y: 90), with: nil).map { $0.isDescendant(of: keyboard.voicePanel!) } == true)
        r.schedule.runsBackground = false; r.library.script(text: hello); r.capture.hear(2); r.wait(0.4)
        check("panel_writing", words(view).contains("Writing…")); shot("panel-writing", view)
        r.schedule.runsBackground = true; r.wait(1); tap("voice-done", in: view); r.wait(1); view.layoutIfNeeded()
        check("bar_undo", r.editor.text == "नमस्ते " && find("voice-undo", in: view) != nil && find("voice-key", in: view)?.accessibilityValue == "On"); shot("bar-undo", view)
        check("bar_undo_label", said("voice-undo") == "Undo")
        tap("voice-undo", in: view); r.wait(2); check("bar_undo_tap", r.editor.text.isEmpty && find("voice-undo", in: view) == nil)
        tap("voice-key", in: view); r.wait(0.5); r.say("म अफिस जान्छु"); tap("voice-microphone", in: view); r.wait(1)
        check("bar_as_heard", find("voice-as-heard", in: view) != nil && said("voice-as-heard")?.hasPrefix("Use the words as heard: म अफिस जान्छु") == true); shot("bar-as-heard", view)
        // A key press ends the offer.
        (shown(view).compactMap { $0 as? UIButton }.first { $0.accessibilityLabel == "Space" })?.sendActions(for: .touchUpInside); pass(0.1)
        check("key_ends_undo", find("voice-undo", in: view) == nil)
        tap("voice-key", in: view); r.wait(0.5); r.capture.hear(0, seconds: 8.2); r.wait(0.5); check("panel_nothing_heard", words(view).contains(VoiceKeyboard.Text.nothingHeard)); shot("panel-nothing-heard", view)
        r.wait(5); r.library.script(text: hello); tap("voice-key", in: view); r.wait(0.5); r.capture.hear(1); r.keyboard.disappeared(); r.wait(1); r.keyboard.appeared(); r.wait(0.5); view.layoutIfNeeded()
        check("bar_held", find("voice-insert", in: view) != nil && !words(view).contains(hello)); shot("bar-held", view)
        tap("voice-insert", in: view); r.settle(); check("bar_held_tap", r.editor.text.hasSuffix("नमस्ते "))

        r = Rig(); (keyboard, view) = at(r); keyboard.testFullAccess = false; keyboard.testOpenSettings = { $0(false) }
        tap("voice-key", in: view); r.settle(); view.layoutIfNeeded(); check("panel_full_access", [VoiceKeyboard.Text.accessTitle, VoiceKeyboard.Text.needsAccess].allSatisfy(words(view).contains) && isHeader("voice-headline", in: view) && r.host.opened.isEmpty); shot("panel-full-access", view)
        tap("voice-open-settings", in: view); pass(); check("panel_full_access_steps", words(view).contains(VoiceKeyboard.Text.accessSteps)); shot("panel-full-access-steps", view)
        tap("voice-not-now", in: view); pass(); check("panel_not_now", keyboard.voicePanel == nil)

        // The globe in the panel
        let hadGlobe = globe
        globe = true; r = Rig(); (keyboard, view) = at(r); r.listen(); view.layoutIfNeeded()
        let next = shown(keyboard.voicePanel!).compactMap { $0 as? UIButton }.first { $0.accessibilityLabel == "Next keyboard" }
        check("panel_globe_is_on_top", next.map { view.hitTest($0.convert(CGPoint(x: $0.bounds.midX, y: $0.bounds.midY), to: view), with: nil) === $0 && $0.isEnabled } == true)
        globeTaps = 0; next?.sendActions(for: .touchUpInside); check("panel_globe_works", globeTaps == 1 && r.isListening)
        tap("voice-done", in: view); r.wait(1)
        globe = hadGlobe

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
        let all = TypingMode.allNepali.rawValue, removedDigitsKey = "neptype.keyboard.nepaliDigits"
        check("flags_default", flags(nil, [:]) == 3)
        check("flags_one_off", flags(nil, ["voiceNumbersAsDigits": false]) == 1 && flags(nil, ["voiceEnglishWords": false]) == 2 && flags(nil, ["voiceNumbersAsDigits": false, "voiceEnglishWords": false]) == 0)
        check("flags_nepali_digits", flags(all, [:]) == 7 && flags(all, [removedDigitsKey: false]) == 7 && flags(nil, [removedDigitsKey: true]) == 3)
        check("flags_traditional", flags(TypingMode.traditional.rawValue, [removedDigitsKey: false]) == 7)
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
        for (id, key, left) in [("keyboard-voice-digits", "voiceNumbersAsDigits", 1), ("keyboard-voice-english-words", "voiceEnglishWords", 0)] as [(String, String, UInt32)] {
            let toggle = find(id, in: view).flatMap { views($0).first { $0 is UISwitch } as? UISwitch }
            toggle?.isOn = false; toggle?.sendActions(for: .valueChanged)
            check("settings_switch_\(key)", toggle != nil && UserDefaults.standard.object(forKey: key) as? Bool == false && keyboard.voiceFlags == left)
        }
        tap("keyboard-voice-end", in: view); r.wait(1); check("settings_end", r.session.state == .off)
        settings.forEach(UserDefaults.standard.removeObject)
        for name in ["switched_off", "not_installed"] {
            r = Rig(installed: name != "not_installed"); if name == "switched_off" { r.shared.isOn = false; r.restartKeyboard() }; (keyboard, view) = at(r)
            check(name + "_no_key", find("voice-key", in: view) == nil && !keyboard.hasDictationKey)
            (shown(view).compactMap { $0 as? UIButton }.first { $0.accessibilityLabel?.lowercased().contains("settings") == true })?.sendActions(for: .touchUpInside); pass(0.1)
            check(name + "_no_group", keyboard.settingsPanel != nil && !words(view).contains("Voice typing"))
        }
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
    }

    private func realProxy() {
        let host = UIViewController(), long = LongBox(frame: CGRect(x: 0, y: 60, width: 300, height: 100)), short = ShortBox(frame: CGRect(x: 0, y: 200, width: 300, height: 40))
        window.rootViewController = host
        for box in [long, short] as [UIView & UITextInput] {
            let name = box is UITextView ? "text_view" : "text_field", r = Rig(), keyboard = KeyboardViewController()
            keyboard.testVoice = r.keyboard; keyboard.testVoiceAllowed = true; keyboard.testVoiceTraits = "t"; keyboard.testLiteralField = false; keyboard.testFullAccess = true
            (box as? LongBox)?.keyboard = keyboard; (box as? ShortBox)?.keyboard = keyboard
            host.view.addSubview(box); box.becomeFirstResponder(); pass(0.5)
            let editor = keyboard.voiceEditor, mixed = "म घर office मा"
            // The keyboard's made-up time and the time iOS needs, together.
            func wait(_ seconds: Double) { for _ in 0..<Int((seconds / 0.03).rounded(.up)) { r.wait(0.03); pass(0.003) } }
            func say(_ text: String) { r.speak(text); wait(2) }
            func all() -> UITextRange { box.textRange(from: box.beginningOfDocument, to: box.endOfDocument)! }
            var text: String { box.text(in: all()) ?? "" }
            var selection: Range<Int> {
                guard let range = box.selectedTextRange else { return -1 ..< -1 }
                return box.offset(from: box.beginningOfDocument, to: range.start)..<box.offset(from: box.beginningOfDocument, to: range.end)
            }
            func select(_ range: Range<Int>) {
                box.selectedTextRange = box.textRange(from: box.position(from: box.beginningOfDocument, offset: range.lowerBound)!, to: box.position(from: box.beginningOfDocument, offset: range.upperBound)!); pass(0.1)
            }
            /// Through the proxy, which is not told what is written past it.
            func start(_ text: String) { box.selectedTextRange = all(); pass(0.1); editor.insertText(text); pass(0.1) }

            start(mixed); select(3..<3)
            check("proxy_\(name)_is_there", editor.contextBefore == "म घ" && editor.contextAfter == "र office मा" && editor.documentIdentifier != nil)
            // The move that makes iOS read the box again
            r.startSession(); r.keyboard.tapped(); wait(1)
            check("proxy_\(name)_refused_move", r.isListening && selection == 3..<3 && text == mixed)
            r.keyboard.done(); wait(1); select(5..<11); r.keyboard.tapped(); wait(2)
            check("proxy_\(name)_selection_stays", r.isListening && selection == 5..<11 && text == mixed)
            say("स्कुल"); check("proxy_\(name)_selection_replaced", text == "म घर स्कुल मा")
            r.keyboard.done(); wait(1); r.keyboard.undo(); wait(2); check("proxy_\(name)_undo_selection", text == mixed)

            start("abc "); r.keyboard.tapped(); wait(1); say("म अफिस जान्छु")
            check("proxy_\(name)_english_word", text == "abc म office जान्छु ")
            r.keyboard.done(); wait(1); r.keyboard.useAsHeard(); wait(2); check("proxy_\(name)_as_heard", text == "abc म अफिस जान्छु ")
            r.keyboard.undo(); wait(2); check("proxy_\(name)_undo_as_heard", text == "abc ")
            r.keyboard.tapped(); wait(1); say("आज बिहान म बजार गएँ। त्यहाँ धेरै मान्छे थिए। मैले तरकारी र फलफूल किनेर घर फर्किएँ।")
            check("proxy_\(name)_long", text.hasPrefix("abc आज बिहान") && text.contains("फर्किएँ।"))
            r.keyboard.done(); wait(1); r.keyboard.undo(); wait(5); check("proxy_\(name)_undo_long", text == "abc ")
            r.keyboard.tapped(); wait(1); say(hello); r.keyboard.done(); wait(1)
            let offered = r.keyboard.bar == .undo(asHeard: nil); pass(0.6); select(1..<1); pass(0.2)
            check("proxy_\(name)_cursor_move_ends_undo", offered && r.keyboard.bar == .none)
            r.session.end(.person); r.settle(); box.resignFirstResponder(); pass(0.2); box.removeFromSuperview()
        }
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
            check("practice_page_\(name)_device", !all.contains("never leaves") || all.contains(isPad ? "Your voice never leaves your iPad" : "Your voice never leaves your phone"))
            check("practice_page_\(name)_header", isHeader("voice-practice-title"))
            check("practice_page_\(name)_access", all.contains("Full Access") == (name == "success"))
            fits("practice_page_" + name, page.controller.view, scrolls: scrolls)
            if let title = find("voice-practice-title", in: page.controller.view) { tops.insert(Int(title.convert(title.bounds, to: window).minY)) }
            shot("practice-" + name)
        }
        var page = open(); state("start", page, ["title", "instruction", "say_this", "sentence", "start", "text_box", "privacy", "not_now"])
        check("practice_page_labels", said("voice-practice-microphone") == "Start voice typing" && said("voice-practice-not-now") == "Not now" && shown(page.controller.view).contains { $0.isAccessibilityElement && $0.accessibilityLabel == "Say this: म आज office जान्छु" })
        for pad in [true, false] { let texts = VoiceTexts(pad: pad); check("device_name", ["privacy", "quiet_tip_phone", "no_sound_tip"].allSatisfy { texts[$0].contains("iPad") == pad && texts[$0].contains("phone") != pad }) }
        page.rig.schedule.runsBackground = false; tap("voice-practice-microphone"); state("getting-ready", page, ["title", "getting_ready"])
        check("practice_page_busy_button", find("voice-practice-microphone")?.isUserInteractionEnabled == false)
        page = listening(); pass(0.2); state("listening", page, ["title", "listening", "privacy"])
        check("practice_page_stop_label", find("voice-practice-microphone")?.accessibilityLabel == texts["stop_label"])
        if let halo = find("voice-practice-halo") { check("practice_page_halo", (halo.layer.animationKeys() ?? []).isEmpty == UIAccessibility.isReduceMotionEnabled) } else { check("practice_page_halo", false) }
        page.rig.schedule.runsBackground = false; page.rig.library.script(text: "म आज अफिस जान्छु"); page.rig.capture.hear(2); page.rig.settle(); state("writing", page, ["title", "writing"])
        page.rig.schedule.runsBackground = true; page.rig.settle(); state("success", page, ["success_title", "success_text", "use_title", "try_again", "done", "open_settings"], beta: false)
        check("practice_page_result", (find("voice-practice-text").map { words($0) } ?? "").contains("office")); check("practice_page_row", find("voice-keyboard-top")?.accessibilityLabel?.contains("microphone") == true)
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
        func make(_ hasVoice: Bool, _ start: KeyboardSetupViewController.Stage?, _ prepare: (Rig) -> Void = { _ in }) -> (Rig, KeyboardSetupViewController, KeyboardSetup, KeyTapSettings) {
            let r = Rig(); prepare(r)
            let setup = KeyboardSetup(defaults: r.appOwn, activeModes: { 2 }), taps = KeyTapSettings(defaults: r.appOwn)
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

        // Back and on from every state of the page
        let speak = { (r: Rig) in self.tap("voice-practice-microphone"); r.settle(); r.capture.hear(1); r.settle() }
        let states: [(key: String, prepare: (Rig) -> Void, act: (Rig) -> Void)] = [
            ("start", { _ in }, { _ in }), ("getting_ready", { $0.schedule.runsBackground = false }, { _ in self.tap("voice-practice-microphone") }), ("listening", { _ in }, speak),
            ("writing", { _ in }, { speak($0); $0.schedule.runsBackground = false; $0.library.script(text: self.hello); $0.capture.hear(2); $0.settle() }),
            ("success_title", { _ in }, { speak($0); $0.library.script(text: self.hello); $0.capture.hear(2); $0.settle() }), ("quiet_title", { _ in }, { speak($0); $0.capture.hear(2); $0.settle() }),
            ("mic_off_title", { $0.permission.access = .denied }, { _ in }), ("unavailable_title", { $0.library.setLoadCode(-1) }, { self.tap("voice-practice-microphone"); $0.settle() }),
            ("mic_busy_title", { $0.capture.failure = .busy }, { self.tap("voice-practice-microphone"); $0.settle() })]
        for (key, prepare, act) in states {
            for (button, stage) in [("keyboard-setup-back", KeyboardSetupViewController.Stage.report), ("keyboard-setup-forward", .privacy)] {
                let (r, guide, _, _) = make(true, .voice, prepare); act(r)
                let there = words(guide.view).contains(VoiceTexts()[key]); tap(button); r.schedule.runsBackground = true; r.settle()
                check("guide_\(button)_from_\(key)", there && guide.stage == stage && !r.capture.isOn && r.library.sessions.allSatisfy(\.destroyed) && r.library.misuse.isEmpty)
            }
        }
        // No step of the voice screen is in setup.
        for stage in [KeyboardSetupViewController.Stage.invite, .notSeen, .practice, .modes, .choices, .report, .voice, .privacy, .keyTaps] {
            let (r, guide, _, _) = make(true, stage), all = words(guide.view)
            check("guide_no_voice_screen_step", ["voice-title", "voice-start", "voice-continue", "voice-access-continue", "voice-length", "voice-end"].allSatisfy { find($0, in: guide.view) == nil }
                  && ![VoiceScreen.Text.about, VoiceScreen.Text.promise, VoiceScreen.Text.listening, VoiceScreen.Text.allow].contains { all.contains($0) } && r.permission.requests == 0 && r.session.state == .off)
            window.endEditing(true)
        }
        // After the trip for Full Access the haptic page would ask for the same again. An iPad never has that page.
        for asked in [true, false] {
            let (_, guide, setup, taps) = make(true, .privacy); setup.markOn(); if asked { taps.askedForAccess() }
            tap("keyboard-setup-forward"); pass(0.8)
            check("guide_haptic_page_\(asked ? "left_out" : "shown")", (guide.stage == .keyTaps) == (!asked && !isPad) && (window.rootViewController?.presentedViewController == nil) == (asked || isPad))
        }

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

    /// iOS ended the app during a trip to Settings from the practice page.
    private func afterARestart() {
        let usual = AppAnalytics.shared; var sent: [String] = []
        for trip in [KeyboardSetup.VoiceTrip.guideAccess, .guideMicrophone, .settingsMicrophone, .settingsAccess] {
            let r = Rig(), setup = { KeyboardSetup(defaults: r.appOwn, activeModes: { 2 }) }
            AppAnalytics.shared = AppAnalytics(defaults: r.appOwn, keyboardDays: KeyboardDays(defaults: r.appOwn), send: { name, _, _ in sent.append(name) })
            r.appOwn.set(true, forKey: "neptype.keyboardSetupPresented.v2"); setup().startVoiceTrip(trip)
            let app = WelcomeViewController(setupDefaults: r.appOwn, keyboardSetup: setup()); window.rootViewController = app; pass(1.8)
            let guide = app.presentedViewController as? KeyboardSetupViewController, right: Bool
            switch trip {
            case .guideAccess: right = guide?.stage == .privacy
            case .guideMicrophone: right = guide?.stage == .voice
            case .settingsMicrophone: right = app.presentedViewController is VoicePracticeViewController
            case .settingsAccess: right = app.presentedViewController == nil
            }
            check("restart_\(trip.rawValue)", right && setup().claimVoiceTrip() == nil)
            NotificationCenter.default.post(name: UIApplication.didBecomeActiveNotification, object: nil); pass(0.6)
            app.dismiss(animated: false); pass(0.1)
        }
        check("restart_no_keyboard_seen", sent.contains("neptype_ios_keyboard_status") && !sent.contains { $0.hasPrefix("neptype_ios_setup_keyboard") })
        AppAnalytics.shared = usual

        // "Settings and help"
        let r = Rig(); r.appOwn.set(true, forKey: "neptype.keyboardSetupPresented.v2")
        let app = WelcomeViewController(setupDefaults: r.appOwn, keyboardSetup: KeyboardSetup(defaults: r.appOwn, activeModes: { 2 }), openPrompts: false)
        window.rootViewController = app; pass(0.3); tap("typing-help"); pass(0.8)
        let about = find("app-version") as? UILabel
        check("help_model_beside_the_version", about?.text == "NepType 1.0\nSpeech model " + SpeechLibrary.modelIdentifier && SpeechLibrary.modelIdentifier.contains("@"))
        check("help_card", find("voice-card") != nil && find("voice-licences") != nil)
        app.dismiss(animated: false); pass(0.1)
    }

    private func voiceScreen() {
        func make(_ prepare: (Rig) -> Void) -> (Rig, VoiceScreen) { let r = Rig(); prepare(r); let screen = VoiceScreen(session: r.session) { [unowned self] in self.trips.append($0) }; present(screen); return (r, screen) }
        func state(_ name: String, _ screen: UIViewController, _ parts: [String]) {
            pass(0.1); let all = words(screen.view); for part in parts { check("voice_screen_\(name): \(part)", all.contains(part)) }
            check("voice_screen_\(name)_spoken", isHeader("voice-title") && said("voice-close") == "Close")
            check("voice_screen_\(name)_beta", all.contains("Beta")); fits("voice_screen_" + name, screen.view); shot("screen-" + name)
        }
        var (r, screen) = make { $0.permission.access = .undecided; $0.session.start() }
        state("explanation", screen, ["Speak instead of typing", "Speak Nepali and NepType writes it in any app. The microphone stays on while you use it, until you turn it off.", "Your voice is turned into text on this device. No sound is saved or sent.", "Continue"]); check("voice_screen_continue_label", said("voice-continue") == "Continue"); check("voice_screen_asks_after_continue", r.permission.requests == 0)
        tap("voice-continue"); check("voice_screen_continue", r.permission.requests == 1); r.permission.answer(false); state("refused", screen, ["Allow the microphone in Settings", "Turn on Microphone for NepType, then come back.", "Open Settings"]); check("voice_screen_settings_label", said("voice-settings") == "Open Settings"); trips = []; tap("voice-settings"); check("voice_screen_settings", trips == [.microphone])
        r.permission.access = .allowed; r.session.becameActive(); r.settle(); state("listening", screen, ["Microphone is on", "Open any app and tap the microphone on the NepType keyboard.", "Turn off the microphone when not used for", "5 minutes", "15 minutes", "1 hour", "End"]); check("voice_screen_end_label", said("voice-end") == "End")
        check("voice_screen_one_hour", (find("voice-length") as? UISegmentedControl)?.selectedSegmentIndex == 2 && find("voice-speak") == nil)
        if let length = find("voice-length") as? UISegmentedControl { length.selectedSegmentIndex = 0; length.sendActions(for: .valueChanged); check("voice_screen_length", r.session.minutes == 5) }
        pass(0.1); tap("voice-end"); state("off", screen, ["Voice typing", "Start"]); check("voice_screen_start_label", said("voice-start") == "Start"); check("voice_screen_end", r.session.state == .off && !r.capture.isOn)
        (r, screen) = make { $0.shared.stampHandOff(); $0.session.openedByAddress(); $0.settle() }; state("from-keyboard", screen, ["Microphone is on", "Go back to your keyboard and speak", "Turn off microphone"])
        check("voice_screen_from_keyboard_one_step", find("voice-length") == nil && !words(screen.view).contains("Swipe") && said("voice-end") == "Turn off microphone")
        if let title = find("voice-title"), let line = find("voice-speak"), let scroll = find("voice-scroll") {
            let words = title.convert(title.bounds, to: scroll.superview).union(line.convert(line.bounds, to: scroll.superview))
            check("voice_screen_from_keyboard_margins", line.intrinsicContentSize.width < 300)
            check("voice_screen_from_keyboard_centred", abs(words.midY - scroll.frame.midY) < 60 && abs(words.midX - scroll.frame.midX) < 1)
        } else { check("voice_screen_from_keyboard_centred", false) }
        tap("voice-end"); pass(0.1); check("voice_screen_from_keyboard_off", r.session.state == .off && !r.capture.isOn && find("voice-length") != nil)
        for on in [true, false] {
            (r, screen) = make { $0.session.hasPasscode = { false }; if on { $0.session.start(); $0.settle() } }; state("no-passcode-\(on ? "on" : "off")", screen, ["This device has no passcode, so the microphone turns off after 5 minutes without use."]); check("voice_screen_no_passcode_no_choice", find("voice-length") == nil)
        }
        r.session.hasPasscode = { true }; r.session.becameActive(); pass(0.1); check("voice_screen_passcode_back", find("voice-length") != nil && !words(screen.view).contains("no passcode"))
        (r, screen) = make { $0.session.accessSeen = { false }; $0.session.start() }; state("full-access", screen, ["Allow Full Access", "Tap Keyboards, turn on Allow Full Access, then tap Allow.", "The NepType keyboard needs it to reach the microphone. Your voice and words stay on this device.", "Open Settings", "Continue"]); check("voice_screen_access_label", said("voice-access-continue") == "Continue"); trips = []; tap("voice-settings"); check("voice_screen_access_trip", trips == [.access])
        tap("voice-access-continue"); r.settle(); pass(0.1); check("voice_screen_access_continue", r.session.state == .on)
        (r, screen) = make { $0.library.setLoadCode(-1); $0.session.start(); $0.settle() }; state("failed", screen, ["Voice typing isn’t available right now", "Typing works as usual.", "Try again"])
        (r, screen) = make { $0.schedule.runsBackground = false; $0.session.start() }; state("starting", screen, ["Getting ready…"])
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
        check("card_labels", said("voice-practice-open") == "Practice voice typing" && said("voice-start-open") == "Start voice typing" && find("voice-switch")?.accessibilityLabel == "Voice typing, Beta")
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
            if name == "listening", let line = find("voice-speak") as? UILabel, let off = find("voice-end") as? UIButton, let words = off.titleLabel {
                check("large_screen_line_leads", line.font.pointSize > words.font.pointSize && words.bounds.height < words.font.lineHeight * 1.5)
            }
            if let scroll = find("voice-scroll") as? UIScrollView { check("large_screen_room_" + name, scroll.bounds.height >= 120) }
        }
        window.traitOverrides.remove(UITraitPreferredContentSizeCategory.self)
    }
}
