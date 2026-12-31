# Spec Delta

## Purpose

Brings word updates to NepType for Windows: the typing pad fetches them quietly, the keyboard can
read them in every kind of app but never fetches them, and new words take effect without
interrupting typing or losing anything a person can see.

In this spec, "the pad" is `NepType.exe`, with a window or waiting in the notification area, and "the
keyboard" is the NepType keyboard running inside another app.

## ADDED Requirements

### Requirement: The pad checks for words

In release builds the pad SHALL look for word updates whenever it is running and a check is due,
with or without a window. The keyboard, the setup helper and the voice helper SHALL NOT. A check
SHALL NOT delay the pad's window, typing or quitting, and SHALL show nothing. Builds without in-app
updates SHALL make no request.

#### Scenario: Only the keyboard is used

- **WHEN** Windows started the pad in the notification area, its window was never opened, the PC is online and a check is due
- **THEN** the pad checks, without opening a window or loading its typing engine for typing

#### Scenario: Pad opened by hand

- **WHEN** "Start with Windows" is off, a check is due and the person opens the pad
- **THEN** the pad checks then

#### Scenario: PC left on for days

- **WHEN** the pad has been running since a successful check 25 hours ago
- **THEN** another check has been made

#### Scenario: Quitting during a check

- **WHEN** the installer or the person closes the pad while a check waits for the server
- **THEN** the pad quits without waiting for the check, and the saved words are the earlier file or the new one, whole

#### Scenario: Keyboard without the pad

- **WHEN** the pad is not running and the person types with the keyboard in another app
- **THEN** no request is made and typing works with the words already on the PC

### Requirement: Word checks are separate from app updates

Word checks SHALL have their own saved times and SHALL NOT read or change the app updater's
settings, times or key. They SHALL go on when "Check for updates automatically" is off and when the
app updater cannot run. The pad SHALL NOT offer a setting to turn them off.

#### Scenario: Automatic app updates are off

- **WHEN** the person has turned off "Check for updates automatically" and a word check is due
- **THEN** the word check is made and no app update check is made because of it

#### Scenario: Word check leaves the updater alone

- **WHEN** a word check succeeds or fails
- **THEN** the app updater's saved settings and last check time are as before

### Requirement: Every app of the account finds the same words

Saved words SHALL be kept once for each Windows account, in a place that does not depend on the app
the person types in. The keyboard SHALL read them in 32-bit and 64-bit apps, in apps run as
administrator with the same account, and in sandboxed apps. The keyboard SHALL only read the file.
Where the file cannot be found or read, the keyboard SHALL use the built-in words and start normally.

#### Scenario: 32-bit and 64-bit apps

- **WHEN** revision 43 is saved, and a 32-bit app and a 64-bit app are then opened
- **THEN** the keyboard uses revision 43 in both

#### Scenario: Sandboxed app

- **WHEN** revision 43 is saved and a process in an AppContainer loads the engine with the words folder
- **THEN** it uses revision 43 and cannot write to the folder

#### Scenario: App run with another account

- **WHEN** an app is started with a different administrator account that has no saved words
- **THEN** the keyboard in it uses the built-in words, with no error

#### Scenario: Name with Devanagari letters

- **WHEN** the Windows account's folder has Devanagari letters in its name
- **THEN** the pad saves the words there and the keyboard reads them

### Requirement: Other programs cannot put in their own words

Only the person's own account, administrators and Windows itself SHALL be able to change the saved
words. Permission for sandboxed apps SHALL be read-only and SHALL cover only the words folder, not
drafts, learned words or other NepType files. When the file was changed, removed or replaced by any program,
the keyboard SHALL use only words that NepType signed, or the built-in ones.

#### Scenario: Sandboxed or low-integrity program tries to change it

- **WHEN** a process in an AppContainer or with low integrity tries to write, rename or delete the saved file
- **THEN** Windows refuses

#### Scenario: Drafts stay private

- **WHEN** the words folder has been made readable for sandboxed apps
- **THEN** a process in an AppContainer still cannot read the pad's draft or learned words

#### Scenario: Damaged by a program of the same person

- **WHEN** a program running as the same person writes other text into the saved file and an app is then opened
- **THEN** the keyboard starts and uses the built-in words

#### Scenario: Permission could not be given

- **WHEN** the pad saves a word update but cannot make the folder readable for sandboxed apps
- **THEN** normal apps use the saved words and sandboxed apps use the built-in ones

### Requirement: Saved words are chosen before typing starts

The keyboard and the pad SHALL choose between the saved and built-in words before their engine
answers anything in that process, including a question about the default for Nepali digits.

#### Scenario: Menu opened before the pad's engine is ready

- **WHEN** revision 43 is saved, Windows started the pad in the notification area, the person opens its menu and then the typing pad
- **THEN** the pad uses revision 43

### Requirement: When new words apply in other apps

An app opened after a word update was saved SHALL use it. An app that was already open SHALL keep
the words it has for as long as its engine stays loaded. When the person switches to another
keyboard and back, and every part of the app has let go of the engine, the newer words SHALL be used.
NepType SHALL NOT close, restart or interrupt an app because of a word update. Two open apps MAY use
different revisions.

#### Scenario: App opened after the save

- **WHEN** revision 43 is saved and the person then opens an app and types with NepType
- **THEN** that app uses revision 43

#### Scenario: App left open

- **WHEN** an app has used revision 42 since before revision 43 was saved, and the person goes on typing in it
- **THEN** it keeps revision 42, with no pause or message

#### Scenario: Keyboard switched away and back

- **WHEN** an app used revision 42, revision 43 was saved, and the only part of the app using NepType switches to another keyboard and back
- **THEN** that app uses revision 43

#### Scenario: Another part of the app still uses NepType

- **WHEN** one part of an app switches away and back while another part still has NepType active
- **THEN** both keep revision 42 and typing works

### Requirement: When new words apply in the pad

The pad SHALL use saved words from the next time it starts its engine. While its window is hidden
and it holds no text, it SHALL start its engine again before the next use when newer words were saved.
While its window is shown or it holds text, it SHALL keep its engine, its words and the spellings the
person chose until it quits.

#### Scenario: Hidden and empty

- **WHEN** the pad was opened, emptied and closed to the notification area, and revision 43 is then saved
- **THEN** the pad uses revision 43 when it is next opened, and learned words, mode and settings are as before

#### Scenario: Hidden with text

- **WHEN** the pad holds text with a chosen spelling, is closed to the notification area, revision 43 is saved and the pad is opened again
- **THEN** the text, the chosen spelling and undo are as before, and the pad still uses revision 42

#### Scenario: Saved while the pad is in use

- **WHEN** revision 43 is saved while the person types in the pad
- **THEN** the words and suggestions in the pad do not change

#### Scenario: Draft opened with new words

- **WHEN** the pad quits with text in it and is started again after revision 43 was saved
- **THEN** the Roman text and mode are as before, and words MAY be converted with revision 43

### Requirement: Word reports say which words were used

A word report opened with a word filled in SHALL carry the revision the pad is using. A report
opened without a word SHALL NOT carry one. Reports SHALL work as before in every other way.

#### Scenario: Saved but not yet in use

- **WHEN** the pad uses revision 42, revision 43 is saved and the person reports a word shown in the pad
- **THEN** the report says revision 42

#### Scenario: Opened from the notification area without a word

- **WHEN** the person opens "Report a wrong word…" and no word is filled in
- **THEN** the form opens without a revision

### Requirement: People are told about the daily check

In release builds the pad's More menu SHALL say that word fixes are checked at neptype.com about
once a day. The installer's text SHALL say the same, that "Check for updates automatically" does not turn it off,
and that typed text is not sent. The privacy policy SHALL say, in English and Nepali, when NepType
for Windows makes this check, what the server receives, including the IP address, that the switch for
app updates does not stop it, and that the keyboard never makes the request.

#### Scenario: App updates are turned off

- **WHEN** someone opens the More menu with "Check for updates automatically" off
- **THEN** the line about word fixes is still shown

#### Scenario: Reading the policy

- **WHEN** someone reads the privacy policy in either language
- **THEN** it describes the check on Windows and says the server receives the IP address
