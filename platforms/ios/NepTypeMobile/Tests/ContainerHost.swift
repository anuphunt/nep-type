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
        controller = WelcomeViewController(setupDefaults: setupDefaults, openPrompts: false)
        window.rootViewController = controller
        window.makeKeyAndVisible()
        self.window = window
        savedClipboard = UIPasteboard.general.items
        waitFor("first_launch_setup_guide", { self.controller.presentedViewController is KeyboardSetupViewController && self.controller.presentedViewController?.viewIfLoaded?.window != nil }) { self.checkSetupGuide() }
    }
    func checkSetupGuide() {
        let guide = controller.presentedViewController!
        let root = guide.view!
        root.layoutIfNeeded()
        let all = descendants(root)
        let labels = all.compactMap { ($0 as? UILabel)?.text }
        checks["setup_three_steps"] = (1...3).allSatisfy { number in all.contains { $0.accessibilityLabel?.hasPrefix("Step \(number). ") == true } }
        checks["setup_explains_app_list"] = labels.contains { $0.contains("list of apps") }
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
        var keyboards = 2, settingsRequests = 0, changes = 0, reviews = 0
        let flow = KeyboardSetup(defaults: flowDefaults, activeModes: { keyboards })
        flow.recordBaseline()
        let tapsSuite = "app.neptype.containerhost.taps", tapsDefaults = UserDefaults(suiteName: tapsSuite)!
        tapsDefaults.removePersistentDomain(forName: tapsSuite)
        let taps = KeyTapSettings(defaults: tapsDefaults)
        let guideFlow = KeyboardSetupViewController(setup: flow, keyTaps: taps, openSettings: { settingsRequests += 1 }, onChange: { changes += 1 },
                                                    requestReview: { _ in reviews += 1 })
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
        checks["setup_does_not_automatically_open_settings"] = settingsRequests == 0
        tap("keyboard-setup-settings")
        checks["setup_settings_requires_explicit_tap"] = settingsRequests == 1
        guideFlow.checkReturn()
        checks["flow_not_seen"] = guideFlow.stage == .notSeen && flow.state == .notOn
        fits("notseen"); shot(root, "notseen")
        checks["flow_long_path_hidden"] = find("keyboard-setup-long-path") == nil
        tap("keyboard-setup-help")
        checks["flow_long_path_shown"] = (find("keyboard-setup-long-path") as? UILabel)?.text?.contains("Settings → General → Keyboard → Keyboards") == true
        // "It's already on" with no keyboard added: no practice, steps instead.
        tap("keyboard-setup-already-on")
        checks["already_on_blocked_when_not_seen"] = guideFlow.stage == .blocked && flow.state == .notOn
        checks["blocked_offers_settings_and_try"] = find("keyboard-setup-settings") != nil && find("keyboard-setup-try-anyway") != nil
        checks["blocked_explains"] = descendants(guideFlow.view).contains { ($0 as? UILabel)?.text == "NepType isn't on yet" }
        fits("blocked"); shot(root, "blocked")
        tap("keyboard-setup-try-anyway")
        checks["try_anyway_shows_demo"] = guideFlow.stage == .demo && find("keyboard-setup-switch-demo") != nil
        tap("keyboard-setup-demo-try")
        checks["try_anyway_practice_unverified"] = guideFlow.stage == .practice && flow.state == .notOn
            && !descendants(guideFlow.view).contains { ($0 as? UILabel)?.text == "Keyboard is on" }
        tap("keyboard-setup-not-listed")
        checks["practice_left_marks_failure"] = guideFlow.stage == .notSeen && flow.practiceFailed && flow.resumeEligible
        tap("keyboard-setup-settings"); keyboards = 3; guideFlow.checkReturn()
        checks["flow_keyboard_seen"] = guideFlow.stage == .demo && flow.state == .on && changes > 0
        checks["keyboard_detected_after_rise"] = flow.keyboardDetected
        fits("demo"); guideFlow.view.layoutIfNeeded(); shot(root, "demo")
        let demo = find("keyboard-setup-switch-demo")
        checks["demo_drawn_and_hidden_from_voiceover"] = (demo?.bounds.height ?? 0) >= 150 && demo?.accessibilityElementsHidden == true
        let demoTexts = descendants(guideFlow.view).compactMap { ($0 as? UILabel)?.text }
        checks["demo_explains_globe_and_emoji"] = demoTexts.contains("Hold the globe key, then choose NepType.")
            && demoTexts.contains("No globe key? Hold the emoji key instead.")
        checks["demo_says_any_app"] = demoTexts.contains("You can now type in any app") && demoTexts.contains("Keyboard is on")
        checks["demo_finishes_without_practice"] = find("keyboard-setup-demo-finish") != nil && find("keyboard-setup-practice") == nil
        tap("keyboard-setup-demo-try")
        checks["demo_offers_practice"] = guideFlow.stage == .practice
            && descendants(guideFlow.view).contains { ($0 as? UILabel)?.text == "Keyboard is on" }
        fits("practice")
        guideFlow.view.layoutIfNeeded(); shot(root, "practice")
        let practice = find("keyboard-setup-practice") as! UITextField
        practice.text = "namaste "; practice.sendActions(for: .editingChanged)
        checks["flow_roman_not_accepted"] = flow.state == .on && descendants(guideFlow.view).contains { ($0 as? UILabel)?.text?.contains("another keyboard") == true }
        practice.text = "नमस्ते "; practice.sendActions(for: .editingChanged)
        checks["flow_nepali_completes"] = flow.state == .done && !flow.practiceFailed && !flow.resumeEligible
        checks["detected_after_practice"] = flow.keyboardDetected
        keyboards = 2; checks["not_detected_after_removal"] = !flow.keyboardDetected; keyboards = 3
        checkPromptLimits()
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
        fresh.markClosed(); checks["banner_hidden_after_closing"] = !fresh.showsBanner && fresh.state == .notOn
        limitDefaults.removePersistentDomain(forName: limitSuite)
        waitFor("flow_done_screen", { guideFlow.stage == .done }) {
            self.waitFor("review_requested_after_success", { reviews == 1 }) {
                self.checks["review_once_per_install"] = !flow.claimReviewRequest() && guideFlow.reviewRequested
                self.checks["review_not_before_success"] = !KeyboardSetup(defaults: UserDefaults(suiteName: "app.neptype.containerhost.unused")!).claimReviewRequest()
                fits("done"); shot(root, "done")
                // Haptics: one optional step, never opened on its own, and offered once.
                let before = settingsRequests
                tap("keyboard-setup-finish")
                self.checks["key_taps_offered_last"] = guideFlow.stage == .keyTaps && find("keyboard-setup-key-taps-skip") != nil
                self.checks["key_taps_explains_privacy"] = self.descendants(guideFlow.view).contains { ($0 as? UILabel)?.text?.contains("sends nothing") == true }
                self.checks["key_taps_says_where_to_find_it_later"] = self.descendants(guideFlow.view).contains { ($0 as? UILabel)?.text == "You can turn this on later in NepType's settings." }
                fits("keytaps"); shot(root, "keytaps")
                self.checks["key_taps_settings_needs_tap"] = settingsRequests == before && taps.access == .off
                tap("keyboard-setup-key-taps-settings")
                self.checks["key_taps_opens_settings"] = settingsRequests == before + 1 && taps.access == .waiting
                self.checks["key_taps_offered_once"] = !flow.claimKeyTapsOffer()
                self.checkKeyTapsRow(taps)
                tapsDefaults.removePersistentDomain(forName: tapsSuite)
                guideFlow.willMove(toParent: nil); guideFlow.view.removeFromSuperview(); guideFlow.removeFromParent()
                flowDefaults.removePersistentDomain(forName: suite)
                self.checkDismissal(all)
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
        checks["key_taps_on_after_keyboard_note"] = toggle.isOn && status() == "Full Access: on"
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
    /// Resume and survey limits, detection baselines and the survey sheet.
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
        checks["survey_eight_options"] = options.count == 8 && options.allSatisfy { $0.bounds.height >= 44 && $0.bounds.width >= 100 }
        checks["survey_skippable"] = descendants(survey.view).contains { $0.accessibilityIdentifier == "acquisition-skip" }
        checks["survey_english_only"] = !descendants(survey.view).compactMap { ($0 as? UILabel)?.text }.contains { $0.unicodeScalars.contains { (0x0900...0x097F).contains($0.value) } }
        options.first { $0.accessibilityIdentifier == "acquisition-tiktok" }?.sendActions(for: .touchUpInside)
        checks["survey_sends_enum"] = answers == [.tiktok]
    }
    func checkDismissal(_ all: [UIView]) {
        let done = all.first { $0.accessibilityIdentifier == "keyboard-setup-done" } as! UIButton
        done.sendActions(for: .touchUpInside)
        waitFor("setup_can_be_dismissed", { self.controller.presentedViewController == nil }) {
            self.controller = WelcomeViewController(setupDefaults: self.setupDefaults, openPrompts: false)
            self.window?.rootViewController = self.controller
            self.waitFor("initial_local_conversion", { self.field("nepali-output")?.text == "" && true }) {
                self.controller.viewDidAppear(false)
                self.checks["setup_only_once_across_controllers"] = self.controller.presentedViewController == nil
                self.checks["setup_banner_gone_after_closing"] = self.view("keyboard-setup-banner")?.isHidden == true
                self.button("typing-help")?.sendActions(for: .touchUpInside)
                self.waitFor("settings_open_for_setup", { self.controller.presentedViewController?.viewIfLoaded?.window != nil }) {
                let help = self.controller.presentedViewController!
                let setUp = self.descendants(help.view).first { $0.accessibilityIdentifier == "help-keyboard-setup" } as? UIButton
                setUp?.sendActions(for: .touchUpInside)
                self.waitFor("settings_reopen_guide", { self.controller.presentedViewController is KeyboardSetupViewController }) {
                    self.controller.presentedViewController?.dismiss(animated: false) { self.checkTyping() }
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
        checks["graphite_dark_appearance"] = controller.overrideUserInterfaceStyle == .dark && root.backgroundColor == UIColor(white: 30/255, alpha: 1)
        checks["separate_source_and_result"] = field("roman-input")?.isEditable == true && field("nepali-output")?.isEditable == false
        checks["copy_share_labelled"] = button("copy-output")?.accessibilityLabel == "Copy text" && button("copy-output")?.configuration?.title == "Copy"
            && button("share-output")?.accessibilityLabel == "Share output" && button("share-output")?.configuration?.title == "Share"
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
            self.waitFor("candidate_updates_result", { self.field("nepali-output")?.text == "👋 म पानी" }) {
                self.checks["candidate_preserves_original"] = self.field("roman-input")?.text == "👋 ma pani"
                self.button("copy-output")?.sendActions(for: .touchUpInside)
                self.checks["copy_output"] = UIPasteboard.general.string == "👋 म पानी"
                self.checks["copy_feedback"] = self.button("copy-output")?.accessibilityValue == "Copied" && self.button("copy-output")?.configuration?.title == "Copied"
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
                self.checkLayoutAndHelp()
            }
        }
    }
    func checkLayoutAndHelp() {
        let root = controller.view!
        let original = root.frame
        for (width, height) in [(320, 667), (393, 812), (430, 874), (700, 430)] {
            for inset in [CGFloat(0), CGFloat(300)] {
                root.frame = CGRect(x: 0, y: 0, width: width, height: height)
                controller.additionalSafeAreaInsets.bottom = inset
                root.setNeedsLayout(); root.layoutIfNeeded()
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
                let copy = button("copy-output")!, clear = button("clear")!, share = button("share-output")!
                // Copy sits in a share+copy group inside the output header, so compare in root coordinates:
                // copy and clear share a right edge, and each is vertically centred in its panel header.
                let clearHeader = clear.superview!, copyHeader = copy.superview is UIStackView && copy.superview!.superview is UIStackView ? copy.superview!.superview! : copy.superview!
                let copyFrame = copy.convert(copy.bounds, to: root), clearFrame = clear.convert(clear.bounds, to: root)
                let copyHeaderFrame = copyHeader.convert(copyHeader.bounds, to: root), clearHeaderFrame = clearHeader.convert(clearHeader.bounds, to: root)
                checks["copy_aligned_" + tag] = abs(copyFrame.midY - copyHeaderFrame.midY) <= 1 && abs(copyFrame.maxX - clearFrame.maxX) <= 1 && abs(clearFrame.midY - clearHeaderFrame.midY) <= 1
                // Labelled buttons: at least 44 pt tall, wider than the old icon, and fully inside the panel.
                let shareFrame = share.convert(share.bounds, to: root)
                checks["copy_share_prominent_" + tag] = copyFrame.height >= 44 && shareFrame.height >= 44 && copyFrame.width > 60 && shareFrame.width > 60
                    && shareFrame.maxX <= copyFrame.minX + 1 && shareFrame.minX >= copyHeaderFrame.minX
            }
        }
        controller.additionalSafeAreaInsets = .zero
        root.frame = original; root.setNeedsLayout(); root.layoutIfNeeded()
        button("typing-help")?.sendActions(for: .touchUpInside)
        waitFor("help_available", { self.controller.presentedViewController?.viewIfLoaded != nil }) {
            let help = self.controller.presentedViewController!
            help.view.layoutIfNeeded()
            let all = self.descendants(help.view)
            let labels = all.compactMap { ($0 as? UILabel)?.text }
            self.checks["key_taps_switch_in_settings"] = all.contains { $0.accessibilityIdentifier == "key-taps" }
self.checks["setup_available_in_settings"] = all.contains { $0.accessibilityIdentifier == "help-keyboard-setup" }
            try? UIGraphicsImageRenderer(size: help.view.bounds.size).image { _ in help.view.drawHierarchy(in: help.view.bounds, afterScreenUpdates: true) }.pngData()?.write(to: URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("neptype-setup-settings.png"))
            self.checks["privacy_and_limits_retained"] = labels.contains { $0.contains("works offline") && $0.contains("does not need Full Access") }
            let analytics = all.compactMap { $0 as? UISwitch }.first { $0.accessibilityIdentifier == "usage-analytics" }
            self.checks["analytics_control_available"] = analytics?.accessibilityLabel == "Share anonymous usage analytics"
            self.checks["analytics_text_privacy"] = labels.contains { $0.contains("typed text, suggestions, and clipboard contents are never sent") }
            if let analytics {
                let original = analytics.isOn
                analytics.isOn = false; analytics.sendActions(for: .valueChanged)
                self.checks["analytics_opt_out_works"] = !AppAnalytics.shared.isEnabled
                analytics.isOn = original; analytics.sendActions(for: .valueChanged)
                self.checks["analytics_preference_restored"] = AppAnalytics.shared.isEnabled == original
            }
            let settings = all.compactMap { $0 as? UIButton }.first { $0.currentTitle == "Open NepType settings" }
            self.checks["settings_only_on_tap"] = settings?.actions(forTarget: self.controller, forControlEvent: .touchUpInside)?.isEmpty == false
            let slider = all.compactMap { $0 as? UISlider }.first
            self.checks["text_size_scope"] = slider?.accessibilityHint?.contains("typing pad only") == true
            slider?.value = 26; slider?.sendActions(for: .valueChanged)
            self.checks["text_size_changes_both_panes"] = self.field("roman-input")?.font?.pointSize == 26 && self.field("nepali-output")?.font?.pointSize == 32
            slider?.value = 18; slider?.sendActions(for: .valueChanged)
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
                    self.waitFor("suggestions_in_final_view", { self.button("candidate-0") != nil }) { self.checkSoftwareKeyboard() }
                }
            }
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
            print(String(data: data, encoding: .utf8)!)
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
