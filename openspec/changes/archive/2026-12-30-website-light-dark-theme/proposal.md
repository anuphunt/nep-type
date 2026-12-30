# Proposal

## Why

The NepType website (neptype.com) is fixed to its dark Graphite look on every public
page, regardless of the visitor's system setting. Visitors in light mode get dark
pages, and there is no way to choose Light or System. This change is separate from
#402, which covers only the native apps.

The site can use Sanam Pakuwal's `nepali-theme-toggle` web package directly (MIT,
Copyright (c) 2026): it provides the no-flash head script, the flag sun/moon toggle
(both a three-state segmented control and a compact sun/moon switch), localStorage
persistence, cross-tab sync and the fade page transition. The website uses the
compact switch, as chosen in maintainer feedback. It must be credited in `THIRD_PARTY_NOTICES.md`.

## What Changes

- **Light and dark site palette.** Add the shared warm neutral Graphite light palette
  and keep the current dark Graphite palette under `[data-theme="dark"]` for public
  pages in both languages (homepage, downloads, guides, articles, FAQ and legal
  pages): backgrounds, surfaces, text, rules, cards, fields, dialogs, typing pad and
  footer.
- **Official web toggle and no-flash script.** Add a pinned `nepali-theme-toggle`
  dependency to the website build, emit its inline theme script in `<head>` before
  any stylesheet, load its element on the client, and render one compact sun/moon flag switch in
  the site header on every public page. It drives `data-theme` on `<html>` and
  uses the package's `theme` localStorage key.
- **New preference key.** The site has no theme key today. The reference package's
  `localStorage["theme"]` (`light`, `dark`, `system`) becomes the single website
  theme preference; first visits follow System. No second theme store is added.
- **Fade transition and reduced motion.** Use the package's `fade` page transition
  between themes; reduced motion changes immediately.
- **Header on desktop and mobile.** The compact switch stays reachable at desktop and
  narrow phone widths without clipping the brand, language link, menu button or
  download button; on narrow screens it sits in the mobile nav panel.
- **Privacy and existing behaviour unchanged.** Typing-pad text, suggestions, copy,
  reports, localization, download/device detection, analytics and consent rules stay
  as they are. Only the appearance preference is stored in localStorage; no analytics
  event is added.
- **Out of scope:** hidden design-review pages (`concept.html`, `designs.html`,
  `previews/`), product screenshots/social preview images (OG and Apple touch
  images), native apps (covered by `app-light-dark-theme`), and a new framework or
  site redesign.

### Decisions (from maintainer feedback)

1. Website header uses the reference compact sun/moon `switch` on desktop and mobile
   (maintainer feedback: the mini toggle is enough for the website desktop, not the
   three-state segmented control). System stays the default and follows the OS until
   the switch sets explicit Light or Dark; the switch remains reachable in the mobile
   nav panel on narrow screens.
2. Website defaults to System for visitors with no saved theme; System follows the OS
   while selected and no existing theme key needs migration.
3. Product screenshots and social preview images stay unchanged in this change.

## Capabilities

### New Capabilities

- `website-appearance`: light/dark public site palette, reference no-flash theme
  toggle in the site header, local preference, transition, accessibility and privacy
  boundaries for neptype.com.

### Modified Capabilities

None.

## Impact

- `landing-page/package.json` and `package-lock.json` (add pinned
  `nepali-theme-toggle` dependency).
- `landing-page/build.mjs` (inline head script, toggle markup, element script/assets,
  localized pages), `index.html`/shared header template, `final.css` (light/dark
  tokens scoped to public `.final-site` pages), and `site.js` if header/mobile-menu
  behavior needs adjustment. `styles.css` design tokens/layout and the hidden
  design-review styles stay unchanged; `styles.css` only gains the metric-matched font
  fallback stack, and `fonts.css` adds metric-matched local fallback faces.
- Website tests in `landing-page/tests/`, browser verification scripts, and
  `THIRD_PARTY_NOTICES.md` (package notice). Maintainer preview polish: metric-matched
  font fallbacks so the typing-guide heading does not jump during font load, and the
  local-processing illustration now uses the light device treatment in both themes
  with the original NepType app icon.
- No native app, engine, dictionary, typed-text, analytics, account or sync changes.
- Verification: light and dark screenshots at desktop and mobile widths for the
  homepage and a content page in both languages, no-flash checks, header/mobile
  keyboard checks, reduced motion, stored-theme persistence and existing website test
  suite.
