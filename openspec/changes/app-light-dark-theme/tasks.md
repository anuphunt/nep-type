# Tasks

Implementation order is Android, iPhone, Mac, Windows. Each platform keeps
keyboards/word rows unchanged and is verified in both appearances before moving on.
Check off tasks as they are implemented; keep the scope and defaults in `proposal.md`
once the maintainer confirms the decisions listed there.

## 1. Shared credit and reference assets

- [x] 1.1 Add the `nepali-theme-toggle` entry to `THIRD_PARTY_NOTICES.md`: Sanam
  Pakuwal, Copyright (c) 2026, MIT licence text, source URL, and a note that the
  native apps adapt its sun, moon, System geometry, colours and toggle behaviour.
  (The website has a separate change and notice update.)
- [x] 1.2 Record the reference glyph paths/constants and toggle geometry in a small
  per-platform comment or source reference so each native implementation can be
  checked against the MIT reference without adding the web/Flutter package as a
  dependency.

## 2. Android (first)

- [x] 2.1 Add resolved `AppTheme` light/dark semantic tokens in
  `platforms/android/app/src/main/java/app/neptype/keyboard/ui/Theme.kt`
  (background, surfaces, ink, muted, faint `#6F6F69`/`#9A9A9A`, lines,
  accent/onAccent, accentSoft, link, brandBlue, ring, tints, success, warning, chip,
  segmented track/active, crimson, flagBlue, emblem, hairline); keep the dark values
  matching current Graphite and keep the existing `SetupStyle.blue` and
  `SetupStyle.ring` constants unchanged because the IME keyboard uses them. Add JVM
  tests for token resolution and the required AA contrast pairs in `design.md`.
- [x] 2.2 Add `AppearancePreference` (`system`, `light`, `dark`), local
  SharedPreferences store in the existing `"neptype"` prefs under `appearance`, and a
  resolver that follows `Configuration.UI_MODE_NIGHT_MASK` and reacts to activity
  `uiMode` configuration changes; detect existing installs from pre-existing prefs
  keys or the saved draft file before first write, default fresh installs to System,
  keep existing installs Dark once, fall back on invalid values, and add JVM tests for
  parsing, persistence, default/migration and System resolution.
- [x] 2.3 Add the native flag artwork and controls: segmented Light/System/Dark
  control for settings/setup (crimson thumb, sun/half-disc/moon glyphs, 450 ms thumb
  slide, focus ring, radio semantics, arrow/Home/End/Space-Enter keys) and the
  reference switch variant for the phone typing pad header (pill track, sliding
  crimson knob with sun/moon cross-fade/rotate, 44dp touch target, switch semantics;
  no appearance sheet or bottom sheet; tapping while System sets the explicit
  opposite resolved appearance). The setup guide header stays clean without a
  switch.
- [x] 2.4 Apply the resolved palette across app screens and custom views in
  `MainActivity.kt`, `SetupActivity.kt`, `SetupDemo.kt`, `HelpActivity.kt`,
  `KeyboardSetup.kt`, `VoicePracticePage.kt`, `MicPermissionActivity.kt` and shared
  helpers (window/status/navigation bar, panels, suggestions, fields, dialogs,
  banners, report/help sheets, progress and drawn setup art); add the ambient
  day/night layer and dawn/dusk fade transition with reduced motion respected. Do not
  modify `KeyboardColors`, `KeyboardView`, `SettingsPanel`, `VoicePanel`, the IME
  service or keyboard keys. Keep draft, caret/selection, focus and undo/redo intact
  when appearance changes.
- [x] 2.5 Add the phone typing pad header switch and the Appearance card/section in
  settings and setup with current-state text; verify
  persistence across process restart, live system-theme changes, TalkBack
  labels/states, keyboard operation on a hardware keyboard, reduced motion,
  draft/caret/undo preservation and both theme screenshots on small and large screens.
  Verified on the arm64 emulator: switch semantics/labels and radio group
  descriptions via UI Automator, Ctrl+Z/Ctrl+Shift+Z hardware undo/redo across a
  theme switch, static ambient layer, and light/dark pad, setup, help, voice
  practice and microphone screens.

## 3. iPhone

- [ ] 3.1 Add a small appearance module in `platforms/ios/NepTypeMobile/` with light
  and dark `AppTheme` tokens matching the shared palette and contrast pairs,
  `AppearancePreference` and a `UserDefaults.standard` store (key
  `neptypeAppearance`) with existing/fresh detection (pre-existing `neptype.*` keys or
  draft file) and System resolution from `UITraitCollection`, observing trait changes.
- [ ] 3.2 Replace fixed `Graphite` / `SetupStyle` colour usage and forced
  `.dark` / `overrideUserInterfaceStyle = .dark` app overrides in `AppDelegate.swift`,
  `KeyboardSetup.swift`, `WordReport.swift`, `ReviewRequest.swift`, setup/haptic/help
  sheets and update banners with resolved tokens; keep the keyboard extension target
  untouched.
- [ ] 3.3 Implement the native reference switch in the phone typing pad header
  (setup header stays clean; no bottom sheet), the Appearance section in settings/help and the setup card
  (Light/System/Dark segmented control + current state), and the System tap rule for
  the header switch; include the ambient day/night layer (light rays/dark stars) and
  the dawn/dusk fade transition with reduced motion disabled.
- [ ] 3.4 Redraw `SetupDemo.swift` illustrations from palette tokens; update
  `Tests/ContainerHost.swift` assertions that expect forced dark (for example
  `graphite_dark_appearance`) to test Light/Dark/System, migration/persistence,
  switch and segmented-control behaviour, draft/caret/undo preservation and
  both-palette contrast; add accessibility checks for labels, states, focus and
  reduced motion.

## 4. Mac

- [x] 4.1 Add the Mac appearance palette/store to `Sources/NepaliKeyboard/` (new
  focused file or main.swift): light/dark tokens and contrast pairs,
  `UserDefaults.standard` key `neptypePadAppearance`, existing/fresh detection from
  prior pad keys or LocalExperience draft/learned data, and System resolution from
  `NSApp.effectiveAppearance` with change observation.
- [x] 4.2 Replace fixed Graphite constants and forced `.darkAqua` appearances for
  the typing pad, guide alerts, settings popover, practice/ready windows,
  `VoicePracticeWindow.swift`, word report and dialogs with resolved tokens; keep the
  input source (`Sources/NepTypeInput`) and candidate/word row unchanged; preserve
  draft/caret/undo when appearance changes.
- [x] 4.3 Add the native segmented Light/System/Dark control to the typing pad
  header and an Appearance row in the settings popover/menu with current-state text,
  keyboard focus/arrow/Space-Enter/Escape support; draw the flag sun/System/moon
  glyphs and crimson thumb natively with the reference motion and dim night colours.
- [x] 4.4 Add the ambient dawn/dusk layer and fade transition (lifted toggle, reduced
  motion skipped); update smoke tests (`night_shift_appearance` and related) and
  contrast tests to cover light and dark, persistence across restart, live system
  changes, accessibility labels/states and draft/caret/undo preservation; capture
  small/large window screenshots in both appearances including voice practice.

## 5. Windows

- [x] 5.1 Add resolved light/dark palette tokens (including the required contrast
  pairs) and an appearance preference store in `platforms/windows/` using the existing
  `%LOCALAPPDATA%\NepType` state folder key `appearance`; detect existing installs
  from earlier saved files there before first write, default fresh installs to
  System, keep existing installs Dark once, and resolve System from the Windows app
  theme; refresh on `WM_SETTINGCHANGE` / `WM_THEMECHANGED`.
- [x] 5.2 Replace fixed `COLORREF`/brush globals in `platforms/windows/main.cpp` with
  theme-selected colours and rebuild brushes on appearance change; theme owner-drawn
  controls, pad/tray menus, dialogs, edit/status controls, banners, word report and
  keyboard setup message boxes' surrounding UI; update the DWM title bar dark/light
  attribute. Theme the voice practice and microphone screens in
  `platforms/windows/voice/voice_window.cpp` and `voice_app.cpp`. Do not modify the
  TSF keyboard or candidate window styling; preserve draft/caret/undo on appearance
  change.
- [x] 5.3 Draw the native segmented Light/System/Dark header control and add an
  Appearance submenu (System/Light/Dark radio items with current check mark) to the
  pad and tray menus — Windows has no setup guide or settings dialog; system message
  boxes stay OS-drawn. Include keyboard focus/arrow/Space/Escape support and
  accessibility labels/states; add the ambient atmosphere and dawn/dusk fade where
  practical.
- [x] 5.4 Implement Windows high contrast detection (`SPI_GETHIGHCONTRAST`) so system
  colours override the custom palette while the preference stays saved; restore the
  saved appearance when high contrast turns off. Extend C++/CTest checks for
  preference parsing/defaults, token selection, contrast pairs, draft/caret/undo
  preservation and high-contrast fallback; verify both appearances on a small and
  large Windows viewport.

## 6. Cross-platform verification and wrap-up

- [ ] 6.1 Verify on every platform: Light, System and Dark persist across restart;
  System follows live OS changes; header switches/segmented controls/settings/setup/
  Windows menu controls apply changes immediately; reduced motion is immediate;
  Windows high contrast wins.
- [ ] 6.2 Verify keyboards and word rows are visually unchanged on Android, iPhone,
  Mac input source and Windows TSF, including Android's existing `SetupStyle.blue` and
  `SetupStyle.ring` keyboard colours; check typed text, suggestions, menus and setup
  flows still work in both appearances.
- [ ] 6.3 Verify that switching appearance mid-typing keeps the draft, output,
  spelling choices, caret/selection, focus, undo/redo history and setup page on every
  platform.
- [ ] 6.4 Capture light and dark screenshots on small and large screens for each
  platform (typing pad, setup, help/settings, word report, voice practice and
  microphone screens) and attach them to the implementation PR from the
  `pr-screenshots` branch, not the change branch, per `CLAUDE.md`; run the relevant
  platform tests and contrast checks.
- [ ] 6.5 Update the spec if maintainer feedback changes defaults, toggle placement,
  setup-art scope or platform order; then sync and archive in the code PR.
