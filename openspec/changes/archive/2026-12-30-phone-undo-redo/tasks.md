## 1. Shared cases

- [x] 1.1 Add `shared/fixtures/phone-undo-redo.json`: edits and app reports in, history and undo and redo results out, for each kind of step in the spec, double space, a mark for an automatic space, a letter added to a finished word, a cursor inside a word, `छु`, `श्रीमान्`, a family emoji, a held Delete, a report that fits at no place or at two, one word in an empty field and one after fewer than 8 existing characters (both undone and redone), a word after 1,000 characters, a paste over the limit, undoing back through several pastes of 600 characters, and a pause, a restart and a late report inside a word with and without the marked word reported

## 2. Android

- [x] 2.1 Add `EditHistory.kt` with `tail`, `begin`, `end`, `join`, `wordOpen`, the 20-step limit and `plan`; unit tests run the shared cases
- [x] 2.2 Unit test: a new edit clears redo, and a delete of unknown text clears the history
- [x] 2.3 Add the recording connection and use it in `edit`, with key events reported by hand; unit test each method in the design's table, with a cursor inside the word and a selection
- [x] 2.4 Mark where steps begin, end and join at the call sites, including Traditional, English without Auto-correct, taking up a finished word and the Delete slide (finished, cancelled, word taken up again)
- [x] 2.5 Undo and redo as one batch edit after the check, then reset the typing state; test that nothing is sent when the text, field or selection differs or the app does not answer, also when nothing would be removed; test an empty field
- [x] 2.6 Forget on cursor moves, editor actions, field changes, `onFinishInputView`, dictation (phrases, its restore) and literal fields, and compare when the grace period ends; test Space drag and Send within the grace period, ten quick words reported after 400 ms, hiding while the field keeps focus, and a field restarted after a word and after each character
- [x] 2.7 Add `BarContent.UndoRedo` to the composer and layout; extend `BarStateTest` and `BarCatalogueTest` for order, staying after a tap, hiding while a word is open, dimming and 320dp with the microphone key
- [x] 2.8 Draw and speak the buttons, and handle taps without repeat
- [x] 2.9 Check on the emulator, as the unit tests cannot run the input method service: undo and redo leave the learned choices unchanged, Space and a full stop right after Undo, one Undo after joining the typed word with the next one, and a Delete slide over an English word being typed, finished and cancelled
- [x] 2.10 Run the Android build, unit tests and an emulator check with screenshots on a small and a large screen

## 3. iPhone

- [x] 3.1 Add `EditHistory.swift`; a test in `Tests/run-core.sh` runs the shared cases
- [x] 3.2 Add the recording editor with `hasText`, and mark where steps begin, end and join, also across `removeText`; simulator host checks for typing, Traditional, choices, swipe, paste, emoji, double space, full-stop swap, Delete and held Delete
- [x] 3.3 Record a marked autocorrection at Space; host checks for the next word, the restore chip, Delete into it and the chip going away by itself
- [x] 3.4 Move `erase` out of `VoiceKeyboard` for both to use, with success only when the text before the step is confirmed; the existing voice host checks pass, and a new one covers an app that ignores deletes
- [x] 3.5 Undo and redo with the check, keys waiting meanwhile, then reset the typing state; host checks for changed text, partial text, one sentence only, no answer, an empty field, an app that ignores or stops accepting deletes, and Space and a full stop right after Undo
- [x] 3.6 Forget on cursor moves, field changes, hiding, dictation (phrases, "Insert dictation", its Undo) and literal fields, and compare when the grace period ends; host checks, with Space drag and a cleared field within the grace period, and a pause inside a word in an app that leaves out the marked text
- [x] 3.7 Put the buttons in the bar with the short mode name where needed; host checks at 320, 375 and 430 points with and without the microphone key, for staying after a tap and for hiding while a word is open
- [x] 3.8 Add the build value; host check that the bar and typing are unchanged with it off
- [x] 3.9 Test that undo and redo report nothing to the learned choices
- [x] 3.10 Run the simulator host, voice host and iOS builds, with screenshots on iPhone SE and a Pro Max

## 4. Manual

- [ ] 4.1 Run the iPhone trial in `design.md` on a real iPhone and record the result there
- [ ] 4.2 Try undo and redo in WhatsApp, Messages and Chrome on a real Android phone
- [ ] 4.3 Maintainer: approve and correct the paragraph on undo in `platforms/ios/README.md`
