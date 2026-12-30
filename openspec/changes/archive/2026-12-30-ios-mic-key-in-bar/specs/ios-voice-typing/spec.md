## MODIFIED Requirements

### Requirement: Microphone key

The keyboard SHALL show a microphone key at the right end of the bar above the keys, on the letters page and both symbol pages, in portrait and landscape, on iPhone and iPad. Its accessibility label SHALL be "Voice typing, Beta". It SHALL NOT be in the bottom row, where it would be hit by mistake beside Space. The bottom row SHALL be the same with and without the microphone key.

The key SHALL be 44 points wide and as high as the bar, and SHALL stay in the same place while suggestions come and go. The gear, the arrow for all suggestions and everything else in the bar SHALL be to its left and SHALL NOT overlap it. The typing mode's name SHALL be in the middle of the bar, moved to the left only as far as it takes not to reach the gear. While the key is shown, the emoji beside three suggestions SHALL be left out if it would leave less than 56 points for each word. This SHALL be decided again when the width of the bar changes.

While the key is shown, the close button of a page over the keys (the keyboard's settings, "Wrong word?" and adding a word) SHALL be directly to the left of the key's place and not in it, so that a second tap on close does not start voice typing. While the key is absent, close SHALL be at the right end as it is today.

"Insert dictation" and its close button SHALL be shown whole before the gear on every iPhone. Undo SHALL be in the middle of the bar where there is room.

A press on the key SHALL first finish a letter that is still held, so that the letter is written and not lost. A press that begins while the cursor is being moved with Space SHALL do nothing.

On every screen Space SHALL be at least 64 points wide, and no key of the row SHALL be narrower than a letter key of the Roman layout on that screen.

The key SHALL be shown only in a field the keyboard can classify as ordinary text: the host reports a keyboard type; the field is not literal for typing (secure, password, one-time code, URL, email, number or phone fields and the NepType app's own Roman input box); it is not the typing practice field of the app's setup guide; its keyboard type is not numbers and punctuation; and its content type is not email address, URL, user name, telephone number, any credit card content type (number, security code or expiry), a postal code or a one-time code. The key SHALL also be absent, with the bar taking its width back, in English mode, when the keyboard is not built for arm64, when `voice-model.bin` is not in the app, when voice typing is switched off in the app, and, after the app failed to load the model, until the app has been started again. The rule for which fields are literal for typing SHALL NOT change. While the microphone key is shown, the keyboard SHALL tell iOS that it has its own dictation key (`hasDictationKey`), so that iOS's own microphone below the keyboard is not offered beside it; whenever the key is absent it SHALL NOT, so that iOS's own microphone is there as it is today.

#### Scenario: One microphone

- **WHEN** the keyboard is shown in a message field on an iPhone where iOS draws its own microphone below the keyboard, first in Nepali + EN and then in English mode
- **THEN** only NepType's microphone key can be used in Nepali + EN, and only iOS's own microphone in English mode

#### Scenario: Ordinary text field

- **WHEN** the keyboard opens in a message field in Nepali + EN or All Nepali mode with voice typing on
- **THEN** the microphone is at the right end of the bar with the gear to its left, and the bottom row reads 123, emoji, Space, Return, with the globe after 123 where iOS asks for one

#### Scenario: Same place while typing

- **WHEN** the person types a word and suggestions replace the typing mode's name and the gear
- **THEN** the microphone key has the same place and width as before, and no suggestion is under it

#### Scenario: Three suggestions and an emoji on a narrow phone

- **WHEN** three words and an emoji are suggested in Nepali + EN at 320 and 375 points wide with the microphone key shown
- **THEN** the three words, the arrow for all suggestions and the microphone are shown and the emoji is not, and a word that does not fit its place is shortened

#### Scenario: Three suggestions and an emoji on a wide phone

- **WHEN** three words and an emoji are suggested in Nepali + EN at 430 points wide with the microphone key shown
- **THEN** the three words, the emoji, the arrow for all suggestions and the microphone are all shown and none overlaps another

#### Scenario: Emoji in an empty place

- **WHEN** one or two words and an emoji are suggested at 320 points wide with the microphone key shown
- **THEN** the emoji is shown in the empty place beside them

#### Scenario: Turning the phone while typing

- **WHEN** three words and an emoji are suggested in Nepali + EN and the width of the keyboard changes from 430 to 320 points and back
- **THEN** the emoji goes away at 320 points and is back at 430 points without another key press

#### Scenario: Double tap on close

- **WHEN** the person taps close twice quickly on the keyboard's settings, "Wrong word?" or the page for adding a word, with the microphone key shown
- **THEN** the page closes and no dictation starts

#### Scenario: Insert dictation on a narrow phone

- **WHEN** "Insert dictation" is offered at 320 points wide with the microphone key shown
- **THEN** its whole text and its close button are shown and end before the gear

#### Scenario: Letter still held

- **WHEN** the person taps the microphone key while a finger is still on a letter
- **THEN** the letter is written first, and then the dictation starts

#### Scenario: Microphone while the cursor moves

- **WHEN** the person holds Space to move the cursor and taps the microphone key with another finger
- **THEN** no dictation starts and the cursor keeps moving

#### Scenario: Typing mode's name on a narrow phone

- **WHEN** the bar is idle at 320 points wide with the microphone key shown
- **THEN** the whole name of the typing mode is shown and ends before the gear

#### Scenario: Bottom row does not change

- **WHEN** the bottom row is shown with and without the microphone key, on any iPhone and with either layout
- **THEN** every key of the row has the same place and width

#### Scenario: Practice field in setup

- **WHEN** the person types in the typing practice field on page 2 of the setup guide with NepType's keyboard
- **THEN** there is no microphone key, and typing converts as it does today

#### Scenario: Password field

- **WHEN** the keyboard opens in a secure field
- **THEN** there is no microphone key

#### Scenario: Field that cannot be classified

- **WHEN** the host reports no keyboard type for the field
- **THEN** there is no microphone key, and typing works as it does today

#### Scenario: User name field

- **WHEN** the field's content type is user name or telephone number
- **THEN** there is no microphone key, and typing converts as it does today

#### Scenario: After a load failure

- **WHEN** the app could not load the model, and the keyboard is shown again before and after the app is started again
- **THEN** there is no microphone key the first time, and it is back the second time

#### Scenario: English mode

- **WHEN** the person switches the typing mode to English, and then back to Nepali + EN
- **THEN** the microphone key is gone in English mode and back afterwards, and nothing in its place starts a dictation

#### Scenario: Turned off

- **WHEN** the person switches voice typing off in the NepType app
- **THEN** the microphone key is gone the next time the keys are shown, and the keyboard looks and behaves as it did before this change

#### Scenario: Unsupported build

- **WHEN** the keyboard runs in the x86_64 simulator, or `voice-model.bin` is not in the app
- **THEN** there is no microphone key and no voice row in the keyboard's settings

#### Scenario: Narrow and wide screens

- **WHEN** the keyboard is shown at widths of 320, 393 and 430 points and on an iPad
- **THEN** with either layout Space is at least 64 points wide, no bottom-row key is narrower than a letter key of the Roman layout, no key overlaps another, and the microphone key is present in the bar

#### Scenario: Traditional layout on a narrow screen

- **WHEN** the keyboard is shown with the Traditional layout at 320 and 375 points wide, with and without the globe key
- **THEN** the microphone key and the "।" key are both present, Space is at least 64 points wide, no key is narrower than a letter key of the Roman layout and no key overlaps another

### Requirement: Typing is unchanged without voice

For a person who never taps the microphone key, the keyboard SHALL behave as it does today, with or without Full Access. The one exception is the room the microphone key takes in the bar above the keys while it is shown: suggestions are narrower and can be shortened, the emoji beside three suggestions can be left out, the typing mode's name can move to the left, and close on a page over the keys stands beside the microphone's place, as "Microphone key" says. What is suggested, what a tap on a suggestion writes and what undo does SHALL NOT change. The keyboard extension SHALL NOT contain the speech model or the voice library, SHALL NOT use the microphone and SHALL NOT gain any network code.

#### Scenario: Existing keyboard tests

- **WHEN** the existing simulator host checks run with the microphone key present
- **THEN** all of them pass without change to what they expect of typing, suggestions and undo

#### Scenario: Only the bar has less room

- **WHEN** a person who never taps the microphone types the same word with the microphone key shown and with voice typing off
- **THEN** the same words are suggested in the same order, and only their width, the emoji beside three of them and the place of the typing mode's name can differ

#### Scenario: Extension contents

- **WHEN** a release build is inspected
- **THEN** the voice library and `voice-model.bin` are inside the app and neither is inside the keyboard extension, and the extension's size has grown by less than 300 KB

### Requirement: Success page points to the keyboard

The success page SHALL show "It works", the recognised text, "Try again", "Next" ("Done" when opened from the app's settings) and a card "Use it in any app" with a picture of the top of the keyboard (the bar with the typing mode's name, the gear and the microphone, above the first row of letters) and the microphone marked. When the keyboard has not been seen with Full Access since the last trip to Settings, the card SHALL read "Tap the microphone on the NepType keyboard. It needs Allow Full Access, which you turn on in Settings." and the page SHALL have Open Settings. When it has been seen with Full Access, the card SHALL read only "Tap the microphone on the NepType keyboard." and there SHALL be no Open Settings. A trip to Settings from here SHALL count as having been asked for Full Access, so that the haptic feedback page is not shown afterwards.

#### Scenario: Full Access already on

- **WHEN** the person typed Nepali on page 2 of the guide with Full Access on and then practises voice typing
- **THEN** the success page does not mention Full Access and has no Open Settings

#### Scenario: Asked only once

- **WHEN** the person opens Settings from the success page and then finishes the guide
- **THEN** the haptic feedback page is not shown

### Requirement: Starting a dictation in the keyboard during a session

With a session on, a tap on the microphone key SHALL start a dictation without opening the app. The keyboard SHALL show the listening state only after the app has confirmed that listening began for that dictation; if no confirmation arrives within 1 second, the keyboard SHALL take the hand-off path instead. The listening state SHALL cover the letter keys and show a level indicator, the words of the phrase being spoken when the voice library gives any, Cancel and Done, each with a VoiceOver label, SHALL keep the microphone key in its place at the right end of the bar in its active color, with Cancel at the left and Done at the right in place of the keys of the bottom row except the globe, which SHALL stay in its place where the row has one, with Cancel in the place of 123, and SHALL give one haptic tap on start where haptics are on. The words of the phrase being spoken SHALL be drawn only in the keyboard and never in the host's text. No letter, suggestion or emoji key SHALL act while the listening state is shown.

#### Scenario: Start with a session on

- **WHEN** a session is on and the person taps the microphone key
- **THEN** the app is not opened and the listening state shows within 1 second

#### Scenario: Nothing in the document while speaking

- **WHEN** the person is in the middle of a phrase and its words are shown in the panel
- **THEN** the host's text, selection and cursor are exactly as they were when the phrase began

#### Scenario: The app was stopped by iOS

- **WHEN** the app is no longer running and the person taps the microphone key
- **THEN** no listening state is shown, and within 1 second the keyboard takes the hand-off path

#### Scenario: Keys under the panel

- **WHEN** the listening state is shown
- **THEN** a touch where a letter key was inserts nothing, and the globe key still switches keyboards
