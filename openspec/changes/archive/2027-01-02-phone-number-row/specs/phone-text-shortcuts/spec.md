# phone-text-shortcuts Specification

## MODIFIED Requirements

### Requirement: What a tap types
A tap SHALL type the shortcut's text exactly as saved at the cursor, or in place of the selected text, with no conversion, correction or added space, in every typing mode. A word still being typed SHALL first be finished as an emoji tap finishes it, and SHALL NOT be lost. A date SHALL be worked out at the tap. The text SHALL be one undo step of its own.

The next word SHALL start fresh: until the next edit, cursor move or field change the keyboard SHALL NOT take the text, or a word in it, back to be converted, corrected or joined to new letters, and SHALL NOT offer other spellings, an emoji or full-stop choices for it.

#### Scenario: Saved text
- **WHEN** the shortcut with the text `guNa eSewa 123.45` is tapped in All Nepali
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
