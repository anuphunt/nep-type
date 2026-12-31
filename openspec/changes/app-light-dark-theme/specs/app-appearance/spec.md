# Spec Delta

## Purpose

Defines light and dark appearance, the remembered System/Light/Dark preference, the
native Nepali flag sun/moon toggle, app screen styling, state preservation and
accessibility for the NepType native apps on Android, iPhone, Mac and Windows.

## ADDED Requirements

### Requirement: Shared semantic light and dark palettes

App screens on Android, iPhone, Mac and Windows SHALL use semantic appearance tokens
(background, surface, ink, muted/faint text, lines, controls, links, tints, status
and flag toggle colours) resolved for light or dark. Dark SHALL preserve the existing
Graphite character and values. Light SHALL use the shared warm neutral Graphite
companion with the existing brand blue. Every app screen SHALL read colours from
resolved tokens rather than fixed dark constants.

#### Scenario: Light and dark resolve distinct palettes

- **WHEN** the resolved appearance is light
- **THEN** app screens use the shared light palette; when it is dark they use the
  shared dark Graphite palette, with no hardcoded dark-only colours left on app
  screens

#### Scenario: Shared palette across platforms

- **WHEN** the same screen (typing pad, setup guide, help/settings, word report,
  voice practice, microphone) is shown on any supported platform in the same resolved
  appearance
- **THEN** backgrounds, surfaces, text, lines, controls, links and status colours
  follow the same token values or documented platform equivalents

### Requirement: Required contrast pairs

The light and dark palettes SHALL pass these WCAG 2.2 AA pairs listed in `design.md`.
Text pairs at 4.5:1 SHALL be ink, muted, faint, link, success and warning on
background and surface, and onAccent on accent. Non-text pairs at 3:1 SHALL be emblem
on knob, ring and brandBlue on background and surface, and accent selection against
surface. Decorative lines, shadows, ambient wash and the flagBlue artwork fill SHALL
NOT be used as text or the only control boundary.

#### Scenario: Required contrast pairs pass in both palettes

- **WHEN** the light and dark token tables are checked by the platform contrast tests
- **THEN** the listed text pairs meet 4.5:1 and the listed non-text pairs meet 3:1,
  including the changed faint tokens (`#6F6F69` light, `#9A9A9A` dark)

#### Scenario: Flag blue is not a required control boundary

- **WHEN** the switch or segmented control is drawn in dark appearance
- **THEN** its required visibility comes from the emblem glyph, knob position, track
  outline and focus/selection tokens, not from flagBlue on the dark background

### Requirement: Appearance preference stored locally

Each app SHALL offer a System, Light or Dark appearance preference, stored locally on
the device using the platform's existing preference mechanism. The resolved appearance
SHALL apply immediately without a restart and SHALL be restored on the next app
launch. No appearance choice SHALL be sent over the network, logged in analytics or
synced between devices. Invalid or missing stored values SHALL fall back to the
documented default.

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

- **WHEN** an existing install (one with prior local NepType preferences, draft or
  experience data as defined in `design.md`) has no saved appearance preference
- **THEN** it keeps Dark once and saves that choice, while a fresh install with no
  prior local data defaults to System; the user can pick Light, System or Dark afterwards

#### Scenario: Other preference resets do not clear appearance

- **WHEN** the user resets other pad settings (such as text size, guide seen or
  learned preferences)
- **THEN** the saved appearance preference is unchanged

### Requirement: Every app screen follows appearance

All native app surfaces SHALL follow the resolved appearance, including the typing
pad, setup guide and demo drawings, help/settings, word report, voice practice and
microphone screens, banners, dialogs, onboarding prompts and custom controls.
Keyboard/word-row surfaces (Android IME keyboard, iPhone keyboard extension, Mac
input-source candidate/word row and Windows TSF candidate window) SHALL remain
unchanged.

#### Scenario: Setup, help, report and voice screens are readable in both appearances

- **WHEN** the user opens the setup guide, help/settings, word report, voice practice,
  microphone screen, a banner or a dialog in light or dark appearance
- **THEN** every background, text, field, button, divider, illustration and status
  indicator follows the resolved palette and remains readable

#### Scenario: Keyboards are unchanged

- **WHEN** the app appearance is changed between Light, System and Dark
- **THEN** the keyboards and word rows keep their existing appearance rules and do
  not change because of the app preference; Android keeps the existing
  `SetupStyle.blue` and `SetupStyle.ring` values used by the IME keyboard

### Requirement: Native flag sun and moon artwork

Each platform SHALL draw the theme control natively from the reference artwork: the
sun disc with twelve rays for light, the crescent over a disc with rays for dark, and
the half-disc in a ring for System. Sun and moon SHALL cross-fade and rotate over
450 ms with a `cubic-bezier(.22, 1, .36, 1)` curve. Knob colour SHALL be flag crimson
with the sun/moon emblem, using dim night colours in dark appearance.

#### Scenario: Dark appearance uses dim night colours

- **WHEN** the resolved appearance is dark
- **THEN** the knob uses the dim deep crimson with the softly pink emblem rather than
  the bright daytime crimson and white; required visibility comes from the emblem
  glyph, knob position, track outline and focus/selection tokens, not flagBlue

#### Scenario: Light and dark glyph states

- **WHEN** the resolved appearance is light
- **THEN** the control shows the white sun on the bright crimson knob; when dark it
  shows the softly pink moon on the dimmed crimson knob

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

### Requirement: Phone header switch

On iPhone and Android, the typing pad header SHALL show the reference `switch`
variant: a short pill track with a sliding crimson knob carrying the sun or moon.
The setup guide header SHALL stay clean without the switch and leave appearance to
the Appearance card on its setup page. Tapping the switch SHALL flip Light and Dark immediately with no bottom sheet or
modal appearance picker. When the preference is System, tapping SHALL set the explicit
opposite of the currently resolved appearance; System itself SHALL remain available in
the Appearance section of settings/help and setup.

#### Scenario: Header switch flips appearance directly

- **WHEN** the user taps the header switch while in light appearance
- **THEN** the app switches to dark immediately, the knob slides to the moon, and no
  sheet or modal opens

#### Scenario: Tapping while following System sets an explicit choice

- **WHEN** the preference is System and the device currently resolves to dark, and
  the user taps the header switch
- **THEN** the preference becomes Light immediately; if the device resolves to
  light, tapping sets Dark

#### Scenario: System stays available in settings and setup

- **WHEN** the user wants to follow the device again after choosing Light or Dark
- **THEN** the Appearance section in settings/help and the setup card offer
  Light/System/Dark with System selectable

### Requirement: Appearance controls in settings, setup and Windows menus

On Android, iPhone and Mac, settings/help and the setup guide SHALL show an Appearance
section with the labelled Light/System/Dark segmented control and a current-state
line. Windows has no setup guide or settings dialog, so its pad and tray menus SHALL
provide an Appearance submenu with System, Light and Dark radio items and a check mark
on the current choice; Windows message boxes stay system-drawn. The state SHALL name
the preference and, for System, the resolved appearance now in effect.

#### Scenario: Setup shows and changes appearance

- **WHEN** the user opens the setup guide on Android, iPhone or Mac in either
  appearance
- **THEN** the Appearance section shows the segmented control and current state, and
  changing it updates the guide and all app screens immediately and persists

#### Scenario: Windows menu changes appearance

- **WHEN** the Windows user opens the pad or tray menu and selects System, Light or
  Dark under Appearance
- **THEN** the preference and resolved appearance update immediately, the check mark
  follows the selection, and the choice persists

#### Scenario: Current state is explicit

- **WHEN** the preference is Light, Dark or System
- **THEN** the settings/Appearance state text (or menu check mark on Windows) names
  that preference, with System naming the appearance currently in effect

### Requirement: Appearance changes preserve draft and editing state

Changing appearance SHALL NOT clear or alter the typed draft, Nepali output, spelling
choices, caret/selection, text focus, undo/redo history, setup progress or saved
draft restoration. Repainting or cross-fading the window SHALL leave the live editor
and composer state intact.

#### Scenario: Switching theme mid-typing keeps everything

- **WHEN** the user has typed text with the caret at a position, chooses a suggestion,
  then switches Light/Dark/System
- **THEN** the source text, output, choices, caret position, focus, draft storage and
  undo/redo history are exactly the same before and after the switch

#### Scenario: Undo and redo still work after switching

- **WHEN** the user switches appearance and then invokes undo and redo
- **THEN** undo/redo walks the same history as before the switch and no step is lost

### Requirement: Subtle day/night app atmosphere

App windows SHALL include the subtle appearance-dependent atmosphere behind their
content: a warm dawn radial glow with fine rays near the top-right in light, and a
cool glow with a sparse star pattern in dark. The atmosphere SHALL be non-interactive,
clipped to the window, low enough opacity that panels, text and controls keep their
normal contrast, and SHALL NOT appear on keyboards or word rows or be the only
indicator of a control or state.

#### Scenario: Atmosphere changes with appearance

- **WHEN** the resolved appearance changes between light and dark
- **THEN** the app window's atmosphere switches between the warm light wash and the
  cool dark star wash without moving or obscuring any content

#### Scenario: Content stays readable over atmosphere

- **WHEN** any panel, header or footer is drawn over the atmosphere in either
  appearance
- **THEN** text, icons and controls still meet the required contrast pairs

### Requirement: Appearance change transition and reduced motion

When the resolved appearance changes, apps SHALL cross-fade the window to the new
theme over roughly 600 ms with a short warm amber wash when moving toward light and a
cool blue wash when moving toward dark, keeping the pressed toggle crisp. When reduced
motion is requested, appearance SHALL change immediately with no fade, wash or knob
travel.

#### Scenario: Visible dawn/dusk fade

- **WHEN** the user switches from dark to light
- **THEN** the app light appearance fades in with a warm amber wash clearing to the
  normal light palette; switching from light to dark fades in with a cool blue wash

#### Scenario: Reduced motion is immediate

- **WHEN** the operating system's reduced-motion setting is enabled
- **THEN** changing appearance applies immediately without the cross-fade wash or
  sliding/rotating toggle animation, while selected states still update

### Requirement: Accessible flag controls

Appearance controls SHALL expose accessible names and states. The segmented group
SHALL be labelled Appearance, with Light, System and Dark as radio options and their
checked state. The phone switch SHALL expose a switch role and name containing "Dark
theme" with on/off state and System context when following the device. Desktop and
phone controls SHALL be keyboard/focus accessible with a visible focus ring.

#### Scenario: Keyboard operates the appearance control

- **WHEN** a desktop user tabs to the segmented control
- **THEN** arrow keys and Home/End move the selection, Space or Enter activates it,
  focus is visible, and the spoken label and checked state match the chosen option

#### Scenario: Spoken label and state

- **WHEN** a screen reader focuses the phone switch or a segmented option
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

The app implementation that copies or adapts `nepali-theme-toggle` glyph geometry,
colours or interaction design SHALL add a third-party notice in
`THIRD_PARTY_NOTICES.md` naming Sanam Pakuwal, the copyright year, the MIT licence
and the project URL, including the MIT permission text and stating that the artwork
and behaviour were adapted natively.

#### Scenario: Notice ships with adaptation

- **WHEN** the first platform implementation includes the adapted flag glyphs or
  toggle behaviour
- **THEN** `THIRD_PARTY_NOTICES.md` contains the `nepali-theme-toggle` MIT notice with
  source URL and adaptation statement
