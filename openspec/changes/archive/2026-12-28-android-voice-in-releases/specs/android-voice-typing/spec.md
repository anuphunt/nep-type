## ADDED Requirements

### Requirement: An Android build has voice typing unless it is turned off for that build

One build value, the environment variable `NEPTYPE_VOICE`, SHALL decide whether an Android
build has voice typing: `1` or unset for yes, `0` for no. Any other value SHALL stop the
build with a message. It SHALL decide debug and release builds alike. A build with voice
typing SHALL stop when the model or the voice library of an ABI it packages is not staged.

A build without voice typing SHALL have `VOICE_TYPING_ENABLED` false and MUST NOT contain the
model, its asset pack, the voice library or its JNI library, the voice licence files, the
microphone permission or feature, or the voice process's service, and SHALL need none of the
voice files to be staged. What "Microphone permission is declared and optional", "Builds for
every ABI" and "Model delivery" require SHALL apply only to builds with voice typing. CI SHALL build a release of each kind and
check that each holds what fits it.

#### Scenario: Ordinary release

- **WHEN** `gradle bundleRelease` is run with `NEPTYPE_VOICE` unset
- **THEN** the bundle has the model, the voice libraries for every ABI and the microphone permission, and the package check passes

#### Scenario: Release without voice typing

- **WHEN** `gradle bundleRelease` is run with `NEPTYPE_VOICE=0`, also right after a build with voice typing
- **THEN** the check for a release without voice typing passes, and it fails for an ordinary release

#### Scenario: Debug build without voice typing

- **WHEN** `gradle assembleDebug` is run with `NEPTYPE_VOICE=0`, right after one with voice typing
- **THEN** the APK has no model, voice library, voice licence file or `RECORD_AUDIO`

#### Scenario: Voice files not staged

- **WHEN** a release is built with `NEPTYPE_VOICE` unset and the model or a voice library is missing
- **THEN** the build stops and names the missing file or the script that stages it

#### Scenario: Unknown value

- **WHEN** a build is run with `NEPTYPE_VOICE=yes`
- **THEN** it stops with a message before building

### Requirement: Before the first public Android release with voice typing

An Android release with voice typing SHALL NOT be public until the privacy policy names voice
typing on Android as "Privacy policy before the first Android mic key" requires, and the terms
for giving out the speech runtime's binaries have been settled by the maintainer. A test on a
real phone SHALL NOT be a condition; the release notes then say what "Play Console
declarations" requires.

#### Scenario: Policy not published

- **WHEN** a release with voice typing is ready and the website's policy does not name voice typing on Android
- **THEN** that release is not made public

#### Scenario: No real phone was measured

- **WHEN** every other condition is met and voice typing has run on an emulator only
- **THEN** the release may be public as Beta, and its notes say that speed and memory were not measured on a real phone
