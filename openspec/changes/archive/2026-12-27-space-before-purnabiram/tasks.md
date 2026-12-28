## 1. Engine

- [x] 1.1 Take the setting in `full_stop` and `full_stop_choices`; test on: no space, one space of either kind, two spaces, short forms, English after Nepali, text written without the space. Existing tests cover off
- [x] 1.2 Add `purnabiram`; test off, after a word, after one space, at a text and line start, after two spaces, after `।` and in English mode
- [x] 1.3 Follow the setting in `Session::candidates`; test `ghar.` choices and order, and that the setting is not in the stored state
- [x] 1.4 Follow it in `render_with_spellings` and `Composer`; test `ghar.`, `ghar .`, two spaces, brackets, word ranges after a stop, pasted `।`, `।` typed after a pick, other marks, and flipping it without an undo step
- [x] 1.5 Drop the space when learning a pick; test `pani.`
- [x] 1.6 Add the voice flag and the composer's use of it; test on, off, English mode and the caret
- [x] 1.7 Add the JSON fields and the ABI 5 functions; test through the C ABI that the old functions keep today's answers and the new ones follow the engine's setting. The ABI version assertion in `learned_choices.rs` becomes 5
- [x] 1.8 Add `purnabiramSpace` to the conformance tool; test `ghar.` on and off

## 2. Phones

- [x] 2.1 iPhone: settings switch, write, swap, picked word, double Space and the `।` key; simulator host checks for each with the setting on, and the switch's default and saved value
- [x] 2.2 Android: settings switch, write, swap, picked word and double Space; unit tests for the default, sentence end, label and what a swap replaces

## 3. Desktop

- [x] 3.1 Mac input method: menu item, write, swap, ellipsis, picked word and voice flag; key checks in `--mode-menu-check`, and flags value 11 in `--voice-check`
- [x] 3.2 Mac typing pad: settings checkbox and both menus; smoke checks for default, output, saved value and pickup from the shared domain
- [x] 3.3 Windows: tray and pad menu items, write, swap, ellipsis, picked word, candidates and caret check; session and portable tests, including that `ghar.` offers `घर ।`; read the saved value on each full stop
- [x] 3.4 Linux: IBus property, pad switch, `valid_stop`, `safe_candidate`, write, swap, ellipsis and pick matching; unit tests, including a flip between the caret report and the full stop

## 4. Website

- [x] 4.1 Pad switch, saved choice and engine request; test default, saved value and blocked storage

## 5. Checks

- [x] 5.1 `scripts/verify-accuracy.sh` gives the base's numbers
- [x] 5.2 Run `scripts/verify-local.sh`

## 6. Manual

- [ ] 6.1 Manual: with the setting on, type, swap and delete the purnabiram in Messages, WhatsApp and a web editor on iPhone and Android
- [ ] 6.2 Manual: with the setting on, type and swap it on Mac, Windows and Linux in a native app and a web editor; on Windows also flip it from the tray between a word and its full stop
