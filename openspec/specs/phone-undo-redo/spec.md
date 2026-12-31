# phone-undo-redo Specification

## Purpose
Undo and redo in the bar above the keys on the Android and iPhone keyboards: what one step is, when the buttons show, and when the history is forgotten so that nothing but the keyboard's own text is ever changed.
## Requirements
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

### Requirement: Undo and redo

Undo SHALL take back the latest step and Redo SHALL put back the step undone last, each as one tap. The cursor SHALL be after the changed text. Undone text SHALL come back exactly as written, without converting it again. A run of Delete, digits or marks that is still open SHALL be ended by the tap and be the step it takes back. The next key SHALL act on the text as it is after the undo or redo, without a double space, automatic space or suggestion from before it. A new edit by the keyboard SHALL clear what could be redone. Undo and Redo SHALL NOT report a pick or a use to the learned choices.

#### Scenario: Undo then redo

- **WHEN** the person writes three words, taps Undo twice and Redo twice
- **THEN** the field reads exactly as it did before the first tap

#### Scenario: Typing after undo

- **WHEN** the person undoes a word and then writes another
- **THEN** Redo is not available and Undo removes the new word

#### Scenario: Space or full stop right after undo

- **WHEN** the person writes two words, taps Undo and at once types Space or a full stop
- **THEN** the key does what it does at that place in text written earlier: the space is written and does not become a full stop

#### Scenario: Nothing is learned

- **WHEN** a word is undone and redone five times
- **THEN** the learned choices are unchanged

### Requirement: Only text the keyboard still knows

Before each undo or redo the keyboard SHALL check that nothing is selected, that the field is the one the history belongs to, and that the text before the cursor ends with exactly what the history says is there. This SHALL also be checked when the step removes nothing. On Android it SHALL compare all of the text the history knows before the cursor, and SHALL make the change as one batch edit. On iPhone, where the app may report only part of the text, the part reported SHALL agree and SHALL be at least 8 characters, all the text the step would remove, or all the text the history knows; if the step also writes text, the part reported SHALL reach past the text to remove unless the field starts there. On iPhone the text the app reports after the cursor SHALL also agree with what it reported when the history began, less what a step replaced; more or less of the same text, other spaces and missing line breaks agree. If the app reports nothing after the cursor and only part of the text before it, and that part is also the end of an earlier line the history knows, the check SHALL fail. When the history says that nothing is before the cursor, the check SHALL pass only if the app reports an empty text there and, on iPhone, either text after the cursor or that the field has no text. If a check fails or the app does not answer, the keyboard SHALL change nothing, forget the history and hide the buttons.

An undo or redo SHALL never remove a character outside the text of its step. If on iPhone the app stops accepting the change part way, the keyboard SHALL stop, SHALL NOT insert the other half of the step and SHALL forget the history.

#### Scenario: App changed the text

- **WHEN** the app replaces or clears the text after the last word, as a chat does after Send, and the person taps Undo before the buttons have gone
- **THEN** nothing is deleted or inserted and the buttons go away

#### Scenario: Text the keyboard did not write

- **WHEN** the field held `नमस्ते ` before the keyboard opened, the person writes `साथी ` and taps Undo until the button is not available
- **THEN** the field reads `नमस्ते `, and Redo puts `साथी ` back after it

#### Scenario: Back to an empty field

- **WHEN** the person writes two words in an empty field, undoes both and redoes both, or deletes the only word and taps Undo
- **THEN** the words are back exactly as written

#### Scenario: Back to the start of a field with text

- **WHEN** the field has text, the cursor is at its start, and the person writes a word, taps Undo and then Redo
- **THEN** the word is back at the start and the other text is unchanged

#### Scenario: Nothing to remove but the text has changed

- **WHEN** the next Undo or Redo would only insert text and the app has changed the text before the cursor
- **THEN** nothing is inserted and the buttons go away

#### Scenario: App does not answer

- **WHEN** the history knows text before the cursor, the app reports none, and the person taps Undo
- **THEN** nothing is deleted or inserted

#### Scenario: App ignores deletes

- **WHEN** an iPhone app accepts no deletes during an Undo of a replacement
- **THEN** the earlier word is not inserted and the buttons go away

#### Scenario: Selection

- **WHEN** the person selects text and the bar still shows Undo
- **THEN** a tap changes nothing

### Requirement: When the history is forgotten

The keyboard SHALL forget the whole history when the cursor moves other than by the keyboard's own edit, text is selected, the field or app changes, the app edits the text, an editor action such as Send is used, the keyboard is hidden, a dictation starts, dictated text is written, removed or put back, or an edit's removed text is not known exactly. The keyboard's own cursor moves and editor actions SHALL count, however soon after an edit they come. The selection made by a Delete slide SHALL NOT count. Typing over a selection SHALL forget the history and start a new one with that edit left out. The keyboard's own edits reported late by the app SHALL NOT count as a cursor move while the text before the cursor is what the history says. When typing pauses, the keyboard SHALL compare the text once and forget the history if it does not agree.

#### Scenario: Cursor moved

- **WHEN** the person writes two words and taps in the middle of the first
- **THEN** neither button is shown

#### Scenario: Cursor moved where the text repeats

- **WHEN** the person writes `घर घर घर ` and taps after the first `घर ` or at the start, or writes `घर ` on two lines and taps at the end of the first
- **THEN** neither button is shown and no text changes

#### Scenario: Cursor moved with the space bar

- **WHEN** the person writes a word and at once drags on Space to move the cursor
- **THEN** neither button is shown

#### Scenario: Message sent

- **WHEN** the person writes a word and at once sends the message, and the chat clears its field
- **THEN** neither button is shown

#### Scenario: Delete slide

- **WHEN** the person writes two words on Android, slides on Delete over the last one and lifts, then taps Undo
- **THEN** the deleted word is back

#### Scenario: Keyboard hidden

- **WHEN** the person writes a word, hides the keyboard and opens it again in the same field
- **THEN** neither button is shown

#### Scenario: Dictated text

- **WHEN** the person writes a word and then dictates, uses the dictation's own Undo or restore, or taps "Insert dictation"
- **THEN** neither Undo nor Redo of typing is shown, and later Undo taps never change the dictated text

#### Scenario: Deleting past the keyboard's own text

- **WHEN** the person writes one word and holds Delete until text from before the keyboard opened is deleted, and the keyboard cannot tell exactly what was deleted
- **THEN** the history is empty and no button is shown

#### Scenario: Pause inside a word

- **WHEN** the person writes a word, types part of the next one and pauses, or the app restarts the field or reports late there, whether or not the app reports the marked letters
- **THEN** the first word can still be undone after the second one is finished and undone

#### Scenario: Fast typing in a slow app

- **WHEN** the person types ten words quickly and the app reports the cursor late
- **THEN** the history holds the ten words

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

### Requirement: Private history

The history, including the text it knows before the cursor, SHALL be kept in memory only. It SHALL NOT be written to storage, logs, crash reports or analytics, and SHALL NOT leave the device. No history SHALL be kept in a literal field (password, one-time code, email, link, number or phone) and none SHALL be carried into or out of one.

#### Scenario: Password field

- **WHEN** the person types in a password field
- **THEN** no history is kept and no button is shown there

#### Scenario: Nothing stored

- **WHEN** words have been written, undone and redone and the keyboard's stored data is inspected
- **THEN** none of those words is in it because of undo and redo

### Requirement: iPhone trial before a public release

Undo and redo on iPhone SHALL be controlled by one build value. They SHALL NOT be in a public iPhone release until the trial in `design.md` has passed on a real iPhone and its result is recorded there with the iPhone model and iOS version. A simulator run SHALL NOT count. If the trial fails, the value SHALL be off, the reason SHALL be recorded in `design.md` and the Android release SHALL NOT wait.

#### Scenario: Trial fails

- **WHEN** any step of the trial removes or adds a character outside the step's text
- **THEN** the iPhone build has no undo or redo buttons, and the result is recorded

#### Scenario: Value off

- **WHEN** the iPhone build has the value off
- **THEN** the bar and typing are the same as before this change and no history is kept

