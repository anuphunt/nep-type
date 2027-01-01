# Design

## Context

See proposal.md for why. Both phone `spaceKey` methods already convert a second Space within 0.5 s. Android takes the last UTF-16 unit before the space and asks `Char.isLetterOrDigit()`. Devanagari vowel signs and virama are marks, not letters, so `हो `, `छु ` and `नमस्ते ` fail. iPhone uses Swift `Character`, which is a grapheme, so those words often succeed there; the same helper should still decide both platforms so a later scalar-based change cannot split them. Digits currently count as word characters. `WordAtCaret` on iPhone already treats Devanagari except danda and digits as belonging to a word.

A suggestion tap writes the word and a space and sets `automaticSpace`. The next Space is swallowed if that space is still there, and today that path returns without recording the tap time.

## Goals / Non-Goals

**Goals:** one decision for both phones; Nepali marks count; digits and punctuation do not; pending composition still commits on the first Space; a setting on by default.

**Non-Goals:** desktop keyboards, typing pads, changing the typed `.` rule, help text, a new engine call.

## Decisions

### Decide from the text before the caret
A helper returns whether to convert and which mark. It looks at the suffix: one trailing space, then the previous character by Unicode scalar (Android) or by walking scalars (iPhone). Nepali if the scalar is in U+0900–U+097F except U+0964–U+096F, or is ZWJ/ZWNJ. English if the scalar is an English letter. Anything else, including digits, does not convert.

Alternative: reuse `Character.isLetter` after NFC. Rejected: Android `Char` is not a grapheme, and the iPhone already has a scalar rule in `WordAtCaret`.

### Keep 0.5 s
The keyboards already use 500 ms / 0.5 s. Android's double-tap timeout is often 300 ms; keeping 0.5 s matches the current NepType shortcut and iOS's more generous interval.

### First Space still commits
The conversion runs only when nothing is composing. The first Space takes the existing commit path, which writes the chosen word and a space and records the tap time. The second Space then sees a finished word.

### Swallowed automatic space counts as a Space tap
When a suggestion already added the space, the next Space is still swallowed, and that tap is recorded as a Space tap. A second Space within 0.5 s can then convert. Without this, the person needs three taps after a suggestion.

### Setting storage matches the other switches
Android `KeyboardSettings` and iPhone `UserDefaults`, key `neptype.keyboard.doubleSpacePurnabiram`. Absent reads on, like Auto-correct English. The switch sits next to **Space before ।**.

### The mark still comes from the engine
After a Nepali word the keyboard still asks `purnabiram` so **Space before ।** can write the no-break space. After an English letter it writes `.` as today. If the engine returns nothing, `।` is used.

## Risks / Trade-offs

- [A person wanted `।` after `३`] → they can type `।` from the symbols page or the held full-stop key. Digits stay conservative.
- [A closing `)` or quote no longer converts] → those are punctuation, as the request asked. The previous shortcut converted them.
- [iPhone grapheme `isLetter` already worked for many marks] → the helper makes the rule the same on both phones and adds ZWJ/ZWNJ.

## Migration Plan

Ship in the next phone builds. Turning the setting off restores two spaces. No stored text is rewritten.
