# Design

## Context

See `proposal.md` and `specs/website-appearance/spec.md`. This change is separate
from app change `app-light-dark-theme`; it covers only the public website in
`landing-page/`.

The site is static HTML/CSS/JS built by `landing-page/build.mjs` with esbuild and
deployed by Netlify (`npm test && node build.mjs`, base directory `landing-page`). The
reference is Sanam Pakuwal's `nepali-theme-toggle` (https://nepali-theme-toggle.sanam.me,
MIT). Unlike the native apps, the website can use the published web package directly.

The site currently has no theme preference and no theme key. `styles.css` defines the
Graphite palette on `:root` (dark) with hidden design-variant selectors such as
`html[data-design=silver]`; `final.css` styles the selected Graphite site
(`.final-site`). Public pages are the English and Nepali homepages and pages built
from `pages` (download, guides, articles, FAQ, legal, report, Mac, Windows).

## Palette and tokens

Use the same light/dark tokens as the app spec (and the prototype), mapped to CSS
custom properties on `html.final-site[data-theme="light"]` and
`html.final-site[data-theme="dark"]` (with the dark block also matching plain
`html.final-site` before the script runs). The tokens live in `final.css`, which only
public pages load, so the shared base in `styles.css` and the hidden design-review
variants stay unchanged. Dark keeps the current Graphite values (`#1E1E1E` background, `#272727`
surface, `#E8E8E8` ink, `#AAAAAA` muted, `#3D3D3D` line, `#D7D7D7` accent); light uses
the warm neutral Graphite companion (`#F4F4F2` background, `#FFFFFF` surface,
`#1D1D1C` ink, `#5F5F5B` muted, `#D9D9D4` line, `#242423` accent) with brand blue
`#0A63FF` / `#6BA3FF` for links/selection and the flag toggle tokens from the
reference package.

Required contrast pairs match the app design:

- text at 4.5:1: ink, muted, faint (`#6F6F69` light / `#9A9A9A` dark), link, success
  and warning on background and surface; active button text on accent; on dark, the
  site's dim flag toggle relies on the high-contrast emblem, knob position and track
  outline rather than flagBlue on dark.
- non-text at 3:1: focus ring and selection brand blue on background/surface, toggle
  emblem on knob, toggle outline on background/surface, active/selected control accent
  on surface.
- report form field and button borders use `--field-border` (`#858580` light / `#6B6B6B`
  dark), at least 3:1 on the background and, in light, on white.
- decorative hairlines, shadows and the flag-blue artwork fill are exempt and are
  not the only signal for a control or state.
- The dark toggle outline uses `#808080` (at least 3:1 on both background and surface);
  the message-card label uses `--note-label` (`#555` dark / `#B8B8B6` light) for AA on
  `--accent`. Content links use `--link` and `::selection` uses `--brand-blue`.
- The local-processing illustration uses the light device/chip treatment in both
  themes with the original NepType app icon (`assets/neptype-icon.png`) inside the
  laptop; the paste-anywhere note paper/keycaps keep inverting with the theme.
- Web fonts keep `font-display: swap`, with metric-matched local fallback faces for
  DM Sans and Noto Sans Devanagari in `fonts.css` so navigation does not shift the
  heading while fonts load.

Hidden design-review pages (`concept.html`, `designs.html`, `previews/`) are not
public pages and stay unchanged; their `data-design` variants must not leak into
public pages. Product screenshots (`assets/neptype-mac.png`, `neptype-web-*.png`) and
social/OG/apple-touch images are not re-rendered and stay as they are.

## Reference package integration

- Add the pinned package (`nepali-theme-toggle` version 1.2.x, MIT) to
  `landing-page/package.json` and `package-lock.json`.
- In `build.mjs`, generate the head script from the package's `themeScript()` with
  `attribute: "data-theme"`, `storageKey: "theme"` and default preference `system`, and
  emit it inline in `<head>` **before** `/styles.css`. Every public page (English and
  Nepali, including pages built from `pages`, and 404) includes the same script and
  one header switch; the 404 page gets the shared header.
- Render the toggle server-side with `renderToggle({ variant: "switch",
  transition: "fade", night: "dim", attribute: "data-theme", storageKey: "theme",
  defaultPreference: "system", label: "Dark theme" })` (or the package's declarative
  shadow DOM markup) in the shared header template so every page gets one control.
  Load the element definition on the client (`define` import bundled/copied by the
  build). Use the same options everywhere; do not add a second theme key/toggle.
  The compact switch (about 59×32 px) is the maintainer's chosen website header
  control: the three-state segmented control is for the native apps, while the site
  keeps System as the default and follows the OS until the switch sets Light or Dark.
- Header placement: put the compact switch in `.site-header nav` beside the language
  link and download button; on narrow screens move it into the open `#nav-links`
  panel so all existing navigation remains reachable without overlap. It must not be
  clipped at 320 px width. The package handles switch semantics, Space/Enter
  activation, focus ring and writable `aria-checked` state; verify role `switch`,
  accessible name `Dark theme`, and checked state matching the resolved appearance.
- The `theme` localStorage key is new (the site has no theme key today). First visits
  with no key resolve from `prefers-color-scheme`; a saved `light`, `dark` or `system`
  value is applied before first paint by the head script, and changes sync across tabs
  via the package controller and `storage` event. Pressing the switch while System is
  resolved sets the explicit opposite appearance; a stored `system` value keeps
  following live OS changes.
  Because the package controller treats the pre-painted `data-theme` as a preference,
  `site.js` keeps fresh no-key visits following live OS changes (without storing a
  key) until the switch or another tab stores an explicit preference.
- `transition: "fade"` uses the package's View Transitions fade (400 ms crossfade)
  with instant fallback where unsupported and under reduced motion. Do not invent a
  second page-transition implementation; the site can keep existing `scroll-behavior`
  with reduced-motion override.
- Set `color-scheme` on `:root[data-theme="light"]` / dark and update the
  `<meta name="theme-color">` light/dark values if added. Keep the existing site fonts,
  layout, copy, localization, typing pad, downloads, reporting, analytics and consent
  scripts unchanged except for colour tokens.

## State preservation and privacy

The package theme change only updates `data-theme` and CSS; it must not reload the page
or reset the typing pad. Typed text, suggestions, output, copy state and focus in the
pad remain unchanged across a theme switch. Only the appearance preference is stored
in `localStorage["theme"]`; typed text stays in memory as today, and no analytics
event is added for theme choice.

## Tests and verification

- `landing-page/tests/` additions: generated HTML contains the inline head script
  before `/styles.css` on every public page and locale (including 404); exactly one
  toggle per page;
  compact switch role/label/state present; no prior theme key assumed; product/social
  image references unchanged; design-review pages excluded from production output; no
  analytics or typed-text storage behavior changed.
- `npm --prefix landing-page test` (includes engine/site checks) passes; build
  succeeds (`node build.mjs`).
- Browser verification via existing `homepage:verify-browser` / downloads checks plus
  a theme scenario: stored `light`/`dark` sets `<html data-theme>` before first paint
  (no flash), clicking the switch updates the page immediately, choice survives
  reload, system setting changes while System selected update the page, keyboard
  Space/Enter operates the control, focused state visible, reduced motion changes
  immediately, 320/390/1440 px widths keep the header usable, and typing in the pad
  then switching theme preserves input/output/focus.
- Screenshots for the PR from the `pr-screenshots` branch under `pr<number>/`:
  homepage and a content page (English and Nepali) in light/dark at desktop and mobile
  widths.

## Risks and trade-offs

- Adding a runtime web component increases the site's JS/CSS footprint; the package's
  declarative shadow DOM renders the toggle without layout shift, and the head script
  is tiny. The build must bundle/copy its assets so production pages do not depend on
  a runtime CDN.
- The mobile header is already tight; verify at 320 px and keep the compact switch in
  the mobile nav panel if it cannot fit beside the brand/menu without clipping. The
  website switch toggles Light/Dark; System stays the default until a choice is made.
- The site currently uses design-variant CSS on `:root` (`data-design`); light/dark
  tokens must be scoped so `designs.html`/`concept.html` continue to work locally
  while public pages use `data-theme`.
