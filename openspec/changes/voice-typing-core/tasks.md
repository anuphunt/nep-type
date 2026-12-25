# Tasks

Work through the groups in order. Every task of groups 1 to 10 can be finished in this
change. Group 11, "Manual and later", waits for people or for another change and does not
hold back archiving this one. Which change covers which requirement is in the design, under
"Which change covers which requirement".

## 1. Vendoring

- [x] 1.1 Add `voice/vendor/manifest.json` pinning Cactus 4.2.2 and the model: for each
  source an ordered list of base addresses and a revision commit; for each Rust target the
  size and SHA-256 of `libcactus.a` and `cactus.h`, or of the wheel and the shared library
  extracted from it; the Cactus `LICENSE`; and a `model` block (id, file, size, SHA-256,
  source, revision, licence and notice files, runtime, language tag, sample rate,
  streaming). Verify the hashes already checked for this change (archives
  macos-arm64 `752bbc33…`, linux-x86_64 `29317053…`, windows-x86_64 `04ae67ce…`; wheels
  macosx x86_64 `add60387…`, win_amd64 `cedadc58…`, win_arm64 `5d5dbb54…`; model
  `af3bf553…`) match.
- [x] 1.2 Add `scripts/fetch-voice-runtime.py` (download to `build/voice-runtime/` in the
  layout of the Platform contract, verify size and hash, extract only the pinned shared
  library from a wheel, stage the model as `voice-model.bin`, atomic rename, reuse a
  verified copy offline) and `scripts/voice-runtime.py check`; add tests for mismatch,
  truncated file, offline reuse, fallback to the next address, a revision that is a branch
  name, and the staged layout.
- [x] 1.3 Update `.gitignore`: add `*.cact`, `voice-model.bin`, `libcactus.*`, the fetch
  directory and `voice/target/`; add an exception for `evaluation/voice/` with its
  fetched-audio directory ignored again. Test with `git check-ignore` that a packaging copy
  and fetched audio are ignored and `evaluation/voice/baseline.json` is not, and that
  `git status` is clean after a fetch.
- [x] 1.4 Add the check that no source outside the manifest, the notices and OpenSpec
  names the model file, its size or its hash.
- [x] 1.5 Add a check that `licenses/` in the staged directory holds both licence files and
  the `NOTICE`, byte-identical to the pinned files, for packaging recipes to copy.

## 2. Voice crate skeleton and stub

- [x] 2.1 Create the `voice/` crate (`neptype-voice`, `rlib`, `staticlib`, `cdylib`) with
  a `build.rs` that reads the manifest (model id, size, hash, runtime library hash),
  links the pinned archive on a target that has one, prepares run-time opening of the
  shared library on a target that uses one, and selects the stub otherwise. The crate
  declares the Cactus functions itself; test the declarations against the pinned
  `cactus.h`.
- [x] 2.2 Write `shared/include/neptype_voice.h` exactly as in the design's Platform
  contract, comments included, with the state codes and error codes as named constants.
  Test that it names neither the model nor the runtime, that no function takes a language,
  that it compiles as C and C++, and that `neptype_voice_abi_version()` returns 1.
- [x] 2.3 Put the runtime behind one internal interface (load, transcribe, optional
  streaming step, reset) with Cactus as its only shipped implementation and a fake one for
  tests, and implement `neptype_voice_model_id()` from the manifest. Test a model swap: a
  build with a second manifest whose model block has another id and hash reports that id
  and refuses the first model, with no source change.
- [x] 2.4 Implement the stub as in the lifecycle table: every function present,
  `supported()` 0, load `-2`, `set_runtime_library` 0, `session_start` NULL with `-2`. Test
  it, and build it for `x86_64-apple-ios`, Android `x86_64` and `i686-pc-windows-msvc`
  with nothing fetched.
- [x] 2.5 Add a test that the typing engine library exports no `cactus_` symbol and that
  all engine tests pass with no model file present.
- [x] 2.6 Add `scripts/build-apple-voice.sh <macosx|iphoneos|iphonesimulator>`, in the shape
  of `scripts/build-apple-engine.sh`: one object per architecture joined with `ld -r`,
  showing only `neptype_voice_` functions, written to
  `build/voice-apple/<platform>/libneptype_voice.a` (the x86_64 simulator slice is the
  stub). Join `voice/apple/bad_function_call.cpp` into it, compiled for macOS 13 and iOS 17.
  Test that its visible symbols all start with `neptype_voice_`, that every import of each
  architecture is in the macOS 11 runtime library or on the reviewed list with its version
  ("Oldest supported Apple system"), and that a macOS and
  an iOS program each link it with `libneptype_engine.a` and `-lc++`; run the macOS one.

## 3. Runtime behaviour kept by tests

The answers are measured and stand in the design's Context. These tests fail if a later
Cactus version behaves differently.

- [x] 3.1 Parse captured outputs of `cactus_transcribe`, `cactus_stream_transcribe_process`
  and `_stop`: text, empty text, a buffer that is too small (one retry at the size named)
  and a failure. Joining the streaming texts gives the full text.
- [x] 3.2 Test with the real model that transcription works after the mapping is dropped,
  that a second `cactus_load` works, that a bad buffer leaves the loaded model usable, and
  that a fixture clip gives the known result as 16 kHz float in [-1, 1].

## 4. Accuracy check: clips and scorer (needs no library)

- [x] 4.1 Create `evaluation/voice/` with the FLEURS Nepali manifest (revision, clip id,
  SHA-256, reference text, CC-BY-4.0 attribution) for the 40 clips of the design's Decision
  10, a fetch step that downloads only the start of the pinned archive into an ignored
  directory and stops on a wrong hash, the generated silence and noise fixtures, and the
  reference text of the 20 read sentences with their accepted spellings.
- [x] 4.2 Write the scorer (normalisation, word error rate with and without numeral
  clips, Latin/Devanagari/wrong counts before and after engine processing with the
  default flags, separate read and held-out scores, false English words, totals only for
  the held-out set, the release mark with its reasons when not met) and
  `scripts/verify-voice-accuracy.sh` with `--update` and `--show-held-out`. Test it on
  stored text, with no library: every scenario of "Voice accuracy check", "How an English
  word is counted", "Release pass mark", "Mixed Nepali-English recordings" and "Silence and
  noise fixtures".
- [x] 4.3 Fetch the private clips by hash from the location in the environment or a local
  folder. In CI: no cache, no artifact, no text of held-out clips in the log, deletion at
  the end, "not run" on pull requests from forks, "pending" while there are no recordings,
  and a run on the main branch after a merge. Test with made-up clips: the pending and
  missing-secret cases, a wrong hash, and that the manifest has no field beyond the allowed
  ones.

## 5. Library: loading, sessions, audio

- [x] 5.1 Implement `load_path` and `load_fd` (read-only mapping, size and SHA-256 check
  against the pin compiled in from the manifest, `cactus_load`, mapping dropped,
  `cactus_set_threads`), `loaded` and `unload`. Test wrong, truncated and missing files, a
  descriptor range inside a larger file, that the descriptor stays open and its position
  unchanged, `-1` from `load_fd` on Windows, and that a load or an unload changes nothing
  in typing.
- [x] 5.2 Implement the session state machine with one session per process, `feed_i16`,
  `feed_f32`, `partial` (state and `audio_ms`), `finish` (with `code` in its JSON, language
  `ne`, whole clip), `cancel`, `destroy`, buffer zeroing, `last_error` with fixed sentences
  and `last_error_code`.
- [x] 5.3 Test every row of the contract's lifecycle table, and: a session before load, a
  rate that is not accepted, busy, a new session after destroy, NULL and negative
  arguments, each with the code it must report; with the fake runtime also a runtime
  failure (`error`, code `-6`, the runtime's message not passed on), empty text (`no_speech`,
  also at the limit), two loads at once, and cancel, partial and unload while `finish` is
  running.
- [x] 5.4 Implement the fixed resampler for 44100 and 48000 Hz, run inside `feed`. Test tone
  frequency, aliasing below a stated bound, identical output for any chunking, and output
  within half of 1/32768 of a double-precision reference, so that two platforms differ by
  at most one step.
- [x] 5.5 Implement the voice gate inside `feed`: pre-roll, trailing trim, minimum-speech
  rule, state codes and the 120 s limit. Test on generated silence, noise, click,
  speech-after-silence, speech after state 2, and the limit with and without speech; that
  the same chunks give the same states; that NaN, infinite and out-of-range floats do not
  end a session; and that 16-bit and float input give the same text.
- [x] 5.6 Add the fixture runner executable (WAV or raw PCM in, result JSON on standard
  output, chunk size and rate options, a mode that prints the 16 kHz samples given to the
  runtime, and a continuous mode that applies the contract's microphone rules: new session
  after state 2, stop after `no_speech`, `limit`, `error`, 8 s of state 0 or 5 minutes),
  used by the checks and by the platform changes. Test the continuous mode with two phrases,
  where the first word of the second is kept, and with 10 minutes of noise, where it must
  stop.
- [x] 5.7 Test with the real model: one sentence gives `ok` with text; a Nepali-only clip
  gives only Devanagari words; the first word after 3 s of silence is kept; path and
  descriptor loads give the same text; the text after unload and load is the same.

## 6. First scores and the streaming measurement

- [x] 6.1 Run FLEURS Nepali and the fixtures through the library, compare with the figures
  in the design's Context, and tune the gate constants against them; record the final
  values in the design. Run the check again after each later task that can change text.
- [x] 6.2 Score the FLEURS set at 16000, 44100 and 48000 Hz and test that the word error
  rates differ from the one at 16000 Hz by no more than 2.0 points.
- [x] 6.3 Implement the streaming path behind a switch of the fixture runner that is not in
  the ABI (the gated audio in 1 s chunks at `finish`), run both paths through the accuracy
  check and record both word error rates. The library keeps whole-clip transcription.

## 7. Engine: transcript processing and insertion

- [x] 7.1 Implement the transcript processor in `engine/src` in the order the design
  gives (number patterns, loanwords, All Nepali spelling through `english_spelling` in lower
  case, digits by mode and flag bit 2, spacing, candidate 0; flags accepted and unknown bits
  ignored) with unit tests for every `voice-text` engine scenario, among them each opening
  and closing character, both straight quotes, `Facebook`, `ok`, and digits alone giving no
  candidate.
- [x] 7.2 Leave the word rules behind flag bits 0 and 1 to the `voice-text-normalization`
  change; add a test that flags 0 changes no word in Nepali + EN and English modes.
- [x] 7.3 Add `neptype_engine_voice_text` with its `flags` argument, the constant
  `NEPTYPE_VOICE_NEPALI_DIGITS` (4), ABI 4 and the header entry. Rust FFI tests: every NULL
  cause in the contract, the 65536-byte limit, and `before` and `after` that are NULL,
  longer than 1 MB or not UTF-8. In the same task change the ABI checks in
  `shared/cpp/neptype_jni.cpp`, `shared/cpp/engine.hpp` and
  `shared/python/neptype_engine.py` to accept 3 or newer, update the header's ABI comment,
  the Python docstring and message, and the assertion in
  `engine/tests/suite/learned_choices.rs`, and run `shared/tests/abi_smoke.py` and
  `parity.py`. Bindings for the new function (Swift, JNI, Python, C++) are added by the
  platform changes; the WebAssembly binding is not changed.
- [x] 7.4 Add `voice_words` to `Snapshot` (left out of the saved state when empty) and the
  composer `voice` action: replace the range from `caret` to `selectionEnd`, record each
  inserted Latin word, shift `overrides` and `applied_spellings` by position without the
  occurrence rule, record the trailing space as `automatic_space`, ignore flag bit 2,
  return `voiceRestore` and `caret`, all in one history entry. `choose_at` removes the
  chosen word's `voice_words` entry in its own history entry. Render in the order `voice_words`,
  `overrides`, `applied_spellings`, context, also where `।` or `.` is chosen.
  Tests: undo, redo, selection restore; text around it with a URL, an emoji and Devanagari
  unchanged; typing the same Roman word after and before a voice insertion; an insertion
  that repeats a word the person had chosen a spelling for, with that choice before and
  after the insertion point; a learned spelling for a dictated word; editing a voice word;
  choosing a spelling for one, then undo, with the other voice words still protected; the
  returned caret with an emoji before the insertion and with a selection; a mode change; digits before and after a mode change; a full stop after `जान्छु` and after
  Latin words only.
- [x] 7.5 Add the composer `voiceRestore` action (one undo step, returned `caret`, no effect
  after another edit) with tests, the caret with an emoji before the text among them.
- [x] 7.6 Add the `voice_text` operation to `engine/src/bin/neptype-conformance.rs` in the
  form of the Platform contract, with tests that it equals `neptype_engine_voice_text`, that
  `language` can be left out, that `result` is `null` for a blank transcript, and that the
  session's state does not change.
- [x] 7.7 Run `bash scripts/verify-accuracy.sh` and confirm the typing baseline is
  unchanged.

## 8. Baseline, offline and nothing-stored checks

- [ ] 8.1 With the engine step in place, measure and commit
  `evaluation/voice/baseline.json` through the library on macOS arm64 and Linux x86_64 (the
  Linux figures from the CI run), with the model's identifier and both paths' word error
  rates; note the difference from the 42.2% Python figure. Test that another model
  identifier fails the check.
- [x] 8.2 Add the import check with its deny list for every pinned Cactus binary (archives
  and shared libraries, including DLL import tables) and for the built library in its linked
  form, where library-opening functions are allowed only on targets with a shared runtime
  library; the named exceptions `dlsym` and `syscall` with their reasons and hashes; and the
  rule that a known import must be seen. Test it with a denied symbol, an exception with
  another hash and a file the tool cannot read. Add the test that the library has one
  library-opening call site taking the configured absolute path, and the dependency-tree
  check.
- [x] 8.3 Add the no-network run (Linux network namespace, macOS sandbox profile) of the
  fixture runner, with the same text as outside it.
- [x] 8.4 Add the no-files run with tracing and an empty temporary home and working
  directory, on macOS and Linux.
- [x] 8.5 Add a test that error messages and anything the library prints contain no
  transcript text, for a session that succeeds, fails and is cancelled.

## 9. Budgets and platform toolchains

- [ ] 9.1 Add measurement modes to the fixture runner (load time with the hash check, time
  from finish to result for 15 s of speech, extra resident memory for a 30 s clip, longest
  `feed` for 1 s of 48000 Hz audio, longest `partial` during `finish`, thread count) and the
  size of the library plus runtime. Record the maintainer's Mac in
  `evaluation/voice/budgets.json` against each budget, with the effect of
  `cactus_set_threads`, and add the CI runners' figures as information only.
- [x] 9.2 Implement `neptype_voice_set_runtime_library` and run-time opening of the
  shared library inside load (hash check, absolute path, local visibility, `-8` on
  failure). Test on each such target: NULL and relative path (`-1`), runtime library
  removed, replaced by a different file, present but refused by the system, no path
  configured, and present; in the failing cases the process continues, typing works and load
  returns `-8`. On a target with the runtime linked in the call returns 0.
- [ ] 9.3 Windows, in CI: with the pinned `win_amd64` and `win_arm64` `libcactus.dll`, run
  the fixture runner, the accuracy check and the import check from the MSVC voice DLL, and
  record the difference from macOS arm64. If it fails, fall back to the static archive
  with an LLVM MinGW build of the voice DLL.
- [x] 9.4 Intel macOS: with the pinned `libcactus.dylib`, run the fixture runner, the
  accuracy check and the privacy checks under Rosetta, in a signed bundle; record the
  difference from macOS arm64, which must be within 1.0 point. If it fails, the x86_64
  slice is the stub.
- [ ] 9.5 Linux, in CI: build the glibc library in a `manylinux2014` container and check that
  no symbol version is newer than 2.17; build the musl one with
  `-C target-feature=-crt-static`. With the four pinned `libcactus.so`, run the fixture
  runner, the accuracy check and the privacy checks on a glibc 2.17 container and a musl 1.2
  container with no libc++ installed, for x86_64 and arm64, and test that both give the same
  text for a clip on the same machine; add the allocator test in a host that uses the system
  C++ library. If it fails, link the static archive with libc++ linked in statically,
  confirm it loads on the oldest glibc the packages support, and remove the musl target from
  the `voice-runtime` spec.
- [x] 9.6 Mobile: build and link the real library into a program for iOS device arm64, iOS
  simulator arm64, Android arm64-v8a and armeabi-v7a, and run the import check on each. The
  platform changes run it on a device or an emulator.
- [ ] 9.7 Add the CI jobs to `.github/workflows/shared-engine.yml`: a `voice` filter
  (`voice/**`, `evaluation/voice/**`, `shared/voice/**`, `shared/include/neptype_voice.h`, the
  voice scripts, `engine/src/**` and the workflow), `voice/**` left out of the filters of
  jobs that do not read it, and every voice job in the `needs` of `all-tests-pass`. On pull
  requests: Linux x86_64, macOS arm64 (only when `voice/**` or the voice scripts changed),
  Windows x86_64, the stub builds and the mobile builds. On the main branch and by hand
  also Linux arm64, Windows arm64 and Intel macOS. They run the voice crate tests,
  `voice-runtime.py check`, the accuracy check, the three privacy checks and the
  measurements.

## 10. Analytics schema and shared wording

- [x] 10.1 Publish the `voice_dictation` event schema (fields, values and the two patterns
  from design Decision 12) as `shared/voice/analytics-schema.json`, with a test helper that
  rejects any payload field or value outside it, words in `app_version` and `model_id`
  included. Test that the pinned model's identifier passes.
- [x] 10.2 Add the Beta label strings in English and Nepali as
  `shared/voice/strings.json`, with the English practice and settings
  texts of design Decision 13, keyed by language, which the platform changes read or
  copy, and a helper that compares a platform's texts with it, knowing the placeholders
  and the variants marked for one platform. Test it with the same texts and with a changed
  one.

## 11. Manual and later

None of these holds back archiving this change. Each names what it waits for. The first public
release of voice typing on any platform needs 11.1 to 11.6; 11.7 and 11.8 can come later.

- [ ] 11.1 Waits for the maintainer's approval of `THIRD_PARTY_NOTICES.md` by name: add the
  Cactus engine, the model with its `NOTICE`, the C++ runtime (LLVM libc++ and its unwinder,
  after confirming its licence text from the LLVM project) and the FLEURS clips.
- [ ] 11.2 Waits for the maintainer: confirm from the licence text shipped in the Cactus
  release that the prebuilt binaries may be redistributed; then upload the pinned Cactus
  files and the model, with their licence and notice files, to the project's storage and put
  the mirror's address first in the manifest.
- [ ] 11.3 Waits for the maintainer (issue 362, and the design's Open Questions): the
  agreement text and the recording instructions, kept with the audio and not in Git;
  private storage and a read-only CI token.
- [ ] 11.4 Waits for 11.3 and the speakers: 5 to 8 speakers with the 20 read sentences and 5
  of their own each; speaker 1's memo cut into clips. Add both sets to the manifest, with
  each reference checked by its speaker and accepted spellings written before any output is
  looked at. When a speaker withdraws, delete the audio, remove the clips and measure the
  baseline again.
- [ ] 11.5 Waits for 11.4: add both scores to the baseline.
- [ ] 11.6 Waits for 11.5 and `voice-text-normalization`: measure the release mark, give the
  maintainer the scores per set and speaker number, and write the confirmed or changed
  percentage into the `voice-quality` spec and the check.
- [ ] 11.7 Waits for 11.5: apply the streaming rule (streaming only if within 2.0 points and
  no fewer Latin-letter English words in the read set), record the choice in the manifest
  and the baseline, and remove the switch, or add the worker thread if streaming is chosen.
- [ ] 11.8 Waits for the maintainer's approval of `shared/README.md` by name: correct the ABI
  number it states.

The privacy policy edit is not a task of this change. The first platform change to ship
a mic key carries the voice typing section, and the first whose app sends the event
carries the analytics sentences (see the `voice-privacy` spec). Speed and memory on real
phones, Windows PCs, Linux machines and Intel Macs are measured by the platform changes.
Starting on macOS 13 and iOS 17 themselves was not run here; the Mac and iOS changes check it.
