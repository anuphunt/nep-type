# Spec Delta

## Purpose

Defines how the Android and iPhone keyboards turn a glide over the letter keys into English text, with ranked alternatives, a visible trail and safe offline behavior.

## ADDED Requirements

### Requirement: Glide starts on a letter key in English mode
In English mode, in a field that is not literal or protected, with no active composition or selection, pressing a letter key and moving along a path past the swipe threshold SHALL start a glide instead of changing the pressed key. Shorter touches and drags that do not cross the threshold SHALL retain the existing tap and slide-to-key behavior.

#### Scenario: Swiping a word
- **WHEN** a person slides a finger from `w` through `o`, `r`, `l` and `d` in English mode and lifts
- **THEN** the keyboard treats the path as one swipe gesture rather than typing the individual keys

#### Scenario: Tapping or dragging a short distance
- **WHEN** a person taps a key, or drags a short distance to a neighbouring key without crossing the swipe threshold
- **THEN** the existing tap or slide-to-key behavior applies and no swipe is started

#### Scenario: Other fingers and keys
- **WHEN** a second finger touches the keyboard while a glide is in progress
- **THEN** the second touch does not start another swipe or change the active word, and the existing Delete, Space hold and suggestion-paging gestures are unaffected

### Requirement: Glide shows a smooth fading trail
While a glide is active, the keyboard SHALL draw a smooth curved trail over the keys from the touch path. The trail SHALL be clearly visible at the recent finger position, fade older parts based on their age, and disappear or fade out shortly after the finger lifts. It SHALL NOT appear for ordinary taps or in fields and modes where swipe is disabled.

#### Scenario: Trail during a glide
- **WHEN** a person glides over the keys
- **THEN** a smooth trail follows the path, with the newest segment more opaque than older faded segments

#### Scenario: Trail after lift
- **WHEN** the finger lifts at the end of a glide
- **THEN** the trail fades or disappears without delaying insertion of the word

#### Scenario: Trail in a literal field
- **WHEN** the person drags over keys in a password, email, URL or number field
- **THEN** no swipe trail is shown

### Requirement: Glide inserts the best English word and a space
When a glide ends, the keyboard SHALL rank English words from the existing English suggestion vocabulary for the path and active letter-key geometry and SHALL insert the best word followed by one space using a single text insertion. Repeated letters, contractions and the active Shift/auto-capitalization state SHALL be respected.

#### Scenario: Common word
- **WHEN** a person swipes a common word such as `world` or `computer` in English mode
- **THEN** the best ranked word followed by one space is inserted at the caret

#### Scenario: Doubled letter
- **WHEN** a person swipes `hello`, looping around the doubled `l` key
- **THEN** `hello` is available as the best or an early ranked candidate, not only `helo`

#### Scenario: Contraction spelling
- **WHEN** a person swipes the letter keys `d-o-n-t`
- **THEN** `don't` can be returned as a candidate using the existing English vocabulary spelling

#### Scenario: Capitalization
- **WHEN** Shift is on, or auto-capitalization is active at the start of a sentence, and a word is swiped
- **THEN** the inserted word is capitalized appropriately, including `HELLO` when Caps Lock is on

#### Scenario: Existing text stays intact
- **WHEN** a word is swiped after existing text, a number, an emoji or Devanagari text
- **THEN** only the new word and its space are inserted; the existing text is unchanged

### Requirement: Swipe alternatives replace the inserted word
After a swipe, the suggestion bar SHALL show the inserted word as the selected choice with the ranked alternative words around it. Tapping an alternative SHALL replace the swiped word and its space in the same field. Paging or showing all suggestions SHALL expose further ranked candidates. Tapping the already selected word SHALL not duplicate it.

#### Scenario: Choosing an alternative
- **WHEN** the bar offers `Works`, `World` and `Wield` after swiping `world`, and the person taps `Works`
- **THEN** the text becomes `Works ` in place of `World `

#### Scenario: Switching alternatives again
- **WHEN** the person taps another offered alternative after replacing the swiped word
- **THEN** the newest choice replaces the previous choice and the other ranked choices remain available in the bar

#### Scenario: More candidates
- **WHEN** more than two alternatives are returned
- **THEN** the person can page or open the full suggestion list and choose any offered candidate

#### Scenario: Punctuation after a swipe
- **WHEN** the person swipes `world` and immediately types `.`
- **THEN** the automatic space is replaced, producing `world.`

#### Scenario: Typing or deleting after a swipe
- **WHEN** the person types another key, presses Space or Return, or presses Delete after a swipe
- **THEN** the swipe alternatives clear and normal typing or deletion continues from the inserted text

### Requirement: Literal fields and non-English modes keep tap behavior
Swipe typing SHALL be disabled in password, email, URL, phone and number fields, in composing text or text with a selection, and in the Nepali + EN and All Nepali modes. In those places key taps, slides, Delete, Space and mode switching SHALL behave as before.

#### Scenario: Password field
- **WHEN** the person drags across letter keys in a password field
- **THEN** no swipe word is decoded or inserted and the existing literal typing behavior remains

#### Scenario: Nepali + EN mode
- **WHEN** the person slides across letter keys while Nepali + EN is active
- **THEN** the keyboard keeps its existing Roman-Nepali typing and slide-to-key behavior and does not insert an English swipe word

#### Scenario: Field changes during a glide
- **WHEN** the active field becomes a literal field or changes to another field before the swipe result is applied
- **THEN** the waiting result is dropped and no text is written to the new or protected field

### Requirement: Stale swipe results are dropped
Swipe decoding SHALL run away from the main keyboard thread and SHALL only apply its result if the same field and caret context are still active, no text or selection changed, the mode is still English, and no newer key press, swipe or field change has happened. Stale results SHALL be discarded without writing text or changing the suggestions.

#### Scenario: Typing before a result arrives
- **WHEN** a person starts typing another key after lifting from a glide but before the swipe result is ready
- **THEN** the result is discarded and the typed text is not changed

#### Scenario: Starting another swipe
- **WHEN** a second glide completes before the first result is applied
- **THEN** only the second swipe's result may be applied

#### Scenario: Another field or document takes over
- **WHEN** the host switches to another field or document while a swipe is decoding
- **THEN** the old swipe result is discarded and the other field is unchanged

### Requirement: Swipe decoding is warmed and offline
The shared Rust engine SHALL own swipe matching and ranking, using the existing English vocabulary and the active letter-key geometry with no network access, accounts, downloads or typed-text logging. The keyboard SHALL warm the swipe layout index when the letter layout appears so the first glide does not pay the full cold setup cost, and SHALL keep decoding off the main thread.

#### Scenario: Keyboard opens in English
- **WHEN** the letter keyboard layout becomes available
- **THEN** the swipe layout index is prepared in the background before the person's first glide

#### Scenario: Offline typing
- **WHEN** the device has no network connection
- **THEN** swipe typing continues to work from the local engine and vocabulary

#### Scenario: Protected input
- **WHEN** swipe is disabled for a field or mode
- **THEN** the keyboard shows no trail, calls no swipe decoding and inserts no swipe text

### Requirement: Swipe choices are accessible
Swipe candidates SHALL use the existing accessible suggestion controls, expose their selected state and candidate label, and remain selectable by accessibility actions. The visual trail SHALL not be announced as text or exposed as an interactive control.

#### Scenario: Screen reader reads a swipe result
- **WHEN** a swipe produces candidates in the suggestion bar
- **THEN** an accessibility user can identify the selected word and activate an alternative through the normal suggestion controls
