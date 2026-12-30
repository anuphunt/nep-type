## Context

On iPhone, Traditional is a second dimension: `NepaliKeyLayout` (`roman`, `traditional`) saved under its own key, combined with the engine's `TypingLanguage` (English, Nepali + EN, All Nepali). While Traditional is on, the mode button only switches between it and English. The layout itself, its pages, holds and direct typing already work and are tested.

On Android the service uses `TypingLanguage` everywhere as the typing mode, and there is no direct typing. Letter keys are relabelled in place for Shift; pages are swapped through `KeyboardView.show`, which cancels touches on keys that leave.

`TypingLanguage` has raw values the engine, learned words and saved drafts depend on.

## Goals / Non-Goals

**Goals:** one list of four modes that the top bar, settings and saved choice share on each phone; the same Traditional layout on both; no code left that only served the layout setting.

**Non-Goals:** engine changes; Traditional on other platforms; suggestions in Traditional.

## Decisions

### A keyboard mode above the engine's language
Each frontend gets a small `TypingMode` (`english`, `nepali`, `allNepali`, `traditional`) with its name, short label, next mode, saved value and engine `language`. Traditional maps to the engine's All Nepali, which gives `।`, digits and voice text their Nepali rules. Adding a fourth `TypingLanguage` was rejected: it crosses the C ABI and every platform for a mode the engine never converts in.

The keyboard holds the current mode. "Types directly" is mode Traditional and not a literal field. The engine session keeps getting its language from the mode, so existing checks on the language stay as they are.

### Saved choice
The two existing keys stay: the English flag, and the Nepali mode, which gains the value `traditional`. Existing choices keep working, and an older version reading `traditional` falls back to Nepali + EN. The iPhone layout key is dropped without migration, because only TestFlight builds wrote it and the mode is one or two taps away.

### iPhone removals
`NepaliKeyLayout` loses its `roman`/`traditional` cases and title and stays as the tables. The layout picker, `onNepaliLayout`, `setNepaliLayout`, `savedNepaliLayout`, `nepaliLayoutKey`, the digits row's hiding and the two-way branch in `changeMode` go. `setLanguage` becomes the one way to change mode.

### Page after a mode change
On both phones, entering or leaving Traditional returns to the letters page and resets Shift, because its pages and locked Shift mean nothing in the other modes. Changes among the other three modes keep the page, as today.

### Settings panel
The picker at the top gets a fourth cell. Labels shrink slightly to fit at 320 wide; they are never cut off. Choosing a mode closes the panel on both phones, as now. In Traditional the Nepali digits switch is on and dimmed, which is what the keys do; hiding it only made sense while the layout choice was in the same panel.

### Android layout
- `NepaliKeyLayout.kt` holds the tables. A unit test reads the Swift file and compares rows, extra rows and holds, as the key-letter model is already compared with the iPhone copy.
- One set of letter keys. The plain and Shift pages have the same row lengths (11, 11, 9), so Shift relabels the keys in place, as Roman case does. A second finger already down then keeps its key, with no replacement logic.
- `Key.output` already separates what a key writes from its label; it carries the text for dotted-circle labels. Held choices get their label the same way for the two joiners.
- All three letter rows use one eleven-column grid: Shift, nine letters and Delete fill the third row. The bottom row keeps its ten-column places. The keys of the other pages are unchanged, except that in Traditional the full stop key is `।` on the letters page and a literal `.`, not sent through `engine.fullStop`, on the first symbols page and the extra-letters page. The second symbols page keeps `>`.
- Digit keys show ०–९ and offer 0–9 when held, with the corner digit, as in All Nepali. With the number row on, that is where 0–9 come from. The iPhone number page has no holds today and keeps that.
- The second symbols page's switch key becomes `.,?` in Traditional and opens the extra-letters page, whose switch key returns to the digits. This is the iPhone's route.
- A direct-typing path writes the text, after `engine.purnabiram` for `।`, and clears the pending state the other paths clear. Suggestions for the word or full stop at the caret are off, as on iPhone.
- The enlarged key preview shrinks its label to fit, since `ड्ढ` is wider than a Roman letter.

- The rules that need no Android classes (mode cycle, page after a mode change, full stop key per page, held choices) are plain Kotlin with unit tests. The service has no automated tests, so its typing path is checked on the emulators.

### Label `कख`
Android's chip always shows the short label, so All Nepali and Traditional need different ones. The iPhone uses it on Space too, so both phones match.

### License
The layout is adapted from an MIT-licensed layout. The Android app packages the same license text, copied from the iPhone folder at build time so there is one source.

## Risks / Trade-offs

- [One more tap from All Nepali back to English] → accepted; it is what the maintainer asked for, and the settings picker reaches any mode directly.
- [Eleven keys are narrow on a 320 dp phone] → same count as the iPhone and Gboard; checked on the small emulator.
- [TestFlight users who chose Traditional return to a Roman mode once] → noted for the release.
- [The two layout tables drift apart] → the comparison test fails.
