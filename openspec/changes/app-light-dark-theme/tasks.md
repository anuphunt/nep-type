# Tasks

Implementation order is Android, iPhone, Mac, Windows. Each platform keeps
keyboards/word rows unchanged and is verified in both appearances before moving on.
Check off tasks as they are implemented; keep the scope and defaults in `proposal.md`
once the maintainer confirms the decisions listed there.

## 1. Shared credit and reference assets

- [ ] 1.1 Add the `nepali-theme-toggle` entry to `THIRD_PARTY_NOTICES.md`: Sanam
  Pakuwal, Copyright (c) 2026, MIT licence text, source URL, and a note that the
  website uses the web package and the native apps adapt its sun, moon, System
  geometry, colours and toggle behaviour.
- [ ] 1.2 Record the reference glyph paths/constants and toggle geometry in a small
  per-platform comment or source reference so each native implementation can be
  checked against the MIT reference without adding the web/Flutter package as a
  native dependency.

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
  control for settings/setup (crimson thumb, sun/half-disc/moon glyphs, 450 ms thumb
  slide, focus ring, radio semantics, arrow/Home/End/Space-Enter keys) and the
  reference switch variant for phone headers (pill track, sliding crimson knob with
  sun/moon cross-fade/rotate, 44dp touch target, switch semantics; no appearance
  sheet or bottom sheet; tapping while System sets the explicit opposite resolved
  appearance).
- [ ] 2.4 Apply the resolved palette across app screens and custom views in
  `MainActivity.kt`, `SetupActivity.kt`, `SetupDemo.kt`, `HelpActivity.kt`,
  `KeyboardSetup.kt` and shared helpers (window/status/navigation bar, panels,
  suggestions, fields, dialogs, banners, report/help sheets, progress and drawn setup
  art); add the ambient day/night layer and dawn/dusk fade transition with reduced
  motion respected. Do not modify `KeyboardColors`, `KeyboardView`, the IME service or
  keyboard keys.
- [ ] 2.5 Add the phone-header switch (typing pad and setup headers) and the
  Appearance card/section in settings and setup with current-state text; verify
  persistence across process restart, live system-theme changes, TalkBack
  labels/states, keyboard operation on a hardware keyboard, reduced motion and both
  theme screenshots on small and large screens.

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
- [ ] 3.3 Implement the native reference switch in phone headers (typing pad and
  setup; no bottom sheet), the Appearance section in settings/help and the setup
  card (Light/System/Dark segmented control + current state), and the System tap
  rule for the header switch; include the ambient day/night layer (light rays/dark
  stars) and the dawn/dusk fade transition with reduced motion disabled.
- [ ] 3.4 Redraw `SetupDemo.swift` illustrations from palette tokens; update
  `Tests/ContainerHost.swift` assertions that expect forced dark (for example
  `graphite_dark_appearance`) to test Light/Dark/System, migration/persistence,
  switch and segmented-control behaviour and both-palette contrast; add
  accessibility checks for labels, states, focus and reduced motion.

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

## 6. Website

- [ ] 6.1 Add the reference web package (`nepali-theme-toggle`, pinned) to
  `landing-page/package.json` and update `package-lock.json`; ensure the Netlify
  build (`npm test && node build.mjs`) installs it deterministically and the MIT
  notice is already in `THIRD_PARTY_NOTICES.md`.
- [ ] 6.2 Update `landing-page/build.mjs` and the shared header template
  (`index.html`) so every public page (English and Nepali homepage, downloads,
  guides, articles, FAQ and legal pages) emits the package's inline no-flash
  `themeScript()` in `<head>` before stylesheets and renders one
  `nepali-theme-toggle` segmented control (Light/System/Dark, `transition="fade"`,
  `night="dim"`, `data-theme` + `storage-key="theme"`) in the site header, loading
  the element definition on the client; keep the header toggle reachable on desktop
  and mobile without clipping the brand, language link, menu or download button.
- [ ] 6.3 Add the shared light palette tokens to `landing-page/styles.css` /
  `final.css` for the public `.final-site` pages and keep the current Graphite
  values under `[data-theme="dark"]`; style backgrounds, surfaces, text, rules,
  cards, forms, dialogs, typing pad and footer in both languages and appearances.
  Leave hidden design-review pages and product/social images unchanged.
- [ ] 6.4 Extend `landing-page/tests/` and browser verification for generated head
  script order, one header toggle on every localized public page, stored-theme no
  flash, mobile header/menu reachability, keyboard/reduced-motion behavior, contrast
  in both themes, and unchanged typed-text/analytics privacy. Run
  `npm --prefix landing-page test` and `npm --prefix landing-page run
  homepage:verify-browser` after a production build, and capture small/large light
  and dark screenshots of the homepage and a content page.

## 7. Cross-platform verification and wrap-up

- [ ] 7.1 Verify on every platform and the website: Light, System and Dark persist
  across restart/reload; System follows live OS changes; header switches/segmented
  controls/settings/setup controls apply changes immediately; reduced motion is
  immediate; Windows high contrast wins; website pages never flash the wrong theme.
- [ ] 7.2 Verify keyboards and word rows are visually unchanged on Android, iPhone,
  Mac input source and Windows TSF; check typed text, suggestions, menus and setup
  flows still work in both appearances; website typing pad, copy, report, analytics
  and localization remain unchanged.
- [ ] 7.3 Capture light and dark screenshots on small and large screens for each
  platform and the website (typing pad, setup, help/settings, word report; homepage
  and a content page in both languages) and attach them to the implementation PR
  from the `pr-screenshots` branch, not the change branch, per `CLAUDE.md`; run the
  relevant platform and website tests and contrast checks.
- [ ] 7.4 Update the spec if maintainer feedback changes defaults, toggle placement,
  setup-art scope, website scope or platform order; then sync and archive in the
  code PR.
