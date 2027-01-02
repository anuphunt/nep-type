# android-one-handed-keyboard Specification

## Purpose

Defines the Android keyboard's one-handed mode: how it is chosen, where the bar and keys go, the round buttons beside them, and on which screens it applies.

## Requirements

### Requirement: One-handed setting
On a phone, the keyboard's settings SHALL offer **One-handed keyboard** with Left, Off and Right. Off SHALL be the default. Choosing a different one SHALL save it, apply it at once and return to the keys. Each choice SHALL be named "One-handed keyboard, Left", "One-handed keyboard, Off" or "One-handed keyboard, Right" for TalkBack and SHALL report which one is on.

#### Scenario: Nothing chosen
- **WHEN** the person has never used the setting
- **THEN** it shows Off and the keyboard is as wide and high as before

#### Scenario: Choosing a side
- **WHEN** the person opens the keyboard's settings and chooses Left
- **THEN** the settings close and the bar and keys are at the left

#### Scenario: Choosing the current one
- **WHEN** the person taps the choice that is already on
- **THEN** nothing changes and the settings stay open

#### Scenario: Turning it off in the settings
- **WHEN** a side is on and the person chooses Off
- **THEN** the settings close and the keyboard is full width

### Requirement: Bar and keys at one side
With Left or Right on, the top bar and the keys SHALL shrink together and sit against that side, in every typing mode, on the letter, number and symbol pages, on the number keypad, with or without the number row, and in password and other protected fields. The first and last key of the longest row SHALL be within 1.5 dp of where Gboard's one-handed keyboard has them, the middle of each key row within 1 dp and the top of the keyboard within 3 dp, on the measured screens at least 350 dp wide. On a screen lower than 795 dp the lower edge of the bottom key row SHALL stay within 2.5 dp of its full-width place. On a taller screen the keyboard SHALL keep its full-width height, with empty space below the keys. The bar's text and icons SHALL shrink too, while its controls keep the widths they have at full width.

#### Scenario: Small phone
- **WHEN** Left is on on a 360 x 640 dp screen
- **THEN** the top key row runs from about 6 to 314 dp and the keyboard is about 28 dp lower than at full width

#### Scenario: Large phone with a lower screen
- **WHEN** Right is on on a 411 x 731 dp screen
- **THEN** the top key row runs from about 54 to 405 dp, the rows are about 51 dp apart and the keyboard is about 34 dp lower than at full width

#### Scenario: Tall phone
- **WHEN** Right is on on a 411 x 891 dp screen
- **THEN** the top key row runs from about 81 to 405 dp, the rows are about 47 dp apart and the top of the keyboard is where it is at full width

#### Scenario: Bar controls
- **WHEN** a side is on and the bar shows the mode, Undo, Redo, the gear and the microphone, on a screen from 300 dp wide
- **THEN** all of them are inside the width of the bar, none overlaps another, and Undo, Redo, the gear and the microphone are each 44 dp wide

#### Scenario: Number row
- **WHEN** a side is on with the number row on
- **THEN** all five rows are at that side, and on a tall screen the keyboard is as high as at full width with the number row

#### Scenario: Traditional
- **WHEN** a side is on and the mode is Traditional
- **THEN** all eleven letter keys of a row are inside the width the keys have at that side

#### Scenario: Password field
- **WHEN** a side is on and the person moves to a password field
- **THEN** the keys stay at that side and both round buttons still work

### Requirement: Round buttons beside the keys
While a side is on, two round buttons SHALL stand in the empty strip, within 2.5 dp of where Gboard has them. The upper one SHALL turn one-handed mode off and be named "Full-width keyboard". The lower one SHALL move the keys to the other side, show an arrow pointing there, and be named "Move keys to the left" or "Move keys to the right". Each SHALL have a touch area at least 44 dp wide and high that holds the whole drawn button and covers no key, and SHALL act when the finger lifts inside it. The place of Gboard's third button SHALL stay empty.

#### Scenario: Back to full width
- **WHEN** the person taps the upper button
- **THEN** the keyboard is full width, both buttons are gone and the setting shows Off

#### Scenario: Switching side
- **WHEN** the keys are at the right and the person taps the button with the arrow to the left
- **THEN** the keys are at the left, the buttons are at the right with the arrow pointing right, and the setting shows Left

#### Scenario: Sliding off a button
- **WHEN** the person presses a round button and lifts the finger outside its touch area
- **THEN** nothing changes

#### Scenario: TalkBack
- **WHEN** TalkBack is on and the person double-taps a round button
- **THEN** it does what a tap does, and the names of the keys and buttons are read from their new places

### Requirement: Typing is unchanged
At either side, taps, edge taps, key previews, held-key menus, swipe typing, sliding on Delete and moving the cursor from Space SHALL follow the shown places of the keys and otherwise work as at full width. Changing the side or going back to full width SHALL NOT change the text, the word being typed, its suggestions or the cursor, except that a key still held down SHALL first type what lifting the finger would.

#### Scenario: Tap, preview and swipe at a side
- **WHEN** the keys are at the right and the person taps `a`, then swipes `hello` in English
- **THEN** the key preview is above the shown `a`, `a` is typed, and the swipe writes `hello`

#### Scenario: Tap just past the keys
- **WHEN** the keys are at the left and a tap lands up to 8 dp to the right of `p`, outside the round buttons
- **THEN** `p` is typed

#### Scenario: Empty space
- **WHEN** the person taps the strip more than 8 dp from the keys and outside the round buttons, or the empty space a tall screen has below the keyboard's own bottom margin
- **THEN** nothing is typed and the keys stay where they are

#### Scenario: Changing side during a word
- **WHEN** the person has typed `namas`, taps a round button and types `te`
- **THEN** the word is `namaste`, with the same suggestions as at full width

#### Scenario: Changing side right after a swipe
- **WHEN** the person swipes `hello` in English and taps a round button before the word appears
- **THEN** `hello` is still written and its other choices are in the bar

#### Scenario: A gesture is under way
- **WHEN** a second finger taps a round button during a swipe, while Space is moving the cursor, while a held-key menu is open or while a slide on Delete is selecting
- **THEN** the button does nothing and the gesture goes on

### Requirement: Pages in one-handed mode
The emoji, voice and all-suggestions pages SHALL take the place and width of the bar and keys they cover, with the round buttons beside them. Using a round button SHALL keep the page open at its new place. The settings and Add word pages SHALL be full width and cover the round buttons, also for TalkBack.

#### Scenario: Emoji page
- **WHEN** the keys are at the left and the person opens the emoji page, then taps the switch button
- **THEN** the page is at the left with the buttons beside it, then stays open at the right

#### Scenario: All suggestions
- **WHEN** a side is on and the person opens all suggestions
- **THEN** the list is under the bar and as wide as it, and choosing a word works as at full width

#### Scenario: Voice page
- **WHEN** a side is on and voice typing is listening, and the person taps a round button
- **THEN** voice typing goes on, with Cancel and Done at the new place

#### Scenario: Settings page
- **WHEN** a side is on and the person opens the settings or Add word
- **THEN** the page is full width, the round buttons cannot be tapped or found by TalkBack, and closing it brings the keys back at that side

### Requirement: The choice is remembered
The choice SHALL be kept on the device and apply the next time the keyboard appears, in any app. A saved value the keyboard does not know SHALL count as Off.

#### Scenario: Another app
- **WHEN** the person chooses Right in one app and opens the keyboard in another
- **THEN** the keys are at the right

#### Scenario: After a round button
- **WHEN** the person uses a round button and the keyboard appears again later
- **THEN** it is as the button left it

### Requirement: Where it applies
One-handed mode SHALL apply on an upright phone. With the phone on its side the keyboard SHALL be full width without round buttons, and the setting SHALL be dimmed, showing the saved choice. On a screen at least 600 dp wide at its narrowest, such as a tablet or an opened folding phone, the keyboard SHALL be full width and the setting SHALL NOT be shown. A saved choice SHALL be kept in all these cases.

#### Scenario: Turning the phone
- **WHEN** a side is on and the person turns the phone on its side and back
- **THEN** the keyboard is full width without round buttons on its side, and at the chosen side again when upright

#### Scenario: Settings on its side
- **WHEN** the person opens the settings with the phone on its side
- **THEN** the setting is dimmed, shows the saved choice and cannot be changed

#### Scenario: Tablet or opened folding phone
- **WHEN** the screen is at least 600 dp wide at its narrowest
- **THEN** the settings have no one-handed choice and the keyboard is full width

#### Scenario: Narrow phone
- **WHEN** a side is on on a 320 dp wide screen
- **THEN** the keys are at that side, and both round buttons have a touch area at least 44 dp wide that covers no key
