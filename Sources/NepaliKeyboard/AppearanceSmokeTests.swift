import AppKit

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
            "local.neptype.appearance-manager.\(UUID().uuidString)"
        ]
        let defaults = suites.map { UserDefaults(suiteName: $0)! }
        defer {
            for (index, suite) in suites.enumerated() {
                defaults[index].removePersistentDomain(forName: suite)
                try? FileManager.default.removeItem(at: FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Preferences/\(suite).plist"))
            }
        }
        let freshDefaults = defaults[0], existingDefaults = defaults[1], draftDefaults = defaults[2], invalidDefaults = defaults[3], restartDefaults = defaults[4]

        let fresh = AppearanceStore(defaults: freshDefaults, hasLegacyData: { false })
        check("appearance_fresh_defaults_to_system", fresh.read() == .system && freshDefaults.string(forKey: AppearanceStore.key) == "system")
        existingDefaults.set(true, forKey: "neptypePadGuideSeen")
        let existing = AppearanceStore(defaults: existingDefaults, hasLegacyData: { false })
        check("appearance_existing_keeps_dark", existing.read() == .dark && existingDefaults.string(forKey: AppearanceStore.key) == "dark")
        let draft = AppearanceStore(defaults: draftDefaults, hasLegacyData: { true })
        check("appearance_draft_keeps_dark", draft.read() == .dark && draftDefaults.string(forKey: AppearanceStore.key) == "dark")
        let digitsSuite = "local.neptype.appearance-digits.\(UUID().uuidString)"
        let digitsDefaults = UserDefaults(suiteName: digitsSuite)!
        digitsDefaults.set(true, forKey: "neptypePadNepaliDigits")
        check("appearance_legacy_digits_keeps_dark", AppearanceStore(defaults: digitsDefaults, hasLegacyData: { false }).read() == .dark)
        digitsDefaults.removePersistentDomain(forName: digitsSuite)
        invalidDefaults.set("sepia", forKey: AppearanceStore.key)
        check("appearance_invalid_falls_back_system", AppearanceStore(defaults: invalidDefaults, hasLegacyData: { false }).read() == .system)
        invalidDefaults.set("sepia", forKey: AppearanceStore.key)
        invalidDefaults.set(true, forKey: "neptypePadTextSize")
        check("appearance_invalid_existing_falls_back_dark", AppearanceStore(defaults: invalidDefaults, hasLegacyData: { false }).read() == .dark)

        fresh.write(.light)
        check("appearance_persists_choice", fresh.read() == .light)
        restartDefaults.set("dark", forKey: AppearanceStore.key)
        check("appearance_restores_after_restart", AppearanceStore(defaults: restartDefaults, hasLegacyData: { false }).read() == .dark)

        // A live System manager resolves from the device and updates in place.
        let managerDefaults = defaults[5]
        managerDefaults.set("system", forKey: AppearanceStore.key)
        let manager = AppearanceManager(store: AppearanceStore(defaults: managerDefaults, hasLegacyData: { false }), systemDark: false)
        check("appearance_system_resolves_light", !manager.resolvedDark && manager.palette.isDark == false && manager.windowAppearance == nil)
        manager.refreshSystemAppearance(dark: true)
        check("appearance_system_follows_live_change", manager.resolvedDark && manager.palette.isDark && manager.preference == .system)
        manager.store.write(.dark)
        let explicitManager = AppearanceManager(store: AppearanceStore(defaults: managerDefaults, hasLegacyData: { false }), systemDark: false)
        check("appearance_manager_applies_explicit_style", explicitManager.preference == .dark && explicitManager.windowAppearance?.name == .darkAqua
              && explicitManager.resolvedDark && explicitManager.palette.isDark)
        _ = manager

        // Header control and its accessible radio options.
        let savedMotion = AppearanceMotion.overrideForTesting
        defer {
            AppearanceMotion.overrideForTesting = savedMotion
            appearanceTestDefaults?.set(AppearancePreference.dark.rawValue, forKey: AppearanceStore.key)
            appearance.set(.dark, in: window, animated: false)
            window.makeFirstResponder(input)
        }
        AppearanceMotion.overrideForTesting = true
        appearance.set(.dark, in: window, animated: false)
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
        check("appearance_keyboard_escape", window.firstResponder !== appearanceControl)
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
            check("appearance_settings_row", entry.window != nil && entry.control.preference == .dark && entryFits())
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
            appearance.refreshSystemAppearance(dark: !originalSystemDark)
            let flipped = "Following this device (\(appearance.resolvedDark ? "dark" : "light") now)"
            check("appearance_live_system_updates_controls", appearanceControl.dark == appearance.resolvedDark
                  && entry.control.dark == appearance.resolvedDark && fields().contains(flipped))
            appearance.refreshSystemAppearance(dark: originalSystemDark)
            check("appearance_system_restores_controls", appearanceControl.dark == appearance.resolvedDark && fields().contains(detail))
            modeInfoPopover?.performClose(nil)
        } else {
            check("appearance_settings_row", false)
            check("appearance_settings_state_dark", false)
            check("appearance_settings_changes_pad", false)
            check("appearance_settings_state_light", false)
            check("appearance_header_syncs_settings", false)
            check("appearance_settings_state_system", false)
            check("appearance_live_system_updates_controls", false)
            check("appearance_system_restores_controls", false)
        }
        appearance.set(.dark, in: window, animated: false)

        // Same resolved appearance (Light -> System on a light Mac) slides the pill without a window fade.
        AppearanceMotion.overrideForTesting = true
        appearance.refreshSystemAppearance(dark: false)
        appearance.set(.light, in: window, animated: false)
        let content = window.contentView!
        changeAppearance(.system, from: appearanceControl)
        check("appearance_same_resolved_no_fade", appearance.preference == .system && !appearance.resolvedDark
              && !content.subviews.contains { $0 is AppearanceFadeOverlay } && appearanceControl.preference == .system
              && appearanceControl.isAnimationSettled)
        appearance.set(.dark, in: window, animated: false)
        appearance.refreshSystemAppearance(dark: AppearanceManager.currentSystemDark())

        // Animated theme change: old snapshot + wash fade over 600 ms, then clean up.
        appearance.set(.dark, in: window, animated: false)
        AppearanceMotion.overrideForTesting = false
        let beforeFade = Date()
        changeAppearance(.light, from: appearanceControl)
        let overlays = content.subviews
        check("appearance_fade_overlay_added", appearance.preference == .light && appearance.resolvedDark == false
              && overlays.contains { $0 is AppearanceFadeOverlay } && overlays.contains { $0 is AppearanceWashView })
        let deadline = Date().addingTimeInterval(2)
        while content.subviews.contains(where: { $0 is AppearanceFadeOverlay }) && Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.03))
        }
        check("appearance_fade_overlay_removed", !content.subviews.contains { $0 is AppearanceFadeOverlay }
              && !content.subviews.contains { $0 is AppearanceWashView } && Date().timeIntervalSince(beforeFade) < 2)
        appearance.set(.dark, in: window, animated: false)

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
