## ADDED Requirements

### Requirement: A Windows build has voice typing unless it is turned off for that build

One build value, the environment variable `NEPTYPE_VOICE`, SHALL decide whether
`package.ps1` makes an installer with voice typing, as it does for the Mac: `1` for yes,
`0` for no, and yes when it is unset or empty. On any other value `package.ps1` SHALL stop with a
message before it builds anything. Both kinds SHALL have the same file name, and
`package.json` SHALL state for every installer whether it holds voice typing, as true or
false. `package.ps1` SHALL fail when a voice file is missing from a build with voice typing,
and when one is in the payload of a build without it. The Windows installer workflow SHALL
build with voice typing, and SHALL let the person who starts it by hand choose a build
without it. The full installer check SHALL run on the installer that was built, whichever
kind it is, and SHALL fail when the package is not the kind that was asked for. An installer
without voice typing SHALL remove the voice files that an earlier version installed.

#### Scenario: Ordinary build

- **WHEN** `package.ps1` is run with `NEPTYPE_VOICE` unset, or with `NEPTYPE_VOICE=1`
- **THEN** the installer holds the four voice files and their licences, its preview text describes voice typing as Beta, and `package.json` says `voiceTyping` is true

#### Scenario: Voice files missing

- **WHEN** `package.ps1` is run with `NEPTYPE_VOICE` unset on a machine where the voice files are not staged
- **THEN** it fails and names the missing file, and no installer without voice typing is made in its place

#### Scenario: Build without voice typing on a machine that has the voice files

- **WHEN** the voice files are staged and `package.ps1` is run with `NEPTYPE_VOICE=0`
- **THEN** the installer holds no voice file, its preview text does not mention voice typing, `package.json` says `voiceTyping` is false, and after installing it the shortcut passes to the app and no voice item is in the menus

#### Scenario: Unknown value

- **WHEN** `package.ps1` is run with `NEPTYPE_VOICE=yes`
- **THEN** it stops with a message before building

#### Scenario: Update from a version without voice typing

- **WHEN** a version without voice typing is installed and the ordinary installer is run over it
- **THEN** the voice files are installed as packaged and the keyboard starts the helper

#### Scenario: Version without voice typing over one with it

- **WHEN** an installer without voice typing is run over a version with it while the helper is running
- **THEN** the helper is asked to end, and no voice file or voice licence stays except files that Windows removes at the next restart

## MODIFIED Requirements

### Requirement: Dictation shortcut

Ctrl+Shift+Alt+M SHALL turn the microphone on for the focused field when NepType is the
active keyboard in Nepali + EN or All Nepali and no dictation is active, and SHALL turn
it off and ask for the last phrase when one is active. A held key SHALL act once.
Starting dictation SHALL first end an open Roman word exactly as typed, as a mode change
does. Unless voice typing is switched off, the tray menu and the pad's More menu SHALL
show how to start it in a dimmed line under the switch, with the shared settings text.
NepType SHALL NOT register or handle Win+H; Windows' own voice typing keeps working with
NepType selected. In a package built without voice typing, which has no voice files and no
`VoiceSHA256` in its `payload.ini`, and on a processor that lacks an instruction set the helper requires,
the shortcut SHALL pass to the app. Dictation SHALL run only when the voice library
reports that voice typing is supported and the model file is present; otherwise the
indicator SHALL show "Voice typing is not available".

#### Scenario: Start and stop

- **WHEN** voice typing is on, the caret is in Notepad, and the person presses Ctrl+Shift+Alt+M, says "म अफिस जान्छु", and presses Ctrl+Shift+Alt+M again
- **THEN** the indicator shows listening, the microphone is closed at the second press, and the transcribed text is inserted at the caret

#### Scenario: Open word is kept as typed

- **WHEN** the person has typed `nama` and not yet picked a word, and presses the shortcut
- **THEN** `nama` stays in the text as Roman letters, the suggestions close, and dictation starts

#### Scenario: Held key

- **WHEN** the shortcut is held down so that it repeats
- **THEN** dictation starts once and is not stopped by the repeats

#### Scenario: Win+H is untouched

- **WHEN** NepType is the selected keyboard and the person presses Win+H
- **THEN** Windows' own voice typing opens as it does with any other keyboard, and NepType starts nothing

### Requirement: Practice is hidden where voice typing cannot run

The pad SHALL leave out the practice screen and every voice item in its menus when the
helper, `neptype_voice.dll`, `libcactus.dll` or `voice-model.bin` is missing from the
registered keyboard's folder, when no NepType keyboard is registered, when the processor
lacks an instruction set the helper requires, or when the pad itself runs as
administrator. The rest of the first run SHALL be unchanged. The 32-bit build holds only
the keyboard and has no practice screen.

#### Scenario: Unsupported processor

- **WHEN** the pad's first run happens on a PC whose processor the helper refuses
- **THEN** the setup guide ends as it does today and nothing about voice typing is shown

#### Scenario: Package without voice files

- **WHEN** NepType was installed from a package built without voice typing
- **THEN** no practice screen and no voice item is shown, and the shortcut passes to the app

### Requirement: Voice files are part of the bound keyboard payload

An installer built with voice typing SHALL carry `NepTypeVoice.exe`, the two Windows voice library files
(`neptype_voice.dll` and the Cactus engine library `libcactus.dll`, the x64 file the
core's manifest pins by SHA-256) and the model file the core stages, under the name
`voice-model.bin`, in the keyboard payload, and the setup helper SHALL be bound at build
time to the SHA-256 of each, as it is to the keyboard, engine and dictionary pack.
Staging SHALL copy them into the same protected version folder as the text service,
record their hashes in `payload.ini`, and refuse a payload in which any of them differs.
Removal SHALL delete them with the other payload files, deferring locked files to the
next restart. `package.ps1` SHALL fail when a voice file is missing from a
build with voice typing, and SHALL
record their hashes and the installer size in `package.json`. `libcactus.dll` SHALL be
shipped exactly as the core stages it: no build, packaging or signing step SHALL change
it, because the voice library refuses a file whose hash differs from the pinned one. A
payload without voice files (a build without voice typing, or a developer build) SHALL install and type as before, with
voice typing unavailable. After an upgrade has been committed, setup SHALL remove the
voice files of version folders that are no longer active, deferring locked files to the
next restart, so upgrades do not add a copy of the model each time. The installer SHALL
also install the Cactus licence and the model's licence and notice files that the core
stages, byte for byte, under `licenses\voice\` in the NepType program folder with the
names the core stages them under, and beside them the licence text of the MinGW-w64
runtime that `libcactus.dll` contains; `verify.ps1` SHALL compare their hashes with the
staged files. No Windows source, installer script or packaging script SHALL contain the
model's name, size or hash: they refer to `voice-model.bin`, take its hash from the
staged file at build time, and get the model's identity only from
`neptype_voice_model_id()`.

#### Scenario: Files installed beside the keyboard

- **WHEN** the installer has finished
- **THEN** the active version folder holds the helper, the voice library files and the model, and their SHA-256 values equal those in `payload.ini` and `package.json`

#### Scenario: Licence files installed

- **WHEN** the installer has finished
- **THEN** `licenses\voice\` in the NepType program folder holds the Cactus licence and the model's licence and notice, each with the SHA-256 of the file the core staged, and the MinGW-w64 runtime's licence text

#### Scenario: Upgrades do not pile up models

- **WHEN** NepType with voice typing is upgraded twice and the PC is restarted
- **THEN** of the version folders, only the active one holds `voice-model.bin`

#### Scenario: Model replaced by the core

- **WHEN** the core stages a different model under `voice-model.bin` and the installer is built again
- **THEN** the build succeeds with no change to any Windows source or installer script, and the bound hash is the new file's

#### Scenario: Changed engine library is refused

- **WHEN** one byte of `libcactus.dll` in the payload is changed and setup is run
- **THEN** setup stops with "Voice typing files do not match the installer" and the previous installation is unchanged

#### Scenario: Engine library is the pinned one

- **WHEN** a package with voice typing is built
- **THEN** the SHA-256 of its `libcactus.dll` equals the value the core's manifest pins for x64 Windows, and the build fails otherwise

#### Scenario: Engine library signed by mistake

- **WHEN** a signing step has added a signature to `libcactus.dll` before a package with voice typing is built
- **THEN** `package.ps1` fails because the file is no longer the pinned one

#### Scenario: Changed model is refused

- **WHEN** one byte of the model file in the payload is changed and setup is run
- **THEN** setup stops with "Voice typing files do not match the installer" and the previous installation is unchanged

#### Scenario: Removal with the helper running

- **WHEN** NepType is uninstalled while the helper is running
- **THEN** the helper is asked to exit, is not ended by force, and any voice file still locked is removed at the next restart

#### Scenario: Developer payload without voice files

- **WHEN** a keyboard payload built without voice files is installed and the shortcut is pressed
- **THEN** typing works as before and the app receives the key

### Requirement: Untested behaviour is not claimed

The pull request, `docs/WINDOWS_KEYBOARD_ACCEPTANCE.md` and the release notes SHALL
report a check as passed only when it was run and its result recorded, and SHALL say
whether it ran on the GitHub Windows runner or on a PC. Reading the code SHALL NOT count
as running a check. Dictation into real apps, the real microphone, shortcut clashes, the
indicator on a real desktop and undo in each app cannot be checked on the runner and
SHALL be listed as unverified until a person has checked them on a PC. A public Windows
version with voice typing needs what the core's release pass mark asks for on Windows. It
does not need a check by a person on a PC first: people who use the release test it, while
voice typing is labelled Beta and the shortcut records nothing until the person has
answered the question. Until such a check is recorded, the release notes SHALL say that no
person has tried voice typing on a real Windows PC.

#### Scenario: Check not run

- **WHEN** nobody has dictated into Word on a PC
- **THEN** the acceptance document lists that row as NOT RUN and the release notes do not say that voice typing works in Word

#### Scenario: Released before a check on a PC

- **WHEN** a Windows version with voice typing is released and nobody has recorded the first check of `tasks.md` 9.1
- **THEN** its release notes call voice typing Beta and say that no person has tried it on a real Windows PC, and the acceptance rows stay NOT RUN

## REMOVED Requirements

### Requirement: An ordinary build cannot contain voice typing

**Reason**: The maintainer decided on 2026-12-27 that voice typing ships together on all platforms and that ordinary Windows builds include it, as on the Mac.
**Migration**: `package.ps1 -WithVoice` and the `voice-test` file name are gone. Set `NEPTYPE_VOICE=0` to build without voice typing.
