# phone-swipe-typing Specification

## Purpose
Defines how the Android and iPhone/iPad keyboards turn a glide over the letter keys into English text, with ranked alternatives, a visible trail, safe offline behavior and predictable cancellation/error handling.
## Requirements
### Requirement: Swipe typing can be turned off
Keyboard settings SHALL offer a local **Swipe typing** switch, on by default. One switch SHALL cover English, Nepali + EN and All Nepali. When it is off, these modes SHALL show no swipe trail, start no glide, call no swipe decoder and keep the existing tap and slide-to-key behavior. Changing the switch SHALL clear any active trail or pending swipe; the choice persists locally with the keyboard's other settings.

#### Scenario: Turning swipe off
- **WHEN** the person turns Swipe typing off in keyboard settings and drags over letter keys in English, Nepali + EN or All Nepali
- **THEN** no swipe trail appears, no swipe word is decoded or inserted, and existing tap/slide behavior applies

#### Scenario: Turning swipe back on
- **WHEN** the person turns Swipe typing back on
- **THEN** swipe typing works again after the keyboard is shown or the layout is warmed, without restarting the app

#### Scenario: Off switch and protected fields
- **WHEN** Swipe typing is off and the person drags in a Nepali mode or literal field
- **THEN** behavior is the same as before the swipe feature

#### Scenario: A choice made before this change
- **WHEN** the person had turned Swipe typing off before Nepali swiping was added, and updates the app
- **THEN** it stays off in all three modes, and a drag in a Nepali mode slides from key to key as before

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

### Requirement: Swipe with typed English composition
In English mode, when a glide starts while a typed English word is composing, a successful guarded swipe SHALL commit that typed word as typed plus one space (discarding pending correction and offering no restore chip), then insert the swiped word plus its space. Cancelled, empty, failed or stale swipes SHALL leave composition, pending correction and restore untouched.

#### Scenario: Swipe while a typed English word is composing
- **WHEN** in English mode Auto-correct English is on, the person has typed `teh` and not yet pressed a boundary, and then swipes `world` successfully
- **THEN** the text becomes `teh world ` (the typed word is committed as typed with one space, no correction or restore chip), and the bar shows the swiped word and its alternatives

#### Scenario: Standalone `i` is committed as typed before a swipe
- **WHEN** in English mode Auto-correct English is on, the person taps `i` (which Space would write as `I`) and then swipes `am` successfully
- **THEN** the text becomes `i am `; the typed `i` is deliberately committed as typed with its pending correction discarded, while pressing Space after a standalone `i` still writes `I`

#### Scenario: Cancelled or empty swipe leaves composition alone
- **WHEN** in English mode a glide starts while a typed English word is composing or a restore chip is active, and the glide is cancelled or produces no candidates
- **THEN** the typed composition, pending correction and restore chip remain as they were and no swipe text is inserted

### Requirement: Swiped words are not autocorrected
A swiped word and its tapped alternatives SHALL NOT be passed through English automatic correction and SHALL NOT get the restore chip; swipe alternatives are the correction UI. A successful swipe SHALL dismiss any previous restore offer while keeping the corrected word and SHALL own the suggestion bar while active.

#### Scenario: Swiped word is not autocorrected
- **WHEN** a swipe returns a candidate that the typed-word autocorrect rules would otherwise change
- **THEN** the swiped word is inserted as returned by the swipe ranking, with no restore chip

#### Scenario: Restore chip before a swipe
- **WHEN** an autocorrect restore chip is offered after a previous typed correction and the person swipes the next word successfully
- **THEN** the restore offer is dismissed, the corrected previous word stays, and the bar shows the swiped word and its alternatives

#### Scenario: Nepali + EN swipe is not autocorrected
- **WHEN** Auto-correct English is on and a swipe in Nepali + EN writes an English word
- **THEN** the word is inserted as the swipe ranking returned it, with no correction and no restore chip

### Requirement: Empty or failed decoding changes nothing
If the swipe path produces no candidates, or the swipe engine, adapter or FFI call fails on the background thread, the keyboard SHALL insert nothing, change no existing suggestions, leave the caret and existing text unchanged, and leave any typed composition/restore state, sentence context and learned words untouched. In Nepali + EN and All Nepali, a swipe inside inline code, where typed letters stay as typed, SHALL produce no candidates. The trail and any pending swipe state SHALL be cleared.

#### Scenario: Invalid or too-short path
- **WHEN** the decoder receives a path or geometry that produces an empty candidate list
- **THEN** no text is inserted and existing text, suggestions, composition and restore state are unchanged

#### Scenario: Decoder failure
- **WHEN** the engine or adapter throws or cannot parse the swipe request
- **THEN** the failure is caught off the main thread and the keyboard continues normally with no inserted text or crash

#### Scenario: Failure while a Nepali word is being typed
- **WHEN** the person has typed `mero` in a Nepali mode without a space and a swipe returns no candidates
- **THEN** `mero` is still the word being typed, with its suggestions as before

#### Scenario: Inside inline code
- **WHEN** an opening backtick has been typed in Nepali + EN or All Nepali, with or without letters after it, and the person swipes `ghar` before the closing backtick
- **THEN** nothing is inserted, and letters tapped next still stay as typed

### Requirement: Swipe alternatives replace the inserted word
After a swipe, the suggestion bar SHALL show the inserted word as the selected choice with the ranked alternative words around it. Tapping an alternative SHALL replace the swiped word and its space in the same field using the host's safe replacement path. Paging or showing all suggestions SHALL expose further ranked candidates. Tapping the already selected word SHALL not duplicate it. At most ten words SHALL be offered, each once. After a replacement the next word SHALL be ranked and converted as if the chosen word had been swiped first.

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

#### Scenario: Other reading of the same letters
- **WHEN** `pani` is swiped in All Nepali, पनि is written, and the person taps पानी
- **THEN** the text holds `पानी ` in place of `पनि `

#### Scenario: Other language
- **WHEN** a swipe in Nepali + EN wrote an English word and the person taps the Nepali word offered beside it
- **THEN** the Nepali word and a space replace the English word and its space, and the text before them is unchanged

#### Scenario: Back to the Roman spelling
- **WHEN** a swipe wrote जान्छु and the person opens all suggestions and taps `janchu`
- **THEN** `janchu ` replaces `जान्छु `

#### Scenario: Purnabiram after a Nepali swipe
- **WHEN** the person swipes `janchu` in All Nepali and types the full stop key
- **THEN** the text is the same as after tapping जान्छु in the bar and typing that key

### Requirement: Glide cancellation discards the swipe
An active glide SHALL be discarded without decoding or inserting text when the touch is cancelled, the input view finishes or hides, another field takes focus, or a panel/emoji/settings view opens. Its trail and swipe state SHALL be cleared, and any typed composition, in English or Nepali, or restore chip SHALL be left as it was.

#### Scenario: Touch cancelled
- **WHEN** the active touch receives a cancel event while gliding
- **THEN** no word is decoded or inserted and the trail clears

#### Scenario: Keyboard hides or panel opens
- **WHEN** the keyboard disappears or the emoji/settings/candidate panel opens while a glide is in progress
- **THEN** the glide is discarded without inserting text into the host and typed composition is untouched

### Requirement: Stale swipe results are dropped
Swipe decoding SHALL run away from the main keyboard thread and SHALL only apply its result if the same field and caret context are still active, no text or selection changed, the typing mode is still the one the glide was made in, Swipe typing is still on, and no newer key press, swipe or field change has happened. Stale results SHALL be discarded without writing text or changing the suggestions or composition.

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

#### Scenario: Mode changes while decoding
- **WHEN** a glide is made in Nepali + EN and the mode changes to All Nepali before the result arrives
- **THEN** the result is discarded

#### Scenario: The typed Nepali word changes
- **WHEN** a glide starts while `mero` is being typed and that word changes before the result arrives
- **THEN** the result is discarded and the typed word is unchanged

### Requirement: Swipe decoding is warmed and offline
The shared Rust engine SHALL own swipe matching and ranking using word lists that ship with the app and active key geometry, offline with no typed-text logging. In English, Nepali + EN and All Nepali, the keyboard SHALL pre-warm the word lists that mode needs, and only with Swipe typing on, suggestions allowed and the Roman letter layout available. English mode SHALL NOT load the Nepali list, and All Nepali SHALL NOT load the English list. Nothing SHALL be pre-warmed in Traditional or where swiping is not available. Decoding and conversion of a swipe SHALL stay off the main thread.

#### Scenario: Keyboard opens in English
- **WHEN** the English letter keyboard layout becomes available with Swipe typing on and suggestions allowed
- **THEN** the shared swipe index is prepared in the background before the person's first glide

#### Scenario: Keyboard opens in a Nepali mode
- **WHEN** the letter layout becomes available in Nepali + EN or All Nepali with Swipe typing on and suggestions allowed
- **THEN** the lists for that mode are prepared in the background before the person's first glide

#### Scenario: Traditional and disabled settings do not pre-warm
- **WHEN** the keyboard opens in Traditional, in a literal/protected field, in a field with suggestions off, or with Swipe typing off
- **THEN** no swipe pre-warm or decoder call is made; switching to an eligible mode with Swipe typing on warms its lists without restarting

#### Scenario: Changing the mode
- **WHEN** the keyboard was warmed in English and the person changes to Nepali + EN
- **THEN** the Nepali list is prepared in the background and the English list is not built again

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

#### Scenario: Screen reader with two languages
- **WHEN** a swipe in Nepali + EN offers Nepali and English words
- **THEN** each is read by its own text and can be activated, as typed suggestions are

### Requirement: Glide starts on a letter key
In English, Nepali + EN and All Nepali with Swipe typing on, in a non-literal field where the host has not disabled suggestions, with no selection and no open held-key menu, pressing a letter key and moving past the swipe threshold SHALL start a glide instead of typing the key. A word being typed SHALL NOT prevent a glide, except a word whose caret is inside it. Drags below the threshold SHALL type the originally pressed key on release. Traditional, literal fields and every other place where swiping is not available SHALL keep slide-to-key.

#### Scenario: Swiping a word
- **WHEN** a person slides a finger from `w` through `o`, `r`, `l` and `d` in English, Nepali + EN or All Nepali and lifts
- **THEN** the keyboard treats the path as one swipe gesture rather than typing the individual keys

#### Scenario: Short tap or drag below the glide threshold
- **WHEN** a person taps a key, or drags from `w` toward adjacent `e` without crossing the glide threshold, in a mode with swipe typing
- **THEN** the originally pressed key `w` is typed on release and no swipe is started

#### Scenario: Adjacent same-row two-letter words
- **WHEN** a person drags straight from a letter key to its immediately adjacent same-row key and lifts, such as `w` to `e` or `a` to `s`, in a mode with swipe typing
- **THEN** the originally pressed key is typed; same-row adjacent two-letter words are typed by tapping rather than swiped or slide-corrected

#### Scenario: Slide-to-key where swiping is not available
- **WHEN** a person drags far enough to cross the existing 64 dp/pt slide threshold in Traditional or a literal field
- **THEN** the existing slide-to-key behavior continues to change to the destination key

#### Scenario: Open held-key menu
- **WHEN** a held-key menu is open and the finger moves to choose a menu item
- **THEN** the menu selection continues and no glide starts

#### Scenario: Tablet or iPad layout
- **WHEN** the full-letter Roman keyboard is shown on an Android tablet or iPad layout supported by the existing keyboard view
- **THEN** the same glide behavior applies using that layout's actual letter-key frames

#### Scenario: Active glide is not preempted
- **WHEN** a second finger touches the key grid while a glide is in progress
- **THEN** the existing fast-typing preemption does not finish or cancel the glide, the second touch does not start another swipe or type a key, and Delete, Space hold and suggestion paging keep their existing behavior when no glide is active

#### Scenario: Swiping in a Nepali mode
- **WHEN** Nepali + EN or All Nepali is active and the person drags from `g` through `h` and `a` to `r`
- **THEN** one glide is recognized and no letter is typed or slid to

#### Scenario: Short Nepali words
- **WHEN** the person swipes `ma`, `ho`, `cha`, `le` or `ra` from key centre to key centre on a standard phone layout
- **THEN** the drag passes the threshold and starts a glide

#### Scenario: Caret inside a word
- **WHEN** a finished word was taken up again with the caret inside it, and the person drags over letter keys in Nepali + EN or All Nepali
- **THEN** no glide starts and slide-to-key works as before

### Requirement: Glide inserts the best word and a space
On lift, the keyboard SHALL insert the best ranked word for the mode and active key geometry plus one trailing space in one edit, prepending one leading space only when text before the caret ends in non-whitespace that is not an opening bracket or quote. The pressed key and held-key menu SHALL cancel at threshold so lifting never types a leading key. Repeated letters, contractions, shared-key spellings, proper names and Shift/auto-capitalization SHALL be respected. Shift and auto-capitalization SHALL change Roman results only: a Nepali word SHALL be the same with Shift on or off.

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
- **WHEN** Shift is on, or auto-capitalization is active at the start of a sentence, and an English word is swiped
- **THEN** the inserted word is capitalized appropriately, including `HELLO` when Caps Lock is on

#### Scenario: Proper names
- **WHEN** a person swipes `iphone` or `nepal` in English mode with neither Shift nor auto-capitalization active
- **THEN** the existing proper-name spelling `iPhone` or `Nepal` is preserved where that form is the selected candidate

#### Scenario: One-shot Shift
- **WHEN** one-shot Shift is on for a swiped word and then the person swipes again or replaces an alternative
- **THEN** Shift resets for the next word while Caps Lock remains active

#### Scenario: Existing text stays intact
- **WHEN** a word is swiped after existing text, a number, an emoji or Devanagari text (with or without trailing whitespace)
- **THEN** only the optional leading separator, the new word and its trailing space are inserted; the existing text is unchanged

#### Scenario: Nepali word
- **WHEN** a person swipes `ghar` in All Nepali in an empty field
- **THEN** `घर ` is inserted

#### Scenario: Shift with a Nepali word
- **WHEN** auto-capitalization is active at the start of a sentence in Nepali + EN and the person swipes `mero`
- **THEN** `मेरो ` is inserted, and the automatic capital resets as it does after an English swipe

#### Scenario: Nepali word after a purnabiram
- **WHEN** the text before the caret ends in `।` and a word is swiped
- **THEN** one leading space is inserted before the word

### Requirement: Fields and modes without swipe typing keep tap behavior
Swipe typing SHALL be disabled in password, email, URL, phone and number fields; in fields where the host disables suggestions (Android no-suggestions input flag or iOS autocorrection off); in text with a selection; while a Nepali word is taken up again with the caret inside it; when a held-key menu is open; when Swipe typing is off; and in Traditional. In those places key taps, slides, Delete, Space and mode switching SHALL behave as before.

#### Scenario: Password field
- **WHEN** the person drags across letter keys in a password field
- **THEN** no swipe word is decoded or inserted and the existing literal typing behavior remains

#### Scenario: Suggestions disabled by the host
- **WHEN** the focused field disables suggestions/correction, in any mode
- **THEN** no swipe trail appears, no glide starts and no swipe word is decoded or inserted; existing tap and slide-to-key behavior remains

#### Scenario: Traditional mode
- **WHEN** the person slides across letter keys while Traditional is active
- **THEN** no trail appears, no swipe word is decoded or inserted, and slide-to-key works as before

#### Scenario: Field changes during a glide
- **WHEN** the active field becomes a literal field or changes to another field before the swipe result is applied
- **THEN** the waiting result is dropped and no text is written to the new or protected field

### Requirement: A swiped Nepali word is what typing its letters would write
In Nepali + EN and All Nepali, the engine SHALL match the glide to Roman spellings and convert the winning spelling with the same mode, words before it, My words and learned words as typed letters. The word written SHALL be the one that typing those letters and pressing Space would write there, with Auto-correct English left out and Roman results in All Nepali replaced as the next requirement says. Different spellings of one word SHALL support that word together and SHALL offer it once. A swipe SHALL be one word: an ending swiped with its word belongs to it, and a swipe SHALL NOT be joined to the word before it.

#### Scenario: Word with an ending
- **WHEN** a person swipes `nepalko` in All Nepali
- **THEN** `नेपालको ` is inserted

#### Scenario: Several spellings
- **WHEN** a person swipes `janchu`, `janchhu` or `jaanchu` in All Nepali
- **THEN** `जान्छु ` is inserted each time and जान्छु is offered once

#### Scenario: Context decides the reading
- **WHEN** a person swipes `pani` in All Nepali with nothing before it, and swipes `pani` after `tato`
- **THEN** the first gives पनि with पानी beside it, and the second gives पानी with पनि beside it

#### Scenario: Learned word
- **WHEN** पानी is learned for `pani` and the person swipes `pani` with nothing before it
- **THEN** पानी is written

#### Scenario: Word from My words
- **WHEN** My words has पानि for `pani`, पानी is learned for `pani`, and the person swipes `pani`
- **THEN** पानि is written

#### Scenario: Word learned under another spelling
- **WHEN** a word is learned for `paani` only, and the person draws the path that `pani` and `paani` share
- **THEN** the learned word is written

#### Scenario: Separate ending
- **WHEN** a person swipes `ram` and then `ko` in All Nepali
- **THEN** the text holds two words with a space between them

### Requirement: All Nepali swipes write Devanagari
In All Nepali every inserted swipe word SHALL be in Devanagari. Where typing the same letters would write Roman, such as a Roman word the person has taught NepType, the swipe SHALL write the first Devanagari choice for those letters. A swiped English word that Nepali text uses SHALL be written in its Nepali spelling, and the Roman spelling SHALL be among the choices.

#### Scenario: English word
- **WHEN** a person swipes `office` in All Nepali
- **THEN** `अफिस ` is inserted and `office` is among the choices

#### Scenario: Learned Roman word
- **WHEN** the Roman word `office` is learned for `office` and the person swipes `office` in All Nepali
- **THEN** `अफिस ` is inserted and `office` is among the choices

#### Scenario: No Roman result
- **WHEN** a swipe in All Nepali inserts a word
- **THEN** the inserted word has no Roman letters, and the only Roman choice is the spelling of the inserted word

### Requirement: Nepali and English compete in Nepali + EN
In Nepali + EN, Nepali and English words SHALL be ranked together for each swipe by path match, word frequency on one common scale and the words before. The words before SHALL only settle close results: they SHALL NOT put a clearly worse path first. Where one spelling is a word in both languages, the existing conversion rules SHALL decide between them. No mode switch or setting SHALL be needed.

#### Scenario: Mixed sentence
- **WHEN** a person swipes `ma`, `office` and `janchu` one after the other in Nepali + EN
- **THEN** the text holds `म office जान्छु `

#### Scenario: Same letters in both languages
- **WHEN** a person swipes `man` in Nepali + EN with nothing before it, and swipes `man` after `the`
- **THEN** the first gives मन and the second gives `man`

#### Scenario: Clear English word in a Nepali sentence
- **WHEN** the words before are Nepali and the person draws a clean path for `computer`
- **THEN** `computer` is written

### Requirement: Swipe choices are ordered for the first page
In Nepali + EN and All Nepali the engine SHALL return the choices in the order the bar shows them, and the first page SHALL show the inserted word and the next two. Those two SHALL be, first, the best word of the other language when it is close (Nepali + EN only) and, next, another common reading of the same letters, with the remaining places filled by the next best words. "Close" SHALL be one fixed margin in the engine, covered by tests on both sides of it. For a Nepali word, the Roman spelling SHALL always be offered. It SHALL come last, unless it is already offered as an English word: then it SHALL keep that earlier place and SHALL NOT be repeated. The same letters with other capitals are not another choice: when `London` is offered, `london` is not.

#### Scenario: Close languages
- **WHEN** a swipe in Nepali + EN has a best Nepali and a best English word within the margin
- **THEN** one is written and the other is on the first page without paging

#### Scenario: Languages not close
- **WHEN** the best word of the other language is outside the margin
- **THEN** it takes no reserved place, and it is offered only where its rank puts it

#### Scenario: Roman spelling when the list is full
- **WHEN** more than ten choices exist for a swipe that writes a Nepali word, and its Roman spelling is not among the English words offered
- **THEN** ten are offered and the last one is the Roman spelling

#### Scenario: Roman spelling that is also an English word
- **WHEN** a swipe of `man` in Nepali + EN writes मन, and the English word `man` is within the margin
- **THEN** `man` is on the first page and is offered once

### Requirement: Swipe while a Nepali word is being typed
When a swipe succeeds while a Nepali or English word is being typed in Nepali + EN or All Nepali, the keyboard SHALL first write that word with the choice Space would write. While an English correction is pending, it SHALL instead write the word in Roman letters as typed, with no correction and no restore chip. It SHALL then add one space, but none where the written text ends in an opening bracket or opening quote, as for any other swipe, and insert the swiped word and its space. The swipe SHALL be ranked and converted with that word as the word before it. A cancelled, empty, failed or stale swipe SHALL leave the typed word, its suggestions and its pending correction as they were.

#### Scenario: Typed word, then a swipe
- **WHEN** the person types `mero` in All Nepali and, without Space, swipes `ghar`
- **THEN** the text holds `मेरो घर `

#### Scenario: Typed opening bracket or quote, then a swipe
- **WHEN** the person types `(` or `"` in an empty field in Nepali + EN or All Nepali and, without Space, swipes `ghar`
- **THEN** the text holds `(घर ` or `"घर `, with no space after the opening character

#### Scenario: Paged choice
- **WHEN** the person has paged to another choice for the typed word and then swipes the next word
- **THEN** the choice shown as selected is the one written

#### Scenario: Letters still being converted
- **WHEN** the person types quickly and swipes before the last letters are converted
- **THEN** the typed word is written with all its letters

#### Scenario: Pending English correction
- **WHEN** Auto-correct English is on, `teh` is being typed in Nepali + EN with a correction pending, and the person swipes `world`
- **THEN** the text holds `teh world `, and no restore chip is shown

#### Scenario: Cancelled swipe
- **WHEN** a glide that started while `mero` was being typed is cancelled
- **THEN** `mero` is still being typed

### Requirement: A swiped word is part of the sentence
In Nepali + EN and All Nepali a written swipe SHALL give the next typed or swiped word the same context as a word typed and accepted with Space. The keyboard SHALL remember the Roman spelling of a swiped Nepali word while it stays open, as it does for typed words, so going back into the word finds its letters. Text the person wrote before SHALL never change because of a swipe, except the word being typed and a swiped word replaced by a tapped choice.

#### Scenario: Swipe, then type
- **WHEN** a person swipes `tato` in All Nepali and then types `pani`
- **THEN** the first suggestion is पानी, as after typing `tato`

#### Scenario: Replacing changes the context
- **WHEN** a swiped word is replaced by a choice with a different Roman spelling and the next word is typed
- **THEN** the next word's suggestions are the same as after typing that choice's Roman spelling and picking that choice, and the replaced word plays no part

#### Scenario: Deleting after a swipe
- **WHEN** the person swipes a Nepali word and presses Delete
- **THEN** only the space after the word is removed and the word stays

### Requirement: Nepali swipe accuracy is measured
The repository SHALL have a repeatable accuracy check for swiping in All Nepali and in Nepali + EN, run in CI with the other engine checks. It SHALL use realistic finger-like paths, words of both languages, whole sentences and fixed examples, and SHALL fail when a result falls below a committed floor. Floors SHALL be set 1 to 2 percentage points below the measured result. The English mode swipe check, its floors and the typing accuracy baseline SHALL NOT be lowered. Test sentences SHALL NOT be used to tune the engine or be added to its data.

#### Scenario: A change makes Nepali swiping worse
- **WHEN** an engine change takes either mode below its floor
- **THEN** the check fails and names the mode, the set and the measured value

#### Scenario: English mode is unchanged
- **WHEN** the same path is decoded in English mode before and after this change
- **THEN** the candidates and their order are identical

#### Scenario: Word missing from the list
- **WHEN** a test sentence has a word the swipe list lacks
- **THEN** it counts as a miss, and the share of missing words is reported

