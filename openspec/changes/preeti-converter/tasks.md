# Tasks

## 1. Converter

- [ ] 1.1 Add `landing-page/preeti.mjs` from the contributor's converter, Preeti to
  Unicode only, with the rule corrections in design decision 3 and the table in
  decision 4.
- [ ] 1.2 Convert Preeti runs only, so that Unicode Nepali, white space and unknown
  characters stay as they are.

## 2. Converter tests (`landing-page/tests/preeti.test.mjs`)

- [ ] 2.1 Test the contributor's 31 word pairs, every example in "Convert Preeti text to
  Unicode Nepali" and "Convert characters typed with Alt codes", and every row of both
  tables in design decision 4.
- [ ] 2.2 Test mixed Unicode and Preeti, an unattached hook, white space and unknown
  characters.
- [ ] 2.3 Test that 20,000 half letters in a row convert without a long delay, that all
  20,000 are in the result, and that the result is NFC.
- [ ] 2.4 Test that an empty input gives an empty result.

## 3. Pages

- [ ] 3.1 Add the English and Nepali page text, titles and descriptions to
  `page-content.mjs`.
- [ ] 3.2 Render the `preeti` page kind and its `WebApplication` entry in `build.mjs`, and
  copy the new modules to `dist/`.
- [ ] 3.3 Add `preeti-tool.mjs`: update on input, Clear, Copy, the blocked
  clipboard case and status announcements.
- [ ] 3.4 Add only the styles that the typing pad styles do not already cover, for light
  and dark.

## 4. Existing content

- [ ] 4.1 Update the FAQ answer in both languages with a link to the converter.
- [ ] 4.2 Update and link `unicode-vs-preeti-copy-paste.json` and
  `nepali-font-google-docs-unicode.json` in both languages, and set `modified`.
- [ ] 4.3 Link to the converter from the Preeti paragraph of `typing-guide.mjs` in both
  languages.
- [ ] 4.4 In `topic-queue.json`, correct the two article angles and leave only Unicode to
  Preeti in the `deferredIntents` entry.

## 5. Page tests

- [ ] 5.1 Update the page count in `tests/seo.test.mjs`. In both languages, test the titles,
  the JavaScript message, the "Preeti only", "English is read as Preeti" and "check the
  result" text, and the links from the FAQ, the guide and the two articles. Test that the
  old sentences saying NepType does not convert Preeti are gone.
- [ ] 5.2 Add `landing-page/tests/preeti-tool.test.mjs`, which runs `preeti-tool.mjs` in a
  simulated page, as `web-tool-async-choice.test.mjs` does for the typing pad. Test that
  converting, clearing and copying use no analytics, `fetch`, other network API, storage
  or cookie, and that an empty input gives an empty result with Copy and Clear disabled.
- [ ] 5.3 Add `scripts/verify-preeti-browser.mjs` and its `package.json` script: paste,
  copy, blocked clipboard, Clear, keyboard use, 320 px width, no network
  request while converting, and nothing stored.
- [ ] 5.4 Run `npm --prefix landing-page test` and the new browser check.

## 6. Manual checks

- [ ] 6.1 (Manual) A Nepali reader checks the Nepali page text and the Alt code table
  against the Preeti font.
- [ ] 6.2 (Manual) Convert a real Preeti document with no private data and compare it with
  the original.
- [ ] 6.3 (Manual) On Windows, type `°` and `«` in the input with their Alt codes and check
  the result.
- [ ] 6.4 (Manual) Add screenshots of both pages, light and dark, on a small and a large
  screen to the pull request through the `pr-screenshots` branch.
