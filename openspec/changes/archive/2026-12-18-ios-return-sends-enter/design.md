# Design

## Context

See proposal.md for the problem. `returnKey` calls `commitAccepted(adding: "\n")`, and `commit` writes `value + boundary` with one `insertText`. Word and boundary are joined on purpose: with the real document proxy, a separate insertion in the same turn can land before the word.

Measured with the real keyboard extension in Safari on an iOS 26.2 simulator, reading the page's key events:

| How Return is sent after a word | Page receives | Order in a text box |
| --- | --- | --- |
| One string (today) | key `म\n`, no Enter | correct |
| Two insertions in the same turn | key `म\n`, no Enter | not measured |
| `setMarkedText` with the word, `unmarkText`, then `"\n"` | Enter | line break before the word |
| Word, then `"\n"` on the next main-queue turn | Enter | correct |
| Word, then `"\n"` 50 ms later | Enter | not measured |

A plain `"\n"` with no word (English mode) already arrives as Enter.

## Goals / Non-Goals

**Goals:** Enter reaches web pages after a Nepali word; text order is never at risk.

**Non-Goals:** showing Search, Go or Send on the Return key; changing how Space and punctuation are written; the English-mode failure one tester saw on iOS 26.5, which did not reproduce on 26.2.

## Decisions

**Send the line break on the next main-queue turn.** iOS joins insertions made in one turn and keeps separate ones apart. A fixed delay also works but adds waiting and a longer window for other keys. `commit` keeps joining word and boundary for every other caller.

**Give every waiting key its own turn.** Return after a word writes the word and puts the line break first in a new ordered list, `returnQueue`. Each turn runs one entry and only then schedules the next turn, because blocks queued together can run in one pass. So `"\n"` never shares a turn with the word, a second `"\n"`, a Space or the marked text of the next word. Return with no word still writes `"\n"` at once, in its own turn when it comes from the list.

**Use a separate list, not `heldKeys`.** `correctTouchedWord` and `restoreTypedLetters` set `heldKeys = []`, then empty it and run all its keys in one turn. Those lines stay as they are. The rules for `returnQueue` are:

- `replacingWord` is true while the list waits, so suggestion, emoji and paste taps and host callbacks are skipped as during a replacement. It is false only while an entry runs.
- At most one drain turn is scheduled at a time: asking for one while one is pending does nothing.
- `holdsKey` still returns false first when `replacingWord` is false, so a running entry is not held. Otherwise, while the list exists, it adds new keys to its end, not to `heldKeys`. This includes keys pressed while the list is draining or while an entry is replacing a word.
- An entry that is a Return finishing another word puts its line break at the front, ahead of the keys still waiting.
- An entry that starts a replacement (a letter in `correctTouchedWord`) stops the drain. `removeText`'s `finish` starts it again after its completion, setting `replacingWord` before it calls `runHeldToggle`, so the waiting keys run next, before keys pressed later. `heldKeys` stays empty meanwhile.
- If a Return run by the existing `heldKeys` loop starts the list, the rest of that loop joins the list through `holdsKey`. That Return has already scheduled the turn, so `finish` adds no second one.
- When the list is empty it is removed, `replacingWord` is cleared, and `runHeldToggle` runs a waiting chevron tap.

**Check the field before every entry.** The editor and its document identifier are saved when Return is pressed. Before each entry, including the line break, they are compared and `literalField` must be false, as in `removeText`. On a mismatch the whole list and a waiting chevron tap are dropped, `replacingWord` is cleared and the keyboard is refreshed for the new field. A letter whose replacement has already started keeps today's behavior.

## Risks / Trade-offs

- [The next turn may be too soon on a slow or busy phone, and iOS joins the two] → the result is today's behavior, a new line; a manual check on a real iPhone is a task.
- [A suggestion, emoji or paste tap is ignored while keys wait] → same as during a replacement today; the window is one turn per waiting key.
- [Space then Return, both pressed while a finished word is being replaced, still run in one turn and may be joined] → today's behavior, a new line; changing how replacements run their held keys is left out.
- [A page that is slow to handle the word can move to another field before it handles the line break already sent to it] → the line break then lands in that field and can submit its form. This is new: before, the word and line break went as one string and could not be split. Seen once in Safari, when another box was tapped 0.1 s after Return and the page took 0.1 s to handle the word; it did not repeat when the page kept up. The keyboard cannot see this, because its field check runs before sending.
- [The host test uses an in-process `UITextView` and cannot see what a web page receives] → it records the turn of every write, and a check in Safari with the built extension is a task.

Rollback is reverting the commit; nothing is stored.
