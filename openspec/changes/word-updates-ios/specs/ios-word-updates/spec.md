# Spec Delta

## Purpose

Brings word updates to NepType for iPhone and iPad: the app fetches them quietly, the keyboard reads
them without Full Access and without a network request, and nothing the person wrote is disturbed.

## ADDED Requirements

### Requirement: The app checks when opened and in the background

The iPhone and iPad app SHALL look for word updates when it comes to the front, if a check is due. It
SHALL also ask iOS to start it in the background at the time the next check is due. It SHALL use any
connection iOS gives it, including mobile data. A check SHALL NOT delay the app's screens and SHALL
show nothing. It SHALL NOT depend on the usage analytics setting.

#### Scenario: Opened when a check is due

- **WHEN** the last successful check was more than 24 hours ago and the person opens NepType with a connection
- **THEN** the app checks, and its screen appears without waiting for it

#### Scenario: Opened again the same day

- **WHEN** the last successful check was 3 hours ago and the person opens NepType
- **THEN** no request is made

#### Scenario: Background refresh runs

- **WHEN** iOS starts NepType in the background and a check is due
- **THEN** the app checks, saves any newer word update and asks iOS for the next background start

#### Scenario: Background refresh does not run

- **WHEN** iOS does not start NepType in the background, for example because Background App Refresh is off
- **THEN** the keyboard keeps the words it has with no message, and the app checks when it is next opened

#### Scenario: iOS stops a background check

- **WHEN** iOS ends the background time before the check has finished
- **THEN** the request is stopped, the check counts as failed and any earlier word update is unchanged

#### Scenario: Left during a check

- **WHEN** the person leaves NepType while a check is running
- **THEN** the check may finish in the time iOS allows, and otherwise a later one makes up for it

#### Scenario: Usage analytics is off

- **WHEN** the person has turned off "Share anonymous usage analytics"
- **THEN** word checks go on as before

### Requirement: The keyboard reads saved words without Full Access

Saved words SHALL be kept where the keyboard can read them with Full Access off, before the app is next
opened and whether or not the device has been unlocked since it started. The keyboard SHALL only read
them. It SHALL NOT make a network request for words, also with Full Access on.

#### Scenario: Full Access is off

- **WHEN** a newer word update is saved, Full Access is off and the keyboard's process starts
- **THEN** the keyboard uses the saved revision

#### Scenario: Saved in the background

- **WHEN** a background check saved a word update and the app has not been opened since
- **THEN** a keyboard process that starts afterwards uses it

#### Scenario: Full Access is on

- **WHEN** Full Access is on and no word update is saved
- **THEN** the keyboard makes no request and types with the built-in words

#### Scenario: Shared storage cannot be read

- **WHEN** the keyboard cannot read the shared storage or the saved file
- **THEN** it starts with the built-in words, with no error

### Requirement: Words are chosen before the engine is used

The app and the keyboard SHALL each load the saved words before their engine answers anything in that
process, including what the keyboard asks while its first screen is being created.

#### Scenario: First keyboard in a new process

- **WHEN** a newer word update is saved and a new keyboard process creates its first screen
- **THEN** the revision in use is the saved one

#### Scenario: Typing pad

- **WHEN** a newer word update is saved and a new app process opens the typing pad
- **THEN** the pad converts with the saved revision

### Requirement: New words apply at the next start

A saved word update SHALL be used by the keyboard from the next time iOS starts its process, and by the
app from the next time the app's process starts. NepType SHALL NOT end either process to apply new
words, and SHALL show no message about it.

#### Scenario: Keyboard hidden and shown again

- **WHEN** a word update is saved, and the keyboard is closed and opened again in the same process
- **THEN** it keeps the words it had, and typing goes on without interruption

#### Scenario: Keyboard process started again

- **WHEN** iOS has ended the keyboard's process and the person opens the keyboard
- **THEN** it uses the saved words

#### Scenario: Two processes with different words

- **WHEN** the app already uses revision 43 and a keyboard process started earlier still uses 42
- **THEN** each keeps its own revision until it ends, and both work normally

### Requirement: A background start leaves the person's things alone

When iOS starts the app in the background, the app SHALL NOT open the typing pad, read or write its
draft, count an app opening or send any usage event. When the person then opens NepType, it SHALL look
and work as after an ordinary start.

#### Scenario: Locked phone with a draft

- **WHEN** a draft is saved, iOS starts NepType in the background while the phone is locked, and the person later unlocks the phone and opens NepType
- **THEN** the pad shows the draft with its Roman text, mode and chosen spellings, and the draft is still saved

#### Scenario: Usage counts

- **WHEN** iOS starts NepType in the background ten times and the person does not open it
- **THEN** no usage event is sent and nothing waiting to be counted is lost

#### Scenario: Opened from the keyboard after a background start

- **WHEN** NepType was started in the background and the person then opens it through "Add word" or voice typing in the keyboard
- **THEN** the page they asked for opens, as after an ordinary start

### Requirement: What new words leave unchanged

New words SHALL NOT change the typing pad's Roman text, mode or chosen spellings, the words in My words,
the stored learned words, any setting, or text in other apps. Chosen spellings SHALL be kept even when
the new words no longer offer them. Words in the pad that the person did not choose MAY be converted
with the new words when the app next starts.

The one exception is words joined with `-` or `/`, such as `chhaina/bhanchu`: when the new words leave
the whole pair as typed, a chosen spelling in it MAY be lost. The Roman text SHALL NOT change.

#### Scenario: Chosen spelling the new words no longer offer

- **WHEN** the saved draft holds `haina` with the chosen spelling होइन, and the app starts with words that no longer offer होइन for `haina`
- **THEN** the pad shows होइन

#### Scenario: Word added to My words

- **WHEN** My words has an entry, and the keyboard starts with words that put another word first for its spelling
- **THEN** the entry is still in My words and its word comes first

#### Scenario: My words form with unsaved text

- **WHEN** a word update is saved while the person has unsaved text in the My words form
- **THEN** the form and its text stay as they are

#### Scenario: Learned word

- **WHEN** a learned word leads for a spelling and the keyboard starts with words that still offer it
- **THEN** it still comes first, and the stored learned words are unchanged

### Requirement: Word reports say which words were used

A word report SHALL carry the revision that was in use where the wrong word appeared: the app's for a
report made in the typing pad or in Help, and the keyboard's for a report saved in the keyboard. The
form SHALL show the number before anything is sent. A report saved without a revision SHALL be sent
without one.

#### Scenario: Reported in the typing pad

- **WHEN** the app uses revision 42, revision 43 is already saved and the person reports a word in the pad
- **THEN** the form shows word list 42 and the report says revision 42

#### Scenario: Reported in the keyboard

- **WHEN** a report is saved in a keyboard that uses revision 42 and opened in an app that uses 43
- **THEN** the report says revision 42

#### Scenario: Saved by an earlier version

- **WHEN** a report saved by a keyboard without word updates is opened after the app was updated
- **THEN** it can be sent as before, and has no revision

### Requirement: People are told about the check

Help SHALL say that NepType looks for word fixes on neptype.com and that this sends nothing the person
types. The privacy policy SHALL say, in English and Nepali, that the iPhone and iPad app makes this
check, what the server receives, including the IP address, that it does not depend on the analytics
setting, that iOS decides when it runs in the background, and that the keyboard never makes the request.

#### Scenario: Reading Help

- **WHEN** someone opens Help
- **THEN** the check is described there, apart from the analytics switch and with no switch of its own

#### Scenario: Reading the policy

- **WHEN** someone reads the privacy policy in either language
- **THEN** it describes the check for iPhone and iPad and says the server receives the IP address
