# Design

## Context

See `proposal.md` for the motivation and `specs/app-appearance/spec.md` for the
behaviour contract. The reference is Sanam Pakuwal's `nepali-theme-toggle`
(https://nepali-theme-toggle.sanam.me, MIT). The native apps are Android, UIKit,
AppKit and Win32, so they do not add the web/Flutter package as a dependency; they
reproduce its artwork, colours and interaction natively.

The website is a separate OpenSpec change (`website-light-dark-theme`) and is not
part of #402.

The prototype established the direction, palette and visual language:

- light palette: warm off-white `#F4F4F2` window, white surfaces, `#1D1D1C` ink,
  `#5F5F5B` muted text, `#D9D9D4` lines, `#242423` graphite action buttons;
- dark palette: current Graphite (`#1E1E1E` background, `#272727` surface,
  `#E8E8E8` ink, `#AAAAAA` muted text, `#3D3D3D` line, `#D7D7D7` action buttons)
  with the extra tokens the prototype uses for chips, tints, links and status colour;
- brand blue `#0A63FF` in light and `#6BA3FF` in dark for links, progress,
  selection and focus rings;
- flag toggle colours: crimson knob, white/pink emblem; dark appearance uses the dim
  deep crimson knob and softly pink emblem;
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
| faint | `#6F6F69` | `#9A9A9A` |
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

`faint` was darkened in light (`#6F6F69`) and lightened in dark (`#9A9A9A`) from the
first prototype because the earlier values were ~3.1:1 and ~3.7:1. `flagBlue` is the
official flag blue used only as artwork fill (for example in the app mark/flag art),
never as text or the only control boundary; it is 1.6:1 on the dark background and
must not carry a required UI cue there.

Platforms may keep existing Graphite constants as the dark values so dark mode does
not regress.

### Required contrast pairs

These pairs must pass in both palettes (WCAG 2.2 AA). Existing Mac contrast tests and
new platform tests cover them.

**Text and icons — at least 4.5:1** (3:1 for large text/icons; we test at 4.5:1 where
listed):

| Pair | Light ratio | Dark ratio |
| --- | --- | --- |
| ink on background | 15.3 | 13.6 |
| ink on surface | 16.9 | 12.2 |
| muted on background | 5.8 | 7.2 |
| muted on surface | 6.4 | 6.4 |
| faint on background | 4.6 | 5.9 |
| faint on surface | 5.1 | 5.3 |
| link on background | 5.5 | 8.0 |
| link on surface | 6.0 | 7.2 |
| onAccent on accent | 15.0 | 11.1 |
| success on background | 4.9 | 9.2 |
| warning on background | 4.9 | 9.0 |

**Non-text indicators — at least 3:1:**

| Pair | Light ratio | Dark ratio |
| --- | --- | --- |
| emblem on knob (sun/moon glyph) | 5.0 | 8.8 |
| ring on background | 4.5 | 8.0 |
| ring on surface | 5.0 | 7.2 |
| brandBlue on background | 4.5 | 6.6 |
| brandBlue on surface | 5.0 | 5.9 |
| crimson on background | 4.5 | 1.5 (dark knob fill is decorative; state also uses glyph, position, track outline and spoken state) |
| accent on surface (selected chip/button) | 15.0 | 11.1 |

Decorative hairlines, card borders, shadows, the ambient wash and the flag-blue
artwork fill are exempt from the 3:1 requirement and must not be the only visible
signal for a control or state. Selected/focus states use `ring`/`brandBlue` or
`accent`, which meet 3:1. If a platform's accessibility audit requires the dark knob
fill itself to reach 3:1 against the surface, use the daytime crimson in dark (3.3:1
on `#1E1E1E`); the design default keeps the dim night knob because the knob carries
the high-contrast moon glyph and its position plus the track outline convey state.

## Preference model

```
enum AppearancePreference { system, light, dark }
resolvedAppearance = preference == system ? OS current appearance : preference
```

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
- **Existing install vs fresh install detection** happens before the new appearance
  key is written:
  - Android: existing if `SharedPreferences("neptype")` already contains any key
    (for example `neptype.keyboardSetupPresented.v2`, `neptype.padTextSize`,
    setup/review/update/experience keys) or `noBackupFilesDir/draft-v1.json` exists.
  - iPhone: existing if `UserDefaults.standard` already contains any earlier
    `neptype.*` key (for example `neptype.keyboardSetupPresented.v2`,
    `neptype.keyboardSetup.*`, `neptype.analytics.*`, `neptype.review.*`,
    `neptype.update.*`, `neptype.experience.v1.*`, `neptype.usageAnalyticsEnabled`)
    or `Application Support/<bundle id>/draft-v1.json` exists.
  - Mac: existing if `UserDefaults.standard` already contains an earlier pad key
    (`neptypePadTextSize`, `neptypePadStartupLanguage`, `neptypePadGuideSeen`, or the
    shared Nepali digits key) or the LocalExperience draft/learned preferences exist
    in `Application Support/<bundle id>/`.
  - Windows: existing if `%LOCALAPPDATA%\NepType` contains any earlier saved file
    (`draft.txt`, `mode`, `guide`, `learned.json`, `spellings.tsv`) before the
    appearance value is written.
  - Existing installs with no saved appearance key keep `dark` once and save that
    explicit value. Fresh installs with none of the above default to `system`.
- Invalid or missing stored values fall back to the default above.
- Appearance changes are local only: no analytics event, no network, no account or
  sync, and no typed text is stored or sent. Resetting other pad settings (text size,
  guide seen, etc.) does not clear the appearance choice.

## Toggle and appearance UI

The flag artwork is drawn natively per platform; no raster assets are needed beyond
the reference geometry being replicated in vector paths.

- **Segmented control** (desktop headers, settings/help rows, setup card):
  3:1 pill track with three equal circular cells, neutral border/track from current
  colour (8%/22% alpha), crimson circular thumb `0.8333em` inside the track, sliding
  `translateX(0.9167em * index)` over 450 ms with
  `cubic-bezier(.22, 1, .36, 1)`, icons `0.48em` (sun, System, moon), unselected
  icons 62% opacity, selected emblem colour. Default visual size 32pt/px in the
  desktop header and 40pt/px in settings/setup. Hit targets are at least
  44×44 pt/px on phones (padding around the visual control). Each segment is a radio
  with spoken name `Light`, `System`, `Dark` and checked state; arrow keys,
  Home/End move selection on desktop; Space/Enter activates.
- **Switch** (phone typing pad header; setup header stays clean and uses the setup card): the reference `switch`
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
- **Setup guide:** an Appearance card/section (Android, iPhone, Mac) shows the
  segmented control and current state text, so the choice is available during
  onboarding. The state text names the preference (`Light`, `System`, `Dark`) and what
  is in effect (`Following this device (dark now)`, `Always light on this device`,
  etc.). Windows has no setup guide or settings dialog: its pad and tray menus get an
  Appearance submenu with System, Light and Dark radio items and a check mark on the
  current choice, and its system message boxes stay OS-drawn.
- **Labels:** the switch's accessible label is `Dark theme` (switch role, checked
  when resolved dark) and includes the System state when following the device
  (`Dark theme, following system (dark now)`); the segmented group is labelled
  `Appearance`; each option exposes its name and checked state. Focus rings use the
  `ring` token, 2pt/px, 2pt/px offset.

## State preservation

Appearance changes are repaint/restyle only. They must not rebuild the typing pad's
composer, clear or reload drafts, change text or choices, move the caret/selection,
drop focus, clear undo/redo history or reset setup progress. Any cross-fade snapshot
is taken from the rendered view without replacing live text/editor state; the toggle
switch is the only control lifted out of the snapshot.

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
  change.
- With OS reduced motion enabled, skip the fade, ambient movement (none required) and
  knob travel: the new appearance applies immediately; the toggle still updates its
  selected state.

## Platform notes and implementation order

1. **Android (first).** `Theme.kt` becomes the single source: `AppTheme` tokens,
   `AppearancePreference` + `AppearanceStore` (SharedPreferences), resolver from
   configuration, existing/fresh detection before first write, and update callbacks.
   Replace direct `Graphite.*` / `SetupStyle.*` app-screen references in
   `MainActivity`, `SetupActivity`, `SetupDemo`, `HelpActivity`, `KeyboardSetup`,
   `VoicePracticePage`, `MicPermissionActivity` and shared helper views with resolved
   tokens; **keep `SetupStyle.blue` and `SetupStyle.ring` constants unchanged** because
   the IME keyboard (`KeyboardView`, `SettingsPanel`, `VoicePanel`) uses them. Add
   the switch to the phone typing pad header, the segmented control to the
   Appearance card/settings, no bottom sheet; theme status/navigation bars and the
   window background; repaint setup drawings and voice practice/microphone screens
   from tokens. `KeyboardColors` and IME keyboard drawing are untouched. JVM tests
   cover preference parsing/default/migration, resolved palette selection, contrast
   pairs and draft/caret/undo preservation; manual checks cover touch targets,
   TalkBack, rotation and system theme changes.
2. **iPhone.** New appearance module in `NepTypeMobile` (tokens in light/dark,
   preference store, existing/fresh detection, atomic current theme, observer for
   changes). Remove forced `.dark` overrides on app screens (`AppDelegate`,
   `KeyboardSetup`, `WordReport`, `ReviewRequest`, setup/haptic/help sheets) and
   drive colours/tints through resolved tokens; add the reference switch to phone
   headers and the Appearance section/segmented control in settings and setup (no
   bottom sheet); redraw `SetupDemo` from tokens. Keyboard extension target stays
   untouched. Update `ContainerHost` tests from asserting forced dark to covering
   light/dark/System, persistence, default migration, switch/segmented behaviour,
   draft/caret/undo preservation and both-palette contrast; add accessibility checks.
3. **Mac.** Add appearance model/palette in `NepaliKeyboard` (new focused file if
   helpful), remove forced `.darkAqua` window/alert/popover overrides, resolve colours
   per appearance, add segmented header control and Appearance row in the settings
   popover/menu; give the pad the ambient layer and fade; update word report, guide
   alerts/dialogs and `VoicePracticeWindow`; preserve composer draft/caret/undo on
   change. Update smoke tests (`night_shift_appearance` becomes light/dark checks),
   contrast tests for both palettes, and keep the input source untouched.
4. **Windows.** Add resolved palette and preference store in `main.cpp` (or a focused
   companion source) with existing/fresh detection from `%LOCALAPPDATA%\NepType`;
   replace fixed `COLORREF`/brush globals with theme-selected values, re-brush on
   `WM_THEMECHANGED`/`WM_SETTINGCHANGE`, set the DWM title bar dark/light attribute
   from the resolved appearance, owner-draw controls/menus from tokens, add an
   Appearance submenu (System/Light/Dark radio items with current check mark) to the
   pad and tray menus, and theme `platforms/windows/voice/voice_window.cpp` /
   `voice_app.cpp` microphone and practice screens. The app has no setup guide or
   settings dialog; system message boxes stay OS-drawn. Detect high contrast
   (`SPI_GETHIGHCONTRAST`) and use system colours when active; preserve draft/caret/
   undo when appearance changes. Extend C++/CTest checks for preference parsing,
   default/migration, token selection and high-contrast fallback.
5. **Notice.** Add the Sanam Pakuwal / `nepali-theme-toggle` MIT entry (copyright,
   permission notice, source URL and adaptation statement) to
   `THIRD_PARTY_NOTICES.md` in the same implementation change that first copies the
   glyph geometry. Platform READMEs are only updated if a build/test command changes.

## Verification

- Every platform: appearance persists across restart; System follows OS changes live;
  Light and Dark apply immediately everywhere; keyboard/word rows are pixel-unchanged
  except for pre-existing system behaviour; switching appearance mid-typing preserves
  source, output, choices, caret/selection, focus, undo/redo and setup page.
- Accessibility: spoken labels and states, keyboard-only operation on desktop,
  focus ring visible, reduced motion skips fade/knob travel, high contrast on Windows
  wins, required contrast pairs pass both palettes.
- Screenshots on small and large screens (per `CLAUDE.md`) in light and dark cover
  typing pad, setup guide, help/settings, word report, voice practice and microphone
  screens; commit images to `pr-screenshots` branch, not the change.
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
- Dark dim knob fill contrast is below 3:1 on dark surfaces; it is kept from the
  reference for night comfort and relies on the high-contrast glyph, knob position,
  track outline and spoken state. If an accessibility audit requires the knob fill
  itself to pass 3:1, switch the dark knob to the daylight crimson value (3.3:1 on
  background) without changing other tokens.
