# Proposal

## Why

NepType's app screens are fixed to the dark Graphite palette on iPhone, Android, Mac
and Windows, regardless of the system setting. People whose phone or computer is in
light mode still get a dark typing pad, setup guide, help sheets and word reports. The
issue asks for a light theme with a switch built from the sun and moon of Nepal's flag,
following Sanam Pakuwal's
[Nepali theme toggle](https://nepali-theme-toggle.sanam.me) (#402).

The reference is a web component with React and Flutter packages, so it cannot be
dropped into these native apps. Its artwork and behaviour can be adapted natively. It
is MIT licensed, Copyright (c) 2026 Sanam Pakuwal, and must be credited.

## What Changes

- **Shared light and dark app palette.** Replace fixed Graphite colours on app screens
  with semantic tokens resolved for light or dark. Dark keeps the current Graphite
  values; light is a warm neutral Graphite companion with the existing brand blue.
  Every app screen follows the palette: typing pad, setup guide and its drawn demo
  pictures, help/settings, word report, update banners, dialogs and onboarding prompts.
- **System, Light or Dark, remembered per device.** Add an appearance preference
  (`system`, `light`, `dark`) stored locally on each platform. System follows the OS
  setting, including changes while the app is open. Changes apply immediately with no
  restart. Nothing is synced or sent anywhere.
- **Native flag sun/moon toggle.** Draw the sun and moon from Sanam's reference
  natively on each platform with the reference geometry, colours and transitions:
  - desktop (Mac, Windows) typing pad header: compact three-part segmented control for
    Light, System and Dark (sun, half-disc System, moon);
  - phone (iPhone, Android) typing pad header: round crimson disc button with the
    sun/moon, which flips light/dark and opens the compact appearance sheet containing
    the same Light/System/Dark segmented control and current state;
  - settings/help and the setup guide: an Appearance section with the labelled
    Light/System/Dark control and a line saying what is currently in effect.
- **Subtle day/night atmosphere.** App windows get the reference's quiet sky wash: warm
  dawn glow and fine rays in light, a cool glow and scattered stars in dark. Changing
  appearance cross-fades the window with a short warm dawn wash toward light and cool
  dusk wash toward dark, while the pressed toggle animates crisply above the fade.
- **Accessibility.** Controls expose spoken labels and selected/checked state, work
  from the keyboard on desktop, show a visible focus ring, respect reduced motion
  (instant change, no fade or knob travel) and let Windows high contrast override the
  palette. Text and control contrast meet WCAG AA.
- **Setup art from tokens.** The drawn setup/demo pictures use the palette rather than
  separate light and dark bitmaps or videos. Existing text and social images that
  show the apps are not re-rendered as part of this change.
- **Scope stays on app screens.** Keyboards, key layouts, candidate/word rows and
  keyboard theming are unchanged. The website, Linux preview and engine/dictionaries
  are out of scope.
- **Credit and licence.** Add `nepali-theme-toggle` (MIT, Copyright (c) 2026 Sanam
  Pakuwal) to `THIRD_PARTY_NOTICES.md` with its copyright, licence text and source,
  noting that its glyph artwork and interaction design are adapted natively.

### Visible changes

- Light mode adds a warm off-white background, white surfaces, dark graphite ink and
  the existing blue brand accents on every app screen. Dark mode remains Graphite,
  with the flag toggle dimmed to deep crimson so it is not too bright at night.
- The typing pad header gains the flag control: a three-part Light/System/Dark control
  on Mac and Windows, and the round sun/moon button plus appearance sheet on iPhone
  and Android. The header layout stays compact and keeps all existing controls.
- Settings/help and the setup guide show an Appearance section with the same control.
- Setup guide pictures, word report, banners, dialogs and help sheets are readable and
  styled in both appearances.
- Existing screenshots in docs/tests that assume dark-only apps are updated to the new
  palette choices.

### Decisions to confirm (maintainer)

These were open in #402; this proposal uses the recommended value. Please agree or
change them in spec review before code starts:

1. **Existing-user default:** existing installs keep **Dark** after updating (no
   surprise flip), while fresh installs follow **System**. Anyone can change it in
   Appearance at any time.
2. **Scope:** app screens only; keyboards and word rows stay exactly as they are now.
3. **Toggle placement:** desktop pads use the three-part segmented header control;
   phones use the round sun/moon header button and appearance sheet; settings/help and
   setup carry the Appearance section.
4. **Setup pictures and videos:** redraw the in-app drawn setup art from tokens in both
   themes; do not produce separate light/dark video assets.
5. **Platform order:** Android first (theme is centralized in `Theme.kt`), then iOS,
   Mac and Windows. Linux preview stays out of scope.

## Capabilities

### New Capabilities

- `app-appearance`: shared light/dark palette, per-device appearance preference,
  native flag toggle, atmosphere and transition, setup art styling, and accessibility
  across the native app screens.

### Modified Capabilities

None. Existing keyboard, setup flow and typing-pad behaviour specs keep their rules;
this change only adds appearance rules to app surfaces.

## Impact

- Android: `platforms/android/app/src/main/java/app/neptype/keyboard/ui/Theme.kt`
  (replace fixed `Graphite`/`SetupStyle` use with resolved theme tokens), app screens in
  `app/MainActivity.kt`, `SetupActivity.kt`, `SetupDemo.kt`, `HelpActivity.kt`,
  `KeyboardSetup.kt`, their drawables/assets as needed, and JVM tests. The separate
  `KeyboardColors` and IME keyboard views stay unchanged.
- iPhone: `platforms/ios/NepTypeMobile/AppDelegate.swift`, `KeyboardSetup.swift`,
  `SetupDemo.swift`, `WordReport.swift`, `ReviewRequest.swift`, new appearance
  store/palette/control files, and tests in `platforms/ios/NepTypeMobile/Tests/`.
  The keyboard extension target is unchanged.
- Mac: `Sources/NepaliKeyboard/main.swift` (and focused new Swift files if it grows),
  windows, alerts, popovers, word report and smoke/contrast tests. The input source
  (`Sources/NepTypeInput`) and candidate/word row appearance stay unchanged.
- Windows: `platforms/windows/main.cpp` for palette, control drawing, title bar,
  dialogs, menus, state persistence and Win32 tests/build. TSF keyboard window and
  candidate list styling stay unchanged.
- `THIRD_PARTY_NOTICES.md`: new Sanam Pakuwal / `nepali-theme-toggle` MIT entry.
- No engine, dictionary, network, analytics, account or sync changes. Appearance is
  stored only in each platform's existing local preferences/state location.
- Verification: light and dark screenshots on a small and a large screen for each
  platform in the PR (per repository rules), plus keyboard-unchanged checks,
  persistence across restart, system-change following, reduced motion, keyboard focus
  and Windows high contrast.
