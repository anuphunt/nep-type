# Design

## Context

`neptype_voice_architectures` in `scripts/mac-voice.sh` goes into the input method's
`Info.plist` as `NepTypeVoiceArchitectures`. The input method (`SpeechLibrary.open`) and the app
(`VoiceInstallation(inputMethod:architecture:)`) both read it, and `scripts/build-input-source.sh`
copies `libcactus.dylib` only when it names x86_64. So the setting exists; only its value, the
checks and the spec say that Intel is on.

## Decisions

1. **Change the value to `arm64` and nothing in how the app decides.** The menu line, Option-V,
   the practice screen, Typing Settings and the About text already follow it. A separate build
   setting, or a check of the processor in the app, would be a second place for one decision.
2. **Leave `libcactus.dylib` out.** Only the x86_64 part opens it, on first use of voice typing.
   While Intel is off that never happens, so shipping it would add a signed library that nothing
   uses. The build still downloads the pinned file, because the check of the voice library
   compares with it, and still stops if that file needs a newer macOS than voice typing does.
3. **Keep the voice library linked in both parts.** Leaving it out of x86_64 would make two
   different programs from one source and one more form to test, to save about 1 MB. Without the
   architecture in `Info.plist` nothing calls it after the start.
4. **Tell "off" from "broken".** `--voice-check --require-model` ends with status 3 where the
   build turns voice typing off, and 1 where something is missing. The release check wants the
   model to load where voice typing is on, status 3 in the other part, and arm64 in the list. The
   release still needs Rosetta, because the Intel part is still run.
5. **The size check keeps counting the runtime library for x86_64.** That is stricter than what
   ships, and it stays right when Intel is turned on again.

## Risks

- [Nothing in the built app transcribes on x86_64 any more] The core's own tests still do, on
  GitHub's Intel Mac after each merge. Turning Intel on brings the app's tests back by
  themselves, because they follow the list in `Info.plist`.
- [Intel users see a line about a feature they cannot use] It is the line the spec already has
  for this case, and the release notes say that voice typing is not on Intel Macs yet.
