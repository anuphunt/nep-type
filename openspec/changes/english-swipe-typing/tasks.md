# Tasks

## 1. Shared Rust swipe engine

- [ ] 1.1 Add `engine/src/swipe.rs` with English lexicon loading (existing suggestions list, no new data), layout geometry cache, path resampling, candidate pruning, template generation and ranking; verify with unit tests for common words, doubled letters, contractions, lower/title/upper casing and proper names (`iPhone`, `Nepal`), empty/short/invalid paths and malformed geometry.
- [ ] 1.2 Make `swipe` return an empty candidate list on invalid input and `swipeWarm` return `ready: false` safely for incomplete geometry without throwing; verify with unit tests and a failure-path check in the adapter layer.
- [ ] 1.3 Expose `swipe` and `swipeWarm` in `engine/src/lib.rs` and add Swift/Kotlin JSON adapters; verify with `cargo test --locked --release --manifest-path engine/Cargo.toml`, `cargo test --locked --release --manifest-path engine/Cargo.toml --lib swipe`, and adapter parity checks.
- [ ] 1.4 Ensure the decoder is deterministic, thread-safe, offline and free of typed-text logging; verify with repeated-run tests and a scan of new code for network/storage calls.

## 2. Android keyboard

- [ ] 2.1 Track glide gestures in `KeyboardView` only in eligible English layouts, preserve tap/slide-to-key behavior (including adjacent same-row two-letter words), cancel the pressed key/popup/held menu at threshold, never dispatch a leading key on lift, and exempt an active glide from fast-typing preemption while ignoring extra key-grid touches; verify with JVM keyboard-logic tests and manual emulator/device checks.
- [ ] 2.2 Add and test glide cancellation on `ACTION_CANCEL`, `cancelTouches`, input finish/hide, focus loss and panel opening: discard the swipe, insert nothing and clear the trail/state; verify with tests and manual checks.
- [ ] 2.3 Draw the smoothed, age-faded trail and fade it out after lift; verify with emulator/device screenshots and touch checks in normal, light/dark and literal fields.
- [ ] 2.4 Pre-warm the engine layout index when the letter layout appears and decode lifted paths on the background executor; invalidate the request guard on every new glide, key, Space, Return, Delete, delete-swipe, cursor drag, paste, suggestion/emoji choice, caret/selection change, mode switch and input lifecycle change; verify with timing logs and tests for second glide, caret move-away-and-back, typing before result, field change, empty candidates and adapter failure.
- [ ] 2.5 Insert the best word + space, set `automaticSpace` on insertion and replacement, show ranked alternatives in the bar, support swipe-specific replacement/paging/all suggestions with ownership rechecks before the replacement edit, and clear state on punctuation, typing, Delete, Space, Return and mode changes; verify with tests for `swipe -> .`, `swipe -> alternative -> .`, field/caret changes during replacement, existing ASCII/number/emoji/Devanagari text preserved, proper-name/case behavior and one-shot Shift vs Caps Lock.
- [ ] 2.6 Expose swipe candidates through the existing Android accessibility nodes with selected state and labels, and keep the visual trail out of accessibility; verify with TalkBack/manual or unit checks of the node list.

## 3. iPhone/iPad keyboard

- [ ] 3.1 Track glide touches in `KeyGridView` with coalesced samples, preserve tap/slide-to-key behavior (including adjacent same-row two-letter words), cancel the pressed key/popup at threshold, never dispatch a leading key on lift, ignore extra grid touches and exempt an active glide from preemption; verify with SimulatorHost swipe checks.
- [ ] 3.2 Add and test glide cancellation on `touchesCancelled`, `cancelTouches`, input-view disappearance, focus loss and panel opening: discard the swipe, insert nothing and clear the trail/state; verify with SimulatorHost checks.
- [ ] 3.3 Draw the smooth trail and fade it out after lift; verify with SimulatorHost snapshots and light/dark appearance checks.
- [ ] 3.4 Pre-warm the engine on layout changes and decode off main; invalidate the request guard on every new glide, key, Space, Return, Delete, cursor movement, paste, suggestion/emoji choice, selection/(host) text callback, mode switch and lifecycle change; verify with SimulatorHost checks for delayed stale results, second glide, caret move-away-and-back, field/document change, empty candidates and failure handling.
- [ ] 3.5 Insert best word + space, set `automaticSpace` on insertion and replacement, show alternatives and replace on tap using the existing `removeText`/`replacingWord` safe replacement path with ownership checks, support paging/all suggestions, and preserve `swipe -> .`, `swipe -> alternative -> .`, existing ASCII/number/emoji/Devanagari text, proper-name/case behavior and one-shot Shift vs Caps Lock; verify with SimulatorHost checks.
- [ ] 3.6 Expose swipe candidates through the existing accessible prediction buttons with selected state and labels, and keep the visual trail out of accessibility; verify with SimulatorHost accessibility checks and VoiceOver/manual checks.

## 4. Verification and performance

- [ ] 4.1 Run engine tests, Android `cd platforms/android && gradle -Pandroid.injected.build.abi=arm64-v8a testDebugUnitTest assembleDebug`, iOS `platforms/ios/Tests/SimulatorHost/run.sh <BOOTED_SIMULATOR_UDID>` (requires one booted iOS simulator UDID), and `bash scripts/verify-accuracy.sh --quick`; verify all pass and no existing accuracy baseline changes.
- [ ] 4.2 Measure and record on-device warm layout cost and warm/cold swipe decode latency on the Galaxy S22 and the available emulator; verify main-thread work is limited to gesture capture, trail drawing and result application.
- [ ] 4.3 Manually verify on a physical Android phone and a physical iPhone (or explicitly record the missing device as a gap): swipe common, doubled-letter and contraction words; capitalization, proper names, one-shot Shift reset and Caps Lock; choose and re-choose alternatives, paging, all suggestions and punctuation after replacement; Delete/typing/Space/Return; existing ASCII, number, emoji and Devanagari text before the caret; disabled behavior in password/email/URL/phone/number fields, active composition and selection, and Nepali modes; cancellation on touch cancel/panel open/keyboard hide; and second-finger/preemption behavior.
- [ ] 4.4 Capture before/after screenshots and short swipe demo videos and link them in the implementation PR using the repository's screenshot branch convention.
- [ ] 4.5 If a low-end physical Android device is available, repeat the latency/trail check and record the result; otherwise note that gap explicitly in the PR.
