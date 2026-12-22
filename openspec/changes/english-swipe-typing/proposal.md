# Proposal

## Why

Phone keyboards are expected to support glide (swipe) typing, at least for English words, as requested in issue #263. NepType currently requires a tap for every letter. Adding offline swipe typing to the Android and iPhone/iPad keyboards makes English typing faster while keeping NepType's local-only, no-account, no-download design.

## What Changes

- Add English swipe typing to the Android keyboard and the iPhone/iPad keyboard: a glide over the letter keys produces a ranked English word.
- Insert the best word and a space on lift, show ranked alternatives in the suggestion bar, and let a tap replace the swiped word while keeping automatic-space punctuation behavior.
- Add a shared Rust swipe decoder that uses the existing English suggestion vocabulary and the active key geometry; no new dictionary, model, network call or data download is introduced.
- Add a local **Swipe typing** on/off switch in keyboard settings (on by default). Turning it off disables the trail and decoder and restores the existing English tap/slide behavior.
- Pre-warm the decoder when the letter layout appears and decode completed glides off the main thread, dropping stale or cancelled results if the field, caret, mode or input changed.
- Draw a smooth, time-faded swipe trail over the keys while gliding, with unchanged behavior in tap typing, Nepali modes, literal/protected fields and every other platform.
- Define how swipe interacts with the existing English composition/autocorrect feature: a successful swipe commits any typed composing word as typed with a space, swiped words are never auto-corrected and never get the restore chip, and the swipe bar wins while its result is active.
- Add a committed deterministic accuracy check with a floor, independent of the local FUTO evaluation sample.
- The Android and iOS keyboard views are shared by tablet/iPad layouts; swipe follows those same full-letter layouts rather than adding a separate tablet/iPad gate.

## Capabilities

### New Capabilities

- `phone-swipe-typing`: English glide typing on the Android and iPhone/iPad keyboards, including gesture capture, the swipe trail, ranked word insertion, alternatives, autocorrect interaction, cancellation/error handling, the off switch, safety and performance behavior.

### Modified Capabilities

None.

## Impact

- Shared engine: new swipe module and `swipe` / `swipeWarm` JSON operations; existing English vocabulary and scoring data are reused.
- Swift/Kotlin adapters: swipe request/warm wrappers and native keyboard gesture/trail/candidate handling.
- Android and iOS keyboards: touch handling, suggestion bar state, insertion/replacement, settings switch and stale-result guards.
- Evaluation: new committed project-authored swipe accuracy fixture/checker with a floor; the existing local FUTO sample remains optional and uncommitted.
- Tests: Rust decoder tests, committed accuracy check, iOS simulator-host checks and Android unit/build checks; real-device manual and iOS memory checks remain required.
- No new third-party data, model weights or runtime dependencies. No changes to existing tap conversion or accuracy baselines.
