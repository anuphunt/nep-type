## MODIFIED Requirements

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
