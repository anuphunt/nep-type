# Tasks

## 1. Shared decision and Android

- [x] 1.1 Add `DoubleSpace` on Android that decides from the text before the caret, the setting, composing, literal field and tap interval; verify JVM tests cover `घर `, `नमस्ते `, `छन् `, `ok `, `म office `, `३ `, `5 `, punctuation, two spaces, start of text, a no-break space, setting off, composing, literal field, a slow second tap, and a suggestion-written `घर ` or `ok ` whose swallowed Space is recorded so the next Space within 0.5 s converts
- [x] 1.2 Use that helper in `NepTypeInputMethodService.spaceKey`, commit a composing word on the first Space, record a swallowed automatic-space tap, and keep asking the engine for the purnabiram mark; verify a JVM test that after a suggestion writes the word and a space, two Space taps within 0.5 s write `घर। ` or `ok. `, the helper tests still pass, and `spaceKey` no longer uses `isLetterOrDigit`
- [x] 1.3 Add **Double-space ।** to Android `KeyboardSettings` and `SettingsPanel`, on when the key is absent; verify `KeyboardSettingsTest` covers default on, persist off, and persist on

## 2. iPhone

- [x] 2.1 Add `platforms/ios/NepTypeKeyboard/DoubleSpace.swift` and cover it with `platforms/ios/Tests/DoubleSpaceTests.swift` using the cases from 1.1; add both files to the `swiftc` list in `platforms/ios/Tests/run-core.sh` and call the tests from `platforms/ios/Tests/main.swift`, as `KeyDecoder` and `EditHistory` are; verify `run-core.sh` passes
- [x] 2.2 Use the helper in `KeyboardViewController.spaceKey`, keep committing a composing word on the first Space, and record a swallowed automatic-space tap; verify the simulator host still writes `म। ` after `ma` Space Space, and add checks for `namaste`, English `ok`, a number, the setting off, and a suggestion tap that writes the word and a space followed by two Space taps within 0.5 s
- [x] 2.3 Add **Double-space ।** to the iPhone settings panel and saved defaults, on when the key is absent; verify the simulator host checks the switch default, label, and saved value

## 3. Integration checks

- [x] 3.1 Run `cd platforms/android && gradle testDebugUnitTest` when the Android SDK is present, or record the environment blocker; verify existing unit tests still pass
- [x] 3.2 Run the iPhone simulator host when a Mac is available, or record that CI is the check; verify existing double-space and undo checks still pass

## 4. Maintainer's decisions after review

- [x] 4.1 Convert after closing brackets and quotes by the letter before them in both helpers; verify the JVM and core tests cover Nepali, English, digit, danda, space and several closing marks
- [x] 4.2 Count the Space that corrected an English word as a tap on both phones; verify the simulator host covers English and Nepali + EN, a slow second tap, the setting off, Delete and Undo, and the Android unit test covers the swallow rule

## Workflow follow-up

- Archive the change after the project's review requirements are satisfied.
- Verify the archived result.
