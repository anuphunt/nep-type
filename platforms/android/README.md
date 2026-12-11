# NepType for Android

The Android version of NepType has two parts, like the iPhone app:

- **The app**: a typing pad. Type Roman Nepali (`ma office janchu`) and get
  Devanagari (`म office जान्छु`) to copy or share. It also has the setup guide
  and help.
- **The keyboard**: a system keyboard (an Android input method) that works in
  any app once you turn it on in Android Settings.

Both use the shared Rust engine through JNI. Android has no language logic of
its own. The keyboard never uses the internet; only the app screens send
anonymous usage counts to PostHog, and Help has a switch to turn that off.

## Layout

| Path | What it holds |
| --- | --- |
| `app/src/main/java/app/neptype/keyboard/core` | `SharedEngine.java` (JNI calls) and Kotlin wrappers for the engine's JSON operations, plus local storage for drafts and saved spellings |
| `app/src/main/java/app/neptype/keyboard/app` | The typing pad, setup guide and help screens |
| `app/src/main/java/app/neptype/keyboard/ime` | The keyboard: input method service, key drawing, candidate and emoji panels, key-letter model |
| `app/src/main/java/app/neptype/keyboard/ui` | Shared colors and view helpers |
| `app/src/main/res/raw` | `key_letter_model.bin` (byte-identical to the iPhone table) and the emoji list |
| `app/src/test` | JVM unit tests |
| `tests/SharedEngineProbe.java` | Used by `shared/tests/run.sh` for cross-language engine parity |

## Build

You need the Android SDK with NDK 28, JDK 17, Gradle 8.11 or newer, Rust via
rustup and Python 3. Put the SDK path in `local.properties` (`sdk.dir=...`);
that file is ignored by Git.

Build the engine library for each ABI from the repository root, then the app:

```sh
python3 scripts/build-android-engine.py --abi arm64-v8a --ndk "$ANDROID_HOME/ndk/<version>"
python3 scripts/build-android-engine.py --abi x86_64 --ndk "$ANDROID_HOME/ndk/<version>"
cd platforms/android
gradle testDebugUnitTest assembleDebug
```

To send usage counts, copy `analytics.local.properties.example` to
`analytics.local.properties` (ignored by Git) and add the PostHog project token.
Without it the app builds with analytics off.

The libraries go to `app/build/generated/shared-jni`. Gradle also stages the
dictionary identity and notices with `scripts/engine-data.py stage`.

To build only for one ABI (for example an arm64 emulator), add
`-Pandroid.injected.build.abi=arm64-v8a`.

## Try it

Install the debug build on an emulator or phone with USB debugging on:

```sh
adb install -r -t app/build/intermediates/apk/debug/app-debug.apk
```

Open NepType. The setup guide opens Android's keyboard list. Turn on NepType
and tap OK on Android's note, then come back, tap Choose keyboard and
pick NepType. The guide ends when you type `namaste` and a space.

## Tests

- `gradle testDebugUnitTest` checks that keyboard code never touches the
  network or analytics, the key-letter model against the iPhone copy, which
  fields type plain letters (passwords, emails, links, numbers), finding the
  word at the caret, and the lookup spelling used for alternatives.
- `bash shared/tests/run.sh` (with `JDK_BIN` set) compares the Java binding with
  the other languages.
- In CI, the Android job runs the unit tests and the debug build. The parity
  test runs in the native job, which skips pull requests that change only
  `platforms/android`, so run it locally after editing `SharedEngine.java`.

Keyboard behavior in real apps is checked by hand on an emulator. Test on a real
phone and with TalkBack before a release.

## Size

The dictionary is built into the engine library, so each ABI's library is about
313 MB and the debug APK with both ABIs is about 630 MB. A Play release should
be an app bundle (AAB) so each phone downloads only its own ABI.

## Before publishing

- A Google Play developer account.
- A release signing key, kept outside this repository (never commit keystores).
- Confirm the application ID `app.neptype`; it cannot change after the first
  upload.
