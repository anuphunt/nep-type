# Design

## Context

NepType converts typed Roman Nepali on the device. The maintainer has decided to add
on-device voice typing on iOS, Android, macOS, Windows and Linux. Six changes are written
in parallel: this parent change (everything shared) and one change per platform. The
model (Shruti Nepali, `shruti-nepali.cact`) and the runtime (Cactus 4.2.2 prebuilt static
libraries) are already chosen and are not reopened here.

Facts this design rests on. Each is marked **verified** (checked for this change on
2026-12-24), **measured** (by the maintainer's earlier experiment, or for this change where
it says so) or **unverified**.

- **Verified, `cactus.h` 4.2.2** (SHA-256 `79d1afac…bab1b`, identical for every platform
  folder). The API is process-global: there are no handles. `cactus_load(bytes, n)` takes
  the model as a memory buffer, not a path. `cactus_transcribe(pcm, samples, language,
  keywords, word_timestamps, out, cap)` and `cactus_stream_transcribe_process(pcm, samples,
  language, keywords, out, cap)` / `cactus_stream_transcribe_stop(out, cap)` take 32-bit
  float PCM. `cactus_last_error()` is global. There is `cactus_reset()` but **no unload
  function**.
- **Verified, Cactus documentation (`llms.txt`)**: audio is 16 kHz mono float in [-1, 1];
  whole-clip transcription runs one pass up to 30 s and is windowed beyond that; streaming
  takes chunks of about a second, re-transcribes the last seconds on every chunk and
  commits what two passes agree on, returning committed text plus an unconfirmed pending
  tail. Sounds other than silence can still come out as text, and Cactus itself advises a
  voice activity detector in front of the microphone.
- **Measured for this change** (2026-12-24, Apple M3 Pro, a small C program linked with the
  `macos-arm64` archive, run with network and file writes denied):
  - `cactus_load` copies the buffer: transcription still works after the mapping is gone.
    It may be called again in one process. A bad buffer returns -1 and leaves the earlier
    model usable. It took 0.09 s the first time and 0.006 s after that.
  - `cactus_reset` releases nothing that can be measured, and the model stays loaded.
  - Memory went from 3.3 MB to 35 MB after load and 51–57 MB after transcribing.
  - `cactus_transcribe` returns the token count or -1 and writes
    `{"text":"…","language":"ne","ttft_ms":21.7,"decode_tps":902.0}`. Digital silence gives 0
    and empty text. A buffer that is too small gives -1 and the message
    `output buffer is too small: N bytes needed`.
  - `cactus_stream_transcribe_process` returns the number of words it committed and writes
    `text`, `words`, `pending`, `language`, `received` and `pass_ms`; `_stop` writes the same
    shape. `text` holds only the words committed by that call, to be joined with a space.
  - Nothing was seen printed, and nothing failed with file writes denied.
  - Word error rate through the C calls, whole clips, 40 FLEURS Nepali clips (448.2 s): 41.75%
    of 697 words, 35.44% of 522 words without the clips that contain numerals, in 4.4 s.
- **Measured for this change, through the voice library** (same Mac, same 40 clips, gate and
  resampler included; word error rate, and in brackets without the numeral clips):
  - whole clip 40.60% (34.67%), 2.4 s spent in `finish` in total;
  - streaming calls in 1 s chunks 41.75% (35.82%), 20.2 s in total;
  - whole clip from 48000 Hz copies 41.75% and from 44100 Hz copies 41.61%, both within 2.0
    points of 16000 Hz. The copies are made by the fixture runner.
- **Unverified**: how streaming writes English words in mixed speech, which needs the
  recordings.
- **Verified, oldest Apple systems**: the pinned Apple archives (macOS arm64, iOS device and
  iOS simulator) were compiled for system 27.2. They need the destructor and the vtable of
  `std::bad_function_call` from the system's C++ library, which has them only since macOS
  15.4 and iOS 18.4. NepType supports macOS 13 and iOS 17, where an app that links the
  archive as it is would not start at all. Every other import is also used by the Intel
  `libcactus.dylib`, which is built for macOS 11, except four that are old:
  `___chkstk_darwin`, `___dso_handle`, `_bzero` and `_sysctlbyname`.
- **Verified, release 4.2.2 contents**: static libraries exist for `ios-arm64`,
  `ios-sim-arm64`, `macos-arm64`, `android-arm64`, `android-armv7`, `android-riscv64`,
  `linux-x86_64`, `linux-arm64`, `linux-armv7`, `linux-riscv64`, `linux-mipsel`,
  `windows-x86_64`, `windows-arm64`, `tvos-arm64`, `watchos-arm64`, plus `wasm`. There is
  none for Intel macOS, the Intel iOS simulator, Android x86_64 or 32-bit Windows. NepType
  ships all four of those today (universal Mac app, `x86_64-apple-ios` simulator slice,
  Android `x86_64` ABI, `i686-pc-windows-msvc`).
- **Verified, source availability**: `github.com/cactus-compute/cactus` holds the Python
  package only (156 files, no C or C++ engine source). The release manifest's
  `source_commit` `c5cd318b…` does not exist in that repository, and
  `Cactus-Compute/needle3` on Hugging Face holds weights only. **Cactus cannot be built
  from public source for the missing targets.** The only route to them is asking Cactus
  Compute to publish more targets.
- **Verified, symbol inspection** of every pinned Cactus binary, archive and shared library
  (hashes match the release manifest): no socket, DNS, HTTP, TLS, process-spawning or
  library-opening symbol is imported. They do import `fopen`, `fread`, `fwrite`, `fclose`
  and some `remove`; a run with all file writes denied works, and on Linux the CPU layout is
  read from `/sys`. They must be read with LLVM's tools: the `nm` of macOS prints nothing
  for a `.so` or `.dll`, which looks the same as a clean file.
- **Verified, two imports that need a reason**: both glibc `libcactus.so` files import
  `dlsym`, and all four Linux ones import `syscall`. In the machine code, `dlsym` is called
  once, on what is already loaded, for `__cxa_thread_atexit_impl` (part of the C++
  runtime). `syscall` is called only for `arch_prctl` (a processor feature) and `gettid` on
  x86_64, and for `gettid` and `rt_sigprocmask` on arm64. Neither opens a library nor
  reaches the network.
- **Verified, toolchains**: the Windows archive is built with LLVM MinGW (libc++ symbols
  `_ZNSt3__1…`, `__gxx_personality_seh0`, `___chkstk_ms`), so it cannot be linked into an
  MSVC binary such as the current `x86_64-pc-windows-msvc` engine DLL. The Linux archive
  also uses libc++, not libstdc++, and imports glibc-only symbols (`__isoc99_fscanf`).
- **Verified, Python wheels of release 4.2.2** (inspected, hashes match the release
  manifest): the release also carries the engine as a shared library
  inside `cactus_runtime` wheels. `macosx_11_0_x86_64` holds `libcactus.dylib` for Intel
  macOS (minimum macOS 11.0, depends only on the system libc++ and libSystem).
  `win_amd64` and `win_arm64` hold `libcactus.dll` with libc++ linked in, importing only
  KERNEL32 and the Universal C Runtime. All three export exactly the `cactus.h`
  functions as plain C symbols and import no networking, process or library-opening
  function; they import `fopen`, `fwrite` and `remove` like the archives. The four Linux
  wheels (`manylinux2014` and `musllinux_1_2`, each for x86_64 and aarch64) hold
  `libcactus.so` with the C++ runtime linked in: the glibc ones need only libc, libm,
  libpthread and libdl at glibc 2.17 or newer, and the musl ones need only musl's
  `libc.so`. They export the same 14 `cactus_` functions, import no networking, process
  or library-opening function, and import `fopen`, `fwrite`, `remove` and `mmap`. They
  also export the C++ `operator new` and `operator delete` symbols. The
  `macosx_11_0_arm64` wheel was not inspected. There is no wheel for 32-bit Windows,
  Android or iOS.
- **Measured for this change, Intel macOS under Rosetta**: `libcactus.dylib` opens with
  `dlopen` and transcribes. Word error rate 42.04% (36.21% without numeral clips) against
  41.75% on arm64; 10 of the 40 clips differ in some word, so the same text on different
  processors cannot be promised. It took 378 s for 448 s of audio, which says nothing about
  the speed of a real Intel Mac. Through the voice library, in a signed app whose signing
  changed the file, it is 40.75% (35.25%), 0.15 points from arm64; with network and file
  writes denied the text is the same.
- **Measured in CI, on hosted virtual machines**, through the voice library with whole clips
  (word error rate, and without numeral clips): Intel Mac 39.89% (34.29%); Windows x86_64
  40.89% and 41.03% (34.87%) in two runs; Windows arm64 40.89% (35.44%); Linux x86_64 41.32%
  (35.44%) on glibc 2.17 and 40.75% (34.87%) on musl; Linux arm64 40.75% (34.87%) and 40.89%
  (35.44%). All are within 1.0 point of macOS arm64 (40.60%), and no fixture gave text. Some
  words differ between machines, and on one machine between glibc and musl: the pinned
  `libcactus.so` files take `powf` and `hypotf`, on x86_64 also `expf`, `sinf`, `tanhf` and
  others, from the system's C library. So the two Linux builds are not held to the same
  text (the maintainer's decision): they must pass the runtime the same audio, and each must
  stay within the accuracy rule. In CI that audio was bit for bit the same
  on both processors. 15 s of speech finished in 0.2 s to 1.0 s, on the Intel Mac in 0.8 s
  and 1.8 s in two runs, where `feed` also took 1.15 ms once, above its 1 ms budget; it shares
  its processor, so a real Intel Mac has to be tried. Extra memory was 70 to 72 MB; it
  was not measured on Windows and musl, where the runner has no way to read it.
- **Verified, telemetry**: the Python package has a telemetry module that posts usage
  counts; that explains the network warning seen in the experiment. NepType does not use
  the Python package.
- **Verified, model repository**: `shruti-nepali.cact` is 29,659,439 bytes, SHA-256
  `af3bf553a1448a468a376e491eedfaf5f53ee16ed9c6855173baa3d6c21aa7a0`; the repository
  carries `LICENSE` (Apache-2.0) and `NOTICE`. `config.json` lists languages `ne` and `en`.
- **Measured** (Mac, Python package, language `ne`, whole clips): 42.2% word error rate on
  40 FLEURS Nepali clips (35.8% without clips containing numerals); 448 s of audio in
  3.8 s; model load 3.3 s; on a 66 s mixed recording 21 of 29 English words in Latin
  letters, 5 as the right word in Devanagari (फोन, कल, प्रोजेक्ट, वाइफाइ, फेसबुक), 3 wrong;
  no punctuation; numbers as words; script of a word can flip with segmentation; a 0.8 s
  near-silent clip produced "हजुर हजुर"; automatic language detection sometimes writes
  Nepali in Latin letters. The model's authors report 64 MB peak memory on a 2021 Android
  phone; iOS is untested by them.
- **Verified, typing engine**: its ABI is already 3 (learned word choices). The JNI, C++ and
  Python adapters each refuse any number but 3.
- **Verified, engine data**: `engine/data/english-nepali.tsv` (built by
  `scripts/build-english-nepali.py`, embedded as `dictionary::ENGLISH_NEPALI`) has 42,376
  English words with their Nepali spelling. Read backwards it gives 33,795 distinct
  Devanagari spellings, of which 3,477 map to more than one English word (फोन → faughn,
  fauna, fawn, fone, phone; कल → call, cul, cull, …). Nothing in the engine says whether a
  Devanagari spelling is *only* an English loanword: कल is also an ordinary Nepali word.
  The 231 pairs in `data/sources/english-nepali-reviewed.tsv` are reviewed by hand.

## Platform contract

This section is what the five platform changes build on. It changes only through this
change's spec files; a platform change that needs something else here says so in its own
open questions instead of working around it.

### What the core gives a platform

1. **One voice library**, `neptype_voice` (static and shared, per platform), with the C
   header `shared/include/neptype_voice.h`. For Apple platforms
   `scripts/build-apple-voice.sh <macosx|iphoneos|iphonesimulator>` writes
   `build/voice-apple/<platform>/libneptype_voice.a`; a program that links it also links the
   system's C++ library (`-lc++`). It is separate from the typing engine library
   and its header. No platform includes `cactus.h` or calls a `cactus_` function itself.
2. **The staged runtime files** in `build/voice-runtime/`, fetched and hash-checked by
   `scripts/fetch-voice-runtime.py`, for the platform's packaging step to copy: the model
   as `voice-model.bin`, the licence and notice files, and on targets that use one the
   Cactus shared library (`libcactus.dylib`, `libcactus.dll` or `libcactus.so`). The layout
   is fixed:

   ```text
   build/voice-runtime/voice-model.bin
   build/voice-runtime/licenses/RUNTIME-LICENSE
   build/voice-runtime/licenses/MODEL-LICENSE
   build/voice-runtime/licenses/MODEL-NOTICE
   build/voice-runtime/<rust target>/libcactus.a and cactus.h        (runtime linked in)
   build/voice-runtime/<rust target>/libcactus.dylib, .dll or .so    (shared library)
   ```

3. **Text post-processing in the typing engine**: one new engine call that turns the raw
   transcript into the text to insert for the current typing mode and surrounding text.
4. **Test tools**: a recorded-audio fixture runner so a platform can test its glue without
   a microphone, and the offline and no-files checks it must also pass with its packaged
   library.

### Voice library C ABI (version 1)

All strings are UTF-8. Returned `char *` values are owned by the caller and freed with
`neptype_voice_string_destroy`; `const char *` values are not. Functions never call back into
the platform.

```c
uint32_t neptype_voice_abi_version(void);       /* 1 */
/* Identifier of the model this build is pinned to, "<model-id>@<revision>".
 * Static string; do not free. For bug reports and content-free analytics. */
const char *neptype_voice_model_id(void);
int32_t  neptype_voice_supported(void);         /* 1 real build, 0 stub build */

/* Targets that use a shared runtime library (macOS x86_64, Windows, Linux): give its
 * absolute path inside the app package, before load. Only checks that the file exists and
 * is readable; nothing is loaded yet. Returns 0, -1 for NULL or a relative path, or -8 if
 * the file is missing or unreadable. A later call replaces the path until a load has
 * opened the library; after that it changes nothing.
 * On targets with the runtime linked in, and in a stub build, it does nothing and
 * returns 0. */
int32_t  neptype_voice_set_runtime_library(const char *absolute_path);

/* Off the UI thread (budget: 4 s). Returns 0 or an error code. This is also where the
 * shared runtime library, if any, is opened.
 * When a model is loaded already the file is still checked: the pinned file returns 0
 * without loading again, any other file returns -4 and the loaded model stays. A load
 * that runs at the same time as another waits for it. */
int32_t  neptype_voice_load_path(const char *model_path);
/* The same from an open descriptor. The caller keeps the descriptor and may close it as
 * soon as this returns; its file position is neither used nor changed. Returns -1 on
 * Windows: use neptype_voice_load_path there. */
int32_t  neptype_voice_load_fd(int32_t fd, int64_t offset, int64_t length);
int32_t  neptype_voice_loaded(void);            /* 1 or 0 */
/* Cancels a live session, waits for a running transcription and marks the model
 * unloaded. Does not give the memory back. The cancelled session must still be destroyed. */
void     neptype_voice_unload(void);

/* One session at a time per process. sample_rate: 16000, 44100 or 48000. NULL on error. */
void    *neptype_voice_session_start(uint32_t sample_rate);
/* Mono PCM. Prepares the audio and returns within 1 ms for 1 s of audio; never waits for
 * transcription, so it is safe to call from the capture thread.
 * samples may be 0. Returns a state code >= 0 or an error code < 0. */
int32_t  neptype_voice_session_feed_i16(void *session, const int16_t *pcm, int32_t samples);
int32_t  neptype_voice_session_feed_f32(void *session, const float *pcm, int32_t samples);
/* Snapshot for display only, never for insertion. JSON, see below. Does not block. */
char    *neptype_voice_session_partial(void *session);
/* Ends capture, transcribes on the calling thread and returns JSON. Call off the UI
 * thread. A second call returns the same result. */
char    *neptype_voice_session_finish(void *session);
/* Ends capture and discards everything. Never waits. finish after cancel reports
 * "cancelled". May be called from another thread while finish is running; finish then
 * returns "cancelled". cancel after finish has returned changes nothing. */
void     neptype_voice_session_cancel(void *session);
/* Frees the session. Never while another thread is inside a call on it: cancel, let finish
 * return, then destroy. NULL is ignored. */
void     neptype_voice_session_destroy(void *session);

/* Code and text of the last failure on this thread; valid until its next call. The text
 * is a fixed sentence of this library, never what was said and never a third party's. */
int32_t  neptype_voice_last_error_code(void);
const char *neptype_voice_last_error(void);
void     neptype_voice_string_destroy(char *value);
```

Feed state codes: `0` waiting for speech, `1` speech in progress, `2` end of speech (the
person has been silent for 2.0 s after speaking; the platform normally calls finish),
`3` length limit reached (the session accepts no more audio; the platform calls finish).

Error codes: `-1` invalid argument, `-2` unsupported build, `-3` model not loaded,
`-4` model file missing, unreadable or not the pinned model, `-5` busy (a
session already exists), `-6` runtime error,
`-7` session already finished or cancelled, `-8` runtime library missing, not the pinned
file or not loadable. A function that returns NULL sets the code read by
`neptype_voice_last_error_code`.

`partial` JSON: `{"state":0|1|2|3,"committed":"…","pending":"…","audio_ms":1234}`.
`committed` and `pending` may both stay empty for the whole session (see Decision 4).

`finish` JSON: `{"status":"ok"|"no_speech"|"limit"|"cancelled"|"error","code":0,"text":"…","audio_ms":1234,"speech_ms":900}`.
`code` is 0 or the error code when status is `error`. `text` is the raw transcript: no
leading or trailing space, no post-processing. It is never empty for `ok` and `limit`, and
always empty for every other status. When there is nothing to insert, because there was too
little speech or because the model gave no text, the status is `no_speech`, also at the
length limit.

**Lifecycle.** What each call does in a state that is not the ordinary one:

| Case | Result |
| --- | --- |
| load, pinned file, model already loaded | 0, nothing is loaded again |
| load, other file, model already loaded | `-4`; the loaded model stays and `loaded` stays 1 |
| load, wrong file, nothing loaded | `-4`; `loaded` is 0 |
| two loads at the same time | the second waits, then returns as if the model was loaded |
| load while a session is live | as above; the session is not affected |
| unload while a session is live | the session is cancelled; its handle stays valid and must be destroyed. Waits for a running transcription |
| `session_start` after unload, old session not destroyed | NULL, `-3`; after a new load NULL, `-5` until it is destroyed |
| load after unload | the file is checked and the model is loaded again |
| `cancel` while `finish` runs | returns at once; `finish` returns `cancelled` when the running transcription ends |
| `cancel` after `finish` returned | nothing; `finish` keeps its result |
| `finish` twice | the same JSON, no second transcription |
| `feed` after `finish` or `cancel` | `-7`, the audio is dropped |
| `feed` after the length limit | `3`, the audio is ignored |
| `destroy` without `finish` | ends the session and discards everything, without waiting |
| `destroy` while another thread is inside a call on that session | not allowed; the platform must not do it |
| NULL session | `-1`, or NULL from `partial` and `finish`; `cancel` and `destroy` do nothing |
| stub build | `supported` 0, `set_runtime_library` 0, load `-2`, `loaded` 0, `session_start` NULL with `-2`; `model_id` still gives the pinned identifier |

### Engine call for the transcript (typing engine ABI 4, additive)

```c
/* raw: finish().text. before/after: text around the caret (may be empty).
 * mode: 0 Nepali + EN, 1 English, 2 All Nepali.
 * flags: bit 2 (value 4) = write digits as Nepali digits (०-९) in All Nepali mode; the
 * platform passes its effective Nepali digits setting here. Bits 0 and 1 are reserved
 * for the word rules of the `voice-text-normalization` change (loanwords to English,
 * number words to digits). Unknown bits are ignored.
 * Returns a result, freed like any other result of the engine:
 * output = exact text to insert (spacing included); candidate 0 = the same text built
 * from the unchanged transcript when a word was changed, else no candidates. Digits
 * written in the other script alone are not a changed word.
 * before and after may have any length and may be NULL (empty); bytes in them that are
 * not UTF-8 are tolerated.
 * NULL when raw is NULL, empty, only spaces, not UTF-8 or longer than 65536 bytes, when
 * engine is NULL, or when mode is not 0, 1 or 2. */
void *neptype_engine_voice_text(void *engine, const char *raw, const char *before,
                                const char *after, int32_t mode, uint32_t flags);
```

If this returns NULL for a `raw` that is not blank, the platform inserts `raw` itself, with no
processing, so that nothing said is lost.

The typing pads insert through the composer instead, with two new composer actions in
the composer's existing action shape:

- `{"op":"voice","raw":"…","flags":3,"caret":…,"selectionEnd":…}` does the same
  processing, replaces the range from `caret` to `selectionEnd` (equal when nothing is
  selected) and records one undo step. It ignores flag bit 2: the document keeps 0–9 and the
  pad shows digits by its own mode and setting. The composer's response then carries
  `"voiceRestore":"…"` when a word was changed.
- `{"op":"voiceRestore"}` replaces the text the last `voice` action inserted with that
  restore text, as one undo step. It does nothing if the document was edited since.

`caret` and `selectionEnd` count UTF-16 units of the composer's source, as `caret` does in the
composer's other actions. After either action the response carries `caret`, in the same unit,
at the end of the inserted text, its trailing space included. A `voiceRestore` that does
nothing moves no caret.

The JSON-lines tool `neptype-conformance`, which the Linux input method uses, takes

```json
{"id":"1","op":"voice_text","raw":"म office जान्छु","before":"","after":"","flags":0,"language":"nepali"}
```

`language` is `nepali`, `english` or `allNepali`, as in its other operations; without it the
session's mode is used. The answer's `result` is `{"output":"…","candidates":["…"]}`, or
`null` where the C function returns NULL. The operation changes no session state.

Session functions may be called from different threads, but `feed` from one thread at a
time. Voice settings are stored by the platform with its other settings and passed as
`flags`; the engine keeps no voice preference.

### What a platform must supply

| The platform supplies | Rule |
| --- | --- |
| Microphone capture | Mono PCM, 16-bit or float, at 16000, 44100 or 48000 Hz, in chunks of 20 ms to 1 s, with the operating system's voice processing (echo cancellation, automatic gain) left at the system default. Ask the system for 16000 Hz where that is free; otherwise pass the native rate and the library resamples. |
| Permission and its UI | Asking for microphone permission, explaining it, and the state where it is denied. The library never touches a microphone or a permission. |
| The mic key and listening UI | Start, stop, cancel, a listening indicator the person cannot miss, the partial text display, and the `no_speech`, `limit`, `error` and unsupported states. |
| Model file location | A path (`neptype_voice_load_path`) or an open file descriptor with offset and length (`neptype_voice_load_fd`, for an uncompressed asset inside an Android package). The file must be the staged `voice-model.bin`, stored uncompressed, read-only. |
| Runtime library location | On macOS x86_64, Windows and Linux: the absolute path of the packaged Cactus shared library, given to `neptype_voice_set_runtime_library` when the process that loads the model starts. The platform never loads that library itself and never links against it. |
| Threads | `load`, `unload` and `finish` run off the UI thread; they may wait. `feed` may run on the capture thread. `partial` is polled, at most 5 times a second. `cancel` may come from any thread. |
| Insertion | Passing `finish().text` to the engine call above and inserting its `output` in one edit (see below), or the text itself if the call gives NULL for text that is not blank. |
| The decision to offer voice | NepType's mic key is shown only when `neptype_voice_supported()` is 1, the model file is present and `neptype_voice_set_runtime_library` did not fail; never in a secure or literal field (password, email, URL, number, code) or a field the platform cannot classify as ordinary text (desktop input methods have the exception below); and not in English mode (see below). If load later fails, voice typing is not offered or not retried until the process that loads the model restarts. |
| The practice screen and the switch | One screen in the app's first-run guide where the person can try voice typing, always skippable, opened again from the settings, where the on/off switch is (Decision 13 and the `voice-practice` spec). |
| The Beta label | Wherever voice typing is introduced or switched on (setup, settings, first-use hint, store text, release notes) it is called "Beta" (Nepali: "बिटा"). The label is removed only by a later change. |
| Privacy policy text | The first platform change to ship a mic key carries the voice typing section of the privacy policy. The first one whose app sends the `voice_dictation` event carries the analytics sentences and the rewording of the existing ones (see the `voice-privacy` spec). They may be different platforms. |

### Rules every platform follows

- **Nothing reaches the document before `finish`.** Partial text is shown in the
  keyboard's own UI, or as the host's composing (marked) text where the platform change
  decides that is safe. Cancel leaves the document, selection and undo history exactly as
  they were when the current session started; phrases inserted by earlier sessions of
  the same dictation stay.
- **One edit per phrase.** A session's final text goes in as a single insertion at the
  caret (replacing the selection if there is one), so one undo removes that phrase and
  restores the replaced selection. A pending Roman word being composed is committed or
  cancelled by the platform's usual rule *before* the dictation starts, not when a result
  arrives.
- **Stale results are dropped.** If the field, the caret or the text around it changed
  between start and finish in a way the platform did not make itself, the platform
  re-reads `before`/`after` before calling the engine; if the field is gone the result is
  not inserted anywhere by itself. A platform change may keep such a result in memory for
  a few minutes behind a control the person must press (the iPhone's "Insert dictation"
  for 5 minutes, a Copy control on Windows); otherwise it is discarded.
- **The transcript stays available.** When a word of the transcript was changed
  (candidate 0, or `voiceRestore` in a pad), the platform offers it as a one-step restore
  in the place it offers "restore typed letters", or its own equivalent.
- **Audio stays in memory.** The platform never writes captured audio or transcripts to
  a file, a log, a crash report, the clipboard or analytics, and never sends them
  anywhere. The clipboard rule is about what the platform does by itself: a Copy control
  that the person presses, for a result that could not be inserted, is allowed, and that
  result may stay visible in the platform's own UI until the person closes it.
- **No network permission is added for voice.** A platform change must not add a network
  entitlement, permission or capability because of voice typing.
- **Continuous dictation is built from sessions.** A dictation is the time the
  microphone is on, from the mic key to the microphone turning off. When feed returns
  state `2` (2.0 s pause after speech) the platform calls finish, inserts that phrase as
  its own edit, and starts a new session at once while the microphone stays open, so
  text appears phrase by phrase and each phrase is one undo step. Audio captured between
  finish and the next session_start is fed to the new session, not dropped. Sessions are
  strictly one after another: the previous session is finished and destroyed before the
  next `session_start`, and the platform queues captured audio meanwhile.
- **The microphone always turns itself off.** It turns off when the person taps the key
  again or cancels; when a session has had 8 s of fed audio with feed state `0`
  throughout (the platform counts this); when a session finishes as `no_speech`,
  `limit` or `error` (a `limit` phrase is inserted first); when the field or app
  changes; and in any case 5 minutes after the dictation started. The last three rules
  are what end a dictation in a noisy room, where the gate may keep hearing "speech".
- **A platform that cannot reopen the microphone by itself** (iOS, from the background)
  may keep the device's microphone open between dictations inside a voice session the
  person started. The rules above then stop *listening*: audio is dropped at once and
  nothing reaches the library. The session, and with it the microphone, closes after an
  `error`, at the 5-minute cap, when the phone locks, and after a set time without a
  dictation (1 hour by default on iOS). While it is open the person sees that it is and can
  end it.
- **Typing ends a dictation on desktops.** On Mac, Windows and Linux input methods a key
  that types a character turns the microphone off; the phrase in progress is finished
  and inserted, and the typed characters are then entered after it, in order. They are
  never swallowed.
- **Desktop input methods and unknown fields.** Where the system does not tell an input
  method what kind a field is, or the app declares nothing, voice typing may be offered,
  but only started by a deliberate shortcut, button or menu choice. Fields known to be
  secure or literal stay blocked. An app that does not declare its password field may
  therefore allow dictation into it; that risk is accepted.
- **Restore for the latest phrase is enough** where the platform's listening UI covers
  the place restore is offered, or where the host does not let text be replaced (there,
  none is offered).
- **English mode does not use NepType's model.** In English mode (mode 1) NepType's mic
  key is not shown. A platform change may instead offer the operating system's own
  dictation where the system lets a keyboard hand over to it, labelled as the system's
  feature and not NepType's, because it may not be offline. Android can switch to an
  installed voice input method; macOS and Windows have system dictation shortcuts that
  already work with any input source; whether an iOS keyboard extension can start system
  dictation is unverified and is for the iOS change to settle; Linux has none.
- **Analytics are content-free and fixed.** Only the one `voice_dictation` event of
  Decision 12, with its fields, may be sent, under the consent the platform already has.
- **Language is not a platform setting.** The library always transcribes as Nepali
  (`ne`); there is no language parameter.
- **Unsupported builds link the same library.** On architectures without a Cactus build
  the library is a stub: every function exists, `neptype_voice_supported()` returns 0,
  load returns `-2`. Frontends do not need conditional linking.

### Targets

| Platform package | Real voice library | Stub (no voice typing) |
| --- | --- | --- |
| iOS device | arm64 | none |
| iOS simulator | arm64 | x86_64 |
| Android | arm64-v8a, armeabi-v7a | x86_64 (emulator) |
| macOS | arm64, and x86_64 (Intel Macs) through the bundled shared library | none |
| Windows | x86_64, arm64, through the bundled shared library | 32-bit x86 |
| Linux | x86_64 and arm64, glibc 2.17 or newer and musl 1.2, through the bundled shared library | every other architecture |

### What a platform must know that the core cannot fix

- **Memory.** The budget is 100 MB of extra resident memory while a session runs (the
  authors measured 64 MB on Android and this change about 72 MB on a Mac; nothing is
  measured on iOS). Only ending the process gives that memory back: Cactus has no unload
  call, and `neptype_voice_unload` does not return it. A
  platform whose keyboard runs in a memory-limited process (iOS keyboard extension) must
  decide in its own change which process loads the model.
- **Where capture runs is the platform's choice.** The library needs PCM and nothing
  else, so capture and transcription may run in the containing app or a helper process if
  the keyboard process cannot record.
- **First use is slow.** Load is budgeted at 4 s and is lazy: never at keyboard start,
  only when the mic key is first pressed (or shortly before, at the platform's choice).
- **The transcript has no punctuation.** The library's text has none, and its numbers
  are words; digits appear only through the engine's rules (`voice-text-normalization`).
  The platform's existing full-stop and number keys keep working after an insertion.

### Which change covers which requirement

"Core" is this change: its tasks build and test the requirement. "Platform" is each of the five
platform changes, which test it with their own app. "Later" is the group "Manual and later" of
this change's tasks: it waits for people or for another change. A requirement that is not in
a row with an exception is covered whole.

| Spec | Core | Platform | Later |
| --- | --- | --- | --- |
| `voice-runtime` | Pinned manifest; Model can be replaced; Fetched and verified; Stay out of Git; Supported and stub targets, except the app side of "Missing" and "cannot be opened"; the staged licence files | Model packaging follows support; Licence files ship; the app side of "Missing shared runtime library" and "cannot be opened"; an Android and an iOS device | Mirror of the pinned files |
| `voice-library` | Every requirement | none | none |
| `voice-text` | Transcript processing; Never transliterated; Spacing; No invented punctuation; No word rewritten; Digits; English in Nepali letters; Unchanged transcript; Protected in the composer; Restore choice; One undo step in the composer; the noisy-room scenario, in the fixture runner | Inserting the raw text when the call gives NULL; Nothing before the final result; Continuous dictation; Microphone turns itself off; Typing ends a dictation; English mode; One edit in a system keyboard, and the selection in a pad; Pending word | none |
| `voice-practice` | The wording file and the helper that compares a platform's texts with it | Every other requirement | none |
| `voice-privacy` | No network; Never stored, for the library; the analytics schema and its test helper | Never stored, for the frontend; Voice analytics; Mic key offered only where safe; No network permission; Model is bundled; Privacy policy | Third-party notices |
| `voice-quality` | Accuracy check; How a word is counted; Silence and noise; Pinned clips; Streaming measured; the pass mark's rule in the check; load, speed and memory on the maintainer's Mac; size of the library | Budgets on each platform's reference device; Package growth; Beta label; Typing does not load the model | Mixed recordings and their terms; the pass mark's result; the streaming decision |

## Goals / Non-Goals

**Goals:**

- One pinned, hash-checked, Git-ignored copy of the Cactus libraries and the model,
  fetched at build time the way `neptype.pack` is.
- One small voice library with a stable C ABI that hides Cactus completely.
- Shared audio preparation so the same recording gives the same text on every platform.
- Language rules for the transcript in the Rust engine only.
- Insertion that keeps undo, the caret and the person's existing text.
- Offline and nothing-stored guarantees that tests enforce, plus the policy and notice
  text that must change.
- Size, memory, load-time and speed budgets, and a regression check for accuracy.

**Non-Goals:**

- Any platform UI, permission flow, mic key, or capture code (the five platform changes).
- Voice typing on the website. The `wasm` build exists but the 29.7 MB model would be a
  download, which conflicts with the decision to bundle and never download.
- Voice commands, spoken punctuation and automatic punctuation.
- Number words to digits and Devanagari loanwords to English: the separate change
  `voice-text-normalization`.
- Keyword biasing (`keywords`), word timestamps, speaker adaptation or any learning from
  the person's speech.
- Retraining, fine-tuning or re-exporting the model.
- English-only dictation as a separate language setting.

## Decisions

### 1. A new crate `voice/` beside `engine/`, not a module of the engine

The voice library is a new Rust crate at `voice/` (`neptype-voice`, library name
`neptype_voice`), with its own header `shared/include/neptype_voice.h`, its own symbol
prefix `neptype_voice_` and its own ABI version starting at 1.

Why not a module of `engine/`:

- The engine is built for targets Cactus does not publish for native apps (`wasm32` as
  used by the website, Android x86_64, 32-bit Windows, the Intel iOS simulator). Linking Cactus into it would break those builds or need the
  same conditional code in a worse place.
- On Windows the Cactus static archive is LLVM MinGW and cannot be linked into the MSVC
  engine DLL. The voice library there uses Cactus's self-contained `libcactus.dll`
  instead (Decision 3), which is one more file to ship and load; keeping that next to a
  separate voice library, not inside the typing engine, means a missing or blocked DLL
  can never stop typing.
- Typing must keep working when voice cannot load (missing model, unsupported
  architecture, low memory). Separate libraries make that the default.
- The typing header promises that no function touches the network. Keeping third-party
  native code out of that library keeps the promise checkable.
- The typing ABI stays a typing ABI; the two version numbers move independently.

Alternative considered: a Cargo feature of `engine/` (`voice`). Rejected for the Windows
toolchain reason alone; a feature cannot change the C++ runtime a DLL links.

Alternative considered: a C++ shim instead of Rust. Rejected: the audio gate, resampler
and session state want tests, and the repository's test and CI machinery is Rust.

Language logic does **not** live in `voice/`. The crate knows nothing about Devanagari,
loanwords or typing modes; it returns the raw transcript. Post-processing is an engine
function (Decision 7), so the project rule "no language logic outside `engine/`" holds.

### 2. Vendoring mirrors the dictionary pack

- `voice/vendor/manifest.json` (committed) has one entry per Rust target and pins: the
  Cactus version (`4.2.2`), an ordered list of base addresses for each source, the
  Hugging Face repository and **revision commit** for both repositories (never `main`),
  and for every file used its size and SHA-256: `libcactus.a` and `cactus.h` per target
  that links the archive, the wheel and the shared library extracted from it per target
  that uses one, the Cactus `LICENSE`, and in the `model` block the model file with its
  `LICENSE` and `NOTICE`.
- `scripts/fetch-voice-runtime.py` downloads into `build/voice-runtime/` (ignored),
  verifies every hash, and refuses to build on a mismatch. A verified copy is reused
  without network access, so a build can run offline after the first fetch.
- `.gitignore` gains `*.cact`, `voice-model.bin`, `libcactus.*`, the cache directory and
  `voice/target/`, so neither the fetched files nor a copy a platform makes while
  packaging can be committed. It also gains an exception for `evaluation/voice/`
  (`evaluation/*` is ignored today), with the fetched audio directory inside it ignored
  again, so the manifest, references and baseline can be committed.
- `python3 scripts/voice-runtime.py check` (the counterpart of `engine-data.py check`)
  confirms the staged files match the manifest; CI runs it.
- The crate's `build.rs` links the archive for the current target, or builds the stub
  when the manifest has no entry for it.
- The crate declares the Cactus functions it calls itself and does not include `cactus.h`.
  The header stays pinned as the reference those declarations are checked against.

Mirror: Hugging Face is a third party that can delete a release. The dictionary pack is
fetched from the project's own storage for the same reason. Apache-2.0 allows
redistribution with the licence and notice. The pinned files are therefore mirrored on
the project's storage, each with its licence and notice beside it. The maintainer does the
upload; until then the list of base addresses holds Hugging Face only, and afterwards the
mirror comes first. The hash decides whether a copy is accepted, not where it came from.

**One object on Apple platforms.** The Mac app and the iOS keyboard link two Rust static
libraries into one program, the typing engine and the voice library. Each carries its own
copy of the Rust runtime, so the linker stops on duplicate symbols. `build-apple-voice.sh`
therefore joins the voice library, its Rust runtime and the Cactus archive into one object
with `ld -r`, in which only the `neptype_voice_` functions stay visible, and puts that object
in `libneptype_voice.a`. It takes a platform, like `build-apple-engine.sh`: `macosx` holds
arm64 and x86_64, `iphoneos` arm64, and `iphonesimulator` arm64 and the x86_64 stub. If that
cannot be made to link, the fallback is a dynamic library with the same functions.

The script also compiles a few lines of C++, `voice/apple/bad_function_call.cpp`, for the
apps' oldest systems (macOS 13 and iOS 17) and joins them into the object. They define the
destructor and vtable of `std::bad_function_call` that those systems lack (Context). The two
then come from the library itself and stay private like everything else in it. A check lists
the imports of the built library, so that another symbol that is too new cannot slip in with
a later Cactus version.

### 3. Uncovered targets get a stub, and the app says so honestly

Where a static archive exists the voice library links it. Where only a shared library
exists, or the archive cannot be linked by the platform's toolchain, the voice library
uses the shared library from the pinned wheel:

- **Intel macOS**: `libcactus.dylib` from the `macosx_11_0_x86_64` wheel, bundled in the
  app. The arm64 slice keeps the static archive.
- **Windows x86_64 and arm64**: `libcactus.dll` from the wheels, shipped beside the
  voice DLL, which stays an MSVC build. No LLVM MinGW toolchain is needed.
- **Linux x86_64 and arm64**: `libcactus.so` from the `manylinux2014` wheel on glibc
  systems and from the `musllinux_1_2` wheel on musl systems, shipped beside the voice
  library. This replaces the static archive on Linux: the archive needs libc++, which
  most distributions do not install, while the shared library carries its own C++
  runtime.

**How the Linux voice library is built.** It must run on glibc 2.17, so the glibc one is built
in a `manylinux2014` container and a check reads its symbol versions and fails above 2.17.
The musl one is built with `-C target-feature=-crt-static`: Rust links musl statically
otherwise, and such a program cannot open a shared library. Both are built and run in CI
only; the maintainer's Mac cannot run Linux containers.

**How the shared library is opened.** Never by the linker. A link-time import is
resolved through the system's search order before any NepType code runs, so a missing
file would stop the voice library, or on the Mac the whole app, from starting, and the
file could be taken from the wrong place. Instead the voice library opens it itself,
inside `neptype_voice_load_*`, from the absolute path the platform gave to
`neptype_voice_set_runtime_library` (`dlopen` with local visibility on macOS and Linux,
`LoadLibraryExW` with the full path on Windows), and looks up the `cactus_` functions by
name. Before opening it checks the file's SHA-256 against the manifest value compiled
in, except on macOS, where the app is signed: signing rewrites the file, so there the
hash is checked on the staged file at build time and the shipped copy is covered by the
app's code signature. A missing, different or unloadable file makes load return `-8`;
nothing else is affected. Local visibility matters on Linux because the library exports
`operator new` and `operator delete`, which must never replace the host program's.

That one open call is the only place the voice library loads code. It is the exception
the privacy rules name (Decision 9).

The manifest pins each wheel and the library extracted from it by SHA-256; the fetch
script extracts only that one file. The Intel macOS one has been opened and run under
Rosetta (Context); the Windows, Linux and Intel Mac ones run in CI (Context), which
compares the accuracy of Linux x86_64 with its own baseline and of the others with macOS
arm64. A target that fails later falls back to the stub (on Linux, first to the
static archive with libc++ linked in, which would drop musl; the musl requirement is
then removed by a spec change, not silently).

The Intel iOS simulator, the Android x86_64 emulator and 32-bit Windows have
no Cactus build of any kind and none can be made from public source. On those the crate compiles a
stub with the full ABI and `neptype_voice_supported() == 0`. The platform hides the mic
key. The model file is still packaged in a universal package that also serves a
supported architecture (the universal Mac app), and is left out of a package that serves
only unsupported ones (the 32-bit Windows installer), so nobody downloads 30 MB they
cannot use.

Alternative considered: run the `wasm` build in an embedded WebAssembly runtime on the
uncovered targets. Rejected for this change: a second runtime dependency, unmeasured
speed, and a different numeric path that would need its own accuracy baseline.

### 4. Streaming first, behind a gate; whole clip as the fallback

`cactus.h` has both whole-clip and streaming calls, and the documented streaming contract
(committed text plus a pending tail) is exactly what a listening UI wants. So the ABI is
session-based with a `partial` snapshot.

The measured "script flips with segmentation" behaviour is a reason to doubt streaming with
Shruti Nepali, so both paths are run through the accuracy sets. On FLEURS Nepali, streaming
is within 2.0 points of whole-clip but slightly worse (41.75% against 40.60%), and it takes
about 8 times the work (20.2 s against 2.4 s for 40 clips). Streaming is used only if its
word error rate is within 2.0 points of whole-clip and its code-switch score is not lower.
Otherwise the library transcribes the whole gated utterance once at `finish` with
`cactus_transcribe`, and `partial` reports state and `audio_ms` with empty text.

The code-switch score needs the read set of the mixed recordings (Decision 10), which does
not exist yet. Until it does, the library uses whole-clip transcription. The streaming path
is there only to be measured: a switch of the fixture runner, which is not in the ABI, passes
the same gated audio through the streaming calls in chunks of 1 s and gives the final words
that live streaming would. The decision is made, and recorded in the baseline, when that set
lands. Phrase-by-phrase dictation already shows text every pause, so whole-clip is a
workable first release.

The ABI and the platform contract are the same in both cases, because of two rules:
partial text is display-only, and only `finish` text is inserted. That also removes the
flipping problem from the document: whatever the partial text did, the document changes
once.

In streaming mode the final text is the `text` of every streaming call and of
`cactus_stream_transcribe_stop`, joined with single spaces; it is not re-transcribed as a whole clip (that would double the wait
and could contradict what the person just watched). Live streaming would need a worker thread for
Cactus, which the library does not have now (Decision 6). It is added only if streaming is
chosen, without a change to the ABI.

### 5. Audio preparation in the voice library

- **Input.** Mono, 16-bit or 32-bit float, at 16000, 44100 or 48000 Hz. Anything else is
  refused at `session_start`. Float samples are clamped to [-1, 1]; non-finite samples
  become 0.
- **Resampling.** The library converts to 16 kHz with one fixed band-limited resampler
  written in the crate (windowed sinc; no new dependency), so every platform that passes
  48 kHz gets the same samples. A platform that can get 16 kHz from the system for free
  passes it straight through.
- **Voice gate.** An energy gate over 20 ms frames with a noise floor tracked from the
  quietest frame of the last 3 s of sound. A frame with 2 ms or more of exact zeros in a
  row, or quieter than -75 dBFS (a microphone that is starting, or a dropout; also the last
  bit of a 16-bit sample or a constant offset), is not sound and is left out of the
  floor: one such frame would put it so low that ordinary room noise counts as speech. Until
  3 s of sound have been heard, the floor is never taken to be
  louder than -40 dBFS, so audio that starts in the middle of a word is still heard. After
  that a louder floor is accepted, so steady loud noise stops counting as speech and is
  reported as state `2`. A frame is speech when its level is at least 10 dB above the
  floor and above an absolute minimum of -50 dBFS. Speech starts after 5 speech frames in
  any 8 (about 100 ms) and keeps 300 ms of audio before the start; it ends after 2.0 s
  without speech frames. Audio before the first speech start is never given to Cactus.
- **Minimum speech.** A session with less than 300 ms of speech frames in total finishes
  as `no_speech` with empty text and Cactus is not called for it. This is the rule that
  stops "हजुर हजुर" from a near-silent clip.
- **Trimming.** Leading audio before the pre-roll and trailing silence beyond 300 ms are
  dropped before transcription.
- **Maximum length.** 120 s of audio per session. At the limit feed returns `3`, further
  audio is ignored and `finish` returns status `limit` with the text so far. 120 s of
  16 kHz float is 7.7 MB, so the buffer is not the constraint; the limit bounds one
  phrase. What ends a forgotten or noise-fed microphone is the contract's rule that the
  microphone turns off after a `limit` result and after 5 minutes in any case.
- **Language.** Every Cactus call passes language `ne`. There is no parameter for it.
  `keywords` is always NULL.
- **Threads.** `cactus_set_threads` is set to the smaller of 4 and the available cores.
  On the reference Mac the number made no difference (15 s of speech: 85, 84 and 85 ms with
  1, 2 and 4 threads), so the call is kept only as an upper limit.

These thresholds are the final ones of this change. They were checked against the 40 FLEURS
clips and the ten silence and noise fixtures of the accuracy check (no fixture gives text)
and needed no change; only leaving digital and almost digital silence out of the floor was
added, for room noise after a microphone's start. It has a price: from a microphone that itself writes zeros
between words, the floor is the quietest part of the speech, so fewer frames count as
speech and a very short quiet phrase can be missed. A known limit: a microphone that fades
in over 100 ms or more in a loud room can still make the noise after it look like speech for
up to 3 s. That was seen only with generated signals; the platform changes check it with real
microphones. The thresholds are constants in one place, not per platform, and a change to
them is measured with the same check.

Alternative considered: a neural voice activity detector (for example Silero VAD, MIT).
Rejected for now: a second model and a second runtime. Revisit only if the energy gate
fails the silence and noise fixtures.

### 6. Session and memory model

- Cactus is process-global, so the library allows one loaded model and one session per
  process. A second `session_start` fails with `-5`.
- `load_path` maps the file read-only; `load_fd` maps `length` bytes at `offset`. The
  mapping is handed to `cactus_load`, which copies it, and is dropped right after.
- Before `cactus_load`, the library checks the file's size and SHA-256 against the values
  compiled in from the manifest by `build.rs` and refuses a different file (`-4`). That
  check costs one pass over the file and is part of the load-time budget.
- `unload` calls `cactus_reset` and marks the model unloaded. The memory is not given back
  (Context). A later load checks the file and calls `cactus_load` again.
- `feed` runs the resampler and the gate itself and keeps the result in a buffer sized for
  the whole 120 s limit, so it never waits and never drops audio before the limit. The same
  chunks therefore always give the same state codes, on every platform.
- There is no worker thread. Cactus runs inside `finish`, on the thread that called it.
- Cactus writes into a buffer of 256 KiB. If it says that more is needed, the call is made
  once more with the size it names; a second failure is a runtime error.
- `cancel` drops the audio and any text and does not wait. If a Cactus call is running it is
  allowed to finish (there is no interrupt in the API) and its result is thrown away.
- `neptype_voice_last_error` gives fixed sentences of the library. What Cactus says is not
  passed on, because nobody can promise what third-party text contains.
- All audio buffers are zeroed when a session is cancelled or destroyed, and a buffer that
  grows or gives samples up zeroes the place they were in.

### 7. Transcript post-processing in the engine

New engine function `neptype_engine_voice_text` (engine ABI 3 → 4; no existing function
changes) and matching composer actions. Input: the raw transcript, the text before and
after the caret, the typing mode and flags. It never transliterates: Latin words in the
transcript are English the person said, not Roman Nepali.

Three adapters check the ABI number for equality today (`shared/cpp/neptype_jni.cpp`
refuses anything but 3, `shared/python/neptype_engine.py` and `shared/cpp/engine.hpp`
raise), so bumping it would stop typing on Android, Linux and Windows. The same task
that bumps the number changes all three checks to accept 3 or newer, and updates the
comments and messages that name the number and the engine test that expects it.

The Linux input method reaches the engine only through the JSON-lines tool
`neptype-conformance`, so that tool gains a `voice_text` operation: a pass-through to
the same function, with no language logic of its own. Its form is in the Platform contract.

Order of work inside the function, which both changes rely on:

1. Number patterns are matched on the transcript's own words (`voice-text-normalization`,
   bit 1).
2. Reviewed loanwords are mapped on the words left (`voice-text-normalization`, bit 0,
   Nepali + EN only).
3. In All Nepali mode, Latin words still left are written in Nepali letters (below).
4. Digits are rendered (below).
5. Spacing is added.

- **Spacing.** One space is added before the text when the character before the caret is
  not whitespace, an opening bracket or quote, or the start of the field; one space is
  added after it unless the character after the caret is whitespace or closing
  punctuation. Runs of spaces inside the transcript become one space.
  - Opening: `(` `[` `{` `“` `‘` `«`.
  - Closing: `)` `]` `}` `”` `’` `»` `।` `॥` `.` `,` `!` `?` `;` `:` `…`.
  - The straight quotes `"` and `'` say nothing about direction. Before the caret one is
    opening at the start of the text or after whitespace or an opening bracket, and closing
    otherwise. After the caret it is closing.
- **Punctuation.** The model writes none. No sentence punctuation is invented: no full
  stop, comma or question mark is added and no letter is capitalised. (A decimal point
  inside a number written by the number rule is part of that number, not punctuation.)
  The existing full-stop behaviour applies when the person types one afterwards.
- **Numbers and loanwords.** This change rewrites no word in Nepali + EN or English
  mode: number words stay words and a Devanagari-written English word stays as the model
  wrote it. Turning number words into digits and reviewed Devanagari loanwords back into
  English is the separate change `voice-text-normalization`, switched on through `flags`.
  It is separate because it is pure text-to-text language logic: it can be reviewed,
  tested and tuned on transcripts alone, and it must not hold up the runtime work here.
- **Digits.** Digits in the output, whether the model wrote them or the number rule
  did, follow what typing does: in Nepali + EN and English mode they stay 0–9 (the
  engine "always keeps 0–9" there, `core.rs`); in All Nepali mode they are written ०–९
  when flag bit 2 is set. The flag is used instead of the engine handle's setting
  because the iOS, Android and Mac keyboards keep the Nepali digits preference
  themselves and pass it per call; the platform passes its effective value (the saved
  one, else its default for the mode).
- **Mode 2, All Nepali.** A Latin-letter word is written in its Nepali spelling when
  `english_spelling` (`engine/src/core.rs`), the function typing uses in this mode,
  gives one, looked up in lower case (`Facebook` as `facebook`). That is narrower than every
  row of `english-nepali.tsv`: it needs more than two letters, and a common word or a
  spelling that Nepali Wikipedia uses. Other Latin words, `ok` among them, stay as they are.
  `iPhone` is looked up too, though typing keeps a word with an inner capital as it is; web
  and email addresses, code and words with digits are not.
  Dictation gives the same word as typing only where typing also reads the word as English
  and the person has no learned choice for it. A word that is also Roman Nepali differs:
  `time` dictated is टाइम, typed it is टिम. The person said the English word, so
  dictation does not follow typing there.
- **Mode 1, English.** The transcript is inserted with spacing only. (NepType's mic key
  is not offered in English mode; the function is still defined for it.)
- **Candidate 0.** Whenever a word was changed (digits in the other script alone do not
  count), the result carries the unchanged
  transcript (with the same spacing) so the platform can offer it back.

**Can the engine's data support the reverse mapping? Only partly.** `english-nepali.tsv`
gives a lookup, but 3,477 Devanagari spellings are ambiguous between English words, most
of its entries are spellings worked out from pronunciation rather than attested, and it
cannot tell a loanword from a Nepali word that happens to be spelled the same (कल). Used
directly it would turn Nepali words into English. `voice-text-normalization` therefore
specifies a hand-reviewed list; the maintainer has decided the mapping is on by default
in Nepali + EN mode.

### 8. Insertion

System keyboards insert through the host editor, typing pads through the engine's
composer. In both, the rule set in the platform contract applies: nothing before
`finish`, one edit, selection replaced, one undo step, stale results re-read or dropped.

For the composer, the difficulty is that a composer document is one `source` string
that is rendered again after every edit, so a Latin word such as `ma` inserted into it
would be converted like typed Roman Nepali.

The composer's existing per-word choices (`Snapshot::overrides`) cannot carry this.
`retain_choices` (`engine/src/core.rs`) drops every choice of a word whose number of
occurrences changes between the old and the new source. So a voice `ma` would turn into
`म` the moment the person typed another `ma`, and inserting a voice `ma` would drop a
choice the person had already made on an earlier `ma`. (A mode change is not the
problem: `set_mode` leaves choices alone.)

The `voice` action therefore records the inserted Latin words in a separate set in
`Snapshot`, `voice_words`: start position and spelling of each. The renderer writes a
word in that set as its own spelling in every mode. The set is carried through edits by
position (shifted when text is inserted or removed before a word) and an entry is
dropped only when its own word is edited, deleted or given another spelling by the person. It
is not subject to the occurrence-count rule.

Because the set wins over `overrides`, a choice made for a dictated word would otherwise do
nothing. So `choose_at` removes that word's entry in the same history entry in which it
records the choice: one undo takes the choice back and protects the word again. The other
voice words stay in the set.

The other two maps by position, `overrides` (choices) and `applied_spellings` (learned
spellings), have to move too: the `voice` action shifts the entries after the inserted range
by the change in length, drops those inside the replaced selection, and does not run
`retain_choices` or look up learned spellings for the new words. So existing choices
survive. When more than one map has a word, the order is `voice_words`, `overrides`,
`applied_spellings`, then what the context gives, and the rule that picks `।` or `.` uses
the same order: a Latin voice word is not a Nepali word there, so a full stop after voice
text without any Nepali stays `.`. An empty set is not written to the saved state, so the
state of a document without voice text looks as it does today. Source and set change in one history entry (`past` gets one snapshot), so one
undo restores both and one redo reapplies them; the caret and selection are restored by
the frontend from the values it sent, as for other composer actions. Devanagari in the
inserted text needs nothing: the composer already leaves existing Devanagari alone.

Two more details the composer needs:

- **Selection.** The composer knows only a caret today, so the action carries
  `selectionEnd` and replaces that range.
- **The trailing space.** A full stop typed after a chosen word replaces the space the
  choice added, because `choose_at` records it as `automatic_space`. The `voice` action
  records its trailing space the same way, so typing `.` after a dictated sentence gives
  `जान्छु।` and not `जान्छु ।`. As in `choose_at`, that holds only at the end of the text or
  of a line. When a word follows, the space is all that separates the two and stays.
- **Digits in a pad.** The composer renders digits per view, so the action ignores flag bit
  2 and keeps 0–9 in the source, and digits inserted by voice
  follow the pad's mode and Nepali digits setting like any other digits in the
  document, including after a mode change. That is the one thing about voice text a mode
  change may alter.

Restore in a pad is the `voiceRestore` action: it replaces the inserted range with the
restore text, records the restored Latin words in `voice_words`, returns the caret after it, and
is one undo step.

### 9. Offline and nothing-stored, enforced

Three layers, because "we did not see it use the network" is not a guarantee:

1. **Import check** (every platform, in CI): a script lists the imported symbols of
   every pinned Cactus binary, archive or shared library (undefined symbols of an
   archive, dylib or `.so`; the import table of a DLL), and fails on any symbol in a
   deny list: sockets, name resolution, HTTP and TLS libraries, platform URL loading,
   process spawning, and functions that open a library (`dlopen`, `dlmopen`,
   `LoadLibrary*`, `LdrLoadDll`).
   - `dlsym` in the two glibc `libcactus.so` files and `syscall` in the four Linux ones are
     named exceptions. The check holds the reason for each (Context), tied to the file's
     pinned hash, so a new Cactus version must be looked at again.
   - Every binary must show an import that is known to be there (`fopen` for Cactus). A file
     the tool cannot read therefore fails instead of looking clean.
   - The built `neptype_voice` library is checked against the same list, in its linked form:
     a Rust static library lists every import of the standard library, used or not. Only on
     targets with a shared runtime library may it import a function that opens libraries,
     because there it opens the pinned one; a source-level test confirms that is its only
     such call and that it takes the configured absolute path. `dlsym` and `syscall` are
     used by the Rust standard library. They are named exceptions here too, each with its
     written reason and only for the targets where it was seen.
   - The voice crate depends on no networking crate; `cargo tree` is checked for that.
2. **Run-time check** (macOS and Linux, in CI): the fixture runner transcribes a clip
   inside a sandbox that denies all network access and a clip must still transcribe.
   On Linux this is a new network namespace; on macOS a sandbox profile.
3. **No-files check** (macOS and Linux, in CI): the same run happens with an empty
   temporary home and working directory and file-system tracing; the test fails if the
   process creates, writes or deletes any file.

Windows has no run-time sandbox run in CI; it is covered by the import check, and the
Windows change runs the fixture runner with the network disabled as a manual acceptance
step.

The library has no function that takes an output path, has no logging of audio or text,
and reports errors as codes plus a message that never contains transcript text.

Documents that must change (both languages). A policy must not describe a feature before
it exists, so this comes in two parts: the voice typing section goes with the first
platform that ships a mic key (planned: the Mac, which has no analytics), and the
analytics sentences go with the first app that sends the event (planned: Android).

- The privacy policy in `landing-page/legal-pages.mjs` gains a voice typing section:
  speech is turned into text on the device; audio is not stored and not sent; the model
  ships with the app; the microphone is used only while voice typing is active; voice
  typing is a beta feature. The statement that analytics about it are counts and ranges
  only is added with the first app that sends the event.
- Existing sentences in that policy become untrue once the voice analytics event exists.
  The maintainer has decided to keep the event's fields and reword the sentences, in the
  same edit, in both languages. The draft wording is under "Draft policy wording" below.
- `THIRD_PARTY_NOTICES.md` gains the Cactus engine (Apache-2.0), the model (Apache-2.0,
  its `NOTICE` reproduced, with the training data credits it lists) and the C++ runtime
  the Cactus binaries carry. Every package ships the licence files and the notice. The
  maintainer approves that file by name, so the edit is under "Manual and later" in the
  tasks.

**Draft policy wording.** Four statements in `landing-page/legal-pages.mjs` change. The
rest of each paragraph stays. The platform change that carries the edit adjusts the
wording to what it ships, and the maintainer approves the final text in that pull
request.

| Now | Draft |
| --- | --- |
| The keyboard extension works offline, has no analytics code and does not require Full Access. | The keyboard extension works offline, sends nothing itself and does not require Full Access. |
| The keyboard notes only the date, and the app sends it with the random installation identifier. | For typing, the keyboard notes only the date. For voice typing, it also notes the ranges described below. The app sends these with the random installation identifier. |
| Nothing is noted about what you typed, how much, at what time or in which app. | Nothing is noted about what you typed or said, or in which app. For typing, how much and at what time are not noted either. |
| App events exclude typed input and output, suggested words, clipboard contents, text lengths, … | App events exclude typed input and output, dictated words, audio, suggested words, clipboard contents, exact text lengths, … |
| (new, after the sentence above) | For voice typing only, the app sends broad ranges, such as "4 to 10 words" or "5 to 15 seconds of speech", whether the text was kept, edited or removed, and roughly how much of it was changed. |

| अहिले | मस्यौदा |
| --- | --- |
| किबोर्ड एक्सटेन्सन अफलाइन चल्छ, यसमा एनालिटिक्सको कोड छैन र Full Access चाहिँदैन। | किबोर्ड एक्सटेन्सन अफलाइन चल्छ, आफैँ केही पठाउँदैन र Full Access चाहिँदैन। |
| किबोर्डले मिति मात्र टिप्छ र एपले त्यो मिति अनियमित इन्स्टलेसन परिचायकसँग पठाउँछ। | टाइप गर्दा किबोर्डले मिति मात्र टिप्छ। बोलेर लेख्दा तल बताइएका मोटामोटी दायरा पनि टिप्छ। एपले ती अनियमित इन्स्टलेसन परिचायकसँग पठाउँछ। |
| के लेखियो, कति लेखियो, कति बजे वा कुन एपमा लेखियो भन्ने टिपिँदैन। | के लेखियो वा बोलियो र कुन एपमा भन्ने टिपिँदैन। टाइप गर्दा कति र कति बजे लेखियो भन्ने पनि टिपिँदैन। |
| एपका घटनामा लेखेको वा तयार पाठ, सुझावका शब्द, क्लिपबोर्ड, पाठको लम्बाइ, … | एपका घटनामा लेखेको वा तयार पाठ, बोलेका शब्द, आवाज, सुझावका शब्द, क्लिपबोर्ड, पाठको ठ्याक्कै लम्बाइ, … |
| (नयाँ, माथिको वाक्यपछि) | बोलेर लेख्दा मात्र एपले "४ देखि १० शब्द" वा "५ देखि १५ सेकेन्ड" जस्ता मोटामोटी दायरा, पाठ राखियो, सच्याइयो वा हटाइयो, र लगभग कति बदलियो भन्ने पठाउँछ। |

### 10. Budgets and the accuracy check

Budgets (failing one blocks a release of voice typing on that platform, not typing):

| Budget | Value | Basis |
| --- | --- | --- |
| Model on disk | the manifest's model size (29,659,439 bytes today), stored once per package, uncompressed | verified file size |
| Voice library plus Cactus binary, per architecture | at most 6 MB added to the package | archives are 2.3–3.7 MB, shared libraries 1.8–2.2 MB |
| Extra resident memory during a session | at most 100 MB above the idle keyboard | authors report 64 MB; about 72 MB measured on a Mac |
| Model load | at most 4 s on the reference device, off the UI thread | 0.09 s measured on a Mac without the hash check (3.3 s through Python) |
| Final text after `finish` | at most 1.5 s for 15 s of speech on the reference device; on Intel Macs voice typing is turned off only above 3 s | 448 s in 3.8 s on a Mac |
| `feed` call | returns within 1 ms for 1 s of audio | it resamples and runs the gate, never Cactus |

The helper program some platforms add around the library is measured and reported
separately and is not part of the 6 MB.

Reference device for this change: the maintainer's Apple silicon Mac. Hosted CI runners are
virtual machines, so they only catch regressions. Each platform change names its own. The
measured figures are committed in `evaluation/voice/budgets.json`, by device or runner; the
CI run prints its own figures beside them.

Accuracy check, `evaluation/voice/`, run by `scripts/verify-voice-accuracy.sh`:

- **Nepali read speech**: a fixed subset of FLEURS Nepali (`ne_np`, CC-BY-4.0, not in the
  model's training data). The committed files are a manifest (clip id, SHA-256, reference
  text) and the attribution; the audio is fetched by hash into an ignored directory, like
  the dictionary pack. It is the first 40 files of `data/ne_np/audio/test.tar.gz` at
  revision `70bb2e84b976b7e960aa89f1c648e09c59f894dd` of `google/fleurs`. They lie within the
  first 40,000,000 bytes, so only that part of the 440 MB archive is downloaded.
- **Mixed Nepali-English speech**: two sets recorded for the project (issue 362),
  described under "The mixed recordings" below. Until they exist their scores are reported
  as pending.
- **Silence and noise**: generated fixtures (digital silence, low-level noise, a 0.8 s
  near-silent clip, a click, digital silence followed by room noise) that must all finish as `no_speech`.
- **Scores**: word error rate after a fixed normalisation (Unicode NFC, punctuation and
  zero-width characters removed, spaces collapsed), reported with and without clips whose
  reference contains numerals; and for the code-switch set the number of reference
  English words that come out in Latin letters, in Devanagari, and wrong, before and
  after engine post-processing.
- **Baseline**: stored in `evaluation/voice/baseline.json`, measured through
  `neptype_voice` itself (the gate, trimming and resampler change the numbers, so the
  Python figure of 42.2% is context, not the baseline). The check fails when word error
  rate rises by more than 1.0 point, when any silence fixture produces text, and when
  Latin-letter English words fall in either mixed set, once it is recorded. The engine step
  is run with the default flags (loanwords and digits on). `--update` rewrites the baseline for an intended change,
  with the reason in the pull request, as `verify-accuracy.sh` works today. A mixed set whose
  recordings that run could not fetch keeps its earlier score, and the output says so.
  Beside the totals the baseline holds, for each mixed set, the number of Latin-letter
  English words of each clip id. From these the check names the read clips that changed and
  counts the held-out ones. The held-out numbers per clip are never printed without
  `--show-held-out`, so a baseline copied from a CI log lacks them, and the check then says
  that the count is not known.
- **Where it runs**: macOS arm64 and Linux x86_64, each with its own scores in the baseline,
  because some words differ between processors. Results from other platforms are
  compared with these by the fixture runner in each platform change.
- **When it starts**: the clips, fixtures and scorer need no library, so they come before
  it, and the first scores are taken as soon as a clip can go through the library
  (tasks 4.1, 4.2 and 6.1). Those scores include the gate and the resampler. Task 6.1 tunes the
  gate against them, and everything later is measured against them.

**The mixed recordings.** 5 to 8 adult speakers with different accents and phones, some
with background noise. The maintainer is speaker 1, with the existing memo cut into one
clip per sentence.

- **Read set.** Every speaker reads these 20 sentences. They hold 29 English words;
  sentences 15 to 20 have none and show whether Nepali words turn into English.

  1. म office जान्छु
  2. आज meeting कति बजे छ
  3. मेरो phone को battery सकियो
  4. तिमीले email पठायौ कि पठाएनौ
  5. भोलि बिहान दस बजे call गर है
  6. यो project को deadline अर्को हप्ता हो
  7. मलाई एउटा coffee र दुईटा sandwich दिनुस्
  8. password बिर्सिएँ अब reset गर्नुपर्छ
  9. यो file download गरेर laptop मा save गर
  10. आज weekend हो त्यसैले movie हेर्न जाऔँ
  11. मेरो bank account मा पैसा transfer भएन
  12. WiFi को speed एकदम slow छ
  13. Facebook मा photo upload गरेँ
  14. online class बिहान सात बजे सुरु हुन्छ
  15. नेपाल एउटा सुन्दर देश हो
  16. तपाईंलाई कस्तो छ म ठीक छु
  17. आज पानी पर्ला जस्तो छ छाता लिएर जानु
  18. मेरो घर काठमाडौँमा छ
  19. खाना खानुभयो कि छैन
  20. भोलि भेटौँला है

- **Held-out set.** Every speaker also says 5 sentences of their own that mix Nepali and
  English, without names, numbers or other personal details, each with at least two English
  words and at least one that is not in the read set. Reason: 29 known words are few, and
  the loanword list could be fitted to them without voice typing getting better. Nothing is
  chosen or tuned from this set. The check prints its totals only; `--show-held-out` prints
  the words, for finding a fault in the recording or its reference, and what is seen there
  is not used for the lists. The speaker checks the reference text of their own sentences.
- **Size.** 5 speakers give 145 English words in the read set and at least 50 in the
  held-out set. At 50 words one word is 2 points, so the held-out score is coarse.
- **Agreement.** Before recording, each speaker agrees in writing to: use for testing voice
  typing, where the audio is kept, who can fetch it (the maintainer and CI), no publication
  of the audio, the written text of their own sentences being public in this repository,
  and deletion on request (text already in Git history stays there). The agreements stay with the audio, outside Git. The committed
  manifest has clip id, speaker number, set, whether there is background noise, SHA-256,
  reference text and accepted spellings. It does not say accent, phone or place, because
  with so few speakers those could point to a person.
- **Storage.** Proposed: a second, private GitHub repository that holds only the clips and
  the agreements, read by CI with a read-only token kept as an Actions secret. The
  maintainer creates both (Open Questions). The fetch step takes the location from the
  environment, never from a committed file, and also accepts a local folder. GitHub does
  not give secrets to pull requests from forks, so there the sets are reported as not run
  and the check runs again after the merge. The audio is not put in the Actions cache or an
  artifact, because this repository is public and others can read those; it is fetched
  afresh for each run and deleted at its end.

**The release pass mark.** On the final text, after the engine step with the default flags:
at least 70% of the reference English words correct in Latin letters in each of the two
sets; no text from any silence or noise fixture; and no score worse than the baseline rule
allows. 70% is provisional: the maintainer confirms or changes it once the recordings are
measured, and until then it applies as written.

- It holds for every platform, Beta or not, for a public release: an app store's public
  listing, a public test track, or a download from the website or GitHub. A private build
  for invited testers is not one.
- It is measured with what the platform ships. Where a platform uses the same library
  binary as a run that already passed, that run counts. An emulator or simulator will do,
  since this is accuracy and not speed.
- What is known today is one speaker in one 66 s clip: 21 of 29 (72%) before the engine
  step. If the loanword list has फोन, प्रोजेक्ट, वाइफाइ and फेसबुक, that text would give 25
  of 29 (86%). That is worked out, not measured, and says little about other speakers. The
  loanword rule is part of the default flags, so the mark is measured for release after
  `voice-text-normalization` is in; before that the flags do nothing and the score is only
  informative.

**How an English word counts.** The final text is split where the script changes and at
spaces, and aligned with the reference. A word is correct if it equals the reference after
lower-casing and removing hyphens, apostrophes and spaces inside the word: `e mail`,
`e-mail` and `Email` all equal `email`, and `Wi-Fi` equals `WiFi`. Other spellings that are
also right (`okay` for `ok`) are listed with the reference sentence before its output is
looked at. A misspelling, the word in Devanagari, another word or nothing is not correct.
Nepali words that come out in Latin letters are listed as false English words; they do not
change the score but count in the word error rate.

### 11. The model is a replaceable part

The maintainer wants a later model to be a swap, not a project. Three things make that
true, and one limits it.

- **Nothing outside `voice/vendor/manifest.json` names the model.** The manifest's
  `model` block holds: `id`, file name, size, SHA-256, source and revision, licence and
  notice files, `runtime` (`cactus`), the language tag to pass (`ne`), input sample rate
  (16000), and whether streaming is used. The fetch script, the hash check at load, the
  packaging recipes, `neptype_voice_model_id()` and the notices check all read it. No
  frontend, header or engine code contains the model's name, size or hash; frontends
  package "the staged model file" under a fixed neutral name, `voice-model.bin`.
- **The ABI describes speech in and text out,** with no model or runtime concept in it.
- **Inside the crate the runtime sits behind one internal interface** (load bytes,
  transcribe samples, optional streaming step, reset). Cactus is its only
  implementation.

So replacing the model with another one for the same runtime is: edit the manifest block, run
the fetch script, run the accuracy check and commit the new baseline with the reason,
update the notice entry. No frontend change and no ABI change.

The limit: a model that needs a **different runtime** (not Cactus) is a new
implementation of the internal interface plus that runtime's libraries for every
target. The ABI and the frontends still do not change, but that is real work and it
needs its own spec. The accuracy check, the privacy checks and the budgets are written
against the library, not against Cactus, so they carry over unchanged and are what
decides whether a new model is better.

### 12. Content-free analytics

The maintainer wants to see whether voice typing is used and whether its text is kept.
All of it can be measured from counts and sizes without any content. One event,
`voice_dictation`, is sent per dictation (one microphone-on period, however many phrases
it inserted), only where the platform already has analytics and only under the consent
it already has. It is per dictation and not per session because continuous dictation
starts a new session at every pause: per-session events would be one every few seconds
and their outcome window would always close at once. Its fields are all fixed lists or coarse
ranges, except the app version and the model identifier, which must match a strict pattern:

| Field | Values | Answers |
| --- | --- | --- |
| `platform` | ios, android | users per platform |
| `app_version` | `unknown`, or digits and dots only: `^[0-9]{1,5}(\.[0-9]{1,5}){1,3}$` | compare releases |
| `model_id` | `^[a-z0-9][a-z0-9.-]{0,39}@[0-9a-f]{40}$`: `neptype_voice_model_id()`, or the same identifier written in at build time where the process that reports has not loaded the library | compare models after a swap |
| `ended_by` | person, silence, no_speech, limit, time_cap, field_change, interrupted, error | how dictations end |
| `error_code` | none, or the library error code | what fails |
| `mode` | nepali_en, all_nepali | where it is used |
| `phrases` | 0, 1, 2–5, 6–20, 21+ | phrases inserted |
| `speech_seconds` | 0–2, 2–5, 5–15, 15–60, 60+ | how long people speak |
| `words` | 0, 1–3, 4–10, 11–30, 31+ | how much text a dictation gives |
| `wait` | none, under 0.5 s, 0.5–1.5 s, over 1.5 s | slowest finish-to-text wait |
| `first_use_load` | not a first use, under 2 s, 2–4 s, over 4 s | load budget in the field |
| `outcome` | none, kept, edited, undone, deleted, unknown | was the text used |
| `edited_share` | none, 0, 1–10%, 11–30%, 31–60%, over 60%, unknown | how much was corrected |
| `transcript_restored` | yes, no | did a word rule get it wrong |
| `rules_enabled` | none, loanwords, digits, both | which word rules were switched on |

`interrupted` is a call, an alarm, a lock or a lost or changed audio device. `none` is
the value when nothing was inserted. `rules_enabled` is what the platform
passed as flags; the engine does not report which rule fired, and
`transcript_restored` is the signal that one misfired.

`outcome` and `edited_share` are measured by the platform over everything the dictation
inserted, from the microphone turning off until the field changes, the next dictation
starts or 60 s pass, whichever is first, plus edits made while it was still running:
`undone` if every insertion was undone, `deleted` if every inserted character was
removed, `edited` if some were removed or text was typed inside an inserted range, else
`kept`. `edited_share` is removed inserted characters divided by inserted characters.
Where the platform cannot see the edit (a system keyboard that cannot read the field),
both are `unknown`.

Mac, Windows and Linux have no analytics and get none for voice typing, so these numbers
cover iPhone, iPad and Android only.

From these: users and dictations per platform, share that heard nothing or failed, share
of generated text not used (`undone` + `deleted`), share corrected and by how much, and
waits against the budgets. Never sent: audio, any transcript or partial text, any word,
exact durations or counts, the app or field being typed into.

### 13. One practice screen, in onboarding and from the settings

The maintainer wants one onboarding screen where people can practise voice typing, and
approved its design on 2026-12-24 (an iPhone mockup; other platforms keep its states and
wording and use their own controls). The `voice-practice` spec fixes what it does.

- **Exactly one screen.** Anything else a platform has to explain about voice typing is
  explained when the person first uses it in the keyboard, or on the success state of this
  screen, as Full Access is on the iPhone.
- **States.** Three are not in the mockup and are added because they will be seen:
  getting ready (the first load may take up to 4 s), writing (between the microphone
  turning off and the text), and failed.

| State | When | Shows |
| --- | --- | --- |
| start | screen opened, or another try | title, sentence, microphone control, empty text box |
| getting ready | model loading after the first press | the same, control busy |
| listening | speech is being captured | stop control, moving level bars or the platform's indicator |
| writing | microphone off, text not there | control busy |
| success | text returned | the recognised text, Try again, how to use it in any app, Next |
| nothing heard | `no_speech` or 8 s of silence | one tip, control to try again |
| microphone off | permission denied | how to turn it on, Open Settings |
| unavailable | load failed | one line, no other try |
| failed | `error` after loading, or a cause from the list below | one line, a tip when the cause is known, control to try again |

- **One phrase.** In a keyboard the microphone stays on for the next phrase. Here the text
  is the point, so the first phrase ends the practice.
- **The switch.** The settings entry in the approved design has an on/off switch. It hides
  the mic key and the practice entry, because the success state would otherwise tell
  people to use something that is off.
- **From the settings.** The same screen without page marks. "Done" replaces "Next",
  which would lead nowhere.
- **Wording.** In `shared/voice/strings.json`. English is from the approved mockup, except
  the rows marked new. Placeholders:

  | Placeholder | Filled in |
  | --- | --- |
  | `{device}` | phone, tablet, iPad, Mac, PC, computer |
  | `{press}` | Tap, Click or Press |
  | `{trigger}` | how voice typing is started on that platform |
  | `{settings}` | the name of the system's settings, also used on the button |
  | `{mic_app}` | the name the system lists for the microphone (NepType; NepType Nepali on the Mac) |
  | `{mic_path}` | where the switch is (Settings; System Settings; on Android the app's settings page, "Permissions", then "Microphone") |
  | `{keyboard}` | the name of NepType's keyboard in the system's list |

- **Nepali.** No NepType app has a Nepali interface, so `strings.json` holds these
  texts in English only for now (the Beta label is there in both languages), keyed by language so that Nepali can be added without a format change. The
  drafts stay in this table and nobody has to approve them yet. They are reviewed when an
  app gets a Nepali interface, which is a change of its own. The privacy policy is on the
  website, which is in both languages, so its Nepali text is needed now (Decision 9).

| Key | English | Nepali (draft) |
| --- | --- | --- |
| title | Try voice typing | बोलेर लेखी हेर्नुहोस् |
| beta | Beta | बिटा |
| instruction | {press} the microphone and speak. | माइक्रोफोन थिचेर बोल्नुहोस्। |
| say_this | Say this | यसो भन्नुहोस् |
| sentence | म आज office जान्छु | म आज office जान्छु |
| start | {press} to speak | बोल्न थिच्नुहोस् |
| start_label | Start voice typing | बोलेर लेख्न सुरु गर्नुहोस् |
| stop_label | Stop voice typing | बोलेर लेख्न रोक्नुहोस् |
| text_box | Your words appear here | तपाईंका शब्द यहाँ देखिन्छन् |
| getting_ready (new) | Getting ready… | तयार हुँदै छ… |
| listening | Listening. {press} to stop. | सुन्दै छ। रोक्न थिच्नुहोस्। |
| writing (new) | Writing your words… | तपाईंका शब्द लेख्दै छ… |
| privacy | Your voice never leaves your {device} | तपाईंको आवाज {device}बाट बाहिर जाँदैन |
| not_now | Not now | अहिले होइन |
| next | Next | अर्को |
| done (new) | Done | भयो |
| success_title | It works | सफल भयो |
| success_text | You just typed with your voice. | तपाईंले भर्खर बोलेर लेख्नुभयो। |
| try_again | Try again | फेरि प्रयास गर्नुहोस् |
| use_title | Use it in any app | जुनसुकै एपमा चलाउनुहोस् |
| use_title_pad (new) | Use it in the typing pad | टाइपिङ प्याडमा चलाउनुहोस् |
| use_text | {trigger} | {trigger} |
| quiet_title | We didn’t hear anything | केही सुनिएन |
| quiet_tip_phone | Hold the {device} a little closer and speak normally. | {device} अलि नजिक ल्याएर सामान्य रूपमा बोल्नुहोस्। |
| quiet_tip_computer (new) | Move a little closer to the microphone and speak normally. | माइक्रोफोनको अलि नजिक गएर सामान्य रूपमा बोल्नुहोस्। |
| quiet_again | {press} to try again | फेरि प्रयास गर्न थिच्नुहोस् |
| mic_off_title | Microphone is off | माइक्रोफोन बन्द छ |
| mic_off_text | To use voice typing, turn on Microphone for {mic_app} in {mic_path}. | बोलेर लेख्न {mic_path} मा {mic_app} का लागि Microphone खोल्नुहोस्। |
| mic_off_text_windows (new) | To use voice typing, turn on “Let desktop apps access your microphone” in {settings}. | बोलेर लेख्न {settings} मा “Let desktop apps access your microphone” खोल्नुहोस्। |
| open_settings | Open {settings} | {settings} खोल्नुहोस् |
| unavailable_title (new) | Voice typing isn’t available right now | बोलेर लेख्ने सुविधा अहिले उपलब्ध छैन |
| unavailable_text (new) | You can go on. Typing works as usual. | अगाडि बढ्न सक्नुहुन्छ। टाइपिङ सधैँझैँ चल्छ। |
| failed_title (new) | That didn’t work | यसपटक भएन |
| no_mic_title (new) | No microphone found | माइक्रोफोन भेटिएन |
| no_mic_tip (new) | Connect a microphone, then try again. | माइक्रोफोन जोडेर फेरि प्रयास गर्नुहोस्। |
| mic_lost_title (new) | The microphone was disconnected | माइक्रोफोन छुट्यो |
| mic_lost_tip (new) | Connect it again, then try again. | फेरि जोडेर प्रयास गर्नुहोस्। |
| mic_busy_title (new) | Another app is using the microphone | अर्को एपले माइक्रोफोन चलाइरहेको छ |
| mic_busy_tip (new) | Close that app, then try again. | त्यो एप बन्द गरेर फेरि प्रयास गर्नुहोस्। |
| no_sound_title (new) | The sound system can’t be reached | साउन्ड सिस्टम चलेको छैन |
| no_sound_tip (new) | Check your {device}’s sound settings, then try again. | {device}को साउन्ड सेटिङ हेरेर फेरि प्रयास गर्नुहोस्। |
| low_memory_title (new) | Not enough free memory | खाली मेमोरी पुगेन |
| low_memory_tip (new) | Close some apps, then try again. | केही एप बन्द गरेर फेरि प्रयास गर्नुहोस्। |
| secure_title (new) | Another app is keeping the keyboard private | अर्को एपले किबोर्ड सुरक्षित राखेको छ |
| secure_tip (new) | Leave the password field or close that app, then try again. | पासवर्ड लेख्ने ठाउँ वा त्यो एप बन्द गरेर फेरि प्रयास गर्नुहोस्। |
| keyboard_title (new) | Your {device} didn’t switch to {keyboard} | {device}ले {keyboard} छानेन |
| keyboard_tip (new) | Choose it in the input menu, then try again. | इनपुट मेनुबाट छानेर फेरि प्रयास गर्नुहोस्। |
| settings_title | Voice typing | बोलेर लेख्ने |
| settings_text | {trigger} | {trigger} |
| settings_practice | Practice voice typing | बोलेर लेख्ने अभ्यास |

- **Which code listens.** Either the app itself records and uses the voice library, or
  the screen has a plain text field in which NepType's own keyboard or input method
  dictates. The first works before the keyboard is switched on; the second needs no
  voice library in the app and practises the real thing. Each platform chooses. Where a
  helper process owns the microphone (Windows, Linux), the app may listen through it. If
  the app and another process exchange messages that other programs can send, a message
  alone must never open the microphone: the start needs a sign of the person's press that
  another program cannot forge.
- **No `voice_dictation` event.** Practice text is always thrown away, so counting it
  would make voice typing look less useful than it is.
- **Platforms.** iPhone, Android, Mac and Windows have a first-run guide today, and the
  screen joins it. Linux has no guide; there the screen is a page in the typing pad's
  window, opened once on first start. Where the installed package has only the pad, it uses
  `use_title_pad`, because "any app" would be untrue.
- **Layout rules of the phone guides.** `openspec/specs/setup-guide` covers the iPhone and
  Android guides and lists the pages whose body stays at the top. This page belongs there,
  because a centred body would move the microphone button with every state. The Android
  change carries that edit, for both apps, since Android ships before the iPhone; two
  changes editing one requirement would overwrite each other. If the iPhone change lands
  first, it takes the edit over.

**Considered on 2026-12-24 and dropped by the maintainer: voice typing as an optional
download.** At 29.7 MB the model is small enough to ship with the app, which needs no
server, no download screens and no change to the "no model downloads" statements.

**Statements that are wrong already**, apart from voice typing: the About text in
`Sources/NepaliKeyboard/main.swift` and the first paragraph of `README.md` say there are
no network requests, but the Mac app checks for updates. The Mac change corrects the
About text; `README.md` needs the maintainer's approval by name.

## Risks / Trade-offs

- [42% word error rate is high for a keyboard] → Voice typing ships as a labelled new
  feature, the transcript is one undo away, and the accuracy check makes any model or
  gate change measurable. The maintainer has decided it ships labelled Beta.
- [Cactus source is closed and builds can disappear] → Pin by revision and hash; keep the
  manifest able to point at a mirror; the stub keeps every target building.
- [32-bit Windows, Android emulator and Intel iOS simulator users get no voice typing] →
  Stated in the UI and release notes by the platform changes.
- [The energy gate lets noise through or cuts quiet speakers] → Thresholds are tuned on
  fixtures; the minimum-speech rule covers the measured failure; a neural detector is the
  recorded fallback.
- [Streaming may be worse than whole-clip for Nepali] → Decision 4's gate; the ABI does
  not change either way.
- [Memory cannot be returned without ending the process] → Stated in the platform
  contract; measured in the budget task; platforms with tight limits choose the process.
- [The shared libraries for Windows, Linux and Intel macOS have only run on hosted virtual
  machines] → CI opens and runs them, the less common processors after a merge; each platform change tries a real
  computer. Failure means the stub on that target. On Windows the fallback is the static archive with an LLVM
  MinGW build of the voice DLL.
- [The Apple archives are built for a newer system than NepType's oldest, and one missing
  symbol stops the whole app from starting] → The library brings the two missing symbols and
  the import check covers the rest (Decision 2). Starting on macOS 13 and iOS 17 themselves
  was not tried here; the Mac and iOS changes check it.
- [A dictation never ends in a noisy room] → The microphone turns off after any
  `no_speech`, `limit` or `error` result and 5 minutes after it started, whatever the
  gate hears.
- [A third-party DLL or dylib is loaded at run time] → It is pinned by hash, shipped
  inside the signed package, loaded only from the app's own directory by full path, and
  covered by the same symbol, no-network and no-files checks as the archives.
- [Linux shared library exports the C++ allocation operators] → Load it with local
  visibility and test in a host that uses the system C++ library (the GTK pad).
- [Linux static archive needs libc++ and glibc, kept only as the fallback] → Link libc++
  statically into the voice library; taking this fallback drops musl, by a spec change.
- [The reverse loanword mapping turns a Nepali word into English] → Reviewed list only,
  one-step restore of the transcript, and a setting to turn it off.
- [A Cactus binary writes or deletes a file we do not know about] → The no-files test; if
  it fails, voice typing does not ship until the cause is understood. A run with all writes
  denied already works.
- [Hash check at load adds time] → Inside the 4 s budget, and it runs once per process,
  at load.
- [Voice analytics contradict sentences in the published privacy policy] → The policy
  edit rewords them in the same release (Decision 9).
- [Apache-2.0 mirroring rests on a licence file beside closed-source binaries] → Confirm
  with the licence text in the release before the maintainer uploads anything (task 11.2).

## Migration Plan

Nothing ships from this change alone. Order: vendoring and the stub; the accuracy check's
clips and scorer; the library with the whole-clip path, its first scores and the streaming
measurement; engine post-processing; the baseline, which needs the engine step; the offline
and no-files checks and the other targets in CI. The streaming decision and everything else
that waits for people is in the last group of the tasks, "Manual and later", and does not
hold back archiving this change. A platform change
can start on its UI against the stub as soon as the header exists. Rollback is removing
the mic key in the platform; the library and model can stay in the package unused or be
dropped from packaging without touching typing.

## Decided by the maintainer (2026-12-24)

- The model is bundled with the app; there is no separate download (confirmed after an
  optional download was considered).
- Onboarding has exactly one voice screen, for practising, which can be skipped
  (Decision 13). Its design is approved; the settings get an on/off switch and
  "Practice voice typing".
- Voice typing ships labelled Beta.
- The model must be replaceable without touching frontends (Decision 11).
- The Devanagari-loanword-to-English mapping defaults to on in Nepali + EN mode.
- Number words to digits is wanted; it and the loanword mapping are the separate change
  `voice-text-normalization`.
- Content-free analytics are wanted (Decision 12), with the word-count and edited-share
  ranges kept; the privacy policy sentences they contradict are reworded (Decision 9).
- The pinned Cactus libraries and the model are mirrored on the project's own storage,
  with Hugging Face as the second URL.
- Cactus Compute may still be asked for an Intel macOS static library, but it is no
  longer needed: Intel Macs are served by the shared library from the release's wheel.
  The Intel iOS simulator, the Android x86_64 emulator and 32-bit Windows have no voice
  typing and use the stub.
- The accuracy check starts with FLEURS Nepali only. A set of mixed Nepali-English
  recordings and a release pass mark are added (Decision 10); until the recordings exist
  the check reports them as pending. The 70% is provisional and is confirmed or changed
  once they are measured.
- The practice screen's layout is approved on all five platforms, except the microphone's
  position on iPhone and Android, which is still being changed.
- Phrase pause 2.0 s, microphone off after 8 s without speech, 120 s per phrase. The
  microphone also turns off after a `limit` result and 5 minutes after a dictation starts
  (5 minutes accepted "for now").
- Each platform change names its reference device for the budgets.
- NepType's mic key is hidden in English mode; the system's dictation may be offered
  where the platform allows.
- `voice-text-normalization` is built after this change's engine tasks (group 7) and
  does not wait for the platforms; platforms pass its flag bits from the start.

- Release order: Mac, Android, Windows, iPhone, Linux.
- Typing a character ends a dictation on desktops; the characters are kept.
- Desktop input methods may offer voice typing in fields whose kind is unknown, on a
  deliberate action only.
- No voice analytics on Mac, Windows or Linux for now.
- On iOS the microphone may stay open between dictations inside a voice session, closing
  after an error, at the 5-minute cap and on lock. The keyboard opens the app to start a
  session; the App Store risk is accepted for the experiment and decided again before
  submission.
- Restore covers the latest phrase only on iPhone and Android.
- Test devices: a MacBook Pro with an M3 Pro for the Mac (Intel under Rosetta); the
  iPhone SE simulator, and the maintainer's own iPhone for the iOS experiment; an
  Android emulator with an arm64 image, 3 GB of memory and a
  small screen; for Windows no PC, so CI and code review only. All of these except the
  Mac and the iPhone show that voice typing works, not how fast it is: a simulator runs on the
  Mac's processor and does not enforce a phone's memory limits.

## Open Questions

For the maintainer:

1. Where are the recordings kept? Recommended: a private GitHub repository, with a
   read-only token as an Actions secret in this one. Both are the maintainer's to create.
2. Who are the other 4 to 7 speakers? The mark cannot be met with fewer than 5 in all.

The technical point that is still open, streaming with mixed speech, is settled by the
streaming decision in group 11 of the tasks.
