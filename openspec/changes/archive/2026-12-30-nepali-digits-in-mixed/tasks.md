## 1. Engine

- [x] 1.1 Honor Nepali digits in Nepali + EN in rendered text, `digit_keys` and `append_key`; keep English and the defaults as they are; update the comments that say All Nepali only
- [x] 1.2 Update `engine/tests/suite/digit_keys.rs`: Nepali + EN gives the same numbers as All Nepali when on, 0–9 when off or unsaved, and leaves words, emails, links and code as typed
- [x] 1.3 Honor voice flag bit 2 in Nepali + EN; update `voice_text.rs` tests for on, off and English, and the comment in `shared/include/neptype_engine.h`

## 2. Website

- [x] 2.1 Keep one saved choice per mode in `web-tool.mjs` and enable the switch in Nepali + EN; after undo or redo, compose again before showing the output when the restored mode's choice differs from the one sent
- [x] 2.2 Update `web-tool-async-choice.test.mjs`: default off and enabled in Nepali + EN, separate choices, an earlier saved `on` leaves Nepali + EN off, blocked storage, and undo and redo across a mode change each ask again with the restored mode's choice
- [x] 2.3 Update `web-engine.test.mjs` for Nepali + EN with digits on
- [x] 2.4 Update `verify-homepage-browser.mjs` for the switch in Nepali + EN and run it
- [x] 2.5 Correct the switch text in the full stop and numbers article, in English and Nepali

## 3. Mac

- [x] 3.1 Save and read the choice per mode in `MacNepaliDigits`, with the older keys for All Nepali only; cover it in `MacNepaliDigitsTests`
- [x] 3.2 Input method: enable the menu item in Nepali + EN, save per mode and use the mode's choice for typing and dictation
- [x] 3.3 Input method checks: typing, menu, separate choices and voice flags in Nepali + EN; practice in `VoiceCheck.swift` passes flags value 7 with the switch on in Nepali + EN and off in All Nepali
- [x] 3.4 Typing pad: enable the setting and both menu items in Nepali + EN, save per mode, and pick up changes made in the input method; update its smoke checks
- [x] 3.5 Update `testNepaliDigitsAreAViewSettingThatUndoKeeps` in `ComposerTests.swift` and its comment: Nepali + EN with digits on gives `३ बजे 5kg`

## 4. Windows

- [x] 4.1 `nepali_digits.h`: a saved value per mode, and the effective value in both Nepali modes; cover it in `nepali_digits_test.cpp`, with the real engine too
- [x] 4.2 Keyboard: use the mode's choice for typing and dictation, and check the text before a number in both Nepali modes
- [x] 4.3 Tray and pad menus: enable the item in Nepali + EN and save for the mode shown; the pad's worker gets that mode's choice
- [x] 4.4 Voice practice: pass the Nepali + EN choice in `practice_window.cpp`; in `practice_test.cpp`, with it on in Nepali + EN and off in All Nepali, a phrase with `5` shows `५`

## 5. Linux

- [x] 5.1 `settings.py`: a saved value per mode, keeping the other settings; cover it in `test_nepali_digits.py`
- [x] 5.2 Keyboard: enable the switch in Nepali + EN, save per mode and hand the composition the new mode's choice when the mode changes; say "in Nepali + EN and All Nepali" in the switch's tooltip; cover each in `test_nepali_digits.py`
- [x] 5.3 Typing pad: enable the switch in Nepali + EN, save per mode and pick up changes made in the keyboard

## 6. Checks

- [x] 6.1 Engine tests, `scripts/verify-accuracy.sh` with no change to the baseline, and `scripts/verify-local.sh`
- [x] 6.2 Take website screenshots of the switch on in Nepali + EN on a small and a large screen, and Mac screenshots of the pad's setting

## 7. Manual

- [ ] 7.1 Manual: on a Mac, turn the item on in the input menu in Nepali + EN, type `3 baje` in another app, and check All Nepali is unchanged
- [ ] 7.2 Manual: on Windows, the same from the tray, type `covid19` and `3 baje`, and take screenshots at 1366 × 768 and 1920 × 1080
- [ ] 7.3 Manual: on Linux with IBus, the same from the input menu and the typing pad
