# Design

## Context

See `proposal.md` — Why and `specs/android-numeric-keypad/spec.md` for the
behaviour contract. Layout mockups are attached to the pull request
screenshots rather than stored in this change.

The Android keyboard lives in two main files:

- `NepTypeInputMethodService.kt` reads `EditorInfo.inputType` in
  `onStartInput()`, derives `literalField`, `rawKeyField` and `emojiAllowed`,
  builds the QWERTY/symbol pages once in `buildKeys()`, renders them through
  `updateKeyboard()`/`updatePage()`, and routes key presses through `pressed()`,
  `typeKey()` and `spaceKey()`.
- `KeyboardView.kt` draws generic `Key` rows, but `layoutKeys()` currently
  assumes the QWERTY shape: ten-column rows, special treatment for the last two
  rows, and `onMeasure()` adds an optional number-row height. It has no keypad
  layout mode.

Today every non-text field still displays the letter pages. `requiresLiteralInput()`
already marks `TYPE_CLASS_NUMBER`, `TYPE_CLASS_PHONE` and `TYPE_CLASS_DATETIME`
as literal, so they already bypass the engine, suggestions, emoji, paste,
settings and mode switching. The missing piece is the keypad layouts themselves
and their selection/rendering.

Constraints:

- Android frontend only; no engine, dictionary, network or iOS changes.
- All keypad fields are literal fields: ASCII output only, no transliteration,
  no Devanagari digits, no composing text.
- Preserve existing literal-field bar behaviour so the in-flight Android top-bar
  work (`android-keyboard-top-bar`) can change bar layout independently.
- JVM unit tests run with `returnDefaultValues = true` and no Robolectric.
  Pure Kotlin models and geometry can be tested directly; rendering, touch and
  TalkBack need manual/device verification.
- Keep the existing visual language: the same keyboard height, bar height,
  insets, gaps and key palette/styles as the letter keyboard.

## Prior art: how other Android keyboards do it

Research was done on 2026-12-22 from source and by observing Gboard on the local
Android 13 (API 33) Pixel 6 Pro emulator. Gboard is proprietary, so its
behaviour was observed rather than read from source.

### Android contract

Android tells the IME what kind of editor has focus through
`EditorInfo.inputType`. The class bits (`TYPE_MASK_CLASS`) are `TYPE_CLASS_TEXT`,
`TYPE_CLASS_NUMBER`, `TYPE_CLASS_PHONE` and `TYPE_CLASS_DATETIME`; number fields
also have `TYPE_NUMBER_FLAG_DECIMAL`/`_SIGNED` and normal/password variations,
and datetime fields have normal/date/time variations. The official guidance says
the IME should detect the input type and provide an appropriate interface; the
Latin IME reference screenshots show a number pad for numeric input
([Create an input method](https://developer.android.com/develop/ui/views/touch-and-input/creating-input-method),
[InputType](https://developer.android.com/reference/android/text/InputType)).

**Issue #331 field assumption:** the exact Outlook Web prompt in #331 could not
be reproduced without its signed-in state, so its live `inputType` is not
confirmed. On the API 33 emulator, Chrome/WebView reports
`TYPE_CLASS_NUMBER` for both `<input type=number>` and
`<input type=text inputmode=numeric>`, and `TYPE_CLASS_PHONE` for
`<input type=tel>` (checked with `dumpsys input_method`). This spec follows
`EditorInfo.inputType`; if the Outlook field reports `TYPE_CLASS_TEXT`, it
stays QWERTY and manual task 4.2 records that app misdeclaration.

### Gboard (observed on emulator)

Observed on Gboard `11.9.06.452014594-preload-arm64-v8a` with test pages in
Chrome (screenshots kept only in temporary local research files, not in the
repository):

- **Text field (`type=text`)**: normal QWERTY, suggestion strip/toolbar and all
  usual controls.
- **Number field (`type=number`, also `step=0.01` / decimal)**: automatic 4×4
  number pad, no suggestion controls, no ABC/emoji/language keys. Layout:
  - row 1: `1`, `2`, `3`, `-`
  - row 2: `4`, `5`, `6`, space
  - row 3: `7`, `8`, `9`, Delete
  - row 4: `,`, `0`, `.`, action (arrow/editor action)
  - `-` stands in the function-key colour; Delete is the delete key; the action
    key is the editor action key.
- **Phone field (`type=tel`)**: automatic 4×4 dialpad:
  - row 1: `1`, `2` (ABC), `3` (DEF), `-`
  - row 2: `4` (GHI), `5` (JKL), `6` (MNO), space
  - row 3: `7` (PQRS), `8` (TUV), `9` (WXYZ), Delete
  - row 4: `* #` (opens phone symbols), `0` with `+` hint, `.`, action
  - the `*#` key opens a second phone-symbols page:
    - row 1: `(`, `/`, `)`, `-`
    - row 2: `N`, `Pause`, `,`, space
    - row 3: `*`, `Wait`, `#`, Delete
    - row 4: `123`, `+`, `.`, action
- Numeric and phone fields do not show a route back to QWERTY letters; the key
  positions stay the same in portrait and are centred/fitted like the normal
  keyboard.
- Gboard's number pad for decimal and plain number fields was identical; it
  does not hide `-`, `,` or `.` based on the number flags in the observed HTML
  fields.

### Open-source keyboards

All the open-source keyboards reviewed separate the input-type decision from
the text alphabet layouts:

- **AOSP LatinIME** (`KeyboardLayoutSet.getKeyboardMode()`): maps
  `TYPE_CLASS_NUMBER` → `MODE_NUMBER`, `TYPE_CLASS_DATETIME` variation →
  `MODE_DATE`/`MODE_TIME`/`MODE_DATETIME`, `TYPE_CLASS_PHONE` → `MODE_PHONE`, and
  text variations to `EMAIL`/`URL`/`IM`/`TEXT`. `getKeyboard()` maps phone
  elements to `kbd_phone`/`kbd_phone_symbols`, and number/date/time/datetime
  to `kbd_number`. The layout XML files are `rows_number_normal.xml`,
  `rows_number_password.xml`, `rows_phone.xml` and `rows_phone_symbols.xml`.
  `rows_phone_symbols.xml` documents Pause as comma and Wait as semicolon.
  Its key placement differs from the chosen layout: AOSP keeps punctuation in
  row 2 and Space in row 4 column 3 in several files, while Gboard/HeliBoard
  have Space in row 2 column 4. Source:
  [KeyboardLayoutSet.java](https://android.googlesource.com/platform/packages/inputmethods/LatinIME/+/refs/heads/master/java/src/com/android/inputmethod/keyboard/KeyboardLayoutSet.java),
  [res/xml](https://android.googlesource.com/platform/packages/inputmethods/LatinIME/+/refs/heads/master/java/res/xml/).
- **HeliBoard**: `KeyboardLayoutSet.kt` has the same `KeyboardMode` mapping
  (`NUMBER`, `DATE`, `TIME`, `DATETIME`, `PHONE`, `EMAIL`, `URL`, `IM`, `TEXT`);
  `getKeyboard()` maps phone to `PHONE`/`PHONE_SYMBOLS` and number/datetime to
  `NUMBER`. `InputAttributes.java` turns off suggestions, autocorrect,
  auto-spaces and voice input for non-text classes. Its JSON layouts
  `assets/layouts/number/number.json`, `phone/phone.json` and
  `phone_symbols/phone_symbols.json` match Gboard's observed layouts, including
  date/time punctuation variants, phone letter popups/hints, `*#` and `123`
  symbol toggles, Pause/Wait and N. Number layouts hide emoji and language
  switch keys. Repository: <https://github.com/HeliBorg/HeliBoard>.
- **FUTO Keyboard**: its `KeyboardLayoutSet.kt` `getKeyboardMode(EditorInfo)`
  has the same class/variation switch (number → `MODE_NUMBER`, datetime →
  date/time/datetime, phone → `MODE_PHONE`, text → email/url/im/text) and its
  layout set overrides include `number`, `phone` and `phoneShifted` layouts.
  Repository: <https://github.com/futo-org/android-keyboard>.
- **FlorisBoard**: `ImeController.handleStartInputView()` sets the touch layer
  to `ImeLayerIds.Numpad` for `InputAttributes.Type.NUMBER` and `Telpad` for
  `Type.PHONE`; `InputAttributes` exposes decimal/signed flags and number
  password variation. Its `numeric/western_arabic.json` and
  `phone/telpad.json` use the same 4×4 arrangement (`1 2 3 - / 4 5 6 space /
  7 8 9 delete / , 0 . enter`), with `phone2` for the symbols page and
  telpad-specific letter handling in `TextKeyboardLayout`. Repository:
  <https://github.com/florisboard/florisboard>.
- **Unexpected Keyboard**: `EditorConfig.refresh(EditorInfo)` sets
  `numeric_layout = true` for `TYPE_CLASS_NUMBER`, `TYPE_CLASS_PHONE` and
  `TYPE_CLASS_DATETIME`; `Keyboard2.onStartInputView()` calls
  `refresh_special_layout()` to load a numeric/PIN layout. It has a
  `number_entry_layout` preference (PIN / Number / main layout), a `switch_text`
  key to return to the main layout, and `CandidatesView.should_show()` returns
  false for number fields. Repository:
  <https://github.com/Julow/Unexpected-Keyboard>.

### What we take from this research

- Detection is purely `EditorInfo.inputType` class/variation based; no
  per-app heuristics or guessing from field contents.
- The 4×4 Gboard/HeliBoard/FlorisBoard number and phone layouts are a de-facto
  Android convention and match the existing keyboard's goal that "keys sit
  where most Android keyboards put them". We adopt those positions, including
  the phone-symbols page, rather than inventing a new keypad. AOSP is used for
  the input-type mapping and the Pause/Wait/N outputs, not for exact key
  placement (AOSP's Space/punctuation position differs; see above).
- All reviewed keyboards keep suggestions/word logic off for non-text classes;
  NepType already has that literal-field guard, so keypads only add layout and
  key selection on top of it.

## Goals / Non-Goals

**Goals:**

- Open the right keypad automatically when a numeric, phone or datetime field
  gets focus, without changing text fields.
- Match Gboard/HeliBoard 4×4 key positions so users switching keyboards
  already know where digits, Delete, Space and the action key are.
- Keep the implementation small: a pure keypad model for input-type mapping,
  rows, outputs, descriptions and held choices, plus a simple 4-column grid
  mode in `KeyboardView`.
- Reuse all existing literal-field safeguards and key behaviours (action key,
  Delete repeat/slide, Space cursor drag, haptics, key preview, accessibility).

**Non-Goals:**

- No `TYPE_CLASS_TEXT` variation (including phone/postal number text fields) is
  treated as a keypad; apps that declare text stay on QWERTY.
- No separate 3-column number-password/PIN layout in this change (HeliBoard and
  FlorisBoard use the same 4×4 number pad for all number variations; AOSP's
  optional password layout is not adopted).
- No speech, emoji, clipboard paste, suggestions, toolbar or mode switching in
  keypads.
- No user-configurable keypad layout or option to force numeric layout in text
  fields.
- No iOS/Windows/macOS/Linux changes.

## Decisions

### D1. Input-type to keypad mapping

Add a pure Kotlin model (planned `Keypad.kt` in `app/neptype/keyboard/ime/`)
with a function equivalent to:

- `TYPE_CLASS_NUMBER` → number keypad, for normal, password, decimal and signed
  flags/variations.
- `TYPE_CLASS_DATETIME` → number keypad with a datetime variant:
  - `TYPE_DATETIME_VARIATION_DATE` → date punctuation
  - `TYPE_DATETIME_VARIATION_TIME` → time punctuation
  - `TYPE_DATETIME_VARIATION_NORMAL` or unknown → datetime punctuation
- `TYPE_CLASS_PHONE` → phone keypad.
- `TYPE_CLASS_TEXT`, `TYPE_NULL`, unknown classes and `inputType == 0` → no
  keypad (existing QWERTY/raw/special handling).

The decision uses only the class mask and datetime variation. Number decimal
and signed flags do not change the layout (matches Gboard observation and
HeliBoard/FlorisBoard). `TYPE_NUMBER_VARIATION_PASSWORD` keeps the same number
pad; the app masks the field, and no separate PIN layout is added.

`requiresLiteralInput()` already returns true for all non-text classes, so
`literalField` remains true for every keypad field. `rawKeyField` remains only
`TYPE_NULL`, and `romanPad` remains the app's text pad option. This means no
engine code is involved in a keypad key press.

Alternative considered: infer numeric intent from `hintLocales`, field hints or
package names. Rejected because Android provides `inputType` for this and
guessing risks switching text fields (names, search) to a number pad.

### D2. Keypad layouts (Gboard/HeliBoard positions)

All keypad pages are 4 columns by 4 rows. Key outputs are ASCII characters;
labels/hints can differ from the output.

**Number keypad**

| Row | Col 1 | Col 2 | Col 3 | Col 4 |
| --- | --- | --- | --- | --- |
| 1 | `1` | `2` | `3` | `-` (held: `+`) |
| 2 | `4` | `5` | `6` | Space |
| 3 | `7` | `8` | `9` | Delete |
| 4 | punct A | `0` | punct B | Action |

Punctuation by field variant:

- Normal number: A = `,`, B = `.`
- Date: A = `.`, B = `/`
- Time: A = `.` (held offers `AM` and `PM`), B = `:`
- Datetime: A = `.` (held offers `AM` and `PM`), B = `/` with `:` available
  as the held alternative on B (label shows `/ :` like HeliBoard); A's held
  order keeps `.` primary and B's keeps `/` primary.

**Phone keypad (main page)**

| Row | Col 1 | Col 2 | Col 3 | Col 4 |
| --- | --- | --- | --- | --- |
| 1 | `1` | `2` + `ABC` hint | `3` + `DEF` hint | `-` (held: `+`) |
| 2 | `4` + `GHI` | `5` + `JKL` | `6` + `MNO` | Space |
| 3 | `7` + `PQRS` | `8` + `TUV` | `9` + `WXYZ` | Delete |
| 4 | `* #` (opens phone symbols) | `0` with `+` hint (tap `0`, held chooses `+`) | `.` | Action |

Phone digit keys 2–9 insert their digit only; the letter group is a visual hint
(and part of the accessible description), not letters typed by tapping.

**Phone symbols page**

| Row | Col 1 | Col 2 | Col 3 | Col 4 |
| --- | --- | --- | --- | --- |
| 1 | `(` | `/` | `)` | `-` (held: `+`) |
| 2 | `N` | `Pause` (outputs `,`) | `,` | Space |
| 3 | `*` | `Wait` (outputs `;`) | `#` | Delete |
| 4 | `123` (back to phone) | `+` | `.` | Action |

Pause/Wait/N outputs follow AOSP/HeliBoard and the observed Gboard page. The
`*#` and `123` keys are page toggles, not character keys. `N` and the phone
symbols page are the documented phone-only exceptions to the otherwise
numeric-only keypad pages. Entering a phone field from another field or after
input ends starts on the main phone page; an app restarting input on the same
phone field (`onStartInputView(..., restarting=true)` with the kind still
phone) keeps the current phone page (main or symbols).

The action key is the existing action key object and uses existing
`updateActionKey()`/`returnKey()` behaviour (custom label, Done/Next/Search/Send/
Go/Previous icons and editor actions). Delete uses the existing delete icon and
behaviour. Space inserts U+0020. The number-row setting is ignored while a
keypad is active.

**Keyboard-switch escape:** on phones where the existing text keyboard shows
its own globe/next-keyboard key (same `systemSwitcher` and
`shouldOfferSwitchingToNextInputMethod()` rule as today), keypad pages replace
the Space key in row 2 column 4 with that existing `Key.Kind.SYSTEM` globe key
(including on the phone symbols page). Tapping switches input method; holding
opens the input-method picker. Where Android draws its own switcher, the Space
key stays and no duplicate globe appears. Settings remains unavailable in
literal fields, so this globe is the escape route when the system provides no
switcher; it is not an ABC/QWERTY letter page.

Alternative considered: a 3×4 numeric pad with a separate function column or
custom phone layout. Rejected because the 4×4 Gboard/HeliBoard/FlorisBoard
layout is already familiar and directly supported by the research. Unlike
Unexpected Keyboard, no `switch_text`/ABC letter-page escape key is added,
matching Gboard, AOSP and HeliBoard; the existing globe key keeps keyboard
switching available where needed, and changing fields returns to letter typing.

### D3. Keypad state and lifecycle

Store the current keypad kind (none/number/date/time/datetime/phone) and the
current keypad page (number page; phone main or phone symbols) separately from
the text `Page` enum. Derive the keypad kind from the current `EditorInfo`:

- In `onStartInput()` and on `onStartInputView()` (including when `EditorInfo`
  changes without a new view), update the keypad kind from `inputType`. Also
  record whether the field is number-password
  (`TYPE_CLASS_NUMBER | TYPE_NUMBER_VARIATION_PASSWORD`).
- On entering a keypad field (new field or switch from text), reset to the
  keypad's default page (number page; phone main).
- On switching back to a text field, reset to the existing text page behaviour
  (`Page.LETTERS` in `onStartInputView` as today).
- An input restart on the same phone field (`onStartInputView(..., restarting =
  true)` and the kind remains phone) keeps the current phone page, main or
  symbols. Any new field/input session (`restarting = false`) or kind change
  resets to the default page. Rotation rebuilds the view from `editorInfo` and
  keeps or resets by the same rule, clearing old keys and menus.
- Entering a literal/keypad field releases any text composition using the
  existing rules, so Roman text is never carried into a number field.
- Pressing Space in a keypad must not execute the text path's
  `if (page != Page.LETTERS) page = Page.LETTERS` reset; it stays on the current
  keypad page. Pressing `*#`/`123` switches only the phone pages; pressing other
  keys stays on the current page.

### D4. Key press routing and output vs label

The keypad model describes each key with: stable id, display label, optional
secondary hint, output text (for character keys), description, kind
(character/function/delete/space/action/page), style and optional held choices.

Add an optional output/value field to `Key` (or route keypad character keys by
their model output) so labels such as `Pause` and `Wait` can display English
words while inserting `,` and `;`. All keypad character keys go through the
existing literal `typeKey()`/`insert()` path:

- `literalField` is true, so `typeKey()` forgets composition and calls
  `insert(value)` (no engine, no Devanagari digit localization, no automatic
  space, no full-stop engine).
- Digits always use ASCII `0`–`9` even in Nepali/All Nepali mode.
- Delete uses existing `deleteKey()`/repeat/slide handling; Action uses
  `returnKey()`; Space uses `spaceKey()` with the page-reset exception above.
- Page-toggle keys (`* #` and `123`) are non-character keys: planned
  `Key.Kind.IMMEDIATE` with explicit stable ids (for example `phone-symbols`
  and `phone-back`) handled in `pressed()` to call the pure transition helper
  and `updateKeyboard()`/`show()`, never `typeKey()`.
- Held choices for `-`/`+`, phone `0`/`+`, datetime `/`/`:` and time/datetime
  `.`/`AM`/`PM` reuse `HeldMenu`/`HeldKeys` and `onHeldChoice()`; tapping still
  inserts the primary character. Time/datetime `.` opens
  `HeldMenu([".", "AM", "PM"], primary = ".")`, so holding and selecting
  `AM`/`PM` inserts those literal strings through the normal literal path.
  Held choice labels are the output characters (`+`, `:`, `AM`, `PM`).
- Number-password fields (`TYPE_NUMBER_VARIATION_PASSWORD`) suppress the
  enlarged pressed-key preview even when `KeyPreview.enabled` is on; haptics,
  key input and Delete behave as usual. Other keypad fields follow the existing
  `KeyPreview` setting.
- Keypad pages that need a keyboard-switch escape include the existing globe
  key (`Key.Kind.SYSTEM`, id `globe`, description `Next keyboard`) in the
  Space slot when the text keyboard would show it; existing tap/long-press
  routing handles switching and the picker.
- Keypad keys are explicitly letter-free. Do not infer a letter from a
  single-character label: `Key.letter` currently derives from the label, which
  would make phone-symbol `N` a letter `n`. `Key` must allow an explicit null
  letter (or keypad branch), so `heldMenu()` while a keypad is active returns
  only the keypad model's held choices and never `HeldKeys.letter` accent/digit
  menus. Holding `N` or any other keypad character without a documented held
  choice inserts nothing extra.
- The pressed-key preview shows the visible key label (`Pause`, `Wait`, `N`),
  while release commits the output value (`,`/`;`/`N`). Leaving the key or
  cancelling cancels the input as with other character keys.

### D5. View geometry and drawing

`KeyboardView` gets an explicit keypad/grid layout mode instead of inferring
row shape from `rows.size`:

- A pure geometry helper computes 4-column × 4-row equal-size key bounds from
  the available grid width/height, using the existing side inset, gaps,
  top/bottom inset and row spacing. It returns plain Kotlin bounds so JVM tests
  can assert equal widths/heights, containment, no overlap and consistent
  Delete/Action slots at narrow, compact and sideways sizes.
- `layoutKeys()` uses that grid when the keypad mode is active; otherwise the
  existing QWERTY/symbol layout logic is unchanged.
- `onMeasure()` keeps the same total keyboard height (bar plus four key rows)
  and ignores `showsNumberRow` while a keypad is active, so enabling the number
  row does not add an extra row or height in keypads.
- `KeyboardView` exposes a keypad-mode setter/state (or equivalent) that calls
  `requestLayout()` whenever the mode changes between text and keypad, so
  `onMeasure()` re-measures height with or without the number-row preference;
  switching back to text restores the number row and the taller height.
- The existing literal-field bar stays exactly as it is: non-interactive
  literal presentation with no suggestions, paste chip, emoji, settings, mode
  switch or candidate overflow. No keypad-specific bar controls are added.
- Key drawing uses the existing `Key.Style` palette: digits/symbols as normal
  keys, minus/space/Delete as function keys (with existing icons/delete style),
  Action as the action key, and page toggles with the existing page/function
  key style. Phone letter hints reuse/extend the existing small-label drawing
  (`Key.hint`/secondary label) so they fit on narrow phones. A globe key in the
  Space slot draws with the existing globe icon/`Key.Kind.SYSTEM`.
- The key-preview popup is gated by both `KeyPreview.enabled` and the
  number-password suppression flag, so PIN digits never appear enlarged while
  normal keypads keep the user's preview setting.
- Page toggles and field switches call `show()` with a new key set; existing
  `show()` clears pressed/non-visible keys and active touches. Popup/hold menu
  state must also be cleared so no old key or menu remains tappable.
- `KeyDecoder` receives an explicit null letter for every keypad key
  (including one-character labels such as `N`), never inferring a letter from
  the label, so hit testing is geometric with no prediction lift. Delete swipe,
  Space hold/slide cursor drag, key preview and haptic feedback continue to
  work through the existing `Key.Kind` paths.

### D6. Accessibility

`KeyboardView.nodes()` already exposes every key as a virtual button from
`Key.description`; keypad keys set explicit descriptions:

- digits: `1` … `0`; phone digit 2–9: `2, ABC`, etc.
- punctuation: `Comma`, `Decimal point`/`Full stop` (use a consistent keypad
  description), `Minus`, `Plus`, `Slash`, `Colon`, `Open parenthesis`,
  `Close parenthesis`, `Asterisk`, `Hash`.
- `Pause` → `Pause, comma`; `Wait` → `Wait, semicolon`; `N` → `Letter N`.
- `* #` → `Phone symbols`; `123` → `Phone keypad`; `0` on phone → `0, plus`;
  Space → `Space`; Delete → `Delete`; Action uses the existing editor-action
  description/label and updates when `EditorInfo` changes. A globe key replacing
  Space uses the existing `Next keyboard` description; its tap/long-press
  action is unchanged.
- `held choices` remain available through the existing held-menu interaction;
  choices expose their output characters (`+`, `:`, `AM`, `PM`), while the
  pressed-key preview shows the visible key label (`Pause`, `Wait`, `N`) and
  release commits the output value. Number-password fields show no pressed-key
  preview popup.

Virtual nodes are rebuilt from the current keypad keys, so bounds/labels update
immediately on page toggles and field switches; no hidden QWERTY keys or bar
controls are exposed in keypads.

### D7. Test seams

Keep keypad definitions, input-type mapping, held choices, page transitions
and grid geometry in pure Kotlin (no Android views), with small pure functions
for:

- `keypadForInputType(inputType)` (including datetime variation and
  number-password detection)
- keypad page rows/keys/labels/hints/outputs/descriptions, including the optional
  globe key in the Space slot
- held choices for a key id (including `AM`/`PM`)
- page transition for `*#`, `123`, field entry/reset and same-field restart
- number-password preview suppression with `KeyPreview` on/off
- 4×4 grid bounds from width/height/insets/gaps

JVM tests in `platforms/android/app/src/test/java/app/neptype/keyboard/ime/`
cover these plus existing `KeyboardLogicTest` literal/action expectations.
View rendering, real touch/talkback and real apps remain manual checks.

## Risks / Trade-offs

- [KeyboardView's current layout math is QWERTY-specific; a 4×4 grid could
  misplace keys or break Delete/Space/action slots] → keep grid math in a pure
  helper with explicit bounds tests for narrow/compact/sideways sizes and check
  on emulator/phone.
- [Space key currently resets text `page` to `LETTERS`] → explicitly branch
  keypad page handling in `spaceKey()` and test "Space stays on keypad page" on
  device/test app; never reuse QWERTY page reset for keypads.
- [Field switches can leave stale keys/composition/menus] → derive layout from
  `EditorInfo` on every start/view, reset page on field entry, clear pressed/
  popup/held state in `show()`, and test switching number ↔ text ↔ phone on
  emulator.
- [Phone symbols `N` has a one-letter label; existing `Key.letter`/`KeyDecoder`/
  `heldMenu()` would treat it as letter `n`] → make keypad keys explicitly
  letter-free, return only keypad-model held choices while a keypad is active,
  and test holding `N` plus geometric hit testing.
- [Switching text ↔ keypad with the number-row preference on may not re-run
  `onMeasure()`] → make the keypad-mode setter call `requestLayout()` and test
  that height and the number row follow the setting in both directions.
- [A keypad with no Settings and no globe key could trap users on phones
  without a system switcher] → replace Space with the existing globe key under
  the same rule as the text keyboard and verify tap/hold switching on device.
- [Enlarged key preview could expose PIN digits] → suppress preview in
  number-password fields while keeping haptics/input, and test both password
  and normal number fields.
- [Phone symbols Pause/Wait/N are niche and some apps may interpret punctuation
  differently] → follow AOSP/HeliBoard/Gboard outputs (`,`/`;`/`N`) through
  normal literal `commitText`; verify dialer, contacts and a phone-text field
  manually. No key-event workaround is added in this change.
- [Apps sometimes misdeclare numeric fields as text or vice versa] → honor
  `EditorInfo.inputType` strictly; document that misdeclared text fields stay
  QWERTY. Do not add heuristics that could break search/name fields.
- [Gboard's numeric layout is closed-source; observed page could vary by
  locale/version] → the chosen layouts match observed Gboard behavior and
  HeliBoard/FlorisBoard source (AOSP key placement differs); keep layout
  definitions isolated in one model so later adjustments are local.
- [Pending top-bar change (`android-keyboard-top-bar`) may alter bar state] →
  this change leaves literal-field bar state/controls untouched and only swaps
  key rows; keep the service/view boundary compatible.

## Migration Plan

No data migration or settings migration. The change is layout/behaviour only:
deploy with the Android app update; no engine/dictionary pack changes. Rollback
is reverting the Android frontend change.

## Open Questions

None that change the behaviour contract or task breakdown.
