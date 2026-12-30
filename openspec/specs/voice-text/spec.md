# voice-text Specification

## Purpose

Defines how the typing engine turns a voice transcript into the text to insert, and how
that text enters a document without losing the person's text, caret or undo history.

## Requirements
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

### Requirement: Transcripts are never transliterated

Latin-letter words in a transcript SHALL be treated as English the person said and SHALL
NOT be converted by Roman-to-Nepali rules in any mode.

#### Scenario: English word that is also Roman Nepali

- **WHEN** the transcript is `ma office जान्छु` in Nepali + EN mode
- **THEN** the output keeps `ma` and `office` in Latin letters

### Requirement: Spacing around inserted text

The output SHALL begin with one space unless the caret is at the start of the field or
follows whitespace, an opening bracket or an opening quote, and SHALL end with one space
unless the character after the caret is whitespace or closing punctuation. Runs of spaces
inside the transcript SHALL become one space. Opening characters are `(` `[` `{` `“` `‘` `«`;
closing characters are `)` `]` `}` `”` `’` `»` `।` `॥` `.` `,` `!` `?` `;` `:` `…`. A straight
quote (`"` or `'`) before the caret is opening at the start of the text or after whitespace or
an opening bracket, and closing otherwise; a straight quote after the caret is closing.

#### Scenario: After a word

- **WHEN** the text before the caret is `म` and the transcript is `घर जान्छु`
- **THEN** the output is ` घर जान्छु ` (one leading and one trailing space)

#### Scenario: At the start of a field

- **WHEN** the text before the caret is empty and the text after it is empty
- **THEN** the output is `घर जान्छु ` (no leading space)

#### Scenario: Before closing punctuation

- **WHEN** the character after the caret is `।`
- **THEN** the output has no trailing space

#### Scenario: Inside straight quotes

- **WHEN** the text before the caret is `उसले "` and the text after it is `"`
- **THEN** the output has no leading and no trailing space

#### Scenario: After a closed quote

- **WHEN** the text before the caret is `"घर"`
- **THEN** the output begins with one space

### Requirement: No invented punctuation or capitals

The engine SHALL NOT add a full stop, comma, question mark or any other sentence
punctuation to a transcript and SHALL NOT change the case of Latin letters. A decimal
point inside a number written by a number rule is part of the number and is not covered
by this requirement.

#### Scenario: Sentence without punctuation

- **WHEN** the transcript is `तिमी कहाँ छौ`
- **THEN** the output contains no punctuation mark

### Requirement: No word is rewritten without a flag

With neither word-rule bit set (bits 0 and 1), the engine SHALL NOT change any word of a
transcript in Nepali + EN mode or English mode: number words stay words and Devanagari
words stay Devanagari. Unknown flag bits SHALL be ignored.

#### Scenario: Number words are kept

- **WHEN** the transcript is `पाँच सय रुपैयाँ` and flags is 0
- **THEN** the output contains `पाँच सय` and no digit

#### Scenario: Devanagari loanword is kept

- **WHEN** the transcript is `मेरो प्रोजेक्ट सकियो` in Nepali + EN mode and flags is 0
- **THEN** the output contains `प्रोजेक्ट`

#### Scenario: Unknown flag bits

- **WHEN** flags has bit 7 set, which no engine version defines
- **THEN** the output is the same as with that bit clear

### Requirement: Digits follow the typing mode

Digits in the output SHALL stay 0–9 in English mode. In Nepali + EN mode and in All
Nepali mode they SHALL be written ०–९ when flag bit 2 (value 4) is set and SHALL stay
0–9 when it is clear. The frontend SHALL pass its effective Nepali digits setting for
the current mode in that bit. Digits inside a word that also has Latin letters, an email
address or inline code SHALL NOT be changed.

#### Scenario: All Nepali with Nepali digits on

- **WHEN** the transcript contains `5`, the mode is All Nepali and flag bit 2 is set
- **THEN** the output contains `५`

#### Scenario: All Nepali with Nepali digits off

- **WHEN** the transcript contains `5`, the mode is All Nepali and flag bit 2 is clear
- **THEN** the output contains `5`

#### Scenario: Nepali + EN with Nepali digits on

- **WHEN** the transcript contains `5`, the mode is Nepali + EN and flag bit 2 is set
- **THEN** the output contains `५`

#### Scenario: Nepali + EN with Nepali digits off

- **WHEN** the transcript contains `5`, the mode is Nepali + EN and flag bit 2 is clear
- **THEN** the output contains `5`

#### Scenario: English keeps ASCII digits

- **WHEN** the transcript contains `5`, the mode is English and flag bit 2 is set
- **THEN** the output contains `5`

### Requirement: English is written in Nepali letters in All Nepali mode

In All Nepali mode the engine SHALL write a Latin-letter transcript word in its Nepali
spelling when the rule typing uses in that mode for an English word (`english_spelling`)
gives one for the word in lower case, and SHALL leave other Latin-letter words unchanged. This step SHALL run after
the number and loanword rules of the word-rule flags, so a number word that became
digits is not respelled.

#### Scenario: Known English word

- **WHEN** the transcript is `म office जान्छु` in All Nepali mode
- **THEN** the output contains `अफिस` in place of `office`

#### Scenario: Unknown Latin word

- **WHEN** the transcript contains a Latin-letter word the rule gives no spelling for
- **THEN** that word is unchanged

#### Scenario: Same spelling as typing

- **WHEN** an English word that `english_spelling` gives a spelling for, and that typing also reads as English in All Nepali mode, is dictated there, and the same word is typed there with no learned choice for it
- **THEN** both give the same Devanagari spelling

#### Scenario: Word that typing reads as Nepali

- **WHEN** `time` is dictated in All Nepali mode, where a typed `time` becomes `टिम`
- **THEN** the output has `टाइम`

#### Scenario: Capital letter

- **WHEN** the transcript contains `Facebook` in All Nepali mode
- **THEN** the output has the spelling the rule gives for `facebook`

#### Scenario: Capital letter inside a word

- **WHEN** the transcript contains `iPhone` in All Nepali mode
- **THEN** the output has the spelling the rule gives for `iphone`

#### Scenario: Two-letter word

- **WHEN** the transcript contains `ok` in All Nepali mode
- **THEN** the output keeps `ok`

### Requirement: The unchanged transcript stays available

Whenever the output differs from the transcript in any word, the result SHALL carry, as
its first candidate, the unchanged transcript with the same spacing as the output. When
no word was changed the result SHALL have no candidates. Digits written in the other script
alone SHALL NOT count as a changed word.

#### Scenario: Restore choice exists after a word change

- **WHEN** `office` was written as `अफिस` in All Nepali mode
- **THEN** candidate 0 is the text with `office` and the same leading and trailing spaces

#### Scenario: No restore choice when nothing changed

- **WHEN** only spacing was added
- **THEN** the result has no candidates

#### Scenario: Only digits changed

- **WHEN** the transcript is `5 जना`, the mode is All Nepali with flag bit 2 set, and the output differs from it only in the script of the digits
- **THEN** the result has no candidates, and the composer's response has no restore text

### Requirement: Nothing enters the document before the final result

Partial text SHALL NOT be committed to a document. Cancelling a session, or a session
that ends as `no_speech` or `error`, SHALL leave the document text, the selection and the
undo history exactly as they were when that session started. Phrases inserted by earlier
sessions of the same dictation SHALL stay.

#### Scenario: Cancel leaves no trace

- **WHEN** a session shows partial text and is then cancelled
- **THEN** the document text, caret, selection and undo history equal their values before the session started

#### Scenario: Cancel keeps earlier phrases

- **WHEN** one phrase was inserted and the person cancels while saying the second
- **THEN** the first phrase is still in the document and nothing of the second is

#### Scenario: No speech leaves no trace

- **WHEN** a session finishes as `no_speech`
- **THEN** nothing is inserted and the undo history is unchanged

### Requirement: Continuous dictation inserts phrase by phrase

While the microphone stays on, each phrase that ends with a 2.0 s pause SHALL be finished
and inserted as its own edit, and listening SHALL continue in a new session without
losing audio captured in between.

#### Scenario: Two phrases

- **WHEN** the person says a phrase, pauses 2.0 s and says a second phrase
- **THEN** the first phrase is in the document before the second is finished, and two undos remove the second and then the first

#### Scenario: Speech during the hand-over is kept

- **WHEN** the person starts the next phrase immediately after the pause
- **THEN** its first word is in the next inserted text

### Requirement: The microphone always turns itself off

The microphone SHALL turn off when the person stops or cancels; when a session has had
8 s of audio without any speech; when a session finishes as `no_speech`, `limit` or
`error` (the text of a `limit` session is inserted first); when the field or app
changes; and 5 minutes after the dictation started, whatever is being heard. When it
turns off the listening indicator SHALL go away. A platform that cannot reopen the
microphone by itself MAY instead stop listening, dropping all audio at once, and keep
the device's microphone open inside a voice session that the person started, that is
shown while it is open, that the person can end, and that closes after an `error`, at
the 5-minute cap, when the device locks and after a set time without a dictation.

#### Scenario: Voice session between dictations

- **WHEN** listening stops on a platform that keeps a voice session open
- **THEN** no audio reaches the voice library, the session is visibly on, and it closes by itself after its set time

#### Scenario: Silence after a phrase

- **WHEN** 8 s pass after a phrase was inserted with no further speech
- **THEN** the microphone is off and the listening indicator is gone

#### Scenario: A noisy room

- **WHEN** the fixture runner's continuous mode is fed steady noise that the gate takes for speech, for 10 minutes
- **THEN** the microphone is off no later than 5 minutes after the start, and earlier if a session ends as `no_speech` or `limit`

#### Scenario: A phrase reaches the length limit

- **WHEN** a session reaches 120 s
- **THEN** its text is inserted and the microphone turns off

### Requirement: Typing ends a dictation on desktops

A key that types a character while the microphone is on SHALL turn it off on Mac,
Windows and Linux input methods. The phrase in progress SHALL be finished and
inserted, and the characters typed meanwhile SHALL then be entered after it in the order
they were typed. When the focus leaves first, the characters SHALL be entered in the field they
were typed in, and SHALL NOT be entered in any other. They MAY be lost only when that
field is gone, refuses text, or can no longer be confirmed as the same one. A key that
types no character MAY make the platform give up inserting the phrase if it cannot hold
the key back, provided that the characters are still entered and the phrase stays offered
to the person.

#### Scenario: Letter typed while speaking

- **WHEN** the person says a phrase and types `ma` before it is inserted
- **THEN** the microphone turns off, the phrase is inserted, and `ma` is entered after it as typed text

#### Scenario: Focus moves with characters waiting

- **WHEN** the person types `ma` during a dictation and moves to another field before the phrase is inserted
- **THEN** `ma` is entered in the first field if it still takes text, and never in the second

### Requirement: NepType's mic key is not offered in English mode

In English mode NepType's own voice typing SHALL NOT be offered. Where a platform offers
the operating system's dictation in its place, it SHALL be presented as the system's
feature.

#### Scenario: English mode

- **WHEN** the typing mode is English
- **THEN** no control starts a NepType voice session

### Requirement: The result is one edit and one undo step

A session's final text SHALL be inserted at the caret as a single edit that replaces the
selection if there is one. In the typing pads one undo SHALL remove the whole insertion
and restore the previous text, caret and selection, and one redo SHALL reapply it. Text
outside the insertion SHALL NOT change.

#### Scenario: Undo removes the utterance

- **WHEN** a transcript is inserted in a typing pad and undo is used once
- **THEN** the text, caret and selection equal their values before the insertion

#### Scenario: Selection is restored by undo

- **WHEN** a transcript replaced selected text and undo is used once
- **THEN** the replaced text is back and selected

#### Scenario: Surrounding text is untouched

- **WHEN** a transcript is inserted between existing text containing a URL, an emoji and Devanagari words
- **THEN** every character before and after the insertion is unchanged

### Requirement: Inserted voice text is protected in the composer

The composer SHALL accept a `voice` action, carrying the transcript, the flags, the
caret and the end of the selection, that applies the same processing as
`neptype_engine_voice_text`, replaces the selected range and records one history entry.
Each Latin-letter word of the inserted text SHALL keep its own spelling in every mode
until that word itself is edited, deleted or given another spelling by the person, whatever
else is typed, chosen or inserted in the document. The caret and the end of the selection
SHALL count UTF-16 units of the document's source, and the response SHALL give the caret in
the same unit at the end of the inserted text, its trailing space included. The action SHALL NOT remove a spelling choice the person made on any
other word, or a learned spelling already applied to one. A word of the inserted text SHALL
take its spelling from this protection before any choice or learned spelling. The action SHALL
ignore flag bit 2 and keep 0–9 in the document; digits in the inserted text follow the pad's
mode and Nepali digits setting like other digits in the document.

#### Scenario: Later typing does not rewrite voice text

- **WHEN** a transcript containing `ma office` was inserted and the person then types more Roman Nepali after it
- **THEN** the inserted `ma office` is unchanged

#### Scenario: The same word typed afterwards

- **WHEN** a transcript containing `ma` was inserted and the person then types `ma` and a space elsewhere in the document
- **THEN** the typed word becomes `म` and the inserted `ma` is unchanged

#### Scenario: The same word typed before

- **WHEN** the person types a new `ma` earlier in the document than an inserted voice `ma`
- **THEN** the inserted `ma` is unchanged

#### Scenario: An earlier choice survives a voice insertion

- **WHEN** the person had chosen a spelling for a typed `ma` and a transcript containing `ma` is then inserted
- **THEN** the typed word keeps the chosen spelling, whether it stands before or after the insertion

#### Scenario: Learned spelling and a dictated word

- **WHEN** the person has a learned spelling for `office` and a transcript containing `office` is inserted
- **THEN** the inserted word stays `office`, and a typed `office` elsewhere keeps its learned spelling

#### Scenario: Digits in a pad

- **WHEN** a transcript containing `5` is inserted in All Nepali mode with Nepali digits on, and the mode is then changed to Nepali + EN with Nepali digits off
- **THEN** the pad shows `५` before the change and `5` after it

#### Scenario: Mode change does not rewrite voice words

- **WHEN** the typing mode is changed after a voice insertion
- **THEN** every word of the inserted text is unchanged; only its digits may change script

#### Scenario: Editing a voice word ends its protection

- **WHEN** the person changes a letter inside an inserted Latin word
- **THEN** that word is converted like typed text and the other inserted words are unchanged

#### Scenario: Choosing a spelling for a voice word

- **WHEN** the person chooses another spelling for one inserted Latin word
- **THEN** that word shows the chosen spelling, the other inserted words are unchanged and still protected, and one undo brings the word back as it was inserted, protected again

#### Scenario: Caret after an insertion

- **WHEN** a transcript is inserted after text that contains an emoji, with or without a selection
- **THEN** the response's caret is the start of the replaced range plus the UTF-16 length of the inserted text with its spaces

#### Scenario: Full stop after a dictated sentence

- **WHEN** a transcript ending in `जान्छु` was inserted with a trailing space and the person types a full stop
- **THEN** the text ends `जान्छु।` with no space before the mark

#### Scenario: Mark typed before a following word

- **WHEN** `phone` was inserted before the word `घर` and the person types a comma at the returned caret
- **THEN** the space between the inserted word and `घर` is still there

#### Scenario: Full stop after English only

- **WHEN** the document holds only the inserted `good morning` and the person types a full stop
- **THEN** the text ends `morning.` and not `morning।`

### Requirement: The composer offers and applies the restore choice

The composer's response to a `voice` action SHALL carry the restore text whenever a
word of the transcript was changed. A `voiceRestore` action SHALL replace the inserted text
with it as one undo step, protecting its Latin words and giving the caret in the same way, and
SHALL do nothing when the document was edited after the insertion.

#### Scenario: Restore in a pad

- **WHEN** `office` was inserted as `अफिस` in All Nepali mode and `voiceRestore` is applied
- **THEN** the inserted text has `office`, the response's caret is after it and its trailing space, and one undo brings `अफिस` back

#### Scenario: Restore after another edit

- **WHEN** the person typed a character after the insertion and `voiceRestore` is applied
- **THEN** the document is unchanged

### Requirement: A pending word is settled before a session starts

A Roman word that is still being composed when voice typing starts SHALL be committed or
cancelled by the frontend's existing rule before the session starts, so that the result
is never merged into a half-typed word.

#### Scenario: Composing word then voice

- **WHEN** the person has typed `jan` without finishing the word and starts voice typing
- **THEN** that word is settled first and the transcript is inserted after it as separate text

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
