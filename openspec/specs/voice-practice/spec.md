# voice-practice Specification

## Purpose

Defines the one screen where a person can practise voice typing, in onboarding and later
from the settings, and the voice typing switch beside it.

## Requirements
### Requirement: Onboarding has one voice practice screen

The first-run guide of a NepType app SHALL have exactly one screen about voice typing,
and on it the person SHALL be able to dictate and see the resulting text. No other
onboarding screen SHALL introduce, explain, offer or ask for anything about voice typing,
so NepType's mic key SHALL NOT be offered in the guide's typing practice field. Where voice
typing is offered, a privacy page MAY say that what is said stays on the device. A
platform whose app has no first-run guide is not required to add one for this.

#### Scenario: Only one voice screen

- **WHEN** onboarding is gone through from start to end on a supported device
- **THEN** exactly one screen is about voice typing

#### Scenario: Person who already finished onboarding

- **WHEN** someone who set NepType up earlier updates to the first version with voice typing
- **THEN** onboarding is not shown again by itself, and the practice screen can be opened from the settings

### Requirement: The practice screen has fixed states

The practice screen SHALL be in one of these states and SHALL show for each what the
table in the design's Decision 13 gives: start, getting ready, listening, writing,
success, nothing heard, microphone off, unavailable and failed. Except in success, it SHALL
show the title, the Beta label and the sentence `म आज office जान्छु` to say; in every
state before success it SHALL say that the voice stays on the device.

#### Scenario: Slow first load

- **WHEN** the person starts the microphone and the model is not loaded yet
- **THEN** the screen shows that it is getting ready, and shows listening only once speech is really being captured

#### Scenario: Text is being made

- **WHEN** the microphone has turned off and the text is not there yet
- **THEN** the screen shows that it is writing, not that it is listening

#### Scenario: Nothing heard

- **WHEN** the dictation ends as `no_speech`, or after 8 s without speech
- **THEN** the screen says nothing was heard, gives one tip, and the microphone control starts another try

#### Scenario: Microphone off

- **WHEN** microphone permission is denied or was denied earlier
- **THEN** the screen says the microphone is off and offers to open the system's settings where the platform can

#### Scenario: Permission given in the settings

- **WHEN** the person turns the microphone on in the system's settings and comes back
- **THEN** the screen is in the start state

#### Scenario: Model cannot be loaded

- **WHEN** loading fails
- **THEN** the screen says voice typing is not available now and that typing works as usual, offers no other try in this process, and going on works

#### Scenario: Dictation fails

- **WHEN** a dictation ends as `error` with the model loaded
- **THEN** the screen says it did not work and the microphone control starts another try

#### Scenario: A cause the person can put right

- **WHEN** a try cannot start or ends because there is no microphone, it was disconnected or is in use, the sound system cannot be reached, memory is too low, another app holds secure input, or the system will not switch to NepType's keyboard
- **THEN** the screen is in the failed state with the shared text for that cause, and the microphone control starts another try

### Requirement: Success shows what was recognised

A practice SHALL be one phrase: it ends when the person stops it, at the end of speech or
at any of the shared limits. When it gives text, the success state SHALL show exactly the
text the engine returned, also when it differs from the suggested sentence, and SHALL NOT
compare, correct or grade it. It SHALL offer another try and SHALL say how to start voice
typing on that platform.

#### Scenario: Same sentence

- **WHEN** the person says the suggested sentence and the engine returns `म आज office जान्छु`
- **THEN** the success state shows that text

#### Scenario: Something else is recognised

- **WHEN** the engine returns `म आज अफिस जान्छु` or a different sentence altogether
- **THEN** the success state shows that text unchanged and does not say it is wrong

#### Scenario: Pause after speaking

- **WHEN** the person speaks one phrase and then stays silent for the shared phrase pause
- **THEN** the microphone turns off and the text appears without the person pressing stop

#### Scenario: Extra setup on the iPhone

- **WHEN** the success state is shown on a platform where voice typing in other apps needs one more permission
- **THEN** that state may say so and offer to open the system's settings, and going on works without it

### Requirement: Practice never blocks setup

The practice screen SHALL let the person go on in every state without having dictated
anything, with "Not now" before success and "Next" after it. When the screen was opened from the
settings, "Done" SHALL take the place of "Next". Going on SHALL NOT ask for a confirmation.

#### Scenario: Skipped

- **WHEN** the person chooses "Not now" without starting the microphone
- **THEN** onboarding continues, no microphone permission is asked, the model is not loaded, and the keyboard's voice typing is as available as if they had practised

#### Scenario: Left while listening

- **WHEN** the person goes on, goes back or closes the screen while it is getting ready, listening or writing
- **THEN** the microphone turns off at once, the session is cancelled and nothing is inserted anywhere

### Requirement: Microphone permission is asked only when practice starts

The practice screen SHALL ask for the microphone only when the person starts dictating on
it, never because the screen is shown.

#### Scenario: Screen is shown

- **WHEN** the practice screen appears
- **THEN** no permission prompt appears until the person starts the microphone

### Requirement: The settings hold the switch and the practice screen

An app's settings SHALL have a voice typing entry with the Beta label, an on/off switch
and "Practice voice typing", which opens the same practice screen on its own. Off SHALL
hide the mic key and leave a voice shortcut to its ordinary meaning, and SHALL hide
"Practice voice typing". Turning it off during a dictation SHALL end that dictation.

#### Scenario: Practise again later

- **WHEN** the person chooses "Practice voice typing"
- **THEN** the practice screen opens in the start state with no page marks, and "Not now" or "Done" returns to the settings without starting or changing onboarding

#### Scenario: Switched off

- **WHEN** the person switches voice typing off
- **THEN** no mic key is shown, the voice shortcut's keys do what they do without voice typing, and typing is unaffected

### Requirement: Practice is hidden where voice typing is unsupported

The guide and the settings SHALL leave out the practice screen, the switch and its entry
when `neptype_voice_supported()` is 0, when the model or the runtime library is missing,
or when the platform's own rule excludes the device or the release does not offer voice
typing at all. The guide alone SHALL also leave the screen out when voice typing is
switched off, by the person or by the release's default. The rest of the guide SHALL be
unchanged, and its page count SHALL NOT include the missing screen.

#### Scenario: Unsupported device

- **WHEN** onboarding runs on a device where voice typing cannot run
- **THEN** no screen, step or page mark about voice typing is shown

#### Scenario: Switched off before onboarding reaches it

- **WHEN** the person switched voice typing off and then goes through the guide
- **THEN** the guide has no voice screen, and the settings show the switch, off

#### Scenario: Release with voice typing off by default

- **WHEN** a test release has voice typing off by default
- **THEN** the guide has no voice screen, the settings show the switch, off, and switching it on shows "Practice voice typing"

### Requirement: Practice follows the rules of any dictation

Practice SHALL use the same voice library, engine call, limits, silence rules and
listening indicator as voice typing in the keyboard, except that it ends after one
phrase. Practice audio and text SHALL stay on the device and in memory only, SHALL NOT
enter a saved draft, a learned word or the clipboard, and SHALL be gone when the person
leaves the screen. Practice SHALL NOT send the `voice_dictation` event.

#### Scenario: Text is gone after practice

- **WHEN** the person dictates on the practice screen, goes on and later opens the app's typing pad
- **THEN** the pad's draft does not contain the dictated text and no file holds it

#### Scenario: Practice does not count as use

- **WHEN** the person dictates on the practice screen, in onboarding or from the settings, with analytics allowed
- **THEN** no `voice_dictation` event is sent for it

#### Scenario: English mode chosen

- **WHEN** the app's typing mode is English or All Nepali when the practice screen is shown
- **THEN** practice uses Nepali + EN, and the person's chosen mode is not changed

### Requirement: Practice wording is shared

The texts of the practice screen and the settings entry SHALL come from
`shared/voice/strings.json`. A platform SHALL vary only the parts the design's Decision 13
lists as placeholders, and SHALL use a variant marked for a platform only there. An app
with no Nepali interface SHALL show the English texts; the sentence to say stays as it is. A build check SHALL compare each platform's texts with
the shared file.

#### Scenario: Same words on every platform

- **WHEN** the practice texts of two platforms are compared after filling in the placeholders, leaving out the marked variants
- **THEN** they are the same

#### Scenario: Text changed in one platform only

- **WHEN** a platform's practice text differs from the shared file in anything else
- **THEN** that platform's check fails
