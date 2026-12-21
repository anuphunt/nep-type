# Proposal

## Why

The Android keyboard's top bar is driven by several independent mutable properties
(`predictions`, `modeTitle`, `spaceIndicator`, `pastePreview`, `moreVisible`, `emoji`,
etc.) that each trigger partial layout, drawing, hit-testing and accessibility work.
Layout rects are recomputed in several draw methods, touch handling switches over a
`BarTarget` enum and separate hit helpers and assumes full-height rects (`contains(x,
1f)`), and the mode switcher jumps between a centred full name and a left-aligned
short chip depending on what else is in the bar.

This makes the bar look and behave inconsistently: items shift when the first letter is
typed or when a clipboard offer arrives, paste cannot coexist predictably with other
content, and small changes easily break hit-testing or layout ordering. We want a
deterministic, Gboard-style top bar with explicit states and a single layout pipeline.

## What Changes

- Make the keyboard service build one immutable top-bar state per update, and make the
  view render that state through one layout pass that produces slots used by drawing,
  touch handling and accessibility.
- Adopt a stable Gboard-style bar grammar:
  - a persistent compact mode chip on the left in normal fields (`EN ⇄`,
    `ने+EN ⇄`, `ने ⇄`), with a non-interactive static label in literal/protected fields;
  - a content area for mutually exclusive content (suggestions, pending auto-correct
    choices, full-stop choices, caret-word alternatives, English suggestions,
    restore-typed-letters/auto-correct restore chip, or the clipboard paste pill);
  - a reserved trailing slot for settings/overflow and optional emoji suggestion.
- Define explicit content precedence and paste lifecycle rules so the exact displayed
  state is deterministic for every combination of language, composing state, field
  type, clipboard offer and open panels.
- Restyle the clipboard offer as a rounded chip centred in the content area while
  preserving its privacy, lifetime, masking and letter-safe truncation rules.
- Preserve existing typing behaviour and actions: suggestion taps and paging, emoji
  suggestion in Nepali and English (including the emoji-only bar), full-stop swap,
  caret-word corrections, English suggestions and Auto-correct English pending
  correction/restore chip, restore typed letters, mode cycling, settings,
  all-suggestions panel, the update dot/spoken notice on the settings gear, and TalkBack
  labels.
- Add JVM tests for state selection, slot layout, hit-testing and paste lifecycle, plus
  manual phone checks for visual states and accessibility.

### Visible changes

- In normal fields the compact mode chip (`EN ⇄`, `ने+EN ⇄`, `ने ⇄`) stays on the left
  in every state, including idle and the paste offer. Idle no longer shows the centred
  full mode name with swap arrows; the full name is not shown in a visible mode popup
  (#287 removed it), while TalkBack still announces it on a mode change and Keyboard
  settings shows the current mode.
- In literal fields the static, non-interactive `English` label moves from the centre to
  the left mode area.
- A `44dp` right action area is reserved in every normal-field state: the settings gear
  stays at the right edge in idle and paste states, appears for non-composing suggestion
  content when settings can open, and keeps its update dot and "update available" spoken
  name whenever the app notice is active; overflow chevrons use the same slot. Composing
  content without overflow keeps the slot empty.
- Suggestion content is centred between the left chip and the reserved right slot:
  single suggestions stay in the middle cell, multiple suggestions fill up to three equal
  cells, and an emoji suggestion uses a free third cell or a trailing slot before the
  right action area. English mode can show an emoji alongside English suggestions or as
  an emoji-only bar with no word options; the emoji-only emoji is centred in the content
  area instead of sitting in the right-hand cell.
- Auto-correct English states use the same model: a pending correction shows the typed
  word on the left, the highlighted correction in the middle and the runner-up (or best
  Nepali choice in Nepali + EN) on the right; after a correction, the typed word is
  offered as the existing single compact restore chip with an undo icon and `Restore
  <typed word>` spoken name. These states are preserved from the auto-correct work, not
  new editing behavior.
- The clipboard offer reverses #208's placement: instead of an icon-and-preview chip
  directly left of the centred full mode name, it is a rounded, key-coloured pill with a
  clipboard icon and preview centred in the content area. It still appears only when no
  higher-priority content is active; sensitive masking, five-minute lifetime and
  letter-safe fitting are unchanged.
- Typing any character now consumes the clipboard offer consistently in every typing
  mode (previously it was set aside only while composing); Space alone does not consume
  it.

Out of scope: iOS keyboard changes, engine/dictionary changes, keyboard key layout
changes, a new "Undo paste" action, and clipboard history management.

The browsable visual catalogue for these states and their precedence is
[`visuals/top-bar-variations.html`](visuals/top-bar-variations.html).

## Capabilities

### New Capabilities

- `android-keyboard-top-bar`: deterministic state model, layout slots, visibility
  precedence, interaction and accessibility rules for the Android keyboard bar above
  the key rows.

### Modified Capabilities

None.

## Impact

- Android frontend only:
  - `platforms/android/app/src/main/java/app/neptype/keyboard/ime/KeyboardView.kt`
  - `platforms/android/app/src/main/java/app/neptype/keyboard/ime/NepTypeInputMethodService.kt`
  - new bar state/layout model file(s) under `app/neptype/keyboard/ime/`
  - JVM unit tests under `platforms/android/app/src/test/java/app/neptype/keyboard/ime/`
- No engine, dictionary, network, analytics, storage format or iOS changes.
- Visual change: the top bar uses one consistent layout in every state as listed under
  Visible changes, including the left mode chip, centred paste pill and emoji-only state.
- Behaviour change: typing a character dismisses a clipboard offer consistently in every
  typing mode; a lone Space does not dismiss it.
