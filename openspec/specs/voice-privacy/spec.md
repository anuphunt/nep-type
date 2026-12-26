# voice-privacy Specification

## Purpose

Defines the offline, nothing-stored and content-free analytics guarantees of voice typing, how
tests enforce them, and the policy and notice text that must ship with it.

## Requirements
### Requirement: The voice library uses no network

The voice library and the speech runtime it uses SHALL NOT open a network connection or
resolve a name. The speech runtime SHALL NOT load code at run time. The voice library
SHALL load no code except the pinned Cactus shared library on the targets that use one,
from the absolute path the platform configured, in one place. The voice crate SHALL NOT
depend on a networking crate.

#### Scenario: No networking symbols are linked

- **WHEN** CI lists the imported symbols of every pinned Cactus binary (static archive, `.dylib`, `.so` or the import table of a `.dll`) for each supported target
- **THEN** none is in the deny list of socket, name-resolution, HTTP, TLS, platform URL-loading, process-spawning or library-opening symbols, and the check fails the build otherwise

#### Scenario: Import that needs a reason

- **WHEN** a pinned Cactus binary imports `dlsym` or `syscall`
- **THEN** the check passes only if it holds a written reason for that symbol tied to that file's pinned hash

#### Scenario: Binary cannot be read

- **WHEN** the tool lists no import of a binary, or does not list one that is known to be there
- **THEN** the check fails

#### Scenario: The voice library imports no networking symbol

- **WHEN** CI lists the imported symbols of the built voice library for each supported target
- **THEN** none is in the same deny list, except the library-opening functions, and those only on targets that use a Cactus shared library, and except `dlsym` and `syscall`, each only on the targets for which the check names it with a written reason

#### Scenario: Only the pinned runtime library is opened

- **WHEN** the voice crate's source is checked
- **THEN** it has exactly one call that opens a library, that call takes the path given to `neptype_voice_set_runtime_library`, and a relative path or a bare file name is refused

#### Scenario: Windows is covered by the import check

- **WHEN** the Windows voice DLL and the pinned `libcactus.dll` are checked
- **THEN** the import check passes for both; the no-network and no-files runs are not required in CI on Windows

#### Scenario: Transcription works with the network denied

- **WHEN** the fixture runner loads the model and transcribes a clip inside a sandbox that denies all network access, on macOS and on Linux
- **THEN** load and transcription succeed and the transcript is the same as outside the sandbox

#### Scenario: No networking dependency

- **WHEN** the voice crate's dependency tree is listed
- **THEN** it contains no HTTP, TLS or socket crate

### Requirement: Audio and transcripts are never stored

The voice library SHALL keep audio and text in memory only, SHALL NOT create, write or
delete any file, SHALL have no function that takes an output path, and SHALL overwrite its
audio buffers when a session is destroyed. Frontends SHALL NOT write captured audio or
transcripts to a file, log, crash report or clipboard, with one exception: a Copy
control that the person presses, for a result that could not be inserted, may put that
result on the clipboard.

#### Scenario: No file is touched

- **WHEN** the fixture runner loads the model, runs a full session and unloads, with an empty temporary home and working directory and file-system tracing on, on macOS and on Linux
- **THEN** the process creates, writes and deletes no file

#### Scenario: Copy only when the person presses it

- **WHEN** a result cannot be inserted because the field is gone
- **THEN** the frontend writes nothing to the clipboard unless the person presses its Copy control for that result

#### Scenario: Logs carry no content

- **WHEN** a session succeeds, fails or is cancelled
- **THEN** nothing the library prints or returns as an error contains transcript text or audio samples

### Requirement: Voice analytics are content-free and fixed

A frontend SHALL send at most one `voice_dictation` event per dictation (one
microphone-on period, however many phrases it inserted), only under the analytics
consent it already has, with only these fields: platform, app version, model id, how the
dictation ended, error code, typing mode, phrase count range, speech length range, word
count range, slowest wait range, first-use load range, outcome (none, kept, edited,
undone, deleted or unknown), edited share range, whether the transcript was restored,
and which word rules were switched on. Every field SHALL be a value from the fixed list
in the shared schema file, except the app version and the model id, which SHALL match the
strict patterns given there. Audio, transcripts, partial text, any word, exact durations
or counts, and the app or field being typed into SHALL NOT be sent.

#### Scenario: Event has only the allowed fields

- **WHEN** a dictation ends with analytics allowed
- **THEN** the event sent contains only the listed fields, and every value is from that field's fixed list or matches its pattern

#### Scenario: Text in a patterned field

- **WHEN** a payload has a word, a space or any text outside the pattern as its app version or model id
- **THEN** the schema's test helper rejects it

#### Scenario: One event for a dictation of several phrases

- **WHEN** a dictation inserts three phrases and is then stopped by the person
- **THEN** one event is sent, with the phrase count in the 2–5 range

#### Scenario: Nothing inserted

- **WHEN** a dictation ends without inserting text
- **THEN** the event's outcome and edited share are `none`

#### Scenario: Analytics payloads have no dictated text

- **WHEN** a dictation whose transcript is made of known marker words is finished, edited and undone with analytics allowed
- **THEN** no analytics payload contains any of those words

#### Scenario: Analytics off

- **WHEN** analytics is off or was never allowed
- **THEN** no voice event is sent

#### Scenario: Outcome is measured without content

- **WHEN** the person deletes half of the inserted text within 60 s of the microphone turning off
- **THEN** the event reports outcome `edited` and the 31–60% range, and nothing about which characters were removed

#### Scenario: Outcome where the field cannot be read

- **WHEN** the platform cannot see edits to the inserted text
- **THEN** outcome and edited share are `unknown`

### Requirement: The mic key is offered only where voice typing is safe and possible

A frontend SHALL offer NepType's mic key only when the voice library reports itself
supported, the model file is present and the runtime library, where one is used, was
found. It SHALL NOT offer the key in a secure field or a literal field (password, email
address, URL, number, one-time code or code entry), or in a field whose kind it cannot
tell to be ordinary text. The kind is what the system reports: a code field that the app
declares as ordinary text, on a system that gives a keyboard no way to know better, counts
as ordinary text. As the one exception, a desktop input method MAY offer voice
typing in a field whose kind the system or the app does not tell it, provided that it
starts only from a deliberate shortcut, button or menu choice and that fields known to
be secure or literal stay blocked.

#### Scenario: Undeclared field on a desktop

- **WHEN** the caret is in a field whose kind a desktop input method cannot read
- **THEN** voice typing starts only if the person uses its shortcut, button or menu item, and never by itself

#### Scenario: Password field

- **WHEN** the caret is in a secure field
- **THEN** the mic key is not shown and a voice shortcut does nothing

#### Scenario: Literal field

- **WHEN** the caret is in an email, URL, number or one-time code field
- **THEN** the mic key is not shown

#### Scenario: Stub build

- **WHEN** `neptype_voice_supported()` returns 0
- **THEN** the mic key is not shown anywhere

#### Scenario: Model file missing

- **WHEN** the packaged model file is absent
- **THEN** the mic key is not shown and typing works as before

#### Scenario: Load fails on first use

- **WHEN** the first press of the mic key ends in a load error
- **THEN** the frontend says voice typing is unavailable and does not try to load again until the process that loads the model restarts

### Requirement: Voice typing adds no network permission

Adding voice typing SHALL NOT add a network entitlement, permission or capability to any
NepType app or keyboard.

#### Scenario: Permissions are compared

- **WHEN** a release with voice typing is compared with the release before it
- **THEN** it has no new network entitlement, permission or capability, and the new permissions it does have are only those its platform needs to record from the microphone

### Requirement: The model is bundled, never downloaded

The speech model SHALL be part of the installed app. No NepType app SHALL download a
model at run time.

#### Scenario: First use offline

- **WHEN** a freshly installed app on a supported architecture is used for voice typing with the device offline
- **THEN** voice typing works

### Requirement: Privacy policy covers voice typing

Before the first release that includes a mic key, the privacy policy SHALL state, in
English and in Nepali, that speech is turned into text on the device, that audio is not
stored and is not sent anywhere, that the speech model ships with the app, that the
microphone is used only while voice typing is active, that voice typing is a beta
feature. Before the first release whose app sends the voice analytics event, the policy
SHALL also state that analytics contain only counts and ranges about voice typing and
never audio or dictated text, and every existing sentence that the event would make
untrue SHALL be reworded, in both languages: that app
events exclude text lengths, that the keyboard notes only the date, that nothing is
noted about how much was typed, and that the keyboard extension has no analytics code.
The reworded policy SHALL say that voice typing sends broad ranges of speech length,
word count and share edited, and that no dictated word and no audio is sent. The first
platform change that ships a mic key SHALL carry the first part, and the first one whose
app sends the event SHALL carry the second.

#### Scenario: Both languages are updated

- **WHEN** the website's privacy pages are built for a release that includes a mic key
- **THEN** the English and the Nepali page each contain the voice typing statements and the website tests check for them

#### Scenario: First platform has no analytics

- **WHEN** the first release with a mic key is on a platform that sends no voice event
- **THEN** the policy has the voice typing statements and does not yet say that voice typing sends analytics

#### Scenario: No sentence is left untrue

- **WHEN** the privacy pages are built for a release whose apps send the voice event
- **THEN** neither page still says without qualification that app events exclude text lengths, that the keyboard notes only the date, that nothing about how much was typed is noted, or that the keyboard has no analytics code, and both describe the ranges voice typing sends

### Requirement: Third-party notices cover the runtime and the model

`THIRD_PARTY_NOTICES.md` SHALL record the Cactus engine (Cactus Compute, Apache-2.0,
source and pinned version), the speech model (its authors, Apache-2.0, source and pinned
revision) with the model's `NOTICE` text, including the training data credits it lists,
the C++ runtime the Cactus binaries carry, and the terms of the FLEURS clips used by the
accuracy check.

#### Scenario: Notices are present

- **WHEN** `THIRD_PARTY_NOTICES.md` is read before the first release that includes voice typing
- **THEN** it has an entry for the Cactus engine, an entry for the speech model that reproduces its `NOTICE`, an entry for the bundled C++ runtime, and an entry for the FLEURS test clips
