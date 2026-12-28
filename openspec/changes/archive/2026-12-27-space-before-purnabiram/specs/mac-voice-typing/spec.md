## MODIFIED Requirements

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

### Requirement: Two voice settings are kept by the input method and are on by default

The input method SHALL store two settings, `English words in English` and `Numbers as digits`, both on when never changed, show them in the input menu as checkable items `Voice: English words in English` and `Voice: numbers as digits` wherever the voice item is shown, and pass them to the engine's voice text call on every phrase as flag bit 0 (value 1) and flag bit 1 (value 2). It SHALL also pass, as flag bit 2 (value 4), the effective value of its existing Nepali digits setting for the current mode, which is off outside All Nepali mode, and, as flag bit 3 (value 8), its "Space before ।" setting; voice typing adds no menu item for either. The stored values SHALL persist across restarts of the input method. The input method MUST NOT itself change words, numbers or digits. Once `shared/voice/strings.json` holds the labels of these settings, the items SHALL take them from there, after `Voice: `. Where Mac text about these settings is written in Nepali, it SHALL use the labels `अङ्ग्रेजी शब्द अङ्ग्रेजीमै` and `सङ्ख्या अङ्कमा`.

#### Scenario: Defaults in Nepali + EN

- **WHEN** neither setting has ever been changed, the mode is Nepali + EN and a phrase finishes
- **THEN** both items are checked and the engine's voice text call receives flags value 3

#### Scenario: All Nepali with Nepali digits on

- **WHEN** the mode is All Nepali, the Nepali digits item is checked and a phrase finishes
- **THEN** the engine's voice text call receives flags value 7

#### Scenario: All Nepali with Nepali digits off

- **WHEN** the mode is All Nepali, the person has unchecked the Nepali digits item and a phrase finishes
- **THEN** the engine's voice text call receives flags value 3

#### Scenario: Turning one off is passed to the engine

- **WHEN** the mode is Nepali + EN, the person unchecks `Voice: numbers as digits` and then finishes a phrase
- **THEN** the engine's voice text call receives flags value 1

#### Scenario: Settings persist

- **WHEN** the person unchecks `Voice: English words in English` and the input method restarts
- **THEN** the item is still unchecked

#### Scenario: Space before the purnabiram

- **WHEN** the voice settings are unchanged, the mode is Nepali + EN, "Space before ।" is on and a phrase finishes
- **THEN** the engine's voice text call receives flags value 11
