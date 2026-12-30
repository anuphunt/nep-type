# windows-voice-typing Specification

## Purpose
Defines voice typing in the NepType Windows system keyboard: the helper process that
records and transcribes, how the text service reaches it, how dictation is started and
shown, how the text reaches the focused app, and where it is off. The shared voice
library (`neptype_voice`), the model, silence gating, the length limit, language, text
post-processing and the privacy rules are defined by `voice-typing-core`; this spec
only adds what is specific to Windows.

A "dictation" is one stretch with the microphone on, from the shortcut press until the
microphone is off and the last text has been handled. A dictation is made of "phrases":
each phrase is one session of the voice library and one insertion.

In this spec, "the text service" means `NepTypeTsf.dll` or `NepTypeTsf32.dll` loaded in
a host app, "the helper" means `NepTypeVoice.exe`, and "the indicator" means the
helper's recording window. "The pad" is the typing pad `NepType.exe`, and "the practice
screen" is the pad's window for practising voice typing.
## Requirements
### Requirement: Voice work runs only in the helper process

Microphone capture, model loading and transcription SHALL run only in the helper
process. The text service SHALL NOT open an audio device, load the model, or load the
voice library or the Cactus engine in a host app. There SHALL be at most one helper per
signed-in Windows session.

#### Scenario: Host app loads no voice code

- **WHEN** a person dictates into a host app and the modules loaded in that app are listed
- **THEN** the list contains the text service and its typing engine, and contains neither `neptype_voice.dll`, nor any Cactus library, nor `voice-model.bin`

#### Scenario: Second helper does not stay

- **WHEN** a helper is running in a session and a second copy is started in the same session
- **THEN** the second copy exits without opening the microphone or creating a pipe, and the first keeps serving

### Requirement: Typing never depends on the helper

Typing with the keyboard SHALL NOT start the helper, connect to it, or wait for it. A
keyboard on which voice typing has never been used SHALL start no process and open no
pipe. No key handler SHALL wait for pipe input or output or for a process to start.
Typing SHALL keep working when the helper is missing, has crashed or is busy. When the
keyboard is switched away or the app closes during a dictation, the text service SHALL
cancel its pipe work and SHALL NOT wait for the helper.

#### Scenario: Typing without voice typing

- **WHEN** a person types `ma office janchu` and picks words, and never presses the voice shortcut
- **THEN** no `NepTypeVoice.exe` process exists and the text service has opened no pipe

#### Scenario: Helper killed during dictation

- **WHEN** the helper is ended by Task Manager while it is listening, and the person then types `namaste`
- **THEN** the word converts as usual, and the text service shows once that voice typing stopped

#### Scenario: Keyboard switched away while the helper is not answering

- **WHEN** a dictation is active, the helper has stopped answering, and the person switches to another keyboard with Win+Space
- **THEN** the text service deactivates within half a second and the app keeps responding

#### Scenario: Shortcut does not block the key handler

- **WHEN** the voice shortcut is pressed while the helper is not running
- **THEN** the key handler returns before the helper has started, and starting and connecting happen off the thread that handles keys

### Requirement: Helper lifetime

The helper SHALL be started on demand, by the text service the first time dictation is
started or by the pad when the person starts a practice, from the file
`NepTypeVoice.exe` in the folder of the registered text-service DLL. It SHALL exit by
itself after 10 minutes with no dictation and nothing shown in the indicator, and when
the Windows session ends. It SHALL NOT be registered to start with Windows. The
installer and uninstaller SHALL ask a running helper in the installing person's session
to exit and SHALL NOT end it by force.

#### Scenario: Started on first use

- **WHEN** voice typing is turned on, no helper is running and the shortcut is pressed in Notepad
- **THEN** the helper starts from the folder of the active text-service DLL and the indicator shows that it is listening

#### Scenario: Idle exit

- **WHEN** 10 minutes pass after the last dictation ended with nothing shown in the indicator
- **THEN** the helper process has exited and the model's memory is released

#### Scenario: No start entry

- **WHEN** NepType is installed and voice typing has been used
- **THEN** no Run key, scheduled task or service refers to `NepTypeVoice.exe`

#### Scenario: Helper cannot be started

- **WHEN** the shortcut is pressed and the helper file is missing or Windows refuses to start it
- **THEN** nothing is recorded, the text service shows "Voice typing is not available" near the caret, and typing continues to work

### Requirement: The pipe admits only the same user, session and integrity level

The helper SHALL listen on a named pipe whose name contains the session number and the
user's security identifier. The pipe SHALL be created as the first instance of its
name, SHALL reject remote clients, and SHALL carry an access list that grants access
only to the helper's own user and a mandatory label that denies reading and writing to
processes below medium integrity. Before reading any request, the helper SHALL inspect
the connected client's own token and SHALL close the connection when the client is in
another session, runs as another user, runs below medium integrity, runs in an
AppContainer, or runs at high integrity or above. A connection that sends no valid
`hello` within 2 seconds SHALL be closed, and a held connection SHALL NOT stop other
clients from connecting.

#### Scenario: Another user cannot connect

- **WHEN** a process of a different Windows user tries to open the pipe
- **THEN** Windows denies the open and the helper records nothing

#### Scenario: Low-integrity process cannot use the pipe

- **WHEN** a low-integrity process of the same user tries to open the pipe for reading, for writing or for both
- **THEN** each attempt is either denied by Windows or closed by the helper before any request is read, and the helper records nothing

#### Scenario: AppContainer process cannot connect

- **WHEN** a process in an AppContainer tries to open the pipe
- **THEN** Windows denies the open and the helper records nothing

#### Scenario: Elevated process is refused

- **WHEN** a process of the same user running as administrator connects and sends a start request
- **THEN** the helper closes the connection and records nothing

#### Scenario: Idle connection does not block others

- **WHEN** a process connects, sends nothing, and a text service then starts dictation
- **THEN** the idle connection is closed after 2 seconds and the dictation starts without waiting for that

#### Scenario: Pipe name already taken

- **WHEN** another process has already created a pipe with the helper's name
- **THEN** the helper does not serve on it and exits, and the text service shows "Voice typing is not available"

### Requirement: The text service checks that it reached the installed helper

Before sending a start request, the text service SHALL check that the pipe server runs
in its own session and that the server's program file is `NepTypeVoice.exe` in the
folder of the text service's own DLL or, when that folder is a NepType keyboard version
folder, in another version folder beside it. The allowed folders SHALL be worked out
from the text service's own DLL path, not from a Windows known-folder lookup, so that
the 32-bit text service accepts the same helper as the 64-bit one. It SHALL
connect with identification-level impersonation only. When the check fails it SHALL
disconnect, send nothing, and treat voice typing as unavailable.

#### Scenario: Imitation server

- **WHEN** a pipe with the helper's name is served by a program other than the installed helper
- **THEN** the text service disconnects without sending a request, inserts nothing, and shows "Voice typing is not available"

#### Scenario: 32-bit text service accepts the installed helper

- **WHEN** the 32-bit text service in a 32-bit app checks the installed 64-bit helper
- **THEN** the check passes

#### Scenario: Helper from an earlier version still running

- **WHEN** NepType was upgraded while a helper from the earlier version folder is still running, and an app holding the new text service starts dictation
- **THEN** the text service accepts that helper if the protocol versions agree, and otherwise shows "Restart voice typing: sign out and in, or wait a few minutes" and inserts nothing

### Requirement: Messages are versioned, bounded and checked

Every message between the text service and the helper SHALL carry a protocol version
and a length, use fixed-width little-endian fields, and be at most 64 KiB. Either side
SHALL disconnect on a message that is longer, malformed or of an unknown version. Each
phrase text SHALL carry the token of its dictation and a phrase number that starts at 1
and rises by one. The text service SHALL use a phrase text only when it is valid UTF-8,
at most 16,384 bytes, contains no control characters, carries the token of the dictation
the text service started and the next phrase number it expects. The text service SHALL
send the helper no text from the host document. The caret rectangle it sends SHALL be in
physical screen pixels, also when the host app is not DPI aware.

#### Scenario: Oversized message

- **WHEN** either side receives a message whose stated length is above 64 KiB
- **THEN** it disconnects, and the text service inserts nothing

#### Scenario: Phrase text with a control character

- **WHEN** a phrase text contains a control character such as U+0000 or U+001B
- **THEN** the text service inserts nothing, the dictation ends, and "Voice typing is not available" is shown

#### Scenario: Phrase text for another dictation

- **WHEN** a phrase text carries a token that is not the one the text service is waiting for
- **THEN** the text service ignores it

#### Scenario: Phrase out of order

- **WHEN** phrase 3 arrives while the text service expects phrase 2
- **THEN** the text service inserts nothing more and the dictation ends as it does on an error

#### Scenario: Nothing from the document is sent

- **WHEN** dictation is started in a document that already contains `म घर जान्छु`
- **THEN** the messages sent to the helper contain the caret's screen rectangle and no characters of the document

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

### Requirement: No NepType dictation in English mode

In English mode, unless voice typing is switched off, the shortcut SHALL NOT start
NepType dictation, SHALL NOT start or contact the helper, and SHALL be consumed. The
text service SHALL then show one note near the caret: "NepType voice typing (Beta) works
in Nepali modes. For English, Windows has its own voice typing: Win+H. It is a Windows
feature and may use the internet." The note, like every voice note the text service
shows itself, SHALL stay until the next key press or for 10 seconds, whichever comes
first, not for the 2 seconds of a mode note. NepType SHALL NOT start Windows' voice
typing itself and SHALL NOT send a Win+H key press. Switching to English mode during a
dictation SHALL turn the microphone off as any other key does, and a phrase still to be
inserted SHALL be inserted with the mode the dictation was started in.

#### Scenario: Shortcut in English mode

- **WHEN** NepType is in English mode in this app and the person presses the shortcut
- **THEN** nothing is recorded, no helper is started or contacted, the app does not receive the key, and the note naming Win+H as Windows' own feature is shown

#### Scenario: Switch to English while listening

- **WHEN** the helper is listening in Nepali + EN, the person has said "म घर जान्छु" and presses Ctrl+Shift+Space
- **THEN** the microphone is closed, the mode becomes English, and the phrase is inserted as it would have been in Nepali + EN

#### Scenario: NepType sends no Win+H

- **WHEN** the shortcut is pressed in English mode
- **THEN** Windows' voice typing does not open by itself

### Requirement: The shortcut asks once before it records

NepType SHALL keep one voice typing choice per Windows account, with three values: not
answered, on, and off. While it is not answered, a press of the shortcut SHALL record
nothing and the indicator SHALL instead ask whether to turn voice typing on, saying that
NepType listens only while the indicator says so and that audio stays on this PC.
Recording from the shortcut SHALL start only after the person agrees, which SHALL save
on. Not now SHALL save nothing, so the next press asks again. The question SHALL be
answerable without a mouse: Enter SHALL mean Turn on and Escape SHALL mean Not now, and
the indicator SHALL say so in its text and to screen readers. The question SHALL appear
only at the shortcut, never in the setup guide or on the practice screen, and practising
SHALL NOT answer it.

#### Scenario: First press asks

- **WHEN** the shortcut is pressed for the first time on an account
- **THEN** the microphone is not opened and the indicator asks "Turn on voice typing (Beta)?" with the choices Turn on and Not now

#### Scenario: Turn on from the keyboard

- **WHEN** the question is showing and the person presses Enter
- **THEN** on is saved for the account, the app does not receive the Enter key, and listening starts

#### Scenario: Not now

- **WHEN** the person chooses Not now
- **THEN** nothing is recorded, the indicator closes, and the next press asks again

#### Scenario: Practised first

- **WHEN** a person has practised in the pad with success and then presses the shortcut in Notepad for the first time
- **THEN** the question is asked once, and after Turn on it is not asked again

### Requirement: Voice typing switch in the menus

The tray menu and the pad's More menu SHALL each hold a checked item "Voice typing
(Beta)", which is the switch, and "Practice voice typing", which opens the practice
screen. The switch SHALL show on while the choice is on or not answered, because the
shortcut is taken in both, and off only when it is off. Switching it off SHALL save off;
switching it on SHALL save on, and the question is then not asked. While it is off, the
shortcut SHALL pass to the app untouched in every mode, and "Practice voice typing", the
two voice settings and the line with the shortcut SHALL NOT be shown. Switching off during a
dictation or a practice SHALL end it as Cancel does. The text service SHALL read the
choice at each press of the shortcut, so a change applies to the next press in every open
app. Where voice typing is unsupported on this PC, neither menu SHALL hold any voice item.

#### Scenario: Before the question was answered

- **WHEN** NepType has just been installed and the More menu is opened
- **THEN** "Voice typing (Beta)" is checked and "Practice voice typing" is there

#### Scenario: Switched off

- **WHEN** the person unchecks "Voice typing (Beta)" and then presses the shortcut in an app that was already open
- **THEN** the app receives the key as it did before voice typing existed, no helper is started and no note is shown

#### Scenario: Switched on again

- **WHEN** the person checks the item again and presses the shortcut
- **THEN** listening starts with no question

#### Scenario: Switched off while listening

- **WHEN** the helper is listening after one phrase was inserted and the person switches voice typing off
- **THEN** the microphone turns off, the first phrase stays, nothing more is inserted, and characters held are entered

#### Scenario: Changed without the tray icon

- **WHEN** the tray icon is not shown and the person opens the pad's More menu
- **THEN** the switch, "Practice voice typing" and the two voice settings are there

### Requirement: The first-run guide has one practice screen

On the pad's first run, one practice screen SHALL follow the pad's keyboard setup guide,
on every way out of that guide, including when the person did not add the keyboard. It
SHALL be the only part of the first run that is about voice typing. It SHALL NOT appear
by itself for an account that had seen the setup guide before, nor when the person opens
the guide again, nor when voice typing is already switched off. An unanswered question
SHALL count as on. "Not now" before success, "Next" after it ("Done" when opened from a
menu), Escape and closing the window SHALL all leave it, without a confirmation, and
show the pad ready for typing. From the menus the same screen SHALL open in its start
state, and leaving it SHALL change nothing in the first run.

#### Scenario: First run

- **WHEN** the pad is opened for the first time on an account and its keyboard setup guide ends
- **THEN** the practice screen appears once, in the start state, with no microphone in use and no helper started

#### Scenario: Skipped

- **WHEN** the person chooses "Not now" without starting the microphone
- **THEN** the pad is ready, the helper has not been started, the screen does not appear by itself again, and the shortcut works as if they had practised

#### Scenario: Keyboard not added

- **WHEN** the person answered No to adding the keyboard, and then presses the microphone on the practice screen
- **THEN** practice works, and the success state says that the shortcut works with the NepType keyboard selected

#### Scenario: Pad started with Windows

- **WHEN** the pad was started in the notification area and is opened for the first time
- **THEN** the setup guide and then the practice screen appear at that moment, not at sign-in

#### Scenario: Switched off before the first run

- **WHEN** the person switches voice typing off in the tray menu and then opens the pad for the first time
- **THEN** the setup guide ends as it does today and no practice screen appears

#### Scenario: Updated from a version without voice typing

- **WHEN** an account that has seen the setup guide updates to the first version with voice typing
- **THEN** no screen appears by itself, and "Practice voice typing" is in the menus

### Requirement: Practice uses the helper, not the installed keyboard

On the practice screen the pad SHALL ask the helper to record and transcribe one phrase,
over the same pipe and with the same checks of the server as the text service. The pad
SHALL NOT open the microphone or load the voice library, the engine library or the
model. Practice SHALL work whether or not the NepType keyboard is added to the account
or selected. The pad SHALL give the transcript to its own typing engine with empty
surrounding text, Nepali + EN mode and the saved voice settings, whatever mode the pad
or the keyboard is in, and SHALL show the output unchanged, or the transcript itself when
the engine gives nothing. The helper SHALL accept a
practice only from a process whose program file is the installed `NepType.exe` and whose
window is in the foreground, and SHALL close the connection of any other program that
asks for one. For practice the helper SHALL open the microphone only after the model has
loaded, SHALL end after one phrase, and SHALL follow the same silence and length limits.
The indicator SHALL be shown while the microphone is open, as in any dictation, as one
line without partial text, and SHALL NOT cover the practice window when the work area
has room above or below it; otherwise it SHALL NOT cover the microphone control, the
text box or "Not now". Practice text SHALL be only on the screen and in memory: never in
the pad's draft, a learned spelling, the indicator's list of text not inserted, the
clipboard or a file, and gone when the screen closes or another try starts. This change
adds no other voice typing to the pad.

#### Scenario: Another program asks for a practice

- **WHEN** another program of the same user, or a copy of `NepType.exe` in another folder, sends a start request of the practice kind
- **THEN** the helper closes the connection and the microphone is not opened

#### Scenario: Another keyboard is selected

- **WHEN** the English (US) keyboard is selected and the person clicks the microphone and says "म आज office जान्छु"
- **THEN** the recognised text appears on the practice screen

#### Scenario: Something else is recognised

- **WHEN** the engine returns `म आज अफिस जान्छु`
- **THEN** the success state shows exactly that, and does not say it is wrong

#### Scenario: Pad in All Nepali

- **WHEN** the pad's mode is All Nepali and the person practises
- **THEN** the text is made in Nepali + EN and the pad's mode is unchanged

#### Scenario: Draft untouched

- **WHEN** the person practises, chooses Next and later reopens the pad
- **THEN** the draft and learned spellings are as they were before the practice, and no file holds the dictated text

#### Scenario: Screen locked during practice

- **WHEN** the Windows session is locked or disconnected during a practice
- **THEN** the practice is cancelled, no text is kept, and after unlocking the screen is in the start state

#### Scenario: Left while listening

- **WHEN** the person chooses "Not now", closes the window, switches to another app or the pad ends while practice is getting ready, listening or writing
- **THEN** the microphone turns off at once, the session is cancelled, and no text is inserted or shown anywhere

### Requirement: Practice screen states on Windows

The practice screen SHALL have the core's nine states, driven only by what the helper
reports to the pad: start; getting ready, from the press until capture has begun;
listening, only while speech is being captured, with a Stop control and level bars that
follow the microphone; writing, after the microphone is off; success; nothing heard;
microphone off; unavailable; and failed. When the first load is slow it SHALL stay in
getting ready, with the pad responsive and "Not now" working, and SHALL become
unavailable when the helper gives no answer in 5 seconds or the model has not loaded in
30 seconds. In unavailable the microphone control SHALL be off until the pad is started
again. The screen SHALL work by keyboard alone, SHALL announce each state to screen
readers, and SHALL follow the display scale and high contrast. The
window and the indicator together SHALL fit the work area of a 1366 x 768 screen at 150%
scale. The failed state SHALL name the cause, with its tip, when the helper reports one of
these: no microphone, microphone disconnected, microphone in use by another app, sound
system not reachable, not enough memory.

#### Scenario: Small screen at 150%

- **WHEN** practice is listening on a 1366 x 768 screen at 150% scale
- **THEN** the whole practice window and the whole indicator are above the taskbar and neither covers the other

#### Scenario: Slow first load

- **WHEN** the model takes 4 seconds to load after the first press
- **THEN** the screen shows "Getting ready…" and the microphone is not open, and shows "Listening. Click to stop." once capture has begun

#### Scenario: Pause ends the practice

- **WHEN** the person says one sentence and is silent for the shared phrase pause
- **THEN** the microphone turns off, the screen shows "Writing your words…" and then the text

#### Scenario: Nothing heard

- **WHEN** nothing is said for 8 seconds
- **THEN** the screen shows "We didn’t hear anything" with the computer tip, and the microphone control starts another try

#### Scenario: Microphone turned off in Windows

- **WHEN** "Let desktop apps access your microphone" is off and the person clicks the microphone
- **THEN** the screen shows "Microphone is off", says to turn on “Let desktop apps access your microphone”, and has a control that opens `ms-settings:privacy-microphone`, and "Not now" works

#### Scenario: Back from Windows settings

- **WHEN** the person returns to the pad from the Windows microphone page
- **THEN** the screen is in the start state, and the next press shows whether access is on

#### Scenario: Load fails

- **WHEN** Windows blocks `libcactus.dll` during the load
- **THEN** the screen shows "Voice typing isn’t available right now" and that typing works as usual, offers no other try, and "Not now" works

#### Scenario: Helper ends during practice

- **WHEN** the helper stops running while the screen shows listening or writing
- **THEN** the screen shows "That didn’t work" and the microphone control starts another try

#### Scenario: No microphone

- **WHEN** the PC has no capture device and the person clicks the microphone
- **THEN** the screen shows "No microphone found" and "Connect a microphone, then try again.", and the microphone control starts another try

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

### Requirement: Practice wording comes from the shared list

The texts of the practice screen and of "Practice voice typing" SHALL be the English
texts of the core's `shared/voice/strings.json`, with "PC" as the device word, "Click"
as the word for pressing, "Windows Settings" as the settings name, the shared list's
Windows text for the microphone switch, and "Press Ctrl+Shift+Alt+M while the NepType
keyboard is selected." as the way to start, in the menus too. The build check that
compares the Beta label SHALL compare these texts too. When the screen was opened from a
menu, "Done" SHALL stand in place of "Next".

#### Scenario: Opened from a menu

- **WHEN** the person opens "Practice voice typing" from the More menu and practice gives text
- **THEN** the closing control reads "Done"

#### Scenario: Success state

- **WHEN** practice has given text
- **THEN** the screen shows "It works", "You just typed with your voice.", the text, "Try again", "Use it in any app" with the shortcut, and "Next", and nothing about Full Access

### Requirement: Voice typing is labelled Beta

NepType on Windows SHALL call voice typing "Beta" in every place where it introduces,
describes or switches it on: the question that turns it on, the practice screen, the
tray menu item, the line that names the shortcut, the note shown in English mode, the
preview text of an installer with voice typing, the Windows README section and the release notes. Any such
text written in Nepali SHALL use "बिटा". The label strings SHALL be the ones in the
core's shared file `shared/voice/strings.json`; a build check SHALL fail when the
Windows strings differ from it. The label SHALL stay until a later change removes it.

#### Scenario: Tray menu

- **WHEN** the tray menu is opened
- **THEN** the item reads "Voice typing (Beta)" and the dimmed line with the shortcut stands directly under it

#### Scenario: Question on first use

- **WHEN** the indicator asks whether to turn voice typing on
- **THEN** its text contains "Beta"

#### Scenario: Nepali text

- **WHEN** a Windows string that names voice typing is written in Nepali
- **THEN** it contains "बिटा"

#### Scenario: Strings drift from the shared file

- **WHEN** the Beta label in the Windows strings differs from the one in `shared/voice/strings.json`
- **THEN** the build check fails

### Requirement: Recording indicator

The helper SHALL show the indicator from before the microphone is opened until after it
is closed, so the microphone is never open without it. The indicator SHALL be a top-most
window that does not take keyboard focus, placed near the caret rectangle the text
service sent and kept fully inside that monitor's work area. It SHALL show which state
it is in (listening, finishing), SHALL show the partial text the voice library reports
for the phrase being spoken, and SHALL have Stop and Cancel controls that work by mouse
without moving focus out of the app. Partial text SHALL appear only in the indicator,
never in the document. After each insertion the text service SHALL tell the helper the
caret rectangle and, when the transcript choice is showing, that window's rectangle; the
indicator SHALL move off the caret line and SHALL NOT cover the transcript choice. Its
states SHALL be exposed to screen readers. It SHALL follow the monitor's scale and the
Windows high-contrast setting.

#### Scenario: Focus stays in the app

- **WHEN** the indicator appears and the person clicks its Stop control
- **THEN** the app's window stays active, its caret stays where it was, and the text is inserted there

#### Scenario: Document unchanged while a phrase is spoken

- **WHEN** the person is speaking the first phrase and the indicator shows partial text
- **THEN** the document, its selection and its undo history are as they were before the shortcut was pressed

#### Scenario: Indicator follows a long dictation

- **WHEN** inserted phrases move the caret onto the line the indicator covers
- **THEN** the indicator moves so the caret line and the transcript choice are visible

#### Scenario: Indicator outlives a hung app

- **WHEN** the host app stops responding while the helper is listening
- **THEN** the indicator stays visible until the microphone is closed

#### Scenario: Caret near a screen edge

- **WHEN** dictation starts with the caret in the bottom-right corner of a monitor at 200% scale
- **THEN** the whole indicator is inside that monitor's work area and does not cover the caret line

#### Scenario: Screen reader

- **WHEN** Narrator is on and dictation starts and then stops
- **THEN** Narrator announces that NepType is listening and then that it stopped

### Requirement: Microphone capture

The helper SHALL capture from the Windows default capture device in shared mode, as mono
16-bit PCM at 16000 Hz converted by Windows, and SHALL feed it to the voice library in
chunks of 20 ms to 1 s. It SHALL NOT turn the device's audio processing on or off. It
SHALL open the device when a dictation starts and close it when the dictation's
microphone turns off. Audio captured while the model is still loading SHALL be held in
memory, up to 30 seconds, and fed once the model has loaded, not dropped (a practice
opens the microphone only after the load); when the load fails, that audio SHALL be
discarded at once, unheard and untranscribed. The microphone SHALL NOT be opened at all
when the helper already knows voice typing cannot work: the voice library is missing,
has another interface version or reports itself unsupported, a voice file is missing, or
an earlier load failed. When the device is removed or changes during dictation, the
helper SHALL stop capturing and transcribe what it has. When the Windows session is
locked or disconnected during dictation, the helper SHALL stop capturing at once, SHALL
send no further phrase to the text service, and SHALL show the text not yet inserted as
not inserted; a practice is cancelled instead. When there is no capture device, or the
microphone is in use by an app that holds it alone, or the Windows audio service does
not run, or memory is too low, it SHALL record nothing and show the shared text for that
cause, such as "No microphone found".

#### Scenario: Speaking before the model has loaded

- **WHEN** the helper has just started and the person speaks during the seconds the model takes to load
- **THEN** the words spoken in that time are in the inserted text

#### Scenario: Model still not loaded after 30 seconds

- **WHEN** the model has not finished loading 30 seconds after capture began
- **THEN** capture stops, nothing is inserted, and the indicator shows "Voice typing is not available"

#### Scenario: Microphone unplugged

- **WHEN** a USB microphone is unplugged while the helper is listening
- **THEN** capture stops, the words spoken before that are transcribed and inserted, and the indicator shows that the microphone was disconnected

#### Scenario: Screen locked while listening

- **WHEN** the person presses Win+L while the helper is listening
- **THEN** the microphone is closed at once, no phrase is sent to the text service after the lock, and after unlocking nothing more has been inserted and the indicator shows the text not yet inserted as not inserted

#### Scenario: No microphone

- **WHEN** the shortcut is pressed on a PC with no capture device
- **THEN** nothing is recorded and the indicator shows "No microphone found"

#### Scenario: Microphone released

- **WHEN** the microphone has turned off
- **THEN** Windows no longer lists NepType as using the microphone

### Requirement: Dictation continues phrase by phrase

The helper SHALL build a dictation from sessions of the voice library as the core
defines: when the library reports the end of a phrase (the pause after speech), the
helper SHALL ask for that session's text, send it as the next phrase, and start a new
session at once with the microphone still open. Sessions SHALL run strictly one after
another: a session is finished and destroyed before the next one starts. Audio captured
between asking for one phrase's text and the start of the next session SHALL be fed to
the next session, not dropped. The pause length, the length limit and what counts as
speech are the core's; this change adds none. Phrases SHALL be inserted in the order
they were spoken. When the microphone turns off while audio is still queued, the helper
SHALL run further sessions until the queue is empty, and only then report the end of the
dictation. It SHALL drop the queue only on a cancel, or when a session finishes as
`no_speech`, `limit` or `error`. A practice, which is one phrase, drops what follows it.

#### Scenario: Two phrases with a pause

- **WHEN** the person says "म घर जान्छु", pauses until the library reports the end of the phrase, and then says "भोलि भेटौँला"
- **THEN** the first phrase is inserted while the microphone stays open, the second is inserted after it, and no key was pressed in between

#### Scenario: Speech during transcription is kept

- **WHEN** the person starts the next phrase while the text of the previous one is still being produced
- **THEN** the words spoken in that time are in the next phrase's text

#### Scenario: Stop while the previous phrase is being produced

- **WHEN** the person begins phrase 2 while the text of phrase 1 is still being produced, and presses the shortcut before that text is ready
- **THEN** phrase 1 and then phrase 2 are inserted, and only then does the dictation end

#### Scenario: Stop while speaking

- **WHEN** the person presses the shortcut in the middle of a phrase
- **THEN** the microphone is closed at once and the words spoken up to the press are inserted

#### Scenario: Order kept

- **WHEN** the text of phrase 2 is ready before phrase 1 has been inserted
- **THEN** phrase 1 is inserted first and phrase 2 after it

### Requirement: The microphone always turns itself off

The helper SHALL turn the microphone off, start no new session except for audio already
queued, and close the listening state of the indicator in each of these cases: the
person presses the shortcut again or the indicator's Stop, or cancels; a session has
been fed 8 seconds of audio and the library's feed state stayed "waiting for speech"
throughout (the helper counts this); a session finishes as `no_speech`, `limit` or
`error`; a session's text has not come 15 seconds, or a quarter of the phrase's length if that is
longer, after it was asked for, which counts as `error`; a dictation's first session has
not begun 30 seconds after its capture began, which counts as `error`; the opened microphone gives no audio for 3 seconds, which counts as a lost
device; focus leaves the field or app; the selection changes other than by NepType's
own edits; a key that types a character is pressed; a phrase could not be inserted; the
Windows session is locked or disconnected; the capture device is lost; a session cannot
be started or fed; voice typing is switched off; and in any case 5 minutes after capture
began. The text of a session that finished as `limit` SHALL be inserted before the
dictation ends. Text already asked for, and the text of audio still queued, when the
microphone turns off for any reason other than a cancel or an `error` SHALL still be inserted or shown
as not inserted, never dropped silently.

#### Scenario: Silence turns the microphone off

- **WHEN** a phrase has been inserted and the person then says nothing for 8 seconds
- **THEN** the microphone is closed without a key press, the indicator closes, and the inserted phrase stays

#### Scenario: Nothing heard at all

- **WHEN** the shortcut is pressed and the person says nothing for 8 seconds
- **THEN** the microphone is closed, nothing is inserted, and the indicator shows "Nothing heard"

#### Scenario: Length limit of a phrase

- **WHEN** the library reports that a phrase reached its length limit while the person keeps speaking
- **THEN** the text of that phrase is inserted, the microphone is closed, no new session starts, and the indicator says that the limit was reached

#### Scenario: A session with too little speech

- **WHEN** a session ends its phrase and the library's result for it is `no_speech`
- **THEN** nothing is inserted for it and the microphone is closed

#### Scenario: An error in a later session

- **WHEN** phrase 1 was inserted and the session for phrase 2 finishes as `error`
- **THEN** the microphone is closed, phrase 1 stays, and the indicator shows "Voice typing is not available" with the error code

#### Scenario: Text that never comes

- **WHEN** phrase 1 was inserted and the voice library has not returned phrase 2 after 15 seconds
- **THEN** the microphone is closed, phrase 1 stays, the indicator shows "Voice typing is not available", and until the library has returned a new press opens no microphone and shows "Voice typing is still stopping. Try again in a moment."

#### Scenario: Microphone gives nothing

- **WHEN** the microphone was opened and delivers no audio at all for 3 seconds
- **THEN** it is closed and the indicator shows that the microphone was disconnected

#### Scenario: A session cannot start

- **WHEN** phrase 1 was sent and the voice library refuses the next `session_start`, or refuses a `feed`
- **THEN** the microphone is closed, phrase 1 is still inserted, and the indicator shows "Voice typing is not available" with the error code

#### Scenario: Five minutes

- **WHEN** the microphone has been on for 5 minutes and the person is still speaking
- **THEN** the microphone is closed, the words spoken up to then are inserted, and the indicator says that voice typing stopped after 5 minutes

#### Scenario: A noisy room

- **WHEN** the helper's test program is fed steady noise that the library takes for speech
- **THEN** the microphone is closed no later than 5 minutes after capture began

### Requirement: Windows microphone privacy setting

When Windows denies desktop apps access to the microphone, the helper SHALL record
nothing, SHALL show the shared texts "Microphone is off" and "To use voice typing, turn on
“Let desktop apps access your microphone” in Windows Settings." with a control that opens
the Windows microphone privacy page, and SHALL NOT retry by itself.
NepType SHALL NOT change the setting. Typing SHALL be unaffected.

#### Scenario: Access turned off

- **WHEN** "Let desktop apps access your microphone" is off and the shortcut is pressed
- **THEN** no text is inserted, the indicator shows the message and an "Open microphone settings" control, and choosing it opens `ms-settings:privacy-microphone`

#### Scenario: Access turned back on

- **WHEN** the person turns the setting on and presses the shortcut again
- **THEN** dictation works without restarting the app or the helper

### Requirement: Audio and text stay in memory on this PC

The helper SHALL keep captured audio and transcribed text in memory only and SHALL
discard a phrase's audio when its text has been produced, and its text when it was
inserted or dismissed.
Neither the helper nor the text service SHALL write audio or transcribed text to a
file, the registry, a log, the event log or a crash report, and neither SHALL put them
on the clipboard by itself: the only clipboard write is the indicator's Copy control,
pressed
by the person, for text that was not inserted. The helper SHALL be kept out of Windows
Error Reporting, so a crash of the helper leaves no dump and sends no report. A crash of
the app the person types in is outside NepType's control; the text service SHALL hold no
audio there and SHALL drop each phrase's text once it was answered. The Windows
keyboard has no analytics today; this change SHALL add none, so the Windows keyboard and
the helper SHALL send no event for voice typing, including the core's
`voice_dictation` event. `NepTypeVoice.exe` and the
voice library files beside it SHALL import no networking library. The shipped helper
SHALL accept audio only from the microphone.

#### Scenario: No files appear

- **WHEN** a person dictates five times and file activity of the helper and the host app is recorded
- **THEN** no file is created or written by the dictation other than the saved voice settings in the account's registry settings

#### Scenario: Helper crash

- **WHEN** a test build of the helper crashes while audio and a transcript are in its memory, with Windows Error Reporting at its defaults
- **THEN** Windows stores no dump and no report for the helper

#### Scenario: Clipboard untouched

- **WHEN** the clipboard holds `नमस्ते` and the person dictates, including a dictation whose text is not inserted and is closed without pressing Copy
- **THEN** the clipboard still holds `नमस्ते`

#### Scenario: No network code

- **WHEN** the import tables of `NepTypeVoice.exe` and of the voice library files beside it are read
- **THEN** none of them imports `ws2_32`, `wsock32`, `winhttp`, `wininet`, `urlmon`, `iphlpapi`, `dnsapi`, `webio` or `mswsock`

#### Scenario: No audio file input

- **WHEN** the shipped helper is started with any command-line arguments or environment variables
- **THEN** it has no mode that reads audio from a file or from another process

### Requirement: Each phrase is inserted through TSF like a typed word

The text service SHALL insert each phrase in one TSF edit session of its own, on the
context where the dictation was started, by starting its own composition at the
selection, writing the text and ending the composition, as a typed word is written: the
text replaces the current selection or goes in at the caret, no composition stays open,
and the caret ends right after the inserted text. Inside that edit session it SHALL read
the text before the start of the selection and after its end as they are then (the same
place when nothing is selected), or use empty surrounding text when the app does not
share its text, and SHALL insert exactly the output of the
core's engine call for the phrase's transcript, that text, the mode the dictation was
started in and the saved voice settings; this change adds no text rule of its own,
including for the space between phrases. When that call gives nothing for a transcript that
is not blank, the text service SHALL insert the transcript itself. The text service SHALL NOT use the clipboard,
simulated key presses or window messages to insert text. Each phrase SHALL be one step
for the host's undo wherever a picked word is one step.

#### Scenario: Insert at the caret

- **WHEN** the document is `आज ` with the caret at the end and the engine's output for the transcript is `म अफिस जान्छु`
- **THEN** the document becomes `आज म अफिस जान्छु` with the caret at the end, and no composition is open

#### Scenario: Engine gives no result

- **WHEN** the engine's voice call returns nothing for the transcript `म भोलि आउँछु`
- **THEN** `म भोलि आउँछु` is inserted and no transcript choice is shown

#### Scenario: Replace a selection

- **WHEN** the word `घर` is selected in `म घर जान्छु` and the transcript is `अफिस`
- **THEN** the engine is given `म ` as the text before and ` जान्छु` as the text after, and the document becomes `म अफिस जान्छु` with one space on each side of `अफिस` and the caret right after it

#### Scenario: Second phrase sees the first

- **WHEN** the first phrase has been inserted and the second phrase's text arrives
- **THEN** the engine is given the text around the caret as it is then, which includes the first phrase, and its output is inserted unchanged

#### Scenario: Caret moved while speaking

- **WHEN** the person clicks elsewhere in the same field while speaking
- **THEN** the microphone is closed, the document is unchanged, and the indicator shows the phrase in progress as not inserted, with Copy

#### Scenario: NepType's own edits do not end a dictation

- **WHEN** a phrase is inserted, or replaced through the transcript choice, while the microphone is on
- **THEN** listening continues

#### Scenario: Undo one phrase at a time

- **WHEN** two phrases have been inserted in Notepad or Word and the person presses Ctrl+Z once and then again
- **THEN** the first undo removes the second phrase and nothing else, the second undo removes the first phrase, and redo puts each back

#### Scenario: One edit session per phrase

- **WHEN** the text service inserts two phrases into the test text store
- **THEN** the store sees exactly two read-write edit sessions, one per phrase, after which it holds both texts, the selection is collapsed right after the second, and no composition is open

#### Scenario: App does not share its text

- **WHEN** the app does not let the text service read around the caret
- **THEN** the engine is called with empty surrounding text and its output is inserted at the caret

### Requirement: The transcript as heard can be put back

The text service SHALL offer the transcript as heard right after the insertion of a
phrase whose text differs from it, when the engine returns the unchanged transcript as a
choice. The candidate window SHALL show two rows, the inserted text and the transcript,
each shortened with an ellipsis when too long to show. Up, Down, Ctrl+1 or Ctrl+2 SHALL
put the chosen row's text in place of the whole inserted phrase in one edit (nothing
changes when that row is already in the document), SHALL be consumed, SHALL leave the
choice open so the person can go back, and while the microphone is on SHALL NOT turn it
off. Escape SHALL close the choice, leave the text as it is and be consumed, so the app
never receives an Escape meant for the choice; while a dictation is active Escape
cancels the dictation as the key table says. Any other key, including a full stop, SHALL
close the choice, leave the text as it is and do what that key does otherwise. The
choice SHALL cover the last inserted phrase only: it SHALL close when the next phrase is
inserted and when the caret is no longer right after the whole inserted phrase. The
choice SHALL work for every text that could be inserted, up to 4,096 UTF-16 units. When
the engine returns no such choice, no window SHALL be shown.

#### Scenario: Put the transcript back

- **WHEN** the inserted text differs from the transcript, the choice is showing, and the person presses Ctrl+2
- **THEN** the inserted text is replaced by the transcript as heard, with the caret right after it

#### Scenario: Put back while still listening

- **WHEN** the microphone is on, the choice for the phrase just inserted is showing, and the person presses Down
- **THEN** that phrase is replaced by the transcript as heard and listening continues

#### Scenario: Escape closes the choice only

- **WHEN** no dictation is active, the choice is showing in a spreadsheet cell being edited, and the person presses Escape
- **THEN** the choice closes, the dictated text stays, and the app does not receive the Escape key

#### Scenario: Back to the first row

- **WHEN** the person pressed Ctrl+2 and then presses Ctrl+1
- **THEN** the phrase is again the text first inserted, the choice is still open, and the app received neither key

#### Scenario: Next phrase closes the choice

- **WHEN** the choice for phrase 1 is showing and phrase 2 is inserted
- **THEN** the choice for phrase 1 closes, phrase 1 stays as it is, and a choice is shown for phrase 2 only if its text differs from its transcript

#### Scenario: Long phrase

- **WHEN** the inserted text is 600 UTF-16 units long and the person presses Down
- **THEN** all 600 units are replaced by the transcript as heard

#### Scenario: Full stop after a dictation

- **WHEN** no dictation is active, the choice is showing and the person types `.`
- **THEN** the choice closes, the whole inserted text stays, and the full stop is handled as it is after any Nepali word

#### Scenario: Keep typing

- **WHEN** no dictation is active, the choice is showing and the person types `k`
- **THEN** the choice closes, the inserted text stays, and `k` starts a Roman word

#### Scenario: Caret moved away

- **WHEN** the choice is showing and the person clicks elsewhere in the document
- **THEN** the choice closes and nothing is replaced

#### Scenario: Nothing to restore

- **WHEN** the engine's output equals the transcript
- **THEN** no choice is shown

### Requirement: Voice settings are passed to the engine as flags

The Windows keyboard SHALL save two voice settings per Windows account, both on until
the person turns them off: "English words in English" (the core's flag bit 0, value 1)
and "Numbers as digits" (the core's flag bit 1, value 2). Unless voice typing is
switched off, the tray menu SHALL show each as a checked item and change it; where a
label is shown in Nepali it SHALL be "अङ्ग्रेजी शब्द अङ्ग्रेजीमै" and "सङ्ख्या अङ्कमा".
The typing pad's More menu SHALL show the same two items. The text service SHALL also
pass, in flag bit 2 (value 4), the keyboard's effective "Nepali digits" choice for the
mode the dictation was started in, computed exactly as typing computes it: in Nepali + EN
and in All Nepali that mode's saved choice, or the engine's default for that mode when
nothing is saved; off in English. In flag bit 3 (value 8) it
SHALL pass the keyboard's "Space before ।" choice. The text service SHALL pass
all four bits to the engine call for every phrase and SHALL read the saved values when
a phrase is inserted, so a change applies to the next phrase in every app. What the bits
do to the text is the engine's; this change adds no rule.

#### Scenario: Defaults

- **WHEN** neither voice setting has ever been changed and a phrase is inserted in Nepali + EN
- **THEN** the engine call receives flags value 3

#### Scenario: Nepali digits never set

- **WHEN** "Nepali digits" has never been saved, both voice settings are on, and a phrase is inserted in All Nepali
- **THEN** bit 2 equals the engine's default for All Nepali, the value typing uses at that moment

#### Scenario: English words turned off

- **WHEN** the person unchecks "English words in English" and dictates again in an app that was already open
- **THEN** the engine call's flags have bit 0 clear and bit 1 set

#### Scenario: Numbers turned off

- **WHEN** only "Numbers as digits" is unchecked
- **THEN** the engine call's flags have bit 1 clear and bit 0 set

#### Scenario: Nepali digits on

- **WHEN** the keyboard's "Nepali digits" setting is on for All Nepali, both voice settings are on, and a phrase is inserted in All Nepali
- **THEN** the engine call receives flags value 7

#### Scenario: Nepali digits on in Nepali + EN

- **WHEN** the keyboard's "Nepali digits" setting is on for Nepali + EN, both voice settings are on, and a phrase is inserted in Nepali + EN
- **THEN** the engine call receives flags value 7

#### Scenario: Space before the purnabiram

- **WHEN** "Space before ।" and both voice settings are on, and a phrase is inserted in Nepali + EN
- **THEN** the engine call receives flags value 11

### Requirement: Text that cannot be inserted is shown, never misplaced

The text service SHALL insert a phrase only when the context where the dictation was
started is still the top context of the focused document, the selection there has not
changed since the dictation started except by NepType's own edits, conversion is still
allowed there, no Roman word is open there, the text to insert and the selection it
replaces are each at most 4,096 UTF-16 units, and the edit runs within 5 seconds of the
phrase reaching the text service; that time SHALL be checked inside the edit session, so
an app that was not responding cannot insert a phrase late. Otherwise it SHALL insert
nothing anywhere, then or later, the microphone SHALL turn off, and the indicator SHALL
show that phrase and every later phrase of the dictation, each on its own line and
marked as not inserted, with Copy and Close controls, until the person closes it. A new
dictation SHALL NOT remove those lines: they stay, with Copy, beside the new dictation's
listening state. The helper SHALL wait 10 seconds for the answer to a phrase, longer
than the text service's limit, so a phrase is never both inserted and shown as not
inserted. When an insertion fails after the text service has begun to change the
document, it SHALL end its composition and recover that field as it does after a failed
typing edit. A selection change NepType did not make SHALL end the dictation as soon as
TSF reports it, because in a host that keeps one TSF context for several fields it is
the only sign that the person moved to another field. Copy SHALL put the shown lines on
the clipboard, only when the person presses it, and SHALL NOT move focus out of the app.
The text SHALL then be discarded. Phrases inserted before SHALL stay. When the host app
closes or the pipe breaks before the text service confirms an insertion, the indicator
SHALL show the text the same way. A failed insertion SHALL NOT stop typing from working
in that field.

#### Scenario: Focus moved to another app

- **WHEN** the person starts dictation in Notepad, speaks, and switches to a browser before the text arrives
- **THEN** capture stops, nothing is inserted in either app, and the indicator shows the text as not inserted

#### Scenario: App refuses the edit

- **WHEN** the app denies the edit session for the insertion
- **THEN** the document is unchanged, the microphone is closed, the indicator shows the text as not inserted, and a word typed next in that field converts as usual

#### Scenario: Later phrase fails

- **WHEN** phrase 1 was inserted and the app denies the edit for phrase 2 while the person is speaking phrase 3
- **THEN** phrase 1 stays in the document, the microphone is closed, and the indicator shows phrases 2 and 3 on separate lines as not inserted

#### Scenario: App grants the edit too late

- **WHEN** the app has not run the edit session 5 seconds after the request and runs it later
- **THEN** nothing is written by the late session and the indicator shows the text as not inserted

#### Scenario: App stops responding and wakes later

- **WHEN** a phrase reaches the text service, the app does not respond for 11 seconds and then handles its waiting work
- **THEN** nothing is inserted when it wakes, and the indicator shows the text as not inserted exactly once

#### Scenario: Selection too long to replace

- **WHEN** more than 4,096 UTF-16 units are selected and a phrase arrives
- **THEN** the selected text is unchanged, no composition stays open, and the indicator shows the phrase as not inserted

#### Scenario: Another field that shares the context

- **WHEN** an app keeps one TSF context for two fields and the person clicks from the first into the second while speaking, and the app reports the new selection
- **THEN** the microphone is closed, the phrase is inserted in neither field, and the indicator shows it as not inserted

#### Scenario: Another field of the same window

- **WHEN** dictation was started in one field, the person moves to another field of the same window that has its own TSF context, and the phrase then arrives
- **THEN** the phrase is inserted in neither field and the indicator shows it as not inserted

#### Scenario: Not-inserted text survives the next dictation

- **WHEN** the indicator shows `म अफिस जान्छु` as not inserted and the person presses the shortcut again
- **THEN** the new dictation starts listening and the line `म अफिस जान्छु` is still shown with Copy until the person closes it

#### Scenario: Text too long for one edit

- **WHEN** the text to insert is longer than 4,096 UTF-16 units
- **THEN** nothing is inserted and the indicator shows the text as not inserted

#### Scenario: Copy

- **WHEN** the indicator shows `म अफिस जान्छु` as not inserted and the person presses Copy
- **THEN** the clipboard holds `म अफिस जान्छु`, the app's window stays active, and the indicator stays until it is closed

#### Scenario: Close

- **WHEN** the person presses Close on text that was not inserted, without pressing Copy
- **THEN** the indicator closes, the text is no longer held in memory, and the clipboard is unchanged

### Requirement: Keys and requests in each dictation state

The text service SHALL claim every key that is not a modifier while a dictation is
active for a context, so that it sees them in every mode. A dictation is active from
the shortcut press until the microphone is off and the text service has answered for
the last phrase. It SHALL treat keys as this table says. A held shortcut or Escape SHALL act
once. A character key is a key that would type a character, in
any mode: the space bar, AltGr combinations that give a character and dead keys are
included; Enter, Tab, Backspace and other Ctrl combinations are not.

| State | Shortcut | Escape | Character key | Any other key |
| --- | --- | --- | --- | --- |
| Starting (helper not yet answering, at most 5 seconds; nothing is recorded yet) | ignored, consumed | cancels, consumed | cancels, then handled normally | cancels, then handled normally |
| Asking (first use) | ignored, consumed | same as Not now, consumed | same as Not now, then handled normally | Enter means Turn on and is consumed; any other key is the same as Not now, then handled normally |
| Listening (microphone on, also while an earlier phrase is being produced or inserted) | turns the microphone off and asks for the last phrase, consumed | cancels, consumed | turns the microphone off as the shortcut does, and is held | Up, Down, Ctrl+1 and Ctrl+2 act on a showing transcript choice and listening continues; otherwise turns the microphone off as the shortcut does, then handled normally |
| Finishing (microphone off, last phrase not yet inserted) | ignored, consumed | cancels, consumed; held characters are then entered | held after those already held | with no character held, handled normally; with characters held, Backspace removes the last one and is consumed, and any other key first enters the held characters, gives up the phrase and is then handled normally |
| No dictation active (also while the indicator shows a message or text that was not inserted) | starts a dictation, or passes to the app when voice typing is switched off or cannot run on this PC | closes a showing transcript choice and is consumed; otherwise handled normally | handled normally | Up, Down, Ctrl+1 and Ctrl+2 act on a showing transcript choice; otherwise handled normally |

Cancel SHALL turn the microphone off, discard the audio and text of every phrase not yet
inserted, and insert nothing more; phrases already inserted SHALL stay, each still one
undo step. A cancel before the first phrase is inserted SHALL leave the document,
selection and undo history as they were. A cancel while the voice library is producing a
phrase's text SHALL take effect at once: the helper SHALL cancel the session from
another thread and SHALL NOT wait for the text. While listening, the indicator SHALL say
how to finish (the shortcut or typing) and how to cancel (Escape). When the helper has
not answered 5 seconds after the shortcut press, the dictation SHALL end, keys SHALL be
handled normally again and the text service SHALL show "Voice typing is not available".
A change of focus away from the context SHALL turn the microphone off; the text service
SHALL decide this by comparing the focused document's top context with the dictation's
context, so that another document closing or a context being pushed elsewhere does not
end the dictation. A dictation started in another app while one is active SHALL end the
earlier one as a focus change does, and the new one SHALL begin capturing at once.

#### Scenario: Helper never answers

- **WHEN** the helper process starts but does not answer within 5 seconds of the shortcut press
- **THEN** the dictation ends, "Voice typing is not available" is shown, and the next letter typed is handled as usual

#### Scenario: An unrelated document closes

- **WHEN** the helper is listening and the app destroys another document that does not have focus
- **THEN** listening continues and the next phrase is inserted

#### Scenario: Escape cancels

- **WHEN** the person presses Escape while the helper is listening and nothing has been inserted yet
- **THEN** the indicator closes, nothing is inserted, the document and its undo history are unchanged, and the app does not receive the Escape key

#### Scenario: Escape after a phrase was inserted

- **WHEN** phrase 1 has been inserted and the person presses Escape while speaking phrase 2
- **THEN** the microphone is closed, phrase 2 is not inserted, and phrase 1 stays

#### Scenario: Escape while the last phrase is being produced

- **WHEN** the person has pressed the shortcut to stop and presses Escape before the last phrase's text is ready
- **THEN** the indicator closes within half a second and that phrase is never inserted

#### Scenario: Typing while speaking

- **WHEN** NepType is in Nepali + EN, the person says "म घर जान्छु" and types `ma` before that phrase is inserted
- **THEN** the microphone is closed at the first letter, the phrase is inserted, and `ma` is then an open Roman word after it with its suggestions, as if typed there

#### Scenario: An arrow key while listening

- **WHEN** no transcript choice is showing and the person presses the Left arrow while the helper is listening
- **THEN** the microphone is closed, the caret moves left, and the phrase in progress is shown as not inserted

#### Scenario: Shortcut while finishing

- **WHEN** the shortcut is pressed again before the last phrase has been inserted
- **THEN** nothing new starts and the phrase is still inserted

#### Scenario: Second app starts dictation

- **WHEN** dictation is listening in Notepad and the person switches to Word and presses the shortcut there
- **THEN** the Notepad dictation ends with its text not yet inserted shown as not inserted and kept on screen with Copy, and words spoken after the press are part of the Word dictation

### Requirement: Characters typed during a dictation are kept

The text service SHALL hold the characters typed from the first character key that ends
a dictation until the last phrase has been inserted, and SHALL then enter them after it
in the order they were typed, with the same result as typing them there at that moment.
A character that typing would leave to the app, such as any character in English mode, a
letter inside a link or email, a space with no open word, or a comma after a word, SHALL
be written into the document by the text service, because the app never received its
key. Held characters SHALL include the space and characters typed with AltGr or a dead
key, read with the keyboard layout and modifiers of the moment the key was pressed.
Until then the indicator or the text service's own note SHALL show them. When that
phrase ends without text, is cancelled, or is shown as not inserted, the held characters
SHALL be entered at once. The text service SHALL hold characters for at most 30 seconds
and at most 256 of them; at either limit it SHALL enter them and give up the phrase,
which is then shown as not inserted. When focus or the caret has left the place where
they were typed, the text service SHALL enter them at that place as typed Roman letters,
not where the caret is now. When the app refuses that edit, the text service SHALL show
the characters in its own note, so the person can see what was not entered. Held
characters SHALL NOT be sent to the helper, and SHALL be kept in memory only.

#### Scenario: Order of phrase and characters

- **WHEN** the person speaks, types `ghar` and a space while the phrase is being produced, and the phrase then arrives
- **THEN** the document holds the phrase first, and then the text that typing `ghar` and a space right after it gives

#### Scenario: Space and comma

- **WHEN** the person types `ghar, ma` with its comma and space while the phrase is being produced
- **THEN** after the phrase the document holds what typing `ghar, ma` there gives, with exactly one comma and one space

#### Scenario: English mode

- **WHEN** the person switches to English while the phrase is being produced and types `ok then`
- **THEN** after the phrase the document holds `ok then`, space included, unconverted

#### Scenario: AltGr and dead keys

- **WHEN** on a layout with AltGr and dead keys the person types `@` with AltGr and `é` with a dead key while the phrase is being produced
- **THEN** both characters are in the document after the phrase, in that order

#### Scenario: Letters inside a link

- **WHEN** held letters are entered where the caret touches a web address
- **THEN** they are in the address as typed

#### Scenario: Nothing was heard

- **WHEN** the person types `k` while listening and the session finishes as `no_speech`
- **THEN** no phrase is inserted and `k` starts a Roman word at the caret

#### Scenario: Phrase cannot be inserted

- **WHEN** `ma` is held and the app denies the edit for the phrase
- **THEN** the indicator shows the phrase as not inserted and `ma` is entered at the caret

#### Scenario: Escape with characters held

- **WHEN** `ma` is held and the person presses Escape
- **THEN** the phrase is never inserted, `ma` is entered at the caret, and the app does not receive the Escape key

#### Scenario: Enter with characters held

- **WHEN** `ma` is held in a chat box and the person presses Enter before the phrase arrives
- **THEN** `ma` is entered first, the phrase is shown as not inserted, and Enter is then handled as usual

#### Scenario: Focus leaves with characters held

- **WHEN** `ma` is held and the person switches to another app before the phrase arrives
- **THEN** `ma` is in the first app's field as Roman letters, nothing is entered in the other app, and the phrase is shown as not inserted

#### Scenario: Helper hangs with characters held

- **WHEN** `ma` is held and no phrase or end of dictation arrives for 30 seconds
- **THEN** `ma` is entered at the caret, typing works as usual, and a phrase that arrives later is not inserted

### Requirement: 32-bit host apps

The 32-bit text service SHALL offer the same voice typing as the 64-bit one by talking
to the same 64-bit helper, and SHALL get the text to insert from its own 32-bit typing
engine. It SHALL NOT need a 32-bit voice library or model, and none SHALL be installed,
not even the core's stub library, because the text service never calls the voice
library. The core's stub is therefore unused on Windows.

#### Scenario: Dictation in a 32-bit app

- **WHEN** a person dictates into a 32-bit app such as 32-bit Word
- **THEN** the 64-bit helper records and transcribes, and the text is inserted in the 32-bit app

#### Scenario: Both kinds of app share one helper

- **WHEN** a person dictates in a 64-bit app and then in a 32-bit app
- **THEN** one helper process served both

#### Scenario: Nothing 32-bit is added

- **WHEN** the installed version folder is listed
- **THEN** it holds no 32-bit voice library

### Requirement: Where voice typing is off

Voice typing SHALL be off, with nothing recorded and no request sent to the helper,
wherever the text service does not convert typing today: password, PIN, URL, email,
number, telephone and private input scopes, read-only and disabled fields, console
windows, and the Windows secure desktop. In those places the shortcut SHALL pass to the
app untouched. Voice typing SHALL also be off in apps running at high integrity or
above (run as administrator), in AppContainer apps and in apps below medium integrity;
there, unless voice typing is switched off, the shortcut SHALL be consumed and the text
service SHALL show "Voice typing is
not available in this app". The same field check SHALL be made again before each
phrase is inserted.

What the text service can know about a field is what TSF gives it: the context's
read-only and disabled state, the focused window's class and password style, and the
input scopes the app declares for the caret position. Voice typing SHALL be on only
when every declared input scope is a prose or name scope (default, text, chat, search,
personal name), which is the rule typing conversion uses. When the app declares no
input scope at all, the text service cannot tell the field's kind; it SHALL then treat
the field as ordinary text, as typing does, unless the window has the password style or
is a console. Windows has no input scope for one-time codes, and a web page's code or
number field can reach the text service as plain text or with no scope; such a field
cannot be told from ordinary text and gets voice typing as it gets typing conversion.
The core allows this for desktop input methods because dictation starts only from a
deliberate action: on Windows, only from the shortcut, never by itself.

#### Scenario: Password field

- **WHEN** the caret is in a password field and the shortcut is pressed
- **THEN** no helper is started or contacted, nothing is recorded, and the app receives the key

#### Scenario: Number or PIN field

- **WHEN** the caret is in a field whose app declares a number, digits or PIN input scope
- **THEN** nothing is recorded and the app receives the key

#### Scenario: App declares no input scope

- **WHEN** the caret is in a text field of an app that declares no input scope, and the window is neither a password control nor a console
- **THEN** voice typing is offered there, as typing conversion is

#### Scenario: Secure desktop

- **WHEN** the Windows sign-in or UAC secure desktop is showing
- **THEN** the text service is not active there and voice typing cannot be started

#### Scenario: App run as administrator

- **WHEN** the shortcut is pressed in an app that was started with "Run as administrator"
- **THEN** no helper is started or contacted, nothing is recorded, and "Voice typing is not available in this app" is shown near the caret

#### Scenario: AppContainer app

- **WHEN** the shortcut is pressed in a Store app that runs in an AppContainer
- **THEN** nothing is recorded and "Voice typing is not available in this app" is shown

#### Scenario: Field changes before the text arrives

- **WHEN** dictation was started in a text field and the app turns that field read-only before the phrase text arrives
- **THEN** nothing is inserted and the indicator shows the text as not inserted

### Requirement: Supported architectures

Voice typing SHALL be provided on native x64 Windows 10 and 11, for 64-bit and 32-bit
host apps. The helper and both voice library files SHALL be x64. ARM64 Windows stays
unsupported, as the keyboard itself is, and 32-bit Windows stays unsupported, as the
installer itself is; no voice file for either is installed. When the PC's processor
lacks an instruction set the voice library needs, the text
service SHALL leave the shortcut to the app, in every mode, and start nothing, since the
menus then hold no switch that could release it. A helper that is started there all the
same SHALL NOT crash: it SHALL record nothing and answer that voice typing is not
supported on this PC.

#### Scenario: ARM64 PC

- **WHEN** the installer is run on ARM64 Windows
- **THEN** it refuses as it does today, and no voice files are installed

#### Scenario: Unsupported processor

- **WHEN** the shortcut is pressed on an x64 processor that lacks an instruction set the voice library requires
- **THEN** the app receives the key, no helper is started, and typing works as usual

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

### Requirement: The engine is reached only through the voice library

The helper, built with the project's Visual C++ toolchain, SHALL load only
`neptype_voice.dll`, by full path from its own folder, never through the DLL search
path, and SHALL call it only through the core's C interface
(`shared/include/neptype_voice.h`), after checking its interface version. Before
loading the model it SHALL give the voice library the full path of `libcactus.dll` in
its own folder with `neptype_voice_set_runtime_library`. No NepType program, the helper
included, SHALL load `libcactus.dll` itself, import it, or link against it; the voice
library opens it during the model load, after checking that it is the pinned file. No
object code of the Cactus engine SHALL be linked into any NepType program, no Windows
source SHALL include `cactus.h`, and the text service SHALL load neither file. Strings
the library returns SHALL be freed only by the library's own function. The helper SHALL
load the model only from `voice-model.bin` in its own folder.

#### Scenario: Voice library loaded from the helper's folder only

- **WHEN** a file named `neptype_voice.dll` is placed in the current directory and in a folder on `PATH`, and the helper starts
- **THEN** the helper loads the copy in its own folder and not a planted one

#### Scenario: Engine library is named by full path

- **WHEN** the helper prepares voice typing
- **THEN** the path it gives the voice library is absolute, points into the helper's own folder, and the helper's process has not loaded `libcactus.dll` before the model load

#### Scenario: No program imports the engine library

- **WHEN** the import tables of `NepTypeVoice.exe`, `neptype_voice.dll`, the text service and the other installed NepType programs are read
- **THEN** none of them names `libcactus.dll`

#### Scenario: Interface version differs

- **WHEN** the library beside the helper reports an interface version the helper was not built for
- **THEN** the helper calls nothing else in it, records nothing, and the indicator shows "Voice typing is not available"

### Requirement: A voice library that cannot load never affects typing

Voice typing SHALL be unavailable, with the helper still running, nothing transcribed
or inserted, any audio captured while the model was loading discarded, and typing
unaffected, when `neptype_voice.dll` is missing or cannot be loaded, when the
voice library reports itself unsupported, when `voice-model.bin` is missing, when
`neptype_voice_set_runtime_library` fails, or when the model load fails for any reason,
including a `libcactus.dll` that is missing, is not the pinned file or is refused by
Windows. The indicator SHALL then show "Voice typing is not available" with the voice
library's error code. After a failed load the helper SHALL NOT try again in the same
process: every later press SHALL show the same message until the helper has exited and
been started again.

#### Scenario: Engine library missing

- **WHEN** `libcactus.dll` is absent from the helper's folder, a file of that name is on `PATH`, and the shortcut is pressed
- **THEN** the file on `PATH` is not loaded, nothing is recorded, the indicator shows "Voice typing is not available" with error code -8, and a word typed next converts as usual

#### Scenario: Engine library replaced

- **WHEN** `libcactus.dll` in the helper's folder has been replaced by a different file
- **THEN** the voice library refuses it, the replaced file is not opened as code, the audio captured during the load is discarded, and the indicator shows "Voice typing is not available" with error code -8

#### Scenario: Engine library blocked by Windows

- **WHEN** Windows refuses to load `libcactus.dll` (for example a policy that blocks unsigned libraries)
- **THEN** the helper does not crash, transcribes nothing, discards the audio captured during the load, and the indicator shows "Voice typing is not available"

#### Scenario: No retry after a failed load

- **WHEN** the model load has failed and the shortcut is pressed again before the helper has exited
- **THEN** the load is not tried again, the microphone is not opened, and the same message is shown

#### Scenario: Voice library or model missing

- **WHEN** `neptype_voice.dll` or `voice-model.bin` is missing from the helper's folder
- **THEN** the helper records nothing and the indicator shows "Voice typing is not available"

### Requirement: The model is identified only by the library

The helper SHALL get the model's identity only from `neptype_voice_model_id()` and
SHALL show it as small text in the question that turns voice typing on and beside every
"not available" and "not supported" message of the indicator, together with the voice
library's error code when there is one, so a bug report can quote them. Neither SHALL
be sent anywhere.

#### Scenario: Shown for a bug report

- **WHEN** the indicator asks whether to turn voice typing on
- **THEN** it shows the string the voice library returns as the model's identity

### Requirement: Budgets on Windows

The core's budgets SHALL be the targets for voice typing on Windows: the helper's
memory while a session runs is at most 100 MB above its memory before the model is
loaded, the model loads in at most 4 seconds, and the text of 15 seconds of speech is
ready at most 1.5 seconds after it is asked for. They SHALL be reported as unverified
until they have been measured on a real Windows PC. Numbers from the project's GitHub
Windows runner, a virtual machine, SHALL be recorded but SHALL NOT be reported as
meeting a budget. Voice typing MAY be released as Beta without that measurement, and
the release notes SHALL then say that speed and memory were not measured on real
hardware. The core's size budget SHALL hold in every package with voice typing: `neptype_voice.dll` and
`libcactus.dll` together are at most 6 MB, which `package.ps1` SHALL check.
`NepTypeVoice.exe` does not count in it; `package.ps1` SHALL record its size separately
in `package.json`.

#### Scenario: Released without a measured PC

- **WHEN** a Windows release includes voice typing and no measurement on a real PC is recorded
- **THEN** its release notes say that speed and memory were not measured on real hardware, and the budgets are listed as unverified

#### Scenario: Runner numbers

- **WHEN** the GitHub Windows runner records load time, time to text and memory within the budgets
- **THEN** the pull request lists them as runner numbers and the budgets stay unverified

#### Scenario: Size budget

- **WHEN** a package is built with voice library files larger than 6 MB together
- **THEN** `package.ps1` fails, and in any other package with voice typing `package.json` holds the helper's size on its own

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

