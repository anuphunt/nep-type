# phone-update-notice Specification

## Purpose

Tells people using the NepType phone apps and keyboards that a newer version is in their app store, and takes them to it, without interrupting typing or collecting anything about them.

## Requirements

### Requirement: Version comparison
The apps SHALL treat a store version as newer only when it is higher than the installed one. iPhone version names SHALL be compared number by number, with missing parts counted as zero; a name that is not made of numbers and dots SHALL never count as newer. Android SHALL compare version codes.

#### Scenario: Two-digit part
- **WHEN** 0.1.9 is installed and the store has 0.1.10
- **THEN** the store version is newer

#### Scenario: Same version written differently
- **WHEN** 0.2 is installed and the store has 0.2.0
- **THEN** the store version is not newer

#### Scenario: Installed version is ahead
- **WHEN** 0.1.6 is installed and the store has 0.1.5
- **THEN** the store version is not newer

#### Scenario: Unreadable version
- **WHEN** the store's version name is empty or contains letters
- **THEN** it is not newer

### Requirement: iPhone store check
When the iPhone app is opened or returns to the front, it SHALL ask Apple's public lookup service for NepType's current version, and SHALL NOT ask again for 24 hours after an answer. NepType SHALL add no identifier to the request beyond the app's public bundle ID.

#### Scenario: Opened twice in a day
- **WHEN** the app got an answer and is opened again 23 hours later
- **THEN** it makes no new request and still shows a newer version it already knows about

#### Scenario: Opened the next day
- **WHEN** the app is opened 24 hours or more after the last answer
- **THEN** it makes one request

#### Scenario: Clock moved back
- **WHEN** the last answer is dated later than the phone's current time
- **THEN** the app makes one request

#### Scenario: Needs a newer iOS
- **WHEN** the store version needs a newer iOS than the phone has
- **THEN** no notice appears

### Requirement: Android store check
When the Android home screen comes to the front, the app SHALL ask Google Play whether an update is available. The app itself SHALL make no version request over the network.

#### Scenario: Play has an update
- **WHEN** Play reports an available update with a higher version code
- **THEN** the notice appears

#### Scenario: Play has no update
- **WHEN** Play answers that no update is available
- **THEN** any earlier notice is removed

#### Scenario: Play does not know
- **WHEN** Play answers that it does not know whether an update is available
- **THEN** it is treated as a failed check

### Requirement: Failed checks are silent
A check that fails SHALL show no error and SHALL NOT delay or block the home screen. A failed check SHALL leave what the app already knew unchanged and SHALL NOT count as the day's answer.

#### Scenario: Offline with nothing known
- **WHEN** the phone is offline and no newer version is known
- **THEN** no notice and no error appear

#### Scenario: Offline, then opened again
- **WHEN** a check failed because the phone was offline and the person returns to the app a minute later with a connection
- **THEN** the app checks again

#### Scenario: Not installed from Google Play
- **WHEN** Play cannot answer because the app was installed another way
- **THEN** no notice and no error appear

### Requirement: Home screen banner
While a newer version is known and not dismissed, the home screen SHALL show one banner directly under the toolbar with an Update button and a close button. It SHALL appear on the home screen only, never over setup, practice or help. It MAY appear together with the keyboard setup button and SHALL NOT overlap it.

#### Scenario: Newer version known
- **WHEN** a newer version is known and the home screen is in front
- **THEN** the banner is under the toolbar and the content below moves down to make room

#### Scenario: Version name on iPhone
- **WHEN** the iPhone banner is shown for version 0.1.7
- **THEN** it names "NepType 0.1.7"

#### Scenario: After updating
- **WHEN** the app is opened after being updated to the known version
- **THEN** the banner is not shown

#### Scenario: Setup is not finished
- **WHEN** the keyboard is not turned on yet
- **THEN** the banner and the setup button are both fully visible

### Requirement: Banner gives way to typing
The banner SHALL be hidden, leaving no gap, while the person is typing in the home screen's Roman box, and SHALL return when they stop. Leaving the app and coming back SHALL count as stopping when there is a banner to show.

#### Scenario: Typing
- **WHEN** the person starts typing in the Roman box
- **THEN** the banner disappears and its space goes to the boxes

#### Scenario: Done typing
- **WHEN** the person stops editing and the notice has not been dismissed
- **THEN** the banner is shown again

#### Scenario: Back from another app
- **WHEN** the person leaves the app while typing in the Roman box and comes back while a notice is active
- **THEN** the banner is shown and the text in the box is unchanged

### Requirement: Update on iPhone
Tapping Update on iPhone SHALL open NepType's page in the App Store.

#### Scenario: Update tapped
- **WHEN** the person taps Update
- **THEN** NepType's App Store page opens

### Requirement: Update on Android
Tapping Update on Android SHALL start Google Play's background update. If Play cannot start it, the app SHALL open NepType's Google Play page. While Play downloads, the banner SHALL say so and offer no Update button.

#### Scenario: Accepted
- **WHEN** the person taps Update and accepts Play's dialog
- **THEN** the banner says the update is downloading and the app stays usable

#### Scenario: Declined
- **WHEN** the person declines Play's dialog
- **THEN** the banner still offers Update

#### Scenario: Back from Play's dialog
- **WHEN** the person has just accepted and Play does not report the download yet
- **THEN** the banner keeps saying the update is downloading

#### Scenario: Play cannot start the update
- **WHEN** Play has no update information or does not allow a background update
- **THEN** NepType's Google Play page opens

#### Scenario: Download fails
- **WHEN** Play's download fails or is cancelled
- **THEN** the banner offers Update again

### Requirement: Finishing an Android update
When Play has downloaded the update, the banner SHALL offer a Restart button. The app SHALL install the update only after that tap, and SHALL save the text in the typing pad first. If the text cannot be saved, the app SHALL say so and SHALL NOT restart.

#### Scenario: Download finished
- **WHEN** the download finishes, or the app returns to the front with an update already downloaded
- **THEN** the banner says the update is ready and offers Restart

#### Scenario: Restart tapped
- **WHEN** the person taps Restart with text in the pad
- **THEN** the text is saved, the update installs, and the text is there when NepType opens again

#### Scenario: Text cannot be saved
- **WHEN** the person taps Restart and the text cannot be saved
- **THEN** the app says the draft could not be saved, does not restart, and keeps the text and the Restart button

#### Scenario: Restart not tapped
- **WHEN** the person keeps using the app or the keyboard
- **THEN** NepType does not install the update itself

#### Scenario: Restart fails
- **WHEN** Play cannot install the downloaded update
- **THEN** the banner stays and can be tapped again

### Requirement: Dismissing the notice
Closing the banner while it offers Update SHALL hide the banner, the keyboard dot and the keyboard settings row for that store version for 7 days. They SHALL come back when the app is next opened after that, if the version is still not installed, and at once for a later store version.

#### Scenario: Dismissed version stays hidden
- **WHEN** the person closes the banner for 0.1.7 and opens the app within 7 days while the store still has 0.1.7
- **THEN** no notice appears in the app or the keyboard

#### Scenario: Reminder after 7 days
- **WHEN** the person closed the banner for 0.1.7 at least 7 days ago, still has an older version and opens the app, with or without a connection
- **THEN** the banner, the keyboard dot and the settings row are back for 0.1.7

#### Scenario: Reminder closed
- **WHEN** the person closes the reminder
- **THEN** the notice stays hidden for another 7 days

#### Scenario: Clock moved back
- **WHEN** the saved closing date is in the future because the phone's clock was moved back
- **THEN** the notice is not kept hidden

#### Scenario: A newer version arrives
- **WHEN** 0.1.7 was dismissed and the store then has 0.1.8
- **THEN** the notice appears for 0.1.8

### Requirement: Closing an accepted Android update
Closing the banner while an Android update is downloading or ready SHALL hide only the banner, until the home screen is next opened.

#### Scenario: Ready update closed
- **WHEN** the person closes the banner while it offers Restart, leaves the app and comes back
- **THEN** the banner offers Restart again

### Requirement: Keyboard notice
While the app's notice is active, the keyboard SHALL show a dot on its settings gear and a row at the top of Keyboard settings. The keyboard SHALL learn of it only from what the app saved on the phone. If it cannot read that, it SHALL behave as if there is no update.

#### Scenario: Notice active
- **WHEN** the app knows of a newer version that is not dismissed and the keyboard appears
- **THEN** the gear has a dot and Keyboard settings starts with the update row

#### Scenario: iPhone row
- **WHEN** Keyboard settings is opened on iPhone with a notice for 0.1.7
- **THEN** the row says version 0.1.7 is available and to open the NepType app, and has no button

#### Scenario: Android row
- **WHEN** the person taps Update in Keyboard settings on Android
- **THEN** the NepType app opens on its home screen

#### Scenario: Keyboard already updated
- **WHEN** the saved notice is for the version now installed, or an older one
- **THEN** there is no dot and no row

#### Scenario: Storage not readable
- **WHEN** the keyboard cannot read the app's saved notice
- **THEN** there is no dot or row and typing is unaffected

### Requirement: Keyboard stays offline
The keyboards SHALL NOT make a network request or contact an app store for this notice.

#### Scenario: Keyboard shown with no saved notice
- **WHEN** the keyboard appears and the app has saved no notice
- **THEN** the keyboard does not look for one anywhere else

### Requirement: Accessible notice
Every part of the notice that can be tapped SHALL have a touch area of at least 44 by 44 points on iPhone or dp on Android, like the apps' other buttons, and a spoken name. The gear's spoken name SHALL include that an update is available while the dot is shown.

#### Scenario: Close button
- **WHEN** a screen reader reaches the banner's close button
- **THEN** it says "Not now"

#### Scenario: Gear with a dot
- **WHEN** a screen reader reaches the gear while the dot is shown
- **THEN** its name says an update is available

### Requirement: Update banner analytics
The apps SHALL record the banner being shown, at most once per store version, and its Update button being tapped, only while usage analytics is on. The notice itself SHALL work the same with analytics off.

#### Scenario: Analytics off
- **WHEN** usage analytics is off and a newer version is in the store
- **THEN** the banner appears and no event is recorded

#### Scenario: Shown again
- **WHEN** the banner for the same version appears on a later day
- **THEN** no second shown event is recorded

### Requirement: Store check is disclosed
The website's privacy policy SHALL say, in English and Nepali, that the phone apps check the app store for a newer version, what the iPhone app sends to Apple, including the IP address and standard connection details of any web request, and that this does not depend on the analytics switch.

#### Scenario: Reading the policy
- **WHEN** someone reads the privacy policy in either language
- **THEN** it describes the store check, says Apple receives the IP address and standard connection details, and says NepType adds no typed text or personal identifier
