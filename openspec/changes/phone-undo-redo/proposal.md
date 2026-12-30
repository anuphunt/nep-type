# Undo and redo on the phone keyboards

## Why

A word sometimes comes out wrong or is lost to Delete, and the iPhone and Android keyboards
have no way back except in special cases, such as after an English autocorrection (#389).
The typing pads already have undo and redo.

## What Changes

- Undo and Redo buttons in the bar above the keys, shown between words when there is
  something to undo or redo. Suggestions take the bar over as soon as typing starts.
- One tap takes back one step: the last word with the space or mark that ended it, the last
  chosen suggestion, or one run of deleting.
- Only text that NepType itself wrote or deleted in this field, and only while the text before
  the cursor is still exactly what NepType left there. Otherwise nothing changes and the
  buttons go away.
- The history is in memory only, at most 20 steps, and is never kept for literal fields.
- iPhone ships only after a recorded trial on a real iPhone. If the trial fails, one build
  value leaves the buttons out there and Android ships alone.

Maintainer decisions, 2026-12-30: the buttons go in the bar between words, and one step is
one word.

## Capabilities

### New Capabilities

- `phone-undo-redo`: what a step is, when undo and redo are offered, what they may change,
  and the iPhone trial.

### Modified Capabilities

- `android-keyboard-top-bar`: the content order gains the undo and redo buttons, before the
  paste chip.

## Impact

- `platforms/android`: the input method service, the bar's state, layout and view.
- `platforms/ios/NepTypeKeyboard`: the keyboard controller, its bar, and the deletion that
  dictation's Undo uses, which no longer counts ignored deletes as done.
- `platforms/ios/README.md` says that undo after a word is written is left out on purpose.
  Changing that paragraph needs the maintainer's approval of the file, so it is left to them.
- No engine, dictionary, network, analytics or stored-data change.

## Out of scope

- Undo of what another keyboard, the app or the person's paste menu did.
- The app's own undo (shake, three-finger swipe).
- Undoing dictation, which keeps its own Undo control (`ios-voice-typing`) and restore chip
  (`android-voice-typing`). Dictated text is not recorded and forgets the typing history.
- Unlearning a word choice. Tapping the other word teaches the keyboard, as today.
