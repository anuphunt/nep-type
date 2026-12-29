# Proposal

## Why

NepType's app screens are fixed to the dark Graphite palette on iPhone, Android, Mac
and Windows, and the website (neptype.com) is fixed to the same dark Graphite look,
regardless of the system setting. People whose phone or computer is in light mode
still get a dark typing pad, setup guide, help sheets, word reports and website pages.
The issue asks for a light theme with a switch built from the sun and moon of Nepal's
flag, following Sanam Pakuwal's
[Nepali theme toggle](https://nepali-theme-toggle.sanam.me) (#402). The website was
originally listed as out of scope in #402, but it is included here so the site and
apps share one light/dark appearance.

The reference is a web component with React and Flutter packages, so it cannot be
dropped into these native apps. Its artwork and behaviour can be adapted natively. It
is MIT licensed, Copyright (c) 2026 Sanam Pakuwal, and must be credited.

## What Changes

- **Shared light and dark palette.** Replace fixed Graphite colours on app screens and
  website pages with semantic tokens resolved for light or dark. Dark keeps the current
  Graphite values; light is a warm neutral Graphite companion with the existing brand
  blue. Every app screen follows the palette: typing pad, setup guide and its drawn
  demo pictures, help/settings, word report, update banners, dialogs and onboarding
  prompts. The website's public pages (homepage, downloads, guides, articles, FAQ and
  legal pages in both languages) follow the same light/dark palette.
- **System, Light or Dark, remembered per device.** Add an appearance preference
  (`system`, `light`, `dark`) stored locally on each platform and in the browser's
  local storage on the website. System follows the OS setting, including changes while
  the app or page is open. Changes apply immediately with no restart or reload, and no
  flash of the wrong theme on website load. Nothing is synced or sent anywhere.
- **Native flag sun/moon toggle.** Draw the sun and moon from Sanam's reference
  natively on each app platform with the reference geometry, colours and transitions:
  - desktop (Mac, Windows) typing pad header: compact three-part segmented control for
    Light, System and Dark (sun, half-disc System, moon);
  - phone (iPhone, Android) headers: the reference `switch` variant — a short track
    with a sliding crimson knob carrying the sun or moon — which flips Light/Dark
    immediately. When the preference is System, tapping sets the explicit opposite
    of the current resolved appearance. There is no bottom sheet or appearance
    sheet;
  - settings/help and the setup guide: an Appearance section with the labelled
    Light/System/Dark segmented control and a line saying what is currently in
    effect (this is where System is chosen on phones).
- **Website uses the official web component.** Add Sanam's `nepali-theme-toggle`
  package to the website build, put its no-flash theme script in the document head
  before stylesheets, and place the reference Light/System/Dark segmented control in
  the site header (reachable on desktop and mobile without clipping existing
  navigation). It drives `data-theme` on the page; the site keeps its existing
  localStorage theme key shared with the head script and toggles, and its existing
  analytics/privacy rules stay intact.
- **Subtle day/night atmosphere.** App windows get the reference's quiet sky wash: warm
  dawn glow and fine rays in light, a cool glow and scattered stars in dark. Changing
  appearance cross-fades the window with a short warm dawn wash toward light and cool
  dusk wash toward dark, while the pressed toggle animates crisply above the fade.
  Website pages use the reference's page-turn fade between themes (and reduced-motion
  fallback).
- **Accessibility.** Controls expose spoken labels and selected/checked state, work
  from the keyboard on desktop, show a visible focus ring, respect reduced motion
  (instant change, no fade or knob travel) and let Windows high contrast override the
  palette. Text and control contrast meet WCAG AA.
- **Setup art from tokens.** The drawn setup/demo pictures use the palette rather than
  separate light and dark bitmaps or videos. Existing text and social images that
  show the apps are not re-rendered as part of this change.
- **Keyboards stay unchanged.** Keyboards, key layouts, candidate/word rows and
  keyboard theming are unchanged. Linux preview and engine/dictionaries remain out of
  scope.
- **Credit and licence.** Add `nepali-theme-toggle` (MIT, Copyright (c) 2026 Sanam
  Pakuwal) to `THIRD_PARTY_NOTICES.md` with its copyright, licence text and source,
  noting that it is used as the website's web component and that its glyph artwork
  and interaction design are adapted natively in the apps.

### Visible changes

- Light mode adds a warm off-white background, white surfaces, dark graphite ink and
  the existing blue brand accents on every app screen. Dark mode remains Graphite,
  with the flag toggle dimmed to deep crimson so it is not too bright at night.
- The typing pad header gains the flag control: a three-part Light/System/Dark
  segmented control on Mac and Windows, and the track-and-knob sun/moon switch on
  iPhone and Android. The header layout stays compact and keeps all existing
  controls. Phone headers do not open a sheet.
- Settings/help and the setup guide show an Appearance section with the same
  Light/System/Dark segmented control on every platform.
- Website pages gain a light palette and the reference segmented flag control in the
  site header; the dark website keeps its current Graphite look.
- Setup guide pictures, word report, banners, dialogs and help sheets are readable and
  styled in both appearances.
- Existing screenshots in docs/tests that assume dark-only apps are updated to the new
  palette choices. Website product screenshots and social preview images are not
  re-rendered as part of this change.

### Decisions to confirm (maintainer)

These were open in #402; this proposal uses the recommended value. Please agree or
change them in spec review before code starts:

1. **Existing-user default:** existing installs keep **Dark** after updating (no
   surprise flip), while fresh installs follow **System**. Anyone can change it in
   Appearance at any time.
2. **Scope:** app screens and the website; keyboards and word rows stay exactly as
   they are now.
3. **Toggle placement:** desktop pads use the three-part segmented header control;
   phones use the reference track-and-knob switch in the header (no bottom sheet);
   settings/help and setup carry the labelled Appearance section, including System on
   phones; the website header uses the reference segmented control (reachable on
   mobile).
4. **Setup pictures and videos:** redraw the in-app drawn setup art from tokens in both
   themes; do not produce separate light/dark video assets; website product
   screenshots and social preview images stay as they are.
5. **Platform order:** Android first (theme is centralized in `Theme.kt`), then iOS,
   Mac, Windows and the website last. Linux preview stays out of scope.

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
- Website: `landing-page/package.json` / `package-lock.json` (add pinned
  `nepali-theme-toggle`), `build.mjs` (head script, toggle markup and assets),
  `index.html`/header template, `styles.css` and `final.css` (light/dark tokens for
  the public site), `site.js` if header/menu behavior needs it, and website tests
  (`landing-page/tests/`, browser verification). The existing design-review pages
  (`concept.html`, `designs.html`, `previews/`) are not public pages and stay as they
  are.
- `THIRD_PARTY_NOTICES.md`: new Sanam Pakuwal / `nepali-theme-toggle` MIT entry
  covering both the website dependency and the native app adaptations.
- No engine, dictionary, network, typed-text or analytics changes. Appearance is
  stored only in each platform's local preferences/state location and the website's
  local storage `theme` key.
- Verification: light and dark screenshots on a small and a large screen for each
  platform and the website in the PR (per repository rules), plus keyboard-unchanged
  checks, persistence across restart/reload, system-change following, reduced motion,
  keyboard focus and Windows high contrast.
