# Tasks

## 1. Recording

- [x] 1.1 Capture the Settings steps in the iOS 27 simulator, mark the taps, and add `HapticsDemo.gif` to the app target only; verify a full app build contains it and the keyboard extension does not
- [x] 1.2 Add the view that plays the GIF and shows the still with Reduce Motion on; app simulator tests check that the picture changes while playing, that it stays on the still with Reduce Motion on, and that it follows a change of the setting

## 2. Page

- [x] 2.1 Replace the page's title and text; an app simulator test checks that its labels are exactly the title, steps and privacy sentence
- [x] 2.2 Show the recording with a spoken description; an app simulator test checks that the picture exists and its description names Keyboards, Allow Full Access and Allow
- [x] 2.3 Size the recording to the room left; app simulator tests check that nothing scrolls at 375 by 667 and 402 by 874 points, and that at 320 by 568, in landscape at 667 by 375 and at a large accessibility text size both buttons are inside the view and the content scrolls to its end
- [x] 2.4 Keep the buttons' behavior; the existing Open Settings tests pass, and app simulator tests check that Not now closes the guide without opening Settings, and that after Open Settings the second button reads Done and closes the guide

## 3. Whole-change checks

- [x] 3.1 Run the app simulator tests on an iPhone 18 Pro and an iPhone SE, and compare any failure with the base branch
- [x] 3.2 Build the full app, open the page through the guide in the simulator and confirm that the recording loops (done on a build with the shorter crop of the recording; the final code plays it the same way and is covered by the tests in 1.2)

## 4. Manual checks (a person)

- [ ] 4.1 Manual: on an iPhone, follow the recording from the page and confirm that the keyboard then gives haptic feedback
- [ ] 4.2 Manual: read the page with VoiceOver
- [ ] 4.3 Manual: play music, open the page and confirm that the music continues
