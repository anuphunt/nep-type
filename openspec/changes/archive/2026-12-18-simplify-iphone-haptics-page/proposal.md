# Proposal

## Why

The optional last step of the iPhone setup guide, where people allow Full Access for haptic feedback, has a two-line title and a wall of text above an empty half page (issue 250). It names the Settings switches but does not show them, and iOS answers the switch with an alarming warning people do not expect.

## What Changes

- Shorten the title to "Haptic feedback" and give the steps in one sentence that also says the step is optional.
- Show a silent, looping recording of the real iOS Settings steps: Keyboards, Allow Full Access, then Allow in the iOS warning.
- Replace the Full Access paragraph and the "turn this on later" line with "Words you type never leave your device, even with Full Access on."
- Show a still picture instead of the loop with Reduce Motion on.

When the step is offered, its buttons and the haptics switches elsewhere stay as they are.

## Capabilities

### New Capabilities

- `iphone-haptics-setup`: the optional setup guide step that shows how to allow Full Access for haptic feedback on iPhone.

### Modified Capabilities

None.

## Impact

- `platforms/ios/NepTypeMobile/KeyboardSetup.swift` (the page) and `SetupDemo.swift` (a view that plays the recording).
- A new bundled file, `platforms/ios/NepTypeMobile/HapticsDemo.gif`, about 1 MB, added to the app target in the Xcode project. The keyboard extension does not get it.
- The iPhone app's simulator tests in `platforms/ios/NepTypeMobile/Tests/`.
- No new dependency, permission, network use or analytics. Android is separate later work.
