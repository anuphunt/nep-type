## 1. Engine

- [x] 1.1 Add `engine/src/learning.rs` with the table format, read limits and sorted output; test damaged text, a dropped bad entry and a refused newer version
- [x] 1.2 Implement a pick with fading rounded down; test 400 points counting as 100 after 180 days, two same-day picks, a clock that went back, a 1970 pick followed by a right one, and a spelling first picked in 1970
- [x] 1.3 Implement the leading word; test one pick, two picks 90 days apart, two picks 91 days apart, the Roman word as typed, and a pick and a use of the leading word after three years
- [x] 1.4 Lower other words on a pick; test a stray default pick 30 days and 80 days after three picks and on the day of two picks, three picks replacing a 400-point word, and default picks removing the spelling
- [x] 1.5 Ignore picks that are not learned; test the first suggestion with nothing stored, `office`/अफिस in All Nepali, `bus`/बस in Nepali + EN and picks of `bus` undoing it, and an email address
- [x] 1.6 Implement a use; test a year of daily uses, two uses within 24 hours, a use of a word that does not lead, and a use with a 1970 time
- [x] 1.7 Evict the least recently used spelling and the weakest fifth word; test a full table keeping today's word
- [x] 1.8 Implement import; test a saved word, a pending word plus one pick, the Roman word, a saved and a waiting word for one spelling, a second import and 256 + 256 entries
- [x] 1.9 Add the `learned` query (null for a newer table) and the three C functions, raise the ABI to 3 in the header and the C++, JNI and Python adapters; test the query and the C functions
- [x] 1.10 Add `learned` to `Session`, taken from the `session` query and kept out of its state; test the learned word first with only that word moved, `pani,`, a word not offered, the Roman word still offered, a continued word, an empty map, and a state with no trace of the map
- [x] 1.11 Test that the Composer path gives the same first word as the session for `pani` and `pani,` from one table

## 2. Swift core

- [x] 2.1 Add `LearnedChoices`, `InputSession.learned` and `mayLearn`; test import from saved and pending maps with removal of the old keys, a refused table leaving table and old keys untouched, a new person writing nothing, a use reaching the engine only for a learned word, a keyboard pick of the Roman word counting only against a learned word, a session copy made before a pick ordering by the new map, and `mayLearn` false for a literal and a secure field
- [x] 2.2 Move `LocalExperience` to `LearnedChoices`; update its test for two picks, a stray pick and import of `spellings`

## 3. iPhone

- [x] 3.1 Keyboard: replace the saved and pending maps and the reorder with `LearnedChoices`, report uses, keep literal fields excluded, and report a tap on the Roman word through `LearnedChoices.pick(keyboard: true)`; update `platforms/ios/Tests/SimulatorHost/main.swift` to the new store, with checks that two taps put a word first, a tap on the Roman word with nothing learned stores nothing, taps on `bus` after बस is learned bring `bus` back first, and earlier saved spellings are imported
- [x] 3.2 App pad: keep its `LocalExperience` calls working

## 4. Mac

- [x] 4.1 Typing pad: keep its `LocalExperience` calls working; pad self-test still passes
- [x] 4.2 Input source: load `LearnedChoices`, report picks and uses, skip secure input; add a self-test check that two Tab picks put the word first for the next word and that nothing is stored with learning off

## 5. Android

- [x] 5.1 Add `LearnedChoices.kt`, `InputSession.learned` and `mayLearn`; unit-test import with removal of the old keys, the refused table, a new person and a keyboard pick of the Roman word with a stub engine, and `mayLearn` false for a literal field and for `IME_FLAG_NO_PERSONALIZED_LEARNING`
- [x] 5.2 Keyboard: replace the saved and pending maps and the reorder, report uses, gate both with `mayLearn`, and report a tap on the Roman word through `LearnedChoices.pick(keyboard = true)`
- [x] 5.3 Pad: move `LocalExperience.kt` to `LearnedChoices`

## 6. Windows

- [x] 6.1 `engine.hpp`: bind the three functions; `local_experience.hpp`: store `learned.json`, import `spellings.tsv`; the pad's document worker owns a `LearnedStore` over those files, since the engine lives on its thread; update `local_experience_test.cpp` (the table stored and read back, earlier spellings offered until taken over, a refused table left on disk) and the pad shortcuts test (two picks move the word)
- [x] 6.2 Add `learned_store.h`: a table store over two callbacks (read text, write text) that re-reads before each pick or use; test, under clang with the real engine, two stores sharing one text keeping both picks, and a pick of the Roman word storing nothing unless a word is learned
- [x] 6.3 Windows keyboard: back the store with the registry value, reload it and set preferences on focus, report picks and uses at commit

## 7. Checks

- [x] 7.1 Run here and passing: engine tests, `scripts/verify-accuracy.sh` with an unchanged baseline, `swift build`, the Mac pad smoke and shortcut tests, the Mac input source self-test, and the Windows tests that run under clang (with the real engine). Left to CI, because this Mac has no Xcode, Android SDK or Windows: `swift test`, the iOS build and simulator host, the Android unit tests and build, and the Windows build

## 8. Manual checks

- [ ] 8.1 (manual) On an iPhone and an Android phone with saved spellings from the current release, update and check that a saved word still comes first
- [ ] 8.2 (manual) On Windows, pick the second suggestion for a word in Notepad and then in WordPad with both open, then type it again in each; repeat in the typing pad after an update with an existing `spellings.tsv`
- [ ] 8.3 (manual) On Mac, pick the second suggestion twice with Tab in TextEdit, then type the word again; check nothing is learned in a password field
