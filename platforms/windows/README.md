# NepType Windows keyboard and typing pad

The source includes a live, in-process Microsoft Text Services Framework (TSF) keyboard alongside the existing Win32 typing pad. It uses the shared offline Rust engine and embedded dictionary; typing uses no global keyboard hook, clipboard injection, network service or subprocess. Voice typing (Beta), when you turn it on, uses one helper process per signed-in session (`NepTypeVoice.exe`), started the first time you dictate. It records and transcribes on this PC, has no network code and stores no audio. It ships in the unsigned Windows preview installers (from 0.1.6-preview.1 setup also adds it to Win+Space). Typing in Notepad, Office and browsers on consumer Windows 10/11 has not yet been checked by hand.

## Typing

Choose **NepType Nepali Keyboard** using Win+Space. Type a Roman word and press Space to accept the highlighted conversion. Roman text stays visible in the composition while you type; the candidate window previews Nepali. The original spelling is always Ctrl+1. Ctrl+2–4 select the other visible choices; Up/Down cycle choices, Escape commits the original, and Backspace edits the Roman spelling. Enter and Tab commit the highlighted choice and then retain their normal application action.

Mode shortcuts match the Mac keyboard (Option-Z, Option-Shift-Z). **Ctrl+Shift+Space** turns English on, and back off to the saved Nepali mode. **Ctrl+Shift+Alt+Space** swaps **Nepali + EN** and **All Nepali**; that choice is saved and holds in every app, and from English it also leaves English. Nepali + EN preserves English according to the shared engine. English passes ordinary keys directly to Windows and stays on only in the app where it was turned on, while that app runs. With **Remember my language for each app** checked in the tray menu, English is also kept across app restarts; only hashed program names are saved, and unchecking it erases them. Navigation and shortcuts end the current composition with the exact Roman text before Windows handles the key; Ctrl+Z is delegated to the host's undo system. Focus changes retain the Roman spelling and end only the owned composition, without moving selection or rewriting text. Each context has its own transaction generation; stale choices cannot be applied to another word.

Password/disabled/read-only contexts and non-prose input scopes (URL, email, numeric, PIN, telephone and private fields) pass through before text reaches the engine. Hosts must correctly expose their field semantics to TSF. Windows secure desktop activation is rejected. Terminals, elevated apps, Store apps, remote sessions and apps without a usable TSF text store are outside the validated support matrix until tested.

## Voice typing (Beta)

Voice typing is not in the installers people download yet, only in the installer for testers (see [Combined installer](#combined-installer)). No person has tried it on a real PC.

With NepType selected in Nepali + EN or All Nepali, press **Ctrl+Shift+Alt+M**, say something in Nepali, and press it again or stop speaking. The first time, NepType asks before it uses the microphone. Each phrase is inserted when you pause. A small window shows for as long as the microphone is on. Escape cancels. Letters typed while it listens are kept and entered after the phrase.

The tray menu and the pad's More menu hold the switch (**Voice typing (Beta)**), **Practice voice typing**, **English words in English** and **Numbers as digits**. The pad offers the practice screen once, after its first-run keyboard setup guide. With the switch off, the shortcut goes to the app.

`NepTypeVoice.exe` owns the microphone, the speech model and the window. It is started by the first dictation or practice, serves only programs of the same person in the same session, and ends after ten quiet minutes. The keyboard itself never loads the speech engine. What was said is not saved, logged or sent, and there are no analytics.

It needs a microphone and a processor with AVX2 and FMA. It does not start in English mode, in password, number and similar fields, in apps run as administrator, or in Store apps that run in an AppContainer. ARM64 is not supported.

To build it, stage the pinned files and pass their folder to the x64 tree:

```powershell
python scripts/fetch-voice-runtime.py --target x86_64-pc-windows-msvc
$env:RUSTFLAGS = '-C target-feature=+crt-static'
cargo build --locked --release --lib --target x86_64-pc-windows-msvc --manifest-path voice/Cargo.toml
New-Item -ItemType Directory -Force build/voice-windows
Copy-Item voice/target/x86_64-pc-windows-msvc/release/neptype_voice.dll, build/voice-runtime/voice-model.bin, build/voice-runtime/x86_64-pc-windows-msvc/libcactus.dll build/voice-windows
# Then add this to the x64 cmake command below: -DNEPTYPE_VOICE_DIR="$PWD/build/voice-windows"
```

A build without `NEPTYPE_VOICE_DIR` has no voice typing and shows nothing about it.

## Build

Use native Windows 10 1607+ or Windows 11, Visual Studio Desktop C++ workload, Windows SDK, CMake, Rust and Python. From the repository root:

```powershell
python scripts/engine-data.py check
# The shipped engines map one dictionary file, neptype.pack, instead of embedding it.
cargo build --locked --release --lib --features external-pack --manifest-path engine/Cargo.toml
cargo build --locked --release --lib --features external-pack --target i686-pc-windows-msvc --manifest-path engine/Cargo.toml
New-Item -ItemType Directory -Force build/rust-windows, build/rust-windows-x86
Copy-Item engine/target/release/neptype_engine.dll build/rust-windows/NepTypeEngine.dll
Copy-Item engine/data/neptype.pack build/rust-windows/neptype.pack
Copy-Item engine/target/i686-pc-windows-msvc/release/neptype_engine.dll build/rust-windows-x86/NepTypeEngine32.dll
# The 32-bit keyboard, for 32-bit apps such as 32-bit Word.
cmake -S platforms/windows -B build/windows-x86 -A Win32 -DNEPTYPE_KEYBOARD_ONLY=ON -DNEPTYPE_ENGINE_BINARY_DIR="$PWD/build/rust-windows-x86"
cmake --build build/windows-x86 --config Release
cmake -S platforms/windows -B build/windows -A x64 -DNEPTYPE_ENGINE_BINARY_DIR="$PWD/build/rust-windows" -DNEPTYPE_X86_KEYBOARD_DIR="$PWD/build/windows-x86/Release"
cmake --build build/windows --config Release
ctest --test-dir build/windows -C Release --output-on-failure
cmake --install build/windows --config Release --prefix build/windows-package
```

The package contains the pad, `NepTypeTsf.dll` and `NepTypeEngine.dll` for 64-bit apps, `NepTypeTsf32.dll` and `NepTypeEngine32.dll` for 32-bit apps, the shared `neptype.pack`, `NepTypeKeyboardSetup.exe`, the developer install script and this guide. Setup runs on native x64 Windows only and registers the 32-bit keyboard with Windows' 32-bit `regsvr32`. ARM64 is not validated.

## Combined installer

`installer/package.ps1` builds the unsigned Inno installer, versioned from `installer/version.txt`, with both the system keyboard and pad. It requires administrator rights and a protected Program Files destination. It stages the exact build-bound DLL pair in a new `Program Files/NepType Keyboard/versions/<version>-<generation>` directory before registration. A durable journal supports rollback and next-process recovery. Upgrades preserve user enablement and the default keyboard, and retain old loaded DLLs. Removal unregisters first; locked files are deferred until restart without closing host apps. Reinstallation uses a new generation so pending removal cannot delete the new active DLL.

`installer/package.ps1 -WithVoice` builds the installer for people who test voice typing. Its name ends in `-voice-test-setup.exe`. Without that switch no voice typing file is packaged, even when the files are on the machine, and `scripts/sign-windows-update.sh` refuses the testers' installer, so it cannot enter the update feed. Installing an ordinary version over it removes voice typing.

The earlier per-user pad must be removed through Windows Settings first; the elevated installer never launches its user-writable uninstaller. User drafts and spelling preferences remain in LocalAppData. Fresh installation offers account enablement, run as the original user, without selecting a new default input method. Other accounts can add the keyboard using Windows language settings.

## Install and remove a developer build on a Windows test desktop

From a **native PowerShell as Administrator**, explicitly install the development build:

```powershell
./build/windows-package/install-keyboard.ps1 -Action Install
```

The script calls the same native transactional setup helper as the combined installer. The helper registers the COM class, Nepali language profile and keyboard category using protected, versioned DLL files. It does not change the default language or input method. Sign out/back in, add Nepali in Settings → Time & language → Language & region, and add **NepType Nepali Keyboard** in its keyboard options. Select it with Win+Space. The pad's Keyboard setup button also offers this explicit installation when its packaged script is present.

Switch to another keyboard before removal:

```powershell
./build/windows-package/install-keyboard.ps1 -Action Uninstall
```

This unregisters the service before removing managed payloads. If open apps hold DLLs, Windows removes those files on restart. No host app is forcibly closed. Prior manual flat-folder installations can be migrated, but their unowned files are retained. UAC approval is a normal part of machine-wide TSF registration.

## Verification and limitations

`tests/run.sh` runs the existing portable composition, candidate, mocked lifecycle/edit and owned-range tests, plus the production keyboard transaction policy. Set `NEPTYPE_TEST_ENGINE=/absolute/path/to/libneptype_engine.dylib` (or `.so`) to test the same production candidate conversion bridge with the real engine. This covers default/explicit/original choice, repeated identical words, stale generations, conversion failure and literal URLs/email/numbers. The CMake suite also tests installer transaction ordering, fresh/upgrade rollback, crash recovery, journal write failures, foreign registrations and unregister-before-delete. These portable tests do not prove Windows host behavior.

On Windows, CTest also builds `NepTypeNativeTsfTests` using a real Microsoft TSF thread manager, document, context and application-owned `ITextStoreACP`. On an ephemeral GitHub-hosted runner it registers the production DLL and a temporary profile in the current input language, activates it for the test process, and routes keys through `ITfKeystrokeMgr`. It restores the previous profile and unregisters afterward. This validates COM registration, SDK ABI, actual profile activation, key routing and composition semantics. The installer workflow separately exercises fresh installation, legacy-pad blocking, changed-payload rejection, locked-DLL upgrade, rollback/recovery, same-version repair, installed-profile native key routing, removal and reinstallation before restart. Neither fixture proves Notepad/Office/browser integration, Nepali language setup or host undo.

On a local Windows machine this registration test is skipped unless explicitly opted in. To run it, use a **clean, elevated test desktop** and execute `build/windows/Release/NepTypeNativeTsfTests.exe build/windows/Release/NepTypeTsf.dll --register-profile`. It refuses to overwrite an existing NepType registration. Self-hosted CI must opt in separately; unapproved CI does not silently count the test as passed. Exception-based checks run profile cleanup on failure.

The old `tsf/service.cpp` is retained only as a fake-interface lifecycle fixture. The production target builds `tsf/live_service.cpp` and `registration.cpp`. Key edits are synchronous: denied/unrun requests pass through and are never queued/replayed, except characters typed during a dictation, which are held and entered after the phrase; late callbacks cannot use a previous stack. Focus cleanup uses separate asynchronous sessions that only end composition. A failure after a mutation attempt disables conversion for that context and avoids replaying an uncertain key; a hostile/partially failing host can still leave an incomplete edit. Switch to another keyboard and inspect text if that happens. Registration rollback and installer failure paths also require real-desktop verification.

Before release, execute and record every row in [WINDOWS_KEYBOARD_ACCEPTANCE.md](../../docs/WINDOWS_KEYBOARD_ACCEPTANCE.md). No desktop acceptance row is assumed to pass from unit tests or CI.

References: [TSF edit sessions](https://learn.microsoft.com/en-us/windows/win32/api/msctf/nf-msctf-itfcontext-requesteditsession), [composition ownership](https://learn.microsoft.com/en-us/windows/win32/api/msctf/nf-msctf-itfcontextcomposition-startcomposition), [language profiles](https://learn.microsoft.com/en-us/windows/win32/api/msctf/nn-msctf-itfinputprocessorprofiles), [input scopes](https://learn.microsoft.com/en-us/windows/win32/api/inputscope/nf-inputscope-itfinputscope-getinputscopes).
