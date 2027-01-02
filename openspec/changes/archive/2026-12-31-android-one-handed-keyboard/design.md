## Context

`KeyboardView` draws the bar and the keys on one canvas. `KeyLayout` holds the row sizes in dp, `BarLayout.compute` places the bar's controls from a width and height, and `layoutKeys()` places the keys. Taps, edge taps, previews, menus, swipe paths and TalkBack nodes all read the key frames. Pages are views laid over it in the service's root `FrameLayout`, sized from `view.height` and `view.gridTop` when they open.

## Goals / Non-Goals

**Goals:** match Gboard's one-handed place and size, keep one layout path for full width and one-handed, and lose no text or touch while switching.

**Non-Goals:** resizing, a second set of key rows, any iPhone change.

## Measurements

Gboard 14.2.09 with its data cleared before each size, in dp. Rows are the top of each key row from the bottom of the screen, which includes the 48 dp strip Android keeps below. Buttons are the height of the centres of the full-width, switch and resize buttons. `KeyLayout.phone` already sits 4.1 dp lower on screens up to twice as tall as wide. The rows marked "dropped" are taller screens emulated on a 16:9 device, which showed that drop all the same, so tests add 4.1 dp to the height of their key rows, keyboard top and upper button. The third button does not drop, so the switch button, halfway between, gets half of it.

| Screen | Keys, first to last | Key | Rows | Top (full width) | Buttons: size, centre from edge, heights |
| --- | --- | --- | --- | --- | --- |
| 320 x 693 (dropped) | 273 | 23.6 x 32.9 | 211.1, 169.8, 128.4, 86.7 | 253.8 (283.1) | 30, 19.1, 188 / 133.3 / 78.2 |
| 360 x 640 | 307.5 | 26.5 x 35 | 220, 176, 132.5, 88.5 | 267.5 (299) | 30, 22, 197 / 137.5 / 78 |
| 360 x 790 | 307.5 | 26.8 x 35.6 | 226.2, 181.8, 137.5, 93 | 274 (303) | 30, 22, 203.2 / 140.8 / 78 |
| 411 x 731 | 351 | 30.3 x 40 | 249.1, 197.7, 146.9, 96 | 296.6 (332) | 30, 25.4, 226 / 152.3 / 78 |
| 393 x 852 (dropped) | 310 | 27.3 x 32.5 | 253.9, 213.5, 173.1, 132.2 | 299.8 (299.2) | 36, 37.1, 227.7 / 176.4 / 125.1 |
| 411 x 891 | 324.6 | 28.3 x 37.3 | 290.3, 243.1, 196.3, 149.1 | 336 (336) | 36, 39.1, 263.7 / 198 / 132.3 |

Other measured widths follow the same ratios: 284 of 360, 303 of 384, 318 of 403 and 354 of 448 dp on tall screens. A 360 x 790 dp screen has the first layout and a 384 x 800 dp screen the second. The keys start 6.2 dp from the near edge.

## Decisions

**`OneHanded` holds the rules** in one file with no Android view: the side and its saved value, and `OneHandedLayout.of(full, shortSide, longSide)`, which returns the smaller `KeyLayout`, the width of the block (bar and keys), the empty space below it (`lift`), and the size and centres of the round buttons. Everything is plain dp, so unit tests compare it with the table.

- Below 795 dp: keys 85.4% of the width; rows and gaps 33/8.4 (narrower than 347 dp), 35.4/8.7 (narrower than 400) or 40.2/10.8; the bottom margin of the full layout less 1.4, 1.9 or 0.5; a 37.5 dp bar with 5.2 dp under it (narrower than 347) or 41.5 with 6; no lift.
- From 795 dp: keys 78.9% of the width; rows and gaps 30.4/7.8, 32.3/8.2 or 37.3/9.8; the full bottom margin; a lift of 44, or 51 from 400 dp wide. There are 5.5 dp under the bar, and the bar takes what is left of the full height (about 37 to 39 dp), so the keyboard's height does not change.
- The keys are never wider than the screen less 51.2 dp: 6.2 at the near side and 45 for the strip. This binds below about 350 dp.
- The block runs from the screen's edge to the outer edge of the last key: 6.2 dp and the keys. The bar and the pages end there too, so nothing reaches into the round buttons' touch areas.
- Round buttons: 30 dp across below 795 dp and 36 from there, their centres 6.15% or 9.5% of the screen's width from the edge. The upper one is centred 23 or 26.4 dp below the top of the first key row, which is the number row when that is on. The empty third place is centred 30 or 33 dp above the end of the block, and the switch button is halfway between the two.
- The number row adds its height scaled like the rows in the first layout, and in full in the second, again so that the height does not change.

**The block is an offset, not a second view.** `KeyboardView` lays the bar out at the block's width and draws and touches it through an offset; `layoutKeys()` starts from the block's left edge. At full width the offset is 0 and the block is the whole view, so nothing changes there. A separate container for bar and keys was rejected: previews, menus and the round buttons need the whole width.

**Key icons, corner hints and labels such as `?123` shrink with the row height**, as Gboard's do. **Letters, digits and symbols shrink only to 94%.** Gboard's letters shrink to about 79% on a tall phone, but start larger than NepType's. At 94% they end up the same size on screen: at 411 x 891 dp `m` is 14.9 dp wide in Gboard and 14.6 dp here, against about 12.6 dp at 79%. The bar's text, icons and paddings shrink to 88% in both layouts: at Gboard's 79% Devanagari suggestions would be about 13 dp. The slots stay 44 dp and the smallest word cell 56 dp, as the voice typing, Undo and Redo, shortcut and top bar specs require. The bar's own side margin is 2 dp here instead of 6.5, so that they fit from 300 dp.

**Round buttons** are drawn by `KeyboardView` with the key colour, and are two more TalkBack nodes. Their touch area is 48 dp high, reaches from the screen edge to 44 dp or 4 dp past the drawn button, whichever is further, and is looked at before the keys. On touch down and again on lift the button does nothing during a glide, a cursor move, an open held-key menu or a Delete slide. Otherwise it first finishes held keys in order, as a second key does today, so no letter is lost, and on lift tells the service the new side. `Full-width keyboard` is the iPhone's name for the same action.

**Taps.** Outside the block only the 8 dp beside the keys count as a tap on the nearest key. Taps in the strip beside the bar and below the block are ignored. The block includes the margin under the bottom key row, 12.4 dp on a tall phone, where a tap still counts for the nearest key as it does at full width. Gboard at 411 x 891 dp does the same: a tap 11 dp below Space typed a space, and one 21 dp below it did nothing.

**Pages.** `KeyboardView.pagePlace(belowBar)` works out the layout parameters from the settings and the screen, not from the last measured size, so a page can be placed in the same step as the side changes. The service calls it when it opens the emoji, voice or all-suggestions page and again for the open one after a round button. The emoji skin-tone popup is closed then. The emoji page keeps the emoji at its top when a new width changes its columns. In all suggestions, the small Nepali note beside "Wrong word? Tell us" is left out where it does not fit, on phones narrower than about 350 dp. Settings and Add word keep `MATCH_PARENT` and the view's height, and set a flag that takes the round buttons out of TalkBack's list.

**Changing side touches no text.** The service saves the value, sets it on the view and moves the open page. It does not raise `swipeRequest`, clear `swiped`, finish a conversion or rebuild the keys, so a swipe still being worked out is kept. The engine's swipe index does not depend on key places, and each swipe is sent with the places its keys had.

**When it applies.** `smallestScreenWidthDp < 600` and the screen upright, the same test `onMeasure` uses to pick a layout. Turning or folding makes a new input view, which reads the saved value again.

**The setting** is a labelled row like the typing mode picker, right under it. It is left out from 600 dp, and dimmed and disabled on its side.

**Storage.** `neptype.keyboard.oneHanded` in the keyboard's preferences, `left` or `right`, removed for Off, as on iPhone.

## Risks / Trade-offs

- [Newer Gboard versions may use other sizes] → only 14.2.09 could be measured. The numbers are in one place with their table.
- [Keys are small in Traditional on tall phones] → the same width as Gboard's layouts give; the person can turn the mode off with one tap.
- [Less room for suggestions] → the bar already shortens words that do not fit, and all suggestions stay one tap away.

## Migration Plan

Nothing to migrate. Without a saved value the keyboard looks and works as before.

## Open Questions

None.
