## MODIFIED Requirements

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
