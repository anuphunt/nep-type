# Design

## Context

Both keyboards write through one place. On iPhone every write is inside `edit { }` in
`KeyboardViewController` and goes through `NepTypeDocumentEditing`. On Android it is inside
`edit { }` in `NepTypeInputMethodService` and goes through `InputConnection`. About 50 call
sites on each platform decide what to write.

The two platforms differ in what an undo can rely on:

| | Android | iPhone |
| --- | --- | --- |
| Reading before the cursor | Any length, on request | Only what the app reports, sometimes one sentence, and a guess right after an edit |
| Replacing | Delete and insert in one batch | One `deleteBackward` at a time, which removes Nepali letters in pieces |
| Cursor moves | `onUpdateSelection` with positions | `textDidChange` and `selectionDidChange` without positions |

Dictation on iPhone already removes a phrase safely under these limits: `VoiceKeyboard.erase`
checks the end of the text, deletes no more than the letters left, waits for the text to settle
and looks again.

## Goals / Non-Goals

**Goals:** never delete text the keyboard did not write; one rule for both platforms;
no change to what the existing call sites write.

**Non-Goals:** a document-wide undo; keeping history between fields; using the app's own undo.

## Decisions

### 1. One text, `tail`, is all the history knows

`tail` is the text the keyboard knows is right before the cursor: first what the app reported when
the history began (at most 1,000 characters), then changed by each edit. `fromStart` says that
nothing is before it in the field: on Android the read came back shorter than asked, on iPhone the
text before the cursor was empty and either the field had no text or the app showed text after the
cursor.

A recorder between the call sites and the editor keeps `tail`: a wrapper of `NepTypeDocumentEditing`
on iPhone and an `InputConnectionWrapper` on Android. With about 50 call sites, one that forgot to
report its edit would make the history wrong without anyone noticing.

| Method | Effect |
| --- | --- |
| `commitText`, `insertText` | takes the place of the marked text, or is added to `tail` |
| `setComposingText`, `setMarkedText` | kept apart as `marked`, not in `tail` |
| `finishComposingText`, `unmarkText` | `marked` joins `tail`; if the cursor is inside it, forget |
| `setComposingRegion` | no change when it marks the word in `marked` again, else forget |
| `deleteSurroundingText(n, 0)` | takes `n` characters off `tail` |
| `deleteBackward` of a space or full stop | takes that character off `tail` |
| `removeText` on iPhone | when it reports success, its whole text is off `tail`; if not, forget |
| `KEYCODE_DEL`, `deleteBackward` from the Delete key | a delete run (decision 3) |
| `setSelection` | nothing inside a marked word or during a Delete slide, else forget |
| `adjustTextPosition` | nothing inside `removeText`, else forget |
| arrow keys, `performEditorAction`, `KEYCODE_ENTER` | forget |

Key events do not pass through the connection, so the code that sends them tells the recorder.
Raw key fields (`TYPE_NULL`) keep no history.

**Text after the cursor.** When a word is replaced with the cursor inside it, the part after the
cursor is read first and counted as if the cursor had moved past it: it is added to `tail` and to
the start of the open step, and then deleted. Undo so brings back the whole word, with the cursor
after it. Steps made before were made at another place, so they are dropped.

**Autocorrection on iPhone.** Space leaves `the ` as marked text. The recorder moves it into `tail`
at once and remembers it as settled. Writing the same text or `unmarkText` later changes nothing;
any other text written over it (the restore chip's `teh`, a shortened word after Delete) takes its
place in `tail`.

### 2. A step is what `tail` was and what it became

`EditHistory` is plain data with no platform types: `tail`, `fromStart`, `steps`, a position and at
most one open step. The keyboard marks where a step begins and ends:

- `begin` keeps `tail` as it is then;
- `end` compares it with `tail` now. From the first whole letter that differs, the old text is
  `removed` and the new text is `inserted`. A step that changed nothing is not kept.

Undo removes `inserted` and writes `removed`; Redo does the opposite. How many edits lie between
does not matter, so a deletion and an insertion, a word that is taken up and typed again, or a
replacement that waits for iPhone's callbacks is one step. For the last, `end` is in the callback;
keys wait until then (`holdsKey`).

`tail` is never cut while a step is open, because `end` compares from its front. After `end`, if it
is longer than 1,000 characters, the oldest text is dropped, at a whole letter, and `fromStart`
becomes false. Only when text was dropped this way are steps dropped too: going back from the newest,
the first step with fewer than 8 characters of `tail` left before it goes, with all older ones. If
nothing was cut, every step stays, also the first word in an empty field. So a paste that
fills the limit cannot be undone and ends the history before it. This also keeps each deletion
within what the iPhone helper can finish. Undo and Redo do not cut `tail`.

`join` opens the last step again instead of beginning one. It is used when a mark takes the place of
the space that ends the last step (double space, automatic space, a full stop after a finished
word), for the first space after a finished word or chosen suggestion that does not end in one, and when a word let go by a Delete
slide is taken up again.

A word begins with its first letter, also where letters go straight into the text (Traditional,
English without Auto-correct), and ends in `finishWord`. Delete inside such a word stays in its step
until nothing of the word is left; then the step goes on as a delete run. The history exposes
`wordOpen`, which hides the buttons.

A letter is a whole one: a sign, joiner or consonant after a halanta belongs to the letter before
it. If inserted text joins a letter that `tail` does not have, the history is forgotten.

It is written once in Swift and once in Kotlin, like the bar's other state. It has no language
rules, so it does not belong in the engine. Both run the same cases from
`shared/fixtures/phone-undo-redo.json`.

### 3. Comparing with the app's text

**While text is marked.** Some apps report the marked word before the cursor and some leave it out.
So in every comparison below the text agrees if it agrees with `tail` plus the marked text up to the
cursor, or with `tail` alone. For an autocorrection that is still marked on iPhone, which is already
in `tail`, that is `tail` with or without it. A cursor that really moved out of the word lets the
word go, as today; the word then joins `tail`, and the next comparison needs all of it.

**The text after the cursor on iPhone.** The text before the cursor can end the same at another place:
in `घर घर ` after the first word too, and at the start of the field nothing is shown at all. So the
history also keeps the text after the cursor as the app showed it at the beginning. Own edits do not
change it, except that a replacement takes its part off the front. In each comparison the shorter of
the two must begin the longer, without line breaks and with all spaces alike, as web editors change
those. If it also ends the longer one, or is empty, the cursor may have moved, and the history is
forgotten. An app that shows no text on either side while its field has some is judged only at a tap.
Safari shows nothing after the cursor at the end of every line. So if nothing is shown after it, and a
part of `tail` before it, that part must not also fit right before an earlier line break in `tail`.
Empty lines at the end of `tail` are left out: they look the same right after Return. A person who
writes the same line twice there loses the history when typing pauses.
Android does not need any of this: it reads all of `tail`, and more if there is more.

**Beginning.** If there is no history, `begin` reads the text before the cursor. If text is
selected, the app does not answer, or on iPhone the last own edit was less than 400 ms ago, that
step is left out and the next `begin` tries again.

**After a delete run.** What one Delete removes is up to the app, so it is not guessed. The run is
open while Delete is pressed again or held, and `tail` waits. It ends at the next key, at a tap on
Undo or when the grace period after the last delete is over. Then the text before the cursor is
read. The place in `tail` where it fits is the new `tail`: the report is all of `tail` up to there,
or both end in the same 8 or more characters. A report of fewer than 8 characters that may not be
all of the text must fit nowhere further on in `tail` at all: it may be only the end of what is
there. If it fits at no place or at more than one, forget.
An empty report fits only if the field is empty and `fromStart` is set.

A next key reads at once and may get old text on iPhone. That is safe: `removed` can only be wrong
if `tail` is wrong too, and `tail` is compared again before anything is changed.

A Delete slide needs no read: the slide already holds the text it selected. The word being typed is let
go first, Nepali or English, and taken up again if the slide deletes nothing.

**When the grace period ends.** Once, 400 ms after the last own edit, the text before the cursor is
compared. If it does not agree or text is selected, forget. iPhone reads
again for up to half a second first. An iPhone app that reports nothing while its field has text is
not judged here; the check at a tap stops it.

**Before undo or redo.** The same field, nothing selected, a fresh read, and the text agrees with
`tail`, including the text around an insertion that removes nothing:

- Android compares all of `tail`, and with `fromStart` nothing more may be before it.
- iPhone compares what the app reports. That must be all of the text to remove, at least 8
  characters, or all of `tail`. If the step also writes text, the report must reach past the text
  to remove, unless that is where the field starts. Otherwise the end of the deletion could not be
  seen and the other half would be lost.
- An empty `tail` agrees only with an empty start: `fromStart` is set and Android reports empty text
  (not null), or iPhone reports nothing before the cursor and either text after it or `hasText` false.
  `hasText` is added to `NepTypeDocumentEditing`.

Android then calls `deleteSurroundingText` and `commitText` in one batch. iPhone deletes with a
helper taken from `VoiceKeyboard.erase`, which both use, with one correction. Today it reports
success when every letter fitted in one batch, even if the app ignored the deletes. The helper is
given the text before the step, as `removeText` does with `lead`, and reports success only when the
app shows that text and nothing of the step after it. An unchanged report is read again until the
limit and then is a failure. Dictation gives it what the app showed before the phrase went in, and
also what it shows before the phrase now, as a web editor can drop the line break of an empty line;
either may be there at the end. If that is nothing, the report must have changed and show nothing of
the phrase. While it runs, keys wait in
`holdsKey`'s queue and the buttons are disabled.

**After undo or redo** the typing state is reset as after a paste: session context, line state,
`automaticSpace`, `lastSpaceTap`, `tapped`, `swiped` and any pending correction. Otherwise the next
Space could be swallowed or become a full stop. Shift is reset at the tap, so that one tapped while
iPhone still changes the text counts.

### 4. Forgetting

At once, in the code that does it, whatever the grace period: cursor moves (Space drag, arrow keys),
an editor action, a change to a literal field, and dictation. Everything dictation writes, removes
or puts back, including "Insert dictation" and its own Undo and restore, is not recorded and forgets
the history.

Android also forgets in `onStartInput`, `onFinishInput` and `onFinishInputView`, there after the
word being typed has been let go. An `onStartInput` with `restarting` keeps the history only if the
field's identity is the same, `tail` and the marked word are not both empty and the text before the
cursor still agrees, because some apps restart the field after every character. `onUpdateSelection` within the grace
period is left to the check at its end. Later, `HostEcho` always says no, so the text is compared
and the history is kept if it agrees. A Delete slide's own selection is ignored.

iPhone also forgets when `documentIdentifier` changes and when the keyboard goes away.
`textDidChange` and `selectionDidChange` are handled like `onUpdateSelection`. A Return that a chat
takes as Send is found by the check when the grace period ends.

### 5. The bar

Android: `BarContent.UndoRedo(canUndo, canRedo)` after `EmojiOnly` and before `Paste`, with two
slots of 44dp in the middle of the content area.

After a tap on Undo or Redo the buttons stay, in place of the alternatives of the word now at the
cursor, until the next key, cursor move or field change. Otherwise undoing a replacement would show
that word's alternatives and hide Redo. After a chosen suggestion nothing changes: its alternatives,
which can already take it back, stay for as long as they do today.

iPhone: two buttons at the left end, where the paste chip is. The paste chip is hidden while they
show. At 320 points the bar has 307 points, the gear and the microphone key take 88 and the
buttons 88, which leaves 131 for the mode name. "Nepali + EN ⇄" needs more with its margins, so
the mode button uses the chip's short name when the full name does not fit.

The microphone key is at the right end of the iPhone bar, beside the gear. The buttons fit beside
both, and the bar works without the microphone key too, as in English mode.

### 6. The iPhone trial

On a real iPhone with the finished keyboard, in Messages, Notes, WhatsApp, Safari's address bar
and a web page's text box:

1. Write five Nepali words, undo all, redo all. The text matches each time.
2. Write a Nepali word and Space, delete the space, tap another spelling in the bar and press Space,
   so that Undo appears. Undo once: the earlier word is back, without a space. Redo once: the other
   spelling and its space are back.
3. Hold Delete through three words, undo.
4. Write two words, tap elsewhere in the text. The buttons are gone.
5. Send the message right after typing its last word, then look at the bar. The buttons are gone.
6. Put `नमस्ते साथी` in the field with Apple's keyboard, switch, write one word, and undo until the
   button is not available. The first two words are still there.
7. Undo a word with joined letters and marks (`श्रीमान्`, `क्षेत्र`) and a family emoji.

Any character lost or added outside the step is a fail.

**Trial results:** not run.

## Risks / Trade-offs

- **An iPhone app reports the old text after an edit.** → The helper waits until two reads agree
  and gives up after its limit, changing nothing more.
- **An iPhone app changes text at the same moment as an undo.** → The check and the deletes are not
  one operation on iPhone, so a small window is left. This is why the trial decides, and why
  deletes are counted and never reach past the step.
- **A web app rewrites text as it is typed.** → The end of the text no longer matches, and the
  history is forgotten.
- **Typing gets slower.** → The recorder only adds and removes text at the end of a string. The app's
  text is read when a history begins, after a delete run and once when typing pauses, not for each
  key.
- **An iPhone app answers slowly or shows one sentence only.** → Some histories are forgotten that
  could have been kept. No text is changed.

## Migration Plan

Android and iPhone land in one pull request, with the iPhone build value off for public releases
until the trial passes. Rolling back is removing the buttons; there is no stored data.
