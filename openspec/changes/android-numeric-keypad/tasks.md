# Tasks

## 1. Pure keypad model

- [ ] 1.1 Add a pure Kotlin keypad model under
  `platforms/android/app/src/main/java/app/neptype/keyboard/ime/Keypad.kt`
  with keypad kinds/pages, key descriptors (id, label, optional hint, output
  text, description, kind, style and optional held choices) and
  `keypadForInputType(inputType)`. Map `TYPE_CLASS_NUMBER` (normal, password,
  decimal, signed) and all `TYPE_CLASS_DATETIME` variations to the number
  keypad, `TYPE_CLASS_PHONE` to the phone keypad, and text/`TYPE_NULL`/unknown
  classes to no keypad. Add JVM tests for every class, variation and flag and
  verify `cd platforms/android && gradle testDebugUnitTest` passes.
- [ ] 1.2 Define the number keypad rows and contextual datetime punctuation in
  the pure model: `1 2 3 -`, `4 5 6 Space`, `7 8 9 Delete`, punctuation/`0`/
  punctuation/Action; normal `, .`, date `. /`, time `. :`, datetime `.` and a
  `/ :` key that inserts `/` with `:` on hold. Include ASCII outputs,
  descriptions and held `-`/`+` choice. Add JVM tests asserting exact rows,
  labels, outputs, descriptions and all four punctuation variants, and verify
  `cd platforms/android && gradle testDebugUnitTest` passes.
- [ ] 1.3 Define the phone keypad main page (`1 2 3 -`, `4 5 6 Space`,
  `7 8 9 Delete`, `* #`, `0 +`, `.`, Action with 2–9 letter hints) and the phone
  symbols page (`( / ) -`, `N Pause , Space`, `* Wait # Delete`, `123 + .`,
  Action) in the pure model, including outputs `Pause` → `,`, `Wait` → `;`,
  `N` → `N`, and held `+` choices for `0` and `-`; mark `* #` and `123` as
  non-character page toggles with stable ids and make keypad `N` explicitly
  letter-free (no letter hold menu). Add JVM tests for both pages, letter hints,
  output-vs-label separation, page-toggle kinds and held choices, and verify
  `cd platforms/android && gradle testDebugUnitTest` passes.
- [ ] 1.4 Add pure keypad page-transition/reset helpers (default number page;
  phone main; `* #` → phone symbols; `123` → phone main; reset when focusing
  another keypad field or returning to a phone field) and tests covering each
  transition and reset; verify `cd platforms/android && gradle testDebugUnitTest`
  passes.
- [ ] 1.5 Add a pure 4-column × 4-row grid-bounds helper using plain Kotlin
  coordinates and the existing side inset/gap/row-spacing metrics. Add JVM tests
  that all 16 keys have equal width/height, stay inside the grid, do not
  overlap and keep Delete at row 3 column 4 and Action at row 4 column 4 for
  narrow, compact, portrait, sideways and tablet grid sizes; verify
  `cd platforms/android && gradle testDebugUnitTest` passes.

## 2. Service selection and key handling

- [ ] 2.1 Wire the keypad kind and current keypad page into
  `NepTypeInputMethodService.onStartInput()` and `onStartInputView()` from the
  latest `EditorInfo.inputType`, resetting to the default page when entering a
  keypad field and preserving existing text-page reset when returning to text.
  Re-evaluate on `restarting`/field changes, release text composition when
  entering a literal/keypad field, and ignore QWERTY page state while a keypad
  is active. Verify with the pure state tests and
  `cd platforms/android && gradle testDebugUnitTest`.
- [ ] 2.2 Support a key output separate from its visible label (needed for
  `Pause`/`Wait`: preview shows the label, release commits the output) and route
  keypad character keys through the existing literal `typeKey()`/`insert()`
  path so digits and symbols commit raw ASCII with no transliteration or
  Devanagari digit localization. Keep Delete and Action routed to existing
  `deleteKey()`/`returnKey()` behaviour; connect held `-`/`+`, phone `0`/`+` and
  datetime punctuation menus to existing `HeldMenu`/`onHeldChoice` handling;
  make keypad keys explicitly letter-free so `heldMenu()` while a keypad is
  active returns only keypad-model held choices (never `HeldKeys.letter`
  menus, including for `N`) and make `spaceKey()` insert a space without
  resetting a keypad to the letter page. Add/update unit tests for literal
  inputs including datetime, Pause/Wait labels/outputs and letter-free keypad
  keys, and verify `cd platforms/android && gradle testDebugUnitTest` passes.
- [ ] 2.3 Update `updateKeyboard()`/`updatePage()` so the active keypad rows are
  sent to the view and QWERTY-only logic (Shift/case updates, digit hints,
  letter hints, `showsNumberRow` extra row and symbol pages) is skipped while a
  keypad is active. Keep the existing literal-field bar state, emoji/paste/
  settings/suggestion guards and mode-switch blocking unchanged, and verify
  `cd platforms/android && gradle testDebugUnitTest` plus
  `cd platforms/android && gradle compileDebugKotlin`.
- [ ] 2.4 Ensure every keypad key passes its accessible description to `Key`
  (including phone letter hints, `Pause, comma`, `Wait, semicolon`,
  `Letter N`, `Phone symbols`, `Phone keypad`, `0, plus` and the existing
  Action label) so `KeyboardView` exposes only the current keypad page.
  Verify pure description tests and `cd platforms/android && gradle
  testDebugUnitTest` pass.
- [ ] 2.5 Route keypad page-toggle keys (`* #` and `123`) as non-character keys
  (for example `Key.Kind.IMMEDIATE` with explicit ids handled in `pressed()`)
  into the pure page-transition helper and `updateKeyboard()`/`show()`, never
  through `typeKey()`, clearing pressed/popup state and refreshing accessibility.
  Add tests for both transitions in the pure model and verify
  `cd platforms/android && gradle testDebugUnitTest` passes.

## 3. KeyboardView keypad rendering and geometry

- [ ] 3.1 Add an explicit keypad grid layout mode to
  `platforms/android/app/src/main/java/app/neptype/keyboard/ime/KeyboardView.kt`
  using the pure 4×4 grid bounds helper. Update `layoutKeys()` and `show()` so
  keypad rows use equal 4-column geometry, keep the existing QWERTY/symbol
  layout untouched, and update `onMeasure()` so keypads ignore the number-row
  extra height and keep the same keyboard/bar height. Make the keypad-mode
  setter call `requestLayout()` whenever the mode changes between text and
  keypad so height and the number row re-measure on both switches. Verify with
  the pure geometry tests and `cd platforms/android && gradle
  testDebugUnitTest`.
- [ ] 3.2 Render keypad keys with existing palette/styles, supporting secondary
  hint text for phone 2–9 letter groups, the phone `0` plus hint, punctuation
  displays and the page-toggle labels without clipping or overlap in narrow and
  compact layouts. Render `-` as a function key on all keypad pages. Verify via
  the geometry tests and a debug build
  (`cd platforms/android && gradle assembleDebug`).
- [ ] 3.3 Ensure keypad page/field switches clear pressed keys, active touches,
  popup preview and held-menu state, and keep geometric touch routing working:
  pass explicit null letters for keypad keys (including `N`) to
  `KeyDecoder`/`Key` so no letter prediction or letter held menus apply.
  Confirm Delete hold/slide, Space hold/slide cursor drag, haptics and key
  preview (showing visible labels such as `Pause`/`Wait`) still use existing
  paths. Verify `cd platforms/android && gradle testDebugUnitTest
  assembleDebug` passes.

## 4. Integration and manual checks

- [ ] 4.1 Run the full Android JVM test and debug-build checks from
  `platforms/android`: `gradle testDebugUnitTest assembleDebug`; verify all
  existing and new tests pass and the build succeeds.
- [ ] 4.2 (manual) On the emulator/phone, focus an Android number field such as
  the Outlook "Enter the number shown to sign in" field from issue #331, plus
  test fields for decimal, signed, number-password/PIN and date/time inputs.
  Verify the number keypad opens automatically, inserts ASCII digits/symbols,
  shows the correct contextual punctuation, performs the editor action, and has
  no suggestions, emoji, paste, typing-mode switch, settings or letter keys.
- [ ] 4.3 (manual) On a phone field (dialer or contact phone field), verify the
  phone keypad opens automatically, shows `ABC`–`WXYZ` hints, `0`/`+` and
  `-`/`+` held choices work, `* #` opens the phone symbols page, `123` returns,
  and `Pause`, `Wait`, `N` and the phone symbols insert their documented
  characters.
- [ ] 4.4 (manual) Check switching and edge cases: text ↔ number ↔ phone ↔
  datetime while the keyboard is visible, the app's typing pad, a terminal or
  `TYPE_NULL` field, rotation, narrow phone, tablet/compact and sideways layouts,
  enabled number-row setting (verify height re-measures correctly in both
  directions), prior text composition, and returning to a phone field. Verify
  no stale keys, layout, composition or menus remain and text fields keep their
  existing QWERTY behaviour.
- [ ] 4.5 (manual) Verify interaction and accessibility in a keypad: Delete tap,
  repeat and slide-select; Space hold/slide cursor movement staying on the page;
  holding `N` opens no accent/number menu and inserts only `N`; holding only
  documented keys shows their output choices; Pause/Wait preview shows the label
  and commits punctuation; haptics and key preview; TalkBack labels and
  traversal for digits, letter hints, Pause/Wait, page toggles and Action; and
  capture before/after screenshots on a small and a large screen for the
  implementation pull request.
