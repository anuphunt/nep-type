# Design

## Context

See proposal.md for why. What shapes the approach:

- The iPhone app and keyboard extension are separate processes that share an App Group (`NepTypeAppGroup`). iOS lets the keyboard write there only with Full Access. The keyboard may not open its app.
- The Android app and keyboard are one package and one process. The keyboard can run before the first unlock, so what it reads lives in device-protected storage, as `KeyboardDays` does.
- `AnalyticsTest.keyboardCodeNeverUsesTheNetworkOrAnalytics` guards the Android `ime` and `core` packages, but its word list does not cover Google Play's update library.
- Apple's lookup returns `version`, `minimumOsVersion` and `trackViewUrl` for a bundle ID. Its answers are cached for up to a day, so a new version can be noticed a day late.
- Play reports a version **code**, never a version name. A flexible update downloads in the background and is installed only when the app calls `completeUpdate()`, which restarts the app's process, and so the keyboard.
- The layout was approved from mockups built on the real screens.

## Goals / Non-Goals

**Goals:** one small saved value is all the keyboard knows; all rules live in classes that tests can run without a store.

**Non-Goals:** checking from the background or from the keyboard. Someone who never opens the app gets no notice. No immediate (blocking) Play updates.

## Decisions

### A saved notice links the app and the keyboard
`UpdateNotice` holds the version being announced, or nothing. The app writes it when a newer version is known and clears it when there is none or it is dismissed. The keyboard shows the dot and row when the saved version is newer than its own build, so an update clears them even before the app is opened.

- iPhone: `NepTypeKeyboard/UpdateNotice.swift`, compiled into both targets like `KeyboardDays.swift`; the version name in App Group defaults. It also owns the version comparison. The keyboard reads it whether or not Full Access is on. An unreadable value is the same as none, so nothing depends on what iOS allows.
- Android: `core/UpdateNotice.kt`; the version code in device-protected preferences.

The keyboard reads it once each time it appears and when Keyboard settings opens, never on a key press.

Alternative: let the keyboard read the dismissal and check dates too. Rejected: more shared state and the same result.

### iPhone check: `NepTypeMobile/UpdateCheck.swift`
App only. It keeps the latest version, the time of the last answer, the dismissed version, when it was dismissed and the version already counted as shown, in the app's own defaults. The clock, installed version, iOS version and fetch are injected.

- It is asked to run at launch and on every `willEnterForeground`, not only from `appOpened()`, which skips returns within ten minutes. The 24-hour rule and one check at a time keep requests rare, and a failed check is tried again on the next return.
- An *answer* is an HTTP 200 with readable lookup JSON. No result, or a version that needs a newer iOS, is an answer meaning "nothing newer". Anything else is a failure and changes nothing.
- The request uses an ephemeral `URLSession` with a short timeout, no cookies and no local cache. It does not consult `AppAnalytics`. The system adds the usual details (app build, system version, language) and Apple sees the IP address; the privacy policy says so.
- Update opens `https://apps.apple.com/app/id6829130224`, the address the rating link already uses, rather than the URL in the response, and without the rating link's `?action=write-review`. The opener is injected so a test can read the address. That works in every country's store and means a tampered answer cannot choose where the button goes.

### Android check: Play In-App Updates, flexible
Dependency `com.google.android.play:app-update:2.1.0`, same family and terms as the `review` library in use. The alternative, a static version file on neptype.com, needs a request of our own and a file to keep current at every release, and could announce a version Play has not rolled out to that phone.

- `app/UpdateCheck.kt` holds the rules: known, dismissed and counted version codes and the time of dismissal in the app's preferences, and the phase (available, downloading, ready). It takes Play's availability and install status as plain numbers, not Play types, so unit tests drive it.
- `app/PlayUpdates.kt` is the thin wrapper over `AppUpdateManager`. It asks Play in `onResume` and listens for install states while the activity is started.
- Play's answer sets the phase in this order:
  1. Install status `DOWNLOADED` is ready; `PENDING`, `DOWNLOADING` and `INSTALLING` are downloading. `FAILED` and `CANCELED` end the download, and rule 2 then applies.
  2. With no active install, `UPDATE_AVAILABLE` and `DEVELOPER_TRIGGERED_UPDATE_IN_PROGRESS` are available, `UPDATE_NOT_AVAILABLE` clears the notice, and `UNKNOWN` is a failed check.
  3. Accepting Play's dialog sets downloading at once. Until the next `onStart`, an available answer with no install status does not undo it, because `onResume` asks before Play may have begun.
- The known version code is saved, so the banner is there at once on the next open and survives a failed check.
- Update asks Play for fresh information, since each `AppUpdateInfo` can start only one flow, then starts the flexible flow. If there is no update information, a flexible update is not allowed or the flow fails to start, it opens the Play listing. `UpdateCheck` makes that choice; `PlayUpdates` carries it out.
- Restart calls `flushDraft()`, changed to return the result of `saveDraft()`. Only a successful save leads to `completeUpdate()`; otherwise the existing "Draft could not be saved" message appears. If `completeUpdate()` fails, the phase stays ready. Both rules are in `UpdateCheck`. `completeUpdate()` is never called on its own: it would close the keyboard in the middle of someone's typing in another app.
- Closing the banner during download or when ready is held in memory and reset in `onStart` when the person had left the app. Turning the phone while NepType is in front is not a new visit. Accepting Play's dialog also resets it.

### A closed version is announced again after 7 days
Added at the maintainer's request while the pull request was open. Closing saves the version and the time. The app works out whether the reminder is due each time it comes to the front, before and regardless of any store check. The keyboard keeps reading only the saved notice, so its dot returns once the app has been opened.

### Wording
| Place | Title | Detail | Button |
| --- | --- | --- | --- |
| iPhone banner | New version available | NepType 0.1.7 | Update |
| Android banner, available | New version available | Get it from Google Play | Update |
| Android banner, downloading | Downloading update | You can keep typing | none |
| Android banner, ready | Update ready | Restart NepType to finish | Restart |
| iPhone keyboard row | New version 0.1.7 available | Open the NepType app to update. | none |
| Android keyboard row | Update available | Opens the NepType app | Update |

The Android mockup showed a version name. Play does not supply one, so the Android texts do without.

### Banner placement
The banner sits between the toolbar and the scroll view and collapses to no height when hidden. It hides on the same typing signal the setup button uses on each platform, through the same update function, so the two cannot disagree. A box can keep focus while the app is away, so on return (`willEnterForeground`, `onResume`) with a banner to show, iPhone ends editing and Android calls `hideKeyboard()`, which also clears focus. Otherwise someone sent from the keyboard row would find no banner. The banner is part of the home screen's own view, so setup, practice and help cover it. Tapping it counts as "still working" for the rating prompt, so returning from the store does not trigger one. Buttons drawn smaller than 44 get a 44 by 44 touch area, as the setup button does; the same goes for the Android keyboard row's button.

### Keyboard guard
The Android guard test's word list gains `com.google.android.play`, `AppUpdate`, `PlayUpdates` and `UpdateCheck`.

### Analytics
`neptype_ios_update_banner_shown` / `_tapped` and `neptype_android_update_banner_shown` / `_tapped`, sent through the existing `capture`, with no new properties. Only a tap on Update counts, not Restart. Shown is marked per version when the banner first becomes visible.

### Android pad
The content frame gets `Gravity.CENTER` in place of `CENTER_VERTICAL`. The hint becomes the iPhone app's `aba nepalima message lekhna sajilo bhayo`.

## Risks / Trade-offs

- [Play's dialog, download and restart cannot run on a sideloaded debug build] → the rules are unit tested without Play; the real flow is a manual check on the closed testing track.
- [The saved Android notice could outlive a release that is pulled] → the next answer from Play clears it, and Update then opens the Play listing at worst.
- [The iPhone keyboard may not see the notice without Full Access] → treated as no notice; the app's banner does not depend on it.
- [Apple's lookup defaults to the US store] → NepType ships one version everywhere; the app needs only the number.

## Migration Plan

No data to migrate. The first release with this feature cannot announce itself; people see the first notice for the version after it. Rolling back leaves a few unused stored values.
