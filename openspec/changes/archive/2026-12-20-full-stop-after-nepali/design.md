## Context

`full_stop(before, mode)` in `engine/src/core.rs` decides what a full stop typed after text that is already written becomes. All five keyboards call it with 48 to 64 characters of text before the caret. `full_stop_choices` decides when `।` and `.` are offered.

A word still being composed goes through `Session::candidates` or, on Windows, the document call. Every new character resets the selection (`Session::append`, `KeyboardSession::accept`, the Linux policy's `_invalidate`, and `pagedChoice` on the phones). That is right for letters and wrong for punctuation.

## Goals / Non-Goals

**Goals:** one shared rule for both kinds of space and for English words; a picked word survives punctuation on every keyboard.

**Non-Goals:** other marks after a no-break space, the phones' double-Space shortcut, the typing pads, changing the Roman default on Linux, and corrections in the middle of a word.

## Decisions

### The engine strips one space of either kind
`replaces_space` keeps its meaning, so the C ABI and the JSON operations do not change. Phones delete one character before the caret and need nothing more. Mac and Windows check the old character before replacing it, so they pass the character that is really there, and Mac, Windows and Linux put that same character back for an ellipsis.

### English words need a space
`म google` followed by `.` may become `google.com`, so without a space nothing changes. The space shows that the word is finished. The rule uses the engine's own `ABBREVIATIONS`, `keeps_inner_capital` and Nepali letter test, matching what `ma office.` already does while composing.

The sentence is searched only in the text the keyboard passes. A long English run can push the last Nepali word out of reach, and the full stop then stays as typed, as today. Sending more text was rejected: it costs more on every key and only helps rare sentences.

Inline code is an odd number of backticks on the caret's line in that text. Mac and Linux also track code themselves.

### Phones ask for the mark before removing the automatic space
A tap writes the word and a space, and the next mark takes that space's place. Today the space is removed before the rule is asked, which would hide it from the English rule. The phones ask first, then remove one space, once.

### A pick is committed, then the mark is typed
On Mac, iPhone, Android and Windows, punctuation after a pick commits the picked word and handles the mark as after a finished word. The mark comes from `full_stop(text before the word + word + " ")`: the added space says the word is finished, as a tap does. The text before the word is empty where the app does not share it. Only the mark is used; there is no real space to replace. Mac and Windows then show `।` and `.` as they do after any finished word.

Alternative: keep composing and carry the selection over to the new suggestions. That needs a new engine call on every platform, and fails for a whole-word completion picked on a phone, because `namas.` does not suggest नमस्ते.

The mark is inserted directly, not composed as a token of its own. The pick is committed with its context kept. `।`, `?` and `!` then reset the session, and the other marks leave it, so a later `office.` still ends a Nepali sentence. The phones' existing branch for a full stop after a finished word does not reset today, and does so after `।` now. Windows and Linux look words up without sentence state, so this does not apply to them.

"Picked" means the selection is not the default one. Mac: `selection != 0` with no joined word selected. Windows: the selection moved off the default. Phones: `pagedChoice` is set. A joined word (`joined`, `joinedWord`, `joinedValue`, `joins()`) is left out everywhere: replacing the word after the caret and adding a mark is a separate case, and it behaves as today. Words being corrected in the middle (`tail > 0`) already finish on punctuation and keep doing so.

### A pick of the typed text keeps composing
Names, addresses and numbers are picked as typed so that they stay literal, and `.` may continue them. The mark joins the token and the typed choice, which every keyboard always has, is selected again for the new text. This only arises on Windows, and on Linux when Nepali digits or a corrected word make another choice the default. Mac's Tab and the phones' pages do not stop on the typed text. A later letter or digit resets the selection as today.

### Linux keeps composing
The Linux policy cannot ask the engine on the key event thread. It keeps the picked word beside the Roman text until the suggestions for `pani.` arrive, then selects the first suggestion that is the picked word followed by `।` or by what was typed. It searches every safe suggestion, not only the nine shown, because `.` adds a choice and can push the match off the end. A match past the ninth takes the ninth place. The engine still supplies and orders those suggestions. Until then, or when there is none, Space writes the picked word and the typed marks. Any later letter, digit or Backspace drops the pick and returns to the Roman word, as today.

## Risks / Trade-offs

- [A person wanted `.` after an English word and a space] → `.` is the next choice, and Tab or a tap swaps it.
- [A commit on punctuation means Backspace no longer returns to the Roman word] → the same as after Space or a tap.
- [Browsers on other systems may not report a no-break space] → then the ordinary space rule applies. Manual checks cover it.
- [Conflict with pull request 290] → the edits are small and local.
