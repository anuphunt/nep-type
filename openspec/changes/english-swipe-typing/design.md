# Design

## Context

See `proposal.md` for motivation and `specs/phone-swipe-typing/spec.md` for the behavior contract.

The repository keeps every production language decision in the shared Rust engine (`engine/`). iOS (`platforms/ios/NepTypeKeyboard`) and Android (`platforms/android/.../ime`) own UI, touch handling, editor ownership and secure-field policy. The existing English vocabulary is `engine/data/english-suggestions.tsv` (about 40,800 spellings with frequency scores) and is already part of the engine build. The engine is also compiled to WebAssembly for the website, so a pure-Rust decoder without native ML runtimes fits the build constraints.

## Goals / Non-Goals

**Goals:**

- Offline, deterministic English glide decoding shared by Android and iPhone keyboards.
- Gesture capture and trail rendering that stay native and keep the existing tap/slide behavior intact.
- No new data files, dictionary pack changes, model downloads, network access or dependencies.
- Safe asynchronous result application and a fast first swipe through layout pre-warming.
- A decoder contract that can be replaced later (for example by a small neural decoder or a Roman-Nepali vocabulary) without rewriting the native UI.

**Non-Goals:**

- Roman Nepali swipe, Devanagari-script swipe or multilingual switching.
- Continuous multi-word swiping, learned personal dictionary, next-word language modelling or a neural decoder in this first change.
- Live candidate preview while the finger is still moving; candidates appear on lift.
- Mac, Windows, Linux, website or tablet keyboard changes.

## Decisions

### Pure-Rust geometric decoder (SHARK2-style)

Use a layout-agnostic template matcher over the existing English vocabulary. Normalize and resample the touch path to 32 arc-length points; prune candidates with start/end key buckets; generate word templates through actual key centres on demand (including a small loop variant for doubled letters); score shape distance, location distance, frequency prior and path-length ratio; return up to ten ranked candidates.

Alternatives considered:

- **FUTO Swipe models:** strong accuracy and an MIT dataset, but the weights use the FUTO Model Weights License with an attribution obligation and the inference library is GPL; integrating it needs ExecuTorch/C++ and conflicts with the engine's shared Rust/WASM build.
- **Train a small CTC model:** promising later (CleverKeys reports about 89% top-1 with a ~2.9 MB model), but it adds a training pipeline, model/I/O dependency and a larger runtime; not needed to validate the feature.
- **AOSP LatinIME / HeliBoard gesture typing:** AOSP does not ship a real gesture decoder; HeliBoard relies on Google's proprietary library.
- **IndicSwipe-v2:** MIT project with Nepali/romanized support, but Android-oriented ONNX + KenLM runtime and its model/data terms need separate review; a later research path, not this engine contract.
- **AnySoftKeyboard-style simple template matcher:** same family, but our implementation is independent Rust code and stays inside the shared engine.

No third-party source code is copied. The evaluation used a local sample of the MIT-licensed FUTO swipe corpus; no corpus is committed or shipped.

### Engine contract and data model

Add JSON operations `swipe` and `swipeWarm` in `engine/src/lib.rs`.

- `swipe` accepts `points` (path coordinates), `keys` (letter and frame `x,y,width,height` in the same coordinate space) and `case` (`lower`, `title`, `upper`). It returns `{ "candidates": [...] }` ranked best first.
- `swipeWarm` accepts the same `keys` geometry and returns `{ "ready": true|false, "words": n }`.
- The decoder owns the parsed lexicon (`OnceLock`) and caches up to four layout indexes by quantized geometry fingerprint; templates are generated on demand rather than stored.
- Words with spaces are excluded; apostrophes/hyphens are normalized to letter keys so contractions such as `don't` are reachable; shorthand entries are excluded; duplicate normalized keys keep the highest-scored form.
- No ABI version change is needed because the JSON query endpoint already exists on every frontend; Swift/Kotlin add thin value adapters only.

### Native gesture capture and trail

Both keyboards use the same gesture rule: start tracking only on a character key when English mode is active, the field is not literal/protected and there is no active composition/selection. Track raw points for decoding (iOS coalesced touches, Android historical samples) and keep a separate smoothed visual path.

- Swipe starts after a path-length threshold `max(40 dp, 1.4 * key width)`; below it the existing tap/slide-to-key behavior applies.
- Hide the key popup and cancel held-key menus when the swipe begins; finish the raw key action normally; ignore extra fingers while one glide owns the touch.
- Draw the trail with quadratic Bézier curves through segment midpoints. Visual points are lightly smoothed (0.55 follow factor) and timed. Each point fades by age over ~650 ms and is dropped after that; the recent tip is ~92% opaque. After lift the trail fades over ~160 ms. Stroke width is 5.5 dp/pt. The engine receives the raw path, not the smoothed visual points.
- A second finger during a glide does not cancel the first; Delete, Space hold and suggestion paging keep their own gesture state.

### Pre-warming, async decoding and ownership guards

- When the letter layout is laid out, both frontends build the letter-key frames and call `swipeWarm` on a background queue/executor, once per distinct geometry. Warm layout index creation measured ~16–21 ms on the tested devices/emulator; warm decodes are ~1–2 ms.
- On lift, capture a generation/request id, field/document identity and context snapshot, then decode on a background serial queue/executor. On the main thread, apply only if the generation still matches, the same field/document and caret context are active, no selection/composition exists, the mode is still English and the field is not literal.
- Android has no document UUID; it guards with `inputGeneration`, the active `InputConnection` context snapshots (`before`/`after`), selection/literal checks and a request counter invalidated by key, Space, Return, Delete, mode switch and input lifecycle changes. iOS guards with the editor identity, `documentIdentifier`, before/after context, composition/selection/literal/mode checks, `swipeRequest` and test editor hooks. Fail closed on any mismatch or unavailable identity.

### Insertion, alternatives and state

- Insert `best + " "` as one edit: one `insertText` on iOS and one `beginBatchEdit`/`commitText`/`endBatchEdit` on Android. This mirrors the proxy behavior already required for Nepali word+space commits.
- Store the swiped word and alternatives with the field identity; validate that the text before the caret still ends in `word + " "` before showing or replacing alternatives. Tap on an alternative deletes the word and its space and inserts the replacement plus one space. Tapping the selected word is a no-op.
- Reuse `Completions.centered`/paging and the existing suggestion bar accessibility controls; `original` is empty so the swiped word is not quoted like a typed Roman token.
- Clear swipe state on typing, Space, Return, Delete, mode/language changes, input lifecycle, selection/caret movement and stale context.
- Auto-capitalization maps Shift state to `title`/`upper`; `Case::written` preserves proper-name spellings (for example `iPhone`, `Nepal`).

### Performance and instrumentation

Measured prototype numbers (host Rust release unless noted):

- First decode including lexicon/layout build: ~5.8 ms; warm decode median ~0.67 ms, p95 ~1.14 ms, p99 ~1.18 ms over 1,600 decodes.
- FUTO sample replay (817 words): top-1 70.5%, top-3 80.3%, top-5 83.4%, ~0.86 ms average.
- Galaxy S22: warm layout build 20.64 ms, decode 1.57–2.29 ms.
- Emulator: warm layout build 16.30 ms, decode 1.09–2.33 ms.
- Before implementing this spec, the profile showed the first swipe could build the index synchronously and decode ran on the main thread; the pre-warm and async/guard tasks address that. No low-end physical Android device was available yet; a manual/budget check remains a follow-up.

Timing instrumentation logs only duration and success/readiness (never typed text, paths or candidates).

## Risks / Trade-offs

- **Accuracy below stock neural keyboards** (~70% top-1 on the local sample vs stock ~90%+): mitigate with ranked alternatives, paging, and a swappable decoder contract; evaluate a compact neural model later if the product needs it.
- **Android field ownership is coarse** (no document UUID): mitigate with generation, context snapshots, selection/literal checks and request invalidation; accept that pathological same-context switches are unverifiable, consistent with existing keyboard guards.
- **First-swipe hitch on low-end devices:** pre-warm on layout; measure on a low-end device and move any remaining work fully off main.
- **iOS keyboard extension memory:** avoid precomputed word templates and keep the index to a few MB; measure extension memory on device.
- **Jank from per-move trail redraw/path rebuild:** use a short time window of points, smooth curves and avoid engine calls until lift; tune if device timing shows issues.
- **Injected-touch tests do not prove real keyboard-extension or third-party-host behavior:** keep SimulatorHost and emulator checks plus real-device manual tasks in the PR.
- **No new third-party data/licence risk:** reuse the existing vocabulary; do not ship the FUTO evaluation sample or its name/licence implications.

## Migration Plan

No data migration. The change is additive and English-only; removing the swipe adapter/engine operations restores the previous keyboard behavior. Existing tap conversion and dictionary fingerprint stay unchanged.

## Open Questions

None required before the spec decision; accuracy target beyond the first English release and any neural upgrade can be decided after real-user evaluation.
