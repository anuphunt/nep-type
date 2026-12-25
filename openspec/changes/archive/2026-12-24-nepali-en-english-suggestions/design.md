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
3. Nepali + EN's own first choice for the word is the typed word itself (ignoring letter case). The keyboards send that choice in a new optional request field, `written`: the first candidate of their engine `Session` for the letters being typed. The engine compares it with the typed word. A caller with no Session (tools, tests) leaves the field out, and the engine then reads the choice from `core::context` in mode 0 over the typed word and the four words before it on the line, the same number a Session keeps.

Rule 3 means a word shown in Devanagari can never get the English slot. Rule 2 keeps the slot away from words both languages use: measured in a fresh field, `the`, `sun`, `ka`, `me`, `to`, `par`, `time`, `line`, `her`, `we`, `office` and `hello` all stay English under rule 3 but have no same-letters form, so their bar does not change. The keyboards' path is one string comparison. The fallback reads at most five words, so its cost does not grow with the field; it runs only when rule 1 and 2 already hold.

`written` exists because the keyboards do not always send the Session's context as `before`: after punctuation, a caret move or reopening the keyboard the Session starts fresh while `before` is host text. Found in code review: after `hello,` the Session writes `london` as `लन्डन`, but a reading of `hello, london` kept it English and named `London`. With `written` the Session's own answer decides, so the slot can never sit beside a word the bar shows in Devanagari as its first choice.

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
- The keyboards add one string to the lookup request; no extra engine work per key on that path.
- Capital forms count as same letters, so `monday` offers `Monday` and `ok` offers `OK` → wanted, and never applied automatically.
