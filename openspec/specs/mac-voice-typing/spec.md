# mac-voice-typing Specification

## Purpose
Voice typing in the NepType Mac input method and app: how it starts and stops, what it writes and when, its practice screen and settings, what it may never do with speech, and how it is built into or left out of a release.

## Requirements
### Requirement: A Mac release has voice typing unless it is turned off for that release

One build value, `NEPTYPE_VOICE`, SHALL decide whether a Mac build has voice typing: `1` for yes, `0` for no. `scripts/package-mac.sh`, for releases, and `scripts/build.sh`, for local builds and CI, SHALL build with it when the value is unset. Each script SHALL stop with a message on any other value. A build without voice typing MUST NOT contain the model, the runtime library, code of the voice library, the voice licence files, the microphone entitlement, a microphone usage description, a voice item or disabled voice line in the input menu, the voice settings, the practice screen, a voice typing entry in Typing Settings or a mention in the About text. In it Option-V SHALL reach the app as it did before this change, and typing SHALL be unchanged. The release script SHALL check the contents that fit the value and stop before notarization when they do not, and SHALL always record in the release manifest whether the build has voice typing, as true or false.

#### Scenario: Ordinary release

- **WHEN** `scripts/package-mac.sh` is run with `NEPTYPE_VOICE` unset, or with `NEPTYPE_VOICE=1`
- **THEN** the build has voice typing, all release checks of this spec run, and the release manifest says that it has voice typing

#### Scenario: Release without voice typing

- **WHEN** `scripts/package-mac.sh` is run with `NEPTYPE_VOICE=0`
- **THEN** it builds without voice typing, the release manifest says so, and the bundle has no `voice-model.bin`, no `libcactus.dylib`, no `NSMicrophoneUsageDescription` and no `audio-input` entitlement

#### Scenario: Local build

- **WHEN** `scripts/build.sh` is run with `NEPTYPE_VOICE` unset
- **THEN** the built app and input method have voice typing

#### Scenario: Using a build without voice typing

- **WHEN** a person uses a build without voice typing in a Nepali mode, opens the input menu, Typing Settings and About, finishes Keyboard setup and presses Option-V with the U.S. layout
- **THEN** none of them mentions voice typing, no practice screen opens, and `√` is typed

#### Scenario: Voice typing left in by mistake

- **WHEN** the release script runs without voice typing and the bundle holds `voice-model.bin` or a microphone usage description
- **THEN** it exits with an error before submitting anything for notarization

#### Scenario: Unknown value

- **WHEN** `scripts/package-mac.sh` is run with `NEPTYPE_VOICE=yes`
- **THEN** it exits with a message before building

### Requirement: Option-V and the input menu turn voice typing on and off

Where voice typing is offered, while NepType is the selected input source, pressing Option-V (Option alone, no Shift, Command or Control) SHALL turn voice typing on when it is idle and off when the microphone is on. An auto-repeat of Option-V or of Esc SHALL be consumed and ignored. Option-V pressed while a dictation is ending (the microphone has closed and a phrase is still being written) SHALL be consumed and do nothing. When a result was given up as late and the voice library has not yet returned from that work, turning voice typing on SHALL NOT open the microphone and SHALL show `Voice typing is still stopping. Try again in a moment.` The input menu SHALL contain the voice item, which does the same. Option-V MUST NOT be passed to the app and MUST NOT type a character. Option-Shift-V, Option-Z and Option-Shift-Z MUST keep their present behavior.

#### Scenario: Option-V starts listening

- **WHEN** voice typing is offered, the microphone is allowed, and the person presses Option-V in a text field
- **THEN** the microphone opens, the voice panel shows `Listening…`, and no character is inserted

#### Scenario: Option-V held down

- **WHEN** the person holds Option-V until the keyboard repeats
- **THEN** the microphone turns on once and stays on; the repeated key-downs change nothing and type nothing

#### Scenario: Option-V while the last phrase is being written

- **WHEN** the microphone has just been turned off, its last phrase is not yet inserted, and the person presses Option-V again
- **THEN** the key is consumed, no new dictation starts, and the phrase is inserted as usual

#### Scenario: Option-V turns it off and writes the phrase in progress

- **WHEN** the microphone is on, the person has spoken, and presses Option-V before pausing
- **THEN** the microphone closes and the text for that phrase (for example `म भोलि office जान्छु`) is inserted at the caret

#### Scenario: The menu item does the same

- **WHEN** the person chooses the voice item while idle, and chooses it again while the microphone is on
- **THEN** the first choice starts listening and the second turns it off and inserts the phrase in progress, exactly as Option-V does

#### Scenario: Other shortcuts are unchanged

- **WHEN** the person presses Option-Z, Option-Shift-Z or Option-Shift-V while idle
- **THEN** Option-Z and Option-Shift-Z switch modes as before and Option-Shift-V is not handled by voice typing

### Requirement: Voice typing is labelled Beta wherever the Mac introduces it

Every Mac surface that introduces voice typing or switches it on SHALL call it Beta: the voice item and every disabled or denied form of it, a `Beta` tag in the voice panel while the microphone is on, the first-use notice, the practice screen in every state except success, the voice typing entry in Typing Settings, the microphone usage description, and the Mac release notes of the release that adds it. Text in Nepali SHALL use `बिटा`.

#### Scenario: Menu and panel carry the label

- **WHEN** the input menu is opened where voice typing is offered, and then the microphone is turned on
- **THEN** the menu item reads `Voice typing (Beta, Option-V)` and the panel shows a `Beta` tag

#### Scenario: Release notes carry the label

- **WHEN** the release notes of the Mac release that adds voice typing are read in English and in Nepali
- **THEN** the English text calls voice typing `Beta` and the Nepali text calls it `बिटा`

### Requirement: A word being typed is finished before listening starts

When voice typing is turned on while a word is being composed, the input method SHALL first commit that word as Return would (the highlighted choice, without adding a newline) and only then start listening. It MUST NOT discard the word.

#### Scenario: Starting mid-word keeps the word

- **WHEN** the person types `namaste` so that `नमस्ते` is the highlighted choice and presses Option-V
- **THEN** `नमस्ते` is committed to the document, no newline is added, and listening starts

### Requirement: Dictation continues phrase by phrase with the microphone open

While the microphone is on, when the voice library reports end of speech, the input method SHALL finish that session, insert its text as its own insert, and start a new session at once without closing the microphone. Sessions SHALL be strictly one after another. Audio captured between the end of one session and the start of the next SHALL be fed to the new session, in order, and MUST NOT be dropped.

#### Scenario: Two phrases with a pause between

- **WHEN** the person says one phrase, pauses until the voice library reports end of speech, and says a second phrase without pressing a key
- **THEN** the first phrase is inserted during the pause, the microphone stays on, and the second phrase is inserted as a separate insert after its own pause

#### Scenario: Speech during the hand-over is kept

- **WHEN** the person starts the next phrase while the previous phrase is still being written
- **THEN** every audio buffer captured in that time is fed to the new session in the order it was captured

### Requirement: The microphone turns off by itself

The microphone SHALL turn off:

- when a session has been fed 8 seconds of audio without any speech (counted in audio fed, including audio held during a model load or a hand-over);
- when a session finishes with no speech;
- when a phrase reaches the length limit, after the text of that phrase has been inserted;
- 5 minutes after the dictation started, whatever is being heard;
- when no input device remains;
- when a session's result has not arrived 15 seconds after finishing was requested;
- when the voice library reports an error.

After 8 seconds of audio without speech or a session with no speech, the panel SHALL show `Didn't hear anything` if the dictation inserted nothing, otherwise `Voice typing off`. After the length limit it SHALL show `Voice typing off`. At the 5-minute cap the phrase in progress SHALL be finished and inserted and the panel SHALL show `Voice typing off after 5 minutes`. On device loss the phrase in progress SHALL be finished and inserted. On a late result or an error nothing more SHALL be inserted and the panel SHALL show `Voice typing couldn't finish`. In every case the listening panel SHALL stop showing Listening when the microphone turns off. If the audio configuration changes while an input device remains, capture SHALL continue in the new format and the dictation MUST NOT end because of the change. If capture then gives no audio for 3 seconds, that SHALL count as device loss, or as a microphone that cannot be opened if there was no audio since the start.

#### Scenario: Nothing said at all

- **WHEN** the person presses Option-V and says nothing for 8 seconds
- **THEN** the microphone closes, nothing is inserted, and the panel shows `Didn't hear anything`

#### Scenario: Silence after some phrases

- **WHEN** the person dictates two phrases and then says nothing for 8 seconds in the next session
- **THEN** the microphone closes, both phrases stay in the document, and the panel shows `Voice typing off`

#### Scenario: Phrase length limit

- **WHEN** the voice library reports that the phrase length limit was reached
- **THEN** the text heard so far is inserted, the microphone turns off, no new session starts, and the panel shows `Voice typing off`

#### Scenario: A session hears no speech after a phrase

- **WHEN** one phrase has been inserted and the next session finishes with no speech
- **THEN** nothing more is inserted, the first phrase stays, the microphone turns off, and the panel shows `Voice typing off`

#### Scenario: Five minutes

- **WHEN** the microphone has been on for 5 minutes and the person is in the middle of a phrase
- **THEN** that phrase is finished and inserted, the microphone turns off, and the panel shows `Voice typing off after 5 minutes`

#### Scenario: Phrases do not restart the five minutes

- **WHEN** the person dictates a phrase every 20 seconds
- **THEN** the microphone still turns off 5 minutes after it was turned on

#### Scenario: Microphone unplugged

- **WHEN** the only input device disappears while the person is speaking
- **THEN** the dictation ends and the text heard so far in that phrase is inserted

#### Scenario: Headset changes format after start

- **WHEN** the audio configuration changes just after listening starts and an input device is still present
- **THEN** the dictation keeps listening and audio from the new format is fed in order

#### Scenario: Result is late

- **WHEN** finishing a session was requested and no result arrives for 15 seconds
- **THEN** the session is cancelled, the microphone is off, nothing is inserted for it, and the panel shows `Voice typing couldn't finish`

#### Scenario: A new start while a late result is still running

- **WHEN** a result was given up after 15 seconds, the voice library has not returned, and the person presses Option-V
- **THEN** the microphone stays closed, no session starts, and the panel shows `Voice typing is still stopping. Try again in a moment.`; once the library has returned, Option-V works again

#### Scenario: Library error

- **WHEN** the voice library reports an error during a dictation
- **THEN** the microphone closes, nothing more is inserted, and the panel shows `Voice typing couldn't finish`

### Requirement: Everything captured before a deliberate stop is written

When the microphone is turned off by Option-V, the voice item, a held key, the 5-minute cap or loss of the input device, the input method SHALL still transcribe and insert all audio captured up to that moment: the phrase being written first, then any audio held for the next session as one last phrase. The dictation ends, and held keys are handled, only after that.

#### Scenario: Stop during a hand-over

- **WHEN** the person speaks, pauses, starts another phrase while the first is being written, and presses Option-V
- **THEN** the first phrase is inserted, then the second, and only then does the panel go away

### Requirement: Esc discards the phrase in progress and leaves the document unchanged

While the microphone is on or a result is outstanding, Esc SHALL turn the microphone off and discard the phrase in progress without inserting it. The document, the selection and the caret MUST be exactly as they were before Esc; phrases already inserted stay. Characters the person typed during the dictation are not part of the phrase: they SHALL still be entered, as the requirement on held keys says. Esc MUST NOT be passed to the app.

#### Scenario: Esc on the first phrase

- **WHEN** the person selects a word, starts voice typing, speaks without pausing, and presses Esc
- **THEN** the microphone closes, the panel goes away, the document text is unchanged and the same word is still selected

#### Scenario: Esc after an inserted phrase

- **WHEN** one phrase has been inserted, the person is speaking a second, and presses Esc
- **THEN** the first phrase stays, nothing is inserted for the second, and the microphone closes

### Requirement: The document is changed only by finished phrases

While a phrase is being spoken or written, the input method MUST NOT insert text or set marked text in the document for it. Partial text from the voice library SHALL be shown only in the voice panel and MUST NOT be inserted at any time.

#### Scenario: Partial text stays in the panel

- **WHEN** the microphone is on and the voice library reports committed text `म भोलि` and pending text `office`
- **THEN** the panel shows `म भोलि office` and the document's text, marked range and selection are unchanged

#### Scenario: Partial text is never inserted

- **WHEN** the panel shows `म भोलि` and the phrase is discarded, fails or times out
- **THEN** nothing is inserted for that phrase

### Requirement: Each phrase arrives as one insert at the caret

When a session finishes with a non-empty transcript, the input method SHALL read the text around the caret from the client at that moment, pass the transcript, that text, the current typing mode and the four flag values (the two voice settings, the effective Nepali digits setting and the "Space before ।" setting) to the typing engine's voice text call, and insert the engine's output with exactly one InputMethodKit insert at the current selection in the client that started the dictation. Where the app returns no text around the caret, the first phrase of a dictation SHALL be processed with empty context and each later phrase with the previous phrase's inserted text as the text before the caret. The insert SHALL replace a selection as typing does, the caret SHALL end immediately after the inserted text, and the input method MUST NOT alter the engine's output. When the voice text call returns NULL for a transcript that is not blank, the transcript itself SHALL be inserted unchanged in that one insert, with no as-heard offer. After a dictation ends, the next typed letter SHALL start a new word. Dictated text MUST NOT be offered by `Report a wrong word…`.

#### Scenario: A letter typed after dictated text starts a new word

- **WHEN** the text after the caret is `।`, the phrase `घर` has therefore been inserted with no space after it, the dictation has ended and the person types `ma`
- **THEN** `ma` is composed as a new word and `घर` is not re-opened or changed

#### Scenario: Engine gives no result

- **WHEN** a phrase finishes with the transcript `म भोलि आउँछु` and the engine's voice text call returns NULL
- **THEN** the client receives exactly one insert, `म भोलि आउँछु`, and no `Tab: as heard` offer is shown

#### Scenario: App that hides its text

- **WHEN** the app returns no text around the caret and two phrases are dictated
- **THEN** each is inserted once, the second is spaced from the first, and no `Tab: as heard` offer is shown

#### Scenario: One insert, caret after the text

- **WHEN** the document is `आज` with the caret at the end and the engine's output for the phrase is ` म office जान्छु `
- **THEN** the client receives exactly one insert, the document is `आज म office जान्छु `, and the caret is at the end

#### Scenario: The second phrase sees the first as context

- **WHEN** a first phrase has been inserted and a second phrase finishes
- **THEN** the engine is given text before the caret that ends with the first phrase, and the second phrase is inserted with one further insert

#### Scenario: A selection is replaced

- **WHEN** the word `भोलि` is selected and the engine's output is `आज`
- **THEN** the selected word is replaced by `आज` in one insert

#### Scenario: Context is read when the phrase ends

- **WHEN** the person starts voice typing, clicks at another place in the same field while speaking, and pauses
- **THEN** the engine is given the text around the new caret position and the output is inserted there

#### Scenario: The typing mode is passed

- **WHEN** a phrase finishes while the input method is in All Nepali mode
- **THEN** the engine's voice text call receives the All Nepali mode value

#### Scenario: Undo removes dictated text without touching earlier text

- **WHEN** voice typing has inserted two phrases into a TextEdit document after existing text, and the person presses Command-Z until the dictated text is gone
- **THEN** the dictated phrases are removed, the earlier text is unchanged, and the number of Command-Z presses needed is recorded for that app

### Requirement: The transcript as heard is one Tab away

When the engine's result carries its as-heard candidate (the insert text built from the unchanged transcript, with the engine's spacing), the input method SHALL show `Tab: as heard` in the voice panel after the insert, whether or not the microphone is still on. Where the app does not let the input method read the text before the caret, no offer SHALL be shown; the same applies when there is no text before the caret and the app does not report the caret right after the inserted phrase. For 5 seconds, while the caret is still immediately after the inserted phrase, Tab without modifiers SHALL replace that phrase with the candidate exactly, and Tab again SHALL swap back; this SHALL work while the microphone is still on, without turning it off, and after it has turned off. The offer is for the latest phrase only: the next inserted phrase, any other key or leaving the field SHALL end it. When the result carries no such candidate, no offer is shown and Tab is treated as any other key. The input method MUST NOT use the raw transcript for the swap.

#### Scenario: Tab restores what was heard

- **WHEN** the document is `आज`, the engine's output is ` phone ` with the as-heard candidate ` फोन `, the hint shows `Tab: as heard`, and the person presses Tab within 5 seconds
- **THEN** the document becomes `आज फोन ` with both spaces kept, and a second Tab brings `आज phone ` back

#### Scenario: Tab while still listening

- **WHEN** the offer is showing, the microphone is still on, and the person presses Tab
- **THEN** the swap happens and the microphone stays on

#### Scenario: The offer ends on another key

- **WHEN** the offer is showing after the dictation has ended and the person types a letter
- **THEN** the offer closes and the letter starts a new word as normal

#### Scenario: No offer when nothing changed

- **WHEN** the engine's result has no as-heard candidate, including when the output differs from the raw transcript only by added spacing
- **THEN** no `Tab: as heard` hint is shown

### Requirement: Keys pressed during a dictation are not applied before the dictated text

While the microphone is on or a result is outstanding, a key-down delivered to the input method, other than Option-V, Esc and a Tab that swaps an active as-heard offer, SHALL turn the microphone off and SHALL be held and not passed to the app. When the dictation has ended, every character typed meanwhile SHALL be entered after all dictated text, in the order typed, exactly as if typed then, including characters typed with Option. No typed character SHALL be lost, whatever other keys were pressed between, and also when the dictation ends without inserting anything.

Held keys that type no character SHALL be handled as follows. Delete without modifiers SHALL remove the last held character, and SHALL do nothing when none is left; it MUST NOT delete dictated or earlier text. Return, keypad Enter and Tab MUST NOT be applied, and between two held characters SHALL become one space. Every other such key MUST NOT be applied. When any held key was not applied, the panel SHALL show the notice `Some keys pressed during voice typing were not applied` once the text is in.

If the client that started the dictation is deactivated while characters are held, they SHALL be written into that client before it is released, and MUST NOT be written into any other client. Only when that client no longer accepts text, or the input method can no longer verify that it is the same client, may they be discarded. A request to change the typing mode (Option-Z, Option-Shift-Z or the input menu) is not a held key: it SHALL turn the microphone off, outstanding phrases SHALL be written with the mode the dictation had, and the mode SHALL change after that. Characters typed before the mode change SHALL be entered in the mode the dictation had, and characters typed after it in the new mode. Keys that macOS or the app handles without delivering them to the input method are outside this requirement.

#### Scenario: A letter typed while listening

- **WHEN** the person is speaking, types `a`, and the engine's output for the phrase is `म भोलि `
- **THEN** the microphone closes, `म भोलि ` is inserted first, and `a` then starts a new word as normal typing

#### Scenario: Return while listening does not send early

- **WHEN** the person is speaking in a chat field and presses Return
- **THEN** the microphone closes, the dictated text is inserted, and Return is not passed to the app

#### Scenario: Keys that were not applied are announced

- **WHEN** the person presses Return while a phrase is being spoken and the dictated text has been inserted
- **THEN** the panel shows `Some keys pressed during voice typing were not applied`

#### Scenario: Mode changed from the menu while listening

- **WHEN** the microphone is on in Nepali + EN mode and the person chooses English from the input menu while speaking
- **THEN** the microphone turns off, the phrase in progress is written as Nepali + EN text, and the mode is then English

#### Scenario: Characters around a mode change

- **WHEN** while a phrase is being written in Nepali + EN mode the person types `ma`, presses Option-Z and types `ok`
- **THEN** after the dictated text `ma` is handled as Nepali + EN typing, the mode changes to English, and `ok` is entered in English mode

#### Scenario: Delete corrects what was typed meanwhile

- **WHEN** while a phrase is being written the person types `helo`, presses Delete, then types `lo`
- **THEN** after the dictated text `hello` is handled as typing, the dictated text is unchanged, and no notice is shown

#### Scenario: Delete with nothing typed

- **WHEN** while a phrase is being written the person presses Delete and then types `ma`
- **THEN** the dictated text is inserted whole, `ma` is then handled as typing, and the panel shows `Some keys pressed during voice typing were not applied`

#### Scenario: Characters typed after Return are kept

- **WHEN** while the person is speaking they type `ma`, press Return and type `ghar`
- **THEN** after the dictated text `ma ghar` is handled as typing, no newline is added, nothing is sent, and the panel shows `Some keys pressed during voice typing were not applied`

#### Scenario: Focus changes with characters held

- **WHEN** the person types `ma` while a phrase is being written and clicks into another app before the phrase arrives
- **THEN** the phrase is discarded, `ma` is written in the field where it was typed, and nothing is written in the other app

#### Scenario: Typing keys survive a dictation with nothing heard

- **WHEN** the person presses Option-V, types `k` before saying anything, and the session reports no speech
- **THEN** nothing is inserted by voice typing and `k` is then handled as normal typing

### Requirement: Voice typing never writes into another client

A dictation SHALL belong to the client that started it. If that client is deactivated, another client is activated, the input source changes, a key arrives from a different client, or the input method is in its blocked-activation state, the microphone SHALL turn off, the phrase in progress SHALL be discarded, and no dictated text SHALL be inserted anywhere. Characters typed during the dictation SHALL be written only into the client they were typed in, as the requirement on held keys says. The panel SHALL then show `Voice typing stopped`. A move between two fields of one app that macOS does not report to the input method cannot be detected: the dictation then goes on at the caret as it is. The pull request SHALL name the checked apps in which that happens.

#### Scenario: Switching apps while listening

- **WHEN** voice typing is listening in one app and the person switches to another app
- **THEN** the microphone closes, no text is inserted in either app, and the panel shows `Voice typing stopped`

#### Scenario: Result arrives after the client changed

- **WHEN** a phrase is being written and the client is deactivated before the transcript arrives
- **THEN** the transcript is discarded and not inserted

### Requirement: Voice typing does nothing under secure input

While macOS secure event input is on, turning voice typing on by shortcut or menu SHALL NOT record: the microphone MUST NOT open, the listening panel MUST NOT show, and no text is inserted. The panel SHALL instead show the notice `Voice typing is off while secure input is on`. If secure input turns on during a dictation, the microphone SHALL turn off within 1 second, the phrase in progress SHALL be discarded, and the same notice shown.

#### Scenario: Start is refused in a password field

- **WHEN** secure input is on and the person chooses the voice item from the input menu
- **THEN** the microphone stays closed, the field is unchanged, and the only thing shown is the notice `Voice typing is off while secure input is on`

#### Scenario: Another app holds secure input

- **WHEN** secure input is held by another app and the person presses Option-V in an ordinary text field
- **THEN** the key is consumed, nothing is recorded, and the notice is shown

#### Scenario: Secure input begins mid-dictation

- **WHEN** the microphone is on and secure input turns on
- **THEN** within 1 second the microphone closes, nothing is inserted, and the notice is shown

### Requirement: Voice typing starts only on a deliberate action, because the Mac cannot read field kinds

A Mac input method cannot tell what kind of field the caret is in, other than through secure input. The input method therefore SHALL NOT show any always-visible voice control, SHALL start voice typing only when the person presses Option-V, chooses the voice item or clicks the microphone button of the practice screen, MUST NOT start or resume it by itself, and MUST NOT guess a field's kind from the app or from surrounding text. This is how the Mac meets the core's exception for desktop input methods, which may offer voice typing in a field of unknown kind only from a deliberate shortcut, button or menu choice.

#### Scenario: No voice control without a request

- **WHEN** NepType is the selected input source and the person types in any field without pressing Option-V or opening the input menu
- **THEN** no voice control, panel or microphone activity appears

#### Scenario: A field of unknown kind

- **WHEN** the person presses Option-V in a browser's address bar, where secure input is off
- **THEN** voice typing starts as in any other field, and the dictated phrase is one insert that Undo removes

#### Scenario: Focus moves to another field

- **WHEN** the microphone is on, the person clicks into a different field and macOS reports the change to the input method
- **THEN** the microphone turns off and voice typing does not start in the new field until the person asks again

### Requirement: The voice panel shows that the microphone is on

From the moment the microphone opens until it closes, a floating panel SHALL be visible near the caret, or at the bottom centre of the main screen when the app reports no caret position. It SHALL show a microphone symbol, a `Beta` tag, the keys `⌥V Done · Esc Cancel`, and one text line: the partial text of the current phrase, `Listening…` while there is none, or `Writing…` while a phrase is being written. When the voice library gives no partial text, the microphone symbol SHALL still show whether speech is being heard. After the microphone has closed and a result is outstanding, the panel SHALL show `Writing…` without the microphone symbol. The panel MUST NOT take keyboard focus from the app. The candidate panel and shortcut hints SHALL be hidden while it is shown. Partial text SHALL be refreshed at most 5 times a second. Notices shown in the panel SHALL go away after 4 seconds or on the next key press. The microphone turning on and turning off SHALL each be announced to VoiceOver. During a practice the panel and its notices SHALL NOT be shown; the practice screen shows the state instead.

#### Scenario: Panel while listening

- **WHEN** listening starts in a text field that reports its caret position
- **THEN** the panel appears under the caret with the microphone symbol, the `Beta` tag, `Listening…` and `⌥V Done · Esc Cancel`, and the text field keeps keyboard focus

#### Scenario: Panel between phrases

- **WHEN** a phrase is being written while the microphone is still on
- **THEN** the panel shows `Writing…` and the microphone symbol is still shown

#### Scenario: No caret position

- **WHEN** listening starts in an app that reports an empty caret rectangle
- **THEN** the panel appears at the bottom centre of the main screen

#### Scenario: No partial text at all

- **WHEN** the voice library reports speech in progress but empty committed and pending text
- **THEN** the panel shows `Listening…` and the microphone symbol shows that speech is being heard

#### Scenario: The microphone symbol never outlives the microphone

- **WHEN** a dictation ends for any reason
- **THEN** the microphone is closed and the panel is gone or shows `Writing…` or a notice without the microphone symbol

### Requirement: The input method asks for the microphone only when voice typing is turned on

The input method SHALL request microphone access only when the person turns voice typing on and access has not been decided. It MUST NOT request access at launch, at install or when the input source is selected. Its own `Info.plist` SHALL contain `NSMicrophoneUsageDescription` with the text `NepType voice typing (Beta) turns your speech into Nepali text on this Mac. Audio never leaves your Mac and is not saved.` The main NepType app MUST NOT declare a microphone usage description or request microphone access. After the person allows access, listening MUST NOT start by itself; the panel SHALL show `Voice typing (Beta) is ready. Press Option-V to start.`, or the practice screen its start state when the request came from there.

#### Scenario: First use shows the system prompt

- **WHEN** microphone access is undecided and the person presses Option-V
- **THEN** macOS shows its microphone prompt naming `NepType Nepali` with the usage text, and no recording starts

#### Scenario: Allowing does not start recording

- **WHEN** the person clicks Allow on that prompt
- **THEN** the microphone stays closed and the panel shows `Voice typing (Beta) is ready. Press Option-V to start.`

#### Scenario: No prompt without a request

- **WHEN** the input method is installed, launched and selected, and the person types without pressing Option-V
- **THEN** no microphone prompt appears

### Requirement: Denied microphone access leaves typing working and says how to allow it

When microphone access is denied or restricted, turning voice typing on SHALL NOT record. The panel SHALL show `NepType can't use the microphone. Allow "NepType Nepali" in System Settings → Privacy & Security → Microphone.` and the voice item SHALL read `Allow microphone for voice typing (Beta)…` and open the Microphone privacy pane of System Settings. Typing, modes and all other shortcuts SHALL work as before. The input method MUST NOT show the notice at any time other than a start attempt.

#### Scenario: Option-V after denial

- **WHEN** microphone access is denied and the person presses Option-V
- **THEN** the microphone stays closed, the panel shows the notice, and no character is inserted

#### Scenario: Menu opens System Settings

- **WHEN** microphone access is denied and the person chooses `Allow microphone for voice typing (Beta)…`
- **THEN** System Settings opens at Privacy & Security → Microphone

#### Scenario: Typing is unaffected

- **WHEN** microphone access is denied and the person types `namaste` and presses Space
- **THEN** `नमस्ते ` is written as before

### Requirement: Audio is captured as mono float at a rate the voice library accepts and stays in memory

While the microphone is on, the input method SHALL capture the default input device with system voice processing at its default, mix the audio to one channel of 32-bit float, and feed it to the voice library in order, from one thread at a time, in chunks of 20 ms to 1 s. When the device rate is 16000, 44100 or 48000 Hz a session SHALL be started at that rate and fed at it; at any other device rate the audio SHALL be converted to 16000 Hz first. A session keeps the rate it was started with: if the device's format changes during a session, audio SHALL be converted to that session's rate until the next session starts. Audio and transcripts MUST NOT be written to disk, logged, put on the clipboard, stored in preferences or sent to any other process or network address. The microphone SHALL be open only between a deliberate turn-on and the dictation's end. When there is no input device, turning voice typing on SHALL show `No microphone found.` and record nothing. When there is one but it cannot be opened, or gives no audio within 3 seconds, the attempt SHALL end with nothing inserted and the panel SHALL show `Couldn't open the microphone. Check your Mac's sound settings, then try again.`

#### Scenario: 48 kHz stereo input is passed at its rate

- **WHEN** the capture function is given 1 second of 48000 Hz two-channel audio
- **THEN** it returns 48,000 single-channel float samples and the session is started at 48000 Hz

#### Scenario: 44.1 kHz mono input is passed at its rate

- **WHEN** the capture function is given 1 second of 44100 Hz single-channel audio
- **THEN** it returns 44,100 single-channel float samples and the session is started at 44100 Hz

#### Scenario: An unusual rate is converted to 16 kHz

- **WHEN** the capture function is given 1 second of 96000 Hz audio
- **THEN** it returns 16,000 single-channel float samples, within 1 percent, and the session is started at 16000 Hz

#### Scenario: Microphone closes on every end

- **WHEN** a dictation ends by Option-V, the voice item, Esc, another key, silence, a late result, a client change, secure input, device loss or an error
- **THEN** the audio source has been stopped at that moment and is not running afterwards

#### Scenario: No input device

- **WHEN** the Mac has no audio input device and the person presses Option-V
- **THEN** the panel shows `No microphone found.` and nothing is recorded

#### Scenario: Microphone cannot be opened

- **WHEN** an input device exists, capture fails to start, and the person pressed Option-V
- **THEN** no session starts, nothing is inserted, the audio source is stopped, and the panel shows `Couldn't open the microphone. Check your Mac's sound settings, then try again.`

### Requirement: Voice work never delays typing and the model loads on first use

The model SHALL NOT be loaded until voice typing is first turned on. Model loading and finishing a session MUST run off the main thread, and cancelling MAY be requested from the main thread while a finish is waiting. Listening SHALL begin as soon as the microphone opens; audio captured while the model loads SHALL be held in memory and fed, in order, once the first session can start, including when the person turns the microphone off before the load completes. A session SHALL be destroyed only after its finish has returned and no other call on it is in progress, and no call SHALL reach it afterwards. If the model fails to load, the microphone SHALL be closed, held audio dropped, nothing inserted, and the panel SHALL show `Voice typing isn't available. Reinstall NepType.`

#### Scenario: Speech during model load is kept

- **WHEN** the first dictation starts, the model takes 3 seconds to load, and audio arrives during those 3 seconds
- **THEN** all of that audio is fed to the voice library, in order, once the model is ready

#### Scenario: Turning off before the model is ready

- **WHEN** the person presses Option-V twice within 1 second on first use, speaking in between, and the model is still loading
- **THEN** the panel shows `Writing…`, the held audio is fed after the load, and the phrase is then finished and inserted normally

#### Scenario: Not loaded before first use

- **WHEN** the input method has been typing without voice typing ever being turned on
- **THEN** the voice library has not been asked to load the model

#### Scenario: Cancel while a finish waits

- **WHEN** a phrase is being written off the main thread and the person presses Esc
- **THEN** the session is cancelled at once from the main thread and its result, when the finish returns, is not inserted

#### Scenario: Calls while a session is destroyed

- **WHEN** partial text is read, audio is fed and Esc is pressed while a finished session is being destroyed
- **THEN** none of those calls reaches the voice library after the session is destroyed, and nothing crashes

#### Scenario: Load failure

- **WHEN** the voice library refuses the model file on first use
- **THEN** the microphone closes, nothing is inserted, and the panel shows `Voice typing isn't available. Reinstall NepType.`

### Requirement: Voice typing is offered on Apple silicon Macs, with its files present, in the Nepali modes

Voice typing SHALL be offered on Apple silicon Macs when the conditions of "offered" hold. It SHALL be turned off on Intel Macs until the requirement "Intel Macs get voice typing only after a test on a real one" is met; one build value SHALL name the architectures that have it. Where it is turned off, the practice screen, the voice settings and the mention in the About text SHALL be absent as well. Where voice typing is not offered, Option-V MUST NOT be handled by NepType (the key reaches the app as it does today), the microphone MUST NOT be requested, all typing behavior SHALL be unchanged, and the input menu SHALL show one disabled line in place of the voice item: `Voice typing (Beta) isn't available on this Mac` where the voice library reports it is not supported or voice typing is turned off for Intel Macs; `Voice typing (Beta) needs macOS N or later`, with the voice minimum in place of N, on an older macOS; `Voice typing (Beta) isn't available. Reinstall NepType.` where the library is supported but the model file is not in the bundle, the voice library refused the runtime library path at start, or a load has failed in this process; `Voice typing (Beta) is off. Turn it on in NepType → Typing Settings.` where only the person's switch prevents it; and `Voice typing (Beta) works in the Nepali modes. For English, use macOS Dictation (a macOS feature).` in English mode. The input method MUST NOT start macOS Dictation itself. If the typing mode is changed during a dictation, by key or by menu, the microphone SHALL turn off.

#### Scenario: Option-V on an Intel Mac

- **WHEN** a person on an Intel Mac with the release build presses Option-V in a Nepali mode with the U.S. layout
- **THEN** NepType does not handle the key, `√` is typed as it was before voice typing, no microphone prompt appears, and typing in every mode is unchanged

#### Scenario: Intel Mac menu

- **WHEN** the input menu is opened on an Intel Mac with the release build
- **THEN** it shows the disabled line `Voice typing (Beta) isn't available on this Mac`, and no voice item and no voice choices

#### Scenario: Intel Mac app

- **WHEN** Keyboard setup is finished and Typing Settings and About are opened in the release build on an Intel Mac
- **THEN** no practice screen opens, Typing Settings has no voice typing entry, and the About text does not mention voice typing

#### Scenario: Voice library not supported

- **WHEN** the voice library reports that it is not supported and the input menu is opened and Option-V is pressed with the U.S. layout
- **THEN** the menu shows the disabled line `Voice typing (Beta) isn't available on this Mac` and no voice item, NepType does not handle the key and `√` is typed as today

#### Scenario: macOS older than the voice minimum

- **WHEN** the voice minimum has been raised to 14.0 and the input method runs on macOS 13
- **THEN** the input method starts, typing works as today, the menu shows the disabled line `Voice typing (Beta) needs macOS 14.0 or later`, and Option-V types `√`

#### Scenario: Runtime library file missing on an Intel Mac

- **WHEN** the runtime library file is absent from the input method's bundle on an Intel Mac, in a build with voice typing on for Intel
- **THEN** the voice library refuses the path with its runtime-library error code, the input method starts, typing in every mode works as today, the menu shows the disabled line `Voice typing (Beta) isn't available. Reinstall NepType.`, Option-V is not handled and no microphone prompt appears

#### Scenario: Runtime library cannot be loaded

- **WHEN** the runtime library file is present on an Intel Mac, in a build with voice typing on for Intel, but the first load of the voice library returns the runtime-library error code
- **THEN** the microphone closes, nothing is inserted, the panel shows `Voice typing isn't available. Reinstall NepType.`, typing continues to work, and voice typing is not offered again until the input method restarts

#### Scenario: Model missing

- **WHEN** the model file is absent from the bundle and the input menu is opened
- **THEN** it shows the disabled line `Voice typing (Beta) isn't available. Reinstall NepType.` and Option-V is not handled

#### Scenario: English mode

- **WHEN** the input method is in English mode and the person opens the input menu and then presses Option-V
- **THEN** the menu shows the disabled English-mode line naming macOS Dictation as a macOS feature, and Option-V is not handled by NepType

#### Scenario: Switching to English while listening

- **WHEN** the microphone is on and the person presses Option-Z
- **THEN** the microphone turns off, the phrase in progress is inserted, and the mode then changes to English

### Requirement: Two voice settings are kept by the input method and are on by default

The input method SHALL store two settings, `English words in English` and `Numbers as digits`, both on when never changed, show them in the input menu as checkable items `Voice: English words in English` and `Voice: numbers as digits` wherever the voice item is shown, and pass them to the engine's voice text call on every phrase as flag bit 0 (value 1) and flag bit 1 (value 2). It SHALL also pass, as flag bit 2 (value 4), the effective value of its existing Nepali digits setting for the current mode, which is off in English, and, as flag bit 3 (value 8), its "Space before ।" setting; voice typing adds no menu item for either. The stored values SHALL persist across restarts of the input method. The input method MUST NOT itself change words, numbers or digits. Once `shared/voice/strings.json` holds the labels of these settings, the items SHALL take them from there, after `Voice: `. Where Mac text about these settings is written in Nepali, it SHALL use the labels `अङ्ग्रेजी शब्द अङ्ग्रेजीमै` and `सङ्ख्या अङ्कमा`.

#### Scenario: Defaults in Nepali + EN

- **WHEN** neither setting has ever been changed, the mode is Nepali + EN and a phrase finishes
- **THEN** both items are checked and the engine's voice text call receives flags value 3

#### Scenario: All Nepali with Nepali digits on

- **WHEN** the mode is All Nepali, the Nepali digits item is checked and a phrase finishes
- **THEN** the engine's voice text call receives flags value 7

#### Scenario: All Nepali with Nepali digits off

- **WHEN** the mode is All Nepali, the person has unchecked the Nepali digits item and a phrase finishes
- **THEN** the engine's voice text call receives flags value 3

#### Scenario: Nepali + EN with Nepali digits on

- **WHEN** the mode is Nepali + EN, the person has checked the Nepali digits item there and a phrase finishes
- **THEN** the engine's voice text call receives flags value 7

#### Scenario: Turning one off is passed to the engine

- **WHEN** the mode is Nepali + EN, the person unchecks `Voice: numbers as digits` and then finishes a phrase
- **THEN** the engine's voice text call receives flags value 1

#### Scenario: Settings persist

- **WHEN** the person unchecks `Voice: English words in English` and the input method restarts
- **THEN** the item is still unchecked

#### Scenario: Space before the purnabiram

- **WHEN** the voice settings are unchanged, the mode is Nepali + EN, "Space before ।" is on and a phrase finishes
- **THEN** the engine's voice text call receives flags value 11

### Requirement: The Mac input method sends no voice analytics

The Mac input method and app have no analytics, so the core's `voice_dictation` event is not sent from the Mac. This change MUST NOT add an analytics event, a network request or a network entitlement for voice typing. The voice library's model identifier SHALL be readable in the input menu (the voice item's tooltip, or a disabled menu line where the system shows no tooltips there) so it can be quoted in a bug report, and MUST NOT be sent anywhere.

#### Scenario: A dictation makes no network request

- **WHEN** a dictation is started, used and ended
- **THEN** the input method opens no network connection and records no event

#### Scenario: Model identifier is readable

- **WHEN** the person opens the input menu and points at the voice item
- **THEN** the model identifier the voice library reports can be read there, as the item's tooltip or, where the system shows no tooltips on that menu, as a disabled menu line

### Requirement: The privacy policy covers voice typing on the Mac

As part of the first Mac release with voice typing turned on, before its download is public and not when this change is merged, the published privacy policy SHALL get a voice typing section, in English and in Nepali, that names the Mac and says that speech is turned into text on the device, that audio is not stored and is not sent anywhere, that the speech model ships with the app, that the microphone is used only while voice typing is active, and that voice typing is a beta feature. This change MUST NOT add a statement about voice typing analytics and MUST NOT reword the policy's existing statements, except the line that gives the policy's date, which SHALL change when the section is published.

#### Scenario: Section in both languages

- **WHEN** the website's privacy pages are built for the first Mac release with voice typing
- **THEN** the English and the Nepali page each contain the five statements, and the website tests check for them

#### Scenario: Merged but not released

- **WHEN** the website is built after this change is merged and before the first Mac release with voice typing is being published
- **THEN** the privacy pages are the same as before this change

#### Scenario: Section forgotten

- **WHEN** the website's Mac release data says the release has voice typing and the section is still hidden
- **THEN** the website tests fail, so the site is not deployed

#### Scenario: Release data does not say

- **WHEN** the website's Mac release data has no voice typing field, or one that is not true or false
- **THEN** the website tests fail, so the site is not deployed

#### Scenario: No analytics wording yet

- **WHEN** the privacy pages before and after the section is published are compared
- **THEN** the only differences are the added voice typing section and the policy's date, and the section does not say that voice typing sends analytics

### Requirement: The model ships once, under a neutral name, inside the input method bundle

The staged model file SHALL be packaged as `NepType Input.app/Contents/Resources/voice-model.bin`, stored uncompressed, and SHALL be read from the running input method's own bundle. `NepType.app` MUST NOT contain a second copy outside the nested input method. The model MUST NOT be downloaded at run time. No Mac source file, build script or bundle file other than those staged by the core SHALL contain the model's name, size or hash; build and release steps SHALL read such values from the core's manifest. The licence and notice files the core stages for the voice runtime and the model SHALL be in the input method's `Resources/Licenses/`.

#### Scenario: One copy in the app

- **WHEN** a built `NepType.app` is searched for `voice-model.bin`
- **THEN** exactly one copy is found, under `Contents/Resources/Input Methods/NepType Input.app/Contents/Resources/`, and its SHA-256 equals the value in the core's manifest

#### Scenario: Nothing on the Mac side names the model

- **WHEN** the Mac sources and scripts are searched for the model name, size and hash that the core's manifest holds
- **THEN** no match is found

#### Scenario: The installed input method carries the model

- **WHEN** Keyboard setup installs the input method into `~/Library/Input Methods/`
- **THEN** the installed bundle contains `voice-model.bin` and passes signature verification

#### Scenario: Licence files are shipped

- **WHEN** the input method bundle's `Resources/Licenses/` is listed
- **THEN** it contains every licence and notice file the core staged

### Requirement: The x86_64 runtime library is bundled only when Intel Macs have voice typing

While voice typing is turned off on Intel Macs, the app MUST NOT contain the x86_64 runtime library anywhere, and the build check SHALL fail when it does. When it is on for Intel, the input method bundle SHALL contain exactly one copy of the x86_64 runtime library, at `Contents/Frameworks/libcactus.dylib`, taken from the file the core staged, whose SHA-256 SHALL equal the value in the core's manifest when it is copied, before it is signed. The main app bundle outside the nested input method MUST NOT contain a copy. The library SHALL be signed with the same identity and Team ID as the input method, with hardened runtime, and the input method MUST NOT carry an entitlement that disables library validation. When it starts, on either architecture, the input method SHALL give the voice library the absolute path of that file inside its own running bundle, once, and MUST NOT take the path from a setting, an environment variable or the working directory. The input method MUST NOT link against the library, MUST NOT have a load command for it in either slice and MUST NOT open it itself; only the voice library opens it, on first use of voice typing. When the file is missing or cannot be opened the input method SHALL still start and typing SHALL be unaffected. The library MUST NOT be downloaded. On Apple silicon it MUST NOT be opened.

#### Scenario: No link to the runtime library

- **WHEN** the load commands of both slices of the built `NepTypeInput` are listed
- **THEN** none names `libcactus.dylib`

#### Scenario: Path is given at start and nothing is loaded

- **WHEN** the input method has started on an Intel Mac, in a build with voice typing on for Intel, and voice typing has not been used
- **THEN** the voice library has been given the path inside the bundle and the process's loaded images do not include `libcactus.dylib`

#### Scenario: Not in a build without voice typing on Intel

- **WHEN** `NepType.app`, built with voice typing off on Intel Macs, is searched for `libcactus.dylib`
- **THEN** no copy is found, and the build check fails when one is added

#### Scenario: One pinned copy in a build with voice typing on Intel

- **WHEN** `NepType.app`, built with voice typing on for Intel Macs, is searched for `libcactus.dylib`
- **THEN** exactly one copy is found, in the nested input method's `Contents/Frameworks`, and the staged file it was copied from has the SHA-256 in the core's manifest

#### Scenario: Staged library does not match the manifest

- **WHEN** the staged runtime library's SHA-256 differs from the core's manifest
- **THEN** that file is never copied: it is replaced by the pinned one, or the build stops with an error when that cannot be fetched

#### Scenario: Signed with the app

- **WHEN** the signature of the runtime library is read in a released input method with voice typing on for Intel
- **THEN** it is valid, uses hardened runtime and names the same Team ID as the input method

#### Scenario: A copy elsewhere is ignored

- **WHEN** a different `libcactus.dylib` is placed in the working directory and in `/usr/local/lib` and its folder is named in `DYLD_LIBRARY_PATH`, and voice typing is used on an Intel Mac with a release build that has it on for Intel
- **THEN** the library loaded is the one inside the input method's bundle

#### Scenario: Input method starts without the library

- **WHEN** the runtime library file is removed from a locally built input method and its x86_64 slice is started
- **THEN** the process starts and its typing self-checks pass

#### Scenario: Apple silicon does not load it

- **WHEN** voice typing is used on an Apple silicon Mac
- **THEN** the input method's loaded images do not include `libcactus.dylib`

### Requirement: The release stays universal and is signed for the microphone

The Mac release SHALL remain one universal download whose app and input method binaries contain both arm64 and x86_64 slices with a minimum macOS of 13.0 or lower, and the arm64 slice SHALL offer voice typing. The x86_64 slice SHALL offer it only when it is turned on for Intel Macs. The build SHALL fail if the x86_64 runtime library declares a minimum macOS above the voice minimum. The release script SHALL stop before notarization if the core's import check (`scripts/check-voice-library.py apple macosx`) fails for the voice library, which it does when either slice needs a system function that has not been checked on the oldest supported systems. The voice minimum SHALL be raised above 13.0 only after the built input method has been shown to start and type on macOS 13; the app and the input method SHALL keep 13.0. The input method's `Info.plist` SHALL state the voice minimum and the architectures on which voice typing can run. When building with voice typing, the release script SHALL stop at its start with a message when run on a Mac that cannot run both slices (an Intel Mac, or an Apple silicon Mac without Rosetta). The input method SHALL be signed with hardened runtime and exactly one entitlement, `com.apple.security.device.audio-input`. The main app MUST NOT carry that entitlement, and no network entitlement SHALL be added to either. The release script SHALL stop before notarization if the input method's entitlements differ, if its `NSMicrophoneUsageDescription` is missing or empty, if `voice-model.bin` or a staged licence file is missing, if the model does not match the SHA-256 in the core's manifest, if voice typing is not on for arm64, if a slice that has voice typing cannot load the bundled model through the voice library, or if a slice that does not have it fails to report that it is turned off. With voice typing on for Intel Macs it SHALL also stop if the runtime library is missing, is not x86_64, depends on a non-system library or is not signed with the input method's Team ID; with it off, if the runtime library is in the app. The voice library SHALL add at most 6 MB to the input method for each architecture, not counting the model and counting the runtime library for x86_64 even when it is not bundled, and the release script SHALL stop above that. The input method, the app and the DMG SHALL each be accepted by notarization as today. The release manifest SHALL record the model identifier the voice library reports.

#### Scenario: Entitlements on the release build

- **WHEN** the entitlements of the released input method and of the released app are read
- **THEN** the input method has exactly `com.apple.security.device.audio-input` set to true and the app has no `audio-input` entitlement

#### Scenario: Both slices present

- **WHEN** the architectures of the released `NepType` and `NepTypeInput` binaries are listed
- **THEN** each lists exactly arm64 and x86_64, and each slice's minimum macOS is 13.0 or lower

#### Scenario: Voice library needs a newer macOS

- **WHEN** a slice of the voice library imports a system function that has not been checked on the oldest supported systems
- **THEN** the core's import check fails naming the function, and the release script stops before notarization

#### Scenario: Runtime library built for a newer macOS

- **WHEN** the voice minimum is 13.0 and the x86_64 runtime library declares macOS 14.0
- **THEN** the input method build exits with an error naming the file and its version

#### Scenario: Runtime library fits the minimum macOS

- **WHEN** the minimum macOS of the staged x86_64 runtime library is read
- **THEN** it is no higher than the voice minimum (11.0 for the library pinned today)

#### Scenario: Release on a Mac that cannot run both slices

- **WHEN** the release script is run without `NEPTYPE_VOICE=0` on an Intel Mac, or on an Apple silicon Mac without Rosetta
- **THEN** it exits at once with a message that Mac releases with voice typing need Apple silicon with Rosetta

#### Scenario: Both slices are run before release

- **WHEN** the release script runs the built input method's model check as arm64 and as x86_64, with voice typing off on Intel Macs
- **THEN** arm64 exits 0 and prints the model identifier, x86_64 exits with the status that means turned off, and the script stops before notarization if either does not

#### Scenario: Voice typing on for both

- **WHEN** the same check runs in a build with voice typing on for Intel Macs
- **THEN** both exit 0 and print the same model identifier, and the script stops before notarization if either does not

#### Scenario: Apple silicon left out by mistake

- **WHEN** the built input method's `Info.plist` does not name arm64 as an architecture with voice typing
- **THEN** the build check fails and the release script stops before notarization

#### Scenario: Release stops without the model

- **WHEN** the release script runs and `voice-model.bin` is absent from the input method bundle
- **THEN** the script exits with an error before submitting anything for notarization

#### Scenario: Voice library too large

- **WHEN** the x86_64 slice's growth and `libcactus.dylib` together are over 6 MB
- **THEN** the release script exits with both figures before notarization

#### Scenario: Notarization accepted

- **WHEN** the input method signed with the entitlement is submitted for notarization
- **THEN** the result is Accepted and the stapled input method passes validation

### Requirement: Mac budgets are measured on a named reference Mac

The reference device for the core's voice budgets on Apple silicon SHALL be a MacBook Pro with an M3 Pro and 18 GB of memory. The budgets (at most 100 MB extra resident memory during a dictation, model load within 4 seconds, final text within 1.5 seconds for 15 seconds of speech) SHALL be reported as unverified for the Mac until they have been measured on that Mac, and the pull request SHALL state the measured figures and the Mac they were measured on. The pull request and the release notes SHALL say that slower Macs were not measured, and the figures MUST NOT be presented as holding for every Mac. The same budgets SHALL be reported separately for Intel Macs, as unverified until they have been measured on an Intel Mac that the pull request names; a run of the x86_64 slice under Rosetta MUST NOT be reported as an Intel measurement of speed or memory. While voice typing is turned off on Intel Macs, the release notes SHALL say that it is not on Intel Macs yet.

#### Scenario: Intel figures not yet measured

- **WHEN** the x86_64 slice has only been run under Rosetta or on a hosted machine
- **THEN** voice typing is off on Intel Macs, the Intel budgets are reported as unverified, and the release notes say that voice typing is not on Intel Macs yet

#### Scenario: Measured on the reference Mac

- **WHEN** the three figures have been measured on a MacBook Pro with an M3 Pro and 18 GB
- **THEN** the pull request states each figure against its budget, names that Mac, and says that slower Macs were not measured

#### Scenario: Measured elsewhere

- **WHEN** the figures have been measured only on a different Mac
- **THEN** the pull request names that Mac and reports the Mac budgets as unverified

### Requirement: Intel Macs get voice typing only after a test on a real one

Voice typing SHALL stay turned off on Intel Macs until it has been tried on a real Intel Mac and the maintainer has said yes to turning it on. A run under Rosetta or on a hosted machine MUST NOT count as that test. The test SHALL measure the time from the end of 15 seconds of speech to the final text. Over 3 seconds, voice typing SHALL stay off on Intel Macs. Over 1.5 seconds and at most 3 seconds, it MAY be turned on as Beta, and the release notes SHALL say that it is slower on Intel Macs. Missing another budget MUST NOT by itself keep it off.

#### Scenario: No real Intel Mac tested

- **WHEN** a release is built and the x86_64 slice has only been run under Rosetta or on a hosted machine, whatever its speed there
- **THEN** voice typing is off on Intel Macs in that release

#### Scenario: Two seconds

- **WHEN** a real Intel Mac takes 2 seconds for 15 seconds of speech and the maintainer says yes to turning it on
- **THEN** voice typing ships on Intel as Beta and the release notes say it is slower there

#### Scenario: Four seconds

- **WHEN** a real Intel Mac takes 4 seconds for 15 seconds of speech
- **THEN** on Intel Macs the menu shows `Voice typing (Beta) isn't available on this Mac`, Option-V types `√`, and typing is unchanged

### Requirement: Keyboard setup ends with one practice screen

When Keyboard setup has added the NepType keyboard, the app SHALL show the practice screen once, after the alert that says the keyboard is on or added. It SHALL be the only setup step about voice typing: the "Get started with NepType" alert and the Keyboard setup alerts MUST NOT mention it. If macOS cannot use the keyboard yet, the screen SHALL be shown once at the next time the person opens the app with the keyboard ready, and not at a quiet start at login. The same holds when the person leaves Keyboard setup through `Open Keyboard Settings`. When they leave it without adding the keyboard, or the installation fails, the screen SHALL NOT be shown. When Keyboard setup was opened by `Practice voice typing`, the screen SHALL open after it also when it has been shown before. It MUST NOT open by itself because of an app update. It SHALL NOT be shown, by itself or from the settings, where voice typing cannot run on this Mac: the architecture has no voice typing, macOS is older than the voice minimum, or the model or a needed runtime library is missing from the bundle.

#### Scenario: After the keyboard is added

- **WHEN** a new user finishes Keyboard setup and closes the "NepType keyboard is on" alert
- **THEN** the practice screen opens in its start state, with the Beta label and the sentence `म आज office जान्छु`

#### Scenario: Sign-out needed first

- **WHEN** Keyboard setup ends by asking the person to sign out, and they later sign in and open the app with the keyboard ready
- **THEN** the practice screen opens then, once

#### Scenario: Asked for again after the keyboard was removed

- **WHEN** a person who has seen the practice screen has no keyboard installed, chooses `Practice voice typing` and completes Keyboard setup
- **THEN** the practice screen opens

#### Scenario: Setup closed without adding the keyboard

- **WHEN** the person chooses `Done` in the first Keyboard setup alert
- **THEN** no practice screen opens, then or at the next start

#### Scenario: Update from an earlier version

- **WHEN** a person who already uses the keyboard updates to the first version with voice typing
- **THEN** no practice screen opens by itself, and Typing Settings offers `Practice voice typing`

#### Scenario: Voice typing cannot run

- **WHEN** Keyboard setup finishes on a Mac where voice typing cannot run
- **THEN** setup ends as it does today, and Typing Settings has no voice typing entry

### Requirement: The practice screen can be left at any moment

The practice screen SHALL offer `Not now` in every state before success, and in success `Next` during setup or `Done` when opened from Typing Settings, and closing the window SHALL do the same. Leaving SHALL ask for no confirmation. When the person leaves, the window loses focus or the app quits during a practice, the input method SHALL close the microphone and cancel the session, and nothing SHALL be inserted.

#### Scenario: Skipped

- **WHEN** the person chooses `Not now` without clicking the microphone
- **THEN** the screen closes, no microphone prompt has appeared, the model has not been loaded, the input source is unchanged, and Option-V works in other apps as if they had practised

#### Scenario: Left while listening

- **WHEN** the person closes the window while it is listening
- **THEN** the microphone turns off at once and no text is inserted anywhere

#### Scenario: App quits while listening

- **WHEN** the NepType app ends without telling the input method
- **THEN** the input method closes the microphone because its client is gone

### Requirement: The input method listens for the practice screen

A practice SHALL be recorded and transcribed by the input method, never by the app. The microphone SHALL be requested by the input method, only after the person starts a practice, so that the same permission covers voice typing in every app. The app MUST NOT contain the voice library, a second copy of the model, a microphone usage description or a microphone entitlement. If NepType is not the current input source when a practice is started, the app SHALL select it and SHALL select the previous one again when the screen closes.

#### Scenario: One permission for both

- **WHEN** the person clicks the microphone on the practice screen for the first time, allows access, and later presses Option-V in another app
- **THEN** macOS asked once, naming `NepType Nepali`, and the other app needs no further permission

#### Scenario: Screen shown without starting

- **WHEN** the practice screen is open and the person has not started
- **THEN** no microphone prompt appears

#### Scenario: Allowed on the practice screen

- **WHEN** the person clicks Allow on the prompt
- **THEN** the screen returns to its start state and nothing is recorded until they click the microphone again

#### Scenario: Another keyboard is selected

- **WHEN** the person starts a practice while the U.S. keyboard is selected, and then closes the screen
- **THEN** NepType Nepali is selected for the practice and the U.S. keyboard is selected again afterwards

### Requirement: A practice is one phrase shown as recognised

A practice SHALL start and stop with the screen's microphone button or Option-V, and SHALL end at the first pause after speech, when the person stops it, or at any limit of a dictation. No second session SHALL start. The input method SHALL use Nepali + EN with empty context and the stored voice settings, whatever the typing mode is, and MUST NOT change any stored or current mode. During a practice these rules of this spec do not apply: continuing with the next phrase, the voice panel and its notices, the as-heard offer, finishing a word being typed and entering characters typed meanwhile (the text box takes none and passes no key to the input method), and not offering voice typing in English mode. All others do. The screen SHALL show exactly the engine's output as inserted, without comparing it with the suggested sentence, and SHALL say how to start voice typing in any app with Option-V. The practice text MUST NOT enter the typing pad, its draft, the clipboard or a file, and SHALL be gone when the next try starts or the screen closes.

#### Scenario: Pause ends the practice

- **WHEN** the person says one phrase and is then silent for the phrase pause
- **THEN** the microphone turns off, the screen shows writing and then `It works` with the recognised text

#### Scenario: Typing in the practice window

- **WHEN** the person types `ma` in the practice window, before a try and during one
- **THEN** no letter appears in the text box, and during a try the microphone turns off and only the dictated text appears

#### Scenario: Different text

- **WHEN** the engine returns `म आज अफिस जान्छु`
- **THEN** the screen shows that text unchanged and does not call it wrong

#### Scenario: English mode

- **WHEN** the input method is in English mode and the person practises
- **THEN** the phrase is written with Nepali + EN rules and the input method is still in English mode afterwards

#### Scenario: Nothing is kept

- **WHEN** the person practises, chooses `Next` and opens the typing pad
- **THEN** the pad and its saved draft do not contain the practised text

### Requirement: The practice screen shows every outcome

The practice screen SHALL show the states and texts of the core's `voice-practice` spec, with `Mac` as the device, `Click` for pressing, `System Settings` as the system's settings, `NepType Nepali` as the name to allow for the microphone and as the keyboard, and `Select NepType Nepali, then press Option-V and speak.` as how to start. It SHALL show listening only after audio has actually been captured and until the microphone closes. When there is no result it SHALL show: nothing heard after no speech; microphone off when access is denied or restricted, with a button that opens the Microphone privacy pane; unavailable when the model cannot be loaded, with no other try until the input method restarts; and failed, with another try, for any other cause, with the shared text for that cause where it is known, including no answer from the input method within 5 seconds and a model that is still loading 15 seconds after listening ended.

#### Scenario: Slow first load

- **WHEN** the person speaks right after the first click and the model takes 4 seconds to load
- **THEN** the screen goes from getting ready to listening once the microphone captures, shows writing until the text arrives, and loses none of the speech

#### Scenario: Model cannot be loaded

- **WHEN** loading fails during a practice
- **THEN** the microphone closes, the screen says voice typing is not available right now and that typing works as usual, offers no other try, and `Not now` closes it

#### Scenario: Load takes too long

- **WHEN** the model is still loading 15 seconds after listening ended
- **THEN** the screen shows that it did not work, and a later try uses the model once it has loaded

#### Scenario: Microphone allowed later

- **WHEN** the screen shows that the microphone is off, and the person allows NepType Nepali in System Settings and comes back
- **THEN** the screen is in its start state

#### Scenario: Nothing heard

- **WHEN** 8 seconds of audio pass without speech
- **THEN** the screen says nothing was heard, with the tip for computers, and the microphone button starts another try

#### Scenario: No microphone

- **WHEN** the person starts a practice on a Mac with no microphone
- **THEN** the screen says no microphone was found and to connect one, and the microphone button starts another try

#### Scenario: Microphone lost during a practice

- **WHEN** the only microphone is unplugged during a practice
- **THEN** the screen shows `It works` with the text if something was recognised, and otherwise that the microphone was disconnected, with another try

#### Scenario: Input method does not answer

- **WHEN** the person clicks the microphone and the input method does not answer within 5 seconds
- **THEN** the screen shows that it did not work, and `Not now` still closes it

### Requirement: Practice messages carry no speech and cannot start hidden listening

Messages between the app and the input method SHALL hold only a word from a fixed list and a random number for that try. They MUST NOT hold audio, a transcript, inserted text or an error code. The app SHALL send none before the first click.

A message alone MUST NOT open the microphone or bring up its prompt. The input method SHALL start a practice only when it has itself read, from the text of its active client, a one-time start mark that the app puts into the practice screen's empty text box when the person clicks the microphone button or presses Option-V there, and when that client is the genuine NepType app: the identifier the build recorded, and in a signed build the input method's own Team ID. Each mark SHALL be accepted once. Its random part MUST NOT be in any message, log or file. Every dictation that did not start from an accepted mark SHALL show the voice panel.

#### Scenario: Another program listens in

- **WHEN** another program records every such message during a practice
- **THEN** it sees state words only and none of what was said

#### Scenario: Forged start while the pad is in use

- **WHEN** another program sends a start message while the person types in NepType's typing pad
- **THEN** the microphone stays closed, no prompt appears and the pad's text is unchanged

#### Scenario: Forged start with the practice window open

- **WHEN** the practice window is open and in front, the person has not clicked, and another program sends a start message
- **THEN** the microphone stays closed and no prompt appears

#### Scenario: A start mark is used twice

- **WHEN** a practice has started from a mark and another start message arrives, during the practice or after it, with no new click
- **THEN** no further listening starts

#### Scenario: Another program poses as NepType

- **WHEN** with the release build a program that has NepType's bundle identifier but not its Team ID is in front, holds a text in the form of a start mark and sends a start message
- **THEN** the microphone stays closed

#### Scenario: Start sent before the input method is ready

- **WHEN** the person clicks the microphone while another keyboard is selected and the input method starts 1 second later
- **THEN** the practice starts from that one click

#### Scenario: Forged start message

- **WHEN** another program sends a start message while the person is typing in Safari
- **THEN** the microphone stays closed and no prompt appears

### Requirement: Voice typing can be switched off in Typing Settings

The app's Typing Settings SHALL have a voice typing entry with the Beta label, an on/off switch that is on when never changed, and `Practice voice typing`, which opens the practice screen, after Keyboard setup if the keyboard is not ready. While it is off, Option-V SHALL NOT be handled by NepType, the input menu SHALL show the disabled line that says where to turn it on, the two voice settings and `Practice voice typing` SHALL be hidden, and setup SHALL NOT show the practice screen. Switching it off during a dictation SHALL end that dictation within a second, as Option-V does. The choice SHALL persist and SHALL apply without restarting either process.

#### Scenario: Switched off

- **WHEN** the person switches voice typing off and presses Option-V in TextEdit in a Nepali mode
- **THEN** `√` is typed, no microphone activity appears, and typing is unaffected

#### Scenario: Switched off while listening

- **WHEN** the switch is turned off while a phrase is being spoken
- **THEN** the microphone turns off within a second and what was said is still written

#### Scenario: Practise again

- **WHEN** the person chooses `Practice voice typing`
- **THEN** the practice screen opens in its start state, and leaving it repeats no setup step

### Requirement: The About text is true

The app's About text SHALL say that the app uses the internet to check for and download updates, that NepType never sends what is typed or said, and that the person sends a wrong-word report themself, and SHALL NOT say that there are no network requests or that system-wide input is not included.

#### Scenario: About is opened

- **WHEN** the person opens About NepType on a Mac where voice typing can run
- **THEN** it names the update check, calls voice typing `Beta`, and says that Keyboard setup adds NepType to other apps
