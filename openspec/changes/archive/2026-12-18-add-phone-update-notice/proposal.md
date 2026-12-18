# Proposal

## Why

People on an old NepType phone app miss typing fixes because nothing tells them a newer version is in the store ([issue 266](https://github.com/anuphunt/nep-type/issues/266)). The Mac and Windows apps already offer updates; the phone apps do not.

## What Changes

- The iPhone and Android apps show a small banner at the top of the home screen, under the toolbar, when the store has a newer version. It has one **Update** button and a close button.
- On iPhone, Update opens NepType's App Store page. On Android it starts Google Play's own background update, and the banner then offers **Restart** to finish.
- Closing the banner hides the notice for that store version.
- The keyboard shows the same notice quietly: a dot on the settings gear and a row at the top of Keyboard settings. The keyboard only reads a note left by the app and gains no network access. The issue left the keyboard out; the maintainer asked for it afterwards.
- Two usage events per platform, for the banner being shown and tapped. They follow the existing analytics switch.
- Two Android home screen fixes agreed with the mockup: the typing boxes are centred on wide phones, and the Roman box gets a new example phrase.

Out of scope: forcing an update, a notice for people who never open the app, and the Mac, Windows, Linux and web versions.

## Capabilities

### New Capabilities

- `phone-update-notice`: how the phone apps and keyboards learn about, show, act on and dismiss a newer store version.
- `android-typing-pad`: layout and hint of the Android home screen's typing boxes.

### Modified Capabilities

None.

## Impact

- iPhone app and keyboard extension (`platforms/ios`), including the Xcode project and its simulator tests.
- Android app and keyboard (`platforms/android`), and its unit tests.
- New Android dependency: Google Play In-App Updates, from the same family and terms as the rating library already used. `THIRD_PARTY_NOTICES.md` gets an entry.
- New request from the iPhone app to Apple's public lookup service. NepType adds only the app's public bundle ID. As with any web request, Apple also sees the IP address and standard connection details.
- The website's privacy policy describes the store check in English and Nepali (`landing-page/legal-pages.mjs`).
