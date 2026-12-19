# android-typing-pad Specification

## Purpose

Describes how the typing boxes on the Android app's home screen are placed and what example they show when empty.

## Requirements

### Requirement: Centred typing boxes
The Android home screen SHALL centre its typing boxes between the left and right screen edges at every width.

#### Scenario: Phone wider than the boxes
- **WHEN** the screen is wider than the boxes' maximum width plus margins
- **THEN** the space to the left and right of the boxes is equal

#### Scenario: Narrow phone
- **WHEN** the screen is 360 dp wide
- **THEN** the boxes fill the width with equal margins

### Requirement: Roman box example
The empty Roman box SHALL show the same example phrase as the iPhone app.

#### Scenario: Empty box
- **WHEN** the Roman box is empty and not focused
- **THEN** it shows the iPhone app's example phrase
