## 1. Rules

- [x] 1.1 Add `OneHanded.kt` with the side, `OneHandedLayout`, and `KeyboardSettings.oneHanded` / `setOneHanded`
- [x] 1.2 Unit test: keys' ends, row middles, keyboard top, and button size and centres against every row of the Gboard table, both sides; the drop added to the dropped rows as the design says, key ends from 350 dp wide; the lower edge of the bottom row stays below 795 dp; the full-width height is kept from 795 dp up, with and without the number row; the buttons' places with the number row
- [x] 1.3 Unit test: round button touch areas are at least 44 dp each way, hold the drawn button and cover neither a key nor the block, at 300, 320, 342, 360, 384, 411 and 448 dp in both layouts and sides
- [x] 1.4 Unit test: unknown and missing saved values are Off, Off removes the value; the mode applies upright under 600 dp only
- [x] 1.5 Unit test: a point in the strip, below the block, beside `p`, on the bar and on a button is told apart correctly at both sides

## 2. Keyboard

- [x] 2.1 Lay out, draw and touch the bar and keys inside the block, with scaled labels, icons and bar
- [x] 2.2 Unit test: the bar's controls stay inside the block's width without overlapping at 300, 320, 360 and 411 dp, with 44 dp slots, and the keypad and eleven-key frames stay inside it
- [x] 2.3 Draw the two round buttons with new icons, their touches and TalkBack nodes
- [x] 2.4 Place the emoji, voice and all-suggestions pages in the block and move an open one when the side changes; keep settings and Add word full width
- [x] 2.5 Add the Left, Off and Right row to the settings: dimmed on its side, absent from 600 dp
- [x] 2.6 Save and apply a choice from the settings or a round button without touching the text or a pending swipe

## 3. Checks

- [x] 3.1 Android unit tests, debug build and release bundle
- [x] 3.2 Emulator, small and large phone: screenshots of Gboard and NepType at both sides, compared with the table
- [x] 3.3 Emulator: all four modes, number and symbol pages, number row, number keypad, password field, emoji, all suggestions, settings, Add word, landscape, tablet width, 320 dp width, light and dark
- [x] 3.4 Emulator: taps, tap beside `p`, empty strip and space below, key preview, held-key menu, swipe typing, Delete slide, cursor from Space, a round button during a word, right after a swipe and during a gesture
- [x] 3.5 Emulator: the names, places and actions of the TalkBack nodes at both sides and under the settings page

## 4. Manual

- [ ] 4.1 Manual: on a real phone, type with each thumb, switching between Gboard and NepType
- [ ] 4.2 Manual: with TalkBack on, choose a side and use both round buttons
- [ ] 4.3 Manual: voice typing at a side, switching side while it listens
- [ ] 4.4 Manual: a folding phone, opened and closed with a side on
