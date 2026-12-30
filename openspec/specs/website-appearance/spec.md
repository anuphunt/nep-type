# website-appearance Specification

## Purpose
Defines light and dark appearance, the reference Nepali flag theme toggle, local
preference storage, state preservation and accessibility for the NepType public
website on neptype.com.

## Requirements

### Requirement: Website light and dark palette

Public website pages SHALL use semantic light/dark tokens on `<html data-theme>`:
dark preserves the current Graphite site palette and light uses the shared warm
neutral Graphite companion with brand blue accents. Backgrounds, surfaces, text,
rules, cards, fields, dialogs, the browser typing pad, banners and footer SHALL follow
the resolved tokens on every public page in both languages; hidden design-review
pages and product/social images are out of scope.

#### Scenario: Public pages follow the resolved theme

- **WHEN** `data-theme` is light or dark
- **THEN** all public pages in English and Nepali use the matching palette tokens for
  their backgrounds, text, controls, cards, typing pad, dialogs and footer with the
  required contrast pairs from `design.md`

#### Scenario: Design-review files stay excluded

- **WHEN** the production site is built
- **THEN** `concept.html`, `designs.html` and `previews/` are not published as public
  pages and their design-variant styles do not affect public pages

### Requirement: Official Nepali theme toggle in the header

Every public website page SHALL include Sanam Pakuwal's `nepali-theme-toggle` web
component from the pinned package: its inline no-flash theme script in `<head>` before
stylesheets, its element definition on the client, and exactly one compact sun/moon
flag switch in the site header, reachable at desktop and narrow phone widths without
clipping existing navigation.

#### Scenario: No flash and single header toggle

- **WHEN** any public page loads with `theme` stored as `light`, `dark` or `system`
- **THEN** the matching `data-theme` is set before first paint, the header shows one
  compact flag switch with its checked state matching the resolved appearance, and no
  duplicate toggle exists

#### Scenario: Mobile header stays usable

- **WHEN** the site is viewed at 320 px and 390 px widths
- **THEN** the appearance switch is reachable in the header or mobile nav panel
  without overlapping or hiding the brand, language link, menu or download actions

### Requirement: Single local theme preference

The website SHALL use the reference package's `localStorage["theme"]` key (`light`,
`dark`, `system`) as its only theme store; the site has no prior theme key to migrate.
First visits with no stored value SHALL follow the system preference, and System SHALL
follow live OS changes until the switch sets an explicit Light or Dark choice.
Changing appearance SHALL apply immediately without a reload, survive reload and stay
in sync across open tabs. No appearance event SHALL be sent to analytics.

#### Scenario: Stored theme survives reload

- **WHEN** a visitor has a stored `light`, `dark` or `system` preference and reloads
  the page
- **THEN** the same preference is restored (with `system` following the current OS
  appearance) and no flash of the wrong theme occurs

#### Scenario: System follows live changes

- **WHEN** the stored value is System (or no value is stored yet) and the OS changes
  between light and dark
- **THEN** open pages update to the new appearance without reload, and other open
  same-origin tabs stay in step

#### Scenario: Theme choice is not analytics

- **WHEN** a visitor changes the theme
- **THEN** no analytics event or typed-text storage is added; only the `theme`
  localStorage key changes

### Requirement: Fade transition and reduced motion

Theme changes on the website SHALL use the reference package's fade page transition
(View Transitions crossfade where available, instant fallback where unavailable). When
reduced motion is requested, the theme SHALL change immediately with no fade or
sliding thumb animation while checked state still updates.

#### Scenario: Fade and reduced motion

- **WHEN** a visitor changes theme with normal motion
- **THEN** the page crossfades with the reference fade; with reduced motion enabled
  it changes immediately

### Requirement: Website appearance is accessible

The website appearance control SHALL expose a switch role with accessible name
`Dark theme` and checked state matching the resolved dark appearance. It SHALL
operate by click or Space/Enter and show a visible focus ring using the ring token.
Contrast pairs listed in `design.md` SHALL meet AA in both themes.

#### Scenario: Keyboard and screen reader use

- **WHEN** a keyboard or screen-reader user focuses the header appearance switch
- **THEN** Space/Enter (or click) toggles the resolved appearance, focus is visible,
  and the announced name and switch state match the selection

### Requirement: Theme change preserves typing pad state

Changing theme SHALL NOT reload the page or clear the browser typing pad's Roman
input, Nepali output, spelling suggestions, selected choices, copy state or focus.
The appearance toggle only updates presentation.

#### Scenario: Typing then switching theme

- **WHEN** a visitor has typed in the pad and then changes the theme
- **THEN** the source text, output, suggestions and focus remain unchanged

### Requirement: Typed-text privacy and existing site behaviour

Appearance support SHALL preserve the website's privacy and existing behaviour:
typed text stays in memory and is never stored or sent except as an explicit user
report; analytics, consent and DNT/GPC rules, localization, downloads, device
detection, reporting and SEO metadata remain unchanged.

#### Scenario: Privacy tests remain green

- **WHEN** the website test suite and browser verification run
- **THEN** existing analytics/privacy, localization, typing pad, download and SEO
  checks pass with no new stored typed text

### Requirement: Third-party credit for the website package

The implementation SHALL add the `nepali-theme-toggle` MIT notice to
`THIRD_PARTY_NOTICES.md`: Sanam Pakuwal, Copyright (c) 2026, MIT licence text, source
URL, and that the website uses the web package directly.

#### Scenario: Notice ships with dependency

- **WHEN** the website package is added to `landing-page/`
- **THEN** `THIRD_PARTY_NOTICES.md` contains the package MIT notice and source
