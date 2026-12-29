# Design

## Context

See `proposal.md` for the motivation and `specs/app-appearance/spec.md` for the
behaviour contract. The reference is Sanam Pakuwal's `nepali-theme-toggle`
(https://nepali-theme-toggle.sanam.me, MIT). On the website we use the official web
package directly (the site is plain static HTML/CSS/JS built with esbuild). The native
apps are Android, UIKit, AppKit and Win32, so they do not add the web/Flutter package
as a dependency; they reproduce its artwork, colours and interaction natively.

The prototype established the direction, palette and visual language:

- light palette: warm off-white `#F4F4F2` window, white surfaces, `#1D1D1C` ink,
  `#5F5F5B` muted text, `#D9D9D4` lines, `#242423` graphite action buttons;
- dark palette: current Graphite (`#1E1E1E` background, `#272727` surface,
  `#E8E8E8` ink, `#AAAAAA` muted text, `#3D3D3D` line, `#D7D7D7` action buttons)
  with the extra tokens the prototype uses for chips, tints, links and status colour;
- brand blue `#0A63FF` in light and `#6BA3FF` in dark for links, progress,
  selection and focus rings;
- flag toggle colours: crimson `#DC143C` knob, white emblem, flag blue `#003893`
  ring/border in light; dim crimson `#7A1129` knob and `#F3E4E7` emblem in dark;
- flag glyph geometry: the sun disc with twelve rays and the crescent-over-disc moon
  from the reference's `glyphs.ts`, and the half-disc-in-ring System glyph. The exact
  paths/points are copied into each platform's native drawing code with the MIT
  notice in `THIRD_PARTY_NOTICES.md` (not a runtime dependency);
- atmosphere: a subtle warm radial glow and fine conic rays at the top-right in light,
  a cool glow and scattered stars in dark, drawn beneath the app content at low
  opacity;
- appearance change: new theme fades in over 600 ms with a warm amber/sepia wash
  toward light and a cool blue wash toward dark; the pressed toggle is lifted so its
  own sun/moon transition stays crisp. Reduced motion switches instantly.

## Palette and tokens

Each platform gets its own small appearance module (no shared binary code; the
palette values and token names are the contract). Proposed token names and values:

| Token | Light | Dark |
| --- | --- | --- |
| background | `#F4F4F2` | `#1E1E1E` |
| surface | `#FFFFFF` | `#272727` |
| surface2 | `#F8F8F6` | `#2E2E2E` |
| surface3 | `#ECECE9` | `#383838` |
| ink | `#1D1D1C` | `#E8E8E8` |
| muted | `#5F5F5B` | `#AAAAAA` |
| faint | `#8B8B85` | `#7F7F7F` |
| line | `#D9D9D4` | `#3D3D3D` |
| lineStrong | `#C6C6C0` | `#555555` |
| accent | `#242423` | `#D7D7D7` |
| onAccent | `#FBFBF9` | `#222222` |
| accentSoft | `#ECECE8` | `#353535` |
| link | `#0A5BD7` | `#8AB4FF` |
| brandBlue | `#0A63FF` | `#6BA3FF` |
| ring | `#0A63FF` | `#8AB4FF` |
| tint | `#EAF2FF` | `#1D3157` |
| tintStrong | `#CFE0FF` | `#294579` |
| success | `#1E7A3B` | `#7AD48B` |
| warning | `#9A5B00` | `#F0B45B` |
| chipBackground | `#FFFFFF` | `#2B2B2B` |
| segmentedTrack | `#EDEDEA` | `#2F2F2F` |
| segmentedActive | `#FFFFFF` | `#3E3E3E` |
| crimson | `#DC143C` | `#7A1129` |
| flagBlue | `#003893` | `#003893` |
| emblem | `#FFFFFF` | `#F3E4E7` |
| hairline | `rgba(24,24,22,0.07)` | `rgba(255,255,255,0.07)` |

Platforms may keep existing Graphite constants as the dark values so dark mode does
not regress. Contrast tests check body text, muted text, links and control boundaries
in both palettes at WCAG AA (4.5:1 for normal text, 3:1 for UI boundaries). Existing
Mac contrast tests expand to cover both palettes.

## Preference model

```
enum AppearancePreference { system, light, dark }
resolvedAppearance = preference == system ? OS current appearance : preference
```

- Default: fresh installs use `system`. On upgrade, an existing install with no saved
  appearance key keeps `dark` once and saves that explicit value; the user can pick
  System or Light in Appearance. This avoids a surprise flip for current dark users
  while new users match their device. (Maintainer decision in proposal.)
- Storage uses each platform's existing local preference mechanism:
  - Android: `SharedPreferences("neptype")`, key `appearance`, values
    `system|light|dark`; resolved from `Configuration.UI_MODE_NIGHT_MASK` and
    invalidated on `uiMode` configuration changes in app activities.
  - iPhone: `UserDefaults.standard`, key `neptypeAppearance`; resolved from
    `UITraitCollection.current.userInterfaceStyle` / `traitCollectionDidChange`.
  - Mac: `UserDefaults.standard`, key `neptypePadAppearance`; resolved from
    `NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua])`; observes
    `NSApplication.didChangeEffectiveAppearanceNotification` / window appearance.
  - Windows: settings file in the existing `%LOCALAPPDATA%\NepType` state folder,
    key `appearance`; resolved from the Windows app theme
    (`AppsUseLightTheme`) and updated on `WM_SETTINGCHANGE`.
  - Website: the reference package's `themeScript()` runs inline in `<head>` before
    any stylesheet and reads/writes `localStorage` key `theme` (`light`, `dark`,
    `system`, default `system`); every page's `<html>` gets `data-theme`, and the
    package's toggle and tabs on the same origin stay in step through the controller
    and the `storage` event. The site does not add a second theme store or analytics
    event.
- Invalid or missing stored values fall back to the default above.
- Appearance changes are local only: no analytics event, no network, no account or
  sync, and no typed text is stored or sent. On the website only the reference
  package's `theme` key is written. Resetting other pad settings (text size, guide
  seen, etc.) does not clear the appearance choice.

## Toggle and appearance UI

The flag artwork is drawn natively per platform; no raster assets are needed beyond
the reference geometry being replicated in vector paths.

- **Segmented control** (desktop headers, settings/help rows, setup card): 3:1 pill
  track with three equal circular cells, neutral border/track from current colour
  (8%/22% alpha), crimson circular thumb `0.8333em` inside the track, sliding
  `translateX(0.9167em * index)` over 450 ms with `cubic-bezier(.22, 1, .36, 1)`,
  icons `0.48em` (sun, System, moon), unselected icons 62% opacity, selected emblem
  colour. Default visual size 32pt/px in the desktop header and 40pt/px in
  settings/setup. Hit targets are at least 44×44 pt/px on phones (padding around the
  visual control). Each segment is a radio with spoken name `Light`, `System`,
  `Dark` and checked state; arrow keys, Home/End move selection on desktop;
  Space/Enter activates.
- **Switch** (phone headers, including the setup header): the reference `switch`
  variant — a `1.8333em × 1em` pill track with `0.0417em` border (current colour
  8%/22% alpha, 45% on hover) and a `0.75em` crimson knob carrying the `0.58em`
  sun/moon glyph. The knob sits `0.0833em` from the start and slides `0.8333em`
  over 450 ms with `cubic-bezier(.22, 1, .36, 1)`; sun/moon cross-fade and rotate
  over the same duration (sun +90° shrinking to 0.6, moon from −90° growing to 1).
  Visual size is 32pt/px (about 59×32) with at least a 44pt touch target. Tapping
  flips Light/Dark immediately and never opens a sheet. When the preference is
  System, tapping sets the explicit opposite of the current resolved appearance
  (system dark → Light, system light → Dark); the spoken label says it is following
  the system. System itself is chosen in the Appearance section of settings/help and
  setup.
- **Setup guide:** an Appearance card/section shows the segmented control and current
  state text, so the choice is available during onboarding on every platform. The
  state text names the preference (`Light`, `System`, `Dark`) and what is in effect
  (`Following this device (dark now)`, `Always light on this device`, etc.).
- **Labels:** the switch's accessible label is `Dark theme` (switch role, checked
  when resolved dark) and includes the System state when following the device
  (`Dark theme, following system (dark now)`); the segmented group is labelled
  `Appearance`; each option exposes its name and checked state. Focus rings use the
  `ring` token, 2pt/px, 2pt/px offset.

## Atmosphere and transition

- A non-interactive ambient layer sits behind app window content, clipped to the
  window: in light a warm radial glow (`rgb(255 196 92 / .26)` to transparent) and a
  fine repeating conic ray fan (`rgb(255 184 76 / .10)`) masked near the top-right;
  in dark a cool glow (`rgb(190 210 255 / .13)`) and a sparse star pattern at 50%
  opacity. Opacity stays low enough that all text and panels keep their normal
  contrast; content surfaces remain opaque.
- On app appearance change, a 600 ms cross-fade brings the new theme in over the old
  with a temporary warm dawn tint (light incoming: brightness/sepia/saturation
  clearing to normal) or cool dusk tint (dark incoming: sepia/blue-rotate/saturation
  clearing to normal). The pressed toggle stays visually above the fade while its
  knob/glyph transition runs. If the platform cannot snapshot/lift a control, animate
  the window/appearance colours and skip the full-page wash rather than blocking the
  change. On the website, the reference package's built-in `fade` page transition
  (View Transitions where available, instant fallback) is used.
- With OS reduced motion enabled, skip the fade, ambient movement (none required) and
  knob travel: the new appearance applies immediately; the toggle still updates its
  selected state. The reference package already treats reduced motion as an instant
  change.

## Platform notes and implementation order

1. **Android (first).** `Theme.kt` becomes the single source: `AppTheme` tokens,
   `AppearancePreference` + `AppearanceStore` (SharedPreferences), resolver from
   configuration, and update callbacks. Replace direct `Graphite.*` / `SetupStyle.*`
   references in `MainActivity`, `SetupActivity`, `SetupDemo`, `HelpActivity`,
   `KeyboardSetup` and shared helper views with resolved tokens; add the switch to
   phone headers, the segmented control to the Appearance card/settings, and no
   bottom sheet; theme status/navigation bars and the window background; repaint
   setup drawings from tokens. `KeyboardColors` and IME keyboard drawing are
   untouched. JVM tests cover preference parsing/default/migration, resolved palette
   selection and contrast; manual checks on a phone cover touch targets, TalkBack,
   rotation and system theme changes.
2. **iPhone.** New appearance module in `NepTypeMobile` (tokens in light/dark,
   preference store, atomic current theme, notification/observer for changes).
   Remove forced `.dark` overrides on app screens (`AppDelegate`,
   `KeyboardSetup`, `WordReport`, `ReviewRequest`, setup/haptic/help sheets) and
   drive colours/tints through resolved tokens; add the reference switch to phone
   headers and the Appearance section/segmented control in settings and setup (no
   bottom sheet); redraw `SetupDemo` from tokens. Keyboard extension target stays
   untouched. Update `ContainerHost` tests from asserting forced dark to covering
   light/dark/System, persistence and default migration, and add palette contrast
   checks.
3. **Mac.** Add appearance model/palette in `NepaliKeyboard` (new focused file if
   helpful), remove forced `.darkAqua` window/alert/popover overrides, resolve colours
   per appearance, add segmented header control and Appearance row in the settings
   popover/menu; give the pad the ambient layer and fade; update word report/guide
   alerts/dialogs. Update smoke tests (`night_shift_appearance` becomes light/dark
   checks), contrast tests for both palettes, and keep the input source untouched.
4. **Windows.** Add resolved palette and preference store in `main.cpp` (or a focused
   companion source), replace fixed `COLORREF`/brush globals with theme-selected
   values, re-brush on `WM_THEMECHANGED`/`WM_SETTINGCHANGE`, set the DWM title bar
   dark/light attribute from the resolved appearance, owner-draw controls/menus/
   dialogs from tokens, draw the segmented control and setup/appearance UI natively,
   and add the ambient layer/fade where practical. Detect high contrast
   (`SPI_GETHIGHCONTRAST`) and use system colours when active. Extend C++/CTest checks
   for preference parsing, token selection and high-contrast fallback.
5. **Website.** Add the pinned `nepali-theme-toggle` package to `landing-page/`
   (`npm install nepali-theme-toggle`, lockfile updated; no framework migration). The
   build emits the package's `themeScript()` inline in `<head>` before the stylesheets
   on every public page (using `attribute="data-theme"` and `storage-key="theme"`),
   renders the toggle in the site header/nav template for all pages, and copies/bundles
   the element definition for the client. Use `renderToggle({ variant: "segmented",
   transition: "fade", night: "dim", label: "Dark theme" })` (or the package's
   `define` import) with the segmented control containing Light/System/Dark; on narrow
   screens keep it visible in the header or in the mobile nav panel beside the
   hamburger, without clipping the brand, language link or download button. The site
   CSS defines the shared light palette as the default `:root` / `[data-theme="light"]`
   tokens and keeps the current Graphite values under `[data-theme="dark"]` so the
   default dark look is unchanged; public pages (`final-site`) use these tokens for
   backgrounds, surfaces, text, rules, cards, forms, dialogs, typing pad and footer
   in both English and Nepali. The hidden design-review pages (`concept.html`,
   `designs.html`, `previews/`) are excluded, and product/social images stay as they
   are. Website tests cover generated pages containing the head script before CSS and
   one toggle, header/mobile accessibility, light/dark rendering, stored-theme no
   flash, reduced motion, keyboard operation and unchanged typed-text/analytics
   privacy behavior; run `npm --prefix landing-page test` and the homepage browser
   verification after a production build.
6. **Notice.** Add the Sanam Pakuwal / `nepali-theme-toggle` MIT entry (copyright,
   permission notice, source URL and adaptation statement) to
   `THIRD_PARTY_NOTICES.md` in the same implementation change that first copies the
   glyph geometry or installs the website package. Platform READMEs are only updated
   if a build/test command changes.

## Verification

- Every platform and the website: appearance persists across restart/reload; System
  follows OS changes live; Light and Dark apply immediately everywhere with no flash
  of the wrong theme on website load; keyboard/word rows are pixel-unchanged except
  for pre-existing system behaviour.
- Accessibility: spoken labels and states, keyboard-only operation on desktop and
  website, focus ring visible, reduced motion skips fade/knob travel, high contrast on
  Windows wins, contrast checks pass both palettes.
- Screenshots on small and large screens (per `CLAUDE.md`) in light and dark cover
  typing pad, setup guide, help/settings, word report and website pages (homepage and
  a content page in both languages); commit images to `pr-screenshots` branch, not
  the change.
- `THIRD_PARTY_NOTICES.md` entry present and accurate.

## Risks and trade-offs

- The reference's web view-transition fade does not map one-to-one to native
  frameworks; the spec requires the visual effect (cross-fade with warm/cool wash)
  and lets each platform use its native compositing, falling back to a plain
  cross-fade or instant change if snapshotting is unavailable.
- Adding appearance logic to the four platforms touches many fixed colour references;
  implementation should be staged platform by platform with contrast and persistence
  tests before moving on, and must not change keyboards to reduce risk.
- Existing tests and snapshots assert always-dark appearance; they are intentionally
  updated with the implementation rather than treated as regressions.
- The website's head script must be inline before stylesheets to avoid a flash, and
  the Netlify build runs `npm test && node build.mjs`; the new dependency must be
  locked in `package-lock.json` so production builds install it deterministically.
