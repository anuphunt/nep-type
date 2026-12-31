## Context

`KeyboardViewController` pins the bar and the key grid (`KeyGridView`) to the edges of its view. Every key's place comes from the grid's width, and taps, edge taps, key previews, held-key menus, swipe paths and the voice page's Cancel and Done all read those places. The settings, emoji, voice, report and add-word pages cover the whole view. The full suggestion list is pinned to the grid.

## Goals / Non-Goals

**Goals:** make the key rows narrower on one side without a second layout, and lose no text or touch while switching.

**Non-Goals:** moving the bar or pages, a new layout, Android.

## Decisions

**Only the grid moves.** Its leading and trailing constraints get a constant. Nothing else about typing changes, because everything reads the grid. The voice page's Cancel and Done read it too (`voiceRow`), so they move with the keys and stay within the thumb's reach. The alternative, a container that also holds the bar and pages, would take a fifth of the room from suggestions and need every page checked again at a new width.

**`OneHanded` holds the rules** in one file with no UIKit: the side, the 320-point key width, the margins, the 375-point least screen width, and the space left beside the keys. It is tested with the other core tests.

**Apple's size.** Measured from screenshots of Apple's keyboard in the simulator (iOS 27.3) at 375, 390, 393, 402, 420, 430 and 440 points. The key area is 320 points wide at every size, with the rows where they are in full width. The longest row runs from 4 to 316 points at the left, and from 2 to 316 of the 320 points at the right. In full width NepType leaves 6.5 points at each end, which would make one-handed keys about a point narrower than Apple's, so `KeyGridView` takes its margins from `OneHanded`.

**When it applies.** iPhone, a portrait `KeyLayout` (one that does not stretch) and a view at least 375 points wide. This is worked out in `viewDidLayoutSubviews`, where the layout is already chosen, so turning, opening or closing the phone needs nothing more. An iPhone Duo opened out is over 600 points wide, so it uses the landscape layout even when upright. It is treated like a phone on its side: full width, with the setting dimmed. Closed, it is one-handed again if that screen is wide enough.

**The setting.** A row like the typing mode picker, after Key preview, in the group that only iPhones show. It is shown when the shorter side of the screen is at least 375 points, whatever the view's width: a 320-point iPhone on its side has a view about 568 points wide and still gets no row. The layout decides only whether the row is dimmed. Choosing a side closes the settings, as choosing a typing mode does, so the person sees the keys move. Choosing the current one does nothing. In the wide layout the row is dimmed and disabled but shows the saved choice, like Nepali digits outside All Nepali. The open page is told again when the layout changes.

**Storage.** `neptype.keyboard.oneHanded` in the keyboard's `UserDefaults`, `left` or `right`, removed for Off. An unknown value counts as Off. It is read again in `viewWillAppear`, because another app's copy of the keyboard may have changed it.

**The arrow.** A button in the empty space, over the middle of the key rows and at least 44 points in each direction. The rest of the empty space does nothing, so a stray touch does not change the layout. It points away from the keys, as Apple's does. It first finishes a held key with `finishHeldKeys()`, as other buttons outside the grid do, and does nothing during a swipe or a cursor move. It is hidden with the keys when a page covers them, and stays while the full suggestion list is open. It works in password fields, where the gear does not.

**Taps just past the keys.** `KeyGridView.point(inside:)` accepts 8 more points on the side of the empty space, and the arrow starts after them. The nearest-key rule already handles a point outside the grid.

**Swipe typing** needs nothing new. The engine's word index does not depend on the key places, and each swipe is sent with the places its keys had. A finished swipe still being worked out when the width changes is kept: the change must not raise `swipeRequest` or clear `swiped`.

**Cursor movement.** Moving by lines guesses the width of the app's text from the grid's width. It must use the whole keyboard's width instead, or one-handed mode would change how far a line moves.

## Risks / Trade-offs

- [Eleven keys in Traditional are narrow at 320 points] → the same width as a 320-point iPhone, which the tests already cover.
- [Apple may change its size in a later iOS] → the numbers are in one place.
- [The gear and microphone are far from a left thumb] → the same as on Apple's keyboard. The arrow is beside the keys.

## Migration Plan

Nothing to migrate. Without a saved value the keyboard looks and works as before.

## Open Questions

None.
