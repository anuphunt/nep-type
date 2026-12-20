## Why

A full stop typed after Nepali text should end the sentence with the purnabiram (।). On the keyboards it sometimes does not:

- In web editors Chrome stores the space after a word as a no-break space (U+00A0). The shared rule only knows the ordinary space, so `ghar`, Space, `.` leaves `घर .`.
- `ma office.` gives `म office।`, but `ma office`, Space, `.` leaves `म office .`.
- A suggestion picked but not yet written is dropped by the next punctuation key. On Mac, `pani`, Tab (पानी), `.`, Space writes `पनि।`: a different word from the one picked.

## What Changes

- The shared full stop rule takes one no-break space as it takes one ordinary space.
- The shared rule writes the purnabiram after an English word and its space when the sentence already has a Nepali word. The full stop stays one choice away.
- Typing `.` `,` `?` `!` `;` `:` or `)` after picking a suggestion finishes the picked word first. The mark is then typed as after any finished word. This covers Mac (Tab), Windows (↑/↓), Linux (Tab) and paging on iPhone and Android.

Not in this change:

- Other marks after a no-break space (`घर ,`).
- The phones' double-Space shortcut.
- The typing pads, which already behave this way.

## Capabilities

### New Capabilities

- `full-stop`: what a full stop typed on a NepType keyboard becomes, and what punctuation does to a picked suggestion.

### Modified Capabilities

None.

## Impact

- Engine: `full_stop` and `full_stop_choices` in `engine/src/core.rs`. No change to the C ABI, the JSON operations or the dictionary pack.
- Mac `Sources/NepTypeInput/main.swift`; iPhone `KeyboardViewController.swift`; Android `NepTypeInputMethodService.kt`; Windows `keyboard_session.h`, `keyboard_engine.h`, `live_service.cpp`; Linux `policy.py`.
- Open pull request 290 edits the same two phone files and `core.rs`, so whichever merges second needs a rebase.
