## MODIFIED Requirements

### Requirement: What one step is

The iPhone and Android keyboards SHALL keep a history of steps for the current field. Each step SHALL hold the text it removed and the text it put there, whole letters only, however many edits it took. A step SHALL be one of these:

- a word the keyboard finished, in any typing mode, together with the space, mark or line break that finished it, with any correction made by that key;
- a run of digits, marks or emoji typed without a word, up to the next word or space, which is included;
- one replacement of written text by a tapped suggestion, emoji, full-stop choice or restore chip, or by typing a letter into a finished word, including any part of the word after the cursor;
- one swiped word with its space;
- one paste from the paste chip;
- the text of one tapped shortcut (`phone-text-shortcuts`);
- a run of Delete presses, a held Delete or one Delete slide, with no other edit in between.

A mark that takes the place of the space at the end of the latest step SHALL become part of that step, and so SHALL the first space typed right after a finished word or chosen suggestion that does not end in one. A word still being typed SHALL NOT be a step until it is finished, also where its letters go straight into the text. Deleting letters of a word still being typed SHALL NOT be a step. The history SHALL keep the latest 20 steps, and only those that lie within about the last 1,000 characters before the cursor; a longer paste SHALL NOT be a step and SHALL end the history before it. A replacement that includes text after the cursor SHALL be a step and SHALL also end the history before it, because its Undo leaves the cursor after that text. Delete where nothing is before the cursor in the field SHALL NOT be a step and SHALL leave the history as it is.

#### Scenario: Word with its space

- **WHEN** the person types `ma`, Space, `office`, Space in Nepali + EN and taps Undo
- **THEN** the field reads `म ` with the cursor at the end

#### Scenario: Chosen suggestion

- **WHEN** the finished word at the cursor is replaced by a tapped suggestion, the person types Space, so that the bar no longer shows the word's alternatives, and taps Undo once
- **THEN** the space and the suggestion are gone and the word that was there before the tap is back, with the spacing it had

#### Scenario: Suggestion with the cursor inside the word

- **WHEN** the cursor is inside a written word, a tapped suggestion replaces all of it, and the person types Space and taps Undo
- **THEN** the whole earlier word is back, the cursor is after it, and steps from before the replacement cannot be undone

#### Scenario: Double space

- **WHEN** the person writes `म घर`, types Space twice quickly, which gives `म घर। `, and taps Undo
- **THEN** the field reads `म `

#### Scenario: Mark in place of an automatic space

- **WHEN** a tapped suggestion finishes the word being typed as `office `, the person types a comma, which gives `office,`, then Space, and taps Undo
- **THEN** `office, ` is removed in one step

#### Scenario: Letter added to a finished word

- **WHEN** the field reads `घर`, the person types a letter against it and then Space, and taps Undo
- **THEN** the field reads `घर`

#### Scenario: Correction by Space

- **WHEN** `teh` and Space gave `the ` and the person dismisses the restore chip by typing `cat` and Space, then taps Undo twice
- **THEN** the first tap removes `cat ` and the second removes `the `

#### Scenario: Restore chip used

- **WHEN** `teh` and Space gave `the `, the person taps the restore chip, which gives `teh`, types Space and taps Undo
- **THEN** the field has `the ` again

#### Scenario: Word lost to Delete

- **WHEN** the person writes `म office `, holds Delete until `office ` is gone, and taps Undo
- **THEN** the field reads `म office `

#### Scenario: Delete that takes part of a letter

- **WHEN** the person writes `छु `, `श्रीमान् ` or a family emoji, presses Delete once or twice, whatever the app removes for each press, and taps Undo
- **THEN** the field reads exactly as it did before the first Delete

#### Scenario: Traditional layout

- **WHEN** the person types two words with the Traditional layout, each followed by Space, and taps Undo
- **THEN** only the second word and its space are removed

#### Scenario: In the middle of a Traditional word

- **WHEN** the person has typed some letters of a word with the Traditional layout
- **THEN** no button is shown, and after Space one Undo removes the whole word

#### Scenario: Word after a long text

- **WHEN** the person has written more than 1,000 characters in the field, writes one more word and Space, and taps Undo
- **THEN** only that word and its space are removed and no other character changes

#### Scenario: Paste over the limit

- **WHEN** the person writes a word and pastes 3,000 characters from the paste chip
- **THEN** neither button is shown, and a word written after the paste can be undone

#### Scenario: Shortcut

- **WHEN** the person types `ma`, taps a shortcut that types `नमस्ते` and taps Undo
- **THEN** `नमस्ते` is gone and `म` stays

### Requirement: Where the buttons are

The bar SHALL show Undo and Redo, in this order, when at least one of them is available, no word is being typed and the bar has no suggestion, full-stop choice, restore chip, emoji or dictation control to show. They SHALL be before the paste chip in priority. While they are shown and one is not available, that one SHALL be dimmed and disabled in its place, so that the other does not move. When neither is available, nothing SHALL be shown and no space SHALL be reserved.

After a chosen suggestion the bar SHALL show that word's alternatives for as long as it does without this change; Undo SHALL appear once they are gone. After a tap on Undo or Redo the buttons SHALL stay, also where the word at the cursor has alternatives, until the next key, cursor move or field change.

Each button SHALL be at least 44 points or 44dp wide and as high as the bar. On iPhone the pair SHALL be at the left end of the bar. On Android it SHALL be in the middle of the content area, between the mode chip and the right action area. While saved shortcuts are shown (`phone-text-shortcuts`) the pair SHALL be directly after the mode chip on both, with the shortcuts after it. The buttons SHALL NOT overlap the mode name, the gear or the microphone key at 320 points or 320dp wide; on iPhone the short mode name SHALL be used where the full one does not fit.

Their labels for screen readers SHALL be "Undo" and "Redo". They SHALL be drawn as arrows, give the same key feedback as the bar's other buttons, and not repeat when held.

#### Scenario: Between words

- **WHEN** the person writes a word and Space and no suggestion is shown
- **THEN** Undo is available and Redo is dimmed

#### Scenario: Redo after undoing a suggestion

- **WHEN** an Undo brings back a replaced word and the cursor is right after it
- **THEN** Undo and Redo stay in the bar, and the word's alternatives are not shown in their place

#### Scenario: Typing starts

- **WHEN** the buttons are shown and the person types a letter
- **THEN** the suggestions take their place at once, and the buttons are back after the word is finished

#### Scenario: Restore chip

- **WHEN** Space has just corrected `teh` to `the `
- **THEN** the restore chip is shown and not the buttons

#### Scenario: Copied text waiting

- **WHEN** the clipboard has fresh text and there is a step to undo
- **THEN** Undo and Redo are shown and not the paste chip

#### Scenario: Narrow phone

- **WHEN** the buttons are shown at 320 points or 320dp wide with the gear and the microphone key
- **THEN** nothing in the bar overlaps and the mode can still be changed
