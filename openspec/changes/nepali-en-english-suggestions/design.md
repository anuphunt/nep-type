# Design

## Context

`english::suggestions_with` returns `{ word, suggestions, correction? }` for every mode. In mode 0 (Nepali + EN) the suggestions are the same list English mode shows, with no statement about whether they suit that mode: `its` gives `it's, itself`, but `pani` gives `panic, pain`, `khaen` gives `keen`, `the` gives `they` and `sun` gives `Sunday`. The phone keyboards therefore use the lookup in Nepali + EN only for the pending correction:

- iPhone `updateEnglishWord` drops the lookup when it has no `correction`.
- Android keeps `nepaliLookup` but reads its suggestions only for a pending or paged-away correction.

Without a correction the composing bar is `Completions.page`: typed word, first spelling, best completion (or second spelling), centred on the word Space writes.

## Goals / Non-Goals

**Goals:** `it's` is one tap away for `its` in Nepali + EN on both phones; the decision is made in the engine; Roman Nepali words and words shared by both languages keep today's bar; no new automatic change.

**Non-Goals:** English completions (`office` → `officer`, `hel` → `hello`) or near-word guesses (`the` → `they`) in Nepali + EN; English guesses for misspellings with no correction in a fresh field (`wrold`, `thats`); changes to English mode, All Nepali, the desktop apps or the website; new data.

## Decisions

### D1. The engine names the suggestions: other ways to write the same letters, for a word that stays English

`suggestions_with` fills `nepaliEnglish` when all of these hold:

1. mode is 0 and there is no `correction`;
2. the suggestion is of the existing `SameLetters` kind (the typed letters with an apostrophe, capitals or their usual long form: `it's`, `we'll`, `Monday`) and is in `suggestions`;
3. `core::context` in mode 0 gives the typed word itself (ignoring letter case) as the preferred output for the last word of `before`, which is the judgement that already decides whether Nepali + EN writes `its` or `इट्स`.

Rule 3 means a word shown in Devanagari can never get the English slot. Rule 2 keeps the slot away from words both languages use: measured in a fresh field, `the`, `sun`, `ka`, `me`, `to`, `par`, `time`, `line`, `her`, `we`, `office` and `hello` all stay English under rule 3 but have no same-letters form, so their bar does not change. The check reads only the current line's last four words of `before`, so its cost does not grow with the field; it runs only when rule 1 and 2 already hold.

*Alternative considered:* offer every English suggestion for a word that stays English. Rejected in spec review: it replaces the Nepali third slot of `the` (`थे`), `sun` (`सुन`), `time` (`टाइम`) and many more with a prefix guess.

*Alternative considered:* also offer English guesses for a word with "no strong Nepali reading". Rejected: `khaen`, `ghamle`, `kaki` pass that test and would get `keen`-style guesses, which the issue rules out.

*Alternative considered:* let Swift and Kotlin decide from the highlighted choice. Rejected: language logic belongs in `engine/`.

### D2. Slot layout

The slot appears only when the lookup's word is exactly the composing Roman word (as the pending correction already requires; `(its` composes `(its` and gets none), no correction is pending or paged away, and `nepaliEnglish` has a word the bar does not list already.

First page, before centring: typed Roman word, first Nepali spelling, first `nepaliEnglish` word. The existing centring then puts the word Space writes in the middle, so for `its` the bar reads `इट्स | its (highlighted) | it's`, and when a Nepali spelling the person picked before is the highlighted choice it reads `its | <Nepali> (highlighted) | it's`. With no Nepali spelling the two choices are the typed word and the English suggestion.

Next pages keep the typed word on the left and show two Nepali choices each: the best completion (the choice the English suggestion may have displaced), then the remaining spellings. No English suggestion is on a next page, so turning the page selects a Nepali choice exactly as today and Space after paging never writes English.

The All suggestions list is the typed word, the `nepaliEnglish` words, the Nepali spellings and the completions.

### D3. Tapping the English suggestion

Both platforms already have `chooseNepaliEnglish`, used for English lookup choices reached from a paged-away correction. It writes the choice and a space over the owned composition and offers the typed word as the restore chip. The new slot uses it unchanged, so restore, ownership checks and fail-closed behaviour are the ones already specified.

### D4. Follows the Auto-correct English switch

The Nepali + EN lookup runs only when Auto-correct English is on and the field allows suggestions; the restore chip a tap leaves behind is also tied to that switch. The new slot keeps both conditions, so "off" still means today's Nepali + EN bar. The pull request names this as a choice the maintainer may want changed.

## Risks / Trade-offs

- A word with an English suggestion loses its best completion or second Nepali spelling from the first page → it is first on the next page and in All suggestions.
- One more `core::context` call per key for the few words that have a same-letters form in Nepali + EN → bounded to four words; covered by the existing simulator key-time budget check.
- Capital forms count as same letters, so `monday` offers `Monday` and `ok` offers `OK` → wanted, and never applied automatically.
