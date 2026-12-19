# Tasks

## 1. iPhone

- [x] 1.1 Centre the title, the line under it and the "Keyboard is on" status in `KeyboardSetup.swift`; verify with a container check on their alignment
- [x] 1.2 Share the free space on the turn-on, modes, choices, report and privacy pages; verify with container checks at view heights that give the one-third, 110 and 24 results, again after a resize and after opening "I can't find it", and that the title's top is the same on each page
- [x] 1.3 Keep the practice and haptic feedback pages at the top; verify with container checks that the gaps are still 12 and 16
- [x] 1.4 Keep a page that does not fit at the top with a 16 point gap and scrollable; verify with a container check at a small size with large text
- [x] 1.5 Run `platforms/ios/NepTypeMobile/Tests/run.sh` and confirm every check passes

## 2. Android

- [x] 2.1 Add the gap rule as a pure function; verify with a JVM test covering the third, the minimum, the maximum, 16 to 24 free, and a page that does not fit
- [x] 2.2 Use it in `SetupActivity.kt` on the same pages, leave practice at the top, and centre the headings; verify on an emulator at a tall size, at a small size with large text, after opening "I can't find it", and after the height changes and changes back
- [x] 2.3 Run `gradle testDebugUnitTest assembleDebug` and confirm it passes

## 3. Both platforms

- [x] 3.1 Take screenshots of the pages on a small and a large screen for each platform and confirm they match the spec

## 4. Manual checks

- [ ] 4.1 Manual: go through the guide on a real iPhone and a real Android phone
