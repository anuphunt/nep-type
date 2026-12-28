## Why

Nepali is often written with a space before the purnabiram (`म घर जान्छु ।`), and a user asked for it. Others write `घर।`, which is what NepType does today. The maintainer decided on 2026-12-27 that people choose for themselves and that the default stays without a space. This replaces the "no setting" decision in issue 388.

## What Changes

- A new setting, **Space before ।**, off by default, on every keyboard and on the Mac, Windows, Linux and website typing pads.
- Off: everything NepType writes stays exactly as it is today.
- On: every purnabiram NepType writes has one no-break space before it. `ghar.` and `ghar .` both give `घर ।`. This covers the full stop, suggestions that end in a purnabiram, the phones' double Space, the iPhone `।` keys and voice transcripts.
- On: swapping to `.` in the choices removes the space, and swapping back puts it back.

Not in this change:

- `,` `?` `!` `॥` and short forms such as `डा.`.
- Text already written or pasted.
- The typing boxes inside the iPhone and Android apps. They have no settings and follow none of the keyboard's, such as Nepali digits.
- Website examples and articles, which show the default.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `full-stop`: adds the setting and what a purnabiram looks like with it on.
- `voice-text`: adds a flag for the same setting; the engine ABI version becomes 5.
- `mac-voice-typing`: the input method passes the setting with each phrase.

## Impact

- Engine: `core.rs`, `lib.rs`, `ffi.rs`, `voice.rs`, `learning.rs` and the conformance tool. The C ABI becomes version 5; it only adds functions and a flag.
- Frontends: a settings control on each, and the code that assumes the mark is one character.
- Website: a switch in the typing pad.
- The dictionary pack, the accuracy baseline and existing expected outputs do not change.
