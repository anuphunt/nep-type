## MODIFIED Requirements

### Requirement: Voice settings in the keyboard

The keyboard's settings SHALL have a group "Voice typing (Beta)" with two switches, "English words in English" and "Numbers as digits", and a line that says voice typing is turned on and off in the NepType app. The group SHALL have no switch for voice typing itself. Both SHALL be on by default and SHALL be passed to the engine's voice text call as flags with the values 1 and 2. The keyboard SHALL also pass the value 4 when its existing Nepali digits choice is in effect, which is in All Nepali mode with "Nepali digits" on, and in Traditional mode whatever that switch was saved as, and SHALL add no new switch for it. It SHALL pass the value 8 when its existing "Space before ।" setting is on. The settings SHALL be kept in the keyboard's own storage and SHALL work without Full Access. The group SHALL be absent when voice typing is switched off in the app, when the keyboard is not built for arm64 and when `voice-model.bin` is not in the app.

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

- **WHEN** a phrase is inserted in All Nepali mode with both switches on, once with "Nepali digits" on and once with it off
- **THEN** the engine is called with flags 7 and then with flags 3

#### Scenario: Traditional mode

- **WHEN** the mode is Traditional and "Nepali digits" was saved off
- **THEN** the flags passed include the value 4

#### Scenario: Nepali digits do not apply in Nepali + EN

- **WHEN** "Nepali digits" is on and a phrase is inserted in Nepali + EN mode
- **THEN** the flags passed do not include the value 4

#### Scenario: Space before ।

- **WHEN** a phrase is inserted once with "Space before ।" on and once with it off
- **THEN** the flags include the value 8 the first time and not the second
