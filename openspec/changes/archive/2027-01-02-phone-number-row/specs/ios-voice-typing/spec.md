# ios-voice-typing Specification

## MODIFIED Requirements

### Requirement: Voice settings in the keyboard

The keyboard's settings SHALL have a group "Voice typing (Beta)" with two switches, "English words in English" and "Numbers as digits", and a line that says voice typing is turned on and off in the NepType app. The group SHALL have no switch for voice typing itself. Both SHALL be on by default and SHALL be passed to the engine's voice text call as flags with the values 1 and 2. The keyboard SHALL also pass the value 4 in All Nepali and Traditional modes, whose digits are ०–९, and SHALL have no switch for it. It SHALL pass the value 8 when its existing "Space before ।" setting is on. The settings SHALL be kept in the keyboard's own storage and SHALL work without Full Access. The group SHALL be absent when voice typing is switched off in the app, when the keyboard is not built for arm64 and when `voice-model.bin` is not in the app.

#### Scenario: Defaults

- **WHEN** a phrase is inserted for the first time, in Nepali + EN mode
- **THEN** the engine was called with flags 3

#### Scenario: One switch off

- **WHEN** the person turns "Numbers as digits" off and dictates in Nepali + EN mode
- **THEN** the engine is called with flags 1, and the choice is still off after the keyboard is closed and opened again

#### Scenario: Both off

- **WHEN** both switches are off in Nepali + EN mode
- **THEN** the engine is called with flags 0

#### Scenario: Nepali digits in All Nepali

- **WHEN** a phrase is inserted in All Nepali mode with both switches on, whatever an earlier version saved for Nepali digits
- **THEN** the engine is called with flags 7

#### Scenario: Traditional mode

- **WHEN** the mode is Traditional
- **THEN** the flags passed include the value 4

#### Scenario: Nepali digits do not apply in Nepali + EN

- **WHEN** a phrase is inserted in Nepali + EN mode
- **THEN** the flags passed do not include the value 4

#### Scenario: Space before ।

- **WHEN** a phrase is inserted once with "Space before ।" on and once with it off
- **THEN** the flags include the value 8 the first time and not the second

### Requirement: One content-free analytics event per dictation

The app SHALL send at most one `voice_dictation` event for each dictation (one listening period, from the tap on the microphone key until listening stops, however many phrases it inserted), only while its existing analytics switch is on, with only the fields and values of `voice-typing-core`'s shared analytics schema. The keyboard SHALL send nothing to any server; it SHALL pass what only it can know (the typing mode, which of the two word rules were switched on, which phrases it inserted, why it stopped listening, whether the transcript was restored, the outcome and the edited share) to the app in memory as list values, never as text. `outcome` and `edited_share` SHALL be measured over everything the dictation inserted, from listening stopping until the field changes, the next dictation starts or 60 seconds pass, plus changes to inserted phrases that the keyboard saw while the dictation was still running. Both SHALL be `unknown` whenever the keyboard cannot tell from its own key presses and the text the host reports, cannot reach the app within 70 seconds, or the voice session is ending, and both SHALL be `none` when nothing was inserted. `ended_by` SHALL be `person` for a dictation ended with Done, the microphone key, Cancel, End, or by switching voice typing off in the app, `interrupted` for a dictation ended by a call, Siri, an alarm, another app taking the microphone, an audio device change or a lock, and `error` for one ended because a phrase's text did not arrive in 20 seconds. Sending the event SHALL NOT make the app send its app-opened event. The event SHALL NOT contain sound, any transcript or word, an exact length or count, or the app or field typed into.

#### Scenario: One event for three phrases

- **WHEN** a dictation of three phrases is ended with Done, with analytics on and the app still running
- **THEN** one `voice_dictation` event is sent, with `phrases` in the 2–5 range and `ended_by` `person`

#### Scenario: Two dictations in one voice session

- **WHEN** the person dictates, stops, and dictates again without the app being opened
- **THEN** two events are sent

#### Scenario: Undone

- **WHEN** listening has stopped and the person taps Undo until every phrase of the dictation is removed, within 60 seconds
- **THEN** the event has outcome `undone`

#### Scenario: Changed while dictating

- **WHEN** the host lets the person delete part of the first inserted phrase while the second is being spoken, and the keyboard sees it in the text the host reports
- **THEN** that change counts in the outcome and the edited share

#### Scenario: Cannot tell

- **WHEN** the host reports no text before the cursor, or the keyboard is hidden within 60 seconds of listening stopping
- **THEN** the event has outcome `unknown` and edited share `unknown`

#### Scenario: Nothing inserted

- **WHEN** the person taps the microphone key and says nothing for 8 seconds
- **THEN** the event has `ended_by` `silence`, `phrases` 0, and outcome and edited share `none`

#### Scenario: Session ending

- **WHEN** a device with a passcode locks during a dictation, right after a phrase was inserted
- **THEN** the event is sent before the app stops running, with `ended_by` `interrupted` and outcome `unknown`

#### Scenario: Time cap

- **WHEN** a dictation is stopped 5 minutes after it started
- **THEN** the event has `ended_by` `time_cap`, and outcome `unknown` if text was inserted, because the voice session ended with it

#### Scenario: Word rules switched on

- **WHEN** "Numbers as digits" is off, "English words in English" is on, and a dictation ends
- **THEN** the event has `rules_enabled` `loanwords` in every typing mode

#### Scenario: Analytics off

- **WHEN** "Share anonymous usage analytics" is off
- **THEN** no voice event is sent, the app tells the keyboard so when the dictation starts, the keyboard sends no report, and the app keeps no counts for an event

#### Scenario: Dictation without opening the app

- **WHEN** a voice session that began before midnight UTC is used for a dictation after it, with the app in the background
- **THEN** the `voice_dictation` event is sent and no app-opened event is sent with it

#### Scenario: Payload check

- **WHEN** the payloads of the events from ten dictations are checked against the shared analytics schema
- **THEN** every field and value is in it, and no payload holds text, an exact number of seconds or words, or a host app name
