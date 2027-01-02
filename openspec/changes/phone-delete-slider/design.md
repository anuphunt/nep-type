# Design

## Context

| | Android | iPhone |
| --- | --- | --- |
| Slide from Delete | `KeyboardView.deleteMoved` counts words, `onDeleteSwipe` selects them, `onDeleteSwipeEnd` writes `""` over them | None. `KeyGridView.moved` ignores Delete |
| Delete on touch | Acts on lift (`onDeleteUp`), repeats after 400 ms | `startDeleting` deletes on touch, repeats after 400 ms |
| Selecting text | `setSelection` | No public way: `UITextDocumentProxy` only reads `selectedText` |
| Text before the cursor | Any length, on request | What the app reports, sometimes one sentence |
| Deleting | One edit | `deleteBackward`, which takes Nepali letters in pieces |

Two parts exist already. `EditHistory` on both phones has the whole-letter rule (`isWhole`), written
without the system's text breaker because phones differ on halanta. `TextEraser` on iPhone deletes a
known text before the cursor, checks each round and never reaches past it. Undo of typing uses both.

## Goals / Non-Goals

**Goals:** never delete a character that was not shown; the same feel on both phones; reuse the
checked deletion.

**Non-Goals:** a highlight inside the app's text on iPhone. The one idea for it is to delete the text
and put it back as marked text with a selection. That changes the person's text during the slide, so
an interruption could lose words or formatting. It is a separate experiment and nothing here
depends on it.

## Decisions

### 1. `DeleteSlide`, plain data on each platform

A small type with no platform types, once in Swift and once in Kotlin, as with `EditHistory`. It has
no language rules, so it does not belong in the engine. It takes the text before the cursor, where
the finger went down and the left end of the row. For a finger position it returns the number of
letters and the chosen text, and it has the tick positions for the ruler. Both versions run the same
cases from `shared/fixtures/phone-delete-slider.json`.

- The text is cut to 1,000 UTF-16 units at a whole letter and split with `EditHistory`'s rule, which
  becomes visible to `DeleteSlide`. The Android slide uses 1,000 today (`SWIPE_REACH`).
- That rule joins whatever follows a halanta, which is safe for undo but would tie the space in
  `छन् घर` to `न्`. `DeleteSlide` adds one exception: after a halanta, or a halanta and ZWNJ, only a
  letter, sign or joiner belongs to the letter before. The rule undo uses does not change.
- 0 letters below 16 points, else `1 + floor((moved - 16) / 11)`. On a 320 point wide phone this
  reaches about 25 letters.
- At the left end a timer adds a word with the rule of today's `DeleteSwipe.span`. When the total is
  more than 11 points a letter can hold, the letters are spread evenly between the inner edge of
  the 12 point zone and the 16 point mark, so going back always reaches 0. Inside the zone the choice
  holds. The ruler is drawn with the same spacing, and ticks
  closer than 4 points are left out except at spaces.

*Instead of keeping words on Android:* one Nepali word is often two or three letters, so letters are
nearly as fast, and the end of the row covers long text.

### 2. The ruler is drawn over the row

The grid draws the ruler over the row and does not remove keys, so the touch keeps its key and
nothing is laid out again. The ruler and the button take the Delete key's own top and bottom edges. On iPhone it is one non-interactive view in `KeyGridView`; on Android it is
drawn in `KeyboardView.onDraw`. `isBusy` on iPhone and the pointer check on Android already turn
other touches away during a Space drag and get the slide too.

### 3. The preview covers the bar

Android: a `BarContent.DeletePreview(text)` that the composer puts before every other state and the
layout gives the full width, with no hit targets. iPhone: one label over the bar, with the bar's
controls disabled under it. The text is cut at its end, because the beginning is the part that moves
with the finger. In a password field the caller passes dots and a slide without spaces.

### 4. Android keeps its selection

`onDeleteSwipeStart`, `beginSelecting`, `onDeleteSwipeEnd` and `resumeSlidWord` stay. Only the count
changes from words to letters and the text goes to the bar. `DeleteSwipe.span` moves into
`DeleteSlide`. Hiding and a size change end the slide as a cancelled one. `onStartInput` compares the field's
identity, and two alike boxes on one web page can share it. So with the same identity the text is read
too: the text before the selection with the selected text must end with the text the slide started
from, and the cursor or selection must end where the slide began. The same check is made right before
the deletion on lift, and there the selected text must also be exactly the chosen text: a wider
selection would delete letters that were never shown, and a cursor alone would delete nothing while
the history records a deletion. If a check fails or the app does not answer, the slide's state is dropped without
`setSelection`, `commitText` or `resumeSlidWord`, which would write into the new field. A
word with the cursor inside it is let go as today.

### 5. iPhone reads twice and writes once

**At the start** the text comes from `contextBeforeIncludingOwned()`. It adds the marked text where an
app leaves it out, for a Nepali word, an English word and a correction that is still marked. Nothing
is written. While `replacingWord` is set, the grid is told to wait: the press no longer repeats or
deletes on lift, and the slide starts when the change is done and the finger is still down.

**On lift** with letters chosen:

1. Set `replacingWord`, so later keys wait in `holdsKey`, as they do in Undo.
2. End the open history step, then let the marked word go as shown, Nepali or English, without
   converting it.
3. Wait until two reads 30 ms apart agree, for at most 16 reads. The text must end with the chosen
   text, with what was before it as far as both reports show it, in the same field and with nothing
   selected. If not, delete nothing.
4. `TextEraser.erase` the chosen text. `leads` is the text before it from the same read.
5. On success tell the history what was removed, as one step. If the
   history then knows no text, it reads the field: if that is empty and whole, `fromStart` is set, so
   Undo can write into the empty field; if not, the history is forgotten. Android does the same after
   its one edit. On failure forget the history. Reset
   the typing state as after Undo, then run the waiting keys.

If step 3 fails after the word was let go, it stays as written. That is the text the person saw. With
the cursor inside the marked word, letting it go makes the history forget, as it does today, so that
slide has no Undo.

**On cancel or with nothing chosen** nothing is written, so the word is still marked and typed on.

### 6. Delete acts on lift on iPhone

Only with the build value on. `onDeleteDown` starts the 400 ms timer, `onDeleteUp` deletes if it has
not repeated, and Delete joins the keys that `finishHeldKeys` finishes before another one. A
cancelled touch deletes nothing. VoiceOver calls the key's action without a press and is not changed.
The emoji panel has its own Delete button and keeps deleting on touch.

*Instead of deleting on touch and putting the letter back when a slide starts:* that writes to the
app twice, and what one `deleteBackward` took is up to the app.

### 7. Build value and iPhone trial

`NEPTYPE_DELETE_SLIDER` sets `NepTypeDeleteSlider` in `Info.plist`, like `NEPTYPE_UNDO_REDO`: on in
Debug, off in Release until the trial passes. Android has no switch.

The trial, on a real iPhone, in Messages, WhatsApp, Notes, Mail and a text box in Safari. In each app:

1. Delete 1, 5 and 30 letters of Nepali text with `न्छु`, `र्‍यो` and `श्रीमान्`.
2. Delete with the cursor in the middle, and compare the text after it.
3. Delete a choice with a line break, and one with an emoji sequence.
4. Slide back to the start with a word being typed, then finish the word.
5. Lift and type at once.
6. Let a call or notification interrupt a slide.
7. Hold at the left end of a text of several paragraphs, and note where the choice stops.

Any character lost outside the choice fails the trial.

**Result:** not run yet.

## Risks / Trade-offs

- [One slide can delete up to 1,000 units, and Undo may be off on iPhone] → the preview shows the
  text before the finger lifts, and going back or an interruption deletes nothing.
- [iPhone apps report one sentence, so the slide may stop early] → the ruler has no ticks beyond it. A
  second slide goes on from there.
- [Delete feels later on iPhone, as it waits for the lift] → key sound, vibration and the pressed look
  still come on touch. The trial covers how it feels.
- [A long deletion on iPhone takes several rounds] → keys wait and none is lost.
- [Android people used to words choose too little at first] → the preview and selection show it, and
  the left end still goes by words.

## Migration Plan

No stored data changes. Android ships with the next release. To take the iPhone slider out, set the
build value to off.

## Open Questions

None.
