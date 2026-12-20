## 1. Engine

- [x] 1.1 Accept one no-break space in `full_stop`, with a test for a word, a short form and two spaces of either kind
- [x] 1.2 Write the purnabiram after an English word and its space in a Nepali sentence, with a test per boundary in the spec, including a no-break space after the word and after a full stop
- [x] 1.3 Offer both marks after such an English word in `full_stop_choices`, with a test

## 2. Mac

- [x] 2.1 Replace and restore the real space character, with a no-break space case in `checkWordCorrection`
- [x] 2.2 Finish a picked word on punctuation, with cases for `.`, `,`, an app that hides its text, and a joined word left as before
- [x] 2.3 Reset the sentence after `।`, `?` and `!` and keep it after the other marks, with a case for each direction

## 3. Phones

- [x] 3.1 iPhone: ask for the mark before removing the automatic space; check `म office` tapped then `.` in the simulator host
- [x] 3.2 iPhone: finish a paged choice on punctuation; check `.` and `,` in the simulator host
- [x] 3.3 iPhone: reset the sentence after a written `।`; check an English sentence after it, and `office.` after a picked word and a comma, in the simulator host
- [x] 3.4 Android: the same three changes, with the choice of mark and the sentence reset in a unit-tested helper

## 4. Windows

- [x] 4.1 Replace and restore the real space character, with a test of `StopChoice::typed`
- [x] 4.2 Track whether a suggestion was picked, with a test, and finish it on punctuation in the live service
- [x] 4.3 Keep a pick of the typed text in the same token, with tests for a word and a number, and leave a joined word as before, with a test

## 5. Linux

- [x] 5.1 Restore the real space character for an ellipsis, with a test
- [x] 5.2 Keep a picked word through punctuation, with tests for `.`, `,`, Space before the suggestions arrive, a later letter, and the ninth option
- [x] 5.3 Keep a pick of the typed text selected through punctuation, with a test using Nepali digits

## 6. Checks

- [x] 6.1 Engine tests, accuracy check, Mac input checks, Windows and Linux tests, Android unit tests and the iOS simulator host pass

## 7. Manual checks

- [ ] 7.1 (manual) Type `ghar`, Space, `.` in a web editor in Chrome on Mac, Windows and Linux, on an iPhone and on an Android phone
- [ ] 7.2 (manual) Pick a suggestion with ↑/↓ on Windows and Tab on Linux, then type `.`
