# Proposal

## Why

The setup guide pins every page to the top. On taller phones that leaves one large empty gap between the content and the buttons (issue #251), on both iPhone and Android.

## What Changes

- Centre the page title and the line under it horizontally on every setup page.
- Keep the title at the top and the buttons at the bottom. Place the steps or picture between them, with one third of the free space above and two thirds below, up to 110 points above.
- Keep the practice page and the iPhone haptic feedback page at the top, as today.
- Keep pages that do not fit at the top and scrollable, as today.

No text, colour, button, page order or analytics event changes.

## Capabilities

### New Capabilities
- `setup-guide`: how the phone apps' first-run guide lays out its pages on different screen and text sizes.

### Modified Capabilities

None.

## Impact

- iPhone: `platforms/ios/NepTypeMobile/KeyboardSetup.swift` and its container tests.
- Android: `SetupActivity.kt`, a small layout view beside the other shared views, and a JVM test.
- No engine, data, privacy or dependency change.
