## 1. Android

- [x] 1.1 Add `HeldKeys.digit` (the other-script digit for a digit key, none when not offered) with unit tests for both scripts and for English or literal typing
- [x] 1.2 Give `HeldKeys.letter` the other-script digit next to today's digit in the Nepali modes, opening right for q to t and left for y to p, with unit tests that the choice under the finger is today's digit on every key (first for `q`, last for `o` and `p`), and for English mode and the number row
- [x] 1.3 Return the digit menu from `heldMenu` for the symbols page and the number row, and write an other-script choice as text in `onHeldChoice`; unit-test the rule that decides between the key path and the text path
- [x] 1.4 Add the second line to the Nepali digits switch outside All Nepali, with a unit test of the line for each mode

- [x] 1.5 Show the other-script digit in the corner of the digit keys through `Key.hint`, from the unit-tested `HeldKeys.digit`

## 2. iPhone

- [x] 2.1 Set the other-script digit as the held choice on the symbols page digit keys and type it as text; check `३` in Nepali + EN, `3` in All Nepali, `20८`, `घर२` and `२0` in the simulator host
- [x] 2.2 Offer nothing in English mode and literal fields; check both in the simulator host
- [x] 2.3 Add the accessibility action to the digit keys; check it in the simulator host
- [x] 2.4 Show the switch off, dimmed and disabled outside All Nepali with its line, keeping the saved choice. In the simulator host: change `settings_digits_default_on`, `settings_digits_same_in_nepali_en`, `settings_digits_usable_in_nepali_en` and `settings_digits_usable_in_english` to expect it off and disabled with the line for that mode; move every flip into All Nepali; check that opening the settings in Nepali + EN and English with the choice saved on leaves it saved, and that All Nepali then shows it on and enabled with no line

- [x] 2.5 Show the other-script digit in the corner of the digit keys; check it in Nepali + EN, All Nepali, English and a literal field in the simulator host

## 3. Checks

- [x] 3.1 Run the Android unit tests and build, the iPhone core tests, simulator host and build, and `bash scripts/verify-accuracy.sh`

## 4. Manual

- [ ] 4.1 On an iPhone simulator, small and large, hold a digit in Nepali + EN and All Nepali and open the settings in each mode; take the screenshots for the pull request
- [ ] 4.2 On an Android emulator, do the same, with the number row on and off, including hold and lift on `p` and typing `20८`, `घर२` and `२0`, and `teh` then a held digit with Auto-correct English on (the word stays as typed)
- [ ] 4.3 Run the digit key's action with VoiceOver on a real iPhone
