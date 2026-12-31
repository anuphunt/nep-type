## 1. Rules

- [x] 1.1 Add `OneHanded.swift` with the side, the saved value and the space beside the keys for a screen; add it to the Xcode project and `Tests/run-core.sh`
- [x] 1.2 Core test: space beside the keys at 320, 374, 375, 393 and 440 points; unknown and missing saved values are Off; Off removes the value

## 2. Keyboard

- [x] 2.1 Move and narrow the key grid by the chosen side when the layout is upright, and read the choice again when the keyboard appears
- [x] 2.2 Add the arrow, hidden with the keys, that finishes a held key and turns the mode off
- [x] 2.3 Accept taps up to 8 points past the keys on the side of the empty space
- [x] 2.4 Move the cursor by lines with the whole keyboard's width
- [x] 2.5 Add the Left, Off and Right row to the settings, dimmed in the wide layout and absent on iPad and when the screen's shorter side is under 375 points
- [x] 2.6 Measure Apple's one-handed keyboard on each iPhone width and give the keys the same width and margins

## 3. Simulator host tests

- [x] 3.1 Off by default; choosing each side saves it, closes the settings and places the keys and bar; the current choice does nothing; Off in the settings restores full width
- [x] 3.2 Keys inside the 320 points in all four modes, on number and symbol pages, and in a protected field
- [x] 3.3 Tap, key preview, held-key menu and swipe at a side; a tap 6 points past `p` and past `q`
- [x] 3.4 Arrow: direction, size, name, turns the mode off, keeps the word being typed, ignored during a swipe and a cursor move; tapped before a delayed swipe result (`testSwipeDelay`), the word is still inserted and its alternatives show; the empty space does nothing
- [x] 3.5 Emoji, settings and voice pages full width with no arrow, and the keys back at the side after; the voice page's Cancel and Done frames at each side, over the shown bottom-row keys; the full suggestion list as wide as the keys
- [x] 3.6 Full width at 320 points and in the wide layout (800 points, for a phone on its side or an opened folding iPhone), with the choice kept and the keys back at the side after; setting dimmed at 800 and absent for iPad and narrow screens; a 320-point screen (set by the test) with a 568-point view has no setting and full-width keys; the page updates when the width changes while it is open
- [x] 3.7 A second keyboard uses the saved side; the keyboard appearing again reads a value changed elsewhere
- [x] 3.8 Moving the cursor by a line gives the same place in full width and at a side
- [x] 3.9 The ends of the top key row match Apple's at 375, 402 and 440 points at each side, and full width keeps its margins

## 4. Checks

- [x] 4.1 Core tests, simulator host, container host and voice host tests, and the Release build
- [x] 4.2 Use the real keyboard in the simulator on a small and a large iPhone: both sides, the arrow, all modes, pages and landscape, with screenshots of sample text

## 5. Manual

- [ ] 5.1 Manual: on a real iPhone, type with each thumb, switching between Apple's one-handed keyboard and NepType
- [ ] 5.2 Manual: with VoiceOver on, choose a side and use the arrow
