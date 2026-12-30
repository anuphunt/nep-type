## Why

No dictionary knows everyone's names, brands and own words. Learned choices (#273) put a word first after it is picked twice, but only when the engine already offers it, and an unused word fades (issue #315). A person who wants `neptype` to give नेप्टाइप, or `iphone` to stay `iPhone`, has no way to say so, and in English the keyboard can correct such a word away. The iPhone already has a list like this, Text Replacement, but NepType ignores it. The maintainer also asked for an **Add to dictionary** option while typing (Dec 24).

## What Changes

- A **My words** list in the keyboard's settings, in iOS's own terms: a **Phrase** (what you get) and a **Shortcut** (what you type), for example `नेप्टाइप` for `neptype`, `On my way!` for `omw`. A phrase with Nepali letters is a Nepali word, any other an English word; a shortcut can have one of each. An English phrase that is a plain word may have no shortcut: `iPhone` alone keeps `iphone` as `iPhone`.
- The iPhone's own **Text Replacement** list works too. The keyboard reads it, without Full Access, each time it appears and uses it after My words. Nothing from it is stored.
- In Nepali + EN and All Nepali, the Nepali phrase comes first for its shortcut, then the English one, so Space writes the first. The engine's own suggestions and the Roman word as typed stay available. A Nepali phrase also takes the joined endings (`neptypema` gives नेप्टाइपमा).
- In English mode, Space writes the shortcut's English phrase, as Text Replacement does, with the typed word one tap away. This does not depend on **Auto-correct English**, but is not applied in secure, literal or autocorrection-off fields. A word that matches an entry is never changed by the engine's own correction, in English mode or Nepali + EN.
- A typed word matches only when it is plain letters a–z with no capital after a small first letter (`neptype`, `Neptype`, `NEPTYPE`, not `nepType` or `we'll`). A word in capitals is left as typed in English mode.
- A My words entry comes before a learned choice and never fades. Deleting it brings back what was learned.
- **Add to My words** at the end of the full suggestion list, for the word being typed or at the caret. iOS has no such option; it is here because the maintainer asked for it. The suggestion bar keeps today's rule for its chevron, plus an English word the engine does not know.
- The shared engine owns the rule, the limits and the stored text, as for learned choices. Nothing is added unless the person asks. The list stays on the device, is left out of backups, and is never in word reports or analytics.

Not in this change:

- Android, the Mac and Windows typing pads and system keyboards, Linux and the website. Each follows its own platform's conventions in its follow-up.
- Completing unfinished letters to a Nepali phrase, and English slip suggestions for a shortcut.
- Swipe typing to My words, and adding from the Traditional layout's Nepali keys.
- Sync, import, export, and writing to the iPhone's Text Replacement list (a keyboard cannot).

## Capabilities

### New Capabilities

- `my-words`: the person's own list and the iPhone's Text Replacement list, how the engine ranks and protects their entries in every mode, the limits and the stored text, and how the iPhone keyboard edits and stores the list.

### Modified Capabilities

- `learned-word-choices`: a learned word comes first only when no My words entry gives a word for the same letters.
- `keyboard/english-autocorrect`: the Auto-correct English switch does not govern My words entries, and a word matching an entry gets no correction of the engine's own.

## Impact

- Engine: a new `engine/src/my_words.rs`; in `engine/src/lib.rs` a `myWords` query for the stored text and the merged map, and a `myWords` map on the `session` and `englishSuggestions` queries; `Session` in `engine/src/core.rs` gains `my_words` beside `learned` and the `session` reply gains `myWord`; `english::suggestions_for` takes the map and its reply gains `fromMyWords` and `unknown`. No dictionary change. With an empty list nothing changes, so `scripts/verify-accuracy.sh` is untouched.
- Swift: a `MyWords` store in `Sources/NepaliCore`; `InputSession.myWords`; `Transliterator.englishSuggestions` sends the map.
- iPhone: `KeyboardViewController.swift` (lexicon, chevron, English gates), `SettingsPanel.swift`, `CandidatePanel.swift`, and a new My words page and form.
- No new permissions, entitlements or network access.
