# Proposal

## Why

`word-updates-core` lets reviewed word fixes reach people between app releases, but nothing
fetches them yet. Android goes first, to prove the whole path from a published file to a
corrected word in someone's keyboard.

On Android a downloaded file is not enough. The app and the keyboard share one process that
can live for days, and words are fixed for the life of a process. Without a restart, a fix
could sit on the phone unused until the phone is rebooted.

## What Changes

- The app checks neptype.com for new words about once a day, in a background job of its own and
  when NepType is opened. It uses any connection, mobile data included.
- Downloaded words are kept in storage the keyboard can read before the first unlock, and are
  loaded at process start, before the engine is first used.
- When a new word update has been saved, NepType ends its own process once, while the phone is
  idle with the screen off and nothing in NepType is in front or unsaved. Android is expected to
  start the keyboard again by itself, with the new words. It never happens while someone is typing.
- Word reports from Android carry the word revision in use.
- Help, the privacy policy, the manifest comment and the Android README say that the app checks
  for word fixes. Proposed Google Play answers are recorded for the maintainer.
- The test that keeps network code out of the keyboard also covers the new classes.

There is no setting to turn this off and no notice when words change. The rules for the
file, its signature, timing and requests are in `word-updates-core` and are not repeated here.

## Capabilities

### New Capabilities

- `android-word-updates`: when the Android app checks for words, where the keyboard finds them,
  when saved words start to apply, what a restart must never disturb, and what people are told.

### Modified Capabilities

None. `phone-update-notice` is about new app versions and stays as it is.

## Impact

- **Depends on** `word-updates-core`, including its JNI functions. No release may contain
  this change before the maintainer's public keys are committed.
- **Android app**: new classes in `app/`, one small class in `core/` that says whether the
  keyboard is showing, `NepTypeApplication`, `Analytics`, `KeyboardDays`, `VoiceDictationNotes`,
  `MainActivity`, `HelpActivity`, `WordReport`, the manifest and `AnalyticsTest`. No new
  permission and no new library.
- **Keyboard**: three lines that note whether it is showing. No network or restart code.
- **Website**: the privacy policy and the report form text in English and Nepali.
- **Analytics**: no new event. A restart is not counted as a crash.
- **Releases**: each Android release that reads word updates is added to
  `engine/data/word-update-releases.json`.
