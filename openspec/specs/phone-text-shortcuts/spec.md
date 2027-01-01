# phone-text-shortcuts Specification

## Purpose

Defines the saved shortcuts of the iPhone and Android apps: the list and its page, the buttons above the keys, what a tap types, and how the list stays private.

## Requirements
### Requirement: The list
A person SHALL be able to save up to 20 shortcuts, in an order they choose. Each SHALL have a label of 1 to 16 letters and one kind: a text of 1 to 500 letters, today's Nepali date or today's English date in one format of `bikram-sambat-date`. The text SHALL be kept exactly as entered, with spaces at its ends. A label or text of only spaces, and a text with a line break of any kind, tab or other control character, SHALL be refused with a message, and nothing SHALL be shortened or changed without saying so. Two shortcuts MAY have the same label.

The rules, the stored form and the limits SHALL be in the shared engine. A list saved by a newer NepType SHALL be left as it is.

#### Scenario: Saved as entered
- **WHEN** the text ` guNa eSewa 123 ` is saved
- **THEN** the stored text is ` guNa eSewa 123 `

#### Scenario: Full list
- **WHEN** there are 20 shortcuts and another is added
- **THEN** the page says "List full" and the list is unchanged

#### Scenario: Line break
- **WHEN** two lines are pasted as the text and saved
- **THEN** the page says "One line only" and nothing is saved

#### Scenario: Newer list
- **WHEN** the stored list was written by a newer version
- **THEN** no shortcut is shown, the page says "Update NepType" and the stored list is unchanged

### Requirement: Shortcuts page
Both apps SHALL have a **Shortcuts** page beside My words where a person can add, edit, reorder and delete shortcuts. The list SHALL show each label and what it types now. The form SHALL show each date format as today's date. The keyboard SHALL use a change the next time it appears. Reordering SHALL work with a screen reader. A changed form SHALL NOT be lost by a swipe or the back button without a question or a clear Cancel.

#### Scenario: Reorder
- **WHEN** the second shortcut is moved to the first place
- **THEN** the page and the keyboard show it first

#### Scenario: Delete
- **WHEN** a shortcut is deleted
- **THEN** it is gone from the page and from the keyboard, and the others keep their order

#### Scenario: Nepali date outside the table
- **WHEN** the page or the keyboard opens on a day after the last year in the calendar table
- **THEN** Nepali date shortcuts show "Update NepType" on the page and are not on the keyboard, and the other shortcuts work

### Requirement: Buttons above the keys
The keyboard SHALL show the shortcuts as buttons in the bar, in the order of the list, in every typing mode, when all of these hold: the field allows them, the keyboard holds no word that is not finished, the bar and keys are not covered by a page, and the bar has nothing to show or only Undo and Redo. Suggestions, full-stop choices, restore chips, emoji, dictation controls and copied text SHALL take their place at once. Where letters go straight into the text and the bar has no suggestions (Traditional, email and link fields, and English where the app turns suggestions off) the buttons SHALL stay while typing. With no shortcut to show, the bar SHALL be as it is without this feature.

The buttons SHALL be after the mode chip and after Undo and Redo when those are shown, and before the gear and the microphone. They SHALL overlap nothing, be at least 44 points or 44dp wide and as high as the bar to touch, and scroll sideways when they do not all fit. A label that does not fit SHALL be shortened between whole letters. With less than 44 points or 44dp of room none SHALL be shown.

Showing or hiding them SHALL NOT wait for storage or the engine on a key press.

#### Scenario: Empty message
- **WHEN** the keyboard opens in an empty message and there are two shortcuts
- **THEN** both labels are in the bar and the mode, the gear and the microphone can still be used

#### Scenario: Typing starts
- **WHEN** the person types the first letter of a word in Nepali + EN or All Nepali
- **THEN** its suggestions are shown as fast as without shortcuts and no shortcut is in the bar

#### Scenario: Between words
- **WHEN** a word has been finished with Space and only Undo and Redo are in the bar
- **THEN** the shortcuts are after them

#### Scenario: More than fit
- **WHEN** there are 20 shortcuts at 320 points or 320dp wide with Undo, Redo, the gear and the microphone
- **THEN** nothing overlaps, and the last shortcut can be reached by scrolling and with a screen reader

#### Scenario: Scrolling is not a tap
- **WHEN** a sideways drag starts on a shortcut and ends on one
- **THEN** the shortcuts scroll and nothing is typed

#### Scenario: Traditional
- **WHEN** the mode is Traditional
- **THEN** the shortcuts are shown, stay while letters are typed, and type the same text as in the other modes

### Requirement: What a tap types
A tap SHALL type the shortcut's text exactly as saved at the cursor, or in place of the selected text, with no conversion, correction or added space, in every typing mode. A word still being typed SHALL first be finished as an emoji tap finishes it, and SHALL NOT be lost. A date SHALL be worked out at the tap. The text SHALL be one undo step of its own.

The next word SHALL start fresh: until the next edit, cursor move or field change the keyboard SHALL NOT take the text, or a word in it, back to be converted, corrected or joined to new letters, and SHALL NOT offer other spellings, an emoji or full-stop choices for it.

#### Scenario: Saved text
- **WHEN** the shortcut with the text `guNa eSewa 123.45` is tapped in All Nepali with Nepali digits on
- **THEN** exactly `guNa eSewa 123.45` is added

#### Scenario: Unfinished word
- **WHEN** `ma` is still being typed in Nepali + EN and a shortcut that types `नमस्ते` is tapped before the bar has changed
- **THEN** the field reads `मनमस्ते`

#### Scenario: Unfinished English word
- **WHEN** `hel` is still being typed in English and a shortcut that types `Ram` is tapped before the bar has changed
- **THEN** no letter of the word is lost and `Ram` comes after it

#### Scenario: After midnight
- **WHEN** the keyboard was opened before midnight and a date shortcut is tapped after it
- **THEN** the new day's date is typed

#### Scenario: Next word
- **WHEN** a shortcut that types `नमस्ते`, `Ram` or `ram@example.com` has been tapped in Nepali + EN and the person types `ma` and Space
- **THEN** the shortcut's text is unchanged and `म ` follows it

#### Scenario: Two shortcuts
- **WHEN** a shortcut that ends in a word has been tapped
- **THEN** the shortcuts are still in the bar and a second one can be tapped, and its text follows the first

### Requirement: Fields without shortcuts
Shortcuts SHALL NOT be shown, spoken or typed in password fields (visible ones too), new-password, one-time code, number, phone, payment card, date and time fields, fields that take raw keys or do not say what they are, or NepType's own box for Roman letters. They SHALL be shown in email and link fields, where typing stays plain letters and the bar's other controls stay hidden. A tap SHALL be ignored when the field has changed to one without shortcuts.

#### Scenario: Password field
- **WHEN** a password field is focused and there are shortcuts
- **THEN** no shortcut is in the bar or offered to a screen reader

#### Scenario: Email field
- **WHEN** an email field is focused and a shortcut types an email address
- **THEN** the shortcut is in the bar and a tap types the address

#### Scenario: Field without a type
- **WHEN** a field does not report what kind it is
- **THEN** no shortcut is shown

#### Scenario: Clock put right
- **WHEN** the keyboard started while the phone's date was wrong and opens again after it was put right
- **THEN** the Nepali date shortcuts are shown for the right day

#### Scenario: Moving to a password field
- **WHEN** focus moves from a message to a password field
- **THEN** the shortcuts are gone at once

### Requirement: Shortcuts stay on the phone
The list SHALL be kept only on the device. No label or text SHALL be sent over a network or be in analytics, logs, crash reports or word reports, and no use of a shortcut SHALL be counted. The list SHALL be left out of phone backups and of copies to a new phone. A screen reader SHALL say a shortcut's label and not its text on the keyboard. The iPhone keyboard SHALL read the list with Full Access off and SHALL NOT write it. The privacy page SHALL say in English and Nepali that shortcuts stay on the phone and are not in backups.

#### Scenario: Full Access off
- **WHEN** a shortcut is saved in the iPhone app and the keyboard opens with Full Access off
- **THEN** the shortcut is in the bar and works

#### Scenario: Backup
- **WHEN** the files of a phone backup or a transfer to a new phone are listed
- **THEN** the shortcuts are not among them

#### Scenario: Nothing learned
- **WHEN** a shortcut has been tapped several times
- **THEN** none of its words is in the learned choices because of that
