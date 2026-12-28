# phone-swipe-typing Specification

## Purpose
Defines how the Android and iPhone/iPad keyboards turn a glide over the letter keys into English text, with ranked alternatives, a visible trail, safe offline behavior and predictable cancellation/error handling.

## Requirements

### Requirement: Glide starts on a letter key in English mode
In English mode with Swipe typing on, in a non-literal field where the host has not disabled suggestions, with no selection, no open held-key menu and no active composition other than a typed English word awaiting autocorrect, pressing a letter key and moving past the swipe threshold SHALL start a glide instead of typing the key. Drags below the threshold SHALL type the originally pressed key on release; non-English and literal fields keep slide-to-key.

#### Scenario: Swiping a word
- **WHEN** a person slides a finger from `w` through `o`, `r`, `l` and `d` in English mode and lifts
- **THEN** the keyboard treats the path as one swipe gesture rather than typing the individual keys

#### Scenario: Short tap or drag below the glide threshold
- **WHEN** a person taps a key, or drags from `w` toward adjacent `e` without crossing the glide threshold, in English mode
- **THEN** the originally pressed key `w` is typed on release and no swipe is started

#### Scenario: Adjacent same-row two-letter words
- **WHEN** a person drags straight from a letter key to its immediately adjacent same-row key and lifts, such as `w` to `e` or `a` to `s`, in English mode
- **THEN** the originally pressed key is typed; same-row adjacent two-letter words are typed by tapping rather than swiped or slide-corrected

#### Scenario: Slide-to-key in non-English or literal fields
- **WHEN** a person drags far enough to cross the existing 64 dp/pt slide threshold in a Nepali mode or literal field
- **THEN** the existing slide-to-key behavior continues to change to the destination key

#### Scenario: Open held-key menu
- **WHEN** a held-key menu is open and the finger moves to choose a menu item
- **THEN** the menu selection continues and no glide starts

#### Scenario: Tablet or iPad layout
- **WHEN** the full-letter English keyboard is shown on an Android tablet or iPad layout supported by the existing keyboard view
- **THEN** the same glide behavior applies using that layout's actual letter-key frames

#### Scenario: Active glide is not preempted
- **WHEN** a second finger touches the key grid while a glide is in progress
- **THEN** the existing fast-typing preemption does not finish or cancel the glide, the second touch does not start another swipe or type a key, and Delete, Space hold and suggestion paging keep their existing behavior when no glide is active

### Requirement: Swipe typing can be turned off
Keyboard settings SHALL offer a local **Swipe typing** switch, on by default. When it is off, English mode SHALL show no swipe trail, start no glide, call no swipe decoder and keep the existing tap and slide-to-key behavior. Changing the switch SHALL clear any active trail or pending swipe; the choice persists locally with the keyboard's other settings.

#### Scenario: Turning swipe off
- **WHEN** the person turns Swipe typing off in keyboard settings and drags over letter keys in English mode
- **THEN** no swipe trail appears, no swipe word is decoded or inserted, and existing tap/slide behavior applies

#### Scenario: Turning swipe back on
- **WHEN** the person turns Swipe typing back on
- **THEN** swipe typing works again after the keyboard is shown or the layout is warmed, without restarting the app

#### Scenario: Off switch and protected fields
- **WHEN** Swipe typing is off and the person drags in a Nepali mode or literal field
- **THEN** behavior is the same as before the swipe feature

### Requirement: Glide shows a smooth fading trail
While a glide is active, the keyboard SHALL draw a smooth curved trail over the keys from the touch path. The trail SHALL be clearly visible at the recent finger position, fade older parts based on their age, and disappear or fade out shortly after the finger lifts. It SHALL NOT appear for ordinary taps, while a held-key menu is open, when Swipe typing is off, or in fields and modes where swipe is disabled.

#### Scenario: Trail during a glide
- **WHEN** a person glides over the keys
- **THEN** a smooth trail follows the path, with the newest segment more opaque than older faded segments

#### Scenario: Trail after lift
- **WHEN** the finger lifts at the end of a glide
- **THEN** the trail fades or disappears without delaying insertion of the word

#### Scenario: Trail in a literal field
- **WHEN** the person drags over keys in a password, email, URL or number field
- **THEN** no swipe trail is shown

#### Scenario: Trail is cleared on cancellation
- **WHEN** the active touch is cancelled, the keyboard hides, or a panel opens while a trail is visible
- **THEN** the trail and pending swipe are cleared without decoding or inserting text

### Requirement: Glide inserts the best English word and a space
On lift, the keyboard SHALL insert the best ranked word from the existing English vocabulary and active key geometry plus one trailing space in one edit, prepending one leading space only when text before the caret ends in non-whitespace that is not an opening bracket or quote. The pressed key and held-key menu SHALL cancel at threshold so lifting never types a leading key. Repeated letters, contractions, shared-key spellings, proper names and Shift/auto-capitalization SHALL be respected.

#### Scenario: Common word
- **WHEN** a person swipes a common word such as `world` or `computer` in English mode
- **THEN** the best ranked word followed by one space is inserted at the caret, with no extra leading letter

#### Scenario: Leading space after existing text or punctuation
- **WHEN** the text before the caret is non-empty and ends in a non-whitespace character, such as after swiping `hello` and typing `,` (text `hello,`) and then swiping `world`, or with Auto-correct English off after typing `I` and immediately swiping `am`
- **THEN** one leading space is inserted as part of the swipe edit, producing `hello, world ` and `I am ` while the existing text stays unchanged

#### Scenario: No leading space at start or after whitespace
- **WHEN** a word is swiped in an empty field, after a space or newline, or after another swipe result's trailing space
- **THEN** the insertion is `best + " "` with no extra leading space

#### Scenario: No leading space after an opening bracket or opening quote
- **WHEN** the text before the caret ends in an opening bracket or curly opening quote, or a straight `"`/`'` that starts the text or follows whitespace or an opening bracket (such as `(`, `[`, `{`, `("`, `say "` or a leading `'`), and the person swipes `world`
- **THEN** the insertion is `world ` with no leading space, producing `(world ` or `"world ` while the opening character stays unchanged

#### Scenario: Leading space after a closing quote or apostrophe
- **WHEN** the text before the caret ends in a straight quote or apostrophe closing a word, such as `"hello"` or `dogs'`, and the person swipes `world`
- **THEN** one leading space is inserted, producing `"hello" world ` or `dogs' world `

#### Scenario: Doubled letter
- **WHEN** a person swipes `hello`, looping around the doubled `l` key
- **THEN** `hello` is available as the best or an early ranked candidate, not only `helo`

#### Scenario: Contraction spelling
- **WHEN** a person swipes the letter keys `d-o-n-t`
- **THEN** `don't` can be returned as a candidate using the existing English vocabulary spelling

#### Scenario: Shared-key contraction forms remain candidates
- **WHEN** a person swipes the letter keys `i-t-s`, `w-e-l-l`, `w-e-r-e`, `h-e-l-l` or `s-h-e-l-l`
- **THEN** the apostrophe spelling (`it's`, `we'll`, `we're`, `he'll`, `she'll`) is available as a ranked candidate alongside the plain spelling rather than being dropped by key normalization

#### Scenario: Capitalization
- **WHEN** Shift is on, or auto-capitalization is active at the start of a sentence, and a word is swiped
- **THEN** the inserted word is capitalized appropriately, including `HELLO` when Caps Lock is on

#### Scenario: Proper names
- **WHEN** a person swipes `iphone` or `nepal` with neither Shift nor auto-capitalization active
- **THEN** the existing proper-name spelling `iPhone` or `Nepal` is preserved where that form is the selected candidate

#### Scenario: One-shot Shift
- **WHEN** one-shot Shift is on for a swiped word and then the person swipes again or replaces an alternative
- **THEN** Shift resets for the next word while Caps Lock remains active

#### Scenario: Existing text stays intact
- **WHEN** a word is swiped after existing text, a number, an emoji or Devanagari text (with or without trailing whitespace)
- **THEN** only the optional leading separator, the new word and its trailing space are inserted; the existing text is unchanged

### Requirement: Swipe with typed English composition
When a glide starts while a typed English word is composing, a successful guarded swipe SHALL commit that typed word as typed plus one space (discarding pending correction and offering no restore chip), then insert the swiped word plus its space. Cancelled, empty, failed or stale swipes SHALL leave composition, pending correction and restore untouched.

#### Scenario: Swipe while a typed English word is composing
- **WHEN** Auto-correct English is on, the person has typed `teh` and not yet pressed a boundary, and then swipes `world` successfully
- **THEN** the text becomes `teh world ` (the typed word is committed as typed with one space, no correction or restore chip), and the bar shows the swiped word and its alternatives

#### Scenario: Standalone `i` is committed as typed before a swipe
- **WHEN** Auto-correct English is on, the person taps `i` (which Space would write as `I`) and then swipes `am` successfully
- **THEN** the text becomes `i am `; the typed `i` is deliberately committed as typed with its pending correction discarded, while pressing Space after a standalone `i` still writes `I`

#### Scenario: Cancelled or empty swipe leaves composition alone
- **WHEN** a glide starts while a typed English word is composing or a restore chip is active, and the glide is cancelled or produces no candidates
- **THEN** the typed composition, pending correction and restore chip remain as they were and no swipe text is inserted

### Requirement: Swiped words are not autocorrected
A swiped word and its tapped alternatives SHALL NOT be passed through English automatic correction and SHALL NOT get the restore chip; swipe alternatives are the correction UI. A successful swipe SHALL dismiss any previous restore offer while keeping the corrected word and SHALL own the suggestion bar while active.

#### Scenario: Swiped word is not autocorrected
- **WHEN** a swipe returns a candidate that the typed-word autocorrect rules would otherwise change
- **THEN** the swiped word is inserted as returned by the swipe ranking, with no restore chip

#### Scenario: Restore chip before a swipe
- **WHEN** an autocorrect restore chip is offered after a previous typed correction and the person swipes the next word successfully
- **THEN** the restore offer is dismissed, the corrected previous word stays, and the bar shows the swiped word and its alternatives

### Requirement: Empty or failed decoding changes nothing
If the swipe path produces no candidates, or the swipe engine, adapter or FFI call fails on the background thread, the keyboard SHALL insert nothing, change no existing suggestions, leave the caret and existing text unchanged, and leave any typed composition/restore state untouched. The trail and any pending swipe state SHALL be cleared.

#### Scenario: Invalid or too-short path
- **WHEN** the decoder receives a path or geometry that produces an empty candidate list
- **THEN** no text is inserted and existing text, suggestions, composition and restore state are unchanged

#### Scenario: Decoder failure
- **WHEN** the engine or adapter throws or cannot parse the swipe request
- **THEN** the failure is caught off the main thread and the keyboard continues normally with no inserted text or crash

### Requirement: Swipe alternatives replace the inserted word
After a swipe, the suggestion bar SHALL show the inserted word as the selected choice with the ranked alternative words around it. Tapping an alternative SHALL replace the swiped word and its space in the same field using the host's safe replacement path. Paging or showing all suggestions SHALL expose further ranked candidates. Tapping the already selected word SHALL not duplicate it.

#### Scenario: Choosing an alternative at sentence start
- **WHEN** auto-capitalization is active at the start of a sentence, swiping `world` offers `Works`, `World` and `Wield`, and the person taps `Works`
- **THEN** the text becomes `Works ` in place of `World `

#### Scenario: Lowercase alternatives
- **WHEN** neither Shift nor auto-capitalization is active and the person swipes `world`
- **THEN** lowercase `world` and lowercase alternatives are offered

#### Scenario: Switching alternatives again
- **WHEN** the person taps another offered alternative after replacing the swiped word
- **THEN** the newest choice replaces the previous choice and the previous word and other ranked choices remain available in the bar

#### Scenario: More candidates
- **WHEN** more than two alternatives are returned
- **THEN** the person can page or open the full suggestion list and choose any offered candidate

#### Scenario: Punctuation after a swipe
- **WHEN** the person swipes `world` and immediately types `.`
- **THEN** the automatic space is replaced, producing `world.`

#### Scenario: Punctuation after choosing an alternative
- **WHEN** the person swipes `world`, taps an alternative, and immediately types `.`
- **THEN** the automatic space is replaced, producing the chosen word followed by `.` with no space

#### Scenario: Field or caret changes during replacement
- **WHEN** the field, document, caret or selection changes while an alternative is being applied
- **THEN** the replacement is abandoned without changing unrelated text

#### Scenario: Typing or deleting after a swipe
- **WHEN** the person types another key, presses Space or Return, or presses Delete after a swipe
- **THEN** the swipe alternatives clear and normal typing or deletion continues from the inserted text

### Requirement: Glide cancellation discards the swipe
An active glide SHALL be discarded without decoding or inserting text when the touch is cancelled, the input view finishes or hides, another field takes focus, or a panel/emoji/settings view opens. Its trail and swipe state SHALL be cleared, and any typed composition or restore chip SHALL be left as it was.

#### Scenario: Touch cancelled
- **WHEN** the active touch receives a cancel event while gliding
- **THEN** no word is decoded or inserted and the trail clears

#### Scenario: Keyboard hides or panel opens
- **WHEN** the keyboard disappears or the emoji/settings/candidate panel opens while a glide is in progress
- **THEN** the glide is discarded without inserting text into the host and typed composition is untouched

### Requirement: Literal fields and non-English modes keep tap behavior
Swipe typing SHALL be disabled in password, email, URL, phone and number fields; in fields where the host disables suggestions (Android no-suggestions input flag or iOS autocorrection off); in active Nepali composition or text with a selection; when a held-key menu is open; when Swipe typing is off; and in the Nepali + EN and All Nepali modes. In those places key taps, slides, Delete, Space and mode switching SHALL behave as before.

#### Scenario: Password field
- **WHEN** the person drags across letter keys in a password field
- **THEN** no swipe word is decoded or inserted and the existing literal typing behavior remains

#### Scenario: Suggestions disabled by the host
- **WHEN** the focused field disables suggestions/correction even in English mode
- **THEN** no swipe trail appears, no glide starts and no swipe word is decoded or inserted; existing tap and slide-to-key behavior remains

#### Scenario: Nepali + EN mode
- **WHEN** the person slides across letter keys while Nepali + EN is active
- **THEN** the keyboard keeps its existing Roman-Nepali typing and slide-to-key behavior and does not insert an English swipe word

#### Scenario: Field changes during a glide
- **WHEN** the active field becomes a literal field or changes to another field before the swipe result is applied
- **THEN** the waiting result is dropped and no text is written to the new or protected field

### Requirement: Stale swipe results are dropped
Swipe decoding SHALL run away from the main keyboard thread and SHALL only apply its result if the same field and caret context are still active, no text or selection changed, the mode is still English, Swipe typing is still on, and no newer key press, swipe or field change has happened. Stale results SHALL be discarded without writing text or changing the suggestions or composition.

#### Scenario: Typing before a result arrives
- **WHEN** a person starts typing another key after lifting from a glide but before the swipe result is ready
- **THEN** the result is discarded and the typed text is not changed

#### Scenario: Starting another swipe
- **WHEN** a second glide completes before the first result is applied
- **THEN** only the second swipe's result may be applied

#### Scenario: Caret moves away and back
- **WHEN** the caret or selection changes after a glide and returns to the same context before the result arrives
- **THEN** the earlier result is still discarded

#### Scenario: Another field or document takes over
- **WHEN** the host switches to another field or document while a swipe is decoding
- **THEN** the old swipe result is discarded and the other field is unchanged

### Requirement: Swipe decoding is warmed and offline
The shared Rust engine SHALL own swipe matching and ranking using the existing English vocabulary and active key geometry, offline with no typed-text logging. The keyboard SHALL pre-warm the shared swipe index only in English mode with Swipe typing on, suggestions allowed and the English letter layout available, never in other modes or disabled settings, and keep decoding off the main thread.

#### Scenario: Keyboard opens in English
- **WHEN** the English letter keyboard layout becomes available with Swipe typing on and suggestions allowed
- **THEN** the shared swipe index is prepared in the background before the person's first glide

#### Scenario: Non-English modes and disabled settings do not pre-warm
- **WHEN** the keyboard opens in Nepali + EN or All Nepali, in a literal/protected field, in a field with suggestions off, or with Swipe typing off
- **THEN** no swipe pre-warm or decoder call is made; switching to eligible English with Swipe typing on warms the shared index without restarting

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
