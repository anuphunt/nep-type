# Tasks

## 1. Shared Rust swipe engine

- [ ] 1.1 Add `engine/src/swipe.rs` with English lexicon loading (existing suggestions list, no new data), layout geometry cache, path resampling, candidate pruning, template generation and ranking; verify with unit tests for common words, doubled letters, contractions, casing, short/empty paths and warm layout reuse.
- [ ] 1.2 Expose `swipe` and `swipeWarm` in `engine/src/lib.rs` and add Swift/Kotlin JSON adapters; verify with `cargo test --locked --release --manifest-path engine/Cargo.toml`, `cargo test --locked --release --manifest-path engine/Cargo.toml --lib swipe`, and adapter parity checks.
- [ ] 1.3 Ensure the decoder is deterministic, thread-safe, offline and free of typed-text logging; verify with engine tests and a scan of new code for network/storage calls.

## 2. Android keyboard

- [ ] 2.1 Track glide gestures in `KeyboardView` only in eligible English fields, preserving tap/slide-to-key behavior, Space hold, Delete slide and suggestion paging; verify with JVM keyboard-logic tests and manual emulator/device checks.
- [ ] 2.2 Draw the smoothed, age-faded trail and fade it out after lift; verify with emulator/device screenshots and touch checks in normal, light/dark and literal fields.
- [ ] 2.3 Pre-warm the engine layout index when the letter layout appears and decode lifted paths on the background executor with generation/context guards; verify with timing logs and tests that typing/field changes discard stale results.
- [ ] 2.4 Insert the best word + space, show ranked alternatives in the bar, support replacement/paging/all suggestions and clear state on punctuation, typing, Delete, Space, Return and mode changes; verify with unit/build tests and emulator/device checks.
- [ ] 2.5 Expose swipe candidates through the existing Android accessibility nodes with selected state and labels, and keep the visual trail out of accessibility; verify with TalkBack/manual or unit checks of the node list.

## 3. iPhone keyboard

- [ ] 3.1 Track glide touches in `KeyGridView` with coalesced samples, preserving tap/slide-to-key, Space hold, Delete and paging; verify with the SimulatorHost swipe checks.
- [ ] 3.2 Draw the smooth trail and fade it out after lift; verify with SimulatorHost snapshots and light/dark appearance checks.
- [ ] 3.3 Pre-warm the engine on layout changes and decode off main with request/field/context guards; verify with SimulatorHost checks for delayed stale results and field changes.
- [ ] 3.4 Insert best word + space, show alternatives and replace on tap, preserving punctuation-after-swipe and literal/non-English guards; verify with SimulatorHost checks covering alternatives, replacement, punctuation and protected fields.
- [ ] 3.5 Expose swipe candidates through the existing accessible prediction buttons with selected state and labels, and keep the visual trail out of accessibility; verify with SimulatorHost accessibility checks and VoiceOver/manual checks.

## 4. Verification and performance

- [ ] 4.1 Run engine tests, Android `gradle -Pandroid.injected.build.abi=arm64-v8a testDebugUnitTest assembleDebug`, iOS `Tests/SimulatorHost/run.sh`, and `scripts/verify-accuracy.sh --quick`; verify all pass and no existing accuracy baseline changes.
- [ ] 4.2 Measure and record on-device warm layout cost and warm/cold swipe decode latency on the Galaxy S22 and the available emulator; verify main-thread work is limited to gesture capture, trail drawing and result application.
- [ ] 4.3 Manually verify on a physical Android phone and an iPhone/simulator host: swipe a common word, a doubled-letter word, a contraction, capitalize, choose an alternative, page suggestions, punctuate, delete, and confirm disabled behavior in password/email/URL fields and Nepali modes.
- [ ] 4.4 Capture before/after screenshots and short swipe demo videos and link them in the implementation PR using the repository's screenshot branch convention.
- [ ] 4.5 If a low-end physical Android device is available, repeat the latency/trail check and record the result; otherwise note that gap explicitly in the PR.
