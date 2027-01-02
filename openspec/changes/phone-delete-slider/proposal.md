## Why

Deleting more than a letter on a phone means holding Delete and guessing when to stop. It is easy to
take too much, and Nepali letters make it slower. Android can already slide left from Delete to
select whole words, but nothing on the keyboard shows it, and iPhone has no such slide.

## What Changes

- Sliding left from Delete on iPhone and Android turns the key row into a ruler with a red Delete
  button under the finger. Each tick is one whole letter, and taller ticks mark spaces.
- The bar above the keys shows the text that will go, in red, on both phones. Android also selects
  it in the app, as today. On iPhone the app's text does not change until the finger lifts.
- Sliding back takes less. Back at the start, or if the touch is interrupted, nothing is deleted.
- Holding the finger at the left end goes on word by word, for long text.
- **Android:** the slide goes letter by letter instead of word by word.
- **iPhone:** with the slider on, a tap on Delete acts when the finger lifts, not when it touches.
  Otherwise every slide would first lose a letter. Holding still repeats.
- One slide is one step for Undo, as `phone-undo-redo` already says.
- The iPhone slider is behind a build value until it has passed a trial on a real iPhone.

Out of scope: a highlight inside the app's text on iPhone, deleting to the right of the cursor, other
actions on the chosen text, the emoji panel's Delete, and the Mac, Windows and Linux keyboards.

## Capabilities

### New Capabilities

- `phone-delete-slider`: starting the slide, choosing letters and words, the ruler and the preview,
  what lifting and interrupting do, and the iPhone trial.

### Modified Capabilities

- `android-keyboard-top-bar`: the content precedence gains the slide's preview, which covers the bar,
  so the mode chip and the field label do not show during a slide.

## Impact

- iPhone: `KeyboardViewController.swift` (Delete, the key grid, the bar), `EditHistory.swift` (its
  whole-letter rule is shared), `TextEraser` in `EditRecorder.swift` (reused), `Info.plist` and the
  project file (build value).
- Android: `KeyboardView.kt`, `HeldKeys.kt`, `NepTypeInputMethodService.kt`, `BarState.kt`,
  `BarLayout.kt`, `EditHistory.kt`.
- Tests: one new shared fixture, `shared/fixtures/phone-delete-slider.json`.
- No engine, dictionary, accuracy, network or stored-data change.
