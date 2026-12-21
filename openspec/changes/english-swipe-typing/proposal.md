# Proposal

## Why

Phone keyboards are expected to support glide (swipe) typing, at least for English words, as requested in issue #263. NepType currently requires a tap for every letter. Adding offline swipe typing to the Android and iPhone keyboards makes English typing faster while keeping NepType's local-only, no-account, no-download design.

## What Changes

- Add English swipe typing to the Android keyboard and the iPhone keyboard: a glide over the letter keys produces a ranked English word.
- Insert the best word and a space on lift, show the ranked alternatives in the suggestion bar, and let a tap replace the swiped word.
- Add a shared Rust swipe decoder that uses the existing English suggestion vocabulary and the active key geometry; no new dictionary, model, network call or data download is introduced.
- Pre-warm the decoder when the letter layout appears and decode completed glides off the main thread, dropping stale results if the field, caret, mode or input changed.
- Draw a smooth, time-faded swipe trail over the keys while gliding.
- Keep tap typing, slide-to-neighbour-key correction, Nepali modes, literal/protected fields and every non-phone platform unchanged.

## Capabilities

### New Capabilities

- `phone-swipe-typing`: English glide typing on the Android and iPhone keyboards, including gesture capture, the swipe trail, ranked word insertion, alternatives and safety/performance behavior.

### Modified Capabilities

None.

## Impact

- Shared engine: new swipe module and `swipe` / `swipeWarm` JSON operations; existing English vocabulary and scoring data are reused.
- Swift/Kotlin adapters: swipe request/warm wrappers and native keyboard gesture/trail/candidate handling.
- Android and iOS keyboards: touch handling, suggestion bar state, insertion/replacement and stale-result guards.
- Tests: Rust decoder tests, iOS simulator-host checks and Android unit/build checks; real-device manual checks remain required.
- No new third-party data, model weights or runtime dependencies. No changes to existing tap conversion or accuracy baselines.
