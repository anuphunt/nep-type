# Design

## Context

See proposal.md. Android already builds a ten-key number row, shows it on the letters page when `neptype.keyboard.numberRow` is true, hides it in phone landscape, and types digits through the same path as the symbols page. The saved default is off. iPhone has no number row: letter pages are three letter rows plus the bottom row, digit keys live on the symbols page, and `KeyGridView` lays out the shift row as index 2.

## Goals / Non-Goals

**Goals:** reuse Android's number-row path, add the same row and setting on iPhone, default both to on, and keep digit commits from dropping a composing word.

**Non-Goals:** Gboard's toolbar (#496 remainder), a keyboard-height control (#490), shortcuts redesign (#482), Mac or website keyboards.

## Decisions

**Default on, saved choice wins.** Both platforms read a missing setting as on. An explicit off stays off. Android today defaults a missing value to off; this change flips only that default.

**iPhone copies Android's row, not a second symbols page.** Ten keys sit above the letters. Labels, corner hints and holds reuse the symbols-page digit path. Traditional number-row keys type `०–९` and, when held, offer `0–9`. Traditional letter holds lose their digits while the row is shown, as on Android.

**Height.** Android already adds 37 or 44 dp and shares five rows. iPhone keeps letter key size and adds one key plus one gap, so touch targets stay the same. Phone landscape hides the row on both, so a short screen does not lose the app above the keys. iPad keeps the row and stretches five rows.

**Layout index.** iPhone `KeyGridView` currently treats row index 2 as the shift row. With a number row the shift row is the second-to-last key row. Layout uses `rows.count - 2` and `rows.count - 1`, matching Android's `KeyboardView`.

**English composing on iPhone.** A digit after a marked English word uses the same single `insertText` commit as a following symbol: word and digit together. Unmark-then-insert can replace the marked word on the real proxy.

**Tests.** Android unit tests cover the new default. iPhone `KeyLayoutTests` keep the four-row Apple measurements with the row off, and check five-row placement with the row on. Simulator-host checks cover the setting, each mode's digits, composing, Traditional, and one-handed width.

## Risks / Trade-offs

- [Taller keyboard on small phones] → landscape hides the row; the setting turns it off; letter keys keep their size.
- [Simulator-host looks up keys by label] → number-row digits appear on the letters page; checks that open the symbols page still find those keys, and new checks name the number row.
- [Traditional caches letter holds] → pass number-row visibility into Traditional letter holds, and rebuild `directRows` when the row is shown or hidden.
- [Simulator-host Traditional checks use row indexes] → `directPoint(row:column:)` must skip the number row when it is shown, or those checks run with **Number row** off. Separate checks prove the default-on row.

## Migration Plan

Ship in the next iPhone and Android builds. Rollback is turning **Number row** off, or reverting the change. No stored text format changes.
