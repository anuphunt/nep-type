# voice-runtime Specification

## Purpose

Defines how the third-party speech runtime (Cactus libraries) and the speech model are
pinned, fetched, verified and kept out of Git, and which
architectures get a working voice library.
## Requirements
### Requirement: Pinned voice runtime manifest

The repository SHALL hold one committed manifest, `voice/vendor/manifest.json`, that pins
the Cactus version, the source repository and revision commit for the Cactus libraries
and for the model, and the size and SHA-256 of every file used: `libcactus.a` and
`cactus.h` for each target that links the archive, the wheel and the shared library
extracted from it for each target that uses one, the Cactus `LICENSE`, the model file,
and the model's `LICENSE` and `NOTICE`. A revision SHALL be a commit identifier, never a branch
name.

#### Scenario: Manifest names every file by hash

- **WHEN** the manifest is read
- **THEN** every file the build links or packages has a size and a SHA-256, and each source has a revision commit rather than a branch name

#### Scenario: Model pin matches the chosen file

- **WHEN** the staged `voice-model.bin` is measured
- **THEN** its size and SHA-256 equal the values in the manifest's model block, and the voice library's compiled-in values equal them too

### Requirement: The model can be replaced through the manifest alone

Everything that depends on which model is used SHALL be read from the manifest's model
block: identifier, file, size, SHA-256, source and revision, licence and notice files,
runtime, language tag, sample rate and whether streaming is used. Frontend code, the
voice header and the typing engine SHALL NOT contain the model's name, size or hash, and
packages SHALL carry the model under the neutral file name `voice-model.bin`. Replacing
the model with another one for the same runtime SHALL require no change outside the
manifest, the accuracy baseline and the third-party notices.

#### Scenario: Swapping to another model of the same runtime

- **WHEN** the manifest's model block is pointed at a different valid model file for the same runtime and the build is run
- **THEN** every platform builds, packages and loads the new model with no source change outside the manifest, and `neptype_voice_model_id()` reports the new identifier

#### Scenario: No model name outside the manifest

- **WHEN** the repository's source, excluding the manifest, the notices and OpenSpec files, is searched for the model's file name and hash
- **THEN** nothing is found

#### Scenario: A swapped model must pass the same checks

- **WHEN** the model block is changed
- **THEN** the accuracy check fails until a new baseline is committed, and the privacy and budget checks run unchanged against the new model

### Requirement: Runtime files are fetched at build time and verified

A fetch script SHALL download the pinned files into an ignored build directory, verify the
size and SHA-256 of every file against the manifest, and fail without leaving a usable
file when any check fails. A copy that already verifies SHALL be reused without network
access. Sources SHALL be tried in the manifest's order, and the hash alone SHALL decide
whether a copy is accepted. The staged files SHALL have the layout given in the design's
Platform contract.

#### Scenario: Hash mismatch stops the build

- **WHEN** a downloaded file's SHA-256 differs from the manifest
- **THEN** the fetch script exits with an error, the file is not staged, and the voice library is not built from it

#### Scenario: Verified copy is reused offline

- **WHEN** the fetch script runs with no network access and every pinned file is already present and verifies
- **THEN** it succeeds without attempting a download

#### Scenario: First source fails

- **WHEN** the first source of a file does not answer or gives a file that does not verify
- **THEN** the script tries the next source and accepts its copy only if it verifies

#### Scenario: Staged files can be checked

- **WHEN** `python3 scripts/voice-runtime.py check` runs
- **THEN** it reports success only if every staged file matches the manifest

### Requirement: Runtime binaries and the model stay out of Git

The Cactus binaries SHALL NOT be committed (`libcactus.a`, `libcactus.dylib`,
`libcactus.dll`, `libcactus.so`), nor `cactus.h` copies fetched from the release, nor
the model under any name. `.gitignore` SHALL cover `*.cact`, `voice-model.bin`, `libcactus.*`, the
fetch directory and the voice crate's build directory. The accuracy check's committed
files under `evaluation/voice/` SHALL NOT be ignored; its fetched audio SHALL be.

#### Scenario: Fetched files are ignored

- **WHEN** the fetch script has run in a clean checkout
- **THEN** `git status` shows no untracked file from the fetch directory and no `.cact` file

#### Scenario: A packaging copy is ignored

- **WHEN** a platform's packaging step copies `voice-model.bin` or a `libcactus` file into its own resources
- **THEN** `git status` does not list the copy

#### Scenario: Evaluation files can be committed

- **WHEN** `git check-ignore` is run on `evaluation/voice/baseline.json`
- **THEN** it reports the file as not ignored

### Requirement: Supported and stub targets

The voice library SHALL use the pinned Cactus runtime on iOS arm64 (device and
simulator), Android arm64-v8a and armeabi-v7a, macOS arm64 and x86_64, Windows x86_64 and
arm64, and Linux x86_64 and arm64: the static archive where one exists and the
platform's toolchain can link it, otherwise the pinned shared library, which is the case
for macOS x86_64, for Windows and for Linux. On Linux both glibc 2.17 or newer and musl
1.2 SHALL be supported, each with the shared library built for it. On every other target
that NepType builds, including the iOS x86_64 simulator, Android x86_64 and 32-bit
Windows, it SHALL build as a stub that exports the same functions, reports itself
unsupported and needs no Cactus file.

When the environment variable `NEPTYPE_VOICE_STUB` is `1`, the voice library SHALL build as that
stub for any target, also one with a manifest entry, for app builds without voice typing.
When it is unset, nothing changes. A stub made this way SHALL be staged apart from the real library.

A Cactus shared library SHALL NOT be a link-time dependency of the voice library or of
any NepType program. The voice library SHALL open it itself, when the model is loaded,
from the absolute path the platform gave to `neptype_voice_set_runtime_library`, after
checking it against the manifest's SHA-256 (on macOS the hash is checked on the staged
file at build time and the shipped copy is covered by the app's code signature).

On Apple platforms the voice library SHALL be linkable into one program together with the
typing engine's static library, and SHALL make no symbol visible except its own functions.

#### Scenario: Both libraries in one Apple program

- **WHEN** a macOS program and an iOS program each link the typing engine's and the voice library's static libraries
- **THEN** both link without a duplicate symbol, and the voice library's visible symbols all start with `neptype_voice_`

#### Scenario: Oldest supported Apple system

- **WHEN** the imports of the built Apple library are listed for each architecture
- **THEN** each one is also imported by the pinned runtime library built for macOS 11, or is on a short reviewed list with the system version that introduced it, none newer than macOS 13 or iOS 17; the imports of the Rust standard library are on that list as one group, because Rust's own deployment target is older

#### Scenario: Oldest glibc

- **WHEN** the symbol versions required by the glibc build of the voice library are read
- **THEN** none is newer than glibc 2.17

#### Scenario: Intel Mac transcribes

- **WHEN** the fixture runner is built for macOS x86_64 and transcribes the accuracy set
- **THEN** `neptype_voice_supported()` returns 1 and word error rate is within 1.0 point of the macOS arm64 result

#### Scenario: Linux on glibc and on musl

- **WHEN** the fixture runner is run on a glibc 2.17 system and on a musl 1.2 system, on a machine without libc++ installed
- **THEN** both load the model and, on the same machine, pass the speech runtime 16 kHz samples that differ by no more than one 16-bit step (1/32768) at any sample of the accuracy set, fed at 16000 Hz and at 48000 Hz, and each one's word error rate is at most 1.0 point above the baseline for that processor, or above the macOS arm64 baseline where it has none

#### Scenario: Shared runtime library does not replace the host's allocator

- **WHEN** the Linux voice library is loaded into a program that uses the system C++ library
- **THEN** that program's `operator new` and `operator delete` still resolve to the system library

#### Scenario: Shared runtime library is pinned and loaded from the package only

- **WHEN** the voice library uses a Cactus shared library
- **THEN** that file's SHA-256 is in the manifest, it is shipped inside the app package, and it is opened by the configured absolute path and from nowhere else

#### Scenario: A different file at the configured path

- **WHEN** the file at the configured path is not the pinned library, on Windows or Linux
- **THEN** load returns the runtime-library error code and the file is not opened

#### Scenario: Missing shared runtime library

- **WHEN** the Cactus shared library is absent from the package
- **THEN** the app and the keyboard start, typing is unaffected, `neptype_voice_set_runtime_library` returns the runtime-library error code and the mic key is not offered

#### Scenario: Shared runtime library cannot be opened

- **WHEN** the file is present but the system refuses to open it
- **THEN** load returns the runtime-library error code, typing is unaffected, and the frontend hides the mic key at least until the process that loads the model restarts

#### Scenario: Stub target builds without Cactus

- **WHEN** the voice library is built for a target with no manifest entry
- **THEN** the build succeeds without downloading or linking any Cactus file and `neptype_voice_supported()` returns 0

#### Scenario: Stub asked for on a supported target

- **WHEN** the voice library is built for iOS arm64 with `NEPTYPE_VOICE_STUB=1`, without the Cactus files staged
- **THEN** the build succeeds, `neptype_voice_supported()` returns 0, and a real library staged earlier is unchanged

#### Scenario: Supported target reports support

- **WHEN** the voice library is built for a target with a manifest entry and `NEPTYPE_VOICE_STUB` is not set
- **THEN** `neptype_voice_supported()` returns 1

#### Scenario: Stub refuses to load

- **WHEN** `neptype_voice_load_path` or `neptype_voice_load_fd` is called on a stub build
- **THEN** it returns the unsupported error code and loads nothing

### Requirement: Model packaging follows support

A package SHALL include the model file exactly once, uncompressed, when it contains
at least one supported architecture, and SHALL NOT include it when every architecture in
the package is a stub.

#### Scenario: Universal package carries one model

- **WHEN** a package contains a supported and a stub architecture
- **THEN** it contains one uncompressed copy of the model

#### Scenario: Stub-only package carries no model

- **WHEN** a package contains only stub architectures
- **THEN** it contains no model file

### Requirement: Licence files ship with the runtime

Every package that includes the voice library or the model SHALL include the Cactus
`LICENSE`, the model's `LICENSE` and the model's `NOTICE`, unmodified.

#### Scenario: Notice is packaged

- **WHEN** a package that includes the model is inspected
- **THEN** it contains the model's `NOTICE` and both licence files, byte-identical to the pinned copies

