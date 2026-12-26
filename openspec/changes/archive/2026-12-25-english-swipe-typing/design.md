# Design

## Context

See `proposal.md` for motivation and `specs/phone-swipe-typing/spec.md` for the behavior contract.

The repository keeps every production language decision in the shared Rust engine (`engine/`). iOS (`platforms/ios/NepTypeKeyboard`) and Android (`platforms/android/.../ime`) own UI, touch handling, editor ownership and secure-field policy. The existing English vocabulary is `engine/data/english-suggestions.tsv` (about 40,800 spellings with frequency scores) and is already part of the engine build. The engine is also compiled to WebAssembly for the website, so a pure-Rust decoder without native ML runtimes fits the build constraints.

Current main also has English autocorrect (#290): in English mode (when Auto-correct English is on and the field allows suggestions) typed letters are kept in a pre-commit composing word (`englishComposition`) until a boundary or choice; a safe correction is highlighted in the bar and applied on Space/Return/closing punctuation, with a restore chip for the corrected word. The design below explicitly integrates with that state rather than ignoring it.

The Android `KeyboardView`/`KeyLayout` and iOS `KeyboardViewController`/`KeyLayout` also render tablet/iPad layouts. Swipe applies to those same full-letter layouts using their actual key frames; no separate tablet/iPad gate is introduced.

## Goals / Non-Goals

**Goals:**

- Offline, deterministic English glide decoding shared by Android and iPhone/iPad keyboards.
- Gesture capture and trail rendering that stay native, preserve non-English/literal behavior, and replace English slide-to-key predictably.
- No new data files, dictionary pack changes, model downloads, network access or dependencies.
- Safe asynchronous result application, cancellation/error handling, autocorrect composition interaction and a fast first swipe through layout pre-warming.
- A local Swipe typing on/off switch, a committed accuracy check with a floor, and a decoder contract that can be replaced later without rewriting native UI.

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

No third-party source code is copied. The evaluation used a local sample of the MIT-licensed FUTO swipe corpus for tuning; no corpus is committed or shipped.

### Engine contract and data model

Add JSON operations `swipe` and `swipeWarm` in `engine/src/lib.rs`.

- `swipe` accepts `points` (path coordinates), `keys` (letter and frame `x,y,width,height` in the same coordinate space) and `case` (`lower`, `title`, `upper`). It returns `{ "candidates": [...] }` ranked best first, or an empty candidate list for invalid/short paths.
- `swipeWarm` accepts the same `keys` geometry and returns `{ "ready": true|false, "words": n }`; `ready: false` is allowed when a layout is incomplete and is not an error.
- The decoder owns the parsed lexicon (`OnceLock`) and one shared, layout-independent word index (normalized key, start/end key buckets and doubled-letter flag) built once; geometry-dependent word templates are generated on demand from the active key centres rather than stored.
- Words with spaces are excluded; apostrophes/hyphens are normalized to letter keys so contractions such as `don't` are reachable; shorthand entries are excluded. Every distinct spelling is kept as a candidate even when forms share a normalized key: `it's`/`its`, `we'll`/`well`, `we're`/`were`, `he'll`/`hell` and `she'll`/`shell` all remain in the lexicon and ranking (duplicate identical forms keep the highest score; output deduplication is by written form only).
- Case transformation uses the existing `english::written` helper for the three request values: `lower` keeps stored proper-name capitalization (`iPhone`, `Nepal`); `title` capitalizes the first letter unless the form already has its own capitals; `upper` uppercases all letters. Contractions keep their apostrophe form. One-shot Shift resets after a swipe or alternative replacement; Caps Lock remains active.
- No ABI version change is needed because the JSON query endpoint already exists on every frontend; Swift/Kotlin add thin value adapters only. Adapter/FFI failures are caught on the background thread and treated as an empty result, never as an insertion or crash.

### Settings off switch

Add a local **Swipe typing** switch (on by default) to the existing keyboard settings panels on Android and iOS, stored with the keyboard's other local settings (never synced or sent). When off:

- `swipeEligible` is false, no trail is drawn, no layout is warmed, no glide starts and no swipe decoder call is made.
- English mode keeps its existing tap and slide-to-key behavior; turning it off clears any active trail/state and invalidates pending swipe requests.
- Turning it on warms the layout when the letter layout is available; no restart is required.

### Native gesture capture, slide-to-key replacement, multi-touch and trail

Both keyboards use the same gesture rule: start tracking only on a character key when Swipe typing is on, English mode is active, the field is not literal/protected and does not disable suggestions, there is no selection and no active composition other than a typed English word awaiting autocorrect (Nepali composition blocks glide), and no held-key menu is open. Track raw points for decoding (iOS coalesced touches, Android historical samples) and keep a separate smoothed visual path.

- Swipe starts after a path-length threshold `max(40 dp, 1.4 * key width)`. The existing slide-to-key gesture only switches keys once the finger is more than 64 dp/pt outside the pressed key. Because the glide threshold is lower, **English mode replaces slide-to-key**: a drag past the glide threshold starts a glide, while a shorter drag (including `w` to adjacent `e`) stays on the originally pressed key and types it on release. Same-row adjacent two-letter words (`we`, `as`) are typed by tapping; this limitation is explicit and tested. In Nepali modes and literal fields, where swipe is off, the existing 64 dp/pt slide-to-key behavior remains unchanged.
- An open held-key menu owns the touch: moving selects menu items and MUST NOT start a glide. Opening the menu cancels any not-yet-started glide trace.
- Once the threshold is crossed, the pressed key's highlight, popup and any held-key timer/menu are cancelled. Lifting a glide MUST NOT dispatch `onKey` or the key's touch-up action; only the decoded word may be inserted.
- An active glide owns its touch and is exempt from the existing fast-typing preemption loop. Additional touches on the key grid from another finger are ignored: they neither start another swipe nor preempt/finish/type into the active glide. Delete, Space hold and suggestion paging keep their existing behavior when no glide is active; controls outside the key grid cannot alter the active glide's word.
- `ACTION_CANCEL`, `touchesCancelled`, `cancelTouches`, input-view finish/hide, focus loss and opening emoji/settings/candidate panels discard the active glide without decoding or inserting text and clear the trail/state, leaving typed composition/restore state untouched.
- Draw the trail with quadratic Bézier curves through segment midpoints. Visual points are smoothed (0.42 follow factor) and timed. Each point fades by age over ~500 ms and is dropped after that; the recent tip is ~45% opaque in the keyboard ink colour. After lift the trail fades over ~140 ms. Stroke width is 3.2 dp/pt. The engine receives the raw path, not the smoothed visual points.
- If decoding returns an empty candidate list or fails, the keyboard inserts nothing, leaves existing text, suggestions, composition and restore state unchanged and clears the trail/pending state.

### Integration with English autocorrect (#290)

English autocorrect keeps typed English words in pre-commit composing text until a boundary/choice, shows a pending correction in the bar, and offers a restore chip after a boundary correction. Swipe integrates as follows:

- **Starting a glide while a typed English word is composing:** allowed. Decoding still runs off-main while the typed word remains composing. On a successful, guard-passing swipe result, the keyboard first commits that typed word **as typed** plus one space using the existing safe English composition commit path (Android `commitEnglishBoundary`/ownership check; iOS `commitEnglishComposition`/mark-state check), discarding its pending automatic correction and offering no restore chip; it then inserts the swiped word plus one space. If the swipe is cancelled, empty, fails or is stale, the typed composition, pending correction and restore chip are left untouched.
- **Standalone `i` stays as typed:** because the commit is as typed and pending corrections are discarded, tapping `i` and then swiping `am` produces `i am ` rather than `I am `; this is intentional (Space after a standalone `i` still writes `I`) and is tested explicitly.
- **Swiped words are never auto-corrected and never get the restore chip:** the decoder returns already-ranked words and alternatives are the correction UI. No second autocorrect pass runs on a swiped word or a tapped alternative.
- **Restore chip active before a swipe:** a successful swipe result dismisses the restore offer while keeping the corrected word, then inserts the swiped word and shows its alternatives. A cancelled/failed swipe leaves the restore chip as it was.
- **Bar precedence:** while a swipe result is active, the swiped word + alternatives own the suggestion bar and hide the English typed/pending/restore state. Since a successful swipe first commits any typed composition and dismisses any restore chip, those states do not overlap with the swipe bar. After the swipe state clears (typing/Space/Return/Delete/selection/mode change), normal English autocorrect/suggestion bar state resumes.
- Swipe eligibility allows starting over a typed English composition as above, but rejects literal/protected fields, fields where the host disables suggestions (Android `InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS`/suggestions-off input type, iOS autocorrection `.no`/suggestions off), selection, held-key menus and Nepali composition. The typed composition commit happens only when a result is actually applied, never on touch-down.

### Pre-warming, async decoding and ownership guards

- Only while English mode is active, the field allows suggestions and Swipe typing is on, both frontends build the active letter-key frames and call `swipeWarm` on a background queue/executor when the English letter layout is available; the shared word index is layout-independent and built once (subsequent warm calls reuse it), with geometry-dependent templates generated per decode. No `swipeWarm` call is made in Nepali + EN, All Nepali, literal/protected fields, fields with suggestions off, or with Swipe typing off. Warm index creation measured ~16–21 ms on the tested devices/emulator; warm decodes are ~1–2 ms. `ready: false` is ignored safely and retried if an eligible English geometry later becomes available.
- On lift, capture a generation/request id, field/document identity and current context, then decode on a background serial queue/executor. On the main thread, apply only if the generation still matches, the same field/document and caret context are active, there is no selection or active Nepali composition (and any typed English composition state is still exactly what was captured), the mode is still English, Swipe typing is still on, the field still allows suggestions and the field is not literal.
- Android has no document UUID; it guards with `inputGeneration`, selection/literal/mode/setting/suggestions checks and a request counter invalidated on every new glide start/completion and every key, Space, Return, Delete, delete-swipe, cursor drag, paste, suggestion/emoji choice, caret/selection change, mode switch, setting change, field/suggestions change and input lifecycle change. It does not compare before/after text snapshots, because browser search/address fields may rewrite after-caret or autocomplete state during the background decode; request invalidation is the authority. iOS guards with the editor identity, `documentIdentifier`, before/after context, composition/selection/literal/mode/setting/suggestions checks, `swipeRequest` invalidated by the same set of actions plus host selection/text callbacks, and test editor hooks. Fail closed on any mismatch or unavailable identity.

### Insertion, automatic space, alternatives and paging

- Before inserting, inspect the text immediately before the caret (after any typed-composition commit or restore dismissal). If it is non-empty and its last character is not whitespace and is not an opening bracket or opening quote (`(`, `[`, `{`, `<`, `“`, `‘`, `«`, `「`, `『`, `（`, `《`, `〈`; straight `"`/`'` count as opening only at the start of text or immediately after whitespace or an opening bracket, while `"hello"` and `dogs'` still need a leading space), insert one leading space with the word and trailing space (`" " + best + " "`); otherwise insert `best + " "`. Insert that text as one edit: one `insertText` on iOS and one `beginBatchEdit`/`commitText`/`endBatchEdit` on Android. This prevents joined words after non-whitespace text (`hello,` + swipe `world` → `hello, world `; with Auto-correct English off, `I` + swipe `am` → `I am `) while adding no extra space at the start of a field, after whitespace or after an opening bracket/quote (`(` + swipe `world` → `(world `). When a typed English composition must be committed first, commit the typed word + space via its safe path (which leaves trailing whitespace, so no extra leading space is added), then insert the swiped word + space; do not leave a partial mark if either ownership check fails.
- Set the existing `automaticSpace` state on insertion and on alternative replacement, and keep it until the normal punctuation handler consumes it. Thus `swipe world` then `.` and `swipe world` → tap alternative → `.` both remove the trailing inserted space before writing the mark; any leading separator remains untouched.
- Store the swiped word and alternatives with the field identity; validate that the text before the caret still ends in `word + " "` before showing or replacing alternatives. A swipe-specific page model anchors `word` first and pages the alternatives in pairs, then centers `word` with `Completions.centered`; the all-suggestions panel lists `[word] + alternatives`. Replacing an alternative deletes the word and its trailing space and inserts the replacement plus one trailing space, preserving any leading separator; the previous word joins the alternatives so it stays one tap away. Tapping the selected word is a no-op.
- iOS replacement MUST reuse the existing `removeText` settling/ownership path and `replacingWord` serialization (the same path as English suggestion replacement), not a naive delete+insert. Android must re-check field/connection/generation, context and selection immediately before its batch replacement edit. A field/caret change during replacement abandons it without touching unrelated text.
- Clear swipe state on typing, Space, Return, Delete, mode/language changes, input lifecycle, selection/caret movement, cancellation, setting off and stale context.
- The visual trail is excluded from accessibility; candidates use the existing suggestion bar/panel accessibility labels, selected state and actions.

### Committed accuracy check

Add a committed, project-authored accuracy check under `evaluation/english-swipe/` so CI and contributors can measure regressions without the local FUTO corpus:

- A deterministic script/fixture evaluates a fixed sample of at least 1,000 English words drawn across the **whole eligible vocabulary** (fixed seed, stratified by word length and frequency band so frequent, mid-frequency, rare/tail and contraction forms are covered), not only the top-frequency slice. Paths use the active QWERTY key frames and two trace sets: clean centre paths for sanity, and finger-like traces with realistic noise (dense event cadence, start/end offsets inside keys, per-key jitter, gentle curved segments and hand tremor, overshoot at turns and loops for doubled letters). All synthetic traces are project-authored; no third-party data is committed.
- Add a small committed set of hand-recorded traces captured on the Android and iOS keyboards for test words only (never user data), replayed unchanged with expected words as a separate accuracy check.
- The checker runs the engine swipe decoder over the synthetic and hand-recorded traces and enforces a committed floor calibrated near the recorded baseline of the realistic sample (top-1 and top-3 floor set within a small margin—around 1–2 percentage points—of the measured baseline, recorded in `evaluation/english-swipe/`), so ordinary regressions fail. Clean-path sanity checks cover known words (`hello`, `world`, `computer`, doubled letters, contractions including shared-key forms `it's`, `we'll`, `we're`, `he'll`, `she'll`). The floor may only be raised for an intended improvement and is wired into the local/CI verification path.
- The local FUTO sample replay remains a non-committed tuning aid; the implementation PR reports both the committed synthetic/hand-recorded check and the local replay numbers separately.

### Performance and instrumentation

Measured prototype numbers (host Rust release unless noted):

- First decode including lexicon/layout build: ~5.8 ms; warm decode median ~0.67 ms, p95 ~1.14 ms, p99 ~1.18 ms over 1,600 decodes.
- FUTO sample replay (817 words): top-1 70.5%, top-3 80.3%, top-5 83.4%, ~0.86 ms average.
- Galaxy S22: warm layout build 20.64 ms, decode 1.57–2.29 ms.
- Emulator: warm layout build 16.30 ms, decode 1.09–2.33 ms.
- No low-end physical Android device was available yet; a manual/budget check remains a follow-up.

Timing instrumentation logs only duration and success/readiness (never typed text, paths or candidates).

## Risks / Trade-offs

- **Accuracy below stock neural keyboards** (~70% top-1 on the local sample vs stock ~90%+): mitigate with ranked alternatives, paging, the committed accuracy floor, and a swappable decoder contract; evaluate a compact neural model later if the product needs it.
- **Android field ownership is coarse** (no document UUID): mitigate with generation, selection/literal/setting checks and request invalidation on every edit/caret path; accept that pathological same-context switches are unverifiable, consistent with existing keyboard guards.
- **Same-row adjacent two-letter words** cannot be swiped without weakening slide-to-key correction: documented limitation, typed by tapping, and tested. English slide-to-key is intentionally replaced by swipe; non-English/literal slide-to-key remains.
- **Autocorrect composition overlap** could lose text or create a stale restore chip: mitigate by committing typed composition as typed + space only on a successful guarded swipe, never auto-correcting swiped words, and clearing/restoring state on cancel/failure. A deliberate consequence is that standalone `i` stays lowercase before a swiped word (`i am `); Space still writes `I`.
- **Joined text after punctuation or non-whitespace text** could produce `hello,world` or `Iam`: mitigate by checking the character before the caret and prepending one space as part of the single swipe insertion when needed, preserving leading separators across alternative replacement.
- **Whole-vocabulary accuracy is lower than top-frequency demos:** mitigate by sampling the full lexicon with realistic noise, recording hand traces and setting the floor near the measured baseline so regressions are visible.
- **First-swipe hitch on low-end devices:** pre-warm on layout; measure on a low-end device and move any remaining work fully off main.
- **iOS keyboard extension memory:** avoid precomputed word templates and keep the index to a few MB; add an explicit memory measurement task on device/simulator before release.
- **Jank from per-move trail redraw/path rebuild:** use a short time window of points, smooth curves and avoid engine calls until lift; tune if device timing shows issues.
- **Injected-touch tests do not prove real keyboard-extension or third-party-host behavior:** keep SimulatorHost and emulator checks plus real-device manual tasks in the PR.
- **No new third-party data/licence risk:** reuse the existing vocabulary; do not ship the FUTO evaluation sample or its name/licence implications.

## Migration Plan

No data migration. The change is additive, English-only and switchable off; removing the swipe adapter/engine operations or turning the switch off restores the previous keyboard behavior. Existing tap conversion, autocorrect and dictionary fingerprint stay unchanged.

## Open Questions

None required before the spec decision; accuracy target beyond the first English release and any neural upgrade can be decided after real-user evaluation.
