## RENAMED Requirements

- FROM: `### Requirement: Voice typing is offered on both Mac architectures, with its files present, in the Nepali modes`
- TO: `### Requirement: Voice typing is offered on Apple silicon Macs, with its files present, in the Nepali modes`

- FROM: `### Requirement: The x86_64 runtime library is bundled, signed and opened only by the voice library`
- TO: `### Requirement: The x86_64 runtime library is bundled only when Intel Macs have voice typing`

- FROM: `### Requirement: Speed decides whether Intel Macs get voice typing`
- TO: `### Requirement: Intel Macs get voice typing only after a test on a real one`

## MODIFIED Requirements

### Requirement: Voice typing is offered on Apple silicon Macs, with its files present, in the Nepali modes

Voice typing SHALL be offered on Apple silicon Macs when the conditions of "offered" hold. It SHALL be turned off on Intel Macs until the requirement "Intel Macs get voice typing only after a test on a real one" is met; one build value SHALL name the architectures that have it. Where it is turned off, the practice screen, the voice settings and the mention in the About text SHALL be absent as well. Where voice typing is not offered, Option-V MUST NOT be handled by NepType (the key reaches the app as it does today), the microphone MUST NOT be requested, all typing behavior SHALL be unchanged, and the input menu SHALL show one disabled line in place of the voice item: `Voice typing (Beta) isn't available on this Mac` where the voice library reports it is not supported or voice typing is turned off for Intel Macs; `Voice typing (Beta) needs macOS N or later`, with the voice minimum in place of N, on an older macOS; `Voice typing (Beta) isn't available. Reinstall NepType.` where the library is supported but the model file is not in the bundle, the voice library refused the runtime library path at start, or a load has failed in this process; `Voice typing (Beta) is off. Turn it on in NepType → Typing Settings.` where only the person's switch prevents it; and `Voice typing (Beta) works in the Nepali modes. For English, use macOS Dictation (a macOS feature).` in English mode. The input method MUST NOT start macOS Dictation itself. If the typing mode is changed during a dictation, by key or by menu, the microphone SHALL turn off.

#### Scenario: Option-V on an Intel Mac

- **WHEN** a person on an Intel Mac with the release build presses Option-V in a Nepali mode with the U.S. layout
- **THEN** NepType does not handle the key, `√` is typed as it was before voice typing, no microphone prompt appears, and typing in every mode is unchanged

#### Scenario: Intel Mac menu

- **WHEN** the input menu is opened on an Intel Mac with the release build
- **THEN** it shows the disabled line `Voice typing (Beta) isn't available on this Mac`, and no voice item and no voice choices

#### Scenario: Intel Mac app

- **WHEN** Keyboard setup is finished and Typing Settings and About are opened in the release build on an Intel Mac
- **THEN** no practice screen opens, Typing Settings has no voice typing entry, and the About text does not mention voice typing

#### Scenario: Voice library not supported

- **WHEN** the voice library reports that it is not supported and the input menu is opened and Option-V is pressed with the U.S. layout
- **THEN** the menu shows the disabled line `Voice typing (Beta) isn't available on this Mac` and no voice item, NepType does not handle the key and `√` is typed as today

#### Scenario: macOS older than the voice minimum

- **WHEN** the voice minimum has been raised to 14.0 and the input method runs on macOS 13
- **THEN** the input method starts, typing works as today, the menu shows the disabled line `Voice typing (Beta) needs macOS 14.0 or later`, and Option-V types `√`

#### Scenario: Runtime library file missing on an Intel Mac

- **WHEN** the runtime library file is absent from the input method's bundle on an Intel Mac, in a build with voice typing on for Intel
- **THEN** the voice library refuses the path with its runtime-library error code, the input method starts, typing in every mode works as today, the menu shows the disabled line `Voice typing (Beta) isn't available. Reinstall NepType.`, Option-V is not handled and no microphone prompt appears

#### Scenario: Runtime library cannot be loaded

- **WHEN** the runtime library file is present on an Intel Mac, in a build with voice typing on for Intel, but the first load of the voice library returns the runtime-library error code
- **THEN** the microphone closes, nothing is inserted, the panel shows `Voice typing isn't available. Reinstall NepType.`, typing continues to work, and voice typing is not offered again until the input method restarts

#### Scenario: Model missing

- **WHEN** the model file is absent from the bundle and the input menu is opened
- **THEN** it shows the disabled line `Voice typing (Beta) isn't available. Reinstall NepType.` and Option-V is not handled

#### Scenario: English mode

- **WHEN** the input method is in English mode and the person opens the input menu and then presses Option-V
- **THEN** the menu shows the disabled English-mode line naming macOS Dictation as a macOS feature, and Option-V is not handled by NepType

#### Scenario: Switching to English while listening

- **WHEN** the microphone is on and the person presses Option-Z
- **THEN** the microphone turns off, the phrase in progress is inserted, and the mode then changes to English

### Requirement: The x86_64 runtime library is bundled only when Intel Macs have voice typing

While voice typing is turned off on Intel Macs, the app MUST NOT contain the x86_64 runtime library anywhere, and the build check SHALL fail when it does. When it is on for Intel, the input method bundle SHALL contain exactly one copy of the x86_64 runtime library, at `Contents/Frameworks/libcactus.dylib`, taken from the file the core staged, whose SHA-256 SHALL equal the value in the core's manifest when it is copied, before it is signed. The main app bundle outside the nested input method MUST NOT contain a copy. The library SHALL be signed with the same identity and Team ID as the input method, with hardened runtime, and the input method MUST NOT carry an entitlement that disables library validation. When it starts, on either architecture, the input method SHALL give the voice library the absolute path of that file inside its own running bundle, once, and MUST NOT take the path from a setting, an environment variable or the working directory. The input method MUST NOT link against the library, MUST NOT have a load command for it in either slice and MUST NOT open it itself; only the voice library opens it, on first use of voice typing. When the file is missing or cannot be opened the input method SHALL still start and typing SHALL be unaffected. The library MUST NOT be downloaded. On Apple silicon it MUST NOT be opened.

#### Scenario: No link to the runtime library

- **WHEN** the load commands of both slices of the built `NepTypeInput` are listed
- **THEN** none names `libcactus.dylib`

#### Scenario: Path is given at start and nothing is loaded

- **WHEN** the input method has started on an Intel Mac, in a build with voice typing on for Intel, and voice typing has not been used
- **THEN** the voice library has been given the path inside the bundle and the process's loaded images do not include `libcactus.dylib`

#### Scenario: Not in a build without voice typing on Intel

- **WHEN** `NepType.app`, built with voice typing off on Intel Macs, is searched for `libcactus.dylib`
- **THEN** no copy is found, and the build check fails when one is added

#### Scenario: One pinned copy in a build with voice typing on Intel

- **WHEN** `NepType.app`, built with voice typing on for Intel Macs, is searched for `libcactus.dylib`
- **THEN** exactly one copy is found, in the nested input method's `Contents/Frameworks`, and the staged file it was copied from has the SHA-256 in the core's manifest

#### Scenario: Staged library does not match the manifest

- **WHEN** the staged runtime library's SHA-256 differs from the core's manifest
- **THEN** that file is never copied: it is replaced by the pinned one, or the build stops with an error when that cannot be fetched

#### Scenario: Signed with the app

- **WHEN** the signature of the runtime library is read in a released input method with voice typing on for Intel
- **THEN** it is valid, uses hardened runtime and names the same Team ID as the input method

#### Scenario: A copy elsewhere is ignored

- **WHEN** a different `libcactus.dylib` is placed in the working directory and in `/usr/local/lib` and its folder is named in `DYLD_LIBRARY_PATH`, and voice typing is used on an Intel Mac with a release build that has it on for Intel
- **THEN** the library loaded is the one inside the input method's bundle

#### Scenario: Input method starts without the library

- **WHEN** the runtime library file is removed from a locally built input method and its x86_64 slice is started
- **THEN** the process starts and its typing self-checks pass

#### Scenario: Apple silicon does not load it

- **WHEN** voice typing is used on an Apple silicon Mac
- **THEN** the input method's loaded images do not include `libcactus.dylib`

### Requirement: The release stays universal and is signed for the microphone

The Mac release SHALL remain one universal download whose app and input method binaries contain both arm64 and x86_64 slices with a minimum macOS of 13.0 or lower, and the arm64 slice SHALL offer voice typing. The x86_64 slice SHALL offer it only when it is turned on for Intel Macs. The build SHALL fail if the x86_64 runtime library declares a minimum macOS above the voice minimum. The release script SHALL stop before notarization if the core's import check (`scripts/check-voice-library.py apple macosx`) fails for the voice library, which it does when either slice needs a system function that has not been checked on the oldest supported systems. The voice minimum SHALL be raised above 13.0 only after the built input method has been shown to start and type on macOS 13; the app and the input method SHALL keep 13.0. The input method's `Info.plist` SHALL state the voice minimum and the architectures on which voice typing can run. When building with voice typing, the release script SHALL stop at its start with a message when run on a Mac that cannot run both slices (an Intel Mac, or an Apple silicon Mac without Rosetta). The input method SHALL be signed with hardened runtime and exactly one entitlement, `com.apple.security.device.audio-input`. The main app MUST NOT carry that entitlement, and no network entitlement SHALL be added to either. The release script SHALL stop before notarization if the input method's entitlements differ, if its `NSMicrophoneUsageDescription` is missing or empty, if `voice-model.bin` or a staged licence file is missing, if the model does not match the SHA-256 in the core's manifest, if voice typing is not on for arm64, if a slice that has voice typing cannot load the bundled model through the voice library, or if a slice that does not have it fails to report that it is turned off. With voice typing on for Intel Macs it SHALL also stop if the runtime library is missing, is not x86_64, depends on a non-system library or is not signed with the input method's Team ID; with it off, if the runtime library is in the app. The voice library SHALL add at most 6 MB to the input method for each architecture, not counting the model and counting the runtime library for x86_64 even when it is not bundled, and the release script SHALL stop above that. The input method, the app and the DMG SHALL each be accepted by notarization as today. The release manifest SHALL record the model identifier the voice library reports.

#### Scenario: Entitlements on the release build

- **WHEN** the entitlements of the released input method and of the released app are read
- **THEN** the input method has exactly `com.apple.security.device.audio-input` set to true and the app has no `audio-input` entitlement

#### Scenario: Both slices present

- **WHEN** the architectures of the released `NepType` and `NepTypeInput` binaries are listed
- **THEN** each lists exactly arm64 and x86_64, and each slice's minimum macOS is 13.0 or lower

#### Scenario: Voice library needs a newer macOS

- **WHEN** a slice of the voice library imports a system function that has not been checked on the oldest supported systems
- **THEN** the core's import check fails naming the function, and the release script stops before notarization

#### Scenario: Runtime library built for a newer macOS

- **WHEN** the voice minimum is 13.0 and the x86_64 runtime library declares macOS 14.0
- **THEN** the input method build exits with an error naming the file and its version

#### Scenario: Runtime library fits the minimum macOS

- **WHEN** the minimum macOS of the staged x86_64 runtime library is read
- **THEN** it is no higher than the voice minimum (11.0 for the library pinned today)

#### Scenario: Release on a Mac that cannot run both slices

- **WHEN** the release script is run without `NEPTYPE_VOICE=0` on an Intel Mac, or on an Apple silicon Mac without Rosetta
- **THEN** it exits at once with a message that Mac releases with voice typing need Apple silicon with Rosetta

#### Scenario: Both slices are run before release

- **WHEN** the release script runs the built input method's model check as arm64 and as x86_64, with voice typing off on Intel Macs
- **THEN** arm64 exits 0 and prints the model identifier, x86_64 exits with the status that means turned off, and the script stops before notarization if either does not

#### Scenario: Voice typing on for both

- **WHEN** the same check runs in a build with voice typing on for Intel Macs
- **THEN** both exit 0 and print the same model identifier, and the script stops before notarization if either does not

#### Scenario: Apple silicon left out by mistake

- **WHEN** the built input method's `Info.plist` does not name arm64 as an architecture with voice typing
- **THEN** the build check fails and the release script stops before notarization

#### Scenario: Release stops without the model

- **WHEN** the release script runs and `voice-model.bin` is absent from the input method bundle
- **THEN** the script exits with an error before submitting anything for notarization

#### Scenario: Voice library too large

- **WHEN** the x86_64 slice's growth and `libcactus.dylib` together are over 6 MB
- **THEN** the release script exits with both figures before notarization

#### Scenario: Notarization accepted

- **WHEN** the input method signed with the entitlement is submitted for notarization
- **THEN** the result is Accepted and the stapled input method passes validation

### Requirement: Mac budgets are measured on a named reference Mac

The reference device for the core's voice budgets on Apple silicon SHALL be a MacBook Pro with an M3 Pro and 18 GB of memory. The budgets (at most 100 MB extra resident memory during a dictation, model load within 4 seconds, final text within 1.5 seconds for 15 seconds of speech) SHALL be reported as unverified for the Mac until they have been measured on that Mac, and the pull request SHALL state the measured figures and the Mac they were measured on. The pull request and the release notes SHALL say that slower Macs were not measured, and the figures MUST NOT be presented as holding for every Mac. The same budgets SHALL be reported separately for Intel Macs, as unverified until they have been measured on an Intel Mac that the pull request names; a run of the x86_64 slice under Rosetta MUST NOT be reported as an Intel measurement of speed or memory. While voice typing is turned off on Intel Macs, the release notes SHALL say that it is not on Intel Macs yet.

#### Scenario: Intel figures not yet measured

- **WHEN** the x86_64 slice has only been run under Rosetta or on a hosted machine
- **THEN** voice typing is off on Intel Macs, the Intel budgets are reported as unverified, and the release notes say that voice typing is not on Intel Macs yet

#### Scenario: Measured on the reference Mac

- **WHEN** the three figures have been measured on a MacBook Pro with an M3 Pro and 18 GB
- **THEN** the pull request states each figure against its budget, names that Mac, and says that slower Macs were not measured

#### Scenario: Measured elsewhere

- **WHEN** the figures have been measured only on a different Mac
- **THEN** the pull request names that Mac and reports the Mac budgets as unverified

### Requirement: Intel Macs get voice typing only after a test on a real one

Voice typing SHALL stay turned off on Intel Macs until it has been tried on a real Intel Mac and the maintainer has said yes to turning it on. A run under Rosetta or on a hosted machine MUST NOT count as that test. The test SHALL measure the time from the end of 15 seconds of speech to the final text. Over 3 seconds, voice typing SHALL stay off on Intel Macs. Over 1.5 seconds and at most 3 seconds, it MAY be turned on as Beta, and the release notes SHALL say that it is slower on Intel Macs. Missing another budget MUST NOT by itself keep it off.

#### Scenario: No real Intel Mac tested

- **WHEN** a release is built and the x86_64 slice has only been run under Rosetta or on a hosted machine, whatever its speed there
- **THEN** voice typing is off on Intel Macs in that release

#### Scenario: Two seconds

- **WHEN** a real Intel Mac takes 2 seconds for 15 seconds of speech and the maintainer says yes to turning it on
- **THEN** voice typing ships on Intel as Beta and the release notes say it is slower there

#### Scenario: Four seconds

- **WHEN** a real Intel Mac takes 4 seconds for 15 seconds of speech
- **THEN** on Intel Macs the menu shows `Voice typing (Beta) isn't available on this Mac`, Option-V types `√`, and typing is unchanged
