# Tasks

## 1. iPhone notice and check

- [x] 1.1 Add `UpdateNotice.swift` (saved version, numeric comparison) to both iPhone targets; verify both targets build
- [x] 1.2 Test the comparison for every "Version comparison" scenario in the keyboard simulator host
- [x] 1.3 Add `UpdateCheck.swift` with the 24-hour rule, the answer/failure rule, the iOS version rule, dismissal and the shown-once mark; verify the app builds
- [x] 1.4 Test the 24-hour rule and the moved-back clock in the container host with an injected clock and fetch
- [x] 1.5 Run the check at launch and on every return to the front; test through the view controller's background and foreground notifications that a failed check changes nothing and a return a minute later checks again
- [x] 1.6 Test that a version needing a newer iOS gives no notice
- [x] 1.7 Test dismissal: hidden for that version, back for a later one, saved notice cleared
- [x] 1.8 Bring a closed version back after 7 days; test just before and at 7 days without a store answer, closing again, and a clock moved back

## 2. iPhone app banner

- [x] 2.1 Add the banner under the toolbar; test that it shows for a known version and names it
- [x] 2.2 Test that the banner and the setup button do not overlap at 320 and 430 points wide
- [x] 2.3 Test that Update and the close button have 44-point targets and spoken names, with "Not now" for close
- [x] 2.4 Make Update open the App Store page; test with an injected opener that the address is NepType's page without `?action=write-review`
- [x] 2.5 Test that the banner hides while the Roman box is being edited, leaves no gap, and returns afterwards
- [x] 2.6 End editing on return with a banner to show; test background and return with the Roman box focused: the banner shows and the text is unchanged
- [x] 2.7 Add the two analytics events; test that shown is recorded once per version, tapped on each tap, and neither with analytics off

## 3. iPhone keyboard notice

- [x] 3.1 Add the dot and the gear's spoken name; test both with an active notice, with none, and with a notice for the installed version
- [x] 3.2 Add the Keyboard settings row; test its text, that it comes first, and that it is absent without a notice

## 4. Android notice and check

- [x] 4.1 Add the Play library and its entry in `THIRD_PARTY_NOTICES.md`; verify the debug build
- [x] 4.2 Add `core/UpdateNotice.kt`; unit test that a saved code at or below the installed one is not active
- [x] 4.3 Add `app/UpdateCheck.kt`; unit test each update availability with no active install, and a failed request, including that `UNKNOWN` and a failure keep a known version
- [x] 4.4 Unit test the phase for each install status, including ready after returning and a failed or cancelled download
- [x] 4.5 Unit test Play's dialog: declined stays available; accepted stays downloading when the resume right after it reports no install status, until the next start
- [x] 4.6 Unit test dismissal for a version while available, and for this visit only while downloading or ready
- [x] 4.7 Unit test that Update opens the Play listing when there is no update information, a flexible update is not allowed or the flow fails to start
- [x] 4.8 Unit test that Restart installs only after the draft is saved, and reports the problem without installing when it is not
- [x] 4.9 Unit test that a failed install request keeps the ready phase, so Restart can be tapped again
- [x] 4.10 Add `app/PlayUpdates.kt`: availability, flexible flow, install listener, restart and opening the Play listing; verify debug and release builds
- [x] 4.11 Bring a closed version back after 7 days; unit test just before and at 7 days with no answer from Play, closing again, and a clock moved back

## 5. Android app banner and pad

- [x] 5.1 Add the banner under the toolbar for all three phases, hidden while typing, with `flushDraft()` returning its result to Restart; verify on the emulator with a saved notice, on a small and a large screen
- [x] 5.2 Verify on the emulator, from the view tree, that the banner's buttons have 44 dp targets and spoken names, with "Not now" for close
- [x] 5.3 Hide the keyboard and clear focus on return with a banner to show; verify on an Android 15 emulator that leaving with the Roman box focused and returning shows the banner with the text unchanged
- [x] 5.4 Add the two analytics events; unit test that shown is due once per version
- [x] 5.5 Centre the typing boxes and change the example phrase; verify on the emulator at 360 and 411 dp

## 6. Android keyboard notice

- [x] 6.1 Add the dot, the gear's spoken name and the Keyboard settings row that opens the app; verify on the emulator with and without a saved notice
- [x] 6.2 Verify on the emulator, from the view tree, that the row's Update button has a 44 dp target and a spoken name
- [x] 6.3 Add `com.google.android.play`, `AppUpdate`, `PlayUpdates` and `UpdateCheck` to the words forbidden by `keyboardCodeNeverUsesTheNetworkOrAnalytics`; verify it passes

## 7. Privacy policy

- [x] 7.1 Describe the store check, including the IP address and standard connection details Apple receives, in English and Nepali in `landing-page/legal-pages.mjs` and update its date; verify the website tests pass

## 8. Whole-change checks

- [x] 8.1 On the simulator, run a build marked 0.1.4 against the real App Store and confirm the banner, the closed state after ✕ and the normal build showing nothing
- [x] 8.2 Run the iPhone core, keyboard and app simulator tests, the Android unit tests with debug and release builds, and the website tests

## 9. Manual checks (a person, after release to testers)

- [ ] 9.1 Manual: on a phone with an older build from Play's testing track, tap Update, accept, keep typing, then Restart, and confirm the pad text is kept
- [ ] 9.2 Manual: on an iPhone, check the keyboard dot with Full Access on and off
- [ ] 9.3 Manual: use the banner and keyboard row with VoiceOver and TalkBack
- [ ] 9.4 Manual: on Android 10, leave with the Roman box focused and return, and confirm the banner shows with the text unchanged (no Android 10 emulator was available)
