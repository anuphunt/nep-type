# Spec Delta

## Purpose

Brings word updates to NepType for Android: the app fetches them quietly, the keyboard can use
them from the moment the phone starts, and new words take effect within days without ever
interrupting typing.

## ADDED Requirements

### Requirement: Checks happen without opening the app

The Android app SHALL look for word updates in the background, including for people who only
use the keyboard and never open NepType. It SHALL also look when the app is opened, if a check
is due. It SHALL use any connection the phone allows, including mobile data. A check SHALL NOT
delay the app's screens or the keyboard, and SHALL show nothing.

#### Scenario: Only the keyboard is used

- **WHEN** a check is due, the phone has a connection and NepType has not been opened for weeks
- **THEN** the app checks in the background

#### Scenario: Background work was held back

- **WHEN** a check is due because Android has not run it, and the person opens NepType
- **THEN** the app checks then

#### Scenario: Opened again the same day

- **WHEN** the last successful check was 3 hours ago and the person opens NepType
- **THEN** no request is made

#### Scenario: Usage analytics is off

- **WHEN** the person has turned off "Share anonymous usage analytics"
- **THEN** word checks go on as before, and no usage event is sent because of them

### Requirement: Saved words work before the first unlock

Saved words SHALL be kept where the keyboard can read them before the phone is first unlocked,
and SHALL be chosen before the engine answers anything in that process.

#### Scenario: Password screen after a restart

- **WHEN** a newer word update is saved, the phone restarts and the keyboard opens before the first unlock
- **THEN** the process uses the saved revision, and still uses it after the unlock

#### Scenario: Nothing saved

- **WHEN** no word update has been saved
- **THEN** the keyboard starts with the built-in words, with no error

### Requirement: New words apply at the next idle time

After a word update is saved, NepType SHALL start using it by ending its own process when
Android reports the phone idle and all of these are true: the screen is off, the keyboard is not
showing, no NepType screen is in front, the typing pad has no text that could not be saved, and no
other NepType background work is running. A NepType screen that was open when the screen turned off
SHALL count as in front. If any condition is false, NepType SHALL leave the process alone and try
again at a later idle time by itself, without needing a connection.

Text in the pad that still has undo steps SHALL NOT hold back the restart.

#### Scenario: Overnight

- **WHEN** a word update was saved during the day, and overnight Android reports the phone idle while all the conditions hold
- **THEN** the keyboard has the new words when the person next types

#### Scenario: Phone in use

- **WHEN** a word update has been saved and the phone stays in use
- **THEN** the keyboard keeps working with the words it has and the process is not ended

#### Scenario: Locked with NepType open

- **WHEN** the person turns the screen off with the typing pad, Help, My words or the setup guide open, and Android reports the phone idle
- **THEN** the process is not ended

#### Scenario: Setup guide in the background

- **WHEN** the person pressed Home in the setup guide, and later all the conditions hold
- **THEN** the process may be ended, and the guide opens at its starting page when the person returns to it

#### Scenario: Blocked once, then offline

- **WHEN** a condition was false at one idle time, and all hold at a later one while the phone has no connection
- **THEN** the process is ended at the later one

#### Scenario: Process ended for another reason

- **WHEN** the phone is restarted, the app is updated or Android ends the process before an idle time comes
- **THEN** the saved words are used from the next start, and no further restart follows

### Requirement: One restart for each word update

NepType SHALL end its process at most once for each word update it saves, and never when there
are no newer words to use.

#### Scenario: Nothing new

- **WHEN** the daily check finds no newer revision
- **THEN** no restart is planned

#### Scenario: After the restart

- **WHEN** the process has restarted with revision 43 and the phone becomes idle again
- **THEN** the process is not ended

### Requirement: What a restart keeps

After a restart, NepType SHALL still be the chosen keyboard. The typing pad's Roman
text, cursor position, mode and chosen spellings, the words in My words, the stored learned words, and
all settings SHALL be as they were. Text typed in the My words form but not saved yet SHALL still be in
the form when the person returns to it. Chosen spellings SHALL be kept even when the new words no longer offer them.
Text in other apps SHALL be untouched. No message SHALL appear, and the restart SHALL NOT be
counted as a crash. Undo steps in the pad MAY be lost. Words in the pad that the person did not choose
MAY be converted with the new words.

The one exception is words joined with `-` or `/`, such as `chhaina/bhanchu`: when the new words leave
the whole pair as typed, a chosen spelling in it MAY be lost. The Roman text SHALL NOT change.

#### Scenario: Draft in the pad

- **WHEN** the typing pad holds text with a chosen spelling and the cursor in the middle, NepType is in the background and a restart happens
- **THEN** the same Roman text, cursor position, mode and chosen spellings are there when NepType is opened

#### Scenario: Chosen spelling the new words no longer offer

- **WHEN** the pad holds `haina` with the chosen spelling होइन, and a restart brings words that no longer offer होइन for `haina`
- **THEN** the pad still shows होइन when NepType is opened

#### Scenario: Word added to My words

- **WHEN** My words has an entry, and a restart brings words that put another word first for its spelling
- **THEN** the entry is still in My words and its word still comes first

#### Scenario: Unsaved My words form

- **WHEN** the person typed in both fields of the My words form, pressed Home without saving, and a restart happens
- **THEN** the form has the same text in both fields when the person returns to it from recent apps, and nothing was saved to My words

#### Scenario: Draft that could not be saved

- **WHEN** the pad told the person that the draft could not be saved, and NepType is in the background
- **THEN** the process is not ended while that text exists only in memory

#### Scenario: Half-typed word in another app

- **WHEN** the person typed part of a word in another app and let the screen turn off
- **THEN** after a restart that text is still in the other app as it was shown

#### Scenario: Typing right after a restart

- **WHEN** the person wakes the phone and taps a text field just after the process ended
- **THEN** the NepType keyboard opens by itself, and no other keyboard takes its place

### Requirement: Word reports say which words were used

A word report opened from the Android app or keyboard SHALL carry the revision in use in that
process, and SHALL work as before in every other way.

#### Scenario: Saved but not yet in use

- **WHEN** revision 42 is in use, revision 43 is saved and the person reports a word
- **THEN** the report says revision 42

### Requirement: People are told about the daily check

Help SHALL say that NepType checks neptype.com about once a day for word fixes and that typed text is
not sent. The privacy policy SHALL say, in English and Nepali, that the Android app makes this
check, what the server receives, including the IP address, that it does not depend on the
analytics setting, and that the keyboard itself never makes the request. No text SHALL say that
the Android app uses the internet only for usage counts.

#### Scenario: Reading Help

- **WHEN** someone opens Help
- **THEN** the daily check is described there, apart from the analytics switch and with no switch of its own

#### Scenario: Reading the policy

- **WHEN** someone reads the privacy policy in either language
- **THEN** it describes the daily check and says the server receives the IP address
