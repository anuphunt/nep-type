# android-voice-typing Specification

## Purpose

Defines voice typing in the NepType Android system keyboard: the mic key, the voice
panel, the microphone permission flow, capture and hand-off to the shared voice library,
where voice typing is unavailable, how the model ships, and the privacy statements.

The model, the runtime, the shared voice library and its C ABI, silence gating, text
post-processing, insertion rules and the cross-platform privacy rules belong to the
parent change `voice-typing-core`; its design has a "Platform contract" section that
this spec builds on. "The voice library" is that change's `neptype_voice` library,
"feed state", "partial text" and "finish status" are the values its C ABI returns, and
"the engine's voice text call" is its `neptype_engine_voice_text`. A "phrase" is one
voice library session: speech up to the pause that ends it. A "dictation" is everything
from the tap that turns the microphone on to the moment it turns off, and may hold many
phrases. This spec never names the model, its size or its hash; "the model" is whatever
file the parent change stages. The typing pad inside the app gets no voice typing in this
change, so the parent's composer actions for typing pads are not used here.
## Requirements
### Requirement: Mic key in the top bar

In normal fields the top bar SHALL show a mic key at its far right end whenever voice
typing is available, both when the bar is idle and while suggestions show, including
while a word is being composed. The key SHALL be a slot of its own, 44dp wide, ending at
the bar's right inset, the full height of the bar for touch and accessibility, with a mic
icon drawn inside it. While voice typing stays available the slot SHALL NOT move, change
width or be left out when the bar's content changes.

While the mic key is shown, the right action area of `android-keyboard-top-bar` (the gear,
the suggestions arrow, or its empty reserved space) SHALL sit directly left of the mic
slot, with the content and rules that change gives it. While the mic key is hidden, the
right action area SHALL be at the far right end and the bar SHALL look exactly as it does
without this change, with no empty space where the key would be. The mic key SHALL NOT be
shown in literal fields or in `EN` mode.

#### Scenario: Idle bar shows the mic key

- **WHEN** a normal text field is focused, voice typing is available and the content area is empty
- **THEN** the bar shows, from left to right, the mode chip, the settings control and the mic key at the far right end

#### Scenario: Mic key stays put while a word is typed

- **WHEN** the user types a word letter by letter, suggestions appear, and the user finishes the word with Space
- **THEN** the mic key is shown with the same bounds before, during and after, and directly left of it is the gear, then the suggestions arrow or an empty reserved space, then the gear or the suggestions arrow as the new content calls for

#### Scenario: Mic key stays put beside other content

- **WHEN** the content area shows a paste chip, full-stop choices, caret-word alternatives, a pending correction, English suggestions for the word at the caret, a restore chip or an emoji-only suggestion
- **THEN** the mic key has the same bounds as on the idle bar

#### Scenario: All-suggestions panel open

- **WHEN** the all-suggestions panel is open under the bar
- **THEN** the mic key keeps its place and the arrow that closes the panel is directly left of it

#### Scenario: Literal field has no mic key

- **WHEN** a password, email, URL, number or other literal field is focused
- **THEN** the bar shows the static `English` label, and in an email or link field the saved shortcuts, with no mic key and no gear

#### Scenario: English mode has no mic key

- **WHEN** the user taps the mode chip until it shows `EN`
- **THEN** the mic key is not drawn, not tappable and not exposed to accessibility, the settings control or suggestions arrow is at the far right end, and the mic key returns to the far right end when the chip shows `ने+EN` or `ने`

#### Scenario: Voice typing off leaves today's bar

- **WHEN** the "Voice typing" setting is off, or voice typing is unavailable for another reason, in a normal field
- **THEN** every slot of the bar has the bounds it has without this change

#### Scenario: Tapping the mic key

- **WHEN** the user presses and releases on the mic key
- **THEN** the voice panel opens, and a press that is dragged off the key or cancelled does nothing

### Requirement: Other bar content makes room for the mic key

Suggestion cells, the emoji's trailing slot, the paste chip and the restore chip SHALL be
laid out between the mode chip and the right action area, whose left edge moves 44dp to
the left while the mic key is shown. When three words are shown and the trailing emoji
slot would make a word's cell narrower than 56dp, the emoji SHALL be left out for that
state. This rule SHALL apply only while the mic key is shown. When cells are still
narrower than that, they SHALL stay narrow and shorten their text as today; the mic key
SHALL NOT be left out. No two bar slots SHALL overlap.

#### Scenario: Three words and an emoji on a wide phone

- **WHEN** three words and an emoji are suggested on a bar wide enough for three cells of at least 56dp beside the emoji, the right action area and the mic key
- **THEN** the three words, the emoji, the right action area and the mic key are all shown without overlap

#### Scenario: Narrow phone leaves the emoji out

- **WHEN** three words and an emoji are suggested on a 360dp wide phone with the mic key shown
- **THEN** the three words, the suggestions arrow and the mic key are shown and the emoji is not

#### Scenario: Emoji in a free cell stays

- **WHEN** one or two words and an emoji are suggested on a narrow phone with the mic key shown
- **THEN** the emoji is shown in the free third cell

#### Scenario: Narrowest supported bar

- **WHEN** three words are suggested on a 320dp wide phone with the mic key shown
- **THEN** all three cells, the suggestions arrow and the mic key are shown, and a word that does not fit its cell is shortened

#### Scenario: Paste chip does not run under the controls

- **WHEN** a paste chip with a long preview is shown beside the gear and the mic key
- **THEN** the chip is centred between the mode chip and the right action area and its preview is shortened so the chip ends before the gear

### Requirement: Mic key while a word is being composed

A tap on the mic key while a word is being composed SHALL first finish that word, before
any panel opens and whether or not a dictation follows. The word SHALL be finished as
inserting an emoji from the emoji panel finishes it: the choice Space would take is
written, without the space; an Auto-correct English owned word is written as that rule
writes it. When the keyboard can no longer confirm that the word in the field is the one
being composed, it SHALL leave the field as it is and stop tracking the word. An open
all-suggestions panel SHALL close. Cancel in the voice panel SHALL NOT undo the finished
word.

#### Scenario: Dictating after a half-typed word

- **WHEN** the user has typed `ma`, the highlighted choice is `म`, and they tap the mic key and say "आज office जान्छु"
- **THEN** `म` is written before listening starts and the field then reads `म आज office जान्छु`

#### Scenario: Cancel after a half-typed word

- **WHEN** the user taps the mic key while `ma` is being composed and then taps Cancel
- **THEN** the field holds `म`, nothing is being composed, and the typed Roman spelling is offered again when the caret is on the word, as for any typed word

#### Scenario: First tap asks for permission

- **WHEN** the microphone permission is missing and the user taps the mic key while a word is being composed
- **THEN** the word is finished first and then the permission explanation is shown

### Requirement: Where voice typing is unavailable

The keyboard SHALL decide availability from plain facts in one place. Voice typing SHALL
be unavailable, and the mic key hidden, when any of these is true:

1. the "Voice typing" setting is off;
2. the build has voice typing turned off (`VOICE_TYPING_ENABLED` is false), the app is
   running from an ABI whose voice library is the stub (`x86_64`), or the model asset is
   missing;
3. the device reports no microphone feature;
4. the device is a low-memory device as defined in "Memory limits";
5. the user has not unlocked the device since it started;
6. the screen is locked;
7. the focused field is a literal field;
8. the field's `privateImeOptions` contains `nm` or
   `com.google.android.inputmethod.latin.noMicrophoneKey`;
9. the typing mode is `EN`;
10. the voice process reported, earlier in this run of the keyboard process, that the
    voice library is unsupported or that the model could not be loaded.

A field SHALL count as ordinary text only when its input type declares the text class
with a variation that is not a password, an email address or a URL. Every other field
SHALL be literal: a number, phone or date field, and a field that declares no input type
at all. This is the rule the keyboard already uses for literal input. Android tells a
keyboard nothing more about a field's purpose, so a one-time code field that declares
itself as plain text is treated as ordinary text.

Reason 10 SHALL last until the keyboard process restarts. This is stricter than the parent
change asks, which is until the process that loads the model restarts.

In `EN` mode the keyboard SHALL NOT offer any other voice input in the mic key's place.

A missing microphone permission SHALL NOT hide the mic key.

#### Scenario: Before the first unlock

- **WHEN** the keyboard is shown before the user has unlocked the device after a restart
- **THEN** no mic key is shown and the voice process is not started

#### Scenario: Locked screen

- **WHEN** the keyboard is shown over the lock screen, for example for a reply from a notification
- **THEN** no mic key is shown

#### Scenario: Host app opts out

- **WHEN** a normal text field's `privateImeOptions` contains `nm`
- **THEN** no mic key is shown in that field and it returns in the next field without that option

#### Scenario: Field that declares no type

- **WHEN** the focused field's input type is `TYPE_NULL`, or its class is number, phone or date
- **THEN** no mic key is shown

#### Scenario: Load failed earlier

- **WHEN** a dictation ended because the model could not be loaded, and the user focuses another normal text field without the keyboard process having restarted
- **THEN** no mic key is shown, and it is shown again after the keyboard process restarts

#### Scenario: Permission not yet granted

- **WHEN** voice typing is otherwise available and `RECORD_AUDIO` has not been granted
- **THEN** the mic key is shown and tapping it opens the permission explanation

#### Scenario: Nepali modes offer voice typing

- **WHEN** a normal text field is focused in `ने+EN` or `ने` mode
- **THEN** the mic key is shown in both

#### Scenario: English mode offers nothing in its place

- **WHEN** a normal text field is focused in `EN` mode on a phone that has another voice input method installed
- **THEN** the bar shows no mic key and no control that opens that other method

#### Scenario: Private field still offers voice typing

- **WHEN** a normal text field sets `IME_FLAG_NO_PERSONALIZED_LEARNING`
- **THEN** the mic key is shown as in any normal field

### Requirement: Voice typing settings

The keyboard's settings panel SHALL have a switch labelled "Voice typing" with a "Beta"
tag beside the label, on by default. Turning it off SHALL hide the mic key at once and
keep it hidden until the switch is turned on. Under it, shown only while it is on, the
panel SHALL have two more switches, both on by default: "English words in English" and
"Numbers as digits". The settings panel's text is English, like its other rows, so the
Nepali labels the change `voice-text-normalization` gives for these two are not shown on
Android. All three SHALL be saved in the keyboard's device-protected
preferences. None of the three SHALL be shown on a device where voice typing is
unavailable for reasons 2, 3 or 4 of "Where voice typing is unavailable".

#### Scenario: Turning voice typing off

- **WHEN** the user turns the "Voice typing" switch off and closes the settings panel
- **THEN** the bar shows no mic key, in this field and after the keyboard is restarted, and the two switches under it are not shown

#### Scenario: Beta tag

- **WHEN** the settings panel is opened on a device where voice typing is available
- **THEN** the "Voice typing" row shows the word "Beta" and TalkBack reads the row as "Voice typing, Beta"

#### Scenario: Word rule switches are kept

- **WHEN** the user turns "Numbers as digits" off and restarts the keyboard
- **THEN** the switch is still off and "English words in English" is still on

#### Scenario: Unsupported device has no switches

- **WHEN** the settings panel is opened on an `x86_64` build
- **THEN** the panel has none of the three switches

### Requirement: Microphone permission is declared and optional

The app manifest SHALL declare `android.permission.RECORD_AUDIO` and SHALL declare the
`android.hardware.microphone` feature with `required="false"`. The manifest SHALL NOT
gain any other permission for voice typing, and SHALL NOT declare a foreground service
for it.

#### Scenario: Manifest content

- **WHEN** the merged release manifest is inspected
- **THEN** it lists `RECORD_AUDIO`, lists `android.hardware.microphone` as not required, and its permissions are exactly `INTERNET`, `ACCESS_NETWORK_STATE`, `VIBRATE` and `RECORD_AUDIO` plus any the build tools add

#### Scenario: Device without a microphone

- **WHEN** the app is offered to a device that has no microphone
- **THEN** the manifest does not exclude that device, and on it the keyboard shows no mic key

### Requirement: Asking for the microphone permission

The keyboard SHALL check `RECORD_AUDIO` each time the mic key is tapped. (The practice
screen in setup asks in its own way; see "Dictating on the practice screen".) When it is not
granted, the voice panel SHALL show an explanation with the title "Type by speaking" and a "Beta"
tag beside it,
the text "NepType needs the microphone to write what you say. Sound is turned into text
on this phone and is never saved or sent.", and the buttons "Allow microphone" and "Not
now". "Allow microphone" SHALL close the panel and start a dialog-styled activity of the
app that asks Android for the permission and finishes when Android answers. The activity SHALL NOT be
exported, SHALL NOT appear in recent apps, and SHALL do nothing else. The keyboard SHALL
NOT start listening as a result of the grant: the user taps the mic key again.

#### Scenario: First tap without permission

- **WHEN** the user taps the mic key and the permission has never been requested
- **THEN** the voice panel shows the explanation with its "Beta" tag and no audio is captured

#### Scenario: Allowing

- **WHEN** the user taps "Allow microphone" and chooses to allow in Android's dialog
- **THEN** the activity finishes, the earlier app and field are in front again, the keyboard shows the bar with the mic key, and nothing is recorded until the mic key is tapped again

#### Scenario: Not now

- **WHEN** the user taps "Not now" on the explanation
- **THEN** the panel closes, the keys return and Android's dialog is not shown

#### Scenario: Permission taken away later

- **WHEN** the user removes the permission in Android Settings and then taps the mic key
- **THEN** the explanation is shown again and no audio is captured

### Requirement: Denial and "don't ask again"

A denial SHALL leave the mic key shown and SHALL NOT be remembered by the keyboard. When
the user taps "Allow microphone" and Android answers "denied" without showing its
dialog, the activity SHALL show "Microphone is off for NepType" with the text "Open
Settings, then Permissions, then Microphone, and choose Allow.", and the buttons "Open
Settings" and "Not now". "Open Settings" SHALL open Android's app details page for
NepType. Android does not say whether it showed its dialog. When an answer could be either a
dialog closed without an answer or no dialog at all, the app SHALL take the first one as
closed and SHALL take the next one in the same process as "without showing its dialog".

#### Scenario: Android no longer asks, on a slow phone

- **WHEN** Android does not show its dialog, its "denied" takes longer than a second, and the app's process has seen no earlier denial
- **THEN** the first try closes silently and the second shows "Microphone is off for NepType"

#### Scenario: First denial

- **WHEN** the user denies the permission in Android's dialog
- **THEN** the activity finishes, the keyboard shows the bar with the mic key, and the next tap on the mic key shows the explanation again

#### Scenario: Android no longer asks

- **WHEN** the user has denied twice or chosen "Don't ask again", and taps "Allow microphone"
- **THEN** the activity shows "Microphone is off for NepType" with "Open Settings" and "Not now" instead of closing silently

#### Scenario: Granting in Settings

- **WHEN** the user taps "Open Settings", allows the microphone there and returns to a text field
- **THEN** tapping the mic key starts listening

### Requirement: Voice panel

A dictation SHALL be shown in a voice panel the same size as the keyboard, covering
the top bar and the keys. While the panel is open the bar and keys SHALL NOT be drawn,
tappable or exposed to accessibility. The panel SHALL show exactly one of these states:

| State | Shown | Controls |
| --- | --- | --- |
| Permission | the explanation from "Asking for the microphone permission" | "Allow microphone", "Not now" |
| Getting ready | "Getting ready…" | "Cancel" |
| Listening | "Listening…", a level indicator that follows the input level, elapsed time of the dictation as `m:ss`, and the partial text of the current phrase when the voice library gives any | "Cancel", "Done" |
| Writing | "Writing…" and the last partial text, shown only after the microphone is off while the last phrase is still being written | "Cancel" |
| Problem | one message from "Problems" | "Close" |

Partial text SHALL be shown only in the panel. Closing the panel SHALL restore the bar
and keys from the current typing state.

#### Scenario: Panel replaces the keys

- **WHEN** a dictation starts
- **THEN** the panel covers the bar and keys, and no key or bar control can be tapped or found by TalkBack

#### Scenario: Panel stays through phrases

- **WHEN** a phrase is inserted and the microphone is still on
- **THEN** the panel still shows Listening, the elapsed time keeps counting and the partial text area is empty for the new phrase

#### Scenario: Level indicator moves with speech

- **WHEN** the user speaks while the panel shows Listening
- **THEN** the level indicator changes with the loudness of the input

#### Scenario: Partial text stays in the panel

- **WHEN** the voice library gives partial text while the panel shows Listening
- **THEN** the panel shows it and the field in the app is unchanged

#### Scenario: Panel closes into the current state

- **WHEN** a dictation ends by Done, Cancel, silence, a limit or closing a problem
- **THEN** the keys return on the letters page and the bar shows the state for the text now around the caret

### Requirement: Capture

When a dictation starts with the permission granted, the keyboard's own process SHALL
capture audio with `AudioRecord` at 16,000 Hz, one channel, 16-bit PCM, from the
`VOICE_RECOGNITION` audio source, reading chunks of 100 ms. It SHALL pass the samples on
as captured, with no resampling, gain or filtering of its own. When the recorder cannot
be created or started at that format, the session SHALL end with the problem
"Microphone couldn't start". The recorder SHALL stay open from phrase to phrase.
Capture SHALL stop and the recorder SHALL be released whenever the dictation leaves
Listening. Audio reads SHALL NOT run on the main thread.

#### Scenario: Capture format

- **WHEN** a dictation starts
- **THEN** the recorder is opened at 16,000 Hz, mono, 16-bit PCM with the `VOICE_RECOGNITION` source and is read 1,600 samples at a time

#### Scenario: Recorder fails to start

- **WHEN** the recorder cannot be initialised or does not enter the recording state
- **THEN** the panel shows "Microphone couldn't start", nothing is inserted and no recorder is left open

#### Scenario: Recorder released on every exit

- **WHEN** a dictation leaves Listening by Done, Cancel, silence, an interruption or a problem
- **THEN** the recorder is stopped and released and Android's microphone indicator goes away

### Requirement: Voice library runs in its own process

The voice library SHALL be loaded only in a separate service process of the app, never
in the keyboard's process. That service SHALL be an isolated process, SHALL NOT be
exported, and SHALL be reached only by binding from the keyboard. It SHALL call the
voice library through a JNI binding and SHALL hold no microphone, network or storage
access of its own. The speech runtime is linked into the voice library on Android, so
the app SHALL package no separate runtime library and the voice process SHALL NOT call
`neptype_voice_set_runtime_library`. The voice process SHALL pass each finish result to
the keyboard with its status, its error code and its text. The keyboard SHALL give it the model as a file descriptor with offset
and length, and the captured audio as 16-bit samples over a pipe between the two
processes. Only the voice process's
reader thread, the one that starts, feeds and finishes sessions, SHALL destroy a session;
a cancel from the keyboard SHALL only cancel it, under a lock that keeps the session from
being destroyed meanwhile. The voice process SHALL be started only when a session first needs it, never
when the keyboard starts. When the voice process ends unexpectedly during a session, the
session SHALL end with the problem "Couldn't write that. Try again." and the keyboard
SHALL keep working.

#### Scenario: Keyboard start does not load voice

- **WHEN** the keyboard starts and the user types without tapping the mic key
- **THEN** no voice process exists, the voice library is not loaded anywhere and the model is not mapped

#### Scenario: Keyboard process never loads the voice library

- **WHEN** a session runs from start to inserted text
- **THEN** the native libraries loaded in the keyboard's process are the same as before the session

#### Scenario: Cancel meets the end of a phrase

- **WHEN** a cancel arrives at the moment the reader thread has a phrase's result and is about to destroy its session
- **THEN** the cancel reaches either the live session or none, never a destroyed one, no further session starts, and the voice process keeps running

#### Scenario: No separate runtime library

- **WHEN** the native libraries of a release build are listed for each ABI
- **THEN** the voice additions are the voice library and its JNI library only, and no file named `libcactus` is packaged

#### Scenario: Voice process crashes

- **WHEN** the voice process is killed while the panel shows Listening or Writing
- **THEN** the panel shows "Couldn't write that. Try again.", the recorder is released, the field is unchanged and typing works after the panel closes

#### Scenario: No language or mode is sent to the voice library

- **WHEN** the user dictates in `ने+EN` or `ने` mode
- **THEN** the voice session is started the same way in both, and the typing mode is used only by the engine's voice text call

### Requirement: Speech during model loading is kept

The panel SHALL show "Getting ready…" from the tap until the recorder is recording, and
Listening from then on, without waiting for the voice process or the model. Audio
captured before the voice library has a session SHALL be held in memory in order and fed
to it first once it is ready.

#### Scenario: Speaking as soon as Listening shows

- **WHEN** the model is not loaded, the user taps the mic key and starts speaking when the panel shows Listening
- **THEN** the first words spoken are part of the final text

#### Scenario: Done before the model is ready

- **WHEN** the user taps Done while the model is still loading
- **THEN** the panel shows Writing, the held audio is fed once the model is ready, and the text is inserted

### Requirement: Continuous dictation

A dictation SHALL be a run of phrases with the microphone open throughout. When the feed
state is end of speech, the voice process SHALL tell the keyboard that it is finishing,
finish that session and start a new session at once, and the keyboard SHALL insert the
finished text as that phrase's own edit. Sessions
SHALL run strictly one after another: one is finished and destroyed before the next
starts. Audio captured between the finish and the start of the next session SHALL be
fed to the next session, in order, with none dropped.

The microphone SHALL turn off, and no further session SHALL start, when any of these
happens:

- the user taps "Done" or "Cancel";
- a session has had 8 seconds of audio with no speech;
- a session's finish status is no speech, limit or error;
- the field or app changes;
- a problem occurs;
- 5 minutes have passed since the recorder started, whatever is being heard.

When the feed state is length limit, the voice process SHALL finish that session and
start no other, and the keyboard SHALL insert its text and end the dictation. When a session that ended
on a pause finishes with status no speech, the dictation SHALL end with nothing inserted
for that session.

"Done" SHALL stop capture, finish the current session, insert its text if it has any and
close the panel. When "Done", the 5-minute limit or an interruption comes while an
earlier phrase is still being finished, the keyboard SHALL insert every result still on
its way, in order, and SHALL close the panel only after the result the voice process
marks as the last of the dictation. Every result SHALL carry the number of its
dictation, and a result of a dictation that has ended SHALL be discarded. "Cancel" SHALL stop capture, cancel the current session, discard its
audio and text and close the panel; the field, selection and caret SHALL be exactly as
they were after the last inserted phrase, or as before the dictation when no phrase was
inserted. Phrases already inserted SHALL stay. A result that arrives after a cancel
SHALL be discarded. Cancel SHALL work while the voice library is still finishing, and a
new dictation SHALL be able to start at once afterwards.

#### Scenario: Two phrases

- **WHEN** the user says "म भोलि office जान्छु", pauses until the voice library reports end of speech, then says "तिमी कहिले आउँछौ" and taps Done
- **THEN** the field receives the first phrase while the panel still shows Listening, then the second after Done, and the panel closes

#### Scenario: Each phrase is its own edit

- **WHEN** two phrases have been inserted in an app that has undo, and the user undoes once
- **THEN** only the second phrase is removed

#### Scenario: Speaking through the gap

- **WHEN** the user starts the next phrase while the previous one is still being finished
- **THEN** the first words of the next phrase are part of its text

#### Scenario: Length limit ends the dictation

- **WHEN** the voice library reports that the length limit is reached
- **THEN** that phrase is finished and inserted, the microphone turns off, no new session starts and the panel closes with no problem shown

#### Scenario: A pause with too little speech

- **WHEN** one phrase has been inserted and the next session, ended by a pause, finishes with status no speech
- **THEN** the microphone turns off, nothing more is inserted and the panel closes with no problem shown

#### Scenario: Done with nothing said in the current phrase

- **WHEN** one phrase has been inserted and the user taps Done before speaking again
- **THEN** the panel closes, nothing more is inserted and no problem is shown

#### Scenario: Done while a phrase is being finished

- **WHEN** the user pauses, says a few more words while the first phrase is still being finished, and taps Done before its text has arrived
- **THEN** the panel shows Writing until both results have arrived, the field receives the first phrase and then the words said after it, and nothing is inserted after the panel closes

#### Scenario: Cancel keeps earlier phrases

- **WHEN** one phrase has been inserted, the user is speaking the next and taps Cancel
- **THEN** the panel closes, the first phrase is still in the field and nothing of the second is inserted

#### Scenario: Cancel while finishing

- **WHEN** the user taps Cancel while the voice library is finishing a phrase
- **THEN** that phrase is not inserted, no text arrives later, and a new dictation can be started at once

### Requirement: Waiting limits

The keyboard SHALL count three limits. Two are the parent change's numbers: 8 seconds of
a session's audio without speech, and 5 minutes for a whole dictation. The third, 60
seconds for a result, is this change's own. The length of a phrase and the pause that
ends it are the voice library's. When a session has been fed 8 seconds of audio and
its feed state has never left waiting for speech, the keyboard SHALL turn the microphone
off, cancel that session, discard any result that still arrives for it and
close the dictation. Time spent starting the voice process or loading the model
SHALL NOT count towards those 8 seconds. The 5 minutes SHALL be counted on the clock
from the moment the recorder starts, the same count the panel shows as elapsed time; at
5 minutes the keyboard SHALL stop capture, finish the current session, insert its text
if it has any and close the panel. When no result has arrived 60 seconds after the
voice process said it was finishing a session, or after "Done" when that came later, the dictation SHALL end with the problem "Couldn't write that. Try
again." and the voice process SHALL be ended.

#### Scenario: Nobody speaks at all

- **WHEN** the first session of a dictation is still waiting for speech after 8 seconds of audio have been fed
- **THEN** capture stops, the panel shows "Didn't hear anything" and nothing is inserted

#### Scenario: The user stops talking

- **WHEN** at least one phrase has been inserted and the next session is still waiting for speech after 8 seconds of audio
- **THEN** capture stops and the panel closes with no problem shown

#### Scenario: New dictation right after a silence end

- **WHEN** a dictation ended after 8 seconds without speech and the user taps the mic key again within a few seconds
- **THEN** a new dictation starts, no problem is shown and no text from the earlier dictation is inserted

#### Scenario: Speech started in time

- **WHEN** the feed state reaches speech in progress within the first 8 seconds of a session's audio
- **THEN** the 8-second wait no longer applies to that session

#### Scenario: Slow model load

- **WHEN** the model takes 6 seconds to load and the user spoke during the first 3 seconds of Listening
- **THEN** the queued audio is fed, the feed state reaches speech in progress, and the dictation is not ended as silent

#### Scenario: Five minutes in a noisy room

- **WHEN** a dictation has run for 5 minutes while the voice library keeps reporting speech in progress
- **THEN** capture stops, the phrase in progress is finished and inserted if it has text, and the panel closes with no problem shown

#### Scenario: Writing takes too long

- **WHEN** 60 seconds pass after a finish was asked for with no result
- **THEN** the panel shows "Couldn't write that. Try again.", that phrase is not inserted, earlier phrases stay, and no text arrives later

### Requirement: Audio focus and interruptions

Before capture starts the keyboard SHALL request transient exclusive audio focus, SHALL
hold it from phrase to phrase, and SHALL give it up when the dictation leaves
Listening. When focus is refused, the session
SHALL end with the problem "Microphone is busy right now" and no audio SHALL be
captured. While Listening, losing audio focus, a recorder read error, or Android
reporting that the recording is silenced SHALL end the dictation as if Done was
tapped, so that speech already captured is kept. When this
happens while the panel shows "Getting ready…", before the recorder runs, there is nothing to
keep, and the session SHALL end with the problem "Microphone is busy right now".

#### Scenario: Music pauses and resumes

- **WHEN** music is playing in another app and a dictation of two phrases starts and then ends
- **THEN** the keyboard holds transient exclusive focus for the whole dictation and has given it up after it

#### Scenario: Phone call in progress

- **WHEN** the user taps the mic key and the focus request is refused
- **THEN** the panel shows "Microphone is busy right now" and no recorder is opened

#### Scenario: Call arrives before the recorder runs

- **WHEN** audio focus is lost while the panel shows "Getting ready…"
- **THEN** the panel shows "Microphone is busy right now", no recorder is left open and nothing is inserted

#### Scenario: Call arrives while dictating

- **WHEN** audio focus is lost while the panel shows Listening
- **THEN** capture stops, the panel shows Writing, and the text for what was said before the interruption is inserted if the field is still the same

### Requirement: A dictation belongs to one field

A dictation SHALL be tied to the field that was focused when it started. When the
keyboard is hidden, the input view finishes, the field or app changes, the screen turns
off or locks, or the keyboard service is destroyed, the microphone SHALL turn off and
the current session SHALL be cancelled: capture stops, its audio and any text are
discarded, and nothing more is inserted. Phrases already inserted SHALL stay. Text SHALL
never be inserted into a field other than the one the dictation started in.

An app can report a move to another field as a restart of the same input, as browsers do
between two fields of a page. After a restart the dictation SHALL go on only when the
app describes the field as it did at the start and the text around the caret is what the
dictation left there. When there is no text to compare, it SHALL go on only when the
restart came right after the keyboard's own edit. Otherwise it SHALL end as for a field
change.

#### Scenario: Another field of the same web page

- **WHEN** focus moves from a text field to a password field, or to a text field with other text, on one web page while the panel shows Listening, and the app reports a restart
- **THEN** the microphone turns off and neither field receives the phrase in progress

#### Scenario: App restarts the input after every edit

- **WHEN** an app restarts the input each time a phrase is inserted and the text is unchanged
- **THEN** the dictation goes on and every phrase is inserted

#### Scenario: Keyboard hidden while listening

- **WHEN** the user presses Back or switches apps while the panel shows Listening
- **THEN** the recorder is released, the current phrase's audio is discarded and no text is inserted anywhere

#### Scenario: Field changes while a phrase is being written

- **WHEN** focus moves to another field while a phrase is being finished and its text arrives afterwards
- **THEN** neither field receives that text

#### Scenario: Rotation

- **WHEN** the device is rotated while the panel shows Listening
- **THEN** the dictation ends, earlier phrases stay, and the keyboard returns to the bar and keys in the new orientation

### Requirement: Inserting a phrase

When a session's finish status is ok or limit, the keyboard SHALL read the text before
and after the caret at that moment, pass the transcript, that text, the typing mode
(`ने+EN` as 0, `ने` as 2) and the word rule flags to the engine's voice text call, and
insert the call's output as one batch edit on the input connection, replacing the
selection if there is one. The flags SHALL be 1 when "English words in English" is on,
plus 2 when "Numbers as digits" is on, plus 4 when the keyboard's "Nepali digits"
setting is in effect for the current typing mode, which can only be in `ने` mode, or the mode is Traditional (`कख`), plus 8
when its "Space before ।" setting is on.
Nothing SHALL be written to the field, as text or
as composing text, before that edit. When the finish status is no speech, or the engine's
output is empty, nothing SHALL be inserted for that phrase. When the engine returns no
result for a transcript that is not blank, the keyboard SHALL insert the transcript itself,
without the spaces around it, and SHALL offer no restore for it. After a result with status
no speech or limit the dictation SHALL end as "Continuous dictation" says. When the
finish status is error, the dictation SHALL end with the problem "Couldn't write that.
Try again.". When
the field has no input connection or is a literal field at that moment, the result SHALL be discarded and the
dictation ended. The keyboard SHALL NOT change the text itself. Voice text SHALL NOT be
written to saved spellings, pending spellings or any other learning store, in any field.

#### Scenario: One edit

- **WHEN** the engine's output for a phrase is "आज पानी पर्छ " and nothing is selected
- **THEN** the field receives exactly that text at the caret in a single batch edit

#### Scenario: Selection

- **WHEN** text is selected in the field when a phrase's result arrives
- **THEN** one batch edit replaces the selection with the engine's output

#### Scenario: Caret moved between phrases

- **WHEN** the user taps elsewhere in the same field while a phrase is being finished
- **THEN** the text before and after the new caret is what the engine's voice text call receives, and the output is inserted at the new caret

#### Scenario: Flags follow the switches

- **WHEN** "English words in English" is on and "Numbers as digits" is off
- **THEN** the engine's voice text call receives flags 1; with both on it receives 3, and with both off 0

#### Scenario: Nepali digits

- **WHEN** both word rule switches are on and a phrase is inserted in `ने` mode with "Nepali digits" on, then in `ने` mode with it off, then in `ने+EN` mode
- **THEN** the engine's voice text call receives flags 7, then 3, then 3

#### Scenario: Space before the purnabiram

- **WHEN** both word rule switches are on, "Space before ।" is on and a phrase is inserted in `ने+EN` mode
- **THEN** the engine's voice text call receives flags 11

#### Scenario: A phrase with no speech in it

- **WHEN** a session's finish status is no speech after Done
- **THEN** nothing is inserted for it

#### Scenario: Nothing said is lost

- **WHEN** the engine returns no result for the transcript "घर"
- **THEN** "घर" is inserted and no restore is offered

#### Scenario: Nothing is learned

- **WHEN** a dictation inserts text in any field, including one with `IME_FLAG_NO_PERSONALIZED_LEARNING`
- **THEN** the keyboard's saved spellings and pending spellings are unchanged

#### Scenario: Nepali digits in Traditional

- **WHEN** a phrase is inserted in `कख` mode with "Nepali digits" saved off
- **THEN** the flags passed include 4 and the typing mode passed is the one passed in `ने` mode

### Requirement: Restoring the transcript

The bar SHALL offer the unchanged transcript of the last inserted phrase, once the
dictation has ended, whenever the engine's voice text result for that phrase carries it
as its first candidate. The offer SHALL be a chip in the bar's restore content state,
the state the Auto-correct restore chip uses, with the fixed text "Restore what you
said", which is also its spoken name. When that text does not fit beside the bar's
controls the chip SHALL show "Restore" instead and keep the full spoken name. The chip
SHALL NOT show or speak the transcript.
It SHALL be offered for as long as the caret stays directly after that phrase's text,
and SHALL be shown in place of caret-word alternatives, English suggestions and an
emoji-only suggestion for that text. Full-stop choices keep their place above it.
Tapping it SHALL replace that phrase's inserted text with the candidate in one batch
edit, as an action of its own that does not start a composition. When the result has no candidate, no
restore SHALL be offered. Earlier phrases of the same dictation get no restore offer,
because the voice panel covers the bar while the microphone is on.

#### Scenario: Loanword changed back to English

- **WHEN** the last phrase's transcript is "मेरो प्रोजेक्ट सकियो", the engine's output is "मेरो project सकियो " and the dictation has just ended
- **THEN** the bar offers a restore, and tapping it leaves "मेरो प्रोजेक्ट सकियो " in the field

#### Scenario: Number changed to digits

- **WHEN** the last phrase's transcript is "पाँच सय रुपैयाँ", the engine's output differs from it and the dictation has just ended
- **THEN** the bar offers a restore that puts "पाँच सय रुपैयाँ" back

#### Scenario: Insertion that ends in a word

- **WHEN** the engine's output ends without a space because a space already follows the caret, and the result carries a candidate
- **THEN** the bar shows the restore, not alternatives or English suggestions for the last inserted word

#### Scenario: The chip does not show the transcript

- **WHEN** a restore is offered and TalkBack focus moves to it
- **THEN** it speaks "Restore what you said", shows that or "Restore", and gives nothing of the dictated text

#### Scenario: Nothing was changed

- **WHEN** the engine's output is the transcript with spacing only
- **THEN** no restore is offered for that phrase

#### Scenario: Moving away drops the offer

- **WHEN** the user moves the caret or types after the dictation
- **THEN** the restore for that phrase is no longer offered

### Requirement: Problems

A problem SHALL end the dictation and be shown in the voice panel with one of these
messages and a "Close" button, SHALL insert nothing more, SHALL leave phrases already
inserted in place, and SHALL close by itself after 4 seconds unless a screen reader is
on: "Didn't hear anything", "Microphone couldn't start", "Microphone is busy right now",
"Not enough memory right now", "Couldn't write that. Try again.", "Voice typing isn't
available right now". "Didn't hear anything" SHALL be shown only when the dictation
inserted nothing. When the voice process reports that the voice library is unsupported
or that the model could not be loaded, the message SHALL be "Voice typing isn't
available right now" and the mic key SHALL stay hidden until the keyboard process
restarts. A failure to start the voice process or to start a voice session SHALL show
"Couldn't write that. Try again." and SHALL NOT hide the mic key. A problem SHALL never
close the keyboard or change the field.

#### Scenario: Model fails to load

- **WHEN** the voice process reports that the model could not be loaded
- **THEN** the panel shows "Voice typing isn't available right now", the field is unchanged, typing works after the panel closes and the bar has no mic key

#### Scenario: Voice process could not be started

- **WHEN** the keyboard cannot bind the voice process
- **THEN** the panel shows "Couldn't write that. Try again." and the mic key is still shown afterwards

#### Scenario: Problem closes by itself

- **WHEN** a problem has been shown for 4 seconds, no screen reader is on and the user has not tapped Close
- **THEN** the panel closes and the bar and keys return

#### Scenario: Problem waits for a screen reader user

- **WHEN** a problem is shown while TalkBack is on
- **THEN** it stays until Close is activated

### Requirement: Builds for every ABI

The voice library SHALL be built and packaged for every ABI the app ships. For
`arm64-v8a` and `armeabi-v7a` it SHALL be the real library; for `x86_64` it SHALL be the
parent change's stub. An `x86_64` build SHALL show no mic key and no "Voice typing"
switch, SHALL never start the voice process, and SHALL otherwise type exactly as before.
The build SHALL fail with a clear message when the voice library has not been staged for
an ABI. Every native library added SHALL be aligned for 16 KB memory pages. The parent change's
import check SHALL pass on the packaged voice libraries for `arm64-v8a` and `armeabi-v7a`,
with its whole deny list, because Android links the speech runtime in and opens no library
at run time. It SHALL run in CI whenever those libraries are built.

#### Scenario: x86_64 emulator or Chromebook

- **WHEN** the app runs from its `x86_64` libraries
- **THEN** the bar has no mic key, no voice process is started, and typing, suggestions and panels work as before

#### Scenario: Supported answer matches the build

- **WHEN** the packaged voice library is asked whether it is supported on each ABI
- **THEN** it answers yes on `arm64-v8a` and `armeabi-v7a` and no on `x86_64`, the same answer the keyboard uses to show the mic key

#### Scenario: Library not staged

- **WHEN** a build is assembled for an ABI whose voice library has not been staged
- **THEN** the build stops with a message naming the script that stages it

#### Scenario: No networking symbol

- **WHEN** CI runs the parent change's import check on the two arm voice libraries taken from the release bundle
- **THEN** neither imports a symbol in the deny list, and the build fails if one does

#### Scenario: Page size

- **WHEN** the 64-bit native libraries in the release bundle are checked
- **THEN** every loadable segment of the voice libraries is aligned to 16 KB

### Requirement: Model delivery

The model file SHALL ship in an install-time asset pack of its own, stored uncompressed
under the neutral name `voice-model.bin`. No Android source, resource, build file or
user-visible text SHALL contain the model's name, size or hash; the build SHALL take the
file from where the parent change's fetch script stages it.
Debug APKs SHALL carry it in their own assets. The keyboard SHALL open the model as a
file descriptor with offset and length into the installed APK and pass that to the voice
process, so it is mapped in place. The model SHALL NOT be downloaded at run time, copied
to app storage or extracted. The staged model SHALL be the file the parent change's
fetch script verified, and the copy SHALL stay out of Git. The app SHALL package the
runtime's licence file and the model's licence and notice files that the parent change
stages, unmodified.

#### Scenario: Installed from Play with no network

- **WHEN** the app is installed from Play, the network is turned off and the mic key is tapped for the first time
- **THEN** voice typing works

#### Scenario: Mapped in place

- **WHEN** the model has been loaded
- **THEN** no copy of the model exists under the app's files, cache or no-backup directories

#### Scenario: A different model needs no Android change

- **WHEN** the parent change's manifest is pointed at another model for the same runtime and the app is rebuilt
- **THEN** the build succeeds and voice typing works with no edit under `platforms/android`

#### Scenario: Nothing names the model

- **WHEN** the Android sources, resources and build files are searched for the model's name and hash
- **THEN** nothing is found

#### Scenario: Licence files are packaged

- **WHEN** a release build that contains the model is inspected
- **THEN** it contains the runtime's licence and the model's licence and notice, byte-identical to the staged copies

#### Scenario: Stored uncompressed

- **WHEN** the asset pack's APK is inspected
- **THEN** the model entry is stored without compression

### Requirement: Download size

The download for an `arm64-v8a` phone, measured with `bundletool get-size total`, SHALL
stay under 200 MB with voice typing included. A build check SHALL measure it on every
CI build of the release bundle and SHALL fail at 200 MB or more, so that a later, larger
model or dictionary cannot pass the limit unnoticed. The pull request that adds the
model SHALL state the measured size before and after.

A second check SHALL keep the parent change's size budget: the model is packaged once and
has the size its manifest gives, and the voice library and its JNI library together add at
most 6 MB, uncompressed, for each supported ABI.

#### Scenario: Size check

- **WHEN** the release bundle with the voice library and the model is measured for an arm64 phone
- **THEN** the total is under 200 MB and the pull request gives the two numbers

#### Scenario: Growth budget

- **WHEN** the release bundle contains voice libraries for `arm64-v8a` and `armeabi-v7a`
- **THEN** voice typing added no more than the model's size plus 6 MB for each of the two, and the check fails and prints the sizes otherwise

#### Scenario: Over the limit

- **WHEN** a build's arm64 download measures 200 MB or more
- **THEN** the build check fails and prints the measured size and the limit

### Requirement: Memory limits

Voice typing SHALL be unavailable on a device where `ActivityManager.isLowRamDevice()`
is true or where the total memory Android reports is under 2.5 GiB. The voice process
SHALL exist only around dictations: it SHALL be ended when 60 seconds pass after a
dictation with no new one, when Android tells the keyboard that memory is running low (not merely
that the keyboard was hidden) and no session is running, and when the keyboard service
is destroyed. Ending it SHALL
return all memory the model and the voice library used. When Android reports low memory
at the moment the mic key is tapped, the session SHALL NOT start and the panel SHALL
show "Not enough memory right now". Captured audio SHALL be held only in memory and
SHALL be released when the session ends. The 5 MB of "Keyboard process does not grow" SHALL
be reported as unverified until it has been measured on a real phone.

#### Scenario: Low-memory device

- **WHEN** the keyboard runs on a device that reports 2 GiB of memory
- **THEN** no mic key and no "Voice typing" switch are shown

#### Scenario: Idle end

- **WHEN** 60 seconds pass after a dictation with no new one
- **THEN** the voice process no longer exists

#### Scenario: Second dictation soon after

- **WHEN** a second dictation starts 20 seconds after a first one that ended by Done or silence
- **THEN** the same voice process is used and the model is not loaded again

#### Scenario: Keyboard process does not grow

- **WHEN** ten dictations have run on a real phone and the voice process has ended
- **THEN** the keyboard process's memory is within 5 MB of what it was before the first session

#### Scenario: Memory low at the tap

- **WHEN** the mic key is tapped while Android reports low memory
- **THEN** the panel shows "Not enough memory right now", no recorder is opened and the voice process is not started

### Requirement: Voice typing stays on the device

Voice code in the keyboard and in the voice process SHALL NOT use the network or an
analytics client. Audio and
voice text SHALL NOT be written to files, preferences, logs, crash reports or the
clipboard. The only thing kept about voice use SHALL be the content-free notes of
"Voice dictation counts". The keyboard and the voice process SHALL send nothing
themselves. The voice process SHALL have no network access. The manifest comment about
what the keyboard notes SHALL be brought up to date: it notes the days it was used and the
content-free ranges of voice dictations, and still never uses the network.

#### Scenario: Source check

- **WHEN** the unit test that scans keyboard sources runs
- **THEN** it covers every voice source file, in the keyboard and in the voice process, and finds no network, analytics client, file-writing, logging of text or media-recorder API in them

#### Scenario: Offline

- **WHEN** the device is in aeroplane mode
- **THEN** voice typing works the same

#### Scenario: Voice process cannot reach the network

- **WHEN** the merged manifest is inspected, and a debug build's voice process tries to open a network socket on a device
- **THEN** the voice service is declared as an isolated process, and Android refuses the socket

#### Scenario: Nothing left behind

- **WHEN** a dictation ends for any reason
- **THEN** no audio and no voice text remain in the app's storage or logs

### Requirement: Voice dictation counts

The keyboard SHALL note one content-free record for each dictation (one microphone-on
period, however many phrases it inserted), in device-protected storage, only while the
app's "Share anonymous usage analytics" switch is on. A tap on the mic key that never
turned the microphone on SHALL note nothing. The app SHALL send each record as one
`voice_dictation` event with its existing analytics client and then delete it. Turning
the switch off SHALL delete the records still waiting and stop new ones. A person who turned
the switch off before the update that brings voice typing SHALL have no record noted, also
when the app has not been opened since. At most 200
records SHALL wait; older ones are dropped first.

A record SHALL hold only these fields, each a value from the parent change's shared
schema file `shared/voice/analytics-schema.json`: `model_id` (what the voice
library reports, or, when the voice process never reported it, the same identifier written
in at build time from the parent change's manifest), `ended_by`, `error_code`, `mode`, `phrases`, `speech_seconds`, `words`,
`wait`, `first_use_load`, `outcome`, `edited_share`, `transcript_restored` and
`rules_enabled`. The app adds `platform` and `app_version` as for its other events. A
record SHALL NOT hold audio, any text or word, an exact duration or count, a time of
day, or the app or field typed into.

`ended_by` SHALL be:

| What ended the dictation | `ended_by` |
| --- | --- |
| "Done" or "Cancel" | `person` |
| 8 seconds of a session's audio with no speech | `silence` |
| a finish status of no speech | `no_speech` |
| the length limit of a phrase | `limit` |
| the 5-minute limit | `time_cap` |
| the keyboard hidden, the field or app changed, rotation, the service destroyed, no input connection when a result arrives | `field_change` |
| lost audio focus (a call, an alarm, another app), a silenced recording, a recorder read error, the screen off or locked | `interrupted` |
| a finish status of error, the voice process ending or failing to start, a session that could not be started, the voice library unsupported, a model load failure, the 60-second result wait | `error` |

`error_code` SHALL be the code the voice library gave when it gave one, and `none`
otherwise. `rules_enabled` SHALL be `none`, `loanwords`, `digits` or `both` from the two
word rule switches as they were passed in the flags. `transcript_restored` SHALL be
`yes` when the restore offer of "Restoring the transcript" was tapped.

`outcome` and `edited_share` SHALL be worked out over everything the dictation inserted,
from the microphone turning off until the field changes, the next dictation starts or 60
seconds pass, whichever is first, counting changes made while the dictation was still
running: `none` when nothing was inserted, `deleted` when none of the inserted
characters remain, `edited` when some were removed or text was typed inside them,
otherwise `kept`. To measure, the keyboard SHALL read the field around the place it
inserted, asking for the length of the inserted text plus 64 characters on each side.
When nothing was inserted both SHALL be `none`, whatever
the field. Otherwise both SHALL be `unknown` when the inserted text is not wholly inside what the field
returns, when the caret was moved between phrases so the inserted text is not one
run, or when the field sets `IME_FLAG_NO_PERSONALIZED_LEARNING`. A tap on the restore
offer SHALL NOT count as removing text: the outcome is then measured on the restored
text. An undo made in the
host app SHALL count as `deleted`, because the keyboard cannot tell the two apart.

#### Scenario: One record for a dictation of several phrases

- **WHEN** a dictation of three phrases ends with Done and the analytics switch is on
- **THEN** one record is noted, with `ended_by` person and `phrases` in the `2-5` range

#### Scenario: Cancelled dictation

- **WHEN** the user taps Cancel during the first phrase
- **THEN** one record is noted with `ended_by` person, `phrases` 0 and `outcome` none

#### Scenario: Call during a dictation

- **WHEN** audio focus is lost to a phone call while the panel shows Listening
- **THEN** the record has `ended_by` interrupted and `error_code` none

#### Scenario: Voice process never started

- **WHEN** the microphone was on but the voice process could not be started
- **THEN** the record has `ended_by` error, `error_code` none and the `model_id` written in at build time

#### Scenario: Microphone never turned on

- **WHEN** a tap on the mic key ends at the permission explanation, at "Not enough memory right now", at "Microphone is busy right now" or at "Microphone couldn't start"
- **THEN** no record is noted

#### Scenario: Analytics switch off

- **WHEN** the analytics switch is off
- **THEN** no record is noted, none is sent, and any that were waiting are deleted

#### Scenario: Switched off before the update

- **WHEN** the analytics switch was turned off in an earlier version, the app updates and the person dictates without opening the app
- **THEN** no record is noted

#### Scenario: Record content

- **WHEN** a record is noted for a dictation whose only phrase was inserted as "आज पानी पर्छ "
- **THEN** it holds `words` as `1-3` and no character of that text

#### Scenario: Every value is in the shared schema

- **WHEN** records are noted for dictations that end in each of the ways in the table
- **THEN** the event built from each record passes the parent change's schema check

#### Scenario: Text removed

- **WHEN** the user deletes every character the dictation inserted within 60 seconds of the microphone turning off
- **THEN** the record has `outcome` deleted

#### Scenario: Long dictation read back in full

- **WHEN** a dictation inserted 300 characters that the user leaves untouched and the field returns the text asked for
- **THEN** the record has `outcome` kept

#### Scenario: Restore is not a deletion

- **WHEN** the user taps the restore offer and changes nothing else
- **THEN** the record has `transcript_restored` yes and `outcome` kept

#### Scenario: Field cannot be read

- **WHEN** the field returns no text when the keyboard asks
- **THEN** the record has `outcome` unknown and `edited_share` unknown

#### Scenario: Keyboard code still sends nothing

- **WHEN** the unit test that scans keyboard sources runs
- **THEN** the code that notes records uses no network or analytics client; only the app's analytics code sends them

### Requirement: Setup has one voice practice screen

The setup guide SHALL have exactly one screen about voice typing, after the page about
reporting a wrong word and before the privacy page, on which the person can dictate and
see the text. No other setup page SHALL introduce voice typing or ask for anything for
it. The guide's typing practice field SHALL set `privateImeOptions` to `nm`, so the
keyboard shows no mic key there (reason 8 of "Where voice typing is unavailable"). The app itself SHALL listen on this screen, with the same voice process, engine call,
limits and rules as the keyboard; it SHALL work when the NepType keyboard is not turned
on or not selected. The screen SHALL be left out, and the guide's page count SHALL be one
less, when voice typing is unavailable for reasons 2, 3 or 4 of "Where voice typing is
unavailable", when the build has voice typing turned off, or when the person has
switched "Voice typing" off.

The title and the line under it SHALL be centred and start at the same height as on the
other setup pages. The body SHALL stay directly under them in every state, as on the
typing practice page, so nothing moves when the state changes. The buttons SHALL stay at
the bottom, and content that does not fit SHALL scroll.

#### Scenario: Place in the guide

- **WHEN** a person goes on from the page about reporting a wrong word on a supported device
- **THEN** the voice practice screen is shown as page 6 of 7, and going on from it shows the privacy page

#### Scenario: Typing practice field

- **WHEN** the guide's typing practice field is focused with NepType selected on a supported device
- **THEN** the keyboard shows no mic key, and the mic key is shown in the next ordinary field of another app

#### Scenario: Unsupported device

- **WHEN** the guide runs on an `x86_64` build or on a device that reports less than 2.5 GiB of memory
- **THEN** the guide has six pages as before and none is about voice typing

#### Scenario: Keyboard not selected

- **WHEN** the person practises while another keyboard is selected
- **THEN** dictation works and the text appears on the screen

#### Scenario: Person who already finished setup

- **WHEN** someone who finished setup earlier updates to the first version with voice typing
- **THEN** the guide does not open by itself

#### Scenario: Small phone or large text

- **WHEN** the screen does not fit in any of its states
- **THEN** the title is visible first, everything can be reached by scrolling, and the bottom buttons stay visible

### Requirement: States of the practice screen

The practice screen SHALL have the states of the parent change's `voice-practice` spec,
with the texts of `shared/voice/strings.json`, given here by their keys. In every state but
Success it SHALL show `title`, `beta`, `say_this` with `sentence`, and `privacy`. It SHALL
also show `instruction`, except in Microphone off and Unavailable, where there is no
microphone to tap; its place stays empty.

| State | When | Also shown | Controls |
| --- | --- | --- | --- |
| Start | opened, or another try | empty box with `text_box` | microphone button with `start`; `not_now` |
| Getting ready | after the tap, until the recorder runs and the model is loaded | `getting_ready` | button busy; `not_now` |
| Listening | the recorder runs and the voice process has a session | moving level display, `listening` | Stop; `not_now` |
| Writing | microphone off, no result yet | `writing` | button busy; `not_now` |
| Success | the dictation gave text | `success_title`, `success_text`, the text; a card with `use_title`, a picture of the mic key at its place in the Android keyboard's top bar, and `use_text` | `try_again`; `next` |
| Nothing heard | no speech, or empty text | `quiet_title`, `quiet_tip_phone` | microphone button with `quiet_again`; `not_now` |
| Microphone off | the permission is denied | `mic_off_title`, `mic_off_text` | `open_settings`; `not_now` |
| Unavailable | the model could not be loaded, now or earlier in this run of the app's process | `unavailable_title`, `unavailable_text` | `not_now` |
| Failed | any other failure: an error result, the voice process gone, no result within 60 seconds, the microphone busy, too little memory | `mic_busy_title` with `mic_busy_tip` when a call or another app has the microphone, `low_memory_title` with `low_memory_tip` when memory is too low, else `failed_title` | microphone button with `quiet_again`; `not_now` |

A call or another app SHALL count as having the microphone when Android refuses audio
focus, when the recorder does not start while Android lists another active recording, or
when Android silences the recording and the result has no text. The shared texts
`no_mic_*`, `mic_lost_*` and `no_sound_*` SHALL NOT be used on Android: a device without a
microphone has no practice screen, and a lost recorder finishes the dictation as in the
keyboard.

Success SHALL show exactly the text the engine returned, also when it differs from the
suggested sentence, and SHALL NOT compare, correct or grade it.

`not_now` and `next` SHALL go to the next page, and the page's back and next arrows SHALL
work, in every state and without a confirmation. When the screen was opened from Help,
the page marks and arrows SHALL be hidden, `done` SHALL replace `next`, and `not_now`,
`done` and back SHALL return to
Help. Practice opened from Help SHALL NOT change what the app remembers about setup, such as
that it was closed.

#### Scenario: Different words

- **WHEN** the person says the suggested sentence and the engine returns `म आज अफिस जान्छु`
- **THEN** the screen shows Success with `म आज अफिस जान्छु` and does not say it is wrong

#### Scenario: Try again

- **WHEN** "Try again" is tapped after a success
- **THEN** the earlier text is gone and the Start state is shown, with the microphone off

#### Scenario: Nothing heard

- **WHEN** 8 seconds pass without speech, or the result is no speech or empty text
- **THEN** the microphone is off and the screen shows Nothing heard, and its button starts another try

#### Scenario: Slow first load

- **WHEN** the person taps the microphone, the model is not loaded yet, and the person speaks at once
- **THEN** the screen shows Getting ready and not Listening until the model is loaded, and the early speech is part of the text

#### Scenario: Text is being made

- **WHEN** the microphone has turned off and no result has come
- **THEN** the screen shows Writing, and "Not now" works

#### Scenario: Model cannot be loaded

- **WHEN** the voice process reports that the model could not be loaded
- **THEN** the screen shows Unavailable with no microphone button, "Not now" goes on, and the keyboard hides its mic key until the app's process restarts

#### Scenario: No microphone to tap

- **WHEN** the screen shows Microphone off or Unavailable
- **THEN** "Tap the microphone and speak." is not shown, and the title and sentence are where they are in the other states

#### Scenario: Opened after a load failure

- **WHEN** the screen is opened later in the same run of the app's process
- **THEN** it opens in Unavailable

#### Scenario: Microphone in use

- **WHEN** the person taps the microphone during a phone call and Android refuses audio focus
- **THEN** the screen shows "Another app is using the microphone" with its tip, and the button starts another try

#### Scenario: Memory low

- **WHEN** the person taps the microphone while Android reports low memory
- **THEN** the screen shows "Not enough free memory" with its tip, the voice process is not started, and the button starts another try

#### Scenario: Voice process ends

- **WHEN** the voice process dies while the screen is Listening or Writing
- **THEN** the microphone is off, the screen shows Failed, and another try can start

### Requirement: Practice wording comes from the shared file

The texts of the practice screen and the Help card SHALL be the English texts of
`shared/voice/strings.json`. Android SHALL fill in only: `{device}` with "phone", or
"tablet" when the smallest screen width is 600dp or more; `{press}` with "Tap";
`{settings}` with "Settings"; `{mic_app}` with "NepType"; `{mic_path}` with "Settings >
Permissions > Microphone"; and `{trigger}` with "Tap the microphone on the NepType
keyboard.", or, while the NepType keyboard is not turned on, "Turn on the NepType
keyboard, then tap the microphone on it." A test SHALL compare the app's texts with the
shared file. The Android app has no Nepali interface, so the shared Nepali texts SHALL
NOT be shown and this change SHALL NOT add one.

#### Scenario: Text changed only here

- **WHEN** a practice text in the app differs from the shared file in anything but the filled-in parts
- **THEN** the test fails and names the key

#### Scenario: Keyboard not turned on

- **WHEN** practice succeeds while the NepType keyboard is not turned on
- **THEN** the card says "Turn on the NepType keyboard, then tap the microphone on it."

#### Scenario: Phone set to Nepali

- **WHEN** the phone's language is Nepali
- **THEN** the practice screen is in English like the rest of the app, with the sentence to say in Devanagari

### Requirement: Dictating on the practice screen

Showing the screen SHALL NOT ask for the microphone, open it or start the voice process;
only the microphone button SHALL. When `RECORD_AUDIO` is not granted, that tap SHALL
show Android's own permission dialog directly, because the screen already says what the
microphone is for. When the person allows it and the screen is in front, the dictation
SHALL start without a second tap. When the answer is a denial, with or without Android having
shown its dialog, the screen SHALL show Microphone off. "Open Settings" SHALL open
Android's app details page for NepType. Coming back with the permission granted SHALL
show Start and SHALL NOT start listening. A dialog closed without an answer SHALL show
Start, except where "Denial and "don't ask again"" takes it as Android no longer asking: then the
screen SHALL show Microphone off.

A practice dictation SHALL be one phrase: it ends at Stop, at the 2.0-second pause after
speech, at the phrase length limit or after 8 seconds without speech. Losing audio focus
or the recorder SHALL finish it as in the keyboard. Going on, going back, closing the
guide, leaving the app, turning the screen off and rotation SHALL turn the microphone off
at once, cancel the session and drop its result.

The text SHALL be made with empty text around it, the person's word rule and digit
settings, and always in Nepali + EN; the person's typing mode SHALL NOT change. The text SHALL be shown read-only. It SHALL NOT be written to a file,
preferences, saved screen state, the typing pad's draft, learned words or the clipboard,
and SHALL be gone when the screen is left. Practice SHALL NOT note or send a
`voice_dictation` event or any other analytics event of its own.

#### Scenario: Only looking

- **WHEN** the screen is shown and "Not now" is tapped
- **THEN** no permission dialog appeared, the voice process was not started, and the keyboard's voice typing is as available as before

#### Scenario: Allowed

- **WHEN** the person taps the microphone for the first time and allows it in Android's dialog
- **THEN** the screen goes to Getting ready and then Listening without another tap

#### Scenario: Denied

- **WHEN** the person denies the microphone
- **THEN** the screen shows "Microphone is off" with "Open Settings" and "Not now", and no audio was captured

#### Scenario: Allowed in Settings

- **WHEN** the person taps "Open Settings", allows the microphone and comes back
- **THEN** the screen shows Start and the microphone is off until it is tapped

#### Scenario: Pause ends practice

- **WHEN** the person says the sentence and is quiet for 2 seconds
- **THEN** the microphone turns off and the text is shown without tapping Stop

#### Scenario: Left while listening

- **WHEN** the person taps "Not now" while the screen is Listening
- **THEN** the next page is shown, the microphone is off, and no text appears anywhere

#### Scenario: Nothing is kept

- **WHEN** the person practises with analytics allowed, goes on and opens the typing pad
- **THEN** the pad does not contain the text, no file or preference holds it, and no `voice_dictation` record exists for it

#### Scenario: English mode

- **WHEN** the app's typing mode is English or All Nepali and the person practises
- **THEN** the text is made as in Nepali + EN and the app's mode is unchanged

### Requirement: Voice typing in the app's settings

The Help screen SHALL have a "Voice typing" card with the "Beta" label, a switch, the
shared text `settings_text`, and, while the switch is on, "Practice voice typing", which opens the practice screen by itself. The switch SHALL be
the same setting as "Voice typing" in the keyboard's settings panel, on by default; a
change in one SHALL show in the other, and turning it off SHALL end a running dictation as
Cancel does. The card SHALL NOT be shown when voice typing is
unavailable for reasons 2, 3 or 4 of "Where voice typing is unavailable", or when the
build has voice typing turned off.

#### Scenario: Practise later

- **WHEN** "Practice voice typing" is tapped in Help
- **THEN** the practice screen opens without page marks, leaving it returns to Help, and the app's setup state is as before

#### Scenario: One setting

- **WHEN** the switch in Help is turned off
- **THEN** the keyboard shows no mic key, its settings panel shows "Voice typing" off, and "Practice voice typing" is not shown

#### Scenario: Unsupported device

- **WHEN** Help is opened on an `x86_64` build
- **THEN** there is no "Voice typing" card, and the line of "Setup and Help wording" is shown

### Requirement: Setup and Help wording

The app's privacy lines SHALL mention speech only where voice typing is offered, that is,
where none of reasons 2, 3 and 4 of "Where voice typing is unavailable" applies. There the
setup guide's privacy page SHALL say "Words you type or
say never leave your device.", its "Works offline" row SHALL say "Typing and voice typing
(Beta) never use the internet", and Help SHALL say "What you type or say never leaves your
phone, even with this on." under the analytics switch. Everywhere else all three SHALL keep
the wording they had before this change: "Words you type never leave your device.", "Typing
never uses the internet" and "What you type never leaves your phone, even with this on."
Help SHALL show "Voice typing (Beta) is not available on this device." where one of those
reasons applies, except when the build has voice typing turned off: then nothing in the app
SHALL mention voice typing. Wherever the app or keyboard introduces, describes or switches on voice typing,
the text SHALL carry "Beta" (in Nepali text, "बिटा"): the settings switch, the
permission explanation, the mic key's spoken name, the practice screen, the setup row,
the Help card and the Help line. The
two label words SHALL be the ones in the parent change's `shared/voice/strings.json`.
Announcements and problem messages shown during a dictation need no label.

#### Scenario: Privacy page

- **WHEN** the setup guide's privacy page is shown on a device where voice typing is offered
- **THEN** it shows "Words you type or say never leave your device." and "Typing and voice typing (Beta) never use the internet"

#### Scenario: Privacy page on an unsupported device

- **WHEN** the setup guide's privacy page is shown on an `x86_64` build
- **THEN** it shows "Words you type never leave your device." and "Typing never uses the internet"

#### Scenario: Build with voice typing turned off

- **WHEN** `VOICE_TYPING_ENABLED` is false and the setup guide, Help, the keyboard and its settings panel are opened
- **THEN** none of them mentions voice typing, and the privacy wording is as it was before this change

#### Scenario: Help on an unsupported device

- **WHEN** Help is opened on an `x86_64` build
- **THEN** it shows "Voice typing (Beta) is not available on this device." and "What you type never leaves your phone, even with this on."

#### Scenario: Every mention carries the label

- **WHEN** the settings switch, the permission explanation, the mic key's spoken name, the practice screen, the setup row, the Help card and the Help line are read
- **THEN** each shows or speaks "Beta", spelled as in `shared/voice/strings.json`

#### Scenario: Beta label with large text

- **WHEN** the font size is the largest and a text no longer fits on one line beside its "Beta" label
- **THEN** the label is shown whole under the text

#### Scenario: Help on a supported device

- **WHEN** Help is opened on a device where voice typing is available
- **THEN** it does not show that line

### Requirement: Accessibility of the practice screen

Every control of the practice screen SHALL have a spoken name and be at least 48dp in size.
The microphone button's spoken name SHALL be the shared text `start_label`, and
`stop_label` while it is Stop. The
level display SHALL be hidden from screen readers. While the microphone is
on the screen SHALL NOT make TalkBack speak by itself, because the speech would be
recorded. When Success, Nothing heard, Microphone off, Unavailable or
Failed is shown, it SHALL be announced.

#### Scenario: TalkBack result

- **WHEN** practice succeeds with TalkBack on
- **THEN** TalkBack reads "It works" and the text, and said nothing by itself while the microphone was on

### Requirement: Play Console declarations

The Play Console data safety form SHALL, before a release with voice typing is
published, keep "Voice or sound recordings" and every other audio data type as not
collected and not shared, and SHALL cover the `voice_dictation` event under the app
activity data it already declares for analytics. The store listing and the release
notes SHALL call voice typing "Beta" ("बिटा" in the Nepali listing) and say that it works
on the device with no internet. The reference device for Android is the Samsung Galaxy F62,
not measured yet; another real arm64 phone named in the pull request may take its place. Until the parent change's speed
and memory budgets have been measured on a real Android phone, the release notes SHALL also say that voice
typing's speed and memory use were not measured on real hardware. A run on an emulator
SHALL NOT be reported as such a measurement.

#### Scenario: Release checklist

- **WHEN** a release with voice typing is prepared
- **THEN** the pull request records that the data safety form, the listing text and the release notes match this requirement

#### Scenario: Tested on an emulator only

- **WHEN** voice typing has passed its device checks on an emulator and no real phone was measured
- **THEN** the pull request reports the budgets as unverified and the release notes say that speed and memory were not measured on real hardware

### Requirement: Privacy policy before the first Android mic key

A release of the Android keyboard with a mic key SHALL NOT be published until the
website's privacy policy, in English and in Nepali, has both parts the parent change's
`voice-privacy` spec requires. The voice typing section comes with the first platform to
ship a mic key, planned to be the Mac; this change SHALL add Android to
what that section names, in both languages, SHALL check that all of it is true for Android,
and SHALL carry the section if no platform has shipped it yet. The analytics part comes
with the first app that sends the `voice_dictation` event, planned to be Android; unless
another app already sends it, this change's pull request SHALL carry that part: the
statement about counts and ranges, the reworded existing sentences and the website tests
for them.

The policy SHALL say that the Android keyboard sends nothing itself and notes the ranges
of "Voice dictation counts", which the app sends when analytics is on, and that turning
analytics off deletes the ranges that have not been sent, as well as the dates. It SHALL
NOT say that a platform notes or sends voice typing ranges before that platform's app
does. The maintainer SHALL approve the final text in both languages.

#### Scenario: Mac shipped first

- **WHEN** the privacy pages already have the voice typing section and no app sends the event yet
- **THEN** this change's pull request names Android in the voice typing section and adds the analytics part, both in English and Nepali, and the website tests check for them

#### Scenario: Android ships first after all

- **WHEN** no platform has shipped a mic key and this change is released
- **THEN** its pull request carries both parts

#### Scenario: iPhone does not send the event yet

- **WHEN** the policy is published for the Android release and the iPhone app has no voice typing
- **THEN** the sentences about noting and sending voice typing ranges name Android only

### Requirement: Accessibility of voice typing

The mic key SHALL be exposed to TalkBack as a button named "Voice typing, Beta". Every panel
control SHALL be a labelled button of at least 48dp. The panel's titles, elapsed time,
partial text and problem messages SHALL be readable by TalkBack. The keyboard SHALL
announce "Voice typing finished" when a dictation ends by Done, silence or a limit, "Voice typing
cancelled" after a cancel, and the message of a problem. It SHALL NOT announce each
phrase while the microphone is on. Panel text and controls SHALL follow the
keyboard's light and dark colours.

#### Scenario: Mic key with TalkBack

- **WHEN** TalkBack focus moves to the mic key
- **THEN** it is read as "Voice typing, Beta, button" and double-tap opens the voice panel

#### Scenario: Result is announced

- **WHEN** a dictation ends by Done, silence or a limit, is cancelled or ends in a problem
- **THEN** TalkBack announces "Voice typing finished", "Voice typing cancelled" or the problem message

#### Scenario: Dark theme

- **WHEN** the system is in dark theme and the voice panel is open
- **THEN** the panel uses the keyboard's dark colours

### Requirement: An Android build has voice typing unless it is turned off for that build

One build value, the environment variable `NEPTYPE_VOICE`, SHALL decide whether an Android
build has voice typing: `1` or unset for yes, `0` for no. Any other value SHALL stop the
build with a message. It SHALL decide debug and release builds alike. A build with voice
typing SHALL stop when the model or the voice library of an ABI it packages is not staged.

A build without voice typing SHALL have `VOICE_TYPING_ENABLED` false and MUST NOT contain the
model, its asset pack, the voice library or its JNI library, the voice licence files, the
microphone permission or feature, or the voice process's service, and SHALL need none of the
voice files to be staged. What "Microphone permission is declared and optional", "Builds for
every ABI" and "Model delivery" require SHALL apply only to builds with voice typing. CI SHALL build a release of each kind and
check that each holds what fits it.

#### Scenario: Ordinary release

- **WHEN** `gradle bundleRelease` is run with `NEPTYPE_VOICE` unset
- **THEN** the bundle has the model, the voice libraries for every ABI and the microphone permission, and the package check passes

#### Scenario: Release without voice typing

- **WHEN** `gradle bundleRelease` is run with `NEPTYPE_VOICE=0`, also right after a build with voice typing
- **THEN** the check for a release without voice typing passes, and it fails for an ordinary release

#### Scenario: Debug build without voice typing

- **WHEN** `gradle assembleDebug` is run with `NEPTYPE_VOICE=0`, right after one with voice typing
- **THEN** the APK has no model, voice library, voice licence file or `RECORD_AUDIO`

#### Scenario: Voice files not staged

- **WHEN** a release is built with `NEPTYPE_VOICE` unset and the model or a voice library is missing
- **THEN** the build stops and names the missing file or the script that stages it

#### Scenario: Unknown value

- **WHEN** a build is run with `NEPTYPE_VOICE=yes`
- **THEN** it stops with a message before building

### Requirement: Before the first public Android release with voice typing

An Android release with voice typing SHALL NOT be public until the privacy policy names voice
typing on Android as "Privacy policy before the first Android mic key" requires, and the terms
for giving out the speech runtime's binaries have been settled by the maintainer. A test on a
real phone SHALL NOT be a condition; the release notes then say what "Play Console
declarations" requires.

#### Scenario: Policy not published

- **WHEN** a release with voice typing is ready and the website's policy does not name voice typing on Android
- **THEN** that release is not made public

#### Scenario: No real phone was measured

- **WHEN** every other condition is met and voice typing has run on an emulator only
- **THEN** the release may be public as Beta, and its notes say that speed and memory were not measured on a real phone
