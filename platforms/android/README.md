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
| `dictionary` | Install-time asset pack holding the dictionary (`neptype.pack`) |
| `tests/SharedEngineProbe.java` | Used by `shared/tests/run.sh` for cross-language engine parity |

## Build

You need the Android SDK with NDK 28, JDK 17, Gradle 8.11 or newer, Rust via
rustup and Python 3. Put the SDK path in `local.properties` (`sdk.dir=...`);
that file is ignored by Git.

Build the engine library and the voice typing library for each ABI from the
repository root, then the app. `fetch-voice-runtime.py` downloads the pinned
speech runtime and model once, before the voice libraries are built:

```sh
python3 scripts/build-android-engine.py --abi arm64-v8a --ndk "$ANDROID_HOME/ndk/<version>"
python3 scripts/build-android-engine.py --abi armeabi-v7a --ndk "$ANDROID_HOME/ndk/<version>"
python3 scripts/build-android-engine.py --abi x86_64 --ndk "$ANDROID_HOME/ndk/<version>"
python3 scripts/fetch-voice-runtime.py --target aarch64-linux-android --target armv7-linux-androideabi
python3 scripts/build-android-voice.py --abi arm64-v8a --ndk "$ANDROID_HOME/ndk/<version>"
python3 scripts/build-android-voice.py --abi armeabi-v7a --ndk "$ANDROID_HOME/ndk/<version>"
python3 scripts/build-android-voice.py --abi x86_64 --ndk "$ANDROID_HOME/ndk/<version>"
cd platforms/android
gradle testDebugUnitTest assembleDebug
```

To send usage counts, copy `analytics.local.properties.example` to
`analytics.local.properties` (ignored by Git) and add the PostHog project token.
Without it the app builds with analytics off.

The libraries go to `app/build/generated/shared-jni`. On Android the engine is
built with the `external-pack` feature: the 287 MB dictionary is not inside the
library but in the `dictionary` asset pack, and the app maps it at startup
(`NepTypeApplication`). The engine checks its size and fingerprint against the
manifest. Gradle copies the pack into `dictionary/src/main/assets` (ignored by
Git) and stages the dictionary identity and notices with
`scripts/engine-data.py stage`. Debug APKs also carry the pack, so
`adb install` works without bundletool.

To build only for one ABI (for example an arm64 emulator), add
`-Pandroid.injected.build.abi=arm64-v8a`.

### Release bundle

Play builds come from the app bundle:

```sh
gradle bundleRelease
```

A build has voice typing (Beta) unless you set `NEPTYPE_VOICE=0`; then it has no
model, voice library or microphone permission. After a release build,
`gradle bundletoolJars` and `python3 scripts/check-android-voice.py` (from the
repository root, `--without` for a release without voice typing) check what is
packaged and the download size.

To sign it with the Play upload key, copy `keystore.local.properties.example`
to `keystore.local.properties` (ignored by Git) and point it at the keystore,
which stays outside the repository. Without that file the bundle is unsigned.
To try a bundle locally, use bundletool:

```sh
bundletool build-apks --bundle=app/build/outputs/bundle/release/app-release.aab --output=neptype.apks
bundletool install-apks --apks=neptype.apks
```

## Try it

Install the debug build on an emulator or phone with USB debugging on:

```sh
adb install -r -t app/build/intermediates/apk/debug/app-debug.apk
```

Open NepType. The setup guide opens Android's keyboard list. Turn on NepType
and tap OK on Android's note, then come back, tap Choose keyboard and
pick Nepali (Roman), listed under NepType. The guide ends when you type `namaste` and a space.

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

Measured with `bundletool get-size total` for an arm64 phone: the app is about
15 MB to download and the dictionary pack about 126 MB, 141 MB in all, under
Play's 200 MB limit. The engine library is about 26 MB per ABI. Debug APKs carry
both ABIs and the uncompressed pack, so they are about 340 MB.

## Before publishing

- A Google Play developer account.
- An upload key, kept outside this repository (never commit keystores), named in
  `keystore.local.properties`.
- Confirm the application ID `app.neptype`; it cannot change after the first
  upload.
