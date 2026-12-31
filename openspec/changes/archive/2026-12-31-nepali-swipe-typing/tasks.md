# Tasks

## 1. Engine-only prototype (no iPhone or Android work)

- [x] 1.1 Add `scripts/build-nepali-swipe.py` and generate `engine/data/nepali-swipe.tsv` by design decision 2, with the header and input hashes.
- [x] 1.2 Script check: two runs of the build give the same bytes.
- [x] 1.3 Script check: `nepalko`, `janchu`, `janchhu`, `pani`, `ma`, `cha` and `office` are in the list with the right words. (`jaanchu` is not listed on its own: a doubled letter makes the same path as `janchu`, so listing it adds size and reaches nothing new.)
- [x] 1.4 Script check: nothing from `non-nepali-words.txt` is in the list.
- [x] 1.5 Script check: the list is at most 2.5 MB.
- [x] 1.6 Name the new file in `data/sources/WIKIPEDIA-NE-ATTRIBUTION.txt` and `THIRD_PARTY_NOTICES.md` with its CC BY-SA 4.0 licence, after the maintainer approves the edit to the `.md` file; verify that both name the path.
- [x] 1.7 Let Git see the new check: in `.gitignore`, after the English swipe lines, add `!evaluation/nepali-swipe/`, `!evaluation/nepali-swipe/**` and `evaluation/nepali-swipe/__pycache__/`; verify with `git check-ignore` that a file in the folder is not ignored and one in its `__pycache__` is.
- [x] 1.8 Write a project-authored development set of Nepali and mixed sentences under `evaluation/nepali-swipe/`, for tuning only.
- [x] 1.9 Script check: no sentence of the development set is in `evaluation/realtext` or the Nepalipi sets.
- [x] 1.10 Record the English mode candidates of a fixed set of paths as a fixture, before `engine/src/swipe.rs` changes.
- [x] 1.11 Add the compact Nepali index and the ranking of design decisions 3 and 5 to `engine/src/swipe.rs`, with the `mode`, `state` and `learned` fields.
- [x] 1.12 Rust unit test: English mode candidates and their order equal the fixture, with `mode` 1 and with no `mode`.
- [x] 1.13 Rust unit test: several spellings that fit support their word, but do not win by number alone.
- [x] 1.14 Rust unit test: a bad path, layout, state or mode gives an empty answer.
- [x] 1.15 Rust unit test: a state inside inline code gives an empty answer, for an earlier backtick and for one still being typed.
- [x] 1.16 Convert the winning spelling and order the choices by design decisions 6 and 7.
- [x] 1.17 Rust unit test: `janchu`, `janchhu` and `jaanchu` each write जान्छु and offer it once.
- [x] 1.18 Rust unit test: `man` gives मन with nothing before it and `man` after `the`.
- [x] 1.19 Rust unit test: the bonus for the previous words has a cap, so a clean path for `computer` after Nepali words writes `computer`.
- [x] 1.20 Rust unit test: swiped text equals typed text plus Space over a fixed sample, with and without context and learned words, apart from the All Nepali exception in design decision 6.
- [x] 1.21 Rust unit test: `nepalko` in All Nepali writes नेपालको.
- [x] 1.22 Rust unit test: `pani` writes पनि with पानी beside it, and the other way round after `tato`.
- [x] 1.23 Rust unit test: a learned word is written for its spelling.
- [x] 1.24 Rust unit test: a word learned for `paani` only is written for the path that `pani` and `paani` share.
- [x] 1.25 Rust unit test: `ko` swiped after `ram` is a word of its own.
- [x] 1.26 Rust unit test: a word still being typed in `state` counts as the previous word.
- [x] 1.27 Rust unit test: `office` in All Nepali writes अफिस and offers `office`, also when the Roman word `office` is learned.
- [x] 1.28 Rust unit test: over the fixed sample in All Nepali, the written word has no Roman letters and the only Roman choice is its spelling.
- [x] 1.29 Rust unit test: `ma`, `office` and `janchu` in Nepali + EN write म, `office` and जान्छु.
- [x] 1.30 Rust unit test: the other language's best word is on the first page just inside the margin, and has no reserved place just outside it.
- [x] 1.31 Rust unit test: with more than ten choices, ten are offered and the Roman spelling is last.
- [x] 1.32 Rust unit test: `man` is offered once, on the first page, when मन is written and `man` is within the margin.
- [x] 1.33 Rust unit test: with a capital letter case, a Nepali word does not change, and `roman` equals `text` for a Roman choice.
- [x] 1.34 Rust unit test: one swipe converts at most four spellings.
- [x] 1.35 Add `evaluation/nepali-swipe/verify.py` with the sets of design decision 11 except hand-recorded paths, reusing the English path generator, and a report of accuracy, missing words, decode time and index memory.
- [x] 1.36 Script check: two runs of `verify.py` agree on accuracy.
- [x] 1.37 Script check: a word the list lacks counts as a miss, and the share of missing words is reported.
- [x] 1.38 Tune weights, bonus and margin on the development set only, then measure all sets once; verify that `cargo test --locked --release --manifest-path engine/Cargo.toml`, `python3 evaluation/english-swipe/verify.py` and `bash scripts/verify-accuracy.sh` pass with floors and baseline unchanged.
- [x] 1.39 **Go/no-go: stop here.** Report to the maintainer the results against the bar in design decision 1, the time and memory, typical mistakes in both modes, and a recommendation. Continue only after the maintainer says go in words. On a no-go, do none of the tasks below.

## 2. Finish the engine

- [x] 2.1 Set the floors 1 to 2 points under the measured values, and add the check, plus a check of the list file (hashes, format, exclusions, 99% sample), to `.github/workflows/shared-engine.yml` and `scripts/verify-local.sh`; verify that both pass.
- [x] 2.2 Script check: a floor above the measured value fails the check, and the message names the mode, the set and the value.
- [x] 2.3 Script check: a changed input file fails the list check with a clear message.
- [x] 2.4 Add the `swiped` session action by design decision 8.
- [x] 2.5 Rust unit test: after `swiped`, the previous words and the sentence's Nepali flag equal those after typing the word and Space, for a Nepali word, an English word, `don't` and `iPhone`.
- [x] 2.6 Rust unit test: `swiped` is refused while a word is being typed, and changes nothing.
- [x] 2.7 Rust unit test: a kept copy that takes another `swiped` holds no trace of the first word.
- [x] 2.8 Make `swipeWarm` prepare only the lists its mode needs.
- [x] 2.9 Rust unit test: English mode does not build the Nepali index, and All Nepali does not build the English one.
- [x] 2.10 Leave the list out of the `wasm32` build; verify that the website build works and `npm --prefix landing-page test` passes.
- [x] 2.11 Website test: a Nepali swipe request to the `wasm32` engine returns no candidates.
- [x] 2.12 Add the Swift and Kotlin calls on `InputSession` for swiping, warming and `swiped`.
- [x] 2.13 Swift unit test: the call reads a normal answer with `text` and `roman`.
- [x] 2.14 Swift unit test: an empty answer and a failure both give no choices.
- [x] 2.15 JVM unit test: the JSON code reads a normal answer with `text` and `roman`.
- [x] 2.16 JVM unit test: an empty answer and a failure both give no choices.

## 3. iPhone and iPad keyboard

Ranking, choice order and `roman` values are proved in Rust. These tests cover what the keyboard does: touch, edits, stale results and learning reports.

- [x] 3.1 Allow glides in Nepali + EN and All Nepali, and while a word is being typed with the caret at its end; warm the lists of the mode.
- [x] 3.2 Simulator host test: a drag over letters starts one glide with a trail in Nepali + EN and in All Nepali, and types no letter.
- [x] 3.3 Simulator host test: key-centre drags for `ma`, `ho`, `cha`, `le` and `ra` pass the threshold.
- [x] 3.4 Simulator host test: in Traditional, in a literal field and with Swipe typing off, a drag slides from key to key with no trail and no warm-up.
- [x] 3.5 Simulator host test: with the caret inside a word taken up again, a drag slides from key to key.
- [x] 3.6 Simulator host test: changing from English to Nepali + EN warms the new mode's lists.
- [x] 3.7 Apply a result by design decision 8.
- [x] 3.8 Simulator host test: `mero` typed, then `ghar` swiped in All Nepali, gives `मेरो घर `.
- [x] 3.9 Simulator host test: `(` typed, then `ghar` swiped, gives `(घर `, and `"` gives `"घर `.
- [x] 3.10 Simulator host test: a choice the person has paged to is the one written before the swiped word.
- [x] 3.11 Simulator host test: letters typed quickly just before the swipe are all in the typed word.
- [x] 3.12 Simulator host test: `teh` typed in Nepali + EN with a correction pending, then `world` swiped, gives `teh world ` with no restore chip.
- [x] 3.13 Simulator host test: in Nepali + EN, `teh` and Space, then `world` swiped while the restore chip shows, gives `the world ` with no chip.
- [x] 3.14 Simulator host test: a word swiped after `।` gets one leading space.
- [x] 3.15 Simulator host test: `mero` swiped at the start of a sentence writes `मेरो ` and the automatic capital resets.
- [x] 3.16 Simulator host test: after `tato` is swiped, typing `pani` offers पानी first.
- [x] 3.17 Simulator host test: going back into a swiped जान्छु finds the letters `janchu`.
- [x] 3.18 Extend the stale checks to the mode of the glide and the word being typed.
- [x] 3.19 Simulator host test: a mode change before the result drops it and leaves the text as it was.
- [x] 3.20 Simulator host test: a change of the typed word before the result drops it and leaves that word as it is.
- [x] 3.21 Simulator host test: a caret move before the result drops it and leaves the text as it was.
- [x] 3.22 Simulator host test: a change of field before the result drops it and writes nothing in the new field.
- [x] 3.23 Simulator host test: a cancelled glide leaves `mero` as the word being typed, with its suggestions.
- [x] 3.24 Simulator host test: an empty answer and a failure leave `mero` as the word being typed, with its suggestions.
- [x] 3.25 Show the choices in the engine's order and replace on tap, with the session restored first.
- [x] 3.26 Simulator host test: tapping पानी after a swipe wrote पनि gives `पानी ` in its place.
- [x] 3.27 Simulator host test: opening all suggestions and tapping `janchu` puts `janchu ` in place of `जान्छु `.
- [x] 3.28 Simulator host test: two replacements in a row leave only the last choice.
- [x] 3.29 Simulator host test: after a replacement, the next word's suggestions follow the chosen word and not the replaced one.
- [x] 3.30 Simulator host test: the full stop key after a swiped जान्छु gives the same text as after a tapped one.
- [x] 3.31 Simulator host test: Delete after a swipe removes only the space.
- [x] 3.32 Simulator host test: a replacement is given up when the field changes, with no text changed.
- [x] 3.33 Simulator host test: VoiceOver labels name each choice and the selected one.
- [x] 3.34 Report picks and uses by design decision 9.
- [x] 3.35 Simulator host test: a tapped choice is reported as a pick with its own spelling.
- [x] 3.36 Simulator host test: a learned word that a swipe wrote is reported as one use when the next word is swiped.
- [x] 3.37 Simulator host test: no use is reported after a replacement.
- [x] 3.38 Simulator host test: no use is reported after Delete.
- [x] 3.39 Simulator host test: a field where the keyboard does not learn reports nothing.

## 4. Android keyboard

Same split as group 3. The app has no instrumented tests, so emulator checks are run by driving the debug build and reading the field. Two cases of group 3 have no task here. `PendingLettersTest` already proves that finishing a word takes every letter still being converted. And a replacement cannot meet a change of field, because `chooseSwipe` checks the field and the caret and replaces in one step.

- [x] 4.1 Allow glides in Nepali + EN and All Nepali, and while a word is being typed with the caret at its end, in `SwipeRules.canStart`, `KeyboardView` and the input service; warm the lists of the mode.
- [x] 4.2 JVM unit test: `canStart` allows the three modes and a word being typed, and refuses Traditional, a literal field, Swipe typing off and a caret inside the word.
- [x] 4.3 Emulator check: a drag over letters starts one glide with a trail in Nepali + EN and in All Nepali, and types no letter.
- [x] 4.4 JVM unit test: key-centre drags for `ma`, `ho`, `cha`, `le` and `ra` pass the threshold.
- [x] 4.5 Emulator check: in Traditional, a drag slides from key to key with no trail.
- [x] 4.6 Emulator check: on the tablet layout, a glide starts in Nepali + EN.
- [x] 4.7 JVM unit test: the warm request carries the active mode.
- [x] 4.8 Apply a result by design decision 8.
- [x] 4.9 Emulator check: `mero` typed, then `ghar` swiped in All Nepali, gives `मेरो घर `.
- [x] 4.10 Emulator check: `(` typed, then `ghar` swiped, gives `(घर `, and `"` gives `"घर `.
- [x] 4.11 Emulator check: a choice the person has paged to is the one written before the swiped word.
- [x] 4.12 Emulator check: `teh` typed in Nepali + EN with a correction pending, then `world` swiped, gives `teh world ` with no restore chip.
- [x] 4.13 Emulator check: in Nepali + EN, `teh` and Space, then `world` swiped while the restore chip shows, gives `the world ` with no chip.
- [x] 4.14 Emulator check: a word swiped after `।` gets one leading space.
- [x] 4.15 Emulator check: `mero` swiped at the start of a sentence writes `मेरो ` and the automatic capital resets.
- [x] 4.16 Emulator check: after `tato` is swiped, typing `pani` offers पानी first.
- [x] 4.17 Emulator check: going back into a swiped जान्छु finds the letters `janchu`.
- [x] 4.18 Extend the stale checks to the mode of the glide and the word being typed.
- [x] 4.19 JVM unit test: `dropReason` drops a result when the mode is no longer the one of the glide.
- [x] 4.20 JVM unit test: `dropReason` drops a result when the word being typed has changed.
- [x] 4.21 JVM unit test: a caret move that is not the echo of our own edit makes the result stale, and `dropReason` drops it, with a Nepali word being typed. `SwipeGestureTest` already covers `selectionEchoInvalidates` and `requestStale` alone; keep those cases when `dropReason` gets its new arguments.
- [x] 4.22 JVM unit test: `dropReason` drops a result with `generationChanged` in a Nepali mode, which is how a change of field shows. `SwipeGestureTest` already covers it in English mode.
- [x] 4.23 Emulator check: a cancelled glide leaves `mero` as the word being typed, with its suggestions.
- [x] 4.24 Emulator check: `` `mero `` typed with its opening backtick, then `ghar` swiped, gives no result, and `` `mero `` is still the word being typed.
- [x] 4.25 Show the choices in the engine's order and replace on tap, with the session restored first.
- [x] 4.26 Emulator check: tapping पानी after a swipe wrote पनि gives `पानी ` in its place.
- [x] 4.27 Emulator check: opening all suggestions and tapping `janchu` puts `janchu ` in place of `जान्छु `.
- [x] 4.28 Emulator check: two replacements in a row leave only the last choice.
- [x] 4.29 Emulator check: after a replacement, the next word's suggestions follow the chosen word and not the replaced one.
- [x] 4.30 Emulator check: the full stop key after a swiped जान्छु gives the same text as after a tapped one.
- [x] 4.31 Emulator check: Delete after a swipe removes only the space.
- [x] 4.32 Emulator check: TalkBack labels name each choice and the selected one.
- [x] 4.33 Report picks and uses by design decision 9.
- [x] 4.34 Emulator check: a tapped choice is reported as a pick with its own spelling.
- [x] 4.35 Emulator check: a learned word that a swipe wrote is reported as one use when the next word is swiped.
- [x] 4.36 Emulator check: no use is reported after a replacement.
- [x] 4.37 Emulator check: no use is reported after Delete.
- [x] 4.38 Emulator check: a field with `IME_FLAG_NO_PERSONALIZED_LEARNING` reports nothing.

## 5. Release checks

- [x] 5.1 Make the wording of the Swipe typing row fit all three modes in both apps.
- [x] 5.2 JVM unit test: a saved "off" still reads as off on Android.
- [x] 5.3 Simulator host test: a saved "off" still reads as off on iPhone.
- [x] 5.4 Let `evaluation/nepali-swipe/verify.py` read hand-recorded paths from a file, with floors of their own, and report them beside the computer-made ones. With no file it says so and passes.
- [x] 5.5 Script check: a small made-up path file is read and measured, and a floor above its result fails.
- [x] 5.6 Run `bash scripts/verify-local.sh` and the Android and iPhone test suites; verify that they pass.
- [x] 5.7 Take screenshots on a small and a large phone for the pull request.

## 6. Manual checks (only a person can do these)

Left unchecked by an agent, and listed in its report.

- [ ] 6.1 **Manual.** Measure on a real iPhone: finger up to text, and keyboard memory in each mode with and without voice typing. Compare with the limits in design decision 10 and report the numbers.
- [ ] 6.2 **Manual.** Measure finger up to text on a real Android phone. Compare with the limit and report the number.
- [ ] 6.3 **Manual.** Record paths by hand for a fixed list of Nepali and English words on both phones, add the file and set its floors. If the results fall below the bar in design decision 1, ask the maintainer before going on.
- [ ] 6.4 **Manual.** Type a page of everyday Nepali and mixed text by swiping on both phones. Check that no text is lost or changed, and list the mistakes.
