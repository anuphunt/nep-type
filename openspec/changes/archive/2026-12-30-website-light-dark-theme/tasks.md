# Tasks

Website-only change, separate from #402 (app change `app-light-dark-theme`).

## 1. Dependency and notice

- [x] 1.1 Add a pinned `nepali-theme-toggle` dependency to
  `landing-page/package.json` and update `landing-page/package-lock.json`; add the
  MIT notice for Sanam Pakuwal / `nepali-theme-toggle` to `THIRD_PARTY_NOTICES.md`
  with source URL and note that the website uses the web package directly.
- [x] 1.2 Confirm the build copies/bundles the package's element script and any
  required assets locally so production pages do not depend on a runtime CDN, and
  that Netlify's `npm test && node build.mjs` installs it deterministically.

## 2. Head script, header toggle and theme storage

- [x] 2.1 Update `landing-page/build.mjs` and the shared header template
  (`index.html`) to emit the package's `themeScript()` inline in `<head>` before
  `/styles.css` on every public page and locale (homepage, download, guides,
  articles, FAQ, legal, report, Mac, Windows), using `attribute="data-theme"`,
  `storage-key="theme"` and default preference `system`; the site has no existing
  theme key to migrate.
- [x] 2.2 Render the reference compact sun/moon switch (`variant: "switch"`,
  `transition: "fade"`, `night: "dim"`, label `Dark theme`, default preference system)
  once in the site header of every public page, load the element definition on the
  client, and verify stored `theme` applies before first paint with no flash and syncs
  across tabs; keep the switch reachable on desktop and 320/390 px widths without
  clipping the brand, language link, menu or download actions (it sits in the mobile
  nav panel). Maintainer feedback chose the mini toggle for the website desktop over
  the three-state segmented control.
- [x] 2.3 Ensure no second theme key or duplicate toggle is introduced, no analytics
  event is sent for theme choice, and typing-pad text/suggestions/copy/focus survive a
  theme switch without reload.

## 3. Public site palette and styles

- [x] 3.1 Add the shared light palette tokens and required contrast pairs from
  `design.md` to `landing-page/final.css` for public `.final-site` pages under
  `data-theme` (leaving `styles.css` and hidden design variants unchanged); keep the
  current Graphite palette for dark; cover
  backgrounds, surfaces, text, rules, cards, fields, dialogs, typing pad, banners,
  footer and `color-scheme`. Include `faint` values `#6F6F69` (light) / `#9A9A9A`
  (dark) and do not rely on flagBlue on dark for control boundaries.
- [x] 3.2 Keep hidden design-review pages (`concept.html`, `designs.html`,
  `previews/`) and product/social preview images unchanged; verify the site's
  `data-design` experiment styles do not affect public pages.
- [x] 3.3 Add website tests for generated head-script order before stylesheets, one
  header toggle on every localized public page, no prior theme key assumption,
  unchanged product/social image references, excluded design-review pages and
  unchanged analytics/typed-text privacy behavior.
- [x] 3.4 Maintainer preview polish: add metric-matched font fallbacks so page
  navigation does not jump headings while fonts load, use the white local-processing
  illustration in dark mode with the original app icon, and keep the paste-anywhere
  artwork as approved.

## 4. Tests, browser checks and screenshots

- [x] 4.1 Run `npm --prefix landing-page test`, build with `node build.mjs`, and run
  `homepage:verify-browser` plus the downloads/browser checks; add browser coverage
  (`theme:verify-browser`) for stored-theme no-flash, header/mobile switch
  reachability, Space/Enter keyboard operation, focus ring, live System changes,
  cross-tab sync, reduced-motion instant change, typing-pad state preservation across
  theme switch and both-theme contrast.
- [x] 4.2 Capture light/dark screenshots at desktop and mobile widths for the
  homepage and a content page in both English and Nepali, commit them to the
  `pr-screenshots` branch under `pr<number>/` (not the change), and attach/link them
  in the PR.
- [x] 4.3 Update the spec if maintainer feedback changes the header placement,
  default preference or scope; then sync and archive in the code PR.
