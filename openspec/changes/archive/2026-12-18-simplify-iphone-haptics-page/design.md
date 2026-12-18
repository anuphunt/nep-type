# Design

## Context

See proposal.md for why. The page is the `keyTaps` stage of `KeyboardSetupViewController`. Its content sits in a vertical stack in a scroll view, with the buttons in a footer below. The other guide pages use `SetupDemoView`, which draws a NepType keyboard and cannot draw iOS Settings. The app supports iOS 17 and later.

## Goals / Non-Goals

**Goals:**

- Show the real Settings screens, including the iOS warning.

**Non-Goals:**

- Centering the guide's pages vertically, which has its own issue.
- The matching text in the app's settings sheet and in the keyboard's panel.
- An Android version. Android needs no permission for haptics; that work follows this change.

## Decisions

**A captured recording, not a drawn one.** The maintainer asked for a capture from the simulator. The guide's first page draws its Settings rows so they do not go stale, but here the warning's real wording matters, and people should recognise it. The capture is from the iOS 27 simulator in dark mode, with a ring and a dot added to mark each tap. It contains no personal data.

**Keep the tall frame.** The recording keeps the whole height from the Settings title to the bottom of the iOS warning, so the first screens have empty space below them. A tighter crop that slid down to the warning was tried, and the maintainer chose the tall one.

**A GIF played with ImageIO.** `CGAnimateImageAtURLWithBlock` is part of iOS, decodes one frame at a time and loops by itself. A video would be smaller, but `AVPlayer` can affect the person's audio and needs a player and looper. The file is 640 by 880 pixels with 64 colours.

**A new image view in `SetupDemo.swift`.** It starts playing when it enters a window and stops through the block's `stop` flag when it leaves, when it is released or when Reduce Motion changes. It takes the Reduce Motion check as a parameter that defaults to the system setting, so a test can set it. The still is a fixed frame number, so replacing the GIF means checking that number.

**The recording takes the room that is left.** Its height is at most the safe area less a fixed allowance for the words and buttons at the default text size, and at least 200 points. Its width follows from its shape. Below that minimum the page scrolls, as the others do.

**One privacy sentence.** The maintainer chose to replace the whole paragraph with a sentence based on the guide's privacy page. The old text also said that, with Full Access, the keyboard keeps reported words and days of use for the app. The app no longer explains the days of use anywhere: Help keeps the switch for anonymous usage analytics, but its text does not mention them. The website's privacy policy still does. A report is only sent when the person sends it.

## Risks / Trade-offs

- [Apple changes these Settings screens] → The sentence above the recording still gives the steps. Record again and replace the GIF.
- [The app grows by about 1 MB] → Accepted. Only the app gets the file, not the keyboard extension, which has a tight memory limit.
- [The file is missing from a build] → The page still works without the picture. A test checks that a picture is shown.
