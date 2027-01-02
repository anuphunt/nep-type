## 1. Shared cases

- [ ] 1.1 Add `shared/fixtures/phone-delete-slider.json`: text, finger positions and time at the left end in; letters, chosen text and tick places out. Cover `छन् घर`, `श्रीमान् घर`, `छन्।`, a line break after a halanta, `जान्छु`, `पर्‍यो`, `श्रीमान्`, a family emoji, a skin tone, a flag, spaces, line breaks, fewer than 16 points, sliding back, growing by words, moving inside the 12 point zone after growth, the way back from 200 letters, the end of the text and text over 1,000 units

## 2. Android

- [ ] 2.1 Add `DeleteSlide.kt` with the letters rule shared from `EditHistory.kt`, and move `DeleteSwipe.span` into it; run the shared cases in a new `DeleteSlideTest`
- [ ] 2.2 Send letters instead of words from `KeyboardView` to the service, with the timer at the left end; keep the selection, the lift, the cancel and the word taken up again
- [ ] 2.3 End the slide as cancelled when the keyboard is hidden or its size changes, drop it without a write when another field starts, and keep it when the same field restarts with the same text; compare the text again right before deleting; unit test the comparison, also with a wider selection and with a cursor only on lift
- [ ] 2.4 Let the history set `fromStart` after a slide that empties the field and forget when it knows nothing else; add both cases to `EditHistoryTest`
- [ ] 2.5 Draw the ruler and the red button, both as high as the Delete key, in light and dark, without a fade when animations are off
- [ ] 2.6 Add `BarContent.DeletePreview` to the composer and layout; extend `BarStateTest` and `BarCatalogueTest` for order, no hit targets, cut text and 320dp
- [ ] 2.7 Show dots and equal ticks in password fields; unit test the text given to the bar and ruler
- [ ] 2.8 Give one vibration for each update that changes the choice, stronger at the start of a word, only with key vibration on; unit test which one is chosen
- [ ] 2.9 Check on the emulator, as unit tests cannot run the input method service: tap, hold, fast typing over Delete, a second touch during the slide, slide and lift, back to the start, cancelled touch, a change between two boxes of the same type on a web page, without hints and with different text, an app that restarts its field, selected text, empty field, cursor in the middle, a word being typed in Nepali and in English and with the cursor inside it, one Undo, Undo after emptying a field with a draft, Traditional, the symbol pages and a password field
- [ ] 2.10 Run the Android unit tests and build

## 3. iPhone

- [ ] 3.1 Add `NEPTYPE_DELETE_SLIDER` and `NepTypeDeleteSlider`, on in Debug and off in Release, with a test override; host check that Delete acts on touch when it is off
- [ ] 3.2 Add `DeleteSlide.swift` with the letters rule shared from `EditHistory.swift`; run the shared cases from `run-core.sh`
- [ ] 3.3 With the value on, delete on lift, repeat after 400 ms, and finish a held Delete before the next key; host checks for a tap, a hold, a cancelled touch, fast typing and the VoiceOver action
- [ ] 3.4 Follow the slide in `KeyGridView`, with the timer at the left end and other touches turned away; host checks for the start conditions, two slides in a row, a slide right after Undo, and that the app gets no edit before the lift
- [ ] 3.5 Delete on lift as in design decision 5; host checks for the cursor in the middle, text the app changed, one sentence only, an app that ignores deletes or stops part way, an app that leaves out the marked word, a word being typed in Nepali and in English (part deleted, back to the start, and with the cursor inside it), a corrected word with its restore chip showing, and a key pressed at once after the lift
- [ ] 3.6 Record the slide as one step; host checks for Undo, for a prefilled field emptied by one slide, for a whole reported sentence, and that a deletion that fails forgets the history
- [ ] 3.7 End the slide without an edit on a cancelled touch, field change, hiding or size change; host checks for each
- [ ] 3.8 Draw the ruler and the preview in light and dark, without a fade with Reduce Motion; host checks that the ruler, the button and the Delete key have the same height, at 320 points, for a long choice, and that no bar control can be tapped
- [ ] 3.9 Show dots and equal ticks in secure fields; host check
- [ ] 3.10 Give the vibration through `KeyTaps`, with the same rule as Android
- [ ] 3.11 Run the core tests, the simulator host checks and both iOS builds

## 4. Both phones

- [ ] 4.1 Check that no chosen text is logged, stored or sent: search the change for logging, storage and analytics calls
- [ ] 4.2 Take screenshots during a slide in light and dark on a small and a large phone, with sample text, for the pull request

## 5. Manual

- [ ] 5.1 Run the iPhone trial in `design.md` on a real iPhone and record the result there
- [ ] 5.2 Try the slide in WhatsApp, Messages and Chrome on a real Android phone
- [ ] 5.3 Decide after the trial whether to turn the value on in Release
