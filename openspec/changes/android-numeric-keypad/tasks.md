# Tasks

## 1. Pure keypad model

- [x] 1.1 Add a pure Kotlin keypad model under
  `platforms/android/app/src/main/java/app/neptype/keyboard/ime/Keypad.kt`
  with keypad kinds/pages, key descriptors (id, label, optional hint, output
  text, description, kind, style and optional held choices) and
  `keypadForInputType(inputType)`. Map `TYPE_CLASS_NUMBER` (normal, password,
  decimal, signed) and all `TYPE_CLASS_DATETIME` variations to the number
  keypad, `TYPE_CLASS_PHONE` to the phone keypad, and text/`TYPE_NULL`/unknown
  classes to no keypad. Expose number-password detection and a pure
  preview-suppression helper combining the field with the key-preview setting.
  Add JVM tests for every class, variation and flag, number-password preview
  suppression, and normal preview behavior, and verify
  `cd platforms/android && gradle testDebugUnitTest` passes.
- [x] 1.2 Define the number keypad rows and contextual datetime punctuation in
  the pure model: `1 2 3 -`, `4 5 6 Space`, `7 8 9 Delete`, punctuation/`0`/
  punctuation/Action; normal `, .`, date `. /`, time `. :` with held `AM`/`PM`
  on `.`, datetime `.` (held `AM`/`PM`) and a `/ :` key that inserts `/` with
  `:` on hold. Include ASCII outputs, descriptions and held `-`/`+` choice. Add
  JVM tests asserting exact rows, labels, outputs, descriptions and all four
  punctuation variants plus AM/PM held choices, and verify
  `cd platforms/android && gradle testDebugUnitTest` passes.
- [x] 1.3 Define the phone keypad main page (`1 2 3 -`, `4 5 6 Space`,
  `7 8 9 Delete`, `* #`, `0 +`, `.`, Action with 2–9 letter hints) and the phone
  symbols page (`( / ) -`, `N Pause , Space`, `* Wait # Delete`, `123 + .`,
  Action) in the pure model, including outputs `Pause` → `,`, `Wait` → `;`,
  `N` → `N`, and held `+` choices for `0` and `-`; mark `* #` and `123` as
  non-character page toggles with stable ids and make keypad `N` explicitly
  letter-free (no letter hold menu). Add JVM tests for both pages, letter hints,
  output-vs-label separation, page-toggle kinds and held choices, and verify
  `cd platforms/android && gradle testDebugUnitTest` passes.
- [x] 1.4 Add pure keypad page-transition/reset helpers (default number page;
  phone main; `* #` → phone symbols; `123` → phone main; reset when entering a
  phone field from another field or after input ends; keep the current phone
  page when `restarting=true` on the same phone field) and tests covering each
  transition, same-field restart and reset; verify
  `cd platforms/android && gradle testDebugUnitTest` passes.
- [x] 1.5 Add a pure 4-column × 4-row grid-bounds helper using plain Kotlin
  coordinates and the existing side inset/gap/row-spacing metrics. Add JVM tests
  that all 16 keys have equal width/height, stay inside the grid, do not
  overlap and keep Delete at row 3 column 4 and Action at row 4 column 4 for
  narrow, compact, portrait, sideways and tablet grid sizes; verify
  `cd platforms/android && gradle testDebugUnitTest` passes.
- [x] 1.6 Add pure globe-slot row building: when the text keyboard would show
  its own globe/next-keyboard key, keypad page builders replace row 2 column 4
  Space with the existing `Key.Kind.SYSTEM` globe key (id/description matching
  the text keyboard, including phone symbols) and leave Space when Android
  provides its own switcher. Add JVM tests for globe shown/hidden on number,
  phone and phone-symbols pages and verify
  `cd platforms/android && gradle testDebugUnitTest` passes.

## 2. Service selection and key handling

- [x] 2.1 Wire the keypad kind and current keypad page into
  `NepTypeInputMethodService.onStartInput()` and `onStartInputView()` from the
  latest `EditorInfo.inputType`, including number-password detection and the
  existing globe-shown rule (`!systemSwitcher && Build.VERSION.SDK_INT >= 28 &&
  shouldOfferSwitchingToNextInputMethod()`). Reset to the default page when
  entering a keypad field or starting a new input session; keep the current
  phone page when `restarting=true` on the same phone field; preserve existing
  text-page reset when returning to text. Release text composition when
  entering a literal/keypad field and ignore QWERTY page state while a keypad
  is active. Verify with the pure state tests and
  `cd platforms/android && gradle testDebugUnitTest`.
- [x] 2.2 Support a key output separate from its visible label (needed for
  `Pause`/`Wait`: preview shows the label, release commits the output) and route
  keypad character keys through the existing literal `typeKey()`/`insert()`
  path so digits and symbols commit raw ASCII with no transliteration or
  Devanagari digit localization. Keep Delete and Action routed to existing
  `deleteKey()`/`returnKey()` behaviour; connect held `-`/`+`, phone `0`/`+`,
  datetime `/`/`:` and time/datetime `.`/`AM`/`PM` menus to existing
  `HeldMenu`/`onHeldChoice` handling; make keypad keys explicitly letter-free
  so `heldMenu()` while a keypad is active returns only keypad-model held
  choices (never `HeldKeys.letter` menus, including for `N`) and make
  `spaceKey()` insert a space without resetting a keypad to the letter page.
  Add/update unit tests for literal inputs including datetime, Pause/Wait
  labels/outputs, AM/PM held choices and letter-free keypad keys, and verify
  `cd platforms/android && gradle testDebugUnitTest` passes.
- [x] 2.3 Update `updateKeyboard()`/`updatePage()` so the active keypad rows are
  sent to the view (including the globe-in-Space slot when required) and
  QWERTY-only logic (Shift/case updates, digit hints, letter hints,
  `showsNumberRow` extra row and symbol pages) is skipped while a keypad is
  active; pass the number-password preview suppression flag to the view. Keep
  the existing literal-field bar state, emoji/paste/settings/suggestion guards
  and mode-switch blocking unchanged, and verify
  `cd platforms/android && gradle testDebugUnitTest` plus
  `cd platforms/android && gradle compileDebugKotlin`.
- [x] 2.4 Ensure every keypad key passes its accessible description to `Key`
  (including phone letter hints, `Pause, comma`, `Wait, semicolon`,
  `Letter N`, `Phone symbols`, `Phone keypad`, `0, plus`, `Next keyboard` for
  the globe key and the existing Action label) so `KeyboardView` exposes only
  the current keypad page. Verify pure description tests and
  `cd platforms/android && gradle testDebugUnitTest` pass.
- [x] 2.5 Route keypad page-toggle keys (`* #` and `123`) as non-character keys
  (for example `Key.Kind.IMMEDIATE` with explicit ids handled in `pressed()`)
  into the pure page-transition helper and `updateKeyboard()`/`show()`, never
  through `typeKey()`, clearing pressed/popup state and refreshing accessibility.
  Reuse existing globe key tap/long-press routing (`globe`/`onGlobeHold`) when it
  replaces Space. Add tests for both transitions and globe routing in the pure
  model and verify `cd platforms/android && gradle testDebugUnitTest` passes.

## 3. KeyboardView keypad rendering and geometry

- [x] 3.1 Add an explicit keypad grid layout mode to
  `platforms/android/app/src/main/java/app/neptype/keyboard/ime/KeyboardView.kt`
  using the pure 4×4 grid bounds helper. Update `layoutKeys()` and `show()` so
  keypad rows use equal 4-column geometry, keep the existing QWERTY/symbol
  layout untouched, and update `onMeasure()` so keypads ignore the number-row
  extra height and keep the same keyboard/bar height. Make the keypad-mode
  setter call `requestLayout()` whenever the mode changes between text and
  keypad so height and the number row re-measure on both switches. Verify with
  the pure geometry tests and `cd platforms/android && gradle
  testDebugUnitTest`.
- [x] 3.2 Render keypad keys with existing palette/styles, supporting secondary
  hint text for phone 2–9 letter groups, the phone `0` plus hint, punctuation
  displays, the existing globe icon in the Space slot when enabled, and the
  page-toggle labels without clipping or overlap in narrow and compact layouts.
  Render `-` as a function key on all keypad pages. Verify via the geometry
  tests and a debug build (`cd platforms/android && gradle assembleDebug`).
- [x] 3.3 Gate the key-preview popup with both `KeyPreview.enabled` and the
  number-password suppression flag so PIN digits never show an enlarged popup
  while normal keypads keep preview. Ensure keypad page/field switches clear
  pressed keys, active touches, popup preview and held-menu state, and keep
  geometric touch routing working: pass explicit null letters for keypad keys
  (including `N`) to `KeyDecoder`/`Key` so no letter prediction or letter held
  menus apply. Confirm Delete hold/slide, Space hold/slide cursor drag, globe
  tap/hold picker, haptics and key preview (visible labels such as
  `Pause`/`Wait`) still use existing paths. Verify
  `cd platforms/android && gradle testDebugUnitTest assembleDebug` passes.

## 4. Integration and manual checks

- [x] 4.1 Run the full Android JVM test and debug-build checks from
  `platforms/android`: `gradle testDebugUnitTest assembleDebug`; verify all
  existing and new tests pass and the build succeeds.
- [ ] 4.2 (manual) On the emulator/phone, focus an Android number field such as
  the Outlook "Enter the number shown to sign in" field from issue #331, plus
  test fields for decimal, signed, number-password/PIN and date/time inputs.
  Confirm the Outlook field's reported input class (for example with
  `dumpsys input_method`); if it reports `TYPE_CLASS_TEXT`, record it as an app
  misdeclaration. (The authenticated Outlook field was not available on the S22
  test phone, so its class remains to be recorded when it can be reproduced.) Verify the number keypad opens automatically, inserts ASCII
  digits/symbols, shows the correct contextual punctuation, offers AM/PM when
  holding `.` on time/datetime fields, performs the editor action, suppresses
  the enlarged digit preview in number-password fields (but not normal number
  fields), and has no suggestions, emoji, paste, typing-mode switch, settings
  or QWERTY letter-page escape.
- [ ] 4.3 (manual) On a phone field (dialer or contact phone field), verify the
  phone keypad opens automatically, shows `ABC`–`WXYZ` hints, `0`/`+` and
  `-`/`+` held choices work, `* #` opens the phone symbols page, `123` returns,
  `Pause`, `Wait`, `N` and the phone symbols insert their documented
  characters, and an input restart on the same phone field keeps the symbols
  page while switching fields/input sessions resets it.
- [ ] 4.4 (manual) Check switching and edge cases: text ↔ number ↔ phone ↔
  datetime while the keyboard is visible, the app's typing pad, a terminal or
  `TYPE_NULL` field, rotation, narrow phone, tablet/compact and sideways layouts,
  enabled number-row setting (verify height re-measures correctly in both
  directions), prior text composition, and returning to a phone field. On a
  phone/emulator where the text keyboard shows its own globe key, verify the
  globe replaces Space on keypad pages (including phone symbols), switches
  input method on tap and opens the picker on hold; where Android provides its
  own switcher, verify Space stays. Verify no stale keys, layout, composition or
  menus remain and text fields keep their existing QWERTY behaviour.
- [ ] 4.5 (manual) Verify interaction and accessibility in a keypad: Delete tap,
  repeat and slide-select; Space/globe hold and slide behavior; holding `N`
  opens no accent/number menu and inserts only `N`; holding only documented keys
  shows their output choices (including `AM`/`PM` on time/datetime `.`);
  Pause/Wait preview shows the label and commits punctuation; number-password
  fields show no enlarged digit preview; haptics and key preview; TalkBack
  labels and traversal for digits, letter hints, Pause/Wait, page toggles, globe
  and Action; and capture before/after screenshots on a small and a large screen
  for the implementation pull request.
