## MODIFIED Requirements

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
