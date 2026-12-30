## 1. Engine: the list

- [ ] 1.1 Add `engine/src/my_words.rs` with the stored format and limits; test empty and damaged text, single bad entries dropped, a refused version 2, spellings `ram1`, `ram bdr` and `राम` refused, spaces trimmed, a line break refused, 64 and 65 characters, and capitals folded to one key
- [ ] 1.2 Add set, remove and edit with the errors `spelling`, `word`, `long`, `exists` and `full`; test replacing only with `replace`, an edit that changes the spelling, an edit to a taken spelling leaving both entries, and entry 501 refused with nothing removed
- [ ] 1.3 Add `find` and `place`; test any capitals, a saved word equal to its spelling keeping the typed letters, the endings मा, को and हरूलाई, `iphoneko`, `Samko` with `sam` → `sam`, the longest key, an entry for the whole word before an ending, `janma` with `jan` saved, and `rama` with `ra` saved
- [ ] 1.4 Add the `myWords` query with `remove`, `set` and `find`; test null for a newer version, and `find` by Roman letters, by Roman letters with marks, and by a written word with and without an ending and by one part of `राम बहादुर`

## 2. Engine: typing

- [ ] 2.1 `Session`: take `myWords` from the `session` query, outside its state; test both Nepali modes, a learned word second, the other suggestions in their former order, the Roman word kept, `neptype,`, `da.`, `eSewa`, a word taken up again, a selected word before the saved one, addresses, code and hashtags unchanged, and a state with no trace of the list
- [ ] 2.2 `Composer`: `myWords` action, `applied_words`, `tokens_with`, `choose_at` and `choicesFor`; test `neptype ma`, `da. ram`, picking the Roman word and back with undo and redo, a saved word picked again, and an entry added or deleted leaving the words in the text as they were, both an applied and a picked `eSewa` among them, and voice text inserted before a saved word leaving that word as it was
- [ ] 2.3 `learned` query: count nothing where a saved word comes first; test ten picks leaving the table unchanged, picks for `janma` still counted, and the learned word first again after the entry is deleted
- [ ] 2.4 `englishSuggestions`: take `myWords`; test `teh` not corrected in English mode and in Nepali + EN, `iPhone` first for `iphone` in English mode, a Nepali word not offered there, and `iPhone` typed whole not corrected
- [ ] 2.5 Test that session, composer and `choicesFor` give the same first word for one list, and that every query answers the same with an empty list and with none
- [ ] 2.6 Measure a `session` query with 0 and 500 entries in a release build; keep the added time under 1 ms on a developer Mac, and record both numbers in the pull request
- [ ] 2.7 Run the engine tests and `scripts/verify-accuracy.sh`; the baseline stays as it is

## 3. Swift core

- [ ] 3.1 Add the `MyWords` store over a file; test adding, a change read again before each write, a missing file, a file that cannot be read left untouched, a newer version left untouched, a failed write reported, and the excluded-from-backup mark after each write
- [ ] 3.2 Pass the list from `InputSession`, `Composer`, `LearnedChoices` and `Transliterator`, and replace `orderedCandidates` with `choicesFor`; the Mac pad keeps its behavior with no list, and `platforms/ios/sync-core.sh --check` passes

## 4. iPhone

- [ ] 4.1 (manual) On a real iPhone with Full Access off, check that the keyboard reads a file the app wrote to the App Group container. If it cannot, stop and ask the maintainer
- [ ] 4.2 Keyboard: load the list each time it appears, pass it to typing and English suggestions, and add it to the English lookup key; simulator host checks for `neptype`, `neptypema`, `iphone`, a password field, English mode, Traditional and a list changed between two appearances
- [ ] 4.3 Keyboard: "Add word" row and panel, with the pages for no Full Access and for a failed save; host checks that Save updates the word being typed and writes nothing to the text field, that Close changes nothing, and that a refused link keeps the line "NepType → ⚙ → My words"
- [ ] 4.4 Keyboard: "Edit word" in place of the report row; host checks for a word being typed, one with an ending and one written before, and that a report for another word is the same as with no list
- [ ] 4.5 App: `neptype://my-words` and the waiting spelling; test that the link has no word, that the spelling is used once, that one older than 10 minutes is deleted, and that `neptype://voice` still works
- [ ] 4.6 App: "My words" row above "Rate" and "Report" on the gear page, and its page and form, with the pad using the list and hiding "Wrong word?" for a saved word; container host checks for exactly the words in the spec and no others, an empty list, add, edit, replace question, delete question, full list, newer version, unreadable file, plain letters in "Roman", labels, the largest text size and landscape
- [ ] 4.7 Run the key time check with 500 entries

## 5. Android

- [ ] 5.1 Add the `MyWords.kt` store and the `dataExtractionRules` file and pass the list from `InputSession`, the composer, `LearnedChoices` and English suggestions, with `choicesFor` in place of `orderedCandidates`; unit-test the store as in 3.1 with a stub engine, without the backup mark
- [ ] 5.2 Keyboard: use the list and follow changes to it; add the row and panel and "Edit word"; unit-test when each row shows, with `IME_FLAG_NO_PERSONALIZED_LEARNING`, a literal field, English mode, Traditional, a word with an ending and a word written before
- [ ] 5.3 App: `MyWordsActivity`, not exported, opened from the "My words" row above "Rate" and "Report" on the gear page and from the keyboard, with exactly the words in the spec; the pad uses the list and hides "Wrong word?" for a saved word; extend `ManifestTest` to check that the activity is not exported and that backup is off and the list is left out of device transfer

## 6. Privacy

- [ ] 6.1 Extend the iPhone and Android analytics tests: adding, using, editing and deleting entries sends no event, and no event property can hold an entry or a count
- [ ] 6.2 Extend the word report tests: with entries saved, a report for another word has the same word and choices as with none
- [ ] 6.3 Say in `landing-page/legal-pages.mjs`, in the phone sections, that My words stays on the phone and is not in backups; run the website tests

## 7. Checks

- [ ] 7.1 Run `scripts/verify-local.sh`, the iPhone simulator and container hosts, and the Android unit tests and build
- [ ] 7.2 Take screenshots of the page, the form, the panel and both rows on a small and a large iPhone and Android phone, with sample words only
- [ ] 7.3 (manual) On an iPhone and an Android phone: add a word in the app and type it in another app; add one from the keyboard; update from the released version and from this version to a later build, and check that the entries stay
- [ ] 7.4 (manual) On an iPhone: do 7.3 with Full Access off, and check that the panel's button or its written steps lead to the page
