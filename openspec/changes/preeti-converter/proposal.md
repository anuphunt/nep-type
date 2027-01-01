# Proposal

## Why

People with older Nepali documents search for "Preeti to Unicode" and find other
sites. NepType's article explains the difference but cannot convert the text
(issue #429). A converter on neptype.com helps them and introduces them to NepType.

## What Changes

- **Converter pages.** Add `/preeti-to-unicode/` and `/ne/preeti-to-unicode/`. The
  visitor pastes Preeti text, sees Unicode Nepali at once and copies it. The text stays
  in the browser.
- **Converter module.** Add one plain JavaScript module to `landing-page/`, with a new
  character table read from the Preeti font and the contributor's conversion rules, with
  these corrections:
  - `ि` typed after `ं` or `ँ` goes to the correct letter (`;+ljwfg` → संविधान).
  - All characters that people type with Alt codes are converted, and `•` becomes ड्ड.
  - Text that is already Unicode Nepali is not changed.
  - No character of the input is dropped.
- **Existing pages.** Link to the converter from the FAQ, the typing guide, the Unicode
  and Preeti article and the Google Docs font article. Correct the sentences that say
  NepType does not convert Preeti.

### Decisions

1. The converter is for the website only for now. The apps and keyboards may get it
   later. The maintainer confirmed this in issue #429.
2. **For the maintainer to approve:** the converter is a JavaScript module in
   `landing-page/`, not part of the Rust engine. This is an exception to the rule that
   language logic stays in `engine/`: the module decodes an old font and does no
   transliteration, ranking or spelling.
3. **For the maintainer to approve:** the first release does not recognize English words.
   Issue #429 asks for tests with English text inside Preeti text. Preeti stores Nepali as
   English letters, so `office` is also valid Preeti input, and a reliable rule needs a
   word list and exceptions. The first release reads all input as Preeti and says so on
   the page.

### Out of scope

- Unicode to Preeti, which the issue leaves for later.
- Keeping English words, addresses and ASCII numbers (decision 3).
- An on-screen keyboard or a chart of Alt codes.
- Other legacy fonts, such as Kantipur and Sagarmatha.
- File upload (Word, PDF), spell checking and saved drafts.
- The apps, the keyboards and the Rust engine.

## Capabilities

### New Capabilities

- `preeti-converter`: converting Preeti text to Unicode Nepali on neptype.com, the
  two pages and their privacy limits.

### Modified Capabilities

None.

## Impact

- New in `landing-page/`: the converter module, its page script and its tests.
- Changed in `landing-page/`: `build.mjs`, `page-content.mjs`, `typing-guide.mjs`,
  `final.css`, two articles, `content/topic-queue.json`, `package.json`,
  `tests/seo.test.mjs`.
- No new dependency. No engine, dictionary, app or analytics change.
- The character table is new and was read from the glyphs of the Preeti font, not from
  another converter. It is given under this project's MIT license. No Preeti font file is added to the repository or the website.
