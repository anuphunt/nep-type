## ADDED Requirements

### Requirement: The engine owns next words
The shared engine SHALL decide which pairs are learned, how they are ranked and dropped, and what is suggested. The keyboards SHALL only report pairs, store the engine's text and show its suggestions.

#### Scenario: Same words on both phones
- **WHEN** the same pairs are typed on the same days on an Android phone and an iPhone
- **THEN** both suggest the same words in the same order

### Requirement: Off until turned on
Next words SHALL be off by default. While off, the keyboard SHALL learn nothing, suggest nothing and not touch the stored file. Turning the switch off SHALL keep what was learned.

#### Scenario: Never turned on
- **WHEN** a person types नेपाल जाने three times with the switch never turned on
- **THEN** no next word is shown and no file exists

### Requirement: What a pair is
A pair SHALL be two Nepali words the keyboard wrote one after the other in the same field, with exactly one space between them. Marks after the second word SHALL be left out of it.

#### Scenario: A mark ends the sentence
- **WHEN** a person writes म घर। भोलि
- **THEN** म and घर are a pair, and घर and भोलि are not

#### Scenario: English word between
- **WHEN** a person writes म office जान्छु in Nepali + EN
- **THEN** no pair is learned

### Requirement: Only Nepali words are stored
The engine SHALL store only words of 1 to 32 code points made of Devanagari letters and signs, ZWJ or ZWNJ, with at least one letter, whatever a keyboard sends.

#### Scenario: Numbers and links
- **WHEN** a Nepali word is followed by `9841000000`, `१२३`, `neptype.app` or `me@example.com`
- **THEN** nothing is learned from it

### Requirement: What the keyboard reports
A keyboard SHALL report a pair for words written in Nepali + EN or All Nepali by Space, Return, a mark or a tap in the bar. It SHALL NOT report pasted, dictated or existing text, a word at the caret swapped for another, a finished word taken up again, words joined by a mark, or Traditional layout typing.

#### Scenario: Moved caret
- **WHEN** a person types a word, moves the caret elsewhere and types a second word
- **THEN** no pair is learned

### Requirement: A deleted word is not learned
The newest pair SHALL be dropped when the person deletes any part of its second word, swaps that word or brings back its typed letters. It SHALL be stored when the next word is written, on Return, when the field changes or is emptied by the app, or when the keyboard closes.

#### Scenario: Deleted and typed again
- **WHEN** a person types नेपाल जाने, deletes जाने, types it again and sends the message
- **THEN** the pair counts once

### Requirement: Where nothing is learned or suggested
A keyboard SHALL neither learn nor suggest next words in password, email, web address, number, phone or one-time code fields, or in a field that turns suggestions or autocorrection off. The Android keyboard SHALL also learn nothing in a field that sets `IME_FLAG_NO_PERSONALIZED_LEARNING`.

#### Scenario: Protected fields
- **WHEN** the same two words are typed in each of these fields with the switch on
- **THEN** the stored file does not change

### Requirement: Suggested from the second time
A pair SHALL be suggested once it has been typed twice, however far apart. At most two words SHALL be suggested: those with the most faded points, then the one typed most recently, then by code point.

#### Scenario: Typed twice
- **WHEN** नेपाल जाने has been typed twice and the person types नेपाल and a space
- **THEN** जाने is shown

#### Scenario: Typed once
- **WHEN** a pair has been typed once
- **THEN** its second word is not suggested

### Requirement: Points fade
The first time SHALL give a pair 100 points. Each later time SHALL add 100 to its faded points, with a result from 200 to 1,000. Points SHALL halve every 90 days since the pair was last typed. A time before 1 January 2026 or before the stored day SHALL fade nothing.

#### Scenario: Newer habits win
- **WHEN** one word was typed ten times after नेपाल two years ago, and another twice this week
- **THEN** the one from this week comes first

### Requirement: Showing next words
Next words SHALL be shown in both Nepali modes when nothing is selected, the text before the caret ends with a Nepali word and exactly one space, the caret is at the end of the text or line, and the bar has nothing else to show. The mode and settings controls SHALL stay, no word SHALL be highlighted, and a screen reader SHALL say that they are next words.

#### Scenario: Other content first
- **WHEN** full-stop choices, a correction, the undo after a tapped word or a paste offer is showing
- **THEN** no next word is shown

### Requirement: Only a tap writes a next word
Space, Return, marks and letters SHALL behave as if no next word were shown. A tap SHALL write the word and a space and count as typing it. A tap SHALL write nothing when the text before the caret has changed since the word was offered.

#### Scenario: Space
- **WHEN** जाने is shown after नेपाल and a space, and the person presses Space
- **THEN** जाने is not written

#### Scenario: Tap, then Space
- **WHEN** the person taps जाने and then presses Space
- **THEN** the text is `नेपाल जाने ` with one space at the end

### Requirement: The stored table
The table SHALL hold only pairs, their points and the day each was last typed, up to 2,000 pairs. When it is full, a new pair SHALL replace the one with the fewest faded points, and of equals the one typed longest ago.

#### Scenario: Full table
- **WHEN** the table holds 2,000 pairs and a new pair is typed
- **THEN** the new pair is stored and the weakest old one is gone

### Requirement: Damaged, newer and unreadable tables
Missing or damaged text SHALL be read as an empty table, and entries outside the limits SHALL be dropped. A table from a newer version, or a file that cannot be read, SHALL be left unchanged, with nothing learned or suggested.

#### Scenario: Phone not unlocked yet
- **WHEN** the Android keyboard is used before the first unlock after a restart, and again after it
- **THEN** nothing is suggested before the unlock, and every learned pair is there after it

### Requirement: Learned pairs stay on the phone
The table SHALL be kept in the keyboard's private storage, excluded from backups. Learned pairs SHALL never be sent over the network or written to analytics, logs or word reports. The privacy page SHALL say what is remembered, how to clear it, and that an iPhone keyboard cannot detect private browsing.

#### Scenario: Backup
- **WHEN** a backup of the phone is restored on another phone
- **THEN** no learned pair is on the other phone

### Requirement: Clearing
Keyboard settings SHALL offer **Clear learned next words** whenever a table is stored, even while next words are off, and SHALL ask once more before clearing. Clearing SHALL delete the file, the waiting pair and the suggestions, and a write already under way SHALL NOT bring them back. Learned word choices SHALL NOT change.

#### Scenario: Clear
- **WHEN** a person clears learned next words while a pair is still being written
- **THEN** no file is left and no next word is shown
