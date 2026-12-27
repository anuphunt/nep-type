# Voice typing on the Mac: off on Intel Macs for now

## Why

The first public Mac release with voice typing (0.1.12) has never been tried on a real Intel
Mac: the Intel build ran only under Rosetta and on GitHub's shared machines. The maintainer
decided on 2026-12-26 that Intel Macs do not get voice typing until a real one has been tested.
Today's spec says the opposite, that they get it as Beta even when nobody has tested one.

## What Changes

- Voice typing is on for Apple silicon and off on Intel Macs. On Intel, Option-V reaches the app
  as before, the microphone is never requested, there is no practice screen and no voice setting,
  and the input menu shows the existing disabled line
  `Voice typing (Beta) isn't available on this Mac`. Typing is unchanged.
- The release stays one universal download. It no longer carries the Intel runtime library
  `libcactus.dylib`, which nothing can use while Intel is off.
- The release check also stops when voice typing is not on for Apple silicon, or when the Intel
  part does not say that it is off.
- Turning it on for Intel later needs a test on a real Intel Mac, the 3-second rule and the
  maintainer's yes. It is the same one build value.

Out of scope: a separate download without the model for Intel Macs, and removing the voice
library's code from the Intel part of the program.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `mac-voice-typing`: which Macs are offered voice typing, when the Intel runtime library is in
  the bundle, what the release checks, and what decides that Intel Macs get it.
- `voice-quality`: the speed budget no longer says that only speed can turn it off on Intel Macs.

## Impact

- `scripts/mac-voice.sh` (the build value), `scripts/check-mac-bundle.py`,
  `Sources/NepTypeInput/SpeechLibrary.swift` (the model check says "off" apart from "broken").
- The checks and tests that expected voice typing in both parts.
- Intel users still download the 29.7 MB model, which they cannot use.
- No change to typing, the engine, the voice library, or any other platform.
