# android-keyboard-top-bar Specification

## Purpose
Defines the deterministic state model, layout rules, visibility, interaction and
accessibility behaviour of the Android NepType keyboard's top bar above the key rows.
## Requirements
### Requirement: Single top bar state and regions

The top bar SHALL render one deterministic state at a time from a left mode area, a
content area, a right action area and, only while voice typing is available, a mic slot at
the far right end (see `android-voice-typing`). Interactive controls SHALL use full-height slot
bounds for touch and accessibility, with inset visual rects living inside their slot.
Changing state SHALL leave no control from the previous state tappable or accessible.

#### Scenario: State change leaves no stale target

- **WHEN** the bar changes between idle, suggestions, paste offer and other visible states
- **THEN** no control from the previous state remains tappable or accessible

#### Scenario: Regions stay separate

- **WHEN** the bar is visible
- **THEN** the left, content and right areas and the mic slot, when shown, do not overlap and each interactive control uses its full-height slot bounds for touch and accessibility, with inset visuals such as the paste pill living inside that slot

### Requirement: Persistent mode chip in normal fields

In non-literal fields the left side SHALL show a compact, tappable mode chip with the
short mode label (`EN`, `ने+EN`, `ने` or `कख`) and the swap indicator at all times,
regardless of whether the content area is empty, shows suggestions or shows a paste
chip.

#### Scenario: Mode chip stays fixed across content changes

- **WHEN** the user is idle, starts typing to show suggestions, and returns to idle
- **THEN** the mode chip remains at the left with the same compact label while only the content area changes

#### Scenario: Tapping mode chip cycles modes

- **WHEN** the user taps the mode chip in a normal field
- **THEN** the typing mode advances to the next of English, Nepali + EN, All Nepali and Traditional, then English again, and the chip label and space indicator update immediately

#### Scenario: Full mode name is not the persistent bar title

- **WHEN** the bar is idle in a normal field
- **THEN** the bar does not switch to a centred full mode title and no visible mode-name popup appears; TalkBack announces the full mode name on a mode change and Keyboard settings shows the current mode

### Requirement: Literal field label

The bar SHALL show a non-interactive `English` label centred in the bar, as today, in
literal fields where typing mode switching is disabled (password, email, URL, number and
other literal fields). There it SHALL NOT show mode swap, settings, paste, suggestions,
emoji or overflow controls. In an email or link field with saved shortcuts
(`phone-text-shortcuts`) the label SHALL be at the left end, where the mode chip is in other
fields, and the shortcuts SHALL be the only controls.

#### Scenario: Password field shows only static label

- **WHEN** a password, number, phone, date or time field is focused, or an email or link field without saved shortcuts
- **THEN** the bar shows a static `English` label and no interactive bar controls are available to touch or accessibility

#### Scenario: Returning to a normal field restores controls

- **WHEN** focus returns from a literal field to a normal text field
- **THEN** the interactive mode chip and normal content and right-action rules apply again

### Requirement: Deterministic content precedence

The content area SHALL show at most one content state, chosen in this order:
(1) composition suggestions, (2) full-stop choices, (3) caret-word alternatives,
(4) English suggestions including pending correction and emoji, (5) restore typed
letters or an auto-correct restore chip, (6) emoji-only English, (7) undo and redo when
one of them is available (`phone-undo-redo`), (8) fresh clipboard paste, (9) empty.
In states 7 and 9 the saved shortcuts SHALL be shown in the space that is left
(`phone-text-shortcuts`); no other state SHALL show them.
A lower state SHALL NOT displace a higher state, except that after a tap on Undo or Redo
state 7 SHALL come right after state 1 until the next key, cursor move or field change;
pending corrections and restore offers SHALL suppress emoji and paste.

#### Scenario: Suggestions win over paste offer

- **WHEN** the user is composing a word and a fresh clipboard offer exists
- **THEN** the content area shows the word suggestions and does not show the paste chip

#### Scenario: Full-stop choices take priority before caret or paste

- **WHEN** the caret is just after a Nepali or English full stop and full-stop swap choices exist
- **THEN** the content area shows those choices instead of caret-word alternatives, English suggestions or a paste chip

#### Scenario: English emoji accompanies English suggestions

- **WHEN** the word at the caret in English mode has an emoji and English word suggestions
- **THEN** the content area shows the English suggestions and the emoji suggestion together

#### Scenario: Emoji-only bar appears without English suggestions

- **WHEN** the word at the caret in English mode has an emoji and no English suggestions are available
- **THEN** the content area shows the emoji-only state instead of an empty bar or a paste chip

#### Scenario: Pending correction and restore beat emoji and paste

- **WHEN** a pending Auto-correct English correction exists or a corrected word offers its restore chip and an emoji or fresh paste offer also exists
- **THEN** the bar shows the pending correction or restore chip and does not show the emoji or paste chip

#### Scenario: Paste appears only when no other content is active

- **WHEN** no composing word, full-stop choice, caret alternative, English suggestion, pending correction, restore offer, emoji-only suggestion or step to undo or redo is active and a fresh clipboard offer exists
- **THEN** the content area shows the paste chip

#### Scenario: Undo and redo win over paste

- **WHEN** a step can be undone, no higher state is active and a fresh clipboard offer exists
- **THEN** the content area shows Undo and Redo and not the paste chip

#### Scenario: Undo and redo stay after a tap

- **WHEN** the user taps Undo and the word now at the caret has alternatives
- **THEN** the content area still shows Undo and Redo until the next key, cursor move or field change

#### Scenario: Empty content area

- **WHEN** no suggestion, undo or redo, or paste content is active in a normal field
- **THEN** the content area is empty, or shows the saved shortcuts, while the mode chip and right action remain laid out consistently

#### Scenario: Paste wins over shortcuts

- **WHEN** a fresh clipboard offer is shown and there are saved shortcuts
- **THEN** the paste chip is shown and no shortcut

### Requirement: Suggestion rendering and paging

Suggestion content SHALL show at most three choices per page in equal cells spanning
the content area: a single choice centred in the middle cell and multiple choices
filling cells from the start. The accepted choice that Space inserts SHALL remain the
middle item among alternatives. Original-word quotes, completion highlighting and
paging gestures SHALL continue to work.

#### Scenario: Single suggestion is centred

- **WHEN** the active suggestion content has one item
- **THEN** it is drawn in the middle cell and tapping it performs its action

#### Scenario: Three suggestions keep accepted word in the middle

- **WHEN** the active composing or caret content has three choices with an accepted word
- **THEN** the accepted word is the middle item and Space inserts that word

#### Scenario: Completion and original styling remain

- **WHEN** a suggestion is the original typed word or a completion of partially typed letters
- **THEN** it keeps the quoted-original styling or two-tone completion styling respectively

#### Scenario: Horizontal swipe pages suggestions

- **WHEN** the suggestion content has more than one page and the user swipes horizontally across the suggestion area
- **THEN** the visible page changes and the accepted word remains visible

#### Scenario: Swipe starting on an empty suggestion cell pages

- **WHEN** the suggestion content has more than one page and a horizontal swipe starts on an empty cell in the suggestion area
- **THEN** the visible page changes and no suggestion tap is fired

### Requirement: Overflow and emoji placement

With more than one word choice or the all-suggestions panel open, overflow SHALL occupy
the right action area and toggle all suggestions. Beside words, an emoji SHALL use a
free third cell or the trailing slot before the right action area; alone, emoji-only
SHALL be centred in the content area. While the mic slot is shown, an emoji beside three
words SHALL be left out when it would make a word's cell narrower than 56dp. Tapping emoji replaces the word with it.

#### Scenario: Overflow chevron reflects panel state

- **WHEN** active word-suggestion content has more than one total choice or the all-suggestions panel is open
- **THEN** the right action area shows a chevron pointing down when closed and up when open, and tapping it toggles the panel

#### Scenario: Emoji uses free suggestion cell

- **WHEN** one or two suggestion items leave the third cell free and an emoji suggestion exists
- **THEN** the emoji is shown in the free third cell and tapping it replaces the word with the emoji

#### Scenario: Emoji-only English state is centred

- **WHEN** the word at the caret in English mode has an emoji and no English word suggestions are available
- **THEN** the mode chip stays on the left, the emoji is centred in the content area, and the right action area shows the settings control when settings can open, with the update dot and spoken update notice if active

#### Scenario: Emoji uses trailing space when cells are full

- **WHEN** all three suggestion cells are used, an emoji suggestion exists and it is not left out for the mic slot
- **THEN** the emoji occupies a trailing space before the right action area and tapping it replaces the word with the emoji

#### Scenario: Emoji makes room for the mic slot

- **WHEN** all three suggestion cells are used, an emoji suggestion exists and the mic slot is shown on a 360dp wide bar
- **THEN** the three words, the right action area and the mic slot are shown and the emoji is not

### Requirement: Right action area

In normal fields the bar SHALL reserve a right action area. It SHALL show overflow
when word-suggestion overflow applies, otherwise Settings when settings can open (idle,
paste, or non-composing content such as full-stop, caret-word, English or restore
content), otherwise stay empty. The composer SHALL derive settings availability from
literal-field and composition facts (including Auto-correct English's owned word).

#### Scenario: Settings unavailable during composition or pending correction

- **WHEN** the field is composing, including an Auto-correct English pending correction/owned word, or is literal
- **THEN** no Settings control is shown, exposed or actionable; the right action slot holds overflow or stays reserved and empty

#### Scenario: Settings shows in idle and paste states

- **WHEN** a normal field shows empty content or a paste chip
- **THEN** the right action area shows the settings control and tapping it opens settings

#### Scenario: Settings shows for non-composing suggestion content

- **WHEN** non-composing suggestion content is shown without overflow
- **THEN** the right action area shows the settings control and tapping it opens settings

#### Scenario: Right action area stays reserved when empty

- **WHEN** composing content has no overflow control and settings cannot open
- **THEN** the right action area remains reserved and empty

### Requirement: Update notice on the settings control

While an app update notice is active, every Settings control shown in the bar SHALL
draw the existing update dot on its gear and expose a spoken name that includes that
an update is available. When no notice is active the gear SHALL show no dot and use
`Keyboard settings` as its spoken name. The update notice SHALL appear only on a shown
Settings control, never on other controls or in literal fields.

#### Scenario: Active notice shows dot and spoken notice

- **WHEN** an app update notice is active and the bar shows the Settings gear
- **THEN** the gear has the update dot and its accessible name is `Keyboard settings, update available`

#### Scenario: No active notice

- **WHEN** no app update notice is active and the bar shows the Settings gear
- **THEN** the gear has no dot and its accessible name is `Keyboard settings`

#### Scenario: Notice absent while composing or literal

- **WHEN** an app update notice is active but the bar is composing with no Settings control or is a literal field
- **THEN** no update dot or update-available bar control is drawn or exposed

### Requirement: Auto-correct English bar states use the shared bar model

Pending corrections and auto-correct restore offers SHALL follow the behaviour in
`openspec/specs/keyboard/english-autocorrect` (#290). This change maps those states to
the shared bar: pending corrections occupy suggestion content, restore offers occupy
the single restore slot, and both suppress emoji and paste while active.

#### Scenario: Auto-correct states use shared slots

- **WHEN** an Auto-correct English pending correction or restore offer is active as defined in `openspec/specs/keyboard/english-autocorrect`
- **THEN** the bar shows it using the shared suggestion or restore slot, with emoji and paste suppressed

### Requirement: Clipboard paste chip presentation

When the paste content state is active, the content area SHALL show a rounded pill chip
centred horizontally between the mode chip and right action area, with a clipboard icon
and a one-line preview. When wider than the content area, the pill SHALL be capped to
that area and shorten its preview only between whole letters. Sensitive clips SHALL
show masked dots, and the chip SHALL use the keyboard's primary text and key colours
with pressed feedback.

#### Scenario: Fresh copy appears as pill chip

- **WHEN** fresh non-sensitive clipboard text is copied in a normal field with empty content
- **THEN** a rounded pill with clipboard icon and one-line preview appears centred in the content area between the mode chip and right action area

#### Scenario: Long preview truncates safely

- **WHEN** the copied text is wider than the available pill, including Devanagari conjuncts or emoji flags/text
- **THEN** the pill is capped to the content area and the preview ends with an ellipsis without splitting a letter, conjunct, vowel sign, joiner, flag or emoji sequence

#### Scenario: Sensitive clip is masked

- **WHEN** the copied clip is marked sensitive by the copying app
- **THEN** the chip shows masked dots instead of the copied text while tapping still pastes the actual copied text

#### Scenario: Paste chip has pressed feedback

- **WHEN** the user presses and holds the paste chip
- **THEN** it shows pressed styling, and pastes only if released on the chip or cancels when dragged away or cancelled

### Requirement: Clipboard paste offer lifecycle

A clipboard offer SHALL be eligible for five minutes from the clip timestamp, SHALL be
shown only in non-literal fields when content precedence reaches paste, and SHALL
survive entering a literal field without being consumed. It SHALL be consumed when
pasted, when the user types a character, taps a suggestion or picks an emoji suggestion
in a normal field, or when it expires. Space alone SHALL NOT consume the offer.
Changing the clipboard SHALL replace the offer.

#### Scenario: Copy offers then expires

- **WHEN** text is copied in a normal field and less than five minutes pass with no consumption
- **THEN** the offer is eligible to appear whenever paste is the active content state, and becomes unavailable once five minutes have passed

#### Scenario: Pasting consumes the offer

- **WHEN** the user taps the paste chip and the clipboard timestamp has not changed
- **THEN** the copied text is inserted at the cursor and the chip disappears for that clip

#### Scenario: Typing consumes the offer in every mode

- **WHEN** a clipboard offer is eligible and the user types a character in Nepali, Nepali + English or English mode in a normal field
- **THEN** the offer is set aside for that clip and does not reappear later

#### Scenario: Suggestion tap or emoji pick consumes the offer

- **WHEN** a clipboard offer is eligible and the user taps a suggestion or picks an emoji suggestion in a normal field
- **THEN** the offer is set aside for that clip and does not reappear later

#### Scenario: Space alone keeps the offer eligible

- **WHEN** a clipboard offer is eligible and the user taps Space in a normal field without typing a character, including a Space press that only consumes an automatic space
- **THEN** the offer is not consumed and remains eligible to appear when paste is the active content state

#### Scenario: Literal field hides without consuming

- **WHEN** a fresh clipboard offer exists and focus moves to a literal field (even if the user types there) and back to a normal field within five minutes without consumption or expiry
- **THEN** no paste chip appears in the literal field and the offer is eligible again in the normal field

#### Scenario: Non-typing actions keep the offer eligible

- **WHEN** the user only deletes text, moves the cursor, switches fields within normal fields, or opens and closes a panel
- **THEN** the offer remains eligible and appears again when the content state returns to paste within its lifetime

#### Scenario: Clipboard replacement updates the chip

- **WHEN** a new clip is copied while an offer is eligible
- **THEN** eligibility and preview come from the new clip and a changed timestamp prevents pasting stale text

### Requirement: Clipboard text privacy

Copied text and any paste preview SHALL be kept only in memory for display and
insertion. The bar and clipboard offer handling SHALL NOT log, persist to preferences or
files, or transmit copied text or previews; only clipboard timestamps and eligibility
state may be stored.

#### Scenario: Clipboard preview is not logged or persisted

- **WHEN** a clip is copied, shown as a paste chip, consumed or expires
- **THEN** no copied text or preview is written to logs, preferences, files, or analytics; only timestamps and eligibility state may be stored

### Requirement: Bar visibility with panels

When the emoji panel or settings panel covers the bar, the bar SHALL not draw and SHALL
not expose touch or accessibility targets. The all-suggestions panel SHALL leave the
bar visible above it. Closing a covering panel SHALL restore the bar from current
state.

#### Scenario: Emoji or settings panel hides the bar

- **WHEN** the emoji panel or settings panel is opened
- **THEN** the top bar is neither visible nor interactive until the panel closes

#### Scenario: All-suggestions panel keeps bar visible

- **WHEN** the all-suggestions panel is opened from the overflow chevron
- **THEN** the top bar remains visible above the panel with the overflow chevron shown in its open state

#### Scenario: Closing panel restores current bar state

- **WHEN** a covering panel is closed
- **THEN** the bar reappears reflecting the current typing, clipboard and mode state rather than a stale earlier state

### Requirement: Touch handling follows visible controls

Bar taps SHALL act on the drawn control under the finger. Except for a horizontal
suggestion-paging swipe, a control SHALL act only when press and release occur on the
same control; dragging away or cancelling SHALL cancel its tap. A horizontal swipe
across the suggestion area SHALL page suggestions and suppress any suggestion tap,
including when the swipe starts on an empty suggestion cell. A horizontal drag that
starts on the saved shortcuts SHALL scroll them and suppress any shortcut tap.

#### Scenario: Tap inside inset pill pastes

- **WHEN** the paste pill is drawn inset inside the bar and the user taps within the pill's visible bounds
- **THEN** the paste action fires

#### Scenario: Press and drag off is cancelled

- **WHEN** a bar control is pressed and the finger moves away from that control before release without starting a suggestion-paging swipe
- **THEN** its action does not fire

#### Scenario: Suggestion swipe does not trigger a choice

- **WHEN** the user swipes horizontally across the suggestion area beyond the paging threshold
- **THEN** suggestions page and no suggestion tap is fired

### Requirement: Accessibility for top bar controls

Every interactive bar control SHALL expose one accessible button node whose full-height
bounds match its touch slot; inset visual rects live inside that slot. Labels SHALL
describe the action without revealing copied clipboard text, and nodes SHALL update
whenever the bar state changes.

#### Scenario: Accessible labels describe actions

- **WHEN** accessibility services inspect the visible bar
- **THEN** mode exposes `Typing mode, <full name>` enabled only when switchable, paste exposes `Paste copied text` without the copied text, suggestions expose keep/complete/choose labels with selected state, pending corrections expose keep/choose labels, the auto-correct restore chip exposes `Restore <typed word>`, emoji exposes `Replace with emoji <value>`, overflow exposes show/hide all suggestions, and settings exposes `Keyboard settings`, or `Keyboard settings, update available` while its update dot is shown

#### Scenario: Accessibility updates with state

- **WHEN** suggestions appear, paste chip appears or disappears, panel opens or closes, or mode changes
- **THEN** the accessible nodes and their full-height bounds match the new state's slots

### Requirement: Stable bar geometry and text fitting

The bar SHALL keep its configured height in every visible state. Paste previews that do
not fit SHALL shorten only between whole letters; the paste chip SHALL keep its icon and
padding when text cannot fit and SHALL hide only when its minimum width cannot fit.
Suggestion labels and mode labels SHALL keep the existing cell or chip fitting
behaviour.

#### Scenario: Configured bar heights stay fixed

- **WHEN** the keyboard switches between visible bar states in the current `KeyLayout`, such as the 36dp sideways bar or the 44dp portrait/tablet bar
- **THEN** the bar height does not change

#### Scenario: Restore chip and pending slots stay inside the bar

- **WHEN** a pending correction or single auto-correct restore chip is shown at narrow or sideways widths
- **THEN** its slots stay inside the bar without overlapping the mode chip or right action slot, and its fitted word is shortened safely rather than spilling outside its chip/cell

#### Scenario: Minimum-width paste chip

- **WHEN** available space cannot fit any preview characters but can fit the icon and padding
- **THEN** the paste chip shows the clipboard icon without text, and it is hidden only when even the minimum chip width cannot fit

