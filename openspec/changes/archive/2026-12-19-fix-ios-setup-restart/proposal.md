# Proposal

## Why

iOS closes the NepType app when someone changes Allow Full Access for its keyboard. People who do that while following the setup guide come back to a fresh app that has forgotten it sent them to Settings. The guide then opens on page 3 of 6 and skips page 2, the one that teaches switching to NepType and lets them practise, and the "keyboard seen" step is never counted.

This was reproduced in the iPhone Simulator with build 0.1.6 (18): turning NepType on leaves the app running, allowing Full Access ends it, and the next launch opens "Three ways to type". In 0.1.5, where the same restart happens, 5 of 69 new installs that opened Settings were counted as having the keyboard on.

## What Changes

- After a restart during the guide's trip to Settings, the app opens the guide by itself where setup stands: practice when the keyboard is on but Nepali has not been typed yet.
- Someone who turned the keyboard on after leaving the guide also gets practice first, instead of page 3.
- The keyboard being found on after such a restart is counted once. Going back to page 1 and returning to the app no longer counts the same keyboard again.
- When the guide reopens on practice, Full Access that was just allowed is not asked for again at the end. This follows from practice coming first and needs no code of its own.
- Tests cover the restart, which has none today.

Out of scope: the app version and build number, the page designs, what a return with the keyboard still off shows, and the other platforms.

## Capabilities

### New Capabilities

- `ios-keyboard-setup`: how the iPhone app's keyboard setup guide continues after a trip to Settings, including when iOS restarts the app.

### Modified Capabilities

- `iphone-haptics-setup`: when the guide offers its last, optional page.

`setup-guide` is unchanged: it covers page layout on iPhone and Android, not what opens or is counted.

## Impact

- `platforms/ios/NepTypeMobile/KeyboardSetup.swift`: remembers the trip to Settings and stops the second count on page 1.
- `platforms/ios/NepTypeMobile/AppDelegate.swift`: what opens by itself at launch.
- `platforms/ios/NepTypeMobile/Analytics.swift`: the shared instance can be replaced in the test host only.
- `platforms/ios/NepTypeMobile/Tests/ContainerHost.swift`: tests.
- Analytics: no new event or property. `neptype_ios_setup_keyboard_seen` will rise because restarts are now counted.
