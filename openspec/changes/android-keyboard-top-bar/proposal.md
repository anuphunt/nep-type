# Proposal

## Why

The Android keyboard's top bar is driven by several independent mutable properties
(`predictions`, `modeTitle`, `spaceIndicator`, `pastePreview`, `moreVisible`, `emoji`,
etc.) that each trigger partial layout, drawing, hit-testing and accessibility work.
Layout rects are recomputed in several draw methods, touch handling uses magic targets
and assumes full-height rects, and the mode switcher jumps between a centred full name
and a left-aligned short chip depending on what else is in the bar.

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
  - a content area for mutually exclusive content (suggestions, full-stop choices,
    caret-word alternatives, English suggestions, restore-typed-letters, or the
    clipboard paste pill);
  - a reserved trailing slot for settings/overflow and optional emoji suggestion.
- Define explicit content precedence and paste lifecycle rules so the exact displayed
  state is deterministic for every combination of language, composing state, field
  type, clipboard offer and open panels.
- Restyle the clipboard offer as a rounded chip in the content area while preserving
  its privacy, lifetime, masking and letter-safe truncation rules.
- Preserve existing typing behaviour and actions: suggestion taps and paging, emoji
  suggestion, full-stop swap, caret-word corrections, English suggestions, restore
  typed letters, mode cycling, settings, all-suggestions panel and TalkBack labels.
- Add JVM tests for state selection, slot layout, hit-testing and paste lifecycle, plus
  manual phone checks for visual states and accessibility.

Out of scope: iOS keyboard changes, engine/dictionary changes, keyboard key layout
changes, a new "Undo paste" action, and clipboard history management.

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
- Visual change: the top bar uses one consistent layout in every state; the mode chip
  stays on the left and the clipboard preview appears as a chip in the content area.
- Behaviour change: dismissing a clipboard offer by typing is applied consistently in
  every typing mode instead of depending on composing state.
