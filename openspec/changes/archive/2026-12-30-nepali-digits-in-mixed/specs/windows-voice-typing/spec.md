## MODIFIED Requirements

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
