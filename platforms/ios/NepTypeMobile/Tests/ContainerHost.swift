import SwiftUI
import UIKit

@main
final class ContainerHost: UIResponder, UIApplicationDelegate {
    var window: UIWindow?
    private var checks: [String: Bool] = [:]
    private var controller: WelcomeViewController!
    private var savedClipboard: [[String: Any]] = []
    private let setupSuite = "app.neptype.containerhost.setup"
    private lazy var setupDefaults = UserDefaults(suiteName: setupSuite)!

    func application(_ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: nil, sessionRole: connectingSceneSession.role)
        configuration.delegateClass = ContainerSceneDelegate.self
        return configuration
    }
    /// Called from the scene delegate: iOS 27 terminates apps without UIScene lifecycle.
    func start(in scene: UIWindowScene) {
        let window = UIWindow(windowScene: scene)
        setupDefaults.removePersistentDomain(forName: setupSuite)
        controller = WelcomeViewController(setupDefaults: setupDefaults, keyboardSetup: quietSetup(setupDefaults), openPrompts: false)
        window.rootViewController = controller
        window.makeKeyAndVisible()
        self.window = window
        savedClipboard = UIPasteboard.general.items
        checkAppearance()
        waitFor("first_launch_setup_guide", { self.controller.presentedViewController is KeyboardSetupViewController && self.controller.presentedViewController?.viewIfLoaded?.window != nil }) { self.checkSetupGuide() }
    }
    private func contrast(_ a: UIColor, _ b: UIColor) -> Double {
        func lum(_ c: UIColor) -> Double {
            let v = c.rgba
            func f(_ x: CGFloat) -> Double { let k = Double(x); return k <= 0.03928 ? k / 12.92 : pow((k + 0.055) / 1.055, 2.4) }
            return 0.2126 * f(v.0) + 0.7152 * f(v.1) + 0.0722 * f(v.2)
        }
        let x = lum(a), y = lum(b)
        return (max(x, y) + 0.05) / (min(x, y) + 0.05)
    }

    private func checkAppearance() {
        let suite = "app.neptype.containerhost.appearance"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        let fresh = AppearanceStore(defaults: defaults, hasLegacyDraft: { false })
        checks["appearance_fresh_defaults_to_system"] = fresh.read() == .system && defaults.string(forKey: AppearanceStore.key) == "system"
        let existingDefaults = UserDefaults(suiteName: "app.neptype.containerhost.appearance.existing")!
        existingDefaults.removePersistentDomain(forName: "app.neptype.containerhost.appearance.existing")
        existingDefaults.set(true, forKey: "neptype.oldPreference")
        checks["appearance_existing_keeps_dark"] = AppearanceStore(defaults: existingDefaults, hasLegacyDraft: { false }).read() == .dark
        let draftDefaults = UserDefaults(suiteName: "app.neptype.containerhost.appearance.draft")!
        draftDefaults.removePersistentDomain(forName: "app.neptype.containerhost.appearance.draft")
        checks["appearance_draft_keeps_dark"] = AppearanceStore(defaults: draftDefaults, hasLegacyDraft: { true }).read() == .dark
        fresh.write(.light)
        checks["appearance_persists_choice"] = fresh.read() == .light
        defaults.set("sepia", forKey: AppearanceStore.key)
        checks["appearance_invalid_falls_back"] = fresh.read() == .system
        let light = ThemePalette.light, dark = ThemePalette.dark
        checks["appearance_light_contrast_pairs"] = contrast(light.ink, light.background) >= 4.5
            && contrast(light.muted, light.surface) >= 4.5 && contrast(light.faint, light.background) >= 4.5
            && contrast(light.link, light.surface) >= 4.5 && contrast(light.onAccent, light.accent) >= 4.5
            && contrast(light.emblem, light.crimson) >= 3 && contrast(light.ring, light.background) >= 3
        checks["appearance_dark_contrast_pairs"] = contrast(dark.ink, dark.background) >= 4.5
            && contrast(dark.muted, dark.surface) >= 4.5 && contrast(dark.faint, dark.surface) >= 4.5
            && contrast(dark.link, dark.surface) >= 4.5 && contrast(dark.onAccent, dark.accent) >= 4.5
            && contrast(dark.emblem, dark.crimson) >= 3 && contrast(dark.ring, dark.surface) >= 3
        checks["appearance_dynamic_colors_follow_traits"] = AppTheme.background.resolvedColor(with: UITraitCollection(userInterfaceStyle: .light)) == light.background
            && AppTheme.background.resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark)) == dark.background
        checks["appearance_dim_night_colours"] = dark.crimson == UIColor(hex: 0x7A1129) && dark.emblem == UIColor(hex: 0xF3E4E7)
        checks["appearance_delete_colour"] = MyWordsStyle.delete.resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark))
            == UIColor(red: 1, green: 122/255, blue: 112/255, alpha: 1)
            && MyWordsStyle.delete.resolvedColor(with: UITraitCollection(userInterfaceStyle: .light)) == light.crimson
        checks["appearance_system_tap_flips_resolved"] = AppearancePreference.tapped(resolvedDark: false) == .dark
            && AppearancePreference.tapped(resolvedDark: true) == .light
        var switchToggled = false
        let switchControl = FlagSwitchControl(preference: .system, dark: false) { switchToggled = true }
        switchControl.sendActions(for: .touchUpInside)
        checks["appearance_switch_tap_calls_toggle"] = switchToggled
        checks["appearance_switch_is_toggle"] = switchControl.accessibilityTraits.contains(.toggleButton)
            && switchControl.accessibilityValue == "Off"
        let segmented = AppearanceSegmentedControl(preference: .system, initialDark: false)
        segmented.frame = CGRect(x: 0, y: 0, width: 132, height: 48)
        segmented.layoutIfNeeded()
        checks["appearance_segmented_initial_selected"] = segmented.subviews.count == 3
            && segmented.subviews.enumerated().allSatisfy { $0.element.accessibilityTraits.contains(.selected) == ($0.offset == 1) }
        checks["appearance_segmented_group_labelled"] = segmented.isAccessibilityElement == false
            && segmented.accessibilityLabel == "Appearance" && segmented.accessibilityContainerType == .semanticGroup
        func hasAnimations(_ layer: CALayer) -> Bool {
            if !(layer.animationKeys() ?? []).isEmpty { return true }
            return (layer.sublayers ?? []).contains(where: hasAnimations)
        }
        let ambient = AmbientView(frame: CGRect(x: 0, y: 0, width: 200, height: 300))
        controller.view.addSubview(ambient)
        ambient.layoutIfNeeded()
        checks["appearance_background_is_static"] = !hasAnimations(ambient.layer)
        ambient.removeFromSuperview()
        let demo = SetupDemoView(.globe)
        demo.frame = CGRect(x: 0, y: 0, width: 362, height: 400)
        demo.layoutIfNeeded()
        demo.showStill()
        let stillTexts = descendants(demo).compactMap { ($0 as? UILabel)?.text }
        demo.traitOverrides.userInterfaceStyle = .dark
        demo.updateTraitsIfNeeded()
        demo.layoutIfNeeded()
        checks["appearance_redraws_shown_demo_frame"] = !stillTexts.isEmpty
            && descendants(demo).compactMap { ($0 as? UILabel)?.text } == stillTexts
        defaults.removePersistentDomain(forName: suite)
        existingDefaults.removePersistentDomain(forName: "app.neptype.containerhost.appearance.existing")
        draftDefaults.removePersistentDomain(forName: "app.neptype.containerhost.appearance.draft")
    }

    func checkSetupGuide() {
        let guide = controller.presentedViewController!
        let root = guide.view!
        root.layoutIfNeeded()
        let all = descendants(root)
        let labels = all.compactMap { ($0 as? UILabel)?.text }
        checks["setup_three_steps"] = (1...3).allSatisfy { number in all.contains { $0.accessibilityLabel?.hasPrefix("Step \(number). ") == true } }
        checks["setup_names_the_result"] = labels.contains("Type Nepali in any app") && labels.contains("Come back to NepType")
        checks["setup_full_screen_six_parts"] = guide.modalPresentationStyle == .fullScreen
            && (all.first { $0.accessibilityIdentifier == "keyboard-setup-progress" } as? UIStackView)?.arrangedSubviews.count == 6
        checks["setup_first_page_has_no_already_on"] = !all.contains { $0.accessibilityIdentifier == "keyboard-setup-already-on" }

        checks["setup_first_page_arrows"] = (all.first { $0.accessibilityIdentifier == "keyboard-setup-back" } as? UIButton)?.isEnabled == false
            && (all.first { $0.accessibilityIdentifier == "keyboard-setup-forward" } as? UIButton)?.isEnabled == false
        checks["setup_english_only"] = !labels.contains { $0.unicodeScalars.contains { (0x0900...0x097F).contains($0.value) } }
        let originalFrame = root.frame
        for (width, height) in [(320, 568), (393, 812), (700, 430), (768, 1024)] {
            root.frame = CGRect(x: 0, y: 0, width: width, height: height)
            root.setNeedsLayout(); root.layoutIfNeeded()
            let scroll = all.first { $0.accessibilityIdentifier == "keyboard-setup-scroll" } as! UIScrollView
            let open = all.first { $0.accessibilityIdentifier == "keyboard-setup-settings" } as! UIButton
            let tag = "\(width)x\(height)"
            checks["setup_no_horizontal_overflow_" + tag] = scroll.contentSize.width <= scroll.bounds.width + 1
            let ctaFrame = open.convert(open.bounds, to: root)
            checks["setup_cta_reachable_" + tag] = ctaFrame.minY >= scroll.frame.maxY - 1 && ctaFrame.maxY <= root.bounds.height && open.bounds.height >= 44 && scroll.bounds.height >= 60
        }
        root.frame = originalFrame; root.setNeedsLayout(); root.layoutIfNeeded()
        func shot(_ view: UIView, _ name: String) {
            let image = UIGraphicsImageRenderer(size: view.bounds.size).image { _ in view.drawHierarchy(in: view.bounds, afterScreenUpdates: true) }
            try? image.pngData()?.write(to: URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("neptype-setup-\(name).png"))
        }
        shot(root, "invite")
        // The whole flow, with a fake keyboard count and Settings.
        let suite = "app.neptype.containerhost.flow", flowDefaults = UserDefaults(suiteName: suite)!
        flowDefaults.removePersistentDomain(forName: suite)
        var keyboards = 2, settingsRequests = 0, changes = 0
        let flow = KeyboardSetup(defaults: flowDefaults, activeModes: { keyboards })
        flow.recordBaseline()
        let tapsSuite = "app.neptype.containerhost.taps", tapsDefaults = UserDefaults(suiteName: tapsSuite)!
        tapsDefaults.removePersistentDomain(forName: tapsSuite)
        let taps = KeyTapSettings(defaults: tapsDefaults)
        let guideFlow = KeyboardSetupViewController(setup: flow, keyTaps: taps, openSettings: { settingsRequests += 1 }, onChange: { changes += 1 })
        controller.presentedViewController!.addChild(guideFlow)
        guideFlow.view.frame = root.bounds
        root.addSubview(guideFlow.view)
        guideFlow.didMove(toParent: guide)
        func find(_ id: String) -> UIView? { descendants(guideFlow.view).first { $0.accessibilityIdentifier == id && !$0.isHidden } }
        func tap(_ id: String) { (find(id) as? UIButton)?.sendActions(for: .touchUpInside) }
        func fits(_ name: String) {
            for (width, height) in [(320, 568), (393, 812), (700, 430), (768, 1024)] {
                guideFlow.view.frame = CGRect(x: 0, y: 0, width: width, height: height); guideFlow.view.setNeedsLayout(); guideFlow.view.layoutIfNeeded()
                let scroll = find("keyboard-setup-scroll") as! UIScrollView
                checks["flow_\(name)_no_overflow_\(width)"] = scroll.contentSize.width <= scroll.bounds.width + 1 && scroll.bounds.height >= 60
            }
            guideFlow.view.frame = root.bounds; guideFlow.view.layoutIfNeeded()
        }
        // Where the heading ends and the body starts, and what the page leaves free.
        func titleLabel() -> UILabel { descendants(guideFlow.view).first { $0 is UILabel && $0.accessibilityTraits.contains(.header) } as! UILabel }
        func column() -> UIStackView { titleLabel().superview as! UIStackView }
        func frame(_ view: UIView) -> CGRect { view.convert(view.bounds, to: guideFlow.view) }
        func layout(_ width: CGFloat, _ height: CGFloat) {
            guideFlow.view.frame = CGRect(x: 0, y: 0, width: width, height: height); guideFlow.view.setNeedsLayout(); guideFlow.view.layoutIfNeeded()
        }
        func close(_ a: CGFloat, _ b: CGFloat) -> Bool { abs(a - b) < 1 }
        func gap(_ heading: UIView, _ body: UIView) -> CGFloat { frame(body).minY - frame(heading).maxY }
        func free(_ heading: UIView, _ first: UIView, _ last: UIView) -> CGFloat {
            (find("keyboard-setup-scroll")!.bounds.height - 16) - (frame(heading).maxY - frame(titleLabel()).minY) - (frame(last).maxY - frame(first).minY)
        }
        func step(_ number: Int) -> UIView { descendants(guideFlow.view).first { $0.accessibilityLabel?.hasPrefix("Step \(number). ") == true }! }
        guideFlow.view.layoutIfNeeded()
        let titleTop = frame(titleLabel()).minY
        // All the screen's height goes to the space around the steps, never to the steps.
        layout(393, 640)
        let stepHeights = (1...3).map { step($0).bounds.height }
        layout(393, UIScreen.main.bounds.height)
        checks["balance_keeps_row_heights"] = zip(stepHeights, (1...3).map { step($0).bounds.height }).allSatisfy { close($0, $1) }
        let lastStep = column().arrangedSubviews.last { !$0.subviews.isEmpty }!
        checks["balance_turn_on_page"] = close(gap(titleLabel(), step(1)), min(110, max(24, free(titleLabel(), step(1), lastStep) / 3)))
        layout(root.bounds.width, root.bounds.height)
        checks["setup_title_centred"] = titleLabel().textAlignment == .center && close(frame(titleLabel()).midX, guideFlow.view.bounds.midX)
        checks["setup_does_not_automatically_open_settings"] = settingsRequests == 0
        tap("keyboard-setup-settings")
        checks["setup_settings_requires_explicit_tap"] = settingsRequests == 1
        guideFlow.checkReturn()
        checks["flow_not_seen"] = guideFlow.stage == .notSeen && flow.state == .notOn
        fits("notseen"); shot(root, "notseen")
        checks["flow_long_path_hidden"] = find("keyboard-setup-long-path") == nil
        // As tall as the screen: the buttons never go below it.
        layout(320, UIScreen.main.bounds.height)
        let roomy = UIScreen.main.bounds.height >= 900
        func notSeenDetail() -> UIView { column().arrangedSubviews[1] }
        checks["setup_detail_centred"] = (notSeenDetail() as? UILabel)?.textAlignment == .center
        if roomy { checks["balance_before_long_path"] = close(gap(notSeenDetail(), step(1)), min(110, free(notSeenDetail(), step(1), find("keyboard-setup-help")!) / 3)) }
        let gapBefore = gap(notSeenDetail(), step(1))
        tap("keyboard-setup-help"); guideFlow.view.layoutIfNeeded()
        if roomy { checks["balance_after_long_path"] = gap(notSeenDetail(), step(1)) <= gapBefore
            && close(gap(notSeenDetail(), step(1)), min(110, free(notSeenDetail(), step(1), find("keyboard-setup-long-path")!) / 3)) }
        layout(root.bounds.width, root.bounds.height)
        checks["flow_long_path_shown"] = (find("keyboard-setup-long-path") as? UILabel)?.text?.contains("Settings → General → Keyboard → Keyboards") == true
        // "It's already on" with nothing seen: the person is believed and practice is the check.
        checks["not_seen_offers_already_on"] = find("keyboard-setup-already-on") != nil && find("keyboard-setup-later") != nil
        tap("keyboard-setup-already-on")
        checks["already_on_trusted_when_not_seen"] = guideFlow.stage == .practice && flow.state == .notOn
            && (find("keyboard-setup-forward") as? UIButton)?.isEnabled == false
        tap("keyboard-setup-back")
        tap("keyboard-setup-settings"); keyboards = 3; guideFlow.checkReturn()
        checks["flow_keyboard_seen"] = guideFlow.stage == .practice && flow.state == .on && changes > 0
        checks["practice_only_finish_later"] = find("keyboard-setup-not-listed") == nil && find("keyboard-setup-finish-later") != nil
        checks["keyboard_detected_after_rise"] = flow.keyboardDetected
        fits("practice"); guideFlow.view.layoutIfNeeded()
        let demo = find("keyboard-setup-switch-demo") as? SetupDemoView
        demo?.showStill()
        shot(root, "practice")
        checks["demo_drawn_and_described"] = (demo?.bounds.height ?? 0) >= 150 && demo?.accessibilityLabel?.contains("globe key") == true
        let practiceTexts = descendants(guideFlow.view).compactMap { ($0 as? UILabel)?.text }
        checks["practice_is_two_steps"] = practiceTexts.contains("Try NepType") && practiceTexts.contains("Switch to NepType") && practiceTexts.contains("Type namaste, then space")
        checks["practice_has_no_done_button"] = find("keyboard-setup-demo-finish") == nil && find("keyboard-setup-next") == nil
        checks["practice_next_waits_for_nepali"] = (find("keyboard-setup-forward") as? UIButton)?.isEnabled == false
        // Back to page 1 with the keyboard on: it says so, and Next returns to page 2.
        guideFlow.view.layoutIfNeeded()
        checks["practice_stays_at_top"] = close(gap(titleLabel(), step(1)), 12)
        tap("keyboard-setup-back"); guideFlow.view.layoutIfNeeded()
        let status = descendants(guideFlow.view).first { ($0 as? UILabel)?.text == "Keyboard is on" }!.superview!
        checks["keyboard_is_on_centred"] = close(frame(status).midX, guideFlow.view.bounds.midX) && frame(status).width < frame(column()).width
        checks["first_page_knows_keyboard_is_on"] = guideFlow.stage == .invite && descendants(guideFlow.view).contains { ($0 as? UILabel)?.text == "Keyboard is on" }
            && (find("keyboard-setup-forward") as? UIButton)?.isEnabled == true && find("keyboard-setup-settings") != nil
        tap("keyboard-setup-next")
        checks["first_page_next_returns_to_practice"] = guideFlow.stage == .practice
        let practice = find("keyboard-setup-practice") as! UITextField
        practice.text = "namaste "; practice.sendActions(for: .editingChanged)
        checks["flow_roman_not_accepted"] = flow.state == .on && descendants(guideFlow.view).contains { ($0 as? UILabel)?.text?.contains("another keyboard") == true }
        func changeKeyboard() { NotificationCenter.default.post(name: UITextInputMode.currentInputModeDidChangeNotification, object: nil) }
        // The word is cleared a moment later, so a second guide is left waiting and checked below.
        let otherSuite = "app.neptype.containerhost.other", otherDefaults = UserDefaults(suiteName: otherSuite)!
        otherDefaults.removePersistentDomain(forName: otherSuite)
        let otherSetup = KeyboardSetup(defaults: otherDefaults, activeModes: { 3 }); otherSetup.markOn()
        let otherFlow = KeyboardSetupViewController(setup: otherSetup, openSettings: {})
        otherFlow.loadViewIfNeeded()
        let otherField = descendants(otherFlow.view).first { $0.accessibilityIdentifier == "keyboard-setup-practice" } as! UITextField
        otherField.text = "namaste "; otherField.sendActions(for: .editingChanged)
        checks["practice_shows_other_keyboard_word_first"] = otherField.text == "namaste "
        practice.text = "namaste"; practice.sendActions(for: .editingChanged); changeKeyboard()
        checks["practice_clears_on_keyboard_change"] = practice.text?.isEmpty == true
            && descendants(guideFlow.view).contains { ($0 as? UILabel)?.text == "Once NepType is chosen, type namaste, then space." }
        practice.text = "नमस्ते "; practice.sendActions(for: .editingChanged)
        changeKeyboard()
        checks["practice_keeps_nepali_on_keyboard_change"] = practice.text == "नमस्ते "
        checks["flow_nepali_completes"] = flow.state == .done && !flow.practiceFailed && !flow.resumeEligible
        checks["detected_after_practice"] = flow.keyboardDetected
        keyboards = 2; checks["not_detected_after_removal"] = !flow.keyboardDetected; keyboards = 3
        // Left the guide early, turned the keyboard on later: the usage pages are offered once.
        let lateSuite = "app.neptype.containerhost.late", lateDefaults = UserDefaults(suiteName: lateSuite)!
        lateDefaults.removePersistentDomain(forName: lateSuite)
        var lateKeyboards = 2
        let late = KeyboardSetup(defaults: lateDefaults, activeModes: { lateKeyboards })
        late.recordBaseline()
        checks["tips_not_offered_while_keyboard_off"] = !late.claimTips()
        lateKeyboards = 3
        checks["tips_offered_once_when_turned_on_later"] = late.claimTips() && !late.claimTips()
        lateDefaults.removePersistentDomain(forName: lateSuite)
        checkKeyboardOnBeforeFirstLaunch()
        checkPromptLimits()
        checkReviewLimits()
        // Copy prompt limits and "already on".
        let limitSuite = "app.neptype.containerhost.limits", limitDefaults = UserDefaults(suiteName: limitSuite)!
        limitDefaults.removePersistentDomain(forName: limitSuite)
        var date = Date(timeIntervalSince1970: 1_800_000_000)
        let limits = KeyboardSetup(defaults: limitDefaults, activeModes: { 2 }, now: { date })
        checks["copy_prompt_not_first_copy"] = !limits.shouldPromptAfterCopy()
        checks["copy_prompt_second_copy"] = limits.shouldPromptAfterCopy()
        checks["copy_prompt_once_a_day"] = !limits.shouldPromptAfterCopy()
        var shown = 1
        for _ in 0..<6 { date = date.addingTimeInterval(86_400); if limits.shouldPromptAfterCopy() { shown += 1 } }
        checks["copy_prompt_three_times"] = shown == KeyboardSetup.maximumPrompts
        checks["not_seen_without_change"] = { limits.willOpenSettings(); return !limits.returnedFromSettings() }()
        limits.markOn(); limits.markDone(); limits.markOn()
        checks["state_only_moves_forward"] = limits.state == .done && !limits.shouldPromptAfterCopy()
        let fresh = KeyboardSetup(defaults: limitDefaults); limitDefaults.removePersistentDomain(forName: limitSuite)
        checks["banner_before_closing"] = fresh.showsBanner
        fresh.markClosed(); checks["banner_kept_after_closing"] = fresh.showsBanner && fresh.state == .notOn
        fresh.markOn(); checks["banner_kept_until_chosen"] = fresh.showsBanner
        fresh.markDone(); checks["banner_hidden_when_done"] = !fresh.showsBanner
        limitDefaults.removePersistentDomain(forName: limitSuite)
        waitFor("flow_moves_on_by_itself", { guideFlow.stage == .modes }) {
            self.checks["practice_clears_other_keyboard_word"] = otherField.text?.isEmpty == true && otherFlow.stage == .practice && otherSetup.state == .on
            otherDefaults.removePersistentDomain(forName: otherSuite)
            // Pages 3 to 6: how to use the keyboard. Nothing has to be done to move on.
            func texts() -> [String] { self.descendants(guideFlow.view).compactMap { ($0 as? UILabel)?.text } }
            func page(_ name: String, _ stage: KeyboardSetupViewController.Stage, _ title: String) {
                (find("keyboard-setup-tip-demo") as? SetupDemoView)?.showStill()
                self.checks["tip_\(name)"] = guideFlow.stage == stage && texts().contains(title)
                    && (find("keyboard-setup-back") as? UIButton)?.isEnabled == true && (find("keyboard-setup-forward") as? UIButton)?.isEnabled == true
                fits("tip_" + name)
                self.checks["title_stays_put_" + name] = close(frame(titleLabel()).minY, titleTop) && close(frame(titleLabel()).midX, guideFlow.view.bounds.midX)
                shot(root, "tip-" + name)
            }
            page("modes", .modes, "Three ways to type")
            self.checks["tip_modes_explains_each"] = ["Nepali, but English words stay English", "Every word in Nepali letters", "Plain English, nothing is changed"].allSatisfy(texts().contains)
            tap("keyboard-setup-next"); page("choices", .choices, "See more choices")
            tap("keyboard-setup-forward"); page("report", .report, "Wrong word? Tell us")
            self.checks["tip_report_uses_keyboard_wording"] = (find("keyboard-setup-tip-demo") as? SetupDemoView)?.accessibilityLabel?.contains("NepType opens your report ready to send") == true
            // One page at exact amounts of free space, growing and shrinking. The buttons never
            // go below the real screen, so the space that a short phone cannot have is left out.
            let tall = UIScreen.main.bounds.height >= 900
            let buttonHeight = find("keyboard-setup-next")!.bounds.height
            func demo() -> UIView { find("keyboard-setup-tip-demo")! }
            for (space, expected) in [(240, 80), (360, 110), (30, 24), (20, 20), (240, 80)] as [(CGFloat, CGFloat)] where tall || space < 100 {
                // The safe area changes with the height, so settle on it in a few steps.
                var height: CGFloat = 700
                for _ in 0..<5 { layout(320, height); height += space - free(titleLabel(), demo(), demo()) }
                self.checks["balance_\(Int(space))_free"] = close(free(titleLabel(), demo(), demo()), space) && close(gap(titleLabel(), demo()), expected)
                    && close(find("keyboard-setup-next")!.bounds.height, buttonHeight)
            }
            guideFlow.traitOverrides.preferredContentSizeCategory = .accessibilityExtraLarge
            layout(320, 420)
            let small = find("keyboard-setup-scroll") as! UIScrollView
            self.checks["balance_too_small_scrolls"] = close(gap(titleLabel(), demo()), 16) && small.contentSize.height > small.bounds.height && small.contentOffset.y == 0
                && titleLabel().bounds.height >= titleLabel().sizeThatFits(CGSize(width: titleLabel().bounds.width, height: .greatestFiniteMagnitude)).height - 1
                && frame(find("keyboard-setup-next")!).maxY <= 420
            guideFlow.traitOverrides.remove(UITraitPreferredContentSizeCategory.self)
            layout(root.bounds.width, root.bounds.height)
            self.checks["tips_not_seen_before_last_page"] = !flow.tipsSeen
            tap("keyboard-setup-next"); page("privacy", .privacy, "Free, open source and private")
            self.checks["tip_privacy_promise"] = texts().contains("Words you type never leave your device.") && flow.tipsSeen && !flow.claimTips()
            self.checks["tip_privacy_has_appearance_card"] = self.descendants(guideFlow.view).contains { $0 is AppearanceCardView }
            tap("keyboard-setup-back")
            self.checks["tips_back_arrow"] = guideFlow.stage == .report
            tap("keyboard-setup-forward")
            // Haptics: one optional step, never opened on its own, and offered once.
            let before = settingsRequests
            tap("keyboard-setup-finish")
            self.checks["key_taps_offered_last"] = guideFlow.stage == .keyTaps && find("keyboard-setup-key-taps-skip") != nil
            self.checks["key_taps_text"] = self.descendants(find("keyboard-setup-scroll")!).compactMap { ($0 as? UILabel)?.text }
                == ["Haptic feedback", "Optional. Tap Keyboards, turn on Allow Full Access, then tap Allow.", "Words you type never leave your device, even with Full Access on."]
            let recording = find("keyboard-setup-key-taps-demo") as? UIImageView
            let spoken = recording?.accessibilityLabel ?? ""
            self.checks["key_taps_shows_recording"] = recording?.image != nil && ["Keyboards", "Allow Full Access", "tap Allow."].allSatisfy(spoken.contains)
            guideFlow.view.layoutIfNeeded()
            self.checks["key_taps_stays_at_top"] = close(gap(column().arrangedSubviews[1], column().arrangedSubviews[2]), 16)
            self.checkKeyTapsFit(guideFlow)
            fits("keytaps"); shot(root, "keytaps")
            self.checks["key_taps_settings_needs_tap"] = settingsRequests == before && taps.access == .off
            tap("keyboard-setup-key-taps-settings")
            self.checks["key_taps_opens_settings"] = settingsRequests == before + 1 && taps.access == .waiting
            self.checks["key_taps_offered_once"] = !flow.claimKeyTapsOffer()
            self.checkKeyTapsRow(taps)
            tapsDefaults.removePersistentDomain(forName: tapsSuite)
            guideFlow.willMove(toParent: nil); guideFlow.view.removeFromSuperview(); guideFlow.removeFromParent()
            flowDefaults.removePersistentDomain(forName: suite)
            self.checkRecording(in: root) {
                self.checkKeyTapsClosing(openingSettings: false) { self.checkKeyTapsClosing(openingSettings: true) { self.checkDismissal(all) } }
            }
        }
    }
    /// The haptics page shows everything at once on phones from the iPhone SE up, and scrolls where it can't.
    func checkKeyTapsFit(_ page: KeyboardSetupViewController) {
        let original = page.view.frame
        func part<T: UIView>(_ id: String) -> T { descendants(page.view).first { $0.accessibilityIdentifier == id } as! T }
        let scroll: UIScrollView = part("keyboard-setup-scroll")
        let cases: [(Int, Int, UIContentSizeCategory, Bool?)] = [(375, 667, .large, false), (402, 874, .large, false), (320, 568, .large, nil),
                                                                 (667, 375, .large, true), (375, 667, .accessibilityExtraExtraExtraLarge, true)]
        // A page taller than the simulator's own window gets the wrong safe area.
        for (width, height, size, scrolls) in cases where CGFloat(height) <= original.height {
            page.traitOverrides.preferredContentSizeCategory = size
            page.view.frame = CGRect(x: 0, y: 0, width: width, height: height)
            page.updateTraitsIfNeeded(); page.view.setNeedsLayout(); page.view.layoutIfNeeded()
            let tag = "\(width)x\(height)" + (size == .large ? "" : "_large_text")
            if let scrolls { checks["key_taps_scrolls_only_when_needed_" + tag] = (scroll.contentSize.height > scroll.bounds.height + 1) == scrolls }
            let last = descendants(scroll).compactMap { $0 as? UILabel }.last!
            checks["key_taps_all_text_reachable_" + tag] = last.convert(last.bounds, to: scroll).maxY <= scroll.contentSize.height && scroll.contentSize.width <= scroll.bounds.width + 1
            checks["key_taps_buttons_visible_" + tag] = ["keyboard-setup-key-taps-settings", "keyboard-setup-key-taps-skip"].allSatisfy { id in
                let button: UIButton = part(id)
                return button.bounds.height >= 44 && page.view.bounds.contains(button.convert(button.bounds, to: page.view))
            }
        }
        page.traitOverrides.remove(UITraitPreferredContentSizeCategory.self)
        page.view.frame = original; page.updateTraitsIfNeeded(); page.view.layoutIfNeeded()
    }
    /// The recording moves, holds the still with Reduce Motion on, and follows a change of the setting.
    func checkRecording(in root: UIView, then next: @escaping () -> Void) {
        var reduced = false
        let recording = SettingsRecordingView(reduceMotion: { reduced }), still = SettingsRecordingView(reduceMotion: { true }).image?.pngData()
        func picture() -> Data? { recording.image?.pngData() }
        func change(_ on: Bool) { reduced = on; NotificationCenter.default.post(name: UIAccessibility.reduceMotionStatusDidChangeNotification, object: nil) }
        root.addSubview(recording)
        waitFor("recording_starts", { picture() != still }) {
            let first = picture()
            self.waitFor("recording_moves", { picture() != first && picture() != still }) {
                change(true)
                self.checks["recording_stops_for_reduce_motion"] = still != nil && picture() == still
                DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                    self.checks["recording_stays_still_for_reduce_motion"] = picture() == still
                    change(false)
                    self.waitFor("recording_plays_again", { picture() != still }) { recording.removeFromSuperview(); next() }
                }
            }
        }
    }
    /// Both ways off the haptics page: Not now, and Open Settings followed by Done.
    func checkKeyTapsClosing(openingSettings: Bool, then next: @escaping () -> Void) {
        let suite = "app.neptype.containerhost.taps.closing", defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        var opened = 0
        let name = openingSettings ? "done" : "not_now", presenter = controller.presentedViewController!
        let page = KeyboardSetupViewController(setup: quietSetup(defaults), keyTaps: KeyTapSettings(defaults: defaults), start: .keyTaps, openSettings: { opened += 1 })
        presenter.present(page, animated: false) {
            func button(_ id: String) -> UIButton { self.descendants(page.view).first { $0.accessibilityIdentifier == id } as! UIButton }
            let skip = button("keyboard-setup-key-taps-skip")
            if openingSettings { button("keyboard-setup-key-taps-settings").sendActions(for: .touchUpInside) }
            self.checks["key_taps_\(name)_title"] = skip.configuration?.title == (openingSettings ? "Done" : "Not now")
            skip.sendActions(for: .touchUpInside)
            self.waitFor("key_taps_\(name)_closes", { presenter.presentedViewController == nil }) {
                self.checks["key_taps_\(name)_settings_count"] = opened == (openingSettings ? 1 : 0)
                defaults.removePersistentDomain(forName: suite)
                next()
            }
        }
    }
    func checkKeyTapsRow(_ taps: KeyTapSettings) {
        var asked = 0
        let row = KeyTapsRow(settings: taps) { asked += 1 }
        let toggle = descendants(row).compactMap { $0 as? UISwitch }.first!
        func status() -> String { descendants(row).compactMap { $0 as? UILabel }.first { $0.accessibilityIdentifier == "key-taps-status" }?.text ?? "" }
        func set(_ on: Bool) { toggle.isOn = on; toggle.sendActions(for: .valueChanged) }
        checks["key_taps_waiting_status"] = status().contains("open the NepType keyboard once")
        taps.noteFullAccess(); row.refresh()
        checks["key_taps_on_after_keyboard_note"] = toggle.isOn && status().isEmpty
        set(false); checks["key_taps_switch_off"] = !taps.isEnabled
        set(true); checks["key_taps_switch_on_without_asking"] = taps.isEnabled && asked == 0
        taps.settingsOpened(); checks["key_taps_rechecked_after_settings"] = taps.access == .waiting
        let suite = "app.neptype.containerhost.taps.off", defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        let off = KeyTapsRow(settings: KeyTapSettings(defaults: defaults)) { asked += 1 }
        let offToggle = descendants(off).compactMap { $0 as? UISwitch }.first!
        checks["key_taps_off_without_access"] = !offToggle.isOn
        offToggle.isOn = true; offToggle.sendActions(for: .valueChanged)
        checks["key_taps_asks_for_access"] = asked == 1
        off.refresh(); checks["key_taps_not_now_turns_back_off"] = !offToggle.isOn
        defaults.removePersistentDomain(forName: suite)
    }
    /// When the rating prompt may be requested: counts, spacing, versions and stops.
    func checkReviewLimits() {
        let suite = "app.neptype.containerhost.review", defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        var date = Date(timeIntervalSince1970: 1_800_000_000)
        func wait(_ days: Double) { date = date.addingTimeInterval(days * 86_400) }
        func request(_ version: String) -> ReviewRequest { ReviewRequest(defaults: defaults, version: version, now: { date }) }
        func restart() { defaults.removePersistentDomain(forName: suite) }
        restart()
        let first = request("1")
        first.recordSuccess(); checks["review_not_after_first_success"] = !first.claim(visits: 5)
        first.recordSuccess(); checks["review_not_on_first_visit"] = !first.claim(visits: 1)
        checks["review_after_second_success"] = first.claim(visits: 2)
        first.recordSuccess(); wait(119)
        checks["review_waits_120_days"] = !request("2").claim(visits: 9)
        wait(1)
        checks["review_once_per_version"] = !request("1").claim(visits: 9)
        checks["review_again_after_update"] = request("2").claim(visits: 9)
        wait(120)
        checks["review_needs_new_success"] = !request("3").claim(visits: 9)
        request("3").recordSuccess()
        checks["review_third_time"] = request("3").claim(visits: 9)
        wait(400); request("4").recordSuccess()
        checks["review_three_times_at_most"] = !request("4").claim(visits: 9)
        restart()
        let stopped = request("1")
        stopped.recordSuccess(); stopped.recordSuccess(); stopped.recordProblem(); wait(29)
        checks["review_quiet_after_problem"] = !stopped.claim(visits: 9)
        wait(1); checks["review_after_problem_pause"] = stopped.claim(visits: 9)
        restart()
        let rated = request("1")
        rated.recordSuccess(); rated.recordSuccess(); rated.recordStoreOpened()
        checks["review_stops_after_rating_link"] = !rated.claim(visits: 9)
        restart()
        defaults.set(true, forKey: "neptype.keyboardSetup.reviewRequested")
        let upgraded = request("1")
        upgraded.recordSuccess(); upgraded.recordSuccess()
        checks["review_counts_old_setup_request"] = !upgraded.claim(visits: 9)
        wait(120); checks["review_after_old_setup_request"] = request("1").claim(visits: 9)
        checks["review_link_writes_review"] = ReviewRequest.storeURL.absoluteString == "https://apps.apple.com/app/id6829130224?action=write-review"
    }
    /// The typing pad's side: only after the text was used, once things are quiet.
    func checkReviewMoments(then next: @escaping () -> Void) {
        let suite = "app.neptype.containerhost.moments", defaults = UserDefaults(suiteName: suite)!
        let original = controller!
        var reviews = 0
        func pad(keyboardOn: Bool) {
            defaults.removePersistentDomain(forName: suite)
            defaults.set(true, forKey: "neptype.keyboardSetupPresented.v2")
            let setup = KeyboardSetup(defaults: defaults, activeModes: { 2 })
            if keyboardOn { setup.markOn(); setup.markDone() }
            setup.registerOpen()
            controller = WelcomeViewController(setupDefaults: defaults, keyboardSetup: setup, openPrompts: false,
                                               reviewDelay: 0.2, showReviewPrompt: { _ in reviews += 1 })
            window?.rootViewController = controller
        }
        func leave() { NotificationCenter.default.post(name: UIApplication.didEnterBackgroundNotification, object: nil) }
        func comeBack() { NotificationCenter.default.post(name: UIApplication.willEnterForegroundNotification, object: nil) }
        func copy(_ text: String, _ output: String, then next: @escaping () -> Void) {
            write(text)
            waitFor("review_pad_\(text)", { self.field("nepali-output")?.text == output && self.button("copy-output")?.isEnabled == true }) {
                self.button("copy-output")?.sendActions(for: .touchUpInside); next()
            }
        }
        func settled(_ name: String, _ expected: Int, then next: @escaping () -> Void) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { self.checks[name] = reviews == expected; next() }
        }
        func checkShare() {
            pad(keyboardOn: true)
            waitFor("review_pad_for_share", { self.controller.viewIfLoaded?.window != nil && defaults.integer(forKey: "neptype.app.opens") == 2 }) {
                copy("ma", "म") {
                    self.write("namaste"); self.controller.shareFinished(completed: true)
                    settled("review_after_finished_share", 2) {
                        defaults.removePersistentDomain(forName: suite)
                        self.controller = original
                        self.window?.rootViewController = original
                        next()
                    }
                }
            }
        }
        pad(keyboardOn: true)
        waitFor("review_pad_second_visit", { self.controller.viewIfLoaded?.window != nil && defaults.integer(forKey: "neptype.app.opens") == 2 }) {
            copy("ma", "म") {
                self.button("copy-output")?.sendActions(for: .touchUpInside)
                leave(); comeBack()
                settled("review_same_text_counts_once", 0) {
                    copy("namaste", "नमस्ते") {
                        settled("review_not_while_still_in_app", 0) {
                            leave(); comeBack(); self.write("namaste ma")
                            settled("review_not_while_typing", 0) {
                                self.controller.shareFinished(completed: false)
                                settled("review_not_after_cancelled_share", 0) {
                                    copy("namaste", "नमस्ते") {
                                        leave(); comeBack()
                                        settled("review_after_coming_back", 1) {
                                            self.write("ma"); self.controller.shareFinished(completed: true)
                                            settled("review_not_twice", 1) {
                                                pad(keyboardOn: false)
                                                self.waitFor("review_pad_keyboard_off", { self.controller.viewIfLoaded?.window != nil && defaults.integer(forKey: "neptype.app.opens") == 2 }) {
                                                    copy("ma", "म") { copy("namaste", "नमस्ते") {
                                                        self.checks["review_other_prompt_is_showing"] = self.view("copy-prompt") != nil
                                                        self.button("copy-prompt-not-now")?.sendActions(for: .touchUpInside)
                                                        leave(); comeBack()
                                                        settled("review_not_with_another_prompt", 1, then: checkShare)
                                                    } }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    /// Resume and survey limits, detection baselines and the survey sheet.
    /// The simulator's own keyboards must not decide what the host sees.
    func quietSetup(_ defaults: UserDefaults) -> KeyboardSetup {
        KeyboardSetup(defaults: defaults, activeModes: { 2 })
    }

    /// With NepType off and the keyboard count unchanged, the first-launch guide starts
    /// on turning it on and stays there when the app comes back to the front.
    func checkKeyboardOnBeforeFirstLaunch() {
        let suite = "app.neptype.containerhost.preon", defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        let off = KeyboardSetup(defaults: defaults, activeModes: { 3 })
        off.recordBaseline()
        let offGuide = KeyboardSetupViewController(setup: off, start: .invite, openSettings: {})
        checks["first_launch_starts_on_turn_on_page"] = offGuide.stage == .invite && off.state == .notOn
        offGuide.checkQuietly()
        checks["first_launch_quiet_check_stays_on_turn_on_page"] = offGuide.stage == .invite && !off.keyboardDetected
        defaults.removePersistentDomain(forName: suite)

        // Turned on from the Settings app after the app already marked it on.
        var count = 3
        let direct = KeyboardSetup(defaults: defaults, activeModes: { count })
        direct.recordBaseline()
        let directGuide = KeyboardSetupViewController(setup: direct, start: .invite, openSettings: {})
        count = 4
        _ = direct.returnedFromSettings()
        directGuide.checkQuietly()
        checks["turned_on_in_settings_moves_to_practice"] = directGuide.stage == .practice && direct.state == .on
        defaults.removePersistentDomain(forName: suite)

        // Build 17 left "on" with a count taken while NepType was off.
        let falseOn = KeyboardSetup(defaults: defaults, activeModes: { 3 })
        falseOn.recordBaseline()
        defaults.set("on", forKey: "neptype.keyboardSetup.state")
        defaults.set(3, forKey: "neptype.keyboardSetup.modesWhileOn")
        falseOn.repairFalseOn()
        checks["false_on_repaired"] = falseOn.state == .notOn && !falseOn.keyboardDetected
            && KeyboardSetupViewController(setup: falseOn, openSettings: {}).stage == .invite
        defaults.set("on", forKey: "neptype.keyboardSetup.state")
        falseOn.repairFalseOn()
        checks["false_on_repair_runs_once"] = falseOn.state == .on
        defaults.removePersistentDomain(forName: suite)

        var real = 3
        let reallyOn = KeyboardSetup(defaults: defaults, activeModes: { real })
        reallyOn.recordBaseline()
        real = 4
        _ = reallyOn.keyboardDetected
        reallyOn.repairFalseOn()
        checks["really_on_found_again_after_repair"] = reallyOn.state == .notOn && reallyOn.keyboardDetected && reallyOn.state == .on
        defaults.removePersistentDomain(forName: suite)

        let done = KeyboardSetup(defaults: defaults, activeModes: { 3 })
        done.markDone()
        done.repairFalseOn()
        checks["false_on_repair_keeps_done"] = done.state == .done
        defaults.removePersistentDomain(forName: suite)
    }

    /// iOS ends the app when Allow Full Access is changed, so the guide's trip to Settings
    /// is finished by the next launch: a new controller over the same defaults.
    func checkInterruptedTrip(then next: @escaping () -> Void) {
        let suite = "app.neptype.containerhost.trip", defaults = UserDefaults(suiteName: suite)!
        let eventSuite = "app.neptype.containerhost.trip.events", eventDefaults = UserDefaults(suiteName: eventSuite)!
        let original = controller!, originalAnalytics = AppAnalytics.shared
        var keyboards = 2, seen = 0
        AppAnalytics.shared = AppAnalytics(defaults: eventDefaults, keyboardDays: KeyboardDays(defaults: eventDefaults)) { event, _, _ in
            if event == AppAnalytics.Event.setupKeyboardSeen.rawValue { seen += 1 }
        }
        func setup() -> KeyboardSetup { KeyboardSetup(defaults: defaults, activeModes: { keyboards }) }
        func restart() {
            defaults.removePersistentDomain(forName: suite)
            defaults.set(true, forKey: "neptype.keyboardSetupPresented.v2")
            defaults.set(true, forKey: "neptype.acquisitionSurvey.shown")
            keyboards = 2; seen = 0
            setup().recordBaseline()
        }
        func tap(_ id: String, in guide: UIViewController) {
            (descendants(guide.view).first { $0.accessibilityIdentifier == id } as? UIButton)?.sendActions(for: .touchUpInside)
        }
        /// Page 1's Open Settings button, in a guide that never sees the return unless asked to.
        @discardableResult func leaveForSettings() -> KeyboardSetupViewController {
            let guide = KeyboardSetupViewController(setup: setup(), start: .invite, openSettings: {})
            guide.loadViewIfNeeded()
            tap("keyboard-setup-settings", in: guide)
            return guide
        }
        func launch() {
            controller = WelcomeViewController(setupDefaults: defaults, keyboardSetup: setup())
            window?.rootViewController = controller
        }
        func launchToGuide(_ name: String, then next: @escaping (KeyboardSetupViewController) -> Void) {
            launch()
            waitFor(name, { self.controller.presentedViewController is KeyboardSetupViewController && self.controller.presentedViewController?.isBeingPresented == false }) {
                next(self.controller.presentedViewController as! KeyboardSetupViewController)
            }
        }
        func done() {
            for (name, store) in [(suite, defaults), (eventSuite, eventDefaults)] { store.removePersistentDomain(forName: name) }
            AppAnalytics.shared = originalAnalytics
            controller = original
            window?.rootViewController = original
            next()
        }

        restart(); leaveForSettings()
        let off = setup()
        let claimedWhileOff = off.claimInterruptedTrip()
        keyboards = 3
        checks["interrupted_trip_with_keyboard_off_is_forgotten"] = !claimedWhileOff && !off.claimInterruptedTrip()

        restart(); leaveForSettings(); keyboards = 3
        launchToGuide("interrupted_trip_opens_guide") { guide in
            self.checks["interrupted_trip_opens_practice"] = guide.stage == .practice
            self.checks["interrupted_trip_seen_once"] = seen == 1
            tap("keyboard-setup-back", in: guide)
            guide.checkQuietly()
            self.checks["known_keyboard_not_counted_again"] = guide.stage == .practice && seen == 1
            guide.dismiss(animated: false) {
                // The one-time opening is used up, and an unfinished practice would bring the resume alert.
                leaveForSettings()
                launchToGuide("second_interrupted_trip_opens_guide") { guide in
                    self.checks["second_interrupted_trip_opens_practice"] = guide.stage == .practice && seen == 2
                    guide.dismiss(animated: false, completion: normalReturn)
                }
            }
        }
        func normalReturn() {
            restart()
            let guide = leaveForSettings()
            keyboards = 3
            guide.checkReturn()
            launchToGuide("launch_after_normal_return") { guide in
                self.checks["normal_return_seen_once"] = seen == 1
                guide.dismiss(animated: false, completion: turnedOnLater)
            }
        }
        func turnedOnLater() {
            restart(); setup().markClosed(); keyboards = 3
            launchToGuide("turned_on_later_opens_guide") { guide in
                self.checks["turned_on_later_opens_practice"] = guide.stage == .practice && seen == 0
                guide.dismiss(animated: false, completion: usagePagesLeft)
            }
        }
        func usagePagesLeft() {
            restart(); keyboards = 3
            _ = setup().claimTips() // the one-time opening is used up
            setup().markDone(); leaveForSettings()
            launchToGuide("trip_before_usage_pages_opens_guide") { guide in
                self.checks["trip_before_usage_pages_opens_modes"] = guide.stage == .modes && seen == 1
                guide.dismiss(animated: false, completion: everythingSeen)
            }
        }
        func everythingSeen() {
            restart(); keyboards = 3
            setup().markDone(); setup().markTipsSeen(); leaveForSettings()
            launch()
            waitFor("finished_setup_trip_counted", { seen == 1 }) {
                self.checks["finished_setup_stays_closed"] = self.controller.presentedViewController == nil
                done()
            }
        }
    }

    func checkPromptLimits() {
        let suite = "app.neptype.containerhost.prompts", defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        defer { defaults.removePersistentDomain(forName: suite) }
        var date = Date(timeIntervalSince1970: 1_800_000_000), keyboards = 4
        let setup = KeyboardSetup(defaults: defaults, activeModes: { keyboards }, now: { date })
        setup.recordBaseline(); setup.registerOpen()
        checks["prompts_not_on_first_open"] = !setup.claimResumeOffer() && !setup.claimSurvey()
        checks["not_detected_at_baseline"] = !setup.keyboardDetected
        setup.registerOpen()
        checks["resume_on_second_open"] = setup.claimResumeOffer()
        checks["resume_once_per_day"] = !setup.claimResumeOffer()
        var offers = 1
        for _ in 0..<6 { date = date.addingTimeInterval(86_400); setup.registerOpen(); if setup.claimResumeOffer() { offers += 1 } }
        checks["resume_three_times"] = offers == KeyboardSetup.maximumResumeOffers
        checks["survey_once"] = setup.claimSurvey() && !setup.claimSurvey()
        let closed = KeyboardSetup(defaults: defaults, activeModes: { keyboards }, now: { date })
        defaults.removePersistentDomain(forName: suite)
        closed.recordBaseline(); closed.registerOpen(); closed.registerOpen(); closed.markClosed()
        checks["resume_respects_close"] = !closed.claimResumeOffer()
        closed.markPracticeFailed()
        checks["resume_after_failed_practice"] = closed.claimResumeOffer()
        keyboards = 5
        checks["detected_above_first_launch_count"] = closed.keyboardDetected && closed.state == .on
        closed.markDone()
        checks["survey_after_done"] = closed.claimSurvey() && !closed.claimResumeOffer()
        // Setup finished on an earlier version: today's count is the "on" count.
        defaults.removePersistentDomain(forName: suite)
        defaults.set("done", forKey: "neptype.keyboardSetup.state")
        checks["upgrade_done_detected"] = closed.keyboardDetected
        var answers: [AppAnalytics.AcquisitionSource] = []
        let survey = AcquisitionSurveyViewController(onAnswer: { answers.append($0) })
        survey.view.frame = CGRect(x: 0, y: 0, width: 320, height: 420)
        survey.view.layoutIfNeeded()
        let options = descendants(survey.view).compactMap { $0 as? UIButton }.filter { $0.accessibilityIdentifier?.hasPrefix("acquisition-") == true && $0.accessibilityIdentifier != "acquisition-skip" }
        checks["survey_nine_options"] = options.count == 9 && options.contains { $0.accessibilityIdentifier == "acquisition-x" } && options.allSatisfy { $0.bounds.height >= 44 && $0.bounds.width >= 100 }
        checks["survey_skippable"] = descendants(survey.view).contains { $0.accessibilityIdentifier == "acquisition-skip" }
        checks["survey_english_only"] = !descendants(survey.view).compactMap { ($0 as? UILabel)?.text }.contains { $0.unicodeScalars.contains { (0x0900...0x097F).contains($0.value) } }
        options.first { $0.accessibilityIdentifier == "acquisition-tiktok" }?.sendActions(for: .touchUpInside)
        checks["survey_sends_enum"] = answers == [.tiktok]
    }
    func checkDismissal(_ all: [UIView]) {
        // No close button and no swipe: Later is the way out of the first page.
        checks["setup_later_is_the_only_way_out"] = !all.contains { $0.accessibilityIdentifier == "keyboard-setup-done" }
        let later = all.first { $0.accessibilityIdentifier == "keyboard-setup-later" } as! UIButton
        later.sendActions(for: .touchUpInside)
        waitFor("setup_can_be_dismissed", { self.controller.presentedViewController == nil }) {
            self.controller = WelcomeViewController(setupDefaults: self.setupDefaults, keyboardSetup: self.quietSetup(self.setupDefaults), openPrompts: false)
            self.window?.rootViewController = self.controller
            self.waitFor("initial_local_conversion", { self.field("nepali-output")?.text == "" && true }) {
                self.controller.viewDidAppear(false)
                self.checks["setup_only_once_across_controllers"] = self.controller.presentedViewController == nil
                self.checks["setup_banner_kept_after_closing"] = self.view("keyboard-setup-banner")?.isHidden == false
                let padRoot = self.controller.view!
                padRoot.layoutIfNeeded()
                if let link = self.button("keyboard-setup-link"), let roman = self.field("roman-input"), let stack = self.view("document-stack") {
                    let linkFrame = link.convert(link.bounds, to: padRoot)
                    let romanFrame = roman.convert(roman.bounds, to: padRoot)
                    self.checks["setup_button_above_roman_box"] = link.isDescendant(of: stack) && linkFrame.maxY <= romanFrame.minY
                        && romanFrame.minY - linkFrame.maxY < 60 && abs(linkFrame.midX - romanFrame.midX) < 1
                    self.checks["setup_button_small_with_full_touch_area"] = linkFrame.height >= 44 && linkFrame.height < 50
                        && link.configuration?.background.backgroundInsets.top == 7
                } else {
                    self.checks["setup_button_above_roman_box"] = false
                }
                self.button("typing-help")?.sendActions(for: .touchUpInside)
                self.waitFor("settings_open_for_setup", { self.controller.presentedViewController?.viewIfLoaded?.window != nil }) {
                let help = self.controller.presentedViewController!
                let setUp = self.descendants(help.view).first { $0.accessibilityIdentifier == "help-keyboard-setup" } as? UIButton
                setUp?.sendActions(for: .touchUpInside)
                self.waitFor("settings_reopen_guide", { self.controller.presentedViewController is KeyboardSetupViewController }) {
                    self.controller.presentedViewController?.dismiss(animated: false) { self.checkReviewMoments { self.checkInterruptedTrip { self.checkTyping() } } }
                }
                }
            }
        }
    }
    func descendants(_ view: UIView) -> [UIView] { [view] + view.subviews.flatMap(descendants) }
    func view(_ id: String) -> UIView? { descendants(controller.view).first { $0.accessibilityIdentifier == id } }
    func field(_ id: String) -> UITextView? { descendants(controller.view).first { $0.accessibilityIdentifier == id } as? UITextView }
    func button(_ id: String) -> UIButton? { descendants(controller.view).first { $0.accessibilityIdentifier == id } as? UIButton }
    func waitFor(_ name: String, _ condition: @escaping () -> Bool, then next: @escaping () -> Void) {
        let deadline = Date().addingTimeInterval(12)
        func poll() {
            if condition() { self.checks[name] = true; next(); return }
            if Date() >= deadline { self.checks[name] = false; self.finish(); return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.03, execute: poll)
        }
        DispatchQueue.main.async(execute: poll)
    }
    func write(_ text: String) {
        guard let source = field("roman-input") else { return }
        source.text = text
        source.selectedRange = NSRange(location: (text as NSString).length, length: 0)
        controller.textViewDidChange(source)
    }
    func checkTyping() {
        let root = controller.view!
        checks["initial_input_is_empty"] = field("roman-input")?.text.isEmpty == true
        field("roman-input")?.becomeFirstResponder()
        checks["focus_does_not_insert_sample"] = field("roman-input")?.text.isEmpty == true
        field("roman-input")?.resignFirstResponder()
        let appearanceSwitch = descendants(root).compactMap { $0 as? FlagSwitchControl }.first
        checks["appearance_switch_in_toolbar"] = appearanceSwitch != nil && appearanceSwitch?.accessibilityLabel?.contains("Dark theme") == true
            && (appearanceSwitch?.bounds.width ?? 0) >= 44 && (appearanceSwitch?.bounds.height ?? 0) >= 44
        // Changing appearance updates dynamic colours in place: draft, selection and undo history survive.
        if let source = field("roman-input"), let appearanceSwitch {
            let originalPreference = AppearanceManager.shared.preference
            source.becomeFirstResponder()
            source.undoManager?.removeAllActions()
            source.insertText("pani ")
            let typed = source.text
            let caret = source.selectedRange
            let rendered = field("nepali-output")?.text
            var keepsDraft = true, keepsUndo = true, followsManager = true
            for next in [AppearancePreference.dark, .light] {
                AppearanceManager.shared.store.write(next)
                AppearanceManager.shared.apply(to: controller.view.window)
                controller.view.layoutIfNeeded()
                keepsDraft = keepsDraft && source.text == typed && source.selectedRange == caret && field("nepali-output")?.text == rendered
                keepsUndo = keepsUndo && source.undoManager?.canUndo == true && source.text == typed && source.selectedRange == caret
                followsManager = followsManager && appearanceSwitch.preference == next
            }
            checks["appearance_keeps_draft_and_caret"] = keepsDraft
            checks["appearance_keeps_undo_history"] = keepsUndo
            checks["appearance_switch_follows_manager"] = followsManager
            AppearanceManager.shared.store.write(originalPreference)
            AppearanceManager.shared.apply(to: controller.view.window)
            controller.view.layoutIfNeeded()
            write("")
        }
        checks["themed_background_dynamic"] = AppTheme.background.resolvedColor(with: UITraitCollection(userInterfaceStyle: .light)) == ThemePalette.light.background
            && AppTheme.background.resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark)) == ThemePalette.dark.background
        checks["separate_source_and_result"] = field("roman-input")?.isEditable == true && field("nepali-output")?.isEditable == false
        // Icon-only: no visible title, but each keeps its VoiceOver label.
        checks["copy_share_labelled"] = button("copy-output")?.accessibilityLabel == "Copy text" && button("copy-output")?.configuration?.title == nil
            && button("share-output")?.accessibilityLabel == "Share output" && button("share-output")?.configuration?.title == nil
        let labels = descendants(root).compactMap { ($0 as? UILabel)?.text }
        checks["removed_decorative_copy"] = !labels.contains { $0.contains("Suggestions for") || $0.contains("little space") || $0.contains("always preserved") || $0.contains("Try example") }
        write("👋 ma pani")
        waitFor("typing_updates_result", { self.field("nepali-output")?.text == "👋 म पनि" }) {
            let buttons = self.descendants(root).compactMap { $0 as? UIButton }
            guard let candidate = buttons.first(where: { $0.accessibilityLabel == "Choose suggestion पानी" }) else {
                self.checks["candidate_available"] = false; self.finish(); return
            }
            // The button was just added; lay it out before measuring (a slow runner may not have yet).
            root.layoutIfNeeded()
            self.checks["candidate_touch_target"] = candidate.bounds.width >= 44 && candidate.bounds.height >= 44
            candidate.sendActions(for: .touchUpInside)
            self.waitFor("candidate_updates_result", { self.field("nepali-output")?.text == "👋 म पानी " }) {
                self.checks["candidate_preserves_original"] = self.field("roman-input")?.text == "👋 ma pani "
                self.button("copy-output")?.sendActions(for: .touchUpInside)
                self.checks["copy_output"] = UIPasteboard.general.string == "👋 म पानी "
                self.checks["copy_feedback"] = self.button("copy-output")?.accessibilityValue == "Copied"
                self.checks["copy_prompt_waits_for_second_copy"] = self.view("copy-prompt") == nil
                self.button("copy-output")?.sendActions(for: .touchUpInside)
                self.controller.view.layoutIfNeeded()
                let card = self.view("copy-prompt")
                self.checks["copy_prompt_shown"] = card != nil && (card?.frame.minX ?? -1) >= 0 && (card?.frame.maxX ?? 9999) <= root.bounds.width
                let image = UIGraphicsImageRenderer(size: root.bounds.size).image { _ in root.drawHierarchy(in: root.bounds, afterScreenUpdates: true) }
                try? image.pngData()?.write(to: URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("neptype-setup-copyprompt.png"))
                self.button("copy-prompt-not-now")?.sendActions(for: .touchUpInside)
                self.checks["copy_prompt_dismissed"] = self.view("copy-prompt") == nil
                self.write("ma office janchu")
                candidate.sendActions(for: .touchUpInside)
                self.waitFor("stale_candidate_ignored", { self.field("nepali-output")?.text == "म office जान्छु" }) { self.checkMode() }
            }
        }
    }
    func checkMode() {
        let mode = descendants(controller.view).first { $0.accessibilityIdentifier == "language-switch" } as! UISegmentedControl
        mode.selectedSegmentIndex = 1
        mode.sendActions(for: .valueChanged)
        waitFor("all_nepali_mode", { self.field("nepali-output")?.text == "म अफिस जान्छु" }) {
            self.button("clear")?.sendActions(for: .touchUpInside)
            self.waitFor("clear_updates_both_fields", { self.field("roman-input")?.text.isEmpty == true && self.field("nepali-output")?.text.isEmpty == true }) {
                self.checks["empty_copy_disabled"] = self.button("copy-output")?.isEnabled == false
                let romanHint = self.field("roman-input")?.subviews.compactMap { $0 as? UILabel }.first
                let hint = self.view("nepali-output-hint") as? UILabel
                self.checks["roman_placeholder_example"] = romanHint?.text == "aba nepalima message lekhna sajilo bhayo" && romanHint?.isHidden == false
                self.waitFor("output_placeholder_all_nepali", { hint?.text == "अब नेपालीमा म्यासेज लेख्न सजिलो भयो" && hint?.isHidden == false }) {
                    mode.selectedSegmentIndex = 0
                    mode.sendActions(for: .valueChanged)
                    self.waitFor("output_placeholder_follows_mode", { hint?.text == "अब नेपालीमा message लेख्न सजिलो भयो" }) {
                        self.write("ma")
                        self.waitFor("output_placeholder_hidden_while_typing", { hint?.isHidden == true && self.field("nepali-output")?.text == "म" }) {
                            self.button("clear")?.sendActions(for: .touchUpInside)
                            mode.selectedSegmentIndex = 1
                            mode.sendActions(for: .valueChanged)
                            self.waitFor("output_placeholder_back_after_clear", { hint?.isHidden == false && hint?.text == "अब नेपालीमा म्यासेज लेख्न सजिलो भयो" }) {
                                self.checkLayoutAndHelp()
                            }
                        }
                    }
                }
            }
        }
    }
    /// Asks the output-mode switch what VoiceOver asks: the name, state and place of each choice, and
    /// what a double tap on it does.
    func modeIsSpoken(_ mode: UISegmentedControl) -> Bool {
        let names = ["Nepali + EN", "All Nepali"]
        guard !mode.isAccessibilityElement, mode.accessibilityElementCount() == names.count else { return false }
        let choices = names.indices.compactMap { mode.accessibilityElement(at: $0) as? UIAccessibilityElement }
        guard choices.map(\.accessibilityLabel) == names,
              names.indices.allSatisfy({ mode.index(ofAccessibilityElement: choices[$0]) == $0 }) else { return false }
        let bounds = UIAccessibility.convertToScreenCoordinates(mode.bounds, in: mode)
        let first = choices[0].accessibilityFrame, second = choices[1].accessibilityFrame
        guard first.width > 40, abs(first.width - second.width) < 1, abs(first.maxX - second.minX) < 1,
              abs(first.minX - bounds.minX) < 1, abs(second.maxX - bounds.maxX) < 1, abs(first.height - bounds.height) < 1 else { return false }
        let selected = mode.selectedSegmentIndex
        var changes = 0
        let counter = UIAction { _ in changes += 1 }
        mode.addAction(counter, for: .valueChanged)
        defer { mode.removeAction(counter, for: .valueChanged) }
        // To the other choice and back, so the typing pad ends as it was.
        return [1 - selected, selected].enumerated().allSatisfy { step, index in
            choices[index].accessibilityActivate() && mode.selectedSegmentIndex == index && changes == step + 1
                && names.indices.allSatisfy { choices[$0].accessibilityTraits == ($0 == index ? [.button, .selected] : .button) }
        }
    }
    func checkLayoutAndHelp() {
        let root = controller.view!
        let mode = descendants(controller.view).first { $0.accessibilityIdentifier == "language-switch" } as! UISegmentedControl
        let original = root.frame
        for (width, height) in [(320, 667), (375, 667), (393, 812), (430, 874), (440, 956), (700, 430)] {
            for inset in [CGFloat(0), CGFloat(300)] {
                root.frame = CGRect(x: 0, y: 0, width: width, height: height)
                controller.additionalSafeAreaInsets.bottom = inset
                root.setNeedsLayout(); root.layoutIfNeeded()
                if width == 320 && inset == 0 {
                    checks["mode_narrow_titles_and_labels"] = mode.titleForSegment(at: 0) == "ने+EN"
                        && mode.titleForSegment(at: 1) == "ने"
                        && modeIsSpoken(mode)
                }
                let all = descendants(root)
                let outer = all.first { $0.accessibilityIdentifier == "typing-pad-scroll" } as! UIScrollView
                let document = all.first { $0.accessibilityIdentifier == "document-stack" }!
                let dock = all.first { $0.accessibilityIdentifier == "suggestion-dock" }!
                let canvas = document.superview!
                let tag = "\(width)x\(height)_inset\(Int(inset))"
                checks["no_horizontal_overflow_" + tag] = outer.contentSize.width <= outer.bounds.width + 1
                checks["document_centered_" + tag] = abs(document.center.x - canvas.bounds.midX) < 1 && abs(document.center.y - canvas.bounds.midY) < 1
                checks["document_width_capped_" + tag] = document.bounds.width <= 360.1
                let dockFrame = dock.convert(dock.bounds, to: root)
                let workspaceFrame = outer.convert(outer.bounds, to: root)
                checks["suggestions_above_keyboard_" + tag] = abs(dockFrame.maxY - root.keyboardLayoutGuide.layoutFrame.minY) <= 1
                checks["workspace_above_suggestions_" + tag] = workspaceFrame.maxY <= dockFrame.minY + 1
                let documentFrame = document.convert(document.bounds, to: outer)
                checks["entire_document_reachable_" + tag] = documentFrame.minY >= -1 && documentFrame.maxY <= outer.contentSize.height + 1
                // Nothing in the toolbar is squeezed: the appearance switch is whole and the name, where shown, is not cut.
                let toolbar = all.first { $0.accessibilityIdentifier == "typing-toolbar" }!
                let toggle = all.first { $0.accessibilityIdentifier == "appearance-switch" }!
                let name = descendants(toolbar).first { ($0 as? UILabel)?.text == "NepType" }!
                let toolbarFrame = toolbar.convert(toolbar.bounds, to: root)
                checks["toolbar_fits_" + tag] = toggle.bounds.width >= toggle.intrinsicContentSize.width
                    && name.superview!.isHidden == false && (name.isHidden || name.bounds.width >= name.intrinsicContentSize.width - 0.5)
                    && name.isHidden == (width < 430) && toolbarFrame.minX >= 15.5 && toolbarFrame.maxX <= CGFloat(width) - 15.5
                let copy = button("copy-output")!, clear = button("clear")!, share = button("share-output")!
                // Copy sits in a share+copy group inside the output header, so compare in root coordinates:
                // copy and clear share a right edge, and each is vertically centred in its panel header.
                let clearHeader = clear.superview!, copyHeader = copy.superview is UIStackView && copy.superview!.superview is UIStackView ? copy.superview!.superview! : copy.superview!
                let copyFrame = copy.convert(copy.bounds, to: root), clearFrame = clear.convert(clear.bounds, to: root)
                let copyHeaderFrame = copyHeader.convert(copyHeader.bounds, to: root), clearHeaderFrame = clearHeader.convert(clearHeader.bounds, to: root)
                checks["copy_aligned_" + tag] = abs(copyFrame.midY - copyHeaderFrame.midY) <= 1 && abs(copyFrame.maxX - clearFrame.maxX) <= 1 && abs(clearFrame.midY - clearHeaderFrame.midY) <= 1
                // Icon buttons: 44 pt tall, close together, fully inside the panel, and a tap on
                // either side of the middle of their overlap reaches the nearer one.
                let shareFrame = share.convert(share.bounds, to: root)
                let gap = copyFrame.midX - shareFrame.midX, middle = (shareFrame.maxX + copyFrame.minX) / 2
                checks["copy_share_icons_" + tag] = copyFrame.height >= 44 && shareFrame.height >= 44 && copyFrame.width >= 44 && shareFrame.width >= 44
                    && gap >= 22 && gap <= 30 && shareFrame.minX >= copyHeaderFrame.minX
                func takes(_ button: UIView, _ x: CGFloat) -> Bool { button.point(inside: button.convert(CGPoint(x: x, y: copyFrame.midY), from: root), with: nil) }
                checks["copy_share_split_overlap_" + tag] = takes(share, middle - 2) && !takes(copy, middle - 2) && takes(copy, middle + 2) && !takes(share, middle + 2)
            }
        }
        controller.additionalSafeAreaInsets = .zero
        root.frame = original; root.setNeedsLayout(); root.layoutIfNeeded()
        checks["mode_wide_titles_and_labels"] = mode.titleForSegment(at: 0) == "Nepali + EN"
            && mode.titleForSegment(at: 1) == "All Nepali"
            && modeIsSpoken(mode)
        button("typing-help")?.sendActions(for: .touchUpInside)
        waitFor("help_available", { self.controller.presentedViewController?.viewIfLoaded != nil }) {
            let help = self.controller.presentedViewController!
            help.view.layoutIfNeeded()
            let all = self.descendants(help.view)
            let labels = all.compactMap { ($0 as? UILabel)?.text }
            self.checks["key_taps_switch_in_settings"] = all.contains { $0.accessibilityIdentifier == "key-taps" }
            // Under the analytics note and apart from it, with no switch of its own.
            let words = all.first { $0.accessibilityIdentifier == "word-fixes" } as? UILabel, usage = all.first { $0.accessibilityIdentifier == "usage-analytics" }
            self.checks["word_check_told_in_settings"] = words?.text == "NepType looks for word fixes on neptype.com about once a day. This sends nothing you type."
                && usage.map { words!.convert(words!.bounds, to: help.view).minY > $0.convert($0.bounds, to: help.view).maxY && !words!.isDescendant(of: $0.superview!.superview!) } == true
            self.checks["settings_has_appearance_card"] = all.contains { $0 is AppearanceCardView }
            self.checks["setup_available_in_settings"] = all.contains { $0.accessibilityIdentifier == "help-keyboard-setup" }
            try? UIGraphicsImageRenderer(size: help.view.bounds.size).image { _ in help.view.drawHierarchy(in: help.view.bounds, afterScreenUpdates: true) }.pngData()?.write(to: URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("neptype-setup-settings.png"))
            let feedbackRows = ["rate-neptype", "report-problem"].compactMap { id in all.first { $0.accessibilityIdentifier == id } as? UIButton }
            // This app has the stub library and no model.
            self.checks["no_voice_card_without_support"] = !AppVoice.isSupported && !all.contains { $0.accessibilityIdentifier == "voice-card" || $0.accessibilityIdentifier == "voice-licences" }
            self.checks["feedback_rows_in_settings"] = feedbackRows.map(\.accessibilityLabel) == ["Rate NepType", "Report a typing problem"]
                && feedbackRows.allSatisfy { $0.bounds.height >= 44 && $0.bounds.width > 200 }
            self.checks["keyboard_status_in_settings"] = all.contains { $0.accessibilityIdentifier == "keyboard-status-card" }
            self.checks["settings_trimmed"] = !all.contains { $0 is UISlider }
                && !labels.contains { $0.contains("PostHog") || $0.contains("saved locally") || $0.hasPrefix("Space or Return") }
            let analytics = all.compactMap { $0 as? UISwitch }.first { $0.accessibilityIdentifier == "usage-analytics" }
            self.checks["analytics_control_available"] = analytics?.accessibilityLabel == "Share anonymous usage analytics"
            self.checks["analytics_text_privacy"] = labels.contains { $0 == "What you type never leaves your phone, even with this on." }
            if let analytics {
                let original = analytics.isOn
                analytics.isOn = false; analytics.sendActions(for: .valueChanged)
                self.checks["analytics_opt_out_works"] = !AppAnalytics.shared.isEnabled
                analytics.isOn = original; analytics.sendActions(for: .valueChanged)
                self.checks["analytics_preference_restored"] = AppAnalytics.shared.isEnabled == original
            }
            help.dismiss(animated: false) {
                let mode = self.descendants(self.controller.view).first { $0.accessibilityIdentifier == "language-switch" } as! UISegmentedControl
                mode.selectedSegmentIndex = 0; mode.sendActions(for: .valueChanged)
                self.write("namaste! ma office janchu.\nbholi meeting pachi bhetau.")
                self.waitFor("multiline_result", { self.field("nepali-output")?.text == "नमस्ते! म office जान्छु।\nभोलि meeting पछि भेटौँ।" }) {
                    if let source = self.field("roman-input") {
                        let word = (source.text as NSString).range(of: "bhetau")
                        source.selectedRange = NSRange(location: word.location + 2, length: 0)
                        self.controller.textViewDidChangeSelection(source)
                    }
                    self.waitFor("suggestions_in_final_view", { self.button("candidate-0") != nil }) { self.checkReport() }
                }
            }
        }
    }
    /// "Wrong word?" under the Nepali result. No report is sent anywhere: the sender is replaced.
    func checkReport() {
        let wrongWord = button("wrong-word")
        checks["wrong_word_button_shown"] = wrongWord?.alpha == 1 && wrongWord?.isEnabled == true && (wrongWord?.bounds.height ?? 0) >= 44
        wrongWord?.sendActions(for: .touchUpInside)
        waitFor("wrong_word_opens_form", { (self.controller.presentedViewController as? UIHostingController<WordReportForm>)?.viewIfLoaded?.window != nil }) {
            let form = self.controller.presentedViewController as! UIHostingController<WordReportForm>
            let opened = form.rootView.model, report = opened.report
            self.checks["report_has_word_at_cursor"] = report.typed == "bhetau" && report.gave == "भेटौँ" && report.mode == "mixed"
            self.checks["report_offers_only_its_sentence"] = report.sentence == "भोलि meeting पछि भेटौँ"
            self.checks["report_choices_leave_out_the_word"] = !form.rootView.model.choices.contains(report.gave) && !form.rootView.model.choices.contains(report.typed)
            var requests: [URLRequest] = [], answer = 500
            let model = WordReportModel(WordReport(typed: "jharna", gave: "झर्न", choices: ["झर्न", "झरना", "झर्ना", "झरन", "jharna"], sentence: "हामी झर्न हेर्न जाने", mode: "mixed"),
                                        version: "1.2", words: 42) { requests.append($0); return answer }
            func sent() -> NSDictionary { (requests.last?.httpBody).flatMap { try? JSONSerialization.jsonObject(with: $0) as? NSDictionary } ?? [:] }
            form.rootView = WordReportForm(model: model) {}
            self.checks["report_choices"] = model.choices == ["झरना", "झर्ना", "झरन"]
            self.checks["report_sentence_off_until_added"] = model.body["sentence"] == nil && requests.isEmpty
            model.pick("झरना")
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                let picture = UIGraphicsImageRenderer(size: form.view.bounds.size).image { _ in form.view.drawHierarchy(in: form.view.bounds, afterScreenUpdates: true) }
                try? picture.pngData()?.write(to: URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("neptype-setup-report.png"))
                Task { @MainActor in
                    await model.submit()
                    self.checks["report_fields"] = sent() == ["kind": "word", "platform": "ios", "version": "1.2", "words": 42, "mode": "mixed",
                                                              "typed": "jharna", "gave": "झर्न", "expected": "झरना"]
                    self.checks["report_sends_the_word_list_as_a_number"] = String(data: requests.last?.httpBody ?? Data(), encoding: .utf8)?.contains(#""words":42"#) == true
                    self.checks["report_goes_to_neptype"] = requests.last?.url?.absoluteString == "https://neptype.com/api/report" && requests.last?.httpMethod == "POST"
                    self.checks["failed_report_keeps_the_form"] = model.stage == .failed && model.expected == "झरना"
                    model.pick("झरना"); self.checks["choice_can_be_cleared"] = model.expected.isEmpty
                    model.pickNone(); model.expected = " झरनाः "; model.sentence = model.report.sentence; model.addsSentence = true
                    model.comment = String(repeating: "क", count: 1200); answer = 429
                    await model.submit()
                    self.checks["busy_report_says_so"] = model.stage == .busy
                    self.checks["added_details_are_sent"] = sent()["expected"] as? String == "झरनाः" && sent()["sentence"] as? String == "हामी झर्न हेर्न जाने" && (sent()["comment"] as? String)?.unicodeScalars.count == 1000
                    model.kind = .other; model.comment = "Crash"; answer = 200
                    await model.submit()
                    self.checks["other_problem_leaves_the_word_out"] = sent() == ["kind": "other", "platform": "ios", "version": "1.2", "words": 42, "mode": "mixed", "comment": "Crash"]
                    self.checks["report_thanks"] = model.stage == .sent
                    let device = DeviceCopy.name
                    @MainActor func says(_ words: Int?) -> String { WordReportForm(model: WordReportModel(WordReport(mode: "mixed"), version: "0.1.9", words: words)) {}.details }
                    self.checks["form_names_the_word_list"] = says(42) == "with your app version and word list number (\(device), 0.1.9, word list 42, Nepali + EN)"
                    self.checks["form_names_the_built_in_word_list"] = says(0) == "with your app version and word list number (\(device), 0.1.9, word list 0, Nepali + EN)"
                    self.checks["form_without_a_word_list"] = says(nil) == "with your app version (\(device), 0.1.9, Nepali + EN)"
                    self.checks["pad_report_has_the_apps_word_list"] = opened.words == EngineWords.revision && opened.version == WordReportModel(report).version
                    let empty = WordReportModel(WordReport()) { requests.append($0); return 200 }
                    let before = requests.count
                    await empty.submit()
                    self.checks["empty_report_not_sent"] = !empty.canSend && requests.count == before
                    self.checks["keyboard_reports_need_shared_storage"] = !ReportMailbox(group: nil).add(["typed": "jharna"]) && ReportMailbox(group: nil).waiting().isEmpty
                    form.dismiss(animated: false) { self.checkSavedReport() }
                }
            }
        }
    }
    /// A report saved in the keyboard opens once in the form, filled in. Nothing is sent: only
    /// the form's Send button sends, and the suggestions are never part of the report.
    func checkSavedReport() {
        let original = controller!
        var saved = [(id: "1", report: ["kind": "word", "platform": "ios", "mode": "mixed", "typed": "jharna", "gave": "झर्न",
                                        "choices": "झर्न\nझरना\nझर्ना\nझरन", "expected": "झर्ना", "version": "1.0", "words": "41"]),
                     (id: "2", report: ["kind": "word", "typed": "sathi", "gave": "साथी", "comment": "None of the suggestions"])]
        controller = WelcomeViewController(setupDefaults: setupDefaults, keyboardSetup: quietSetup(setupDefaults), openPrompts: false,
                                           savedReports: { saved }, removeSavedReport: { id in saved.removeAll { $0.id == id } })
        window?.rootViewController = controller
        waitFor("saved_report_pad_ready", { self.controller.viewIfLoaded?.window != nil }) {
            self.controller.openSavedReport()
            self.waitFor("saved_report_opens_form", { (self.controller.presentedViewController as? UIHostingController<WordReportForm>)?.viewIfLoaded?.window != nil }) {
                let form = self.controller.presentedViewController as! UIHostingController<WordReportForm>
                let model = form.rootView.model
                self.checks["saved_report_has_the_words"] = model.typed == "jharna" && model.gave == "झर्न" && model.report.mode == "mixed"
                self.checks["saved_report_has_the_choices"] = model.choices == ["झरना", "झर्ना", "झरन"] && model.expected == "झर्ना" && !model.typesExpected
                self.checks["saved_report_opens_once"] = saved.map { $0.id } == ["2"]
                self.checks["saved_report_waits_for_send"] = model.stage == .editing
                self.checks["saved_report_sends_no_choices"] = Set(model.body.keys) == ["kind", "platform", "version", "words", "mode", "typed", "gave", "expected"]
                self.checks["saved_report_keeps_the_keyboards_version_and_words"] = model.version == "1.0" && model.words == 41 && model.body["words"] as? Int == 41
                self.controller.openSavedReport()
                self.checks["one_saved_report_at_a_time"] = saved.count == 1
                let none = WordReportModel(saved: saved[0].report)
                self.checks["report_saved_without_a_word_list_has_none"] = none.words == nil && none.body["words"] == nil
                self.checks["saved_none_of_these_asks_for_the_word"] = none.typesExpected && none.expected.isEmpty && none.comment.isEmpty
                let typed = WordReportModel(saved: ["typed": "jharna", "gave": "झर्न", "expected": "झर्नाहरू"])
                self.checks["saved_word_outside_choices_is_typed"] = typed.typesExpected && typed.expected == "झर्नाहरू"
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                    let picture = UIGraphicsImageRenderer(size: form.view.bounds.size).image { _ in form.view.drawHierarchy(in: form.view.bounds, afterScreenUpdates: true) }
                    try? picture.pngData()?.write(to: URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("neptype-setup-saved-report.png"))
                    form.dismiss(animated: false) {
                        self.controller = original
                        self.window?.rootViewController = original
                        self.checkMyWords { self.checkShortcuts { self.checkUpdates { self.checkSoftwareKeyboard() } } }
                    }
                }
            }
        }
    }
    /// Shortcuts: the page and form with each kind, the order, every message and the keyboard's list.
    func checkShortcuts(then next: @escaping () -> Void) {
        let original = controller!, defaults = setupDefaults
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("Shortcuts-container"), file = folder.appendingPathComponent("shortcuts.json")
        try? FileManager.default.removeItem(at: folder)
        let shortcuts = Shortcuts(folder: folder)
        func day(_ year: Int, _ month: Int, _ day: Int) -> Date { Calendar(identifier: .gregorian).date(from: DateComponents(year: year, month: month, day: day, hour: 12))! }
        ShortcutsPage.now = { day(2026, 12, 26) }
        controller = WelcomeViewController(setupDefaults: defaults, keyboardSetup: quietSetup(defaults), openPrompts: false, shortcuts: shortcuts)
        window?.rootViewController = controller
        func settle(_ seconds: Double = 0.1) async { try? await Task.sleep(nanoseconds: UInt64(seconds * 1e9)) }
        func check(_ name: String, _ passed: Bool) { checks["shortcuts_" + name] = passed; if !passed { print("CHECK FAIL shortcuts_\(name)") } }
        func until(_ name: String, _ condition: () -> Bool) async {
            for _ in 0..<80 where !condition() { await settle(0.05) }
            check(name, condition())
        }
        func top() -> UIViewController { var top: UIViewController = controller; while let more = top.presentedViewController { top = more }; return top }
        func page() -> ShortcutsPage? { sequence(first: controller as UIViewController, next: \.presentedViewController).compactMap { $0 as? ShortcutsPage }.first }
        func form() -> ShortcutForm? { (page()?.list.presentedViewController as? UINavigationController)?.viewControllers.first as? ShortcutForm }
        func texts(_ view: UIView) -> [String] { descendants(view).filter { view in !sequence(first: view, next: \.superview).contains { $0.isHidden } }.compactMap { ($0 as? UILabel)?.text }.filter { !$0.isEmpty } }
        func part<T: UIView>(_ id: String) -> T? { form().flatMap { descendants($0.view).first { $0.accessibilityIdentifier == id } as? T } }
        func tap(_ item: UIBarButtonItem?) {
            guard let item, item.isEnabled, let action = item.primaryAction else { return }
            let control = UIControl(); control.addAction(action, for: .touchUpInside); control.sendActions(for: .touchUpInside)
        }
        func shot(_ name: String) {
            guard let window else { return }
            try? UIGraphicsImageRenderer(size: window.bounds.size).image { _ in window.drawHierarchy(in: window.bounds, afterScreenUpdates: true) }.pngData()?
                .write(to: URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("neptype-setup-\(name).png"))
        }
        func items() -> [Shortcuts.Item] { let list = Shortcuts(folder: folder); list.load(); return list.entries.map(\.item) }
        func labels() -> [String] { items().map(\.label) }
        func open(_ row: Int?) async {
            if let row { page()!.list.tableView(page()!.list.tableView, didSelectRowAt: IndexPath(row: row, section: 0)) } else { tap(page()!.list.navigationItem.rightBarButtonItem) }
            await until("form_opens") { form()?.viewIfLoaded?.window != nil && form()?.navigationController?.isBeingPresented == false }
            await settle(0.3)
        }
        func label(_ value: String) { let field: UITextField? = part("shortcuts-label"); field?.text = value; field?.sendActions(for: .editingChanged) }
        /// As the keyboard or a paste does it: the form may refuse it.
        func enter(_ value: String) {
            guard let box: UITextView = part("shortcuts-text") else { return check("has_a_text_box", false) }
            box.text = ""
            if box.delegate?.textView?(box, shouldChangeTextIn: NSRange(location: 0, length: 0), replacementText: value) != false { box.insertText(value) }
        }
        func kind(_ index: Int) { let kinds: UISegmentedControl? = part("shortcuts-kind"); kinds?.selectedSegmentIndex = index; kinds?.sendActions(for: .valueChanged); form()?.view.layoutIfNeeded() }
        func save() async { tap(form()?.navigationItem.rightBarButtonItem); await settle() }
        func message() -> String? { (part("shortcuts-message") as UILabel?).flatMap { $0.isHidden ? nil : $0.text } }
        Task { @MainActor in
            await until("pad_ready") { controller.viewIfLoaded?.window != nil }
            button("typing-help")?.sendActions(for: .touchUpInside)
            await until("settings_open") { controller.presentedViewController?.viewIfLoaded?.window != nil }
            let help = controller.presentedViewController!; help.view.layoutIfNeeded()
            let rows = ["shortcuts-row", "my-words-row"].compactMap { id in descendants(help.view).first { $0.accessibilityIdentifier == id } as? UIButton }
            check("row_beside_my_words", rows.count == 2 && rows[0].convert(rows[0].bounds, to: help.view).maxY <= rows[1].convert(rows[1].bounds, to: help.view).minY + 1.5 && rows[0].accessibilityLabel == "Shortcuts" && rows[0].bounds.height >= 44)
            rows.first?.sendActions(for: .touchUpInside)
            await until("page_opens") { page()?.viewIfLoaded?.window != nil && page()?.isBeingPresented == false }
            check("empty_page", Set(texts(page()!.view)) == ["Shortcuts", "Add"])
            await open(nil)
            check("form_is_not_swiped_away", form()?.navigationController?.isModalInPresentation == true)
            await save(); check("needs_a_label", message() == "Add a label")
            label("Name"); check("typing_clears_the_message", message() == nil)
            await save(); check("needs_a_text", message() == "Add a text")
            enter("one\ntwo"); await save()
            check("two_pasted_lines", message() == "One line only" && (part("shortcuts-text") as UITextView?)?.text == "one\ntwo" && items().isEmpty)
            enter(String(repeating: "a", count: 501)); await save(); check("long_text", message() == "Too long")
            enter("Ram"); label(String(repeating: "a", count: 17)); await save(); check("long_label", message() == "Too long" && items().isEmpty)
            label("Name"); enter(" Ram "); enter("\n"); check("return_adds_no_line", (part("shortcuts-text") as UITextView?)?.text == "")
            enter(" Ram "); await save()
            await until("text_saved") { form() == nil && items() == [.init(label: "Name", content: .text(" Ram "))] }
            // Dates: the kind brings a label and today's date in each format.
            await open(nil); kind(1)
            let formats = Shortcuts.dateFormats(now: day(2026, 12, 26)), nepali = formats.filter(\.nepali), english = formats.filter { !$0.nepali }
            check("date_label", (part("shortcuts-label") as UITextField?)?.text == "मिति")
            check("nepali_formats", nepali.first?.now == "२०८३ पुस ११" && nepali.allSatisfy { format in (part("shortcuts-\(format.name)") as UIButton?)?.configuration?.title == format.now } && (part("shortcuts-bs-words") as UIButton?)?.accessibilityTraits.contains(.selected) == true)
            (part("shortcuts-bs-numbers") as UIButton?)?.sendActions(for: .touchUpInside)
            check("format_chosen", (part("shortcuts-bs-numbers") as UIButton?)?.accessibilityTraits.contains(.selected) == true && (part("shortcuts-bs-words") as UIButton?)?.accessibilityTraits.contains(.selected) == false)
            await save(); await until("nepali_date_saved") { form() == nil && items().last?.label == "मिति" }
            await open(nil); kind(2)
            check("english_formats", (part("shortcuts-label") as UITextField?)?.text == "Date" && english.allSatisfy { format in (part("shortcuts-\(format.name)") as UIButton?)?.configuration?.title == format.now })
            label("Today"); kind(1); check("own_label_stays", (part("shortcuts-label") as UITextField?)?.text == "Today"); kind(2); await save()
            await until("english_date_saved") { form() == nil && items().last == .init(label: "Today", content: .date("ad-words")) }
            // A saved one keeps its label when its kind changes.
            await open(1); kind(2); check("saved_label_stays", (part("shortcuts-label") as UITextField?)?.text == "मिति"); kind(0); check("saved_label_stays_with_text", (part("shortcuts-label") as UITextField?)?.text == "मिति")
            tap(form()?.navigationItem.leftBarButtonItem); await until("kind_not_changed") { form() == nil && items()[1].content == .date("bs-numbers") }
            // After the last day of the table a new Nepali date cannot be saved, and an old one can still be renamed.
            ShortcutsPage.now = { day(2027, 4, 14) }
            await open(nil); kind(1)
            check("no_new_date_after_the_table", message() == "Update NepType" && form()?.navigationItem.rightBarButtonItem?.isEnabled == false)
            kind(2); check("english_date_after_the_table", message() == nil && form()?.navigationItem.rightBarButtonItem?.isEnabled == true)
            tap(form()?.navigationItem.leftBarButtonItem); await until("table_form_closed") { form() == nil }
            await open(1); check("old_date_after_the_table", message() == "Update NepType" && form()?.navigationItem.rightBarButtonItem?.isEnabled == true)
            tap(form()?.navigationItem.leftBarButtonItem); await until("old_date_closed") { form() == nil }
            ShortcutsPage.now = { day(2026, 12, 26) }; page()!.list.reload()
            // The order.
            let table = page()!.list.tableView!
            table.layoutIfNeeded(); await settle(0.3); shot("shortcuts")
            check("rows_can_move", table.isEditing && page()!.list.tableView(table, canMoveRowAt: IndexPath(row: 0, section: 0)) && page()!.list.tableView(table, editingStyleForRowAt: IndexPath(row: 0, section: 0)) == .none)
            page()!.list.tableView(table, moveRowAt: IndexPath(row: 2, section: 0), to: IndexPath(row: 0, section: 0)); page()!.list.reload()
            check("moved", labels() == ["Today", "Name", "मिति"])
            // Edit and delete.
            await open(1); check("edit_is_filled", (part("shortcuts-label") as UITextField?)?.text == "Name" && (part("shortcuts-text") as UITextView?)?.text == " Ram " && (part("shortcuts-kind") as UISegmentedControl?)?.selectedSegmentIndex == 0)
            shot("shortcuts-edit")
            enter("Sita"); tap(form()?.navigationItem.leftBarButtonItem); await until("cancelled") { form() == nil && items()[1].content == .text(" Ram ") }
            await open(2); check("edit_date_is_filled", (part("shortcuts-kind") as UISegmentedControl?)?.selectedSegmentIndex == 1); shot("shortcuts-date")
            form()!.navigationController!.traitOverrides.preferredContentSizeCategory = .accessibilityExtraExtraExtraLarge; await settle(0.3)
            for (tag, width, height) in [("portrait", CGFloat(320), CGFloat(568)), ("landscape", 667, 375)] {
                let view = form()!.view!, before = view.frame
                view.frame = CGRect(x: 0, y: 0, width: width, height: height); view.setNeedsLayout(); view.layoutIfNeeded()
                let parts = descendants(view).filter { $0 is UIControl && $0.accessibilityIdentifier != nil && $0.bounds.width > 0 }
                check("largest_text_fits_\(tag)", parts.allSatisfy { let r = $0.convert($0.bounds, to: view); return r.minX >= 0 && r.maxX <= width + 0.5 && r.height >= 32 })
                view.frame = before; view.setNeedsLayout(); view.layoutIfNeeded()
            }
            (part("shortcuts-delete") as UIButton?)?.sendActions(for: .touchUpInside)
            await until("delete_question") { (top() as? UIAlertController)?.title == "Delete मिति?" }; await settle(0.4)
            if let alert = top() as? UIAlertController, let action = alert.actions.last, let handler = action.value(forKey: "handler") {
                typealias Handler = @convention(block) (UIAlertAction) -> Void
                let run = unsafeBitCast(handler as AnyObject, to: Handler.self); alert.dismiss(animated: false) { run(action) }
            }
            await until("deleted") { form() == nil && labels() == ["Today", "Name"] }
            // A full list, a file that cannot be read, and a list from a newer NepType.
            while shortcuts.change(.add(.init(label: "a", content: .text("b")))) == nil {}
            page()!.list.reload(); await open(nil); label("a"); enter("b"); await save(); check("full", message() == "List full" && items().count == 20)
            try? FileManager.default.removeItem(at: file); try? FileManager.default.createDirectory(at: file, withIntermediateDirectories: false)
            await save(); check("not_saved", message() == "Not saved")
            tap(form()?.navigationItem.leftBarButtonItem); await until("closed") { form() == nil }
            try? FileManager.default.removeItem(at: file); try? Data(#"{"v":2,"items":[]}"#.utf8).write(to: file)
            page()!.list.reload(); await settle()
            check("newer", texts(page()!.view).contains("Update NepType") && page()!.list.navigationItem.rightBarButtonItem?.isEnabled == false && (try? String(contentsOf: file, encoding: .utf8)) == #"{"v":2,"items":[]}"#)
            controller.dismiss(animated: false)
            try? FileManager.default.removeItem(at: folder)
            ShortcutsPage.now = { Date() }
            controller = original; window?.rootViewController = original
            next()
        }
    }
    /// My words: its row, the page and form, the link from the keyboard, and the pad typing with it.
    func checkMyWords(then next: @escaping () -> Void) {
        let original = controller!, defaults = setupDefaults
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("MyWords-container")
        let file = folder.appendingPathComponent("my-words.json")
        try? FileManager.default.removeItem(at: folder)
        let words = MyWords(folder: folder)
        controller = WelcomeViewController(setupDefaults: defaults, keyboardSetup: quietSetup(defaults), openPrompts: false, myWords: words)
        window?.rootViewController = controller
        func settle(_ seconds: Double = 0.1) async { try? await Task.sleep(nanoseconds: UInt64(seconds * 1e9)) }
        func until(_ name: String, _ condition: () -> Bool) async {
            for _ in 0..<80 where !condition() { await settle(0.05) }
            checks[name] = condition()
            if !condition() { print("CHECK FAIL \(name)") }
        }
        func check(_ name: String, _ passed: Bool) { checks[name] = passed; if !passed { print("CHECK FAIL \(name)") } }
        func top() -> UIViewController { var top: UIViewController = controller; while let more = top.presentedViewController { top = more }; return top }
        func page() -> MyWordsPage? {
            var next: UIViewController? = controller
            while let one = next { if let page = one as? MyWordsPage { return page }; next = one.presentedViewController }
            return nil
        }
        func form() -> MyWordForm? { page()?.list.form }
        func texts(_ view: UIView) -> [String] { descendants(view).compactMap { ($0 as? UILabel)?.text }.filter { !$0.isEmpty } }
        func part<T: UIView>(_ id: String) -> T? { form().flatMap { descendants($0.view).first { $0.accessibilityIdentifier == id } as? T } }
        func type(_ text: String, in id: String) { let field: UITextField? = part(id); field?.text = text; field?.sendActions(for: .editingChanged) }
        /// UIKit has no public way to run a bar button's action.
        func tap(_ item: UIBarButtonItem?) {
            guard let item, item.isEnabled, let action = item.primaryAction else { return }
            let control = UIControl(); control.addAction(action, for: .touchUpInside); control.sendActions(for: .touchUpInside)
        }
        func answer(_ title: String) {
            guard let alert = top() as? UIAlertController, let action = alert.actions.first(where: { $0.title == title }), let handler = action.value(forKey: "handler") else { return check("alert_has_\(title)", false) }
            typealias Handler = @convention(block) (UIAlertAction) -> Void
            let run = unsafeBitCast(handler as AnyObject, to: Handler.self)
            alert.dismiss(animated: false) { run(action) }
        }
        func shot(_ name: String) {
            guard let window else { return }
            try? UIGraphicsImageRenderer(size: window.bounds.size).image { _ in window.drawHierarchy(in: window.bounds, afterScreenUpdates: true) }.pngData()?
                .write(to: URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("neptype-setup-\(name).png"))
        }
        func rows() -> [String] { words.entries.map { $0.roman + "=" + $0.word } }
        Task { @MainActor in
            await until("my_words_pad_ready") { controller.viewIfLoaded?.window != nil }
            // The row is above Rate and Report, with one line.
            button("typing-help")?.sendActions(for: .touchUpInside)
            await until("my_words_settings_open") { controller.presentedViewController?.viewIfLoaded?.window != nil }
            let help = controller.presentedViewController!
            help.view.layoutIfNeeded()
            let ids = ["my-words-row", "rate-neptype", "report-problem"]
            let found = ids.compactMap { id in descendants(help.view).first { $0.accessibilityIdentifier == id } }
            let tops = found.map { $0.convert($0.bounds, to: help.view).minY }
            check("my_words_row_is_first", found.count == 3 && tops == tops.sorted() && found[0].bounds.height >= 44)
            check("my_words_row_words", found.first.map { texts($0) } == ["My words"] && found.first?.accessibilityLabel == "My words")
            (found.first as? UIButton)?.sendActions(for: .touchUpInside)
            await until("my_words_opens") { page()?.viewIfLoaded?.window != nil && page()?.isBeingPresented == false }
            page()!.view.layoutIfNeeded(); await settle(0.3)
            check("empty_list_is_only_the_title_and_add", Set(texts(page()!.view)) == ["My words", "Add"])
            check("back_has_a_label", page()!.list.navigationItem.leftBarButtonItem?.accessibilityLabel == "Back")
            // Add.
            tap(page()!.list.navigationItem.rightBarButtonItem)
            await until("add_form_opens") { form()?.viewIfLoaded?.window != nil && form()?.navigationController?.isBeingPresented == false }
            await settle(0.3)
            check("add_form_words", Set(texts(form()!.navigationController!.view)) == ["Add", "Cancel", "Save", "Roman", "Word"])
            let roman: UITextField = part("my-words-roman")!, word: UITextField = part("my-words-word")!
            check("roman_field_is_plain", roman.textContentType?.rawValue == "app.neptype.roman-input" && roman.autocapitalizationType == .none && roman.autocorrectionType == .no && roman.spellCheckingType == .no)
            check("fields_are_labelled", roman.accessibilityLabel == "Roman" && word.accessibilityLabel == "Word" && roman.bounds.height >= 44 && word.bounds.height >= 44)
            let save = form()!.navigationItem.rightBarButtonItem
            check("save_waits_for_both_fields", save?.isEnabled == false)
            type("Neptype", in: "my-words-roman")
            await until("form_offers_suggestions") { descendants(form()!.view).contains { ($0 as? UIButton)?.configuration?.title == "नेप्टाइप" } }
            (descendants(form()!.view).first { ($0 as? UIButton)?.configuration?.title == "नेप्टाइप" } as? UIButton)?.sendActions(for: .touchUpInside)
            check("suggestion_fills_the_word", word.text == "नेप्टाइप" && save?.isEnabled == true && words.entries.isEmpty)
            type("नेप्टाइप", in: "my-words-roman"); tap(save); await settle()
            check("letters_only", texts(form()!.view).contains("English letters only") && words.entries.isEmpty)
            type(String(repeating: "a", count: 65), in: "my-words-roman"); tap(save); await settle()
            check("too_long", texts(form()!.view).contains("Too long") && words.entries.isEmpty)
            type("Neptype", in: "my-words-roman"); check("typing_clears_the_message", (part("my-words-message") as UILabel?)?.isHidden == true)
            tap(save)
            await until("saved_word_in_the_list") { form() == nil && rows() == ["neptype=नेप्टाइप"] && texts(page()!.view).contains("नेप्टाइप") }
            // The same spelling again asks first.
            tap(page()!.list.navigationItem.rightBarButtonItem); await until("add_again") { form()?.viewIfLoaded?.window != nil && form()?.navigationController?.isBeingPresented == false }
            type("neptype", in: "my-words-roman"); type("NepType", in: "my-words-word"); tap(form()!.navigationItem.rightBarButtonItem)
            await until("replace_question") { (top() as? UIAlertController)?.title == "Replace नेप्टाइप?" && (top() as? UIAlertController)?.actions.map(\.title) == ["Cancel", "Replace"] && (top() as? UIAlertController)?.message == nil }
            check("nothing_replaced_yet", rows() == ["neptype=नेप्टाइप"]); await settle(0.4)
            answer("Replace"); await until("replaced") { form() == nil && rows() == ["neptype=NepType"] }
            // A word the keyboard saved while the app was away is in the open list on return.
            check("saved_elsewhere", MyWords(folder: folder).change(saving: .init(roman: "anup", word: "अनुप")) == nil)
            NotificationCenter.default.post(name: UIApplication.willEnterForegroundNotification, object: nil)
            page()!.list.tableView.layoutIfNeeded()
            check("open_list_reloads_on_return", rows() == ["anup=अनुप", "neptype=NepType"] && page()!.list.tableView.numberOfRows(inSection: 0) == 2 && texts(page()!.view).contains("अनुप"))
            check("removed_elsewhere", MyWords(folder: folder).change(removing: "anup") == nil)
            NotificationCenter.default.post(name: UIApplication.willEnterForegroundNotification, object: nil)
            check("open_list_drops_it_on_return", rows() == ["neptype=NepType"] && page()!.list.tableView.numberOfRows(inSection: 0) == 1)
            // Edit: the suggestions wait until the spelling changes.
            page()!.list.tableView(page()!.list.tableView, didSelectRowAt: IndexPath(row: 0, section: 0))
            await until("edit_form_opens") { form()?.viewIfLoaded?.window != nil && form()?.navigationController?.isBeingPresented == false }
            await settle(0.4)
            check("edit_form_words", Set(texts(form()!.navigationController!.view)) == ["Edit", "Cancel", "Save", "Roman", "Word", "Delete"])
            check("edit_form_is_filled", (part("my-words-roman") as UITextField?)?.text == "neptype" && (part("my-words-word") as UITextField?)?.text == "NepType")
            type("neptaip", in: "my-words-roman"); type("नेप्टाइप", in: "my-words-word"); tap(form()!.navigationItem.rightBarButtonItem)
            await until("edited_spelling_moves") { form() == nil && rows() == ["neptaip=नेप्टाइप"] }
            // The pad uses it, and offers no report for it.
            page()!.list.tableView(page()!.list.tableView, didSelectRowAt: IndexPath(row: 0, section: 0))
            await until("edit_again") { form()?.viewIfLoaded?.window != nil && form()?.navigationController?.isBeingPresented == false }
            type("neptype", in: "my-words-roman"); tap(form()!.navigationItem.rightBarButtonItem)
            await until("edited_back") { form() == nil && rows() == ["neptype=नेप्टाइप"] }
            // Largest text and landscape: everything stays inside and the fields stay usable.
            page()!.list.tableView(page()!.list.tableView, didSelectRowAt: IndexPath(row: 0, section: 0))
            await until("edit_for_layout") { form()?.viewIfLoaded?.window != nil && form()?.navigationController?.isBeingPresented == false }
            form()!.navigationController!.traitOverrides.preferredContentSizeCategory = .accessibilityExtraExtraExtraLarge; await settle(0.3)
            for (tag, width, height) in [("portrait", CGFloat(320), CGFloat(568)), ("landscape", 667, 375)] {
                let view = form()!.view!, before = view.frame
                view.frame = CGRect(x: 0, y: 0, width: width, height: height); view.setNeedsLayout(); view.layoutIfNeeded()
                let fields = ["my-words-roman", "my-words-word"].compactMap { id in descendants(view).first { $0.accessibilityIdentifier == id } }
                check("largest_text_fits_\(tag)", fields.allSatisfy { let r = $0.convert($0.bounds, to: view); return r.minX >= 0 && r.maxX <= width && r.width > 120 && r.height >= 44 })
                view.frame = before; view.setNeedsLayout(); view.layoutIfNeeded()
            }
            form()!.navigationController!.traitOverrides.remove(UITraitPreferredContentSizeCategory.self); await settle(0.2)
            tap(form()!.navigationItem.leftBarButtonItem); await until("cancel_closes") { form() == nil }
            controller.dismiss(animated: false); await until("settings_closed") { controller.presentedViewController == nil }
            write("neptype ma"); await until("pad_uses_the_list") { field("nepali-output")?.text == "नेप्टाइप मा" }
            if let source = field("roman-input") { source.selectedRange = NSRange(location: 3, length: 0); controller.textViewDidChangeSelection(source) }
            await until("pad_no_report_for_a_saved_word") { button("candidate-0")?.configuration?.title?.contains("नेप्टाइप") == true && button("wrong-word")?.isEnabled == false && button("wrong-word")?.alpha == 0 }
            if let source = field("roman-input") { source.selectedRange = NSRange(location: 10, length: 0); controller.textViewDidChangeSelection(source) }
            await until("pad_report_for_another_word") { button("wrong-word")?.isEnabled == true && button("wrong-word")?.alpha == 1 }
            // The link from the keyboard: no word in it, and the spelling once.
            check("link_has_no_word", MyWords.address.absoluteString == "neptype://my-words" && WelcomeViewController.opensMyWords(MyWords.address) && !WelcomeViewController.opensMyWords(VoiceLink.address))
            words.wait(for: "neptype"); controller.openMyWords()
            await until("link_edits_a_saved_word") { form()?.title == "Edit" && form()?.navigationController?.isBeingPresented == false && (part("my-words-roman") as UITextField?)?.text == "neptype" }
            check("spelling_used_once", words.takeWaiting() == nil)
            words.wait(for: "sujal"); controller.openMyWords()
            await until("link_adds_a_new_word") { form()?.title == "Add" && form()?.navigationController?.isBeingPresented == false && (part("my-words-roman") as UITextField?)?.text == "sujal" }
            type("सुजल", in: "my-words-word"); words.wait(for: "ram"); controller.openMyWords(); await settle(0.5)
            check("link_keeps_what_is_typed", (part("my-words-roman") as UITextField?)?.text == "sujal" && (part("my-words-word") as UITextField?)?.text == "सुजल" && words.takeWaiting() == "ram")
            tap(form()!.navigationItem.leftBarButtonItem); await until("link_form_cancelled") { form() == nil && rows() == ["neptype=नेप्टाइप"] }
            words.wait(for: "ram", now: Date(timeIntervalSinceNow: -601)); controller.openMyWords(); await settle(0.5)
            check("old_spelling_is_dropped", form() == nil && words.takeWaiting() == nil)
            // Delete asks first.
            page()!.list.tableView(page()!.list.tableView, didSelectRowAt: IndexPath(row: 0, section: 0))
            await until("edit_to_delete") { form()?.viewIfLoaded?.window != nil && form()?.navigationController?.isBeingPresented == false }
            (part("my-words-delete") as UIButton?)?.sendActions(for: .touchUpInside)
            await until("delete_question") { (top() as? UIAlertController)?.title == "Delete neptype?" && (top() as? UIAlertController)?.actions.map(\.title) == ["Cancel", "Delete"] }
            check("nothing_deleted_yet", rows() == ["neptype=नेप्टाइप"]); await settle(0.4)
            answer("Delete"); await until("deleted") { form() == nil && rows().isEmpty }
            check("pad_text_stays_after_delete", field("nepali-output")?.text == "नेप्टाइप मा")
            // A full list, a file that cannot be written, and a list from a newer NepType.
            let letters = Array("abcdefghijklmnopqrstuvwxyz").map(String.init)
            for index in 0..<500 { _ = words.change(saving: .init(roman: "zz" + letters[index / 26] + letters[index % 26], word: "शब्द")) }
            func add(_ roman: String, _ word: String, expecting message: String, _ name: String) async {
                tap(page()!.list.navigationItem.rightBarButtonItem)
                await until(name + "_form") { form()?.viewIfLoaded?.window != nil && form()?.navigationController?.isBeingPresented == false }
                type(roman, in: "my-words-roman"); type(word, in: "my-words-word"); tap(form()!.navigationItem.rightBarButtonItem); await settle()
                check(name, texts(form()!.view).contains(message))
                tap(form()!.navigationItem.leftBarButtonItem); await until(name + "_closed") { form() == nil }
            }
            await add("ram", "राम", expecting: "List full", "full_list_says_so")
            try? FileManager.default.removeItem(at: file); try? FileManager.default.createDirectory(at: file, withIntermediateDirectories: false)
            page()!.list.reload()
            await add("ram", "राम", expecting: "Not saved", "unreadable_file_says_so")
            var isFolder: ObjCBool = false
            check("unreadable_file_is_left", FileManager.default.fileExists(atPath: file.path, isDirectory: &isFolder) && isFolder.boolValue)
            try? FileManager.default.removeItem(at: file)
            let newer = #"{"v":2,"words":{"ram":"राम"}}"#; try? Data(newer.utf8).write(to: file)
            page()!.list.reload(); page()!.view.layoutIfNeeded(); await settle()
            check("newer_list_says_so", Set(texts(page()!.view).filter { $0 != "शब्द" && !$0.hasPrefix("zz") }) == ["My words", "Add", "Update NepType"] && page()!.list.tableView.visibleCells.isEmpty && page()!.list.navigationItem.rightBarButtonItem?.isEnabled == false)
            check("newer_list_is_left", (try? String(contentsOf: file, encoding: .utf8)) == newer)
            // Sample words for the pictures.
            try? FileManager.default.removeItem(at: file)
            for (roman, word) in [("neptype", "नेप्टाइप"), ("iphone", "iPhone"), ("sujal", "सुजल"), ("rambahadur", "राम बहादुर")] { _ = words.change(saving: .init(roman: roman, word: word)) }
            page()!.list.reload(); await settle(0.4); shot("my-words")
            page()!.list.tableView(page()!.list.tableView, didSelectRowAt: IndexPath(row: 1, section: 0)); await settle(0.8); shot("my-words-edit")
            controller.dismiss(animated: false)
            try? FileManager.default.removeItem(at: folder); words.load()
            check("my_words_cleared", MyWords.current.isEmpty)
            controller = original
            window?.rootViewController = original
            next()
        }
    }
    /// The "New version available" banner: when the store is asked, what it shows and how it goes away.
    func checkUpdates(then next: @escaping () -> Void) {
        let suite = "app.neptype.containerhost.updates", defaults = UserDefaults(suiteName: suite)!
        let original = controller!
        var date = Date(timeIntervalSince1970: 1_800_000_000)
        var requests = 0, opened: [URL] = [], events: [String] = []
        var answer: (status: Int, body: String) = (0, "")
        func store(_ version: String, minimum: String = "17.0") -> (Int, String) {
            (200, #"{"resultCount":1,"results":[{"version":"\#(version)","minimumOsVersion":"\#(minimum)"}]}"#)
        }
        let notice = UpdateNotice(defaults: defaults, installed: "0.1.6")
        let analytics = AppAnalytics(defaults: defaults, keyboardDays: KeyboardDays(defaults: nil), send: { name, _, _ in events.append(name) })
        func updates(installed: String = "0.1.6") -> UpdateCheck {
            UpdateCheck(defaults: defaults, notice: UpdateNotice(defaults: defaults, installed: installed), installed: installed, system: "17.4",
                        now: { date }, fetch: { done in requests += 1; done(answer.status, Data(answer.body.utf8)) },
                        open: { opened.append($0) }, analytics: analytics)
        }
        func pad(_ updates: UpdateCheck) {
            controller = WelcomeViewController(setupDefaults: defaults, keyboardSetup: quietSetup(defaults), openPrompts: false, updates: updates)
            window?.rootViewController = controller
        }
        func restart() { defaults.removePersistentDomain(forName: suite); defaults.set(true, forKey: "neptype.keyboardSetupPresented.v2") }
        func settle(_ seconds: Double = 0.15) async { try? await Task.sleep(nanoseconds: UInt64(seconds * 1e9)) }
        func shown() -> Bool { view("update-banner")?.isHidden == false }
        func texts() -> [String] { view("update-banner").map { descendants($0).compactMap { ($0 as? UILabel)?.text } } ?? [] }
        func frame(_ view: UIView?) -> CGRect { view.map { $0.convert($0.bounds, to: controller.view) } ?? .null }
        func count(_ event: AppAnalytics.Event) -> Int { events.filter { $0 == event.rawValue }.count }
        func leave() { NotificationCenter.default.post(name: UIApplication.didEnterBackgroundNotification, object: nil) }
        func comeBack() { NotificationCenter.default.post(name: UIApplication.willEnterForegroundNotification, object: nil) }
        Task { @MainActor in
            // When the store is asked.
            restart()
            let daily = updates()
            answer = store("0.1.7"); daily.check(); await settle()
            checks["update_found"] = requests == 1 && daily.available == "0.1.7" && notice.version == "0.1.7"
            date += 23 * 3600; daily.check(); await settle()
            checks["update_not_asked_twice_in_a_day"] = requests == 1 && daily.available == "0.1.7"
            date += 3600; daily.check(); await settle()
            checks["update_asked_again_after_24_hours"] = requests == 2
            date -= 3600; daily.check(); await settle()
            checks["update_asked_when_clock_moved_back"] = requests == 3
            date += 25 * 3600; answer = (200, #"{"resultCount":0,"results":[]}"#); daily.check(); await settle()
            checks["update_removed_when_store_has_none"] = daily.available == nil && notice.version == nil
            daily.check(); await settle()
            checks["no_result_is_an_answer"] = requests == 4
            restart()
            let old = updates()
            answer = store("0.1.7", minimum: "18.0"); old.check(); await settle()
            checks["update_needing_newer_ios_is_silent"] = old.available == nil && notice.version == nil
            // Dismissed for that version only.
            restart()
            let closed = updates()
            answer = store("0.1.7"); closed.check(); await settle(); closed.dismiss()
            date += 25 * 3600; closed.check(); await settle()
            checks["dismissed_version_stays_hidden"] = closed.available == nil && notice.version == nil && updates().available == nil
            // The reminder comes without a new answer from the store.
            answer = (0, ""); date += 6 * 24 * 3600 - 3601; closed.check(); await settle()
            checks["dismissed_version_hidden_for_seven_days"] = closed.available == nil && notice.version == nil
            date += 1; closed.check()
            checks["dismissed_version_reminded_after_seven_days"] = closed.available == "0.1.7" && notice.version == "0.1.7"
            closed.dismiss(); date += 6 * 24 * 3600; closed.check(); await settle()
            checks["reminder_closed_for_seven_more_days"] = closed.available == nil && notice.version == nil
            date -= 7 * 24 * 3600; closed.check(); await settle()
            checks["reminder_survives_clock_moved_back"] = closed.available == "0.1.7" && notice.version == "0.1.7"
            closed.dismiss(); answer = store("0.1.8"); date += 25 * 3600; closed.check(); await settle()
            checks["later_version_comes_back"] = closed.available == "0.1.8" && notice.version == "0.1.8"
            checks["no_update_once_installed"] = updates(installed: "0.1.8").available == nil && notice.version == nil
            // The home screen: offline first, then back a minute later with a connection.
            restart(); events = []; requests = 0; answer = (0, "")
            pad(updates()); await settle(0.4)
            checks["failed_check_is_silent"] = requests == 1 && !shown() && frame(view("typing-pad-scroll")).minY == frame(view("typing-toolbar")).maxY
            answer = store("0.1.7"); leave(); date += 60; comeBack(); await settle()
            checks["return_after_a_failure_checks_again"] = requests == 2 && shown()
            checks["banner_names_the_version"] = texts().contains("New version available") && texts().contains("NepType 0.1.7")
            answer = (500, "down"); leave(); date += 25 * 3600; comeBack(); await settle()
            answer = (200, "<html>"); leave(); comeBack(); await settle()
            checks["failed_check_keeps_the_known_version"] = requests == 4 && shown()
            checks["banner_counted_once"] = count(.updateBannerShown) == 1
            let root = controller.view!, full = root.frame
            for (width, height) in [(320, 667), (430, 874)] {
                root.frame = CGRect(x: 0, y: 0, width: width, height: height); root.setNeedsLayout(); root.layoutIfNeeded()
                let banner = frame(view("update-banner")), setup = frame(button("keyboard-setup-link"))
                checks["banner_under_toolbar_\(width)"] = banner.minY >= frame(view("typing-toolbar")).maxY && banner.minX >= 0 && banner.maxX <= CGFloat(width)
                    && frame(view("typing-pad-scroll")).minY == banner.maxY
                checks["banner_clear_of_setup_button_\(width)"] = view("keyboard-setup-banner")?.isHidden == false && !banner.intersects(setup) && setup.minY >= banner.maxY
                for (id, name) in [("update-app", "Update"), ("update-dismiss", "Not now")] {
                    let control = button(id)
                    checks["\(id)_touch_area_and_name_\(width)"] = (control?.bounds.width ?? 0) >= 44 && (control?.bounds.height ?? 0) >= 44
                        && (control?.accessibilityLabel ?? control?.configuration?.title) == name && banner.contains(frame(control))
                }
            }
            root.frame = full; root.setNeedsLayout(); root.layoutIfNeeded()
            let picture = UIGraphicsImageRenderer(size: root.bounds.size).image { _ in root.drawHierarchy(in: root.bounds, afterScreenUpdates: true) }
            try? picture.pngData()?.write(to: URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("neptype-update-banner.png"))
            button("update-app")?.sendActions(for: .touchUpInside)
            checks["update_opens_the_store_page"] = opened.map(\.absoluteString) == ["https://apps.apple.com/app/id6829130224"]
            button("update-app")?.sendActions(for: .touchUpInside)
            checks["every_tap_counted"] = count(.updateBannerTapped) == 2
            // Out of the way while typing, and back when it stops or the person returns.
            field("roman-input")?.becomeFirstResponder(); await settle(0.6); root.layoutIfNeeded()
            checks["banner_hidden_while_typing"] = !shown() && frame(view("typing-pad-scroll")).minY == frame(view("typing-toolbar")).maxY
            write("namaste"); field("roman-input")?.resignFirstResponder(); await settle(0.6)
            checks["banner_back_after_typing"] = shown()
            field("roman-input")?.becomeFirstResponder(); await settle(0.3)
            leave(); comeBack(); await settle(0.6)
            checks["banner_shown_on_return"] = shown() && field("roman-input")?.isFirstResponder == false && field("roman-input")?.text == "namaste"
            // The notice works the same with usage analytics off, and nothing is recorded.
            analytics.setEnabled(false); events = []
            date += 25 * 3600; answer = store("0.1.8"); leave(); comeBack(); await settle()
            button("update-app")?.sendActions(for: .touchUpInside)
            checks["banner_without_analytics"] = shown() && texts().contains("NepType 0.1.8") && events.isEmpty && opened.count == 3
            button("update-dismiss")?.sendActions(for: .touchUpInside); root.layoutIfNeeded()
            checks["close_hides_banner"] = !shown() && notice.version == nil && frame(view("typing-pad-scroll")).minY == frame(view("typing-toolbar")).maxY
            defaults.removePersistentDomain(forName: suite)
            controller = original
            window?.rootViewController = original
            await settle()
            next()
        }
    }
    func checkSoftwareKeyboard() {
        field("roman-input")?.becomeFirstResponder()
        waitFor("software_keyboard_visible", { self.controller.view.keyboardLayoutGuide.layoutFrame.height > 150 }) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                let root = self.controller.view!
                root.layoutIfNeeded()
                let all = self.descendants(root)
                let dock = all.first { $0.accessibilityIdentifier == "suggestion-dock" }!
                let document = all.first { $0.accessibilityIdentifier == "document-stack" }!
                let outer = all.first { $0.accessibilityIdentifier == "typing-pad-scroll" } as! UIScrollView
                let dockFrame = dock.convert(dock.bounds, to: root)
                let documentFrame = document.convert(document.bounds, to: root)
                let workspaceFrame = outer.convert(outer.bounds, to: root)
                self.checks["live_suggestions_touch_keyboard_edge"] = abs(dockFrame.maxY - root.keyboardLayoutGuide.layoutFrame.minY) < 1
                self.checks["live_document_above_keyboard"] = documentFrame.maxY <= dockFrame.minY
                self.checks["live_document_centered"] = abs(documentFrame.midY - workspaceFrame.midY) < 1
                self.checks["setup_banner_hidden_while_typing"] = self.view("keyboard-setup-banner")?.isHidden == true
                self.finish()
            }
        }
    }
    func finish() {
        setupDefaults.removePersistentDomain(forName: setupSuite)
        UIPasteboard.general.items = savedClipboard
        let root = controller.view!
        root.layoutIfNeeded()
        let renderer = UIGraphicsImageRenderer(size: root.bounds.size)
        let snapshot = renderer.image { _ in root.drawHierarchy(in: root.bounds, afterScreenUpdates: true) }
        let temp = URL(fileURLWithPath: NSTemporaryDirectory())
        try? snapshot.pngData()?.write(to: temp.appendingPathComponent("neptype-iphone-graphite.png"))
        let payload: [String: Any] = ["checks": checks, "passed": checks.values.allSatisfy { $0 }, "note": "Standalone simulator typing pad; no keyboard extension enabled"]
        if let data = try? JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted, .sortedKeys]) {
            try? data.write(to: temp.appendingPathComponent("neptype-container-check.json"))
        }
        // The runner reads the file. The console gets one short line: printing every check
        // blocked here once the list grew, and the app never reached its exit.
        do {
            let failed = checks.filter { !$0.value }.keys.sorted()
            print("\(checks.count - failed.count) of \(checks.count) checks passed" + (failed.isEmpty ? "" : "; failed: " + failed.joined(separator: ", ")))
        }
        fflush(stdout)
        // Leave the live keyboard on screen briefly for the runner's full-display capture.
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
            exit(self.checks.values.allSatisfy { $0 } ? 0 : 1)
        }
    }
}

final class ContainerSceneDelegate: UIResponder, UIWindowSceneDelegate {
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        guard let windowScene = scene as? UIWindowScene else { return }
        (UIApplication.shared.delegate as? ContainerHost)?.start(in: windowScene)
    }
}
