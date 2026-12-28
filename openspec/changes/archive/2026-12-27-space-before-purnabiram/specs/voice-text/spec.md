## ADDED Requirements

### Requirement: Space before the purnabiram in a transcript
`neptype_engine_voice_text` SHALL take a flag, bit 3, for the "Space before ।" setting. With it set, in Nepali + EN and All Nepali, a `।` in the transcript that follows a word directly or after one space SHALL have exactly one no-break space (U+00A0) before it. Without it the transcript's `।` SHALL stay as it is. This SHALL also apply to the text with the transcript's own words, and SHALL NOT by itself count as a changed word. The composer's `voice` action SHALL follow the composer's own setting and ignore the bit. Text already in the document SHALL NOT change.

#### Scenario: Setting on
- **WHEN** the transcript is `म घर जान्छु। भोलि आउँछु ।` and the flag is set
- **THEN** both `।` in the inserted text have one no-break space before them, and there is no candidate with the transcript's own words

#### Scenario: Setting off or English mode
- **WHEN** the flag is not set, or the mode is English
- **THEN** each `।` in the inserted text is as in the transcript

#### Scenario: Voice insertion in a typing pad
- **WHEN** the pad's setting is on and the transcript is `म घर जान्छु।`
- **THEN** the pad shows `म घर जान्छु ।` and the returned caret counts the added space

## MODIFIED Requirements

### Requirement: Transcript processing lives in the typing engine

The typing engine SHALL provide `neptype_engine_voice_text`, taking the raw transcript,
the text before and after the caret, the typing mode and a flags value, and returning
the exact text to insert. The engine ABI version SHALL be 5: version 4 added this function and version 5
adds the "Space before ।" setting. Neither SHALL change an existing engine function. Every
adapter in the repository that checks the engine ABI version SHALL accept the lowest version that has the
functions it calls, and every newer one: 3 for JNI, 5 for Python and C++. The voice library
and the frontends SHALL NOT contain script, loanword, spacing or number rules.

#### Scenario: Engine ABI is additive

- **WHEN** a frontend built against engine ABI 3 calls only ABI 3 functions on the new engine
- **THEN** every result is the same as before this change

#### Scenario: Existing adapters still create an engine

- **WHEN** the JNI, Python and C++ (`engine.hpp`) adapters open the engine after the ABI version became 5
- **THEN** all create an engine and their existing tests pass

#### Scenario: Conformance tool gives the same text

- **WHEN** a transcript is sent to the `voice_text` operation of `neptype-conformance` and to `neptype_engine_voice_text` with the same arguments
- **THEN** both return the same output and candidates

#### Scenario: Empty transcript

- **WHEN** the raw transcript is empty or only spaces
- **THEN** the function returns NULL and nothing is inserted

#### Scenario: Long surrounding text

- **WHEN** the text before or after the caret is longer than 1 MB, is NULL, or holds bytes that are not UTF-8
- **THEN** the function still returns the text to insert, with the spacing its nearest characters ask for

#### Scenario: Refused arguments

- **WHEN** the transcript is NULL, not UTF-8 or longer than 65536 bytes, the engine is NULL, or the mode is not 0, 1 or 2
- **THEN** the function returns NULL and the process continues

#### Scenario: Nothing said is lost

- **WHEN** the function returns NULL for a transcript that is not blank
- **THEN** the frontend inserts the transcript itself, unprocessed
