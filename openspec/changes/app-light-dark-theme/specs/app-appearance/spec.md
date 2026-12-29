# Spec Delta

## Purpose

Defines light and dark appearance, the remembered System/Light/Dark preference, the
native Nepali flag sun/moon toggle, setup/app screen styling, and accessibility for
the NepType native apps on Android, iPhone, Mac and Windows.

## ADDED Requirements

### Requirement: Shared semantic light and dark palettes

The app screens on Android, iPhone, Mac and Windows SHALL use semantic appearance
tokens (background, surface, ink, muted text, lines, controls, links, tints, status
and flag toggle colours) resolved for either light or dark appearance. Dark SHALL
preserve the existing Graphite character and values. Light SHALL use the shared warm
neutral Graphite companion with the existing brand blue. Every app screen SHALL read
its colours from the resolved tokens rather than fixed dark constants.

#### Scenario: Light and dark resolve distinct palettes

- **WHEN** the resolved appearance is light
- **THEN** app screens use the shared light palette; when it is dark they use the
  shared dark Graphite palette, with no hardcoded dark-only colours left on app
  screens

#### Scenario: Shared palette across platforms

- **WHEN** the same screen (typing pad, setup guide, help/settings, word report) is
  shown on any supported platform in the same resolved appearance
- **THEN** backgrounds, surfaces, text, lines, controls, links and status colours
  follow the same token values or documented platform equivalents, and light and dark
  both meet WCAG AA contrast for text and UI boundaries

### Requirement: Appearance preference stored locally

Each app SHALL offer a System, Light or Dark appearance preference, stored locally on
the device using the platform's existing preference mechanism. The resolved appearance
SHALL apply immediately without a restart or reload, and SHALL be restored on the
next app launch. No appearance choice SHALL be sent over the network, logged in
analytics or synced between devices. Invalid or missing stored values SHALL fall back
to the documented default.

#### Scenario: Choice survives restart

- **WHEN** the user selects Light, System or Dark and later relaunches the app
- **THEN** the same preference is restored and the app opens in the same resolved
  appearance

#### Scenario: System follows OS changes live

- **WHEN** the preference is System and the device switches between light and dark
  while an app screen is open
- **THEN** the app updates to the new system appearance immediately without a
  restart

#### Scenario: Existing users keep dark; fresh installs follow the system

- **WHEN** an existing install with no saved appearance preference first runs the
  updated app with Light/System/Dark added
- **THEN** it keeps Dark and saves that choice, while a fresh install defaults to
  System; in both cases the user can pick Light, System or Dark afterwards

#### Scenario: Other preference resets do not clear appearance

- **WHEN** the user resets other pad settings (such as text size, guide seen or
  learned preferences)
- **THEN** the saved appearance preference is unchanged

### Requirement: Every app screen follows appearance

All native app surfaces SHALL follow the resolved appearance, including the typing
pad, setup guide and progress/demo drawings, help/settings sheets and popovers,
word report, update banners, dialogs, onboarding/review prompts and custom-drawn
controls. System keyboard/word-row surfaces (the Android IME keyboard, iPhone keyboard
extension, Mac input-source candidate/word row and Windows TSF candidate window) SHALL
remain unchanged by this feature.

#### Scenario: Setup, help and report are readable in both appearances

- **WHEN** the user opens the setup guide, help/settings, word report, an update
  banner or an onboarding dialog in light or dark appearance
- **THEN** every background, text, field, button, divider, illustration and status
  indicator follows the resolved palette and remains readable

#### Scenario: Keyboards are unchanged

- **WHEN** the app appearance is changed between Light, System and Dark
- **THEN** the keyboards and word rows keep their existing appearance rules and do
  not change because of the app preference

### Requirement: Native flag sun and moon artwork

Each platform SHALL draw the theme control natively from the reference artwork: the
sun disc with twelve rays for light, the crescent over a disc with rays for dark, and
the half-disc in a ring for System. Sun and moon SHALL cross-fade and rotate over
450 ms with a `cubic-bezier(.22, 1, .36, 1)` curve. Knob colour SHALL be flag crimson
with a flag-blue ring or rim, using dim night colours in dark appearance.

#### Scenario: Dark appearance uses dim night colours

- **WHEN** the resolved appearance is dark
- **THEN** the knob uses the dim deep crimson with the softly pink emblem rather than
  the bright daytime crimson and white, while the flag-blue ring or rim remains visible

#### Scenario: Light and dark glyph states

- **WHEN** the resolved appearance is light
- **THEN** the control shows the white sun on the bright crimson knob; when dark it
  shows the softly pink moon on the dimmed crimson knob, with the flag-blue ring or
  rim visible

#### Scenario: System glyph and selection

- **WHEN** the preference is System
- **THEN** the System option is selected and shown as the half-disc in a ring, while
  the control's resolved light/dark state still reflects the device appearance

### Requirement: Desktop header segmented control

On Mac and Windows, the typing pad header SHALL include a compact three-part
segmented appearance control presenting Light, System and Dark as sun, System and
moon options under one crimson circular thumb. Selecting an option SHALL apply that
preference immediately and move the thumb to the selected option. The header SHALL
remain compact and keep all existing controls available.

#### Scenario: Desktop header selection

- **WHEN** the user selects System, Dark or Light in the typing pad header control
- **THEN** the preference and resolved appearance update immediately, the thumb moves
  to the selected option, and the other header controls remain visible and operable

#### Scenario: Segmented control works at desktop sizes

- **WHEN** the typing pad is shown on a small or large desktop window
- **THEN** the segmented control keeps its 3:1 track proportions, visible focus ring
  and at least 32 pt/px visual size, with a clickable hit area covering the control

### Requirement: Phone header button and appearance sheet

On iPhone and Android, the typing pad header SHALL show the round flag button with
the sun or moon. Activating the button SHALL flip between Light and Dark immediately
and open a compact appearance sheet containing the same Light/System/Dark segmented
control and the current-state text, so System is one tap away. Settings/help SHALL
also provide an Appearance row that opens the same sheet without changing the current
appearance. The sheet SHALL close without reverting the chosen preference.

#### Scenario: Round button flips and reveals options

- **WHEN** the user taps the header sun/moon button while in light appearance
- **THEN** the app switches to dark, and the appearance sheet opens showing Light,
  System and Dark with Dark selected and the current state described

#### Scenario: Choosing System from the phone sheet

- **WHEN** the appearance sheet is open and the user chooses System
- **THEN** the preference becomes System, the sheet stays coherent with the resolved
  appearance, and dismissing it leaves System saved

#### Scenario: Settings row opens sheet without flipping

- **WHEN** the user opens Appearance from settings/help
- **THEN** the appearance sheet opens with the current preference selected and the
  current appearance unchanged until the user picks an option

### Requirement: Appearance section in settings and setup

Settings/help and the setup guide on every platform SHALL show an Appearance section
with the labelled Light/System/Dark control and a current-state line. The state line
SHALL name the preference and, for System, the resolved appearance now in effect
(for example "System — following this device (dark now)"). The setup Appearance
section SHALL be reachable during onboarding without requiring the keyboard to be
enabled and SHALL use the same preference store as the typing pad.

#### Scenario: Setup shows and changes appearance

- **WHEN** the user opens the setup guide in either appearance
- **THEN** the Appearance section shows the segmented control and current state, and
  changing it updates the guide and all app screens immediately and persists

#### Scenario: Current state is explicit

- **WHEN** the preference is Light, Dark or System
- **THEN** the state text names that preference and explains that it applies to app
  screens only, with System naming the appearance currently in effect

### Requirement: Subtle day/night app atmosphere

App windows SHALL include the subtle appearance-dependent atmosphere behind their
content: a warm dawn radial glow with fine rays near the top-right in light, and a
cool glow with a sparse star pattern in dark. The atmosphere SHALL be non-interactive,
clipped to the window, low enough opacity that panels, text and controls keep their
normal contrast, and SHALL NOT appear on keyboards or word rows.

#### Scenario: Atmosphere changes with appearance

- **WHEN** the resolved appearance changes between light and dark
- **THEN** the app window's atmosphere switches between the warm light wash and the
  cool dark star wash without moving or obscuring any content

#### Scenario: Content stays readable over atmosphere

- **WHEN** any panel, header or footer is drawn over the atmosphere in either
  appearance
- **THEN** text, icons and control boundaries still meet the palette's contrast
  requirements

### Requirement: Appearance change transition and reduced motion

When the resolved appearance changes, the app SHALL cross-fade the window to the new
theme over roughly 600 ms with a short warm amber wash when moving toward light and a
cool blue wash when moving toward dark. The pressed toggle SHALL remain crisp while
its own knob/glyph animation runs. When the operating system requests reduced motion,
the appearance SHALL change immediately with no fade, wash or knob travel.

#### Scenario: Visible dawn/dusk fade

- **WHEN** the user switches from dark to light
- **THEN** the light appearance fades in with a warm amber wash clearing to the
  normal light palette; switching from light to dark fades in with a cool blue wash

#### Scenario: Reduced motion is immediate

- **WHEN** the operating system's reduced-motion setting is enabled
- **THEN** changing appearance applies immediately without the cross-fade wash or
  sliding/rotating toggle animation, while selected states still update

### Requirement: Accessible flag controls

Appearance controls SHALL expose accessible names and states. The segmented group
SHALL be labelled Appearance, with Light, System and Dark as radio options and their
checked state. The round button SHALL expose a switch role and name containing "Dark
theme" with on/off state and System context when following the device. Desktop
controls SHALL be keyboard operable with a visible focus ring.

#### Scenario: Keyboard operates the appearance control

- **WHEN** a desktop user tabs to the segmented control
- **THEN** arrow keys and Home/End move the selection, Space or Enter activates it,
  Escape closes the appearance sheet, focus is visible, and the spoken label and
  checked state match the chosen option

#### Scenario: Spoken label and state

- **WHEN** a screen reader focuses the round button or a segmented option
- **THEN** it announces the control's name, role and current on/off or selected
  state, including when System is following the device

### Requirement: Windows high contrast overrides palette

On Windows, when high contrast mode is active, app screens SHALL use the system
high-contrast colours for backgrounds, text, focus and control boundaries instead of
the custom light/dark palette, and the appearance preference SHALL remain saved for
when high contrast is turned off. Other platforms SHALL respect their system contrast
and accessibility settings for focus/selection visibility.

#### Scenario: High contrast wins

- **WHEN** Windows high contrast is turned on while the app is in light or dark
  appearance
- **THEN** app screens draw with system high-contrast colours and remain usable;
  turning high contrast off restores the saved appearance

#### Scenario: Focus and selection stay visible

- **WHEN** focus moves to the appearance control or a selected option in either
  palette or under platform accessibility settings
- **THEN** a visible focus/selection indicator is shown with sufficient contrast

### Requirement: Setup demo art uses palette tokens

The drawn setup guide and demo illustrations SHALL be painted from the resolved
palette tokens (borders, surfaces, tints, text, checkmarks and highlights) so they
appear correct in both light and dark appearance without separate light/dark bitmap or
video assets.

#### Scenario: Setup illustrations follow appearance

- **WHEN** the setup guide is viewed in light and then dark appearance (or the
  appearance is changed while it is open)
- **THEN** its demo drawings update with the palette and remain legible, with no
  fixed dark-only fills left in the drawn art

### Requirement: Third-party credit for the flag toggle

The implementation that copies or adapts `nepali-theme-toggle` glyph geometry,
colours or interaction design SHALL add a third-party notice in
`THIRD_PARTY_NOTICES.md` naming Sanam Pakuwal, the copyright year, the MIT licence
and the project URL, including the MIT permission text and stating that the artwork
and behaviour were adapted natively.

#### Scenario: Notice ships with adaptation

- **WHEN** the first platform implementation includes the adapted flag glyphs or
  toggle behaviour
- **THEN** `THIRD_PARTY_NOTICES.md` contains the `nepali-theme-toggle` MIT notice with
  source URL and adaptation statement
