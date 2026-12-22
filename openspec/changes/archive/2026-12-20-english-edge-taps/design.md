## Context

`scripts/build-key-model.py` builds one letter-trigram table (27 × 27 × 26 bytes, each byte `-log2 P × 16`) from Roman Nepali spellings weighted by Nepali Wikipedia counts, mixed with 15% English from `engine/data/english-common-words.txt` (every fifth word left out). It writes the table only into `platforms/ios/NepTypeKeyboard/KeyLetterModel.swift`. Android reads the same bytes from `res/raw/key_letter_model.bin`, which nothing generates today; `KeyboardLogicTest` checks it matches the iPhone table.

`KeyDecoder` (Swift) and `KeyDecoder` (Kotlin) are the same algorithm. Each asks for the word typed so far (`letterContext`) and looks up one table. Neither knows the typing mode.

The build needs `data/compiled/roman-nepali-intentional.tsv.gz`, a private dictionary export kept out of Git, so only the maintainer can regenerate the tables.

## Goals / Non-Goals

**Goals:**
- One generator writes both tables for both platforms, and the Nepali table's bytes stay as they are.
- Each platform picks the table from the typing mode at the moment of the tap.

**Non-Goals:**
- Retuning `languageWeight`, `core` or `spread` per mode. They stay as tuned for the current table.
- English autocorrect (#261) and key positions (#260).
- Changing which letters Nepali + EN types for English words inside Nepali text.

## Decisions

**Weight English words by the square root of their Google Books count.** A trial with the decoder and the simulation (fast taps, 9 pt spread) compared three weightings on held-out English. Words right with the current table: 85.3% typed once each, 91.1% typed as often as people use them. Flat weighting: 88.3% and 93.2%. Full counts: 86.9% and 93.9%. Square root: 87.8% and 93.8%. The square root is close to the best on both, so rare and common words both do well. Counts come from `engine/data/english-suggestions.tsv` (score = 10 × log10 count), so the weight is `10^(score / 20)`. A word with no score gets that file's floor score (20).

**Keep the smoothing and byte format.** The English table uses the same unigram/bigram/trigram mix and the same encoding, so `bits` and both decoders read it unchanged.

**Tests find each table by its name.** `KeyLetterModel.swift` holds two base64 blocks. A test reads the block that follows `static let nepali` or `static let english`, then the text between the next `"""` pair, so the order of the blocks does not matter.

**The generator writes three files.** `KeyLetterModel.swift` holds both tables in base64; `res/raw/key_letter_model.bin` (unchanged) and a new `res/raw/key_letter_model_english.bin` hold the same bytes for Android. Writing the Android files from the script removes the hand-copied step. The Nepali table regenerates byte for byte from today's private export (checked before this change), so its committed bytes stay the same.

**iPhone: the table is a value, chosen per tap.** `KeyLetterModel` becomes a struct holding one table's bytes, with `static let nepali` and `static let english`. `KeyLetterModel.forLanguage(_ language: TypingLanguage)` returns `.english` for `.english` and `.nepali` for the other modes. It lives in its own hand-written file, `platforms/ios/NepTypeKeyboard/KeyLetterModel+Language.swift`, added to the keyboard target in the Xcode project and to `Tests/run-core.sh`. `TypingLanguage` comes from `Sources/NepaliCore`, which both of those compile. `tools/tap-simulation/run.sh` does not compile this file, because NepaliCore needs the Rust engine; the generated `KeyLetterModel.swift` stays free of `TypingLanguage`. `KeyDecoder.choose` takes the table as a parameter. `KeyboardGrid` gets a `letterModel` closure next to `letterContext`; the controller returns `KeyLetterModel.forLanguage(convertedSession.language)`, which never waits for a conversion (a letter never changes the mode). Alternative considered: one closure returning word and table together. Two closures keep the existing `letterContext` contract unchanged.

**Android: the table is chosen outside the decoder, as on iPhone.** `KeyLetterModel.load` loads both resources once into `KeyLetterModels(nepali, english)`. Its `forLanguage(language: TypingLanguage)` returns `english` for `TypingLanguage.ENGLISH` and `nepali` for the other modes. It is plain Kotlin, so a unit test can call it; `choose` cannot be unit tested, because `RectF` and `PointF` are stubs there. `KeyDecoder(lift)` no longer holds a table, and `choose` takes the chosen `KeyLetterModel`, or null where there is no listener, which types the nearest key as a missing word does. `KeyboardView.Listener` gains `letterModel()`, which the service answers with `models.forLanguage(convertedSession.language)`, which never waits for a conversion.

**Simulation.** `words.py` adds `english-common`: 10,000 held-out English words drawn with a fixed seed in proportion to their Google Books counts. The report types the Nepali sets with the Nepali table and the English sets with both tables, and the centre-tap check runs with both. `tap-simulation tune` keeps the Nepali table, as now, so the tuned weights stay comparable.

## Risks / Trade-offs

- [The weights were tuned on the mixed table] → The simulation shows the English table helps at the current weights. Retuning per mode is a separate change.
- [Only the maintainer can regenerate the tables] → `KeyboardLogicTest` checks each Android file matches its iPhone table, and a Swift test checks both tables have the right size and the English one prefers English patterns, so a stale or swapped file fails CI. A test of `forLanguage` on each platform catches a swapped mode-to-table choice.
- [The simulation is not real typing] → The pull request says so; real typing on a phone is a manual check.
- [Bigger app] → About 19 KB per platform.
