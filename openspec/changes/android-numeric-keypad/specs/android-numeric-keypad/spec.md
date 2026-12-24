# Spec Delta

## Purpose

Defines how the Android keyboard automatically chooses and behaves as a numeric,
phone or date/time keypad for the focused input field, while keeping text fields
and literal-field protections unchanged.

## ADDED Requirements

### Requirement: Automatic keypad selection by input type

On input start, the Android keyboard SHALL select a keypad from
`EditorInfo.inputType`: `TYPE_CLASS_NUMBER` (normal, password, decimal or
signed) and `TYPE_CLASS_DATETIME` SHALL use the number keypad;
`TYPE_CLASS_PHONE` SHALL use the phone keypad. `TYPE_CLASS_TEXT`, `TYPE_NULL`,
unknown classes and `inputType` 0 SHALL keep the existing text/raw layout.
Selection SHALL re-evaluate whenever focus or `EditorInfo` changes without
recreating the keyboard or requiring a setting change.

#### Scenario: Number field opens the number keypad automatically

- **WHEN** the user focuses an Android field with `TYPE_CLASS_NUMBER`, such as the Outlook "Enter the number shown to sign in" field in issue #331
- **THEN** the number keypad opens without the user tapping a numbers key

#### Scenario: All number variations use the number keypad

- **WHEN** a field uses `TYPE_NUMBER_VARIATION_NORMAL`, `TYPE_NUMBER_VARIATION_PASSWORD`, `TYPE_NUMBER_FLAG_DECIMAL`, `TYPE_NUMBER_FLAG_SIGNED`, or both flags
- **THEN** the number keypad is shown

#### Scenario: Phone field opens the phone keypad

- **WHEN** the user focuses a field with `TYPE_CLASS_PHONE`
- **THEN** the phone keypad opens with dialer letter hints and the phone symbols toggle

#### Scenario: Datetime fields use the number keypad

- **WHEN** the user focuses a field with `TYPE_CLASS_DATETIME` and a date, time or normal variation
- **THEN** the number keypad opens with that field's date/time punctuation

#### Scenario: Text and other fields keep the text keyboard

- **WHEN** the user focuses a normal text, password, email or URL field, the app's Nepali typing-pad field (`app.neptype.romanInput`), or a field with `TYPE_NULL` or an unknown input class
- **THEN** the existing text keyboard, raw-key field behaviour or app typing-pad behaviour is shown unchanged

#### Scenario: Switching fields updates the keyboard immediately

- **WHEN** focus moves between a text field, a number field and a phone field while the keyboard is visible
- **THEN** the keyboard switches immediately to the layout for the new field's input type, resets to that layout's default page and leaves no old page, composition or menu active

### Requirement: Number keypad layout

The number keypad SHALL be a 4-column by 4-row grid matching the Gboard/HeliBoard positions: row 1 `1 2 3 -`, row 2 `4 5 6 Space`, row 3 `7 8 9 Delete`, and row 4 punctuation A, `0`, punctuation B, Action. Digit taps SHALL insert ASCII digits 0–9, and punctuation taps SHALL insert their ASCII characters. Keys SHALL NOT transliterate, compose text or emit Devanagari digits in any typing mode.

#### Scenario: Normal number keypad rows

- **WHEN** a normal number field is focused
- **THEN** the keypad shows `1 2 3 -` on row 1, `4 5 6 Space` on row 2, `7 8 9 Delete` on row 3, and `, 0 . Action` on row 4

#### Scenario: Digits and punctuation insert ASCII in every typing mode

- **WHEN** a digit or punctuation key is tapped in a number field while the saved typing mode is Nepali, Nepali + EN or English
- **THEN** the ASCII digit or punctuation character is committed directly to the field, with no transliteration, composing text or Devanagari digit conversion

#### Scenario: Space stays on the number keypad

- **WHEN** the user taps Space on the number keypad
- **THEN** a space is inserted and the number keypad remains the active layout

### Requirement: Contextual datetime punctuation

The number keypad SHALL show field-appropriate punctuation in its two punctuation slots: normal number fields `,` and `.`; date fields `.` and `/`; time fields `.` and `:` with `AM`/`PM` offered when holding `.`; datetime fields `.` (holding offers `AM`/`PM`) and a `/ :` key that inserts `/` and offers `:` on hold. All other rows SHALL stay the same as the number keypad.

#### Scenario: Normal number punctuation

- **WHEN** a `TYPE_CLASS_NUMBER` field is focused
- **THEN** the bottom punctuation keys are `,` and `.`

#### Scenario: Date punctuation

- **WHEN** a `TYPE_CLASS_DATETIME` field with `TYPE_DATETIME_VARIATION_DATE` is focused
- **THEN** the bottom punctuation keys are `.` and `/`

#### Scenario: Time punctuation

- **WHEN** a `TYPE_CLASS_DATETIME` field with `TYPE_DATETIME_VARIATION_TIME` is focused
- **THEN** the bottom punctuation keys are `.` and `:`, and holding `.` offers `AM` and `PM`

#### Scenario: Time period choices

- **WHEN** a time or normal datetime field is focused and the user holds the `.` key
- **THEN** a held menu offers `.`, `AM` and `PM`, tapping or holding without choosing inserts `.`, and choosing `AM` or `PM` inserts that literal text

#### Scenario: Datetime punctuation with colon on hold

- **WHEN** a `TYPE_CLASS_DATETIME` field with normal variation is focused
- **THEN** the bottom punctuation keys are `.` (holding offers `AM`/`PM`) and a `/ :` key that inserts `/` on tap and offers `:` when held

### Requirement: Phone dialpad layout

The phone keypad SHALL be a 4-column by 4-row grid: row 1 `1 2 3 -`, row 2 `4 5 6 Space`, row 3 `7 8 9 Delete`, row 4 `* #`, `0` with `+` hint, `.`, Action. Digits 2–9 SHALL show dialer letter hints `ABC`–`WXYZ` but insert only their digit. Tapping `* #` SHALL open the phone symbols page; `0` inserts `0` with `+` on hold; `-` inserts `-` with `+` on hold.

#### Scenario: Phone keypad rows and letter hints

- **WHEN** a phone field is focused
- **THEN** the keypad shows digits `1`–`9`, `-`, Space and Delete in the number-keypad positions, `* #` on row 4 column 1, `0` with a `+` hint on row 4 column 2, `.` on row 4 column 3 and Action on row 4 column 4, with `ABC` on `2` through `WXYZ` on `9`

#### Scenario: Phone digit taps insert digits, not letters

- **WHEN** the user taps key `2` with the `ABC` hint on the phone keypad
- **THEN** only the digit `2` is committed

#### Scenario: Phone zero and minus held choices

- **WHEN** the user holds the phone `0` key or a keypad `-` key
- **THEN** a held menu offers `+` while the normal tap still inserts `0` or `-` respectively

#### Scenario: Phone symbols toggle opens the symbols page

- **WHEN** the user taps `* #` on the phone keypad
- **THEN** the phone symbols page is shown

### Requirement: Phone symbols page

The phone symbols page SHALL be a 4×4 grid: row 1 `( / ) -`, row 2 `N Pause , Space`, row 3 `* Wait # Delete`, row 4 `123 + . Action`. It SHALL insert `N`, comma for Pause, semicolon for Wait and the shown symbols; Delete, Space and Action SHALL behave as on the phone keypad. `123` SHALL return to the phone keypad. Entering a phone field from another field or after input ends SHALL start on the main keypad; an app input restart on the same phone field SHALL keep the current phone page.

#### Scenario: Phone symbols layout and outputs

- **WHEN** the phone symbols page is shown
- **THEN** it shows the four rows above, Pause inserts `,`, Wait inserts `;`, `N` inserts `N`, and `*`, `#`, `+`, `.`, parentheses, `/`, `-` and `,` insert their shown characters

#### Scenario: Returning to the phone keypad

- **WHEN** the user taps `123` on the phone symbols page
- **THEN** the main phone keypad is shown

#### Scenario: Re-entering a phone field resets the page

- **WHEN** the user leaves the phone symbols page, focuses another field, and later focuses a phone field again
- **THEN** the main phone keypad is shown rather than the previously open symbols page

#### Scenario: Same-field input restart keeps the symbols page

- **WHEN** the phone symbols page is open and the app restarts input on the same phone field while the keyboard stays in that field
- **THEN** the phone symbols page remains open instead of jumping back to the main phone keypad

### Requirement: Literal keypad protections and bar

Keypad fields SHALL keep the existing literal-field protections: no transliteration, Devanagari digits, composing text, suggestions, emoji, clipboard paste offer, typing-mode switch, settings, overflow or candidate panel. The existing non-interactive literal bar SHALL remain unchanged, and the number-row preference SHALL NOT add a row or increase keyboard height while a keypad is active.

#### Scenario: Keypad disables transliteration and extra controls

- **WHEN** a number, phone or datetime field is focused in any typing mode
- **THEN** typing keys inserts raw ASCII characters, no composing text or suggestions appear, and emoji, paste, typing-mode switching and settings controls are unavailable

#### Scenario: Literal bar is unchanged

- **WHEN** a keypad field is focused
- **THEN** the keyboard bar shows the same non-interactive literal-field presentation as other literal fields, with no keypad-specific controls

#### Scenario: Number-row preference does not add a keypad row

- **WHEN** the user's number-row setting is on and a keypad field is focused
- **THEN** the keypad remains four rows high without an extra number row or increased keyboard height, the keyboard re-measures height when switching between text and keypad fields, and the number row returns when a text field is focused

#### Scenario: Leaving composed text does not write into a keypad field

- **WHEN** text is being composed in a text field and focus moves to a keypad field
- **THEN** the previous composition is released under the existing literal-field rules and no Roman or Devanagari text is inserted into the keypad field

### Requirement: Keypad keys are letter-free

Keypad keys SHALL NOT act as letter keys: the phone-symbol `N` key SHALL insert `N` without letter-accent or number hold menus, keypad touch selection SHALL use keypad bounds rather than letter prediction, and only documented keypad hold choices (`-`/`0` for `+`, datetime `/` for `:`, time/datetime `.` for `AM`/`PM`) SHALL open a held menu.

#### Scenario: Holding N does not open a letter menu

- **WHEN** the user taps or holds the `N` key on the phone symbols page
- **THEN** tapping inserts `N`, holding opens no accent or number choices and inserts no other character

#### Scenario: Keypad touch selection is geometric

- **WHEN** a touch lands near the edge of a keypad key such as `N` or a digit
- **THEN** the nearest keypad key is selected from its keypad bounds without letter-prediction shifting

#### Scenario: Only documented keypad hold choices open menus

- **WHEN** the user holds any keypad character other than `-`, phone `0`, datetime `/`, time/datetime `.` or other documented keypad hold keys
- **THEN** no held menu opens

### Requirement: Number-password keypad hides key preview

Number-password fields (`TYPE_CLASS_NUMBER` with `TYPE_NUMBER_VARIATION_PASSWORD`) SHALL suppress the enlarged pressed-key preview even when the key-preview preference is on. Taps, Delete, Space and haptics SHALL work unchanged; other keypad fields SHALL keep following the existing key-preview preference.

#### Scenario: PIN field shows no enlarged digit preview

- **WHEN** a number-password field is focused with key preview enabled and the user presses a digit
- **THEN** the digit is entered, haptics behave as usual, and no enlarged digit popup is shown

#### Scenario: Non-password keypads keep key preview

- **WHEN** a normal number, phone or datetime keypad is focused with key preview enabled and the user presses a key
- **THEN** the existing enlarged key preview is shown

#### Scenario: Key preview preference off stays off

- **WHEN** the key-preview preference is off and any keypad key is pressed
- **THEN** no enlarged key preview is shown

### Requirement: Keyboard switch escape from keypads

Keypad pages SHALL keep a keyboard-switch escape when Android does not provide its own switcher. When the existing text keyboard would show its globe key, the keypad SHALL show that globe/next-keyboard key in the Space slot (tapping switches input method; holding opens the picker); when Android provides a switcher, Space stays. Settings SHALL remain unavailable in literal fields.

#### Scenario: Globe replaces Space when no system switcher exists

- **WHEN** the text keyboard would show its own globe key and a keypad page is focused
- **THEN** row 2 column 4 shows the existing globe/next-keyboard key instead of Space, tapping switches input method, holding opens the input-method picker, and its accessible name is `Next keyboard`

#### Scenario: System switcher present keeps Space

- **WHEN** Android draws its own input-method switcher and a keypad page is focused
- **THEN** row 2 column 4 shows Space and no duplicate globe key appears

#### Scenario: Globe escape works on the phone symbols page

- **WHEN** the globe key is shown and the user opens the phone symbols page
- **THEN** the globe key remains in the Space slot of that page and can still switch input methods

### Requirement: Keypad key actions and page state

Keypad keys SHALL reuse existing key actions: Action SHALL show and perform the editor's current action or custom label as on text fields; Delete SHALL tap, repeat when held and slide-select; when shown, Space SHALL insert a space and support hold/slide cursor movement; key preview follows existing settings except number-password suppression; haptics follow existing settings. Space, Delete and character keys SHALL NOT change the active keypad page; only page toggles change pages.

#### Scenario: Action key reflects and performs the editor action

- **WHEN** a keypad field sets Done, Next, Search, Send, Go, Previous or a custom action label
- **THEN** the keypad Action key shows that action or label and performs the existing editor action when tapped

#### Scenario: Delete repeat and slide work in keypad

- **WHEN** the user taps, holds or slides left from Delete on a keypad page
- **THEN** deletion, hold-to-repeat and word selection follow the same behaviour as in text fields

#### Scenario: Space cursor movement stays on the keypad page

- **WHEN** the user holds Space and slides to move the cursor on a keypad page
- **THEN** the cursor moves as in text fields and the active keypad page does not change

#### Scenario: Pause and Wait preview and output labels

- **WHEN** the user presses Pause or Wait on the phone symbols page
- **THEN** the key preview shows `Pause` or `Wait`, releasing inserts `,` or `;`, and held-menu choices on other keys show their output characters

#### Scenario: Only page toggles change keypad pages

- **WHEN** the user taps a digit, punctuation, Space or Delete key on a keypad page, then opens or closes the phone symbols page
- **THEN** the first keys leave the page unchanged, page toggles switch pages, and any pressed key or held menu from the previous page is cleared

### Requirement: Keypad geometry and accessibility

All keypad pages SHALL use four equal-width columns and four equal-height rows within the existing keyboard height, bar, insets and gaps, with no overlapping or clipped keys on narrow, compact, portrait, landscape or tablet layouts. Delete SHALL occupy row 3 column 4 and Action row 4 column 4 on every keypad page. Every keypad key SHALL expose one accessible button whose label describes its output or action and matches its drawn bounds.

#### Scenario: Geometry fits every keyboard size

- **WHEN** a keypad is shown on a narrow phone, a compact/sideways layout or a tablet
- **THEN** all 16 keys fit inside the key grid with equal column widths and row heights, no overlap and no clipped labels

#### Scenario: Delete and Action stay in consistent slots

- **WHEN** the keypad switches between number, phone and phone-symbols pages
- **THEN** Delete is in row 3 column 4 and Action is in row 4 column 4 on every page

#### Scenario: Accessible keypad labels

- **WHEN** left-to-right accessibility traversal or TalkBack inspects a keypad page
- **THEN** each key exposes one button with its digit or symbol name, phone digit labels include their letter group, Pause and Wait describe their punctuation outputs, `* #` is named `Phone symbols`, `123` is named `Phone keypad`, `0` on the phone keypad is named `0, plus`, and Action uses the existing editor-action name

#### Scenario: Page and field changes update accessibility

- **WHEN** the keypad switches pages or focus moves to a text field
- **THEN** the accessible nodes and bounds match the newly shown keys and expose no hidden or stale keys from the previous page or text layout

### Requirement: No QWERTY escape in keypads

Keypad pages SHALL NOT include an `ABC`/QWERTY letter-page switch, Shift, a letter page or general symbol-page controls; the phone `* #`/`123` phone-symbols toggle and phone-symbol `N` key are the only non-numeric keys. Users return to letter typing by focusing a text field or switching input method. Fields without a keypad SHALL keep existing QWERTY, number-row, Shift, symbols, emoji and suggestion behaviour unchanged.

#### Scenario: Keypads offer no QWERTY letter escape

- **WHEN** a number or phone keypad is shown
- **THEN** no `ABC`, `?123`, Shift, letter page or general symbol-page control is present or accessible, apart from the documented phone `* #`/`123` phone-symbols toggle and phone-symbol `N` key, and none opens a QWERTY letter page

#### Scenario: Text keyboard is unchanged after a keypad

- **WHEN** focus moves from a keypad field to a normal text field
- **THEN** the existing QWERTY, Shift, symbol pages, number-row preference, emoji and suggestions behave as before this change
