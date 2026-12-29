# Tasks

Implementation order is Android, iPhone, Mac, Windows. Each platform keeps
keyboards/word rows unchanged and is verified in both appearances before moving on.
Check off tasks as they are implemented; keep the scope and defaults in `proposal.md`
once the maintainer confirms the decisions listed there.

## 1. Shared credit and reference assets

- [ ] 1.1 Add the `nepali-theme-toggle` entry to `THIRD_PARTY_NOTICES.md`: Sanam
  Pakuwal, Copyright (c) 2026, MIT licence text, source URL, and a note that the sun,
  moon, System geometry, colours and toggle behaviour are adapted natively in the apps.
- [ ] 1.2 Record the reference glyph paths/constants and toggle geometry in a small
  per-platform comment or source reference so each native implementation can be
  checked against the MIT reference without adding the web/Flutter package as a
  dependency.

## 2. Android (first)

- [ ] 2.1 Replace the fixed `Graphite` / `SetupStyle` constants in
  `platforms/android/app/src/main/java/app/neptype/keyboard/ui/Theme.kt` with resolved
  `AppTheme` light/dark semantic tokens (background, surfaces, ink, muted, faint,
  lines, accent/onAccent, accentSoft, link, brandBlue, ring, tints, success, warning,
  chip, segmented track/active, crimson, flagBlue, emblem, hairline); keep the dark
  values matching current Graphite and add JVM tests for token resolution and WCAG AA
  contrast of text, muted text, links and control boundaries in both palettes.
- [ ] 2.2 Add `AppearancePreference` (`system`, `light`, `dark`), local
  SharedPreferences store in the existing `"neptype"` prefs under `appearance`, and a
  resolver that follows `Configuration.UI_MODE_NIGHT_MASK` and reacts to activity
  `uiMode` configuration changes; implement the upgrade default (existing installs
  stay Dark once, fresh installs default System), invalid-value fallback, and JVM
  tests for parsing, persistence, default/migration and System resolution.
- [ ] 2.3 Add the native flag artwork and controls: segmented Light/System/Dark
  control (crimson thumb, sun/half-disc/moon glyphs, 450 ms thumb slide, focus ring,
  radio semantics, arrow/Home/End/Space-Enter keys) and round sun/moon button (crimson
  disc, flag-blue rim, sun/moon cross-fade/rotate, 44dp touch target, switch
  semantics); include the appearance sheet with current-state text and accessibility
  labels/states.
- [ ] 2.4 Apply the resolved palette across app screens and custom views in
  `MainActivity.kt`, `SetupActivity.kt`, `SetupDemo.kt`, `HelpActivity.kt`,
  `KeyboardSetup.kt` and shared helpers (window/status/navigation bar, panels,
  suggestions, fields, dialogs, banners, report/help sheets, progress and drawn setup
  art); add the ambient day/night layer and dawn/dusk fade transition with reduced
  motion respected. Do not modify `KeyboardColors`, `KeyboardView`, the IME service or
  keyboard keys.
- [ ] 2.5 Add the header placement (segmented control on wide/header layouts if
  applicable, otherwise round button + sheet) and the Appearance card in the setup
  guide; verify persistence across process restart, live system-theme changes,
  TalkBack labels/states, keyboard operation on a hardware keyboard, reduced motion
  and both theme screenshots on small and large screens.

## 3. iPhone

- [ ] 3.1 Add a small appearance module in `platforms/ios/NepTypeMobile/` with light
  and dark `AppTheme` tokens matching the shared palette, `AppearancePreference` and
  a `UserDefaults.standard` store (key `neptypeAppearance`) with the agreed
  default/migration rule and System resolution from `UITraitCollection`, observing
  trait changes.
- [ ] 3.2 Replace fixed `Graphite` / `SetupStyle` colour usage and forced
  `.dark` / `overrideUserInterfaceStyle = .dark` app overrides in `AppDelegate.swift`,
  `KeyboardSetup.swift`, `WordReport.swift`, `ReviewRequest.swift`, setup/haptic/help
  sheets and update banners with resolved tokens; keep the keyboard extension target
  untouched.
- [ ] 3.3 Implement the native round sun/moon header button, appearance sheet
  (Light/System/Dark segmented control + current state), Appearance row in
  settings/help, and Appearance card in the setup guide; include the ambient
  day/night layer (light rays/dark stars) and the dawn/dusk fade transition with
  reduced motion disabled.
- [ ] 3.4 Redraw `SetupDemo.swift` illustrations from palette tokens; update
  `Tests/ContainerHost.swift` assertions that expect forced dark (for example
  `graphite_dark_appearance`) to test Light/Dark/System, migration/persistence,
  sheet/button behaviour and both-palette contrast; add accessibility checks for
  labels, states, focus and reduced motion.

## 4. Mac

- [ ] 4.1 Add the Mac appearance palette/store to `Sources/NepaliKeyboard/` (new
  focused file or main.swift): light/dark tokens, `UserDefaults.standard` key
  `neptypePadAppearance`, migration/default and System resolution from
  `NSApp.effectiveAppearance` with change observation.
- [ ] 4.2 Replace fixed Graphite constants and forced `.darkAqua` appearances for
  the typing pad, guide alerts, settings popover, practice/ready windows, word report
  and dialogs with resolved tokens; keep the input source (`Sources/NepTypeInput`)
  and candidate/word row unchanged.
- [ ] 4.3 Add the native segmented Light/System/Dark control to the typing pad
  header and an Appearance row in the settings popover/menu with current-state text,
  keyboard focus/arrow/Space-Enter/Escape support; draw the flag sun/System/moon
  glyphs and crimson thumb natively with the reference motion and dim night colours.
- [ ] 4.4 Add the ambient dawn/dusk layer and fade transition (lifted toggle, reduced
  motion skipped); update smoke tests
  (`night_shift_appearance` and related) and contrast tests to cover light and dark,
  persistence across restart, live system changes and accessibility labels/states;
  capture small/large window screenshots in both appearances.

## 5. Windows

- [ ] 5.1 Add resolved light/dark palette tokens and an appearance preference store
  in `platforms/windows/` using the existing `%LOCALAPPDATA%\NepType` state folder
  key `appearance` with default/migration and System resolution from the Windows app
  theme; refresh on `WM_SETTINGCHANGE` / `WM_THEMECHANGED`.
- [ ] 5.2 Replace fixed `COLORREF`/brush globals in `platforms/windows/main.cpp` with
  theme-selected colours and rebuild brushes on appearance change; theme owner-drawn
  controls, menus, dialogs, edit/status controls, banners, word report and keyboard
  setup dialogs; update the DWM title bar dark/light attribute from the resolved
  appearance. Do not modify the TSF keyboard or candidate window styling.
- [ ] 5.3 Draw the native segmented Light/System/Dark header control and Appearance
  section in the pad/settings dialog with the reference flag glyphs, crimson thumb,
  dim dark colours, keyboard focus/arrow/Space-Escape support and accessibility
  labels/states; add the ambient atmosphere and dawn/dusk fade where practical.
- [ ] 5.4 Implement Windows high contrast detection (`SPI_GETHIGHCONTRAST`) so system
  colours override the custom palette while the preference stays saved; restore the
  saved appearance when high contrast turns off. Extend C++/CTest checks for
  preference parsing/defaults, token selection and high-contrast fallback, and verify
  both appearances on a small and large Windows viewport.

## 6. Cross-platform verification and wrap-up

- [ ] 6.1 Verify on every platform: Light, System and Dark persist across restart;
  System follows live OS changes; the toggle/sheet/settings/setup controls apply
  changes immediately; reduced motion is immediate; Windows high contrast wins.
- [ ] 6.2 Verify keyboards and word rows are visually unchanged on Android, iPhone,
  Mac input source and Windows TSF; check typed text, suggestions, menus and setup
  flows still work in both appearances.
- [ ] 6.3 Capture light and dark screenshots on small and large screens for each
  platform (typing pad, setup, help/settings, word report) and attach them to the
  implementation PR from the `pr-screenshots` branch, not the change branch, per
  `CLAUDE.md`; run the relevant platform tests and contrast checks.
- [ ] 6.4 Update the spec if maintainer feedback changes defaults, toggle placement,
  setup-art scope or platform order; then sync and archive in the code PR.
