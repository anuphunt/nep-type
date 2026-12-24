# Tasks

## 1. Pure bar state model

- [ ] 1.1 Add pure Kotlin bar model types (`BarMode`, `BarSuggestion`, `BarContent`
  including `PendingCorrection` suggestions, `Restore`, `EmojiOnly`, `BarState` with
  `updateAvailable`, `BarSlot` bounds/key/label/action data) under
  `platforms/android/app/src/main/java/app/neptype/keyboard/ime/` with no Android view
  dependencies; verify `gradle compileDebugKotlin` succeeds and no existing keyboard
  behavior changes yet.
- [ ] 1.2 Implement the pure bar state composer selecting content precedence
  (composing → full stop → caret word → English with pending correction/emoji → restore
  including auto-correct restore → emoji-only English → paste → empty), deriving
  `settingsEnabled` from literal-field and composition facts (including Auto-correct
  English owned composition), literal static mode, update-available flag, overflow flag
  for word suggestions with more than one total choice, pending-correction emoji/paste
  suppression, and separate `barCovered` vs `allSuggestionsPanelOpen` visibility inputs
  (including both-set precedence); add JVM tests covering every precedence pair,
  literal/normal modes, composition settings guard, both panel kinds, English
  emoji/emoji-only, Auto-correct states mapped per `openspec/specs/keyboard/english-autocorrect`,
  update flags and canonical restore-chip rejection of emoji/paste; verify
  `gradle testDebugUnitTest` passes.
- [ ] 1.3 Define pure slot accessibility labels/actions (`BarAction` kind/payload) for
  mode, suggestions (including pending correction original/selected labels), restore
  chip (`Restore <typed>`), emoji (including emoji-only), overflow, paste (fixed `Paste
  copied text` label never exposing copied text, separate preview field) and settings
  (with `Keyboard settings, update available` when `updateAvailable`) from the same
  composer/slot data; verify unit tests assert each label, action, selected/disabled
  state and that paste label stays constant across normal/long/masked/icon-only previews.
- [ ] 1.4 Add a shared catalogue fixture set covering every state-catalogue row (including
  pending English/Nepali + EN correction, auto-correct restore chip, English emoji,
  emoji-only, 36dp/44dp bar heights, update dot on/off), mode label and modifier, and
  verify composer tests assert expected mode/content/flags for every fixture and that
  conflicting inputs never produce impossible combinations.

## 2. Pure bar layout and paste lifecycle

- [ ] 2.1 Implement pure `BarLayout` with injected text measurement for configured bar
  height and metrics from `KeyLayout` (36dp sideways and 44dp portrait/tablet), left
  mode slot, reserved `44dp` right action slot, centred content region, suggestion cells
  and chip metrics; verify JVM tests assert no overlapping slots, fixed mode position
  across normal states, reserved right-slot width, content centring, stable height at
  narrow/sideways/regular widths and both bar heights, and deterministic relayout from
  zero to measured width and between widths.
- [ ] 2.2 Implement suggestion cells (single centred middle cell, multiple from start,
  max three), pending-correction exact slots (typed/correction/runner-up or best Nepali),
  free-cell vs trailing emoji slot, centred emoji-only state, auto-correct restore
  chip full-bar centering/fitting, overflow chevron slot driven by state overflow flag,
  and right-action settings/empty slot selection carrying the update flag; verify JVM
  tests cover 1/2/3 suggestion items with and without emoji, pending corrections,
  emoji-only centred, restore chip narrow/sideways fitting, overflow/panel flags and
  settings/update/overflow/empty right-slot states.
- [ ] 2.3 Implement paste pill layout with rounded pill geometry, horizontal centering
  in the content region, letter-safe preview fitting, icon-only fallback and
  hide-only-when-minimum-width-fits rule; extend `PasteOffer.isLetterBoundary` to reject
  cuts around ZWNJ/ZWJ joiners and keep virama/ZWNJ/ZWJ-joined conjuncts and
  regional-indicator flag pairs whole; verify JVM tests cover centred short pills,
  full-width long pills, Devanagari conjuncts, ZWNJ/ZWJ joiner cases, emoji flags,
  masked dots, 36dp sideways bar height and narrow widths.
- [ ] 2.4 Extend `PasteOffer` with pure lifecycle/tracker logic for eligibility,
  consumption by paste, a typed character, a suggestion tap or emoji pick in a normal
  field, non-consumption on Space alone (including automatic-space no-op), deletion/
  cursor movement/field changes (including literal-field focus and typing)/panels,
  expiry and clipboard replacement; verify `PasteOfferTest` covers each transition,
  existing tests still pass, and no copied preview is logged or persisted by the
  tracker.
- [ ] 2.5 Implement pure region hit-testing and press/release/swipe tracker
  (`BarLayout.regionAt` and `BarTouchTracker` per design) for tap, drag-off cancellation,
  state-change cancellation and suggestion swipe paging including swipes starting on an
  empty suggestion cell; verify JVM tests cover each transition and
  `gradle testDebugUnitTest` passes.
- [ ] 2.6 Add the catalogue matrix test sweeping every fixture across narrow, sideways
  and regular widths and 36dp/44dp bar heights with state-scoped invariants: hidden
  expects zero slots; literal expects only the static `English` label and no right-slot
  reservation; normal states assert expected slot kinds/order/labels, bounds inside bar,
  no overlap, unique keys, fixed mode left, reserved right slot, centred content,
  pending-correction slots, restore-chip centering, emoji-only placement, paste fitting,
  update dot/label and touch/accessibility bounds matching slots; verify
  `gradle testDebugUnitTest` passes.
- [ ] 2.7 Port/adapt existing `KeyboardLogicTest` assertions for `barControls`,
  `barTarget` and emoji-only bar behavior and the existing `EnglishAutocorrectTest`
  pending-slot/restore-chip geometry, accessibility and suppression cases into the new
  composer/slot tests and keep the old behavior coverage intact while replacing helpers;
  verify `gradle testDebugUnitTest` passes.

## 3. Wire view drawing, touch and accessibility

- [ ] 3.1 Add `KeyboardView.setBarState(state)` alongside the existing bar properties so
  the current service still compiles and works during the transition; the new path
  skips identical states, cancels an active bar press if its slot disappears or the bar
  hides, performs one layout pass/invalidate/accessibility notification, retains the
  current state and reruns pure layout on width/height/`KeyLayout`/density changes
  (including zero width to measured width, rotation, multi-window and sideways layout
  changes); verify `gradle compileDebugKotlin` and existing unit tests pass.
- [ ] 3.2 Implement slot-based drawing for the new path covering mode chip, suggestions
  including pending corrections, emoji and emoji-only, overflow, static literal label,
  settings with update dot, auto-correct restore chip and paste pill (preview drawn from
  `Paste.preview`, never used as the accessibility label) with pressed styling and
  existing colors/truncation; verify compile and existing unit tests pass.
- [ ] 3.3 Wire the new bar touch path to the pure region hit-test and press tracker from
  task 2.5 for drag-off/cancel/state-change cancellation and swipe paging including
  empty-cell starts while keeping the legacy path compiling; verify task 2.5 tests,
  compile and existing unit tests pass.
- [ ] 3.4 Derive virtual accessibility nodes for the new path from layout slots with
  matching bounds, labels and actions, keeping paste label fixed and separate from
  preview and using the update-available settings label when the dot is shown; verify
  slot label/action/bounds unit tests and compile succeed.

## 4. Wire service state and clipboard lifecycle

- [ ] 4.1 Refactor `NepTypeInputMethodService.updateKeyboard()`/`updateBar()` to compute
  `spaceIndicator` first, build one shared suggestion snapshot for the bar and
  all-suggestions panel, include pending correction, auto-correct restore, emoji-only and
  update notice facts, and produce one `BarState` through the pure composer (composer
  derives `settingsEnabled` from literal/composition facts); switch bar-only view calls
  to `setBarState` and align the settings entry guard with the same state/rule; verify
  existing keyboard and Auto-correct English behavior tests pass and
  `gradle testDebugUnitTest` succeeds.
- [ ] 4.2 Connect clipboard listener/expiry and timestamp validation to the new paste
  lifecycle tracker, exposing paste content only when non-literal and precedence reaches
  paste, and calling the consume hook before normal-field character insertion paths
  (`typeKey`, held-choice `typeMark` punctuation) and on suggestion/emoji picks
  (`onPrediction`/`choose`, `onEmojiSuggestion`/`chooseEmoji`) while not consuming on
  Space alone, automatic-space early return, or literal fields; verify `PasteOfferTest`,
  service compilation and the clipboard service checks in task 5.4.
- [ ] 4.3 Wire panel states through the composer inputs: emoji/settings panels set
  `barCovered` (hide bar), all-suggestions sets `allSuggestionsPanelOpen` (bar stays
  visible), and mode/literal/update-notice changes rebuild state; verify unit tests for
  state visibility and `gradle testDebugUnitTest` pass.
- [ ] 4.4 Route every bar-affecting refresh (typing, caret/selection, async completion
  results, pending conversion finish, Auto-correct English pending/restore updates,
  clipboard change/expiry, update notice, panel/field/mode changes) through the single
  refresh path; verify by code inspection and manual state checks that no stale bar state
  remains while async completions or timers are in flight.
- [ ] 4.5 Remove the now-unused legacy bar properties (including `updateAvailable`),
  draw/touch branches, `BarTarget` enum/helpers and `pasteHit` once the service uses
  `setBarState` for all callers and the settings panel reads update-notice state from the
  same bar state/rule; verify no references remain, ported existing tests pass,
  `gradle testDebugUnitTest` passes and compile succeeds.

## 5. Integration and manual verification

- [ ] 5.1 Run `gradle testDebugUnitTest assembleDebug` in `platforms/android`; verify all
  unit tests pass and the debug APK builds successfully.
- [ ] 5.2 Manual: install the debug APK on small and large Android phones and check
  idle, centred paste pill, suggestions, paging (including starting swipe on an empty
  cell), emoji, emoji-only English bar, pending Auto-correct English/Nepali + EN
  correction slots, auto-correct restore chip, full-stop swap, caret-word, English,
  literal/password field, panels, sideways/landscape layouts, update dot on every shown
  settings gear, initial open and rotation/multi-window width changes; capture
  before/after screenshots for the PR.
- [ ] 5.3 Manual: check TalkBack on the bar for mode, suggestions, overflow, emoji,
  paste (no copied text spoken, including long/masked previews), pending-correction
  labels, `Restore <typed>` auto-correct chip, settings (including update-available name
  when dot shown), literal field, plus press/drag-off/cancel behavior, paste chip tap
  inside its inset bounds and existing tap haptics on every interactive slot.
- [ ] 5.4 Manual: with the keyboard active verify a fresh copy shows the paste chip,
  entering and leaving a literal/password field hides then restores the fresh offer,
  typing a character, tapping a suggestion or picking an emoji in Nepali, Nepali + English
  and English modes (including held punctuation) consumes it while typing inside a
  literal field or tapping Space alone does not, replacing the clipboard updates the
  preview and a stale timestamp does not paste old text, a sensitive clip shows masked
  dots while pasting its actual text, and the offer expires after five minutes; record
  the results.

## Workflow follow-up

- After approval and implementation, run the spec and code review loops, sync specs and
  archive the change.
