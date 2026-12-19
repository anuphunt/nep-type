# Design

## Context

See `proposal.md` — Why for the motivation and
`specs/android-keyboard-top-bar/spec.md` for the behaviour contract.

Current Android implementation is concentrated in two files:

- `NepTypeInputMethodService.updateKeyboard()` / `updateBar()` computes suggestions,
  text for the mode title and space indicator, clipboard state, emoji, and calls
  setters on `KeyboardView` one by one. `spaceIndicator` is set after `updateBar()`.
- `KeyboardView` stores that state in separate mutable properties and computes geometry
  in `layoutBar()`, `drawBar()`, `drawPasteChip()`, `drawModeChip()`, `nodes()` and
  `barBegan()`/`barEnded()`. Some selection state lives in draw methods, touch uses
  magic target IDs (`barTarget = 1..6`) and assumes full-height `RectF`s
  (`contains(x, 1f)`), and accessibility rebuilds nodes from the current properties.

Constraints:

- Android-only change; no engine, dictionary, network or iOS changes.
- Existing keyboard rules stay intact: `PasteOffer` lifetime and masking, letter-safe
  truncation, suggestion paging and styling, emoji suggestion, full-stop swap,
  caret-word alternatives, English suggestions, restore-typed-letters, mode cycling,
  settings, panels and accessibility labels.
- JVM unit tests use `returnDefaultValues = true`; there is no Robolectric dependency.
  Pure Kotlin model and layout logic can be tested directly with fake measurements.
- The bar is custom-drawn on a `Canvas`; visual rendering and TalkBack must still be
  checked on a device.

## Architecture: before and after

### Before (current code)

The input method service pushes several loose mutable properties onto the view. The view
then re-derives bar layout, hit testing and accessibility from those properties, with
some geometry computed during drawing.

```text
┌────────────────────────────────────────────────────────────────────────────┐
│ NepTypeInputMethodService                                                  │
│   updateKeyboard() / updateBar()                                           │
│                                                                            │
│   session/engine suggestions ──► view.setPredictions(...)                  │
│   modeTitle / modeEnabled    ──► view.modeTitle = ..., view.modeEnabled = ...│
│   spaceIndicator             ──► view.spaceIndicator = ...                 │
│   clipboard offer            ──► view.pastePreview = ...                   │
│   more / emoji / panel       ──► view.moreVisible = ..., view.emoji = ...  │
│                                                                            │
│   Each setter independently calls layoutBar() / invalidate() / notify...   │
└────────────────────────────────────┬───────────────────────────────────────┘
                                     │ many loose properties (order matters)
                                     ▼
┌────────────────────────────────────────────────────────────────────────────┐
│ KeyboardView                                                               │
│   properties: predictions, modeTitle, modeEnabled, spaceIndicator,         │
│               pastePreview, moreVisible, moreOpen, emoji, ...              │
│                                                                            │
│   layoutBar()        ──► computes chipRect / predictionCells / settings    │
│   drawPasteChip()    ──► mutates pasteRect and measures text while drawing │
│   drawModeChip()     ──► reads chipRect set in another method              │
│   barBegan()/barEnded() ──► magic barTarget 1..6, contains(x, 1f)          │
│   nodes()            ──► re-infers state from the same loose properties   │
└────────────────────────────────────────────────────────────────────────────┘

Failure modes: stale layout when a property changes, rects mutated during draw,
touch/accessibility assumptions drifting from what was drawn, and precedence rules
spread between service and view.
```

### After (this change)

Upstream state owners only provide facts/display inputs. The service gathers them and
returns one `BarState` through the pure middle abstraction. The view receives only that
state; layout geometry lives in one place and is shared by drawing, touch and
accessibility.

```text
┌────────────────────────────────────────────────────────────────────────────┐
│ Upstream state owners (no layout or geometry knowledge)                    │
│   engine/session       → ordered/paged suggestions, accepted choice,        │
│                          completion/original flags                         │
│   clipboard tracker    → eligible paste preview/mask/expiry inputs         │
│   IME service context  → language/mode, literal field, panels, open state  │
└────────────────────────────────────┬───────────────────────────────────────┘
                                     │ plain display inputs
                                     ▼
┌────────────────────────────────────────────────────────────────────────────┐
│ NepTypeInputMethodService                                                  │
│   • collects the inputs above                                              │
│   • maps bar actions back to typing/clipboard/panel actions               │
│   • calls view.setBarState(state) once — no bar geometry, no drawing logic │
└────────────────────────────────────┬───────────────────────────────────────┘
                                     │ BarState
                                     ▼
┌────────────────────────────────────────────────────────────────────────────┐
│ BarStateComposer (pure middle abstraction)                                 │
│   • applies content precedence: composing > full-stop > caret-word >       │
│     English > restore > paste > empty                                     │
│   • applies literal/mode/settings/visibility rules                         │
│   • computes overflow/panel/emoji flags                                    │
│   → returns one immutable BarState (display state)                        │
└────────────────────────────────────┬───────────────────────────────────────┘
                                     │ BarState
                                     ▼
┌────────────────────────────────────────────────────────────────────────────┐
│ KeyboardView.setBarState(state)                                            │
│   │                                                                        │
│   └─► BarLayout (pure layout abstraction)                                  │
│         BarState + width/height + measurements → List<BarSlot>             │
│         every slot: bounds, stable key, visual data, label, action         │
│                                                                            │
│   ┌────────────────────┬─────────────────────┬─────────────────────────┐   │
│   │ onDraw(canvas)     │ barBegan/barEnded   │ accessibility nodes()   │   │
│   │ draws slots only   │ hits slots only     │ exposes slots only      │   │
│   └────────────────────┴─────────────────────┴─────────────────────────┘   │
│   no rect mutation in draw; no state re-inference in touch/a11y           │
└────────────────────────────────────────────────────────────────────────────┘

JVM tests cover: BarStateComposer precedence/flags, BarLayout geometry/fitting,
BarTouchTracker press/swipe/cancel.
```

Call-site shape:

```kotlin
// Before: order-dependent property soup
view.setPredictions(...)
view.modeTitle = ...
view.modeEnabled = ...
view.spaceIndicator = ...
view.pastePreview = ...
view.moreVisible = ...

// After: one display state, layout derived inside the abstraction
view.setBarState(
    BarStateComposer.compose(
        inputs = ...,
        settingsEnabled = !literal && !session.isComposing,
    )
)
```

So: other services/state owners simply supply facts and the service supplies display
inputs; **determining the display state and its proper layout belongs to the new pure
`BarStateComposer` → `BarLayout` path**, while `KeyboardView` only draws and routes
interaction for the resulting slots.

## Goals / Non-Goals

**Goals:**

- One immutable `BarState` built by the service and one `setBarState()` entry point on
  the view.
- One pure layout pass producing the complete list of bar slots; drawing, touch
  handling, accessibility and tests consume that same list.
- Stable left mode chip, content region and reserved right action slot, with an
  explicit content precedence table matching the spec.
- Deterministic clipboard offer lifecycle, including consumption on typing in every
  language mode.
- Pure JVM tests for state selection, layout/hit rects, text fitting and paste
  lifecycle.

**Non-Goals:**

- Changing key rows, key sizes or the bar height.
- Changing how suggestions are generated by the engine or how words are chosen.
- Adding clipboard history, undo-after-paste, new animation or new toolbar icons.
- Changing the iOS keyboard bar.

## Decisions

### 1. Model the bar explicitly and keep it pure Kotlin

Add a pure-Kotlin model (for example `BarState.kt` under `ime/`) with no Android view
dependencies:

```kotlin
sealed interface BarMode {
    data class Switchable(val shortLabel: String, val fullTitle: String) : BarMode
    data class Static(val label: String) : BarMode
}

data class BarSuggestion(
    val value: String,
    val selected: Boolean,
    val original: Boolean,
    val typed: Int?, // non-null for completion highlighting
)

sealed interface BarContent {
    data object Empty : BarContent
    data class Suggestions(
        val source: SuggestionSource, // metadata: Composing, FullStop, CaretWord, English, Restore
        val items: List<BarSuggestion>, // at most 3, already ordered and paged by service
        val overflow: Boolean,          // composer sets when the chevron is shown
        val panelOpen: Boolean,
        val emoji: String?,
    ) : BarContent
    data class Paste(val preview: String, val sensitive: Boolean) : BarContent
}

data class BarState(
    val visible: Boolean,
    val mode: BarMode,
    val content: BarContent,
    val settingsEnabled: Boolean,
)
```

`settingsEnabled` is true only when the field is non-literal and no composition is
active, matching the existing guard that prevents opening settings during composing or
in literal fields.

The service builds one `BarState` and calls `KeyboardView.setBarState(state)`. The setter
does the single `layoutBar()`, `invalidate()` and accessibility notification. The old
bar-only properties (`predictions`, `modeTitle`, `modeEnabled`, `moreVisible`,
`moreOpen`, `moreDescription`, `emoji`, `pastePreview`) are removed or replaced by
the state; during phased implementation the view keeps them temporarily alongside the
new path so each phase still compiles (see Migration Plan).

`spaceIndicator` stays on `KeyboardView` only for the Space key label and is computed
before building bar state. The bar's mode chip uses `BarState.mode`, never
`spaceIndicator` directly.

**Why:** eliminates ordering dependencies and makes the set of possible bar states
visible in one place. Keeping the model in plain Kotlin lets JVM tests exercise every
state without Android view inflation or Paint stubs.

**Alternative considered:** keep separate view properties but add a `refreshBar()`
method. Rejected because it preserves scattered state, draw-time rect mutation and the
ordering bugs that motivated the change.

### 2. Separate state construction from service side effects

Introduce a pure selector/composer (for example `BarStateComposer.kt`) that takes a
plain input snapshot:

- literal field flag;
- mode short/full labels;
- composing suggestion source, full-stop source, caret-word source, English source,
  restore source;
- clipboard offer preview/mask if eligible;
- `barCovered` flag for an emoji or settings panel covering the bar (sets
  `BarState.visible = false` and no slots);
- `allSuggestionsPanelOpen` flag for the all-suggestions panel (sets
  `Suggestions.panelOpen`/overflow while the bar stays visible and interactive);
  `barCovered` takes precedence if both flags are somehow set.

The composer picks the first available source in the spec order and returns the
`BarState`. The service remains responsible for producing those inputs from the
existing engine/session state and for mapping taps back to actions.

Overflow rule for word suggestion content: composing, caret-word and English sources
expose their total choice count to the composer, which sets
`overflow = allCount > 1 || panelOpen`. Full-stop and restore offers set
`overflow = false`. Layout uses only that flag to place the chevron; it does not
interpret suggestion source or counts.

Suggestion ranking and ordering stay upstream in the service/engine: `items` arrive
already ordered and paged with `selected`, `original` and `typed` flags, and the
accepted word stays in the middle via `Completions.centered`. `BarLayout` never
reorders, ranks or chooses suggestions. The composer's source priority only decides
which content owns the region.

The service builds one suggestion snapshot per refresh (all items, visible page,
selected/accepted item, original/typed flags, emoji suggestion and total count) and uses
it for both `BarState` and the all-suggestions panel/"Wrong word?" report, so the
overflow chevron and panel contents never come from two different computations.

**Why:** precedence rules become a table-driven pure function that can be tested with
all combinations. Service code still owns Android/clipboard/engine interaction and does
not move language logic out of the engine.

### Bar state catalogue

The visible states are a finite set once content precedence and visibility rules are
applied. The sketches below are illustrative (not to scale); `│` marks the mode chip
divider and parentheses mark a rounded pill. Every normal-field state below can use
any of the three compact mode labels (`EN`, `ने+EN`, `ने`), shifting the content start
only by the measured chip width.

| Top-level state | Mode | Content | Emoji | Right slot |
| --- | --- | --- | --- | --- |
| Hidden | — | — | — | — |
| Literal field | Static `English` | Empty | none | none |
| Idle | Switchable | Empty | none | Settings gear |
| Paste offer | Switchable | Paste pill | none | Settings gear |
| Composing suggestions | Switchable | Suggestions (1–3 cells) | free cell or trailing | Overflow or empty |
| Full-stop choices | Switchable | Suggestions (no overflow) | none | Settings gear |
| Caret-word alternatives | Switchable | Suggestions (paged) | none | Overflow |
| English suggestions | Switchable | Suggestions (paged) | none | Overflow |
| Restore typed letters | Switchable | Suggestions (`value`, `typed`) | none | Settings gear |
| All-suggestions panel open | Switchable | Same suggestions, `panelOpen = true` | unchanged | Overflow chevron up |

```text
Hidden (emoji/settings panel covers bar):
  [ panel covers bar and keys; no bar slots drawn or exposed ]

Literal field:
  English

Idle:
  EN ⇄ │                                  ⚙

Paste offer (pill centred in the content region):
  EN ⇄ │            (📋 balance)          ⚙

Composing suggestions (3 choices, emoji uses trailing slot because cells are full):
  ने ⇄ │ राम      राम्      राग   😊   ⌄

Composing suggestions (1 choice, centred in middle cell, no overflow, settings disabled while composing):
  EN ⇄ │              राम                   [empty right slot]

Full-stop choices:
  EN ⇄ │    ।            .                ⚙

Caret-word alternatives:
  ने ⇄ │ राम      राम्      राग           ⌄

English suggestions:
  EN ⇄ │ balance   balanced  balancing     ⌄

Restore typed letters:
  ने ⇄ │       राम      राम्                ⚙

All-suggestions panel open (bar stays above the panel, chevron points up):
  ने ⇄ │ राम      राम्      राग           ⌃
  ┌──────────── all suggestions + "Wrong word?" ────────────┐
  │ ... keys covered by panel ...                           │
  └─────────────────────────────────────────────────────────┘
```

Notes:

- Empty right slots remain reserved at `44dp`, so content does not jump when a
  chevron or gear appears.
- The paste pill is inset vertically inside its full-height slot; long previews show
  `…` after whole-letter-safe fitting, sensitive clips show `••••`, and very narrow
  widths fall back to icon-only before hiding the slot.
- While a conversion is pending asynchronously the bar keeps its previous state until
  conversion finishes; that is a timing transition, not another `BarState`.

### 3. One pure layout pass produces slots used everywhere

Add a pure-Kotlin `BarLayout` (for example `BarLayout.kt`) that takes:

- `BarState`;
- bar width and height, plus density-scaled metrics;
- a text measurement callback (`measure(text, style) -> width`), with styles for mode
  chip, suggestion text and paste preview;
- whether reduced/compact layout applies.

It returns the laid-out slots in drawing order:

```kotlin
data class BarBounds(val left: Float, val top: Float, val right: Float, val bottom: Float)

sealed interface BarAction {
    data object ModeTap : BarAction
    data class SuggestionTap(val value: String) : BarAction
    data object PasteTap : BarAction
    data object SettingsTap : BarAction
    data object OverflowTap : BarAction
    data class EmojiTap(val emoji: String) : BarAction
}

sealed interface BarSlot {
    val bounds: BarBounds
    val key: String // stable identity/payload for matching press and release
    val label: String // accessibility label
    val action: BarAction?

    data class Mode(val bounds: BarBounds, val chipBounds: BarBounds, /* ... */) : BarSlot
    data class Suggestion(val bounds: BarBounds, val item: BarSuggestion, /* ... */) : BarSlot
    data class Emoji(val bounds: BarBounds, val emoji: String) : BarSlot
    data class Overflow(val bounds: BarBounds, val open: Boolean, val count: Int) : BarSlot
    data class Settings(val bounds: BarBounds) : BarSlot
    data class Paste(
        val bounds: BarBounds,
        val pill: BarBounds,
        val preview: String, // fitted/masked visual text only, never exposed to accessibility
    ) : BarSlot
}
```

`BarSlot.label` is always the accessibility label; for paste it is fixed to
`"Paste copied text"`, while `Paste.preview` holds the fitted/masked visual text for
drawing. Tests assert the accessibility label stays constant across normal, long,
masked and icon-only paste previews.

The view converts `BarBounds` to `RectF` only for Canvas calls. The same pure layout
layer also exposes hit-testing and press tracking so the view contains only event
forwarding and drawing:

```kotlin
fun BarLayout.slotAt(x: Float, y: Float): BarSlot?

// Pure press tracker: records the pressed slot key and down X, reports paging swipes
// and returns the action only when the same slot contains the release point.
class BarTouchTracker {
    fun down(slot: BarSlot, x: Float)
    fun move(x: Float, threshold: Float): Boolean // true when a suggestion swipe pages
    fun up(x: Float, slotAtRelease: BarSlot?): BarSlot?
    fun cancel()
}
```

A pointerdown resolves the slot and records its stable key; pointerup fires only if the
slot with the same key/action still occupies the release point, except that a horizontal
drag over the suggestion region clears the press and reports a page swipe. Slots use
full bar height for touch and accessibility; inset visual rects such as the paste pill
or mode chip glyph area live inside a slot (so `Paste.pill` is the rounded pill while
`Paste.bounds` is the tappable column). Drawing uses the same slot geometry that was
hit-tested and exposed.

Layout rules:

- left inset `6.5dp`; mode chip starts there in every normal state and has fixed width
  from its short label; literal fields show static `English` at the same left inset
  with no interactive slot;
- right action slot is reserved `44dp` at the right edge in normal fields; it holds
  overflow chevron when applicable, otherwise settings gear when settings can open
  (idle/paste or non-composing content), otherwise it stays empty;
- content area is between mode chip and any trailing emoji/right slots; non-suggestion
  content (the paste pill) is horizontally centred in it, with natural width capped to
  the available width before the preview is fitted;
- suggestions use up to three equal-width cells across the content area so the middle
  cell is centred; the service's paging/centering rules still decide item order, and the
  view keeps one-item middle placement; suggestion labels keep the existing cell
  ellipsis behaviour;
- if an emoji suggestion exists and the third cell is free, it renders in that cell;
  otherwise a `44dp` emoji slot is reserved immediately left of the right action slot;
- paste pill uses `Suggestion`-independent chip layout: vertical inset `6dp` (`4dp`
  compact), radius `height/2`, horizontal padding `10dp`, icon `18dp`, icon-text gap
  `6dp`; natural width is centred in the content region and capped to available width;
  preview is fitted with `PasteOffer.fit` within remaining width after extending
  `PasteOffer.isLetterBoundary` to reject cuts around both joiners (U+200C ZWNJ and
  U+200D ZWJ), keep virama/ZWNJ/ZWJ-joined conjuncts (such as `स्त` and `क्‌ष`) and
  regional-indicator flag pairs (such as `🇳🇵`) whole; if no text fits but icon+padding
  fits, show icon-only; if that minimum cannot fit, omit paste slot. The slot column
  spans the bar height so taps anywhere in the pill's column work;
- suggestion/paste/mode text uses existing colors (`colors.text` for pill content,
  `colors.secondaryText` for mode chip, `colors.key`/`colors.pressed` for pill fill).

**Why:** draw, touch and accessibility can no longer disagree, and layout can be
tested with arbitrary widths/text measurements in JVM tests. Keeping inset visual rects
inside full-height slots preserves comfortable touch targets without loose `y = 1f`
checks.

**Alternative considered:** keep drawing in `KeyboardView` and only move hit-testing to
rect fields. Rejected because draw-time rect mutation (`pasteRect` set in
`drawPasteChip`) is the source of stale layout and hit-test bugs.

### 4. Accessibility derives nodes from slots

`KeyboardView.nodes()` builds virtual nodes from the same `BarLayout` slots, in
left-to-right order, with accessibility labels/actions on the slot itself. No separate
state inspection is needed. Static literal `English` is not exposed as an interactive
button; paste node label is always `Paste copied text` and never includes preview text;
mode node exposes full title and enabled state; suggestion/emoji/overflow/settings nodes
keep their existing wording and selected state.

### 5. Clipboard offer has an explicit lifecycle model

Extend the `PasteOffer` logic with a small pure state tracker (or pure helper
functions) used by the service:

- eligible while `copiedAt <= now <= copiedAt + 5 minutes`, clip has text, and clip is
  not the consumed timestamp;
- clipboard change creates a new tracker entry (new timestamp/preview/sensitive/modified
  state) and schedules expiry;
- if the current field is literal, the offer is not exposed in bar state; the tracker
  keeps its timer/state;
- consume the offer when pasted (after validating timestamp still matches) or when a
  character/Space key is typed in a normal field; schedule no stale expiry afterwards;
- deletion, cursor movement, changing fields, or opening/closing panels do not consume
  it;
- build content uses the masked preview when sensitive; tap uses actual clip text only
  after timestamp validation.

The service calls a single consume hook before every normal-field character/Space
insertion path: `typeKey` (letters, digits, punctuation and stop keys), held-choice
`typeMark` punctuation, and every `spaceKey` path including the automatic-space early
return. Literal-field paths skip consumption. The old `session.isComposing` check in
`updateBar` is removed, so English mode and non-composing input behave identically to
Nepali composing; deletion, Return, cursor movement, mode switches and panels do not
consume the offer.

### 6. One refresh path and no-op state delivery

The service exposes one `refreshBar()` path for every bar-affecting change: typing and
caret/selection updates, async `showCompletions()` results, pending conversion
completion, mode/language change, literal-field focus, clipboard change/expiry,
paste-offer consumption and panel open/close. It computes the mode label/space
indicator and the shared suggestion snapshot once, then calls
`view.setBarState(composer.compose(...))`.

`setBarState()` compares the new state with the current one: if equal it does nothing
(no layout, invalidation or accessibility event); if changed it cancels an active bar
press whose slot key no longer exists or is hidden, runs one layout pass, invalidates
and notifies accessibility once. The view retains the current `BarState` and reruns the
pure layout whenever width, height, density or compact mode changes — including the
initial layout from zero width and rotation, multi-window or compact switches — then
notifies accessibility if slot bounds changed. Both the bar mode chip and the Space key
indicator derive from the same mode source.

### 7. View touch state becomes slot-based

Replace `barTarget` integer and `pasteHit` special case with `pressedBarSlot` backed by
the pure hit-test and `BarTouchTracker` from Decision 3. `barBegan` resolves the slot
from layout; `barEnded` fires only when the same slot is still present at release;
`ACTION_MOVE` forwards to the tracker for paging swipes and drag-out cancellation;
`ACTION_CANCEL` clears the press. Horizontal suggestion paging keeps the existing
threshold and suppresses tap selection. Pressed styling invalidates on down and up.

## Behaviour test matrix

The state catalogue is executable: a shared fixture set enumerates every top-level
state, every mode label and every modifier (emoji in free cell/trailing, panel open,
paste short/long/masked/icon-only, literal/normal, settings/overflow/empty right slot).
JUnit loops over the fixtures — no new test dependency — so every catalogue row runs
through the same checks and a newly added fixture automatically joins the invariant
sweep.

- **`BarStateComposerTest`**: all precedence pairs, literal/normal modes, mode labels,
  settings/overflow/visibility flags, `barCovered` vs `allSuggestionsPanelOpen` and
  both-set precedence, and conflicting inputs never producing impossible states (paste
  with suggestions, settings with overflow, interactive literal controls, visible bar
  behind emoji/settings panels).
- **`BarStateCatalogueTest`**: each fixture produces the expected slot kinds/order,
  labels/actions, right-slot contents, selected/original/typed styling, emoji placement
  and paste visual variant; paste accessibility label stays `Paste copied text` across
  normal/long/masked/icon-only previews.
- **`BarLayoutInvariantTest`**: sweeps every fixture across compact/narrow/regular
  widths with state-scoped invariants: hidden expects zero slots; literal expects only
  the static `English` label and no right reservation; normal states assert all slots
  inside the bar, no overlap, unique slot keys, fixed left mode slot, reserved `44dp`
  right slot, centred content, paste minimum-width behavior, and touch/accessibility
  bounds equal to slot bounds; width-change and zero-to-measured-width recomputation is
  deterministic.
- **`BarTouchTrackerTest`**: tap, drag-off cancel, state-change cancel, swipe threshold
  and swipe suppression.
- **`PasteOfferTest` / tracker tests**: eligibility, consumption on paste/character/
  Space, non-consumption on delete/cursor/field/panel changes, expiry and replacement.
- **Existing Android JVM tests** keep running alongside; CI/`gradle testDebugUnitTest`
  runs the whole matrix on every change.

## Risks / Trade-offs

- **Visual change surprises users** → preserve all existing labels/actions/accessibility
  text; verify small, large and compact layouts on a device; capture before/after
  screenshots for the PR as required by `CLAUDE.md`.
- **Removing the centred full mode name reduces discoverability** → keep the existing
  transient mode notice on mode change, TalkBack full title, spacebar indicator and
  settings panel; the compact chip keeps swap arrows visible.
- **Reserved right slot reduces suggestion/paste width** → matches Gboard stability;
  paste text already truncates safely and suggestion ellipsis uses available cell width.
- **Hit rects could diverge from visual pill/cell rects** → layout is pure and tested;
  drawing consumes slot geometry; manual visual checks cover density/compact cases.
- **State changes while a finger is down** → press matching by slot key prevents firing
  a control that moved or disappeared; tests cover cancellation.
- **Always showing settings when it is disabled would create a dead control** → only
  create a settings slot when settings can actually open; reserve the slot width
  regardless so geometry stays stable.
- **JVM tests cannot cover Canvas/TalkBack** → pure layout tests cover geometry and
  precedence; device manual checklist covers rendering, haptics and screen reader.

## Migration Plan

No stored data or public API migration is required. Keep every phase compiling:

1. Add pure `BarState` / composer / `BarLayout` models and JVM tests.
2. Add `KeyboardView.setBarState()` and the slot-based drawing, touch and accessibility
   path **alongside** the existing bar properties/setters (legacy path still runs so
   the current service compiles and works while the new path is verified).
3. Wire `NepTypeInputMethodService.updateKeyboard()` to build and set bar state once
   through the refresh path; move paste consumption to input handling; switch panels and
   async paths to rebuild state; keep key/paging logic unchanged.
4. Remove the now-unused legacy bar properties, `barTarget` and old draw/touch branches
   once no callers reference them; run Android unit tests and build, install on a device
   and manually verify states and TalkBack. The existing provisional paste-pill edit can
   be kept as a starting point or superseded by the slot implementation.

Rollback is a normal code revert; no user data or settings format changes.
