# Proposal

## Why

NepType's app screens are fixed to the dark Graphite palette on iPhone, Android, Mac
and Windows, regardless of the system setting. People whose phone or computer is in
light mode still get a dark typing pad, setup guide, help sheets, word reports, voice
practice and microphone screens. Issue #402 asks for a light theme with a switch built
from the sun and moon of Nepal's flag, following Sanam Pakuwal's
[Nepali theme toggle](https://nepali-theme-toggle.sanam.me).

The reference is a web component with React and Flutter packages, so it cannot be
dropped into these native apps. Its artwork and behaviour can be adapted natively. It
is MIT licensed, Copyright (c) 2026 Sanam Pakuwal, and must be credited. The website is
covered by a separate change (`website-light-dark-theme`); #402 is only the apps.

## What Changes

- **Shared light and dark app palette.** Replace fixed Graphite colours on app screens
  with semantic tokens resolved for light or dark. Dark keeps the current Graphite
  values; light is a warm neutral Graphite companion with the existing brand blue.
  Every app screen follows the palette: typing pad, setup guide and its drawn demo
  pictures, help/settings, word report, voice practice and microphone screens, update
  banners, dialogs and onboarding prompts.
- **System, Light or Dark, remembered per device.** Add an appearance preference
  (`system`, `light`, `dark`) stored locally on each platform. System follows the OS
  setting, including changes while the app is open. Changes apply immediately with no
  restart. Nothing is synced or sent anywhere.
- **Native flag sun/moon toggle.** Draw the sun and moon from Sanam's reference
  natively on each platform with the reference geometry, colours and transitions:
  - desktop (Mac, Windows) typing pad header: compact three-part segmented control for
    Light, System and Dark (sun, half-disc System, moon);
  - phone (iPhone, Android) typing pad headers: the reference `switch` variant — a short track
    with a sliding crimson knob carrying the sun or moon — which flips Light/Dark
    immediately. When the preference is System, tapping sets the explicit opposite
    of the current resolved appearance. There is no bottom sheet or appearance
    sheet;
  - settings/help and the setup guide on Android, iPhone and Mac: an Appearance
    section with the labelled Light/System/Dark segmented control and current state
    (this is where System is chosen on phones). Windows has no setup guide or settings
    dialog: its pad/tray menu gets an Appearance submenu with System, Light and Dark.
- **Subtle day/night atmosphere.** App windows get the reference's quiet sky wash: warm
  dawn glow and fine rays in light, a cool glow and scattered stars in dark. Changing
  appearance cross-fades the window with a short warm dawn wash toward light and cool
  dusk wash toward dark, while the pressed toggle animates crisply above the fade.
- **Accessibility.** Controls expose spoken labels and selected/checked state, work
  from the keyboard on desktop, show a visible focus ring, respect reduced motion
  (instant change, no fade or knob travel) and let Windows high contrast override the
  palette. The contrast pairs listed in the design and spec meet WCAG AA; decorative
  dividers and the flag-blue artwork fill are not used as text or the only control
  boundary.
- **Appearance changes keep work intact.** Switching appearance only repaints; the
  typed draft, Nepali output, spelling choices, caret/selection, focus, undo/redo
  history and setup progress stay exactly as they were.
- **Setup art from tokens.** The drawn setup/demo pictures use the palette rather than
  separate light and dark bitmaps or videos. Existing text and social images that
  show the apps are not re-rendered as part of this change.
- **Keyboards stay unchanged.** Keyboards, key layouts, candidate/word rows and
  keyboard theming are unchanged. Linux preview and engine/dictionaries remain out of
  scope.
- **Credit and licence.** Add `nepali-theme-toggle` (MIT, Copyright (c) 2026 Sanam
  Pakuwal) to `THIRD_PARTY_NOTICES.md` with its copyright, licence text and source,
  noting that its glyph artwork and interaction design are adapted natively in the
  apps.

### Visible changes

- Light mode adds a warm off-white background, white surfaces, dark graphite ink and
  the existing blue brand accents on every app screen. Dark mode remains Graphite,
  with the flag toggle dimmed to deep crimson so it is not too bright at night.
- The typing pad header gains the flag control: a three-part Light/System/Dark
  segmented control on Mac and Windows, and the track-and-knob sun/moon switch on
  iPhone and Android. The header layout stays compact and keeps all existing
  controls. Phone headers do not open a sheet; the setup guide header stays clean
  and leaves appearance to its Appearance card.
- Android, iPhone and Mac settings/help and setup show an Appearance section with the
  Light/System/Dark segmented control; Windows shows an Appearance submenu in its pad
  and tray menus.
- Setup guide pictures, word report, voice practice and microphone screens, banners,
  dialogs and help sheets are readable and styled in both appearances.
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
   phone typing pads use the reference track-and-knob switch in the header (no bottom
   sheet), while phone setup headers stay clean; settings/help and setup carry the
   labelled Appearance section, including System on phones; Windows uses the
   Appearance submenu in its pad/tray menu.
4. **Setup pictures and videos:** redraw the in-app drawn setup art from tokens in both
   themes; do not produce separate light/dark video assets.
5. **Platform order:** Android first (theme is centralized in `Theme.kt`), then iOS,
   Mac and Windows. Linux preview stays out of scope.

## Capabilities

### New Capabilities

- `app-appearance`: shared light/dark palette, per-device appearance preference,
  native flag toggle, atmosphere and transition, setup art styling, state preservation
  and accessibility across the native app screens.

### Modified Capabilities

None. Existing keyboard, setup flow and typing-pad behaviour specs keep their rules;
this change only adds appearance rules to app surfaces.

## Impact

- Android: `platforms/android/app/src/main/java/app/neptype/keyboard/ui/Theme.kt`
  (add resolved theme tokens while keeping existing `SetupStyle.blue` and
  `SetupStyle.ring` values for the IME keyboard), app screens in
  `app/MainActivity.kt`, `SetupActivity.kt`, `SetupDemo.kt`, `HelpActivity.kt`,
  `KeyboardSetup.kt`, `VoicePracticePage.kt`, `MicPermissionActivity.kt`, their
  drawables/assets as needed, and JVM tests. `KeyboardColors`, IME keyboard views
  (`KeyboardView`, `SettingsPanel`, `VoicePanel`) and keyboard colors stay unchanged.
- iPhone: `platforms/ios/NepTypeMobile/AppDelegate.swift`, `KeyboardSetup.swift`,
  `SetupDemo.swift`, `WordReport.swift`, `ReviewRequest.swift`, new appearance
  store/palette/control files, and tests in `platforms/ios/NepTypeMobile/Tests/`.
  The keyboard extension target is unchanged.
- Mac: `Sources/NepaliKeyboard/main.swift` (and focused new Swift files if it grows),
  windows, alerts, popovers, word report, `VoicePracticeWindow.swift` and
  smoke/contrast tests. The input source (`Sources/NepTypeInput`) and candidate/word
  row appearance stay unchanged.
- Windows: `platforms/windows/main.cpp` for palette, control drawing, title bar,
  dialogs, pad/tray Appearance menu, state persistence and Win32 tests/build, and
  `platforms/windows/voice/voice_window.cpp` / `voice_app.cpp` for the voice practice
  and microphone screens. TSF keyboard window and candidate list styling stay
  unchanged.
- `THIRD_PARTY_NOTICES.md`: new Sanam Pakuwal / `nepali-theme-toggle` MIT entry for
  the native app adaptations.
- No engine, dictionary, network, typed-text or analytics changes. Appearance is
  stored only in each platform's local preferences/state location.
- Verification: light and dark screenshots on a small and a large screen for each
  platform in the PR (per repository rules), plus keyboard-unchanged checks,
  persistence across restart, system-change following, draft/caret/undo preservation,
  reduced motion, keyboard focus and Windows high contrast.
