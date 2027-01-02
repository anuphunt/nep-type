# Tasks

## 1. Number row

- [x] 1.1 Read a missing **Number row** value as off on Android and verify with a unit test that a saved on or off choice is kept
- [x] 1.2 Read a missing **Number row** value as off on iPhone and verify the switch is off and no row shows until it is turned on
- [x] 1.3 Show the row above the letters in every iPhone typing mode once it is on, hide it again when turned off or on a phone on its side, and verify each mode's digits
- [x] 1.4 Grow iPhone height by one key row and verify `KeyLayoutTests` still match Apple with the row off
- [x] 1.5 Keep the row inside the one-handed width and verify both sides, with swipe typing under the row
- [x] 1.6 Show or hide the row at once when an iPhone is turned, and verify both directions
- [x] 1.7 Hide Traditional's held letter digits while the row is on and verify they are back when it is off

## 2. Digits by mode

- [x] 2.1 Let the mode alone decide the digits on both phones and verify a Nepali digits choice saved by an earlier version changes nothing
- [x] 2.2 Offer the other script on every held digit key outside literal fields on Android and verify with a unit test
- [x] 2.3 Write an English word still being typed together with a held digit or mark on Android, so it is not replaced, and verify `office` then held `2` is `office२` on the emulator
- [x] 2.4 Offer `०–९` on held digit keys in English on iPhone and verify `office` then held `2` is `office२`
- [x] 2.5 Offer `0–9` on held digit keys of Traditional's iPhone number page, with the corner digit and VoiceOver action, and verify `3` is typed
- [x] 2.6 Keep a tapped digit in the Roman word on iPhone and verify `ghar2`, `covid19`, `mp3`, `ram123@gmail.com`, and `covid19` in All Nepali
- [x] 2.7 End the word before a held digit and verify `ghar` then held `2` is `घर२`

## 3. Nepali digits switch

- [x] 3.1 Remove the switch from the iPhone settings and verify the panel has none
- [x] 3.2 Remove the switch from the Android settings and build the app
- [x] 3.3 Let dictated numbers follow the mode and verify the voice flags in each mode

## 4. Checks

- [x] 4.1 Run the Android unit tests, the iPhone core, simulator-host and voice-host checks, and record the results
- [x] 4.2 Capture the keyboards and settings on a small and a large screen for the pull request

## 5. Manual

- [ ] 5.1 Type and hold digits in each mode on a real iPhone and a real Android phone
