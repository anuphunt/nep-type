import AppKit
import NepaliCore

@MainActor
extension AppDelegate {
    /// Store, contrast, control, keyboard, settings, live-system and transition checks for appearance.
    func appearanceChecks(check: (String, Bool) -> Void) {
        let suites = [
            "local.neptype.appearance-fresh.\(UUID().uuidString)",
            "local.neptype.appearance-existing.\(UUID().uuidString)",
            "local.neptype.appearance-draft.\(UUID().uuidString)",
            "local.neptype.appearance-invalid.\(UUID().uuidString)",
            "local.neptype.appearance-restart.\(UUID().uuidString)",
            "local.neptype.appearance-manager.\(UUID().uuidString)",
            "local.neptype.appearance-shared.\(UUID().uuidString)",
            "local.neptype.appearance-shared-key.\(UUID().uuidString)",
            "local.neptype.appearance-digits.\(UUID().uuidString)"
        ]
        let defaults = suites.map { UserDefaults(suiteName: $0)! }
        defer {
            for (index, suite) in suites.enumerated() {
                defaults[index].removePersistentDomain(forName: suite)
                try? FileManager.default.removeItem(at: FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Preferences/\(suite).plist"))
            }
        }
        let freshDefaults = defaults[0], existingDefaults = defaults[1], draftDefaults = defaults[2], invalidDefaults = defaults[3], restartDefaults = defaults[4]
        let sharedDefaults = defaults[6], sharedKeyDefaults = defaults[7]

        let fresh = AppearanceStore(defaults: freshDefaults, sharedDefaults: nil, hasLegacyData: { false })
        check("appearance_fresh_defaults_to_system", fresh.read() == .system && freshDefaults.string(forKey: AppearanceStore.key) == "system")
        existingDefaults.set(true, forKey: "neptypePadGuideSeen")
        let existing = AppearanceStore(defaults: existingDefaults, sharedDefaults: nil, hasLegacyData: { false })
        check("appearance_existing_keeps_dark", existing.read() == .dark && existingDefaults.string(forKey: AppearanceStore.key) == "dark")
        let draft = AppearanceStore(defaults: draftDefaults, sharedDefaults: nil, hasLegacyData: { true })
        check("appearance_draft_keeps_dark", draft.read() == .dark && draftDefaults.string(forKey: AppearanceStore.key) == "dark")
        let digitsDefaults = defaults[8]
        digitsDefaults.set(true, forKey: "neptypePadNepaliDigits")
        check("appearance_legacy_digits_keeps_dark", AppearanceStore(defaults: digitsDefaults, sharedDefaults: nil, hasLegacyData: { false }).read() == .dark)
        // A digits choice in either mode, even off, means NepType was used before.
        for language in [TypingLanguage.nepali, .allNepali] {
            sharedDefaults.removeObject(forKey: AppearanceStore.key)
            MacNepaliDigits(sharedKeyDefaults)[language] = false
            check("appearance_shared_digits_keeps_dark_\(language)", AppearanceStore(defaults: sharedDefaults, sharedDefaults: sharedKeyDefaults, hasLegacyData: { false }).read() == .dark)
            MacNepaliDigits(sharedKeyDefaults)[language] = nil
        }
        invalidDefaults.set("sepia", forKey: AppearanceStore.key)
        check("appearance_invalid_falls_back_system", AppearanceStore(defaults: invalidDefaults, sharedDefaults: nil, hasLegacyData: { false }).read() == .system)
        invalidDefaults.set("sepia", forKey: AppearanceStore.key)
        invalidDefaults.set(true, forKey: "neptypePadTextSize")
        check("appearance_invalid_existing_falls_back_dark", AppearanceStore(defaults: invalidDefaults, sharedDefaults: nil, hasLegacyData: { false }).read() == .dark)

        fresh.write(.light)
        check("appearance_persists_choice", fresh.read() == .light)
        restartDefaults.set("dark", forKey: AppearanceStore.key)
        check("appearance_restores_after_restart", AppearanceStore(defaults: restartDefaults, sharedDefaults: nil, hasLegacyData: { false }).read() == .dark)

        // A live System manager resolves from the device and updates in place.
        let managerDefaults = defaults[5]
        managerDefaults.set("system", forKey: AppearanceStore.key)
        let manager = AppearanceManager(store: AppearanceStore(defaults: managerDefaults, sharedDefaults: nil, hasLegacyData: { false }), systemDark: false)
        check("appearance_system_resolves_light", !manager.resolvedDark && manager.palette.isDark == false && manager.windowAppearance == nil)
        manager.refreshSystemAppearance(dark: true)
        check("appearance_system_follows_live_change", manager.resolvedDark && manager.palette.isDark && manager.preference == .system)
        manager.store.write(.dark)
        let explicitManager = AppearanceManager(store: AppearanceStore(defaults: managerDefaults, sharedDefaults: nil, hasLegacyData: { false }), systemDark: false)
        check("appearance_manager_applies_explicit_style", explicitManager.preference == .dark && explicitManager.windowAppearance?.name == .darkAqua
              && explicitManager.resolvedDark && explicitManager.palette.isDark)
        _ = manager

        // Header control and its accessible radio options.
        let savedMotion = AppearanceMotion.overrideForTesting
        defer {
            NSApp.appearance = nil
            AppearanceMotion.overrideForTesting = savedMotion
            appearanceTestDefaults?.set(AppearancePreference.dark.rawValue, forKey: AppearanceStore.key)
            appearance.set(.dark, in: window, animated: false)
            window.makeFirstResponder(input)
        }
        func isStatic(_ layer: CALayer) -> Bool { (layer.animationKeys() ?? []).isEmpty && (layer.sublayers ?? []).allSatisfy(isStatic) }
        AppearanceMotion.overrideForTesting = false
        for theme in [AppearancePreference.light, .dark] {
            appearance.set(theme, in: window, animated: false)
            check("ambient_layer_static_\(theme.rawValue)", ambient?.layer.map { $0.sublayers?.isEmpty == false && isStatic($0) } == true)
            let line = AppTheme.palette(window.effectiveAppearance).line
            let panel = sequence(first: sourceScroll as NSView?, next: { $0?.superview }).compactMap { $0 as? ThemedLayerView }.first { $0.layer?.borderWidth == 1 }
            check("panel_border_uses_line_\(theme.rawValue)", panel?.layer?.borderColor.flatMap(NSColor.init(cgColor:))?.isSameRGB(line) == true)
        }
        AppearanceMotion.overrideForTesting = true
        appearance.set(.dark, in: window, animated: false)
        check("appearance_initial_selected_glyph", appearanceControl.selectedFractionsForTesting == [0, 0, 1])
        check("appearance_header_control_present", appearanceControl.window === window && appearanceControl.bounds.width >= 32 && appearanceControl.bounds.height >= 32)
        check("appearance_header_control_accessible", appearanceControl.accessibilityRole() == .radioGroup
              && appearanceControl.accessibilityLabel() == "Appearance" && appearanceControl.accessibilityChildren()?.count == 3)
        let options = appearanceControl.subviews
        func optionValue(_ view: NSView) -> Int { (view.accessibilityValue() as? NSNumber)?.intValue ?? -1 }
        check("appearance_header_options_accessible", options.count == 3
              && options.map { $0.accessibilityLabel() ?? "" } == ["Light", "System", "Dark"]
              && options.allSatisfy { $0.accessibilityRole() == .radioButton }
              && optionValue(options[2]) == 1 && optionValue(options[0]) == 0 && optionValue(options[1]) == 0)
        check("appearance_header_options_hit_parent", options.allSatisfy { $0.accessibilityParent() as AnyObject? === appearanceControl })
        appearanceControl.showsFocusRingForTesting = true
        appearanceControl.needsDisplay = true

        // Keyboard: arrows, Home/End, Space/Enter and Escape.
        window.makeFirstResponder(appearanceControl)
        check("appearance_control_focusable", window.firstResponder === appearanceControl)
        func press(_ code: UInt16) {
            guard let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                                               windowNumber: window.windowNumber, context: nil, characters: "", charactersIgnoringModifiers: "",
                                               isARepeat: false, keyCode: code) else { return }
            appearanceControl.keyDown(with: event)
        }
        press(115) // Home -> Light
        check("appearance_keyboard_home", appearance.preference == .light && appearanceControl.preference == .light
              && window.appearance?.name == .aqua && appearanceControl.isAnimationSettled)
        press(124) // Right -> System
        check("appearance_keyboard_right", appearance.preference == .system && appearanceControl.preference == .system && appearanceControl.dark == appearance.resolvedDark)
        press(119) // End -> Dark
        check("appearance_keyboard_end", appearance.preference == .dark && appearanceControl.preference == .dark && window.appearance?.name == .darkAqua)
        press(123) // Left -> System
        press(123) // Left -> Light
        check("appearance_keyboard_left", appearance.preference == .light && appearanceControl.preference == .light)
        press(49) // Space activates current
        press(36) // Return activates current
        check("appearance_keyboard_space_enter", appearance.preference == .light && appearanceControl.preference == .light)
        press(53) // Escape leaves the control
        check("appearance_keyboard_escape", window.firstResponder === input)
        appearanceControl.showsFocusRingForTesting = false

        // Settings popover row and current-state text, in sync with the header control.
        appearance.set(.dark, in: window, animated: false)
        settingsAction(nil)
        if let entry = appearanceSettingsEntry, let popover = modeInfoPopover {
            popover.contentViewController?.view.layoutSubtreeIfNeeded()
            func fields() -> [String] {
                var found: [String] = []
                func visit(_ view: NSView) {
                    if let field = view as? NSTextField { found.append(field.stringValue) }
                    view.subviews.forEach(visit)
                }
                visit(entry)
                return found
            }
            func entryFits() -> Bool {
                guard let content = popover.contentViewController?.view else { return false }
                content.layoutSubtreeIfNeeded()
                return content.bounds.contains(entry.convert(entry.bounds, to: content))
            }
            check("appearance_settings_row", entry.window != nil && entry.control.preference == .dark && entryFits()
                  && entry.control.bounds.height >= 40 && entry.control.bounds.width >= 120)
            check("appearance_settings_initial_glyph", entry.control.selectedFractionsForTesting == [0, 0, 1])
            check("appearance_settings_state_dark", fields().contains("Dark") && fields().contains("Always dark on this device"))
            entry.control.select(index: 0)
            entry.window?.contentView?.layoutSubtreeIfNeeded()
            check("appearance_settings_changes_pad", appearance.preference == .light && appearanceControl.preference == .light
                  && window.appearance?.name == .aqua && entry.control.preference == .light)
            check("appearance_settings_state_light", fields().contains("Light") && fields().contains("Always light on this device"))
            appearanceControl.select(index: 2)
            check("appearance_header_syncs_settings", appearance.preference == .dark && entry.control.preference == .dark
                  && fields().contains("Dark") && fields().contains("Always dark on this device"))
            appearance.set(.system, in: window, animated: false)
            let title = "System", detail = "Following this device (\(appearance.resolvedDark ? "dark" : "light") now)"
            check("appearance_settings_state_system", fields().contains(title) && fields().contains(detail) && entry.control.preference == .system)
            let originalSystemDark = appearance.systemDark
            let flippedDark = !originalSystemDark
            // Changes NSApp.effectiveAppearance for this app only, as a macOS change does.
            NSApp.appearance = NSAppearance(named: flippedDark ? .darkAqua : .aqua)
            let flipped = "Following this device (\(appearance.resolvedDark ? "dark" : "light") now)"
            check("appearance_live_system_change_updates_whole_pad", window.appearance == nil
                  && AppTheme.palette(window.effectiveAppearance).isDark == flippedDark
                  && window.backgroundColor.isSameRGB(appearance.palette.background) && appearance.palette.isDark == flippedDark
                  && input.backgroundColor.isSameRGB(appearance.palette.surface)
                  && (window.contentView as? ThemedLayerView)?.layer?.backgroundColor.flatMap(NSColor.init(cgColor:))?.isSameRGB(appearance.palette.background) == true)
            check("appearance_live_system_change_updates_controls", appearance.systemDark == flippedDark
                  && appearanceControl.dark == appearance.resolvedDark && entry.control.dark == appearance.resolvedDark && fields().contains(flipped))
            NSApp.appearance = nil
            check("appearance_system_restores_controls", appearance.systemDark == originalSystemDark
                  && appearanceControl.dark == appearance.resolvedDark && fields().contains(detail))
            // Escape on the control closes the popover.
            entry.window?.makeFirstResponder(entry.control)
            if let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                                            windowNumber: entry.window?.windowNumber ?? 0, context: nil, characters: "\u{1B}",
                                            charactersIgnoringModifiers: "\u{1B}", isARepeat: false, keyCode: 53) {
                entry.control.keyDown(with: event)
            }
            let closeDeadline = Date().addingTimeInterval(2)
            while popover.isShown && Date() < closeDeadline { RunLoop.main.run(until: Date().addingTimeInterval(0.02)) }
            check("appearance_settings_escape_closes", !popover.isShown)
        } else {
            check("appearance_settings_row", false)
            check("appearance_settings_state_dark", false)
            check("appearance_settings_changes_pad", false)
            check("appearance_settings_state_light", false)
            check("appearance_header_syncs_settings", false)
            check("appearance_settings_state_system", false)
            check("appearance_live_system_change_updates_whole_pad", false)
            check("appearance_live_system_change_updates_controls", false)
            check("appearance_settings_escape_closes", false)
            check("appearance_system_restores_controls", false)
        }
        appearance.set(.dark, in: window, animated: false)

        // First-run / Quick guide alert includes the Appearance section.
        let guide = makeGuideAlert()
        let guideEntry = guide.accessoryView?.subviews.compactMap { $0 as? AppearanceSettingsEntry }.first
        check("appearance_guide_has_section", guideEntry != nil && guide.window.appearance?.name == appearance.windowAppearance?.name
              && guideEntry?.control.preference == .dark
              && guide.accessoryView?.bounds.contains(guideEntry?.frame ?? .zero) == true
              && (guideEntry?.frame.height ?? 0) >= 40 && (guideEntry?.control.bounds.height ?? 0) >= 40)

        // Same resolved appearance (Light -> System on a light Mac) slides the pill without a window fade.
        AppearanceMotion.overrideForTesting = true
        appearance.refreshSystemAppearance(dark: false)
        appearance.set(.light, in: window, animated: false)
        let content = window.contentView!
        changeAppearance(.system, from: appearanceControl)
        check("appearance_same_resolved_pref", appearance.preference == .system && !appearance.resolvedDark)
        check("appearance_same_resolved_no_fade", !content.subviews.contains { $0 is AppearanceFadeOverlay }
              && appearanceControl.preference == .system && appearanceControl.isAnimationSettled)
        appearance.set(.dark, in: window, animated: false)
        appearance.refreshSystemAppearance(dark: AppearanceManager.currentSystemDark())

        // Animated theme change: old snapshot + wash fade over 600 ms, then clean up.
        appearance.set(.dark, in: window, animated: false)
        AppearanceMotion.overrideForTesting = false
        let beforeFade = Date()
        changeAppearance(.light, from: appearanceControl)
        let overlays = content.subviews
        let overlayView = overlays.compactMap { $0 as? AppearanceFadeOverlay }.first
        let washView = overlays.compactMap { $0 as? AppearanceWashView }.first
        let cloneView = overlays.first { $0.identifier == AppearanceManager.liftCloneIdentifier }
        check("appearance_fade_overlay_added", appearance.preference == .light && appearance.resolvedDark == false
              && overlayView != nil && washView != nil)
        check("appearance_fade_lifts_control", cloneView != nil)
        check("appearance_fade_views_pass_input", overlayView?.hitTest(.zero) == nil && washView?.hitTest(.zero) == nil
              && cloneView?.hitTest(.zero) == nil)
        check("appearance_fade_clone_not_accessible", (cloneView as? AppearanceSegmentedControl)?.accessibilityChildren()?.isEmpty == true)
        let deadline = Date().addingTimeInterval(2.6)
        while content.subviews.contains(where: { $0 is AppearanceFadeOverlay }) && Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.03))
        }
        check("appearance_fade_overlay_removed", !content.subviews.contains { $0 is AppearanceFadeOverlay }
              && !content.subviews.contains { $0 is AppearanceWashView }
              && !content.subviews.contains { $0.identifier == AppearanceManager.liftCloneIdentifier })
        appearance.set(.dark, in: window, animated: false)

        // Rapid switches replace the running fade instead of stacking snapshots.
        AppearanceMotion.overrideForTesting = false
        changeAppearance(.light, from: appearanceControl)
        changeAppearance(.dark, from: appearanceControl)
        let fadeOverlays = content.subviews.compactMap { $0 as? AppearanceFadeOverlay }
        let fadeWashes = content.subviews.compactMap { $0 as? AppearanceWashView }
        let fadeClones = content.subviews.filter { $0.identifier == AppearanceManager.liftCloneIdentifier }
        check("appearance_rapid_switch_replaces_fade", fadeOverlays.count == 1 && fadeWashes.count == 1 && fadeClones.count == 1)
        let rapidDeadline = Date().addingTimeInterval(2.6)
        while content.subviews.contains(where: { $0 is AppearanceFadeOverlay }) && Date() < rapidDeadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.03))
        }
        appearance.set(.dark, in: window, animated: false)

        // A live System change fades from a snapshot of the previous (dark) palette.
        AppearanceMotion.overrideForTesting = true
        NSApp.appearance = NSAppearance(named: .darkAqua)
        appearance.set(.system, in: window, animated: false)
        AppearanceMotion.overrideForTesting = false
        NSApp.appearance = NSAppearance(named: .aqua)
        let systemFadeOverlay = content.subviews.compactMap { $0 as? AppearanceFadeOverlay }.first
        var oldDarkSnapshot = false
        if let rep = systemFadeOverlay?.image?.representations.first as? NSBitmapImageRep,
           rep.pixelsWide > 2, rep.pixelsHigh > 2, let color = rep.colorAt(x: 2, y: 2)?.usingColorSpace(.sRGB) {
            let brightness = (color.redComponent + color.greenComponent + color.blueComponent) / 3
            oldDarkSnapshot = brightness < 0.35
        }
        check("appearance_system_fade_uses_old_snapshot", systemFadeOverlay != nil && oldDarkSnapshot && !appearance.resolvedDark)
        let systemCleanup = Date().addingTimeInterval(2.6)
        while content.subviews.contains(where: { $0 is AppearanceFadeOverlay }) && Date() < systemCleanup {
            RunLoop.main.run(until: Date().addingTimeInterval(0.03))
        }
        AppearanceMotion.overrideForTesting = true
        NSApp.appearance = nil
        appearance.set(.dark, in: window, animated: false)
        check("appearance_system_fade_cleans", !content.subviews.contains { $0 is AppearanceFadeOverlay }
              && !content.subviews.contains { $0 is AppearanceWashView })

        // Reduced motion: immediate theme and pill change, no fade or wash.
        AppearanceMotion.overrideForTesting = true
        changeAppearance(.light, from: appearanceControl)
        check("appearance_reduced_motion_immediate", appearance.preference == .light && appearanceControl.preference == .light
              && appearanceControl.isAnimationSettled && !content.subviews.contains { $0 is AppearanceFadeOverlay }
              && !content.subviews.contains { $0 is AppearanceWashView })
        appearance.set(.dark, in: window, animated: false)
        AppearanceMotion.overrideForTesting = savedMotion
    }
}
