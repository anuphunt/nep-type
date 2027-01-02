# ios-one-handed-keyboard Specification

## Purpose
Defines the iPhone keyboard's one-handed mode: how it is chosen, where the keys go, how to return to full width, and on which screens it applies.
## Requirements
### Requirement: One-handed setting
On an iPhone whose screen is at least 375 points wide when upright, the keyboard's settings SHALL offer **One-handed keyboard** with Left, Off and Right. Off SHALL be the default. Choosing a different one SHALL apply it at once and return to the keys.

#### Scenario: Nothing chosen
- **WHEN** the person has never used the setting
- **THEN** it shows Off and the keys are full width

#### Scenario: Choosing a side
- **WHEN** the person opens the keyboard's settings and chooses Left
- **THEN** the settings close and the keys are at the left

#### Scenario: Choosing the current one
- **WHEN** the person taps the choice that is already on
- **THEN** nothing changes and the settings stay open

#### Scenario: Turning it off in the settings
- **WHEN** the keys are at one side and the person chooses Off
- **THEN** the settings close and the keys are full width

### Requirement: Keys at one side
With Left or Right on, the key rows SHALL be 320 points wide against that side of the keyboard, with the same height and rows as in full width. That width SHALL be the same on every iPhone where the mode applies, and the ends of the longest key row SHALL be within half a point of those of Apple's one-handed keyboard. This SHALL hold in every typing mode, on the letter, number and symbol pages, with or without the number row, and in password and other protected fields. The suggestion bar and the emoji, voice, settings, report and add-word pages SHALL stay full width, except that the voice page's Cancel and Done SHALL take the places of the shown bottom-row keys, as they do in full width. The full list of suggestions SHALL take the width of the keys.

#### Scenario: Each side
- **WHEN** Left, then Right, is chosen on a 393-point wide iPhone
- **THEN** the key rows run from the left edge to 320 points, then from 73 points to the right edge, and the suggestion bar has the same width as before

#### Scenario: Same size as Apple's keyboard
- **WHEN** a side is on, on a 375, 402 or 440-point wide iPhone in Nepali + EN, with the number row off
- **THEN** `q` to `p` runs from 4 to 316 points at the left, or from 318 to 4 points before the right edge at the right, as on Apple's one-handed keyboard

#### Scenario: Traditional
- **WHEN** a side is on and the mode is Traditional
- **THEN** all eleven letter keys of a row are inside the 320 points

#### Scenario: Number row
- **WHEN** a side is on with the number row on
- **THEN** the number row is inside the 320 points with the letter rows

#### Scenario: Opening a page
- **WHEN** a side is on and the person opens the emoji, settings or voice page
- **THEN** the page is full width, and closing it brings the keys back at that side

#### Scenario: Cancel and Done on the voice page
- **WHEN** a side is on and the voice page is open
- **THEN** Cancel and Done are inside the 320 points at that side, over the same keys as in full width, and the rest of the page is full width

#### Scenario: Password field
- **WHEN** a side is on and the person moves to a password field
- **THEN** the keys stay at that side and the arrow still works

### Requirement: Typing is unchanged
At either side, taps, edge taps, key previews, held-key menus, swipe typing and holding Space to move the cursor SHALL follow the shown places of the keys and otherwise work as in full width. Changing the side SHALL NOT change the text, the word being typed or the cursor.

#### Scenario: Tap, preview and swipe at a side
- **WHEN** the keys are at the right and the person taps `a`, then swipes `hello` in English
- **THEN** the key preview is above the shown `a`, `a` is typed, and the swipe writes `hello`

#### Scenario: Tap just past the keys
- **WHEN** the keys are at the left and a tap lands up to 8 points to the right of the key rows, beside `p`
- **THEN** `p` is typed

#### Scenario: Changing width during a word
- **WHEN** the person has typed `namas`, taps the arrow and types `te`
- **THEN** the word is `namaste`, with the same suggestions as in full width

#### Scenario: Changing width right after a swipe
- **WHEN** the person swipes `hello` in English, lifts the finger and taps the arrow before the word appears
- **THEN** `hello` is still written and its other choices are in the bar

#### Scenario: Moving the cursor by lines
- **WHEN** the person holds Space and moves up a line with the keys at one side
- **THEN** the cursor goes to the same place as with full-width keys

### Requirement: Arrow back to full width
While the keys are at one side, an arrow in the empty space beside them SHALL turn one-handed mode off. It SHALL point away from the keys, be at least 44 points wide and high, and be named "Full-width keyboard" for VoiceOver. The empty space around it SHALL do nothing.

#### Scenario: Tapping the arrow
- **WHEN** the person taps the arrow
- **THEN** the keys are full width, the arrow is gone and the setting shows Off

#### Scenario: Empty space
- **WHEN** the person taps the empty space away from the keys and the arrow
- **THEN** nothing is typed and the keys stay where they are

#### Scenario: A swipe is under way
- **WHEN** a second finger taps the arrow during a swipe or while Space is moving the cursor
- **THEN** the arrow does nothing

#### Scenario: A page covers the keys
- **WHEN** the emoji, voice or settings page is open
- **THEN** the arrow is not shown

### Requirement: The choice is remembered
The choice SHALL be kept on the device and apply the next time the keyboard appears, in any app. A saved value the keyboard does not know SHALL count as Off.

#### Scenario: Another app
- **WHEN** the person chooses Right in one app and opens the keyboard in another
- **THEN** the keys are at the right

#### Scenario: After the arrow
- **WHEN** the person taps the arrow and the keyboard appears again later
- **THEN** the keys are full width

### Requirement: Where it applies
One-handed mode SHALL apply only on an iPhone with an upright screen at least 375 points wide, while the keyboard does not use its wide layout. The keyboard uses the wide layout when the iPhone is on its side and when a folding iPhone is opened, however it is held. There the keys SHALL be full width and the setting SHALL be dimmed, showing the saved choice. On an iPad, and on an iPhone whose upright screen is narrower than 375 points, the keys SHALL be full width and the setting SHALL NOT be shown. A saved choice SHALL be kept in all these cases.

#### Scenario: Turning the phone
- **WHEN** a side is on and the person turns the iPhone on its side and back
- **THEN** the keys are full width without an arrow on its side, and at the chosen side again when upright

#### Scenario: Opening and closing a folding iPhone
- **WHEN** a side is on with a folding iPhone closed, upright and at least 375 points wide, and the person opens it and closes it again
- **THEN** opened, the keys are full width without an arrow and the setting is dimmed, showing the saved choice; closed, the keys are at the chosen side again

#### Scenario: Settings on its side
- **WHEN** the person opens the settings with the iPhone on its side
- **THEN** the setting is dimmed, shows the saved choice and cannot be changed

#### Scenario: iPad
- **WHEN** the keyboard is used on an iPad
- **THEN** its settings have no one-handed choice and the keys are full width

#### Scenario: Narrow iPhone screen
- **WHEN** Display Zoom makes the iPhone's screen 320 points wide
- **THEN** its settings have no one-handed choice and the keys are full width

