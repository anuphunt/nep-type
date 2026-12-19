# Design

## Context

See proposal.md for the problem. What shapes the fix:

- `KeyboardSetupViewController.awaitingReturn` lives in memory. `checkReturn()` is what counts the result, and it only runs when that flag is set, so a restart loses both.
- At launch, `WelcomeViewController.becameActive()` calls `returnedFromSettings()`, which marks the keyboard on without counting it. `offerOpenPrompt()` then finds `claimTips()` true and opens `.modes`, a start page written for someone who turned the keyboard on alone.
- iOS gives no reason for the restart. All the app can know is that it sent the person to Settings and never saw them come back.
- `KeyboardSetupViewController` already picks the right page when `start` is nil: practice for `on`, the usage pages for `done`.

## Goals / Non-Goals

**Goals:** one small, device-local memory of the trip, read once at launch.

**Non-Goals:** telling a Full Access restart from a swipe in the app switcher, a low-memory close or a crash; counting trips that end with the keyboard off after a restart; repairing past analytics.

## Decisions

**1. Keep the trip in the setup's own defaults.** `KeyboardSetup` gets a Boolean, `neptype.keyboardSetup.settingsTrip`. The guide's Open Settings button sets it. `checkReturn()` clears it before its page check, so a normal return always ends the trip. `AppDelegate.openSettings()` does not set it: that also serves the haptics page and the settings sheet, which are not setup trips.
The in-memory flag stays, since it tells the open guide which return to check. Replacing it with the stored one was rejected: the guide that launch opens could then act on a trip launch had already handled.

**2. Read it once, in `offerOpenPrompt()`.** A new claim clears the flag and answers whether the keyboard is detected. If so, the app records `setupKeyboardSeen`. This is after the existing check that nothing is on screen, so a guide that survived the trip handles its own return and the two can't both count. If another sheet is in front at launch, the trip waits for the next open. `viewDidAppear` was rejected because the list of keyboards can lag the app switch; `offerOpenPrompt()` already waits 0.8 s.
The guide also has a quiet check, `checkQuietly()`, that counts whenever the app returns to page 1 with the keyboard on. It would count again after Back from practice. The guide therefore notes whether the keyboard was already known on when page 1 was shown, and the quiet check then moves to practice without counting. Reading `state` at check time was rejected: the app's own `becameActive()` may have just marked a new keyboard on.

**3. Open where setup stands.** Both guide openings in `offerOpenPrompt()` pass `start: nil`. The first-launch opening in `viewDidAppear` stays on page 1 for everyone. The guide opens if `claimTips()` is true, or if a trip was claimed and setup is unfinished or the usage pages were never reached. `claimTips()` runs first, so a restart also uses up that one-time offer and the same person is not sent back again at the next launch.

**4. No haptics code.** The consult behind this change suggested treating a restart as proof that Full Access was allowed. It isn't: a swipe looks the same, and the person would lose the one-time offer. With practice first, the last page is reached only after Nepali was typed, and the NepType keyboard notes Full Access when it appears. `finishOrOfferKeyTaps()` already skips the page then. It also skips it in the `.waiting` state, when Full Access was seen on or asked for before and Settings was opened since. So someone who had it on and turns it off during a trip is not offered the page; that stays as it is, and the switch in the app's settings remains.

**5. Count events in the test host.** Under `NEPTYPE_CONTAINER_TEST` only, `AppAnalytics.shared` becomes a `var`, so a test can put in an instance that collects events. Shipping builds keep `let`.

## Risks / Trade-offs

- Someone who already uses the keyboard but never did practice now sees practice instead of page 3, and leaving it makes them eligible for the existing resume offer, limited to three → accepted; it is the step they missed, and it happens once.
- If Nepali was already typed but the last page never reached, a restart reopens the usage pages. Full Access allowed on that trip is then still asked for at the end, unless the keyboard has appeared since, because only the keyboard can see it → accepted; it is rare, happens once and can be skipped.
- "Seen" can be counted at a launch days after the trip, if the app was closed in Settings → accepted; the trip did end with the keyboard on.
- `neptype_ios_setup_keyboard_seen` jumps with this version → compare it by app version; the pull request says so.
- An older app version ignores the new key, so rolling back needs no migration.
