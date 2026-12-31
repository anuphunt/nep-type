# Spec Delta

## Purpose

Lets reviewed word fixes reach installed NepType apps between releases, without moving
typing off the device and without ever leaving a person with a keyboard that does not work.

## ADDED Requirements

### Requirement: What a word update contains

A word update SHALL be one file that holds a signature, a compatibility number, a revision
number and the complete reviewed word lists: everyday spellings, word forms, everyday
English words, words that are both English and Nepali, words that are not Nepali, and
Nepali words that English autocorrect leaves alone. It SHALL NOT contain code, the
dictionary pack or the transliteration model. When it is used, its lists SHALL replace the
built-in lists as a whole. The voice typing lists and the emoji names are not part of a word
update and SHALL stay as built in.

#### Scenario: A corrected word

- **WHEN** a word update in use lists a different first spelling for a Roman word than the built-in list
- **THEN** the engine offers what a build with that list built in would offer

#### Scenario: An entry was removed

- **WHEN** a word is in the built-in list but not in the word update in use
- **THEN** the engine behaves as if the built-in entry did not exist

#### Scenario: A field the engine does not know

- **WHEN** a correctly signed word update for this engine has an extra field
- **THEN** the extra field is ignored and the rest is used

### Requirement: Only words signed by NepType are used

The engine SHALL check a word update's Ed25519 signature against the public keys built into
it before reading anything else in the file. It SHALL accept a signature from either the
main or the backup key. It SHALL check the signature both when a download is saved and each
time a saved file is loaded.

#### Scenario: Changed on the way

- **WHEN** one byte of the downloaded content differs from what was signed
- **THEN** the file is refused and nothing is saved

#### Scenario: Changed on the device

- **WHEN** a saved word update is altered after it was saved
- **THEN** the next load refuses it and the built-in words are used

#### Scenario: Signed with the backup key

- **WHEN** a word update is signed with the backup key
- **THEN** it is accepted like one signed with the main key

#### Scenario: Signed with a test key

- **WHEN** an engine built the way apps ship it is given a file signed with the key used in tests
- **THEN** the file is refused

### Requirement: Newer revisions win

A word update SHALL be saved only when its revision is higher than both the built-in
revision and the revision of a usable saved file. A saved word update SHALL be used only
when its revision is higher than the built-in one.

#### Scenario: An old signed file is offered again

- **WHEN** revision 42 is saved and a correctly signed revision 41 is offered
- **THEN** it is refused and revision 42 stays

#### Scenario: The app was updated past the saved file

- **WHEN** revision 42 is saved and the app is updated to one with revision 45 built in
- **THEN** the built-in words are used

#### Scenario: Same revision

- **WHEN** the saved and built-in revisions are equal
- **THEN** the built-in words are used

### Requirement: Only words made for this engine are used

The engine SHALL use a word update only when its compatibility number equals the engine's.

#### Scenario: Going back to an older app

- **WHEN** a word update for compatibility 2 is saved and the person installs an app whose engine has compatibility 1
- **THEN** the saved file is ignored and the built-in words are used

### Requirement: Typing never depends on a word update

If a word update is missing, damaged, refused or unreadable, the engine SHALL use its
built-in words and typing SHALL work as if no word update existed. Loading SHALL NOT use
the network, wait for a download, show an error or stop the keyboard. Platforms SHALL keep
the saved file where the keyboard can read it whenever the keyboard can start.

#### Scenario: Before the first unlock

- **WHEN** a word update is saved and the phone restarts on a platform whose keyboard works before the first unlock
- **THEN** the keyboard uses the saved word update before the phone is unlocked

#### Scenario: Nothing was ever downloaded

- **WHEN** the device has never been online
- **THEN** typing works with the built-in words

#### Scenario: Damaged file

- **WHEN** the saved file is empty, cut short, larger than 2 MB or not readable
- **THEN** the built-in words are used and the keyboard starts normally

#### Scenario: Signed but not usable

- **WHEN** a correctly signed file is missing a list, has a word with no spellings or a blank one, has a plain list that is out of order or repeats an entry, or has a Roman word that is not lower-case letters a to z
- **THEN** the whole file is refused and the built-in words are used

### Requirement: Saving is all or nothing

Saving a word update SHALL either replace the saved file completely or leave it exactly as
it was.

#### Scenario: Interrupted while saving

- **WHEN** the app is ended while a word update is being saved
- **THEN** the next load finds the earlier file or the new one, whole

#### Scenario: No room or no permission

- **WHEN** the file cannot be written
- **THEN** the earlier file is unchanged and the save is reported as failed

### Requirement: Words do not change while a keyboard is running

The words in use SHALL be chosen once each time the engine library is loaded, no later than the
first use of the word lists, and SHALL stay the same for as long as the library stays loaded.
Words saved after that SHALL be used from the next time it is loaded, at the latest when the
process next starts.

#### Scenario: Saved while someone is typing

- **WHEN** the app saves a word update while the keyboard is running
- **THEN** suggestions in that keyboard do not change until its engine is loaded again

#### Scenario: App and keyboard in one process

- **WHEN** revision 42 is in use and the app saves revision 43 in the same process
- **THEN** the revision in use stays 42, also in word reports, and revision 43 is not downloaded again

#### Scenario: Load asked for too late

- **WHEN** a platform asks to load a word update after the engine was created or has answered anything
- **THEN** the words in use stay as they are and the call returns their revision

### Requirement: The person's own choices come first

In new typing, a learned word that leads SHALL come first, ahead of anything in a word update, for
as long as the engine offers it for that Roman spelling, as `learned-word-choices` defines. When a
word update removes it from the suggestions, the engine's own order SHALL apply. Loading a word
update SHALL NOT change the stored table of learned words.

Words the person added to My words SHALL never be removed or changed by a word update. A saved word
SHALL come first for its spelling as `my-words` defines, even when the word update in use does not
have it, puts another word first or lists it as not Nepali.

Where a typing pad saves chosen spellings with its draft, they SHALL be kept when the draft is
opened, even if the word update in use no longer offers them or would leave the Roman word as typed. Words the person did not choose MAY be
converted with the word update in use. The draft's Roman text SHALL NOT change, and the Roman word
the person typed SHALL stay available as a choice.

The one exception is words joined with `-` or `/`, such as `chhaina/bhanchu`: when the new words leave
the whole pair as typed, a chosen spelling in it MAY be lost. The Roman text SHALL NOT change.

#### Scenario: Learned word differs from the update

- **WHEN** a learned word leads for a Roman spelling and a word update puts another spelling first but still offers the learned one
- **THEN** the learned word still comes first

#### Scenario: Learned word is no longer offered

- **WHEN** a word update removes a learned word's spelling, or lists the word as not Nepali
- **THEN** the engine's own order applies and the stored table is unchanged

#### Scenario: Learned word comes back

- **WHEN** a later word update offers that spelling again
- **THEN** the learned word comes first again

#### Scenario: Chosen spelling in a saved draft

- **WHEN** a draft saved with `haina` and its chosen spelling होइन is opened, and the word update in use no longer offers होइन for `haina`
- **THEN** the draft still shows होइन

#### Scenario: Chosen spelling for a word with a capital inside

- **WHEN** a draft saved with `chinDina` and its chosen spelling चिन्दिनँ is opened, and the word update in use no longer lists `chindina`, so that `chinDina` would stay as typed
- **THEN** the draft still shows चिन्दिनँ

#### Scenario: Chosen spelling in joined words

- **WHEN** a draft has `chhaina/bhanchu` with a chosen spelling for `chhaina`, and the new words leave the whole pair as typed
- **THEN** the draft may show `chhaina/bhanchu`, and its Roman text is unchanged

#### Scenario: Word nobody chose in a saved draft

- **WHEN** a saved draft is opened, and the word update in use puts another spelling first for a word the person did not choose
- **THEN** the draft may show the new spelling for that word, and its Roman text is unchanged

#### Scenario: Word added to My words

- **WHEN** My words has `sujal` → सुजाल and a word update puts another word first for `sujal`, or lists सुजाल as not Nepali
- **THEN** सुजाल still comes first for `sujal`, and the entry is still in My words

### Requirement: The keyboard never uses the network for words

Checks and downloads SHALL be made only by the app or its updater. Code that runs as part
of a keyboard SHALL only read a saved word update.

#### Scenario: Keyboard without a connection

- **WHEN** the keyboard starts and no newer word update is saved
- **THEN** it makes no network request and types with the words it has

### Requirement: One check a day

The app SHALL look for a newer revision when 24 hours have passed since the last successful
check, and SHALL download the word update only when the published revision is higher than
the one it has. A check SHALL count as successful only when the published revision was read
and any newer word update was saved. After a failure it SHALL wait at least one hour. A saved
time of a success or failure that is later than the device's current time SHALL be ignored, as
if it had not been saved. The other time still applies.

#### Scenario: Nothing new

- **WHEN** the published revision equals the one the app has
- **THEN** no word update is downloaded and the next check is 24 hours later

#### Scenario: Offline

- **WHEN** a check fails because there is no connection
- **THEN** no error is shown, and the app may check again after an hour

#### Scenario: Clock moved back

- **WHEN** the last successful check is dated later than the device's current time and no check failed in the last hour
- **THEN** the app checks again

#### Scenario: Failure dated in the future

- **WHEN** the last failure is dated later than the device's current time and there was no successful check in the last 24 hours
- **THEN** the app checks again

#### Scenario: Only the failure is dated in the future

- **WHEN** the last failure is dated later than the device's current time and the last successful check was 3 hours ago
- **THEN** the app does not check yet

### Requirement: Requests say nothing about the person

Requests SHALL be HTTPS GET requests to fixed addresses under
`https://neptype.com/updates/words/`. They SHALL have no query, cookies, identifier, typed
text, device model or app version, and their User-Agent SHALL be `NepType`. Any other header that is not needed
for HTTP, compression or caching SHALL have a fixed value that is the same for everyone. A redirect to
another host SHALL be treated as a failure. An answer with the published revision larger
than 1 KB, or a word update larger than 2 MB, SHALL be treated as a failure without being
read further.

#### Scenario: What is sent

- **WHEN** a check and a download are recorded
- **THEN** both have only the address, the User-Agent `NepType`, headers needed for HTTP, compression and caching, and fixed headers that are the same for everyone, such as `Accept-Language: *`

#### Scenario: Sent somewhere else

- **WHEN** the server answers with a redirect to a different host
- **THEN** the redirect is not followed and the check fails

### Requirement: The revision in use can be seen

The engine SHALL report the revision in use. A word report SHALL be able to carry it, and
the report service SHALL keep it when it is a whole number from 0 to 999999999 and drop it
otherwise. Reports without it SHALL be accepted as before.

#### Scenario: Report from an app with word updates

- **WHEN** a report is sent with revision 42
- **THEN** the stored report and its issue say word revision 42

#### Scenario: Report from an older app

- **WHEN** a report has no revision
- **THEN** it is stored and filed as it is today

#### Scenario: Not a number

- **WHEN** a report's revision is text or negative
- **THEN** the report is kept without a revision
