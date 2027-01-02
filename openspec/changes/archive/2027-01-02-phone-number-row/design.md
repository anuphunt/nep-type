# Design

## Context

See proposal.md. Android already had a ten-key number row behind a switch. #506 added the same row and switch to iPhone. Both phones also had a **Nepali digits** switch that worked only in All Nepali.

## Goals / Non-Goals

**Goals:** one rule for digits in every mode, the same on both phones and on both digit rows; the row as a choice; no Roman word split by a digit.

**Non-Goals:** Gboard's toolbar (#496 remainder), a keyboard-height control (#490), shortcuts redesign (#482), Mac, Windows, Linux or website keyboards, and letter holds for `q` to `p` on iPhone outside Traditional.

## Decisions

**Off by default, saved choice wins.** Both platforms read a missing setting as off. Without the row a digit is one page or one hold away, and the keyboard keeps its height on small phones.

**The mode decides the digits, not a setting.** English and Nepali + EN type `0–9`; All Nepali and Traditional type `०–९`; a hold gives the other script. With the hold on every digit key, the switch only added a second way to do the same thing, so it goes from the phones. The saved value is left in place and never read. Computers have no hold, so they keep the switch.

**A tapped digit joins the Roman word.** The digit goes to the engine like a letter, as it did before #506, and the engine keeps mixed words whole. In All Nepali the engine's `digitKeys` already answers `0–9` while the word has Roman letters. Only a held digit ends the word, because the engine keeps one script for the digits of a word.

**Traditional's iPhone number page.** Its keys are built with the page, so the held digit is set when they are built, and typed through the same path as every other held digit.

**iPhone copies Android's row, not a second symbols page.** Ten keys sit above the letters. Labels, corner hints and holds reuse the symbols-page digit path. Traditional number-row keys type `०–९` and, when held, offer `0–9`. Traditional letter holds lose their digits while the row is shown, as on Android.

**Height.** Android already adds 37 or 44 dp and shares five rows. iPhone keeps letter key size and adds one key plus one gap, so touch targets stay the same. Phone landscape hides the row on both, so a short screen does not lose the app above the keys. iPad keeps the row and stretches five rows.

**Layout index.** iPhone `KeyGridView` currently treats row index 2 as the shift row. With a number row the shift row is the second-to-last key row. Layout uses `rows.count - 2` and `rows.count - 1`, matching Android's `KeyboardView`.

**English composing on iPhone.** A digit after a marked English word uses the same single `insertText` commit as a following symbol: word and digit together. A held digit takes the same path. Unmark-then-insert can replace the marked word on the real proxy.

**English composing on Android.** The English word being typed is the editor's composing text, and `commitText` replaces that. A held digit, and a mark held on the full stop key, are therefore written in one commit with the word, as a tapped digit is.

**Turning an iPhone.** The layout pass redraws the keys when the row should show or hide, so the keys and the height change together.

**Tests.** Android unit tests cover the default, the digits of each mode and the holds. iPhone `KeyLayoutTests` keep the four-row Apple measurements with the row off, and check five-row placement with the row on. Simulator-host checks cover the setting, each mode's digits and holds, mixed words, a Nepali digits choice saved by an earlier version, Traditional, and one-handed width.

## Risks / Trade-offs

- [Taller keyboard on small phones] → landscape hides the row; the setting turns it off; letter keys keep their size.
- [Simulator-host looks up keys by label] → number-row digits appear on the letters page; checks that open the symbols page still find those keys, and checks for the row turn it on first.
- [Traditional caches letter holds] → pass number-row visibility into Traditional letter holds, and rebuild `directRows` when the row is shown or hidden.
- [Someone had Nepali digits off in All Nepali] → `0–9` are a hold away, and the key's corner shows them. Accepted by the maintainer.

## Migration Plan

Ship in the next iPhone and Android builds. Rollback is turning **Number row** off, or reverting the change. No stored text format changes. The old Nepali digits value stays on the device unused.
