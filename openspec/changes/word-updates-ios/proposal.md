# Proposal

## Why

`word-updates-core` lets reviewed word fixes reach people between app releases, and
`word-updates-android` proves the path. iPhone and iPad follow. There the keyboard is a separate
program that may read what the app saves but must not use the network, and iOS decides when an app
that is not open may run. So the app has to fetch, and the design has to be honest about how soon
a fix arrives.

## What Changes

- The app checks neptype.com for new words about once a day: when NepType is opened, and in a
  background refresh when iOS allows one.
- Downloaded words are kept in the storage the app shares with its keyboard. The keyboard reads them
  with or without Full Access.
- The app and the keyboard each load the saved words when their engine starts, before anything asks it
  a question. New words are used from the next time each of them starts. NepType never ends its own
  app or keyboard to make that happen sooner.
- When iOS starts the app in the background, the app builds no screen and starts no analytics. This
  protects the saved draft, which cannot be read while the phone is locked.
- Word reports from the app and the keyboard carry the word revision that was in use.
- Help, the report form and the privacy policy describe the check. Proposed App Store privacy answers
  are recorded for the maintainer.
- The checks that keep network code out of the keyboard also cover the new code.

There is no setting in NepType to turn this off and no notice when words change. The rules for the
file, its signature, timing and requests are in `word-updates-core` and are not repeated here.

## Capabilities

### New Capabilities

- `ios-word-updates`: when the iPhone and iPad app checks for words, where the keyboard finds them,
  when saved words start to apply, what a background start must never disturb, and what people are told.

### Modified Capabilities

None. `phone-update-notice` is about new app versions and stays as it is.

## Impact

- **Depends on** `word-updates-core`, including its Swift wrappers and the draft change in
  `restoreChoices`. No release may contain this change before the maintainer's public keys are committed.
- **Shared Swift** (`Sources/NepaliCore`): on iOS, the engine's words folder is found from the App Group
  named in `Info.plist`.
- **iPhone app**: new `WordUpdates.swift`; `AppDelegate.swift` (start of the app and its screen, Help),
  `WordReport.swift`, `Info.plist` (background mode `fetch` and one task name) and the project file. No
  new library, permission prompt or entitlement.
- **Keyboard**: the revision in saved reports. No network or scheduling code.
- **Scripts and tests**: `scripts/check-ios-voice.py`, which today allows only the `audio` background
  mode, `scripts/build-apple-engine.sh`, and the simulator test hosts.
- **Website**: the privacy policy and the report form text in English and Nepali.
- **Analytics**: no new event, and a background start sends none.
- **Releases**: each iPhone release that reads word updates is added to
  `engine/data/word-update-releases.json`.
