# iphone-haptics-setup Specification

## Purpose

How the last, optional page of the iPhone setup guide explains and shows the iOS Settings steps that let the NepType keyboard play haptic feedback.

## Requirements

### Requirement: Short explanation

The page SHALL be titled "Haptic feedback". It SHALL say the step is optional and name the three things to tap in order: Keyboards, Allow Full Access and Allow. It SHALL say "Words you type never leave your device, even with Full Access on." It SHALL show no other explanatory text.

#### Scenario: Page text

- **WHEN** the haptic feedback page opens
- **THEN** its text is the title, "Optional. Tap Keyboards, turn on Allow Full Access, then tap Allow." and the privacy sentence, besides the two buttons

### Requirement: Recording of the Settings steps

The page SHALL show a recording of iOS Settings in which Keyboards is tapped, Allow Full Access is turned on and Allow is tapped in the iOS warning. The recording SHALL play without sound or a tap and repeat for as long as the page is open.

#### Scenario: Recording plays

- **WHEN** the page is open and Reduce Motion is off
- **THEN** the recording moves without being tapped

#### Scenario: VoiceOver

- **WHEN** VoiceOver reaches the recording
- **THEN** it reads the steps the recording shows

### Requirement: Reduce Motion

With Reduce Motion on, the page SHALL show one still picture from the recording with Allow Full Access marked, and nothing on it SHALL move. A change to the setting while the page is open SHALL take effect at once.

#### Scenario: Reduce Motion is on

- **WHEN** the page is open and Reduce Motion is on
- **THEN** the still picture shows and does not change

#### Scenario: Setting changes while the page is open

- **WHEN** Reduce Motion is turned on and then off with the page open
- **THEN** the recording stops on the still picture, and then plays again

### Requirement: Fits the screen

At the default text size in portrait, the title, steps, recording, privacy sentence and both buttons SHALL be visible together without scrolling on every iPhone screen from 375 by 667 points up. On smaller screens, in landscape and at larger text sizes the text and recording SHALL scroll and both buttons SHALL stay visible.

#### Scenario: Small and large iPhone

- **WHEN** the page opens at the default text size in portrait on an iPhone SE (3rd generation) or an iPhone 18 Pro
- **THEN** everything on it is visible without scrolling

#### Scenario: Not enough room

- **WHEN** the page opens on a 320 by 568 point screen, in landscape on a 667 by 375 point screen, or at a large accessibility text size
- **THEN** the text and recording scroll to their end, nothing is cut off at the sides and both buttons are visible

### Requirement: Choice stays with the person

The page SHALL open iOS Settings only when Open Settings is tapped, and Not now SHALL finish the guide without changing anything.

#### Scenario: Open Settings

- **WHEN** the person taps Open Settings
- **THEN** iOS Settings opens, and it had not opened before the tap
- **AND** the second button then reads "Done" and still closes the guide

#### Scenario: Not now

- **WHEN** the person taps Not now
- **THEN** the guide closes and Settings does not open

### Requirement: Full Access already allowed is not asked for again
The guide SHALL NOT show the page once the NepType keyboard has been used with Full Access on. If the keyboard has never been used with Full Access on and the person has not been sent to Settings for it, the guide SHALL offer the page once, at its end.

#### Scenario: Full Access allowed during the trip
- **WHEN** the person allows Full Access, iOS restarts the app, and they type Nepali with NepType in practice and finish the guide
- **THEN** the guide closes without showing the page

#### Scenario: Full Access not allowed
- **WHEN** the person turns on NepType only, the app is closed another way, and they finish the guide after starting it again
- **THEN** the page is offered once
