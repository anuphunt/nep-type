## 0. Before building

- [ ] 0.1 (manual) On an iPhone with Apple's keyboard and a real Text Replacement entry, check which keys (Space, punctuation, Return) apply the replacement, and compare Space with Auto-Correction on and off, and in a field that turns autocorrection off; adjust the English-mode rule in the design if Apple's keyboard differs

## 1. Engine

- [ ] 1.1 Add `engine/src/my_words.rs`: stored text (parse, write, newer version refused), the limits (shortcut 2–32 letters a–z; phrase 1–64 characters with single inner spaces, no line breaks or control characters but ZWJ and ZWNJ, no Latin mixed with Devanagari; blank shortcut only for an English phrase that is a valid shortcut; one phrase of each kind per shortcut), `add` and `remove` with reasons, and the merge with `system` pairs (My words first, skip phrase equal to shortcut ignoring case, skip outside the limits, 256 in all); unit tests for each limit, `iPhone` with a blank shortcut, `On my way!`, a contact-like `Maya` pair, a Text Replacement entry losing to a My words one, and a full merge
- [ ] 1.2 Add the lookup shared by every mode: letters a–z only, no capital after a small first letter, marks taken off, lowercased; exact shortcut, then a shortcut of three or more letters plus one ending from `fallback::ending` for a Nepali phrase, longest first; tests for `we'll`, `nepType`, `roTi` not matching, `Neptype` and `NEPTYPE` matching, exact beating ending, a stacked ending, an English phrase taking none
- [ ] 1.3 Add the `myWords` query to `engine/src/lib.rs` (text, one edit and `system` in; text, entries, merged map and reason out) and read a `myWords` map on the `session` query into `Session::my_words` (`#[serde(skip)]`); tests in `engine/tests/suite/`
- [ ] 1.4 Order in `Session::candidates` after `keep_original` and before `order_learned`, with the capitals rule; tests for both Nepali modes, both kinds on one shortcut, `teh` → `the` typed `Teh`, `neptype.`, a learned word staying second, a word taken up again, and a phrase with spaces
- [ ] 1.5 Add `myWord` to the `session` reply, with a test in `engine/tests/session_response.rs`
- [ ] 1.6 Take the map in `english::suggestions_for`: in mode 0 no correction and no `nepaliEnglish` for any matching word, endings included; in mode 1 no correction of its own for a shortcut, the English phrase as first suggestion and correction with `fromMyWords`, the phrase for two or more first letters, nothing for capitals; `unknown` for a word outside the English list, the Nepali guard and the shortcuts; tests in `engine/src/english.rs` and `engine/tests/suite/english_suggestions.rs`
- [ ] 1.7 An empty list changes nothing: engine tests, `scripts/verify-accuracy.sh` and `python3 evaluation/english-autocorrect/verify.py` pass

## 2. Swift adapter

- [ ] 2.1 Add `Sources/NepaliCore/MyWords.swift` (file excluded from backup, `myWords` query at start and on each edit, `system` pairs in, read-only state for a newer version) and `InputSession.myWords`, sent with every `session` query and from `Transliterator.englishSuggestions`; decode `myWord`, `fromMyWords` and `unknown`; XCTests for the round trip and a refused edit

## 3. iPhone

- [ ] 3.1 Call `requestSupplementaryLexicon` each time the keyboard appears, pass the pairs as `system`, and set `InputSession.myWords`; after each save, edit or delete set it again, clear `englishLookupCache`, rank the word being typed again, and on a save or edit remove the shortcut from `suppressedEnglishWords` and clear `correctionDismissed` for the word being typed
- [ ] 3.2 Settings → My words: rows of phrase and shortcut, Add, Edit, Delete, the notes that the list stays on this phone and that the iPhone's Text Replacement list works too; read-only for a newer version
- [ ] 3.3 The form: Phrase then Shortcut, through an in-memory `NepTypeDocumentEditing`, the host's word kept and put back, Shortcut on the English letter keys, Phrase in the current mode and layout, Save only for an accepted entry, the engine's reason otherwise, a confirm before replacing a phrase of the same kind
- [ ] 3.4 English mode: apply a `fromMyWords` correction on Space and keep its restore offer with Auto-correct English on or off (`pendingCorrection`, `reconcileOwnedState`), never in secure, literal or autocorrection-off fields
- [ ] 3.5 The chevron's existing rule plus an `unknown` English word typed or at the caret, with `allSuggestions` giving a list for it; the last row of `CandidatePanel` is "Add to My words" or "Edit in My words", after "Wrong word?"; hide "Wrong word?" when `myWord` is set
- [ ] 3.6 Simulator host checks: an entry first in both Nepali modes, `neptypema` not corrected in Nepali + EN, a learned word below the entry; in English mode `iphone` gives `iPhone` with restore with Auto-correct English on and off and stays `iphone` in an autocorrection-off field, after one restore Space keeps `iphone` with `iPhone` still the first suggestion until the entry is saved again, `nep` suggests `NepType`, `NEPTYPE` stays; a lexicon pair `omw` → `On my way!` written and `Maya` → `Maya` ignored; the chevron for an unknown English word and not for `hello`; a save after a restore makes the next Space write `iPhone`; typing in the form reaches neither the host nor learning

## 4. Checks

- [ ] 4.1 Engine tests, accuracy check, English autocorrect check, `swift test`, the iOS builds and the simulator host pass

## 5. Manual checks

- [ ] 5.1 (manual) With Full Access off: add `नेप्टाइप` for `neptype` and `iPhone` with no shortcut from settings, add a word from the suggestion list while typing, use an iOS Text Replacement entry, type them in Notes in all three modes, then edit and delete
- [ ] 5.2 (manual) Change the iOS Text Replacement list and check the keyboard uses it the next time it appears
- [ ] 5.3 (manual) Install a newer build over the old one and check the list is still there, and check in a backup that the file is left out
