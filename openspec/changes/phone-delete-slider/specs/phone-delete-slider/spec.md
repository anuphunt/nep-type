## ADDED Requirements

### Requirement: Starting the slide

On the iPhone and Android keyboards, a finger that goes down on Delete and moves at least 16 points or dp to the left before the key has repeated SHALL start the Delete slide. It SHALL work on every page of keys that has Delete and in every typing mode. It SHALL NOT start when text is selected, when nothing is before the cursor, when the app does not give the text before the cursor, in an Android raw key field, or in the emoji panel. Where it does not start, Delete SHALL act as if the finger had not moved.

While the keyboard is still changing text on iPhone, as after an earlier slide, Undo or a suggestion, a finger that has moved that far SHALL wait: the slide SHALL start once the change is done, and lifting before that SHALL delete nothing.

A tap on Delete SHALL delete once, when the finger lifts or when another key is pressed first, and before that key acts. Holding Delete still SHALL start repeating after 400 ms, and a held Delete that has repeated SHALL NOT become a slide. While the slide goes on, other touches on the keyboard SHALL do nothing.

#### Scenario: Slide starts

- **WHEN** the field reads `म घर` and the person presses Delete and moves 16 points left
- **THEN** the ruler shows and no text has been deleted

#### Scenario: Tap

- **WHEN** the person taps Delete without moving
- **THEN** one Delete happens as the finger lifts, and no ruler shows

#### Scenario: Fast typing over Delete

- **WHEN** the person presses Delete and presses `a` before lifting from Delete
- **THEN** the Delete happens first and then `a` is typed

#### Scenario: Held Delete

- **WHEN** the person holds Delete until it repeats and then moves left
- **THEN** it goes on repeating and no ruler shows

#### Scenario: Selected text

- **WHEN** text is selected and the person slides left from Delete
- **THEN** no ruler shows and lifting deletes the selection

#### Scenario: Two slides in a row on iPhone

- **WHEN** the person lifts from a slide over 60 letters and slides again while they are still being deleted
- **THEN** the second slide starts when the first deletion is done, shows only text that is left, and deletes nothing if the finger lifts before that

#### Scenario: Empty field

- **WHEN** nothing is before the cursor and the person slides left from Delete
- **THEN** no ruler shows and no text changes

### Requirement: Choosing how much

The choice SHALL always be the text right before the cursor and SHALL begin at a whole letter: a sign, joiner or consonant after a halanta belongs to the letter before it, and an emoji sequence is one letter. A space, line break, digit or punctuation mark SHALL count as one letter, also right after a halanta. The first letter SHALL be chosen where the slide starts and one more for each further 11 points or dp to the left. Moving right SHALL take letters off in the same way, and less than 16 points or dp from where the finger went down SHALL choose nothing.

While the finger stays within 12 points or dp of the left end of the row, the choice SHALL grow by one word, with the spaces after it, every 250 ms. The choice SHALL stay the same for any movement inside those 12 points. Once it has grown, moving back SHALL take letters off evenly between the inner edge of those 12 points and the 16 point mark, so that the place where the finger went down always chooses nothing.

The choice SHALL NOT reach past the text the app gave when the slide started, nor past the last 1,000 UTF-16 units before the cursor, cut at a whole letter.

#### Scenario: Nepali letters stay whole

- **WHEN** the field reads `जान्छु` and the person slides until one letter is chosen
- **THEN** the choice is `न्छु`, and two letters choose `जान्छु`

#### Scenario: Word that ends in a halanta

- **WHEN** the field reads `छन् घर` and three letters are chosen
- **THEN** the choice is ` घर`, and four letters choose `न् घर`

#### Scenario: Letter with a joiner

- **WHEN** the field reads `मन पर्‍यो` and one letter is chosen
- **THEN** the choice is `र्‍यो`

#### Scenario: Emoji

- **WHEN** the text ends in a family emoji or an emoji with a skin tone and one letter is chosen
- **THEN** the choice is the whole emoji

#### Scenario: Sliding back

- **WHEN** ten letters are chosen and the finger moves 33 points right
- **THEN** seven letters are chosen

#### Scenario: Long text

- **WHEN** the finger stays at the left end of the row and there are more words before the choice
- **THEN** one more whole word is chosen every 250 ms until the text runs out

#### Scenario: Small movement at the left end

- **WHEN** the choice has grown at the left end and the finger moves within 12 points of it
- **THEN** the choice does not get smaller

#### Scenario: Back from a long choice

- **WHEN** the choice has grown to 200 letters at the left end and the finger moves back to where it went down
- **THEN** nothing is chosen

#### Scenario: App gives only one sentence

- **WHEN** an iPhone app gives only the last sentence before the cursor
- **THEN** the choice stops at the start of that sentence

### Requirement: Showing what will go

During the slide the row that holds Delete SHALL show a ruler in place of its keys, with a red Delete button under the finger that stays inside the row. The ruler and the button SHALL have the same height, that of a key in that row, and the same top and bottom edges. The ruler SHALL have a tick for each letter that can be chosen and a taller one for each space or line break, as far as they fit, and the part to the right of the button SHALL be tinted red. The other rows SHALL stay as they are, and the keyboard's height SHALL NOT change.

The whole bar above the keys SHALL show the chosen text on one line, red on a light red ground and struck through, with line breaks shown as `↵`. If it does not fit, its beginning SHALL show and its end SHALL be cut with `…`. While nothing is chosen the bar SHALL be empty. In a password field each letter SHALL be shown as a dot, on the ruler without taller ticks.

On Android the chosen text SHALL also be selected in the app. On iPhone the keyboard SHALL NOT change the app's text, selection or cursor before the finger lifts.

Colors SHALL follow the light or dark keyboard. With Reduce Motion on iPhone, or animations off on Android, the ruler SHALL appear and go without a fade. Each touch update that changes the choice SHALL give at most one light tick of vibration, where the person has key vibration on and the system allows it; a stronger one SHALL be used where the choice comes to the start of a word.

#### Scenario: Ruler height

- **WHEN** the ruler shows, on a small or a large phone, upright or sideways
- **THEN** the ruler and the red button are as high as the keys they cover and line up at the top and bottom

#### Scenario: Preview on iPhone

- **WHEN** the field reads `मलाई यो किबोर्ड` and the person slides until `किबोर्ड` is chosen on iPhone
- **THEN** the bar shows `किबोर्ड` in red and the app has been sent no edit

#### Scenario: Preview on Android

- **WHEN** the same text is chosen on Android
- **THEN** the bar shows `किबोर्ड` in red and the app shows it selected

#### Scenario: Long choice

- **WHEN** the chosen text is wider than the bar
- **THEN** its first letters show, followed by `…`

#### Scenario: Password field

- **WHEN** the person slides in a password field where the keyboard is used
- **THEN** neither the bar nor the ruler shows a letter, or where a space is

#### Scenario: Small screen

- **WHEN** the slide is used at 320 points or 320dp wide
- **THEN** the ruler, the button and the preview stay inside the keyboard

### Requirement: Lifting deletes the choice

When the finger lifts, the keyboard SHALL delete exactly the chosen text and nothing else, show its keys and bar again, and leave the cursor where that text began. If nothing is chosen, no text SHALL change. One slide SHALL be one step for Undo where undo of typing is on (`phone-undo-redo`), and Undo SHALL bring the text back exactly. This SHALL include a slide that empties the field. Undo SHALL NOT be offered after a slide that takes all the text the history knows while the app does not show that the field starts there, nor on iPhone after a slide with the cursor inside a word being typed.

A word still being typed counts as text before the cursor, as the app shows it. If part of it is chosen, the rest SHALL stay as written and SHALL no longer be converted. If nothing is deleted, it SHALL go on being typed as before, except that on Android a word with the cursor inside it MAY end as written.

When the finger lifts, the keyboard SHALL read the text again and SHALL delete nothing if the chosen text is not where it was shown, if the field has changed or if the app does not answer. On iPhone it SHALL also delete nothing if text is selected. If the app stops accepting deletes part way, the keyboard SHALL stop. Keys pressed while the text is being deleted SHALL act after it, in order.

#### Scenario: Delete two words

- **WHEN** the field reads `मलाई यो किबोर्ड मन पर्‍यो` and the person slides until ` मन पर्‍यो` is chosen and lifts
- **THEN** the field reads `मलाई यो किबोर्ड` with the cursor at the end

#### Scenario: Text after the cursor

- **WHEN** the cursor is in the middle of the text and the person deletes three letters with the slide
- **THEN** the three letters before the cursor are gone and all text after it is unchanged

#### Scenario: Back to the start

- **WHEN** the person slides left, comes back to where the finger went down and lifts
- **THEN** no text has changed and the keys show again

#### Scenario: Undo

- **WHEN** undo of typing is on, the person deletes `मन पर्‍यो` with one slide and taps Undo
- **THEN** `मन पर्‍यो` is back exactly as written

#### Scenario: Undo after emptying a field

- **WHEN** undo of typing is on, the field held `मलाई यो` before the keyboard opened, and the person deletes all of it with one slide and taps Undo
- **THEN** the field reads `मलाई यो`

#### Scenario: Whole reported sentence deleted

- **WHEN** an iPhone app gives only the last sentence, one slide deletes all of it and the app then shows the sentence before
- **THEN** Undo is not offered

#### Scenario: Corrected word

- **WHEN** Space has just corrected `teh` to `the ` on iPhone, in an app that leaves marked text out of its report, and the person slides until `the ` is chosen and lifts
- **THEN** the bar showed `the ` and only that is deleted

#### Scenario: Word being typed

- **WHEN** the person has typed `namaste` without a space, slides until some of the word as shown is chosen, comes back to the start and lifts
- **THEN** the word is still being typed and its suggestions show

#### Scenario: Part of a word being typed

- **WHEN** the app shows `namaste`, still being typed, and the person deletes three letters with the slide and types Space
- **THEN** the field reads `nama ` and nothing is converted

#### Scenario: App changed the text on iPhone

- **WHEN** the iPhone app changes the text before the cursor during the slide and the person lifts
- **THEN** nothing is deleted

#### Scenario: Selection changed on Android

- **WHEN** the selection in the app no longer covers exactly the chosen text when the person lifts
- **THEN** nothing is deleted and Undo is not offered for the slide

#### Scenario: Next key right after the slide

- **WHEN** the person lifts and at once types `ma` on iPhone, before the app has finished deleting
- **THEN** the chosen text is gone and `ma` is typed after it

### Requirement: An interrupted slide deletes nothing

If the system takes the touch away, the field or app changes, the keyboard is hidden, the phone is locked or the keyboard's size changes during the slide, the keyboard SHALL delete nothing, end the slide and show its keys and bar again. On Android the selection SHALL go back to the cursor where it was if the field is still the same, and nothing SHALL be written if it is not. An Android app that restarts the same field with the same text SHALL NOT end the slide.

#### Scenario: Call comes in

- **WHEN** ten letters are chosen and the system cancels the touch
- **THEN** no text is deleted, and on Android the cursor is back where it was with nothing selected

#### Scenario: Field changes

- **WHEN** the app moves to another field during the slide
- **THEN** no text or cursor changes in either field

#### Scenario: Two alike boxes on a web page

- **WHEN** a page moves from one text box to another of the same kind, with other text, during the slide on Android, and the person lifts
- **THEN** no text or cursor changes in either box

#### Scenario: Same field restarted

- **WHEN** an Android app restarts the same field when the selection changes
- **THEN** the slide goes on

#### Scenario: Turned sideways

- **WHEN** the phone is turned during the slide
- **THEN** no text is deleted and the keys show in their new size

### Requirement: Screen readers

With VoiceOver or TalkBack, activating Delete SHALL delete once, as before. The ruler SHALL NOT add elements for the screen reader, and the chosen text SHALL NOT be spoken in a password field.

#### Scenario: VoiceOver

- **WHEN** VoiceOver is on and the person activates Delete
- **THEN** one Delete happens

### Requirement: Private preview

The chosen text SHALL be kept in memory only, for as long as the slide and its deletion last, apart from the undo history of `phone-undo-redo`. It SHALL NOT be written to storage, logs, crash reports or analytics, and SHALL NOT leave the device.

#### Scenario: Nothing stored

- **WHEN** text has been deleted with the slide and the keyboard's stored data is inspected
- **THEN** the text is not in it

### Requirement: iPhone trial before a public release

The slide on iPhone SHALL be controlled by one build value. It SHALL NOT be on in a public iPhone release until the trial in `design.md` has passed on a real iPhone and its result is recorded there with the iPhone model and iOS version. A simulator run SHALL NOT count. The Android release SHALL NOT wait for it.

#### Scenario: Value off

- **WHEN** the iPhone build has the value off
- **THEN** Delete acts when it is touched and repeats when held, as before this change, and no slide starts

#### Scenario: Trial fails

- **WHEN** a trial step deletes a character outside the chosen text
- **THEN** the value stays off in public releases and the result is recorded
