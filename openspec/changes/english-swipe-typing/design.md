# Design

## Context

See `proposal.md` for motivation and `specs/phone-swipe-typing/spec.md` for the behavior contract.

The repository keeps every production language decision in the shared Rust engine (`engine/`). iOS (`platforms/ios/NepTypeKeyboard`) and Android (`platforms/android/.../ime`) own UI, touch handling, editor ownership and secure-field policy. The existing English vocabulary is `engine/data/english-suggestions.tsv` (about 40,800 spellings with frequency scores) and is already part of the engine build. The engine is also compiled to WebAssembly for the website, so a pure-Rust decoder without native ML runtimes fits the build constraints.

The Android `KeyboardView`/`KeyLayout` and iOS `KeyboardViewController`/`KeyLayout` also render tablet/iPad layouts. This design applies swipe to those same full-letter layouts using their actual key frames; no separate tablet/iPad gate is introduced.

## Goals / Non-Goals

**Goals:**

- Offline, deterministic English glide decoding shared by Android and iPhone/iPad keyboards.
- Gesture capture and trail rendering that stay native and keep the existing tap/slide behavior intact.
- No new data files, dictionary pack changes, model downloads, network access or dependencies.
- Safe asynchronous result application, cancellation/error handling and a fast first swipe through layout pre-warming.
- A decoder contract that can be replaced later (for example by a small neural decoder or a Roman-Nepali vocabulary) without rewriting the native UI.

**Non-Goals:**

- Roman Nepali swipe, Devanagari-script swipe or multilingual switching.
- Continuous multi-word swiping, learned personal dictionary, next-word language modelling or a neural decoder in this first change.
- Live candidate preview while the finger is still moving; candidates appear on lift.
- Mac, Windows, Linux or website keyboard changes.

## Decisions

### Pure-Rust geometric decoder (SHARK2-style)

Use a layout-agnostic template matcher over the existing English vocabulary. Normalize and resample the touch path to 32 arc-length points; prune candidates with start/end key buckets; generate word templates through actual key centres on demand (including a small loop variant for doubled letters); score shape distance, location distance, frequency prior and path-length ratio; return up to ten ranked candidates. Invalid/short paths or malformed geometry return an empty candidate list; a missing key means no layout is built.

Alternatives considered:

- **FUTO Swipe models:** strong accuracy and an MIT dataset, but the weights use the FUTO Model Weights License with an attribution obligation and the inference library is GPL; integrating it needs ExecuTorch/C++ and conflicts with the engine's shared Rust/WASM build.
- **Train a small CTC model:** promising later (CleverKeys reports about 89% top-1 with a ~2.9 MB model), but it adds a training pipeline, model/I/O dependency and a larger runtime; not needed to validate the feature.
- **AOSP LatinIME / HeliBoard gesture typing:** AOSP does not ship a real gesture decoder; HeliBoard relies on Google's proprietary library.
- **IndicSwipe-v2:** MIT project with Nepali/romanized support, but Android-oriented ONNX + KenLM runtime and its model/data terms need separate review; a later research path, not this engine contract.
- **AnySoftKeyboard-style simple template matcher:** same family, but our implementation is independent Rust code and stays inside the shared engine.

No third-party source code is copied. The evaluation used a local sample of the MIT-licensed FUTO swipe corpus; no corpus is committed or shipped.

### Engine contract and data model

Add JSON operations `swipe` and `swipeWarm` in `engine/src/lib.rs`.

- `swipe` accepts `points` (path coordinates), `keys` (letter and frame `x,y,width,height` in the same coordinate space) and `case` (`lower`, `title`, `upper`). It returns `{ "candidates": [...] }` ranked best first, or an empty candidate list for invalid/short paths.
- `swipeWarm` accepts the same `keys` geometry and returns `{ "ready": true|false, "words": n }`; `ready: false` is allowed when a layout is incomplete and is not an error.
- The decoder owns the parsed lexicon (`OnceLock`) and caches up to four layout indexes by quantized geometry fingerprint; templates are generated on demand rather than stored.
- Words with spaces are excluded; apostrophes/hyphens are normalized to letter keys so contractions such as `don't` are reachable; shorthand entries are excluded; duplicate normalized keys keep the highest-scored form.
- Case transformation uses the existing `english::written` helper for the three request values: `lower` keeps stored proper-name capitalization (`iPhone`, `Nepal`); `title` capitalizes the first letter unless the form already has its own capitals; `upper` uppercases all letters. Contractions keep their apostrophe form. One-shot Shift resets after a swipe or alternative replacement; Caps Lock remains active.
- No ABI version change is needed because the JSON query endpoint already exists on every frontend; Swift/Kotlin add thin value adapters only. Adapter/FFI failures are caught on the background thread and treated as an empty result, never as an insertion or crash.

### Native gesture capture, multi-touch and trail

Both keyboards use the same gesture rule: start tracking only on a character key when English mode is active, the field is not literal/protected and there is no active composition/selection. Track raw points for decoding (iOS coalesced touches, Android historical samples) and keep a separate smoothed visual path.

- Swipe starts after a path-length threshold `max(40 dp, 1.4 * key width)`. Below it the existing tap/slide-to-key behavior applies. This deliberately means immediately adjacent same-row two-letter words such as `we` or `as` remain slide-to-key and are typed by tapping; this limitation is explicit and tested rather than weakening slide-to-neighbor correction.
- Once the threshold is crossed, the pressed key's highlight, popup and any held-key timer/menu are cancelled. Lifting a glide MUST NOT dispatch `onKey` or the key's touch-up action; only the decoded word may be inserted.
- An active glide owns its touch and is exempt from the existing fast-typing preemption loop. Additional touches on the key grid from another finger are ignored: they neither start another swipe nor preempt/finish/type into the active glide. Delete, Space hold and suggestion paging keep their existing behavior when no glide is active; controls outside the key grid cannot alter the active glide's word.
- `ACTION_CANCEL`, `touchesCancelled`, `cancelTouches`, input-view finish/hide, focus loss and opening emoji/settings/candidate panels discard the active glide without decoding or inserting text and clear the trail/state.
- Hide the key popup and cancel held-key menus when the swipe begins.
- Draw the trail with quadratic Bézier curves through segment midpoints. Visual points are lightly smoothed (0.55 follow factor) and timed. Each point fades by age over ~650 ms and is dropped after that; the recent tip is ~92% opaque. After lift the trail fades over ~160 ms. Stroke width is 5.5 dp/pt. The engine receives the raw path, not the smoothed visual points.
- If decoding returns an empty candidate list or fails, the keyboard inserts nothing, leaves existing text and suggestions unchanged and clears the trail/pending state.

### Pre-warming, async decoding and ownership guards

- When the letter layout is laid out, both frontends build the letter-key frames and call `swipeWarm` on a background queue/executor, once per distinct geometry. Warm layout index creation measured ~16–21 ms on the tested devices/emulator; warm decodes are ~1–2 ms. `ready: false` is ignored safely and retried if the geometry changes.
- On lift, capture a generation/request id, field/document identity and context snapshot, then decode on a background serial queue/executor. On the main thread, apply only if the generation still matches, the same field/document and caret context are active, no selection/composition exists, the mode is still English and the field is not literal.
- Android has no document UUID; it guards with `inputGeneration`, selection/literal/mode checks and a request counter invalidated on every new glide start/completion and every key, Space, Return, Delete, delete-swipe, cursor drag, paste, suggestion/emoji choice, caret/selection change, mode switch and input lifecycle change. It does not compare before/after text snapshots, because browser search/address fields may rewrite after-caret or autocomplete state during the background decode; request invalidation is the authority. iOS guards with the editor identity, `documentIdentifier`, before/after context, composition/selection/literal/mode checks, `swipeRequest` invalidated by the same set of actions plus host selection/text callbacks, and test editor hooks. Fail closed on any mismatch or unavailable identity.

### Insertion, automatic space, alternatives and paging

- Insert `best + " "` as one edit: one `insertText` on iOS and one `beginBatchEdit`/`commitText`/`endBatchEdit` on Android. This mirrors the proxy behavior already required for Nepali word+space commits.
- Set the existing `automaticSpace` state on insertion and on alternative replacement, and keep it until the normal punctuation handler consumes it. Thus `swipe world` then `.` and `swipe world` → tap alternative → `.` both remove the inserted space before writing the mark.
- Store the swiped word and alternatives with the field identity; validate that the text before the caret still ends in `word + " "` before showing or replacing alternatives. A swipe-specific page model anchors `word` first and pages the alternatives in pairs, then centers `word` with `Completions.centered`; the all-suggestions panel lists `[word] + alternatives`. Replacing an alternative deletes the word and its space and inserts the replacement plus one space; the previous word joins the alternatives so it stays one tap away. Tapping the selected word is a no-op.
- iOS replacement MUST reuse the existing `removeText` settling/ownership path and `replacingWord` serialization (the same path as English suggestion replacement), not a naive delete+insert. Android must re-check field/connection/generation, context and selection immediately before its batch replacement edit. A field/caret change during replacement abandons it without touching unrelated text.
- Clear swipe state on typing, Space, Return, Delete, mode/language changes, input lifecycle, selection/caret movement, cancellation and stale context.
- The visual trail is excluded from accessibility; candidates use the existing suggestion bar/panel accessibility labels, selected state and actions.

### Performance and instrumentation

Measured prototype numbers (host Rust release unless noted):

- First decode including lexicon/layout build: ~5.8 ms; warm decode median ~0.67 ms, p95 ~1.14 ms, p99 ~1.18 ms over 1,600 decodes.
- FUTO sample replay (817 words): top-1 70.5%, top-3 80.3%, top-5 83.4%, ~0.86 ms average.
- Galaxy S22: warm layout build 20.64 ms, decode 1.57–2.29 ms.
- Emulator: warm layout build 16.30 ms, decode 1.09–2.33 ms.
- No low-end physical Android device was available yet; a manual/budget check remains a follow-up.

Timing instrumentation logs only duration and success/readiness (never typed text, paths or candidates).

## Risks / Trade-offs

- **Accuracy below stock neural keyboards** (~70% top-1 on the local sample vs stock ~90%+): mitigate with ranked alternatives, paging, and a swappable decoder contract; evaluate a compact neural model later if the product needs it.
- **Android field ownership is coarse** (no document UUID): mitigate with generation, context snapshots, selection/literal checks and request invalidation on every edit/caret path; accept that pathological same-context switches are unverifiable, consistent with existing keyboard guards.
- **Same-row adjacent two-letter words** cannot be swiped without weakening slide-to-key correction: documented limitation, typed by tapping, and tested.
- **First-swipe hitch on low-end devices:** pre-warm on layout; measure on a low-end device and move any remaining work fully off main.
- **iOS keyboard extension memory:** avoid precomputed word templates and keep the index to a few MB; measure extension memory on device.
- **Jank from per-move trail redraw/path rebuild:** use a short time window of points, smooth curves and avoid engine calls until lift; tune if device timing shows issues.
- **Injected-touch tests do not prove real keyboard-extension or third-party-host behavior:** keep SimulatorHost and emulator checks plus real-device manual tasks in the PR.
- **No new third-party data/licence risk:** reuse the existing vocabulary; do not ship the FUTO evaluation sample or its name/licence implications.

## Migration Plan

No data migration. The change is additive and English-only; removing the swipe adapter/engine operations restores the previous keyboard behavior. Existing tap conversion and dictionary fingerprint stay unchanged.

## Open Questions

None required before the spec decision; accuracy target beyond the first English release and any neural upgrade can be decided after real-user evaluation.
