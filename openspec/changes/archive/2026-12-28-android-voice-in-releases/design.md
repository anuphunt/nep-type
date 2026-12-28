# Design

## Decisions

1. **The value is the environment variable `NEPTYPE_VOICE`**, as in the Mac scripts: unset or `1`
   is with voice typing, `0` is without, anything else stops the build. Gradle reads it with
   `providers.environmentVariable`, which gives the value of the command that was run, also when
   a Gradle daemon is reused. A Gradle property would be a second name for the same choice.
2. **It decides debug builds too.** One value that debug builds ignored would be a trap, and a
   debug build without voice typing is the quick way to look at such a release. Debug builds have
   voice typing today and keep it by default.
3. **A missing file stops the build.** With voice typing on, Gradle already fails when the model
   or a voice library is not staged, so a release cannot lose voice typing without anyone
   noticing. Without it, neither is needed.
4. **The check is told what to expect** (`check-android-voice.py`, or `--without`), so a wrong
   build fails instead of being described. CI builds with voice typing first, then without over
   the same folders, which also shows that nothing is left behind.
5. **`-PneptypeVoice` is removed**, not kept as another way. No public release was built with it.

## Risks

- An ordinary release now needs the pinned model and runtime files. They come from the fetch
  script, which verifies them, and the build stops without them.
- The policy could be forgotten. It stays a condition in the spec, and the website keeps
  `androidVoicePublished` as a separate switch.

## Going back

Build the release with `NEPTYPE_VOICE=0`.
