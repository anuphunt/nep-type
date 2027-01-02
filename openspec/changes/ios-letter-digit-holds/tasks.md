# Tasks

## 1. Before any code

- [ ] 1.1 Confirm that the maintainer has approved this spec, that the follow-up to `phone-number-row` has merged and that pull request 495 has merged or closed; then rebase, read the changed iPhone code again and correct this design where it no longer matches

## 2. Digits on held letters

- [ ] 2.1 In `updateKeyboard`, offer the digits of `q` to `p` on the Roman letters page while `showsNumberRow` is false, and clear them otherwise, extending `offerHeldDigit` to several choices so that the corner digit, hint and VoiceOver actions are set with them; verify in the simulator host the offered digits and corners for English, Nepali + EN, All Nepali and a literal field, and none on `a` or with the row on
- [ ] 2.2 Write a chosen digit through its digit key when it is the digit that key types now, and as written otherwise, finishing waiting letters first; verify `covid19`, `mp3`, `घर२`, `10` from `q` and `p`, and the quick `mp` case
- [ ] 2.3 Refresh the keys from `viewDidLayoutSubviews` when the drawn number row no longer matches `showsNumberRow`; verify by going upright, sideways and back with no key press or `viewWillAppear` between, checking the row, corners and holds each time, and verify the **Number row** switch does the same
- [ ] 2.4 Verify that Shift does not change the digit, a tap still types the letter, and lifting away from the choices types nothing
- [ ] 2.5 Keep the popup's first choice until the finger has moved 8 points sideways since it opened; verify with a 1-point move after a press just past the right edge of `e` and after a short drift from `w` to the left, to the right and down, that a real slide still picks `३`, that a slide straight down types nothing on `e` and on a Traditional letter, and that the existing Traditional and digit-key hold checks pass

## 3. Swipe, preview and one-handed mode

- [ ] 3.1 Stop the hold timer when a swipe starts; verify that a slow swipe of `world` opens no digits and writes `world`
- [ ] 3.2 Drop the traced swipe when the choices open; verify that holding `e` and sliding to `३` types `३` with no trail and no word
- [ ] 3.3 Verify that the preview shows the letter and then hides for the choices, and that the choices open with **Key preview** off
- [ ] 3.4 Verify `q` and `p` at both sides in one-handed mode: the choices are inside the keyboard and lifting types the key's own digit, also after a press in the space beside `p` at the left followed by a 1-point move

## 4. VoiceOver

- [ ] 4.1 Verify that the actions on `e` are named `3` and `३` in Nepali + EN and only `3` in English, that running one types it, that activating the key types `e`, and that there is none with the row on

## 5. Checks and pull request

- [ ] 5.1 Update existing simulator-host checks that hold a letter `q` to `p` past 0.4 s, then run the simulator host and `platforms/ios/Tests/run-core.sh`, and record the results
- [ ] 5.2 Capture the letters page with corner digits and an open hold on an iPhone SE and a Pro Max in Nepali + EN, All Nepali and English, plus capital keys at 320 points and one-handed mode; check that no corner digit touches its letter, and put the images on the `pr-screenshots` branch

## 6. Manual checks on a real iPhone

- [ ] 6.1 With VoiceOver on, reach and run the digit actions
- [ ] 6.2 Type and swipe for a few minutes and note any digit typed by accident
