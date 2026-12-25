# Proposal

## Why

People who type Nepali on NepType also want to speak it, and they mix English into
Nepali sentences when they do. A small on-device model that writes spoken Nepali in
Devanagari and spoken English in Latin letters now exists (Shruti Nepali on the Cactus
engine), so voice typing can be added without giving up what NepType promises: offline,
no accounts, no model downloads, nothing sent anywhere.

Voice typing is going to all five platforms. Without a shared base each platform would
link the speech runtime its own way, prepare audio differently, and treat the transcript
differently. This change defines everything the five platform changes reuse.

## What Changes

- Pin the Cactus 4.2.2 libraries (static archives, and shared libraries from the
  release's wheels where an archive cannot be used) and the model by revision and SHA-256
  in a committed manifest, fetch them at build time, and keep them out of Git, the way
  `neptype.pack` is handled.
- Add one voice library, a new Rust crate `voice/` with its own C header
  `shared/include/neptype_voice.h` (ABI 1), separate from the typing engine. Every
  frontend calls it; none talks to Cactus.
- Build that library as a stub on architectures Cactus does not publish (Intel iOS
  simulator, Android x86_64, 32-bit Windows), so every target still builds and the
  platform hides the mic key there.
- Prepare audio in the library: accept mono PCM at 16, 44.1 or 48 kHz, resample to
  16 kHz, gate out silence and noise so near-silent audio is never transcribed, limit an
  utterance to 120 s, and always transcribe as Nepali.
- Add one typing-engine function (engine ABI 3 → 4, with the three adapters that check the
  number updated) and two composer actions
  that turn the raw transcript into the text to insert: spacing, no invented punctuation,
  and English written in Nepali letters in All Nepali mode. Number words to digits and
  Devanagari-written English loanwords back to English are the separate change
  `voice-text-normalization`, reached through a reserved `flags` argument.
- Make the model a replaceable part: everything model-specific lives in the manifest, so
  a later model for the same runtime is a manifest change plus a new accuracy baseline.
- Ship voice typing labelled Beta, with phrase-by-phrase continuous dictation, and a
  fixed list of content-free analytics fields.
- Define how the result enters the document: nothing before the final result, one edit,
  one undo step, the transcript kept as a choice.
- Enforce the offline and nothing-stored promises with tests (imported-symbol check,
  transcription inside a no-network sandbox, a no-files-touched check), and list the
  privacy policy and third-party notice updates that must ship with voice typing.
- Set size, memory, load-time and speed budgets, and add a voice accuracy check with a
  stored baseline, a private set of mixed Nepali-English recordings, and a pass mark that
  every platform meets before voice typing is released to the public.
- Specify one skippable onboarding screen where people can practise voice typing, which the
  settings can open again beside an on/off switch, with shared wording.
- Give the platform changes a written contract (`design.md`, "Platform contract").

Nothing a person sees changes from this change alone. No mic key, permission prompt or
capture code is part of it; those are the five platform changes.

Out of scope: voice typing on the website, voice commands, spoken punctuation, automatic
punctuation, keyword biasing, any retraining of the model, and the word rules of
`voice-text-normalization`.

## Capabilities

### New Capabilities

- `voice-runtime`: how the Cactus libraries and the speech model are pinned, fetched,
  verified and kept out of Git, and which architectures get a real or a stub library.
- `voice-library`: the shared voice library's C ABI, its session lifecycle, and the audio
  preparation every platform shares (formats, resampling, voice gate, limits, language).
- `voice-text`: how the typing engine turns a transcript into inserted text, and how that
  text enters a document without losing the person's text, caret or undo history.
- `voice-practice`: the one onboarding screen for practising voice typing, and what it may
  not do (block setup, store anything, count as use).
- `voice-privacy`: the offline, nothing-stored and content-free analytics guarantees, how tests
  enforce them, and the privacy policy and third-party notice updates.
- `voice-quality`: the size, memory, load-time and speed budgets and the voice accuracy
  check.

### Modified Capabilities

None. No requirement in `openspec/specs/` changes; typing behaviour is untouched.

## Impact

- New: `voice/` crate, `shared/include/neptype_voice.h`, `voice/vendor/manifest.json`,
  `scripts/fetch-voice-runtime.py`, `scripts/voice-runtime.py`,
  `scripts/build-apple-voice.sh`, `shared/voice/`,
  `scripts/verify-voice-accuracy.sh`, `evaluation/voice/`.
- Changed: `engine/src` (one new function and two composer actions),
  `shared/include/neptype_engine.h` (ABI 4, one added function),
  `shared/cpp/neptype_jni.cpp`, `shared/cpp/engine.hpp` and
  `shared/python/neptype_engine.py` (ABI check), `neptype-conformance` (one operation),
  `.gitignore`, CI workflows,
  `THIRD_PARTY_NOTICES.md` (with the maintainer's approval). `landing-page/legal-pages.mjs` changes in the first platform
  change that ships a mic key, not here.
- New third-party material: Cactus engine (Apache-2.0) and Shruti Nepali (Apache-2.0,
  with its `NOTICE`); FLEURS Nepali test clips (CC-BY-4.0) fetched for the accuracy check
  only and not shipped.
- Package size grows by about 30 MB for the model plus up to 6 MB per architecture for
  the library, once a platform ships voice typing.
- Intel macOS, Windows and Linux packages also carry one Cactus shared library.
- No change to typing accuracy, the dictionary pack format or the website engine.
