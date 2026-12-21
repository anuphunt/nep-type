# ios-keyboard-setup Specification

## Purpose
Describes how the iPhone app's keyboard setup guide carries on after a person goes to Settings, whether iOS kept the app running or restarted it, so that nobody misses the practice step and each trip is counted once.

## Requirements

### Requirement: Setup continues after iOS restarts the app
When the app starts again after the guide sent the person to Settings, and the keyboard is found on, the app SHALL open the guide by itself where setup stands: practice if Nepali has not been typed with a keyboard yet, otherwise the pages on how to use it. It SHALL NOT open the guide if setup is finished and those pages were already seen.

#### Scenario: Restart after turning the keyboard on
- **WHEN** the guide opens Settings, the person turns NepType on, and iOS restarts the app before the guide sees the return
- **THEN** the guide opens by itself on the practice page

#### Scenario: Restart on a second trip
- **WHEN** the guide has already opened by itself once, and the app is restarted during another trip from the guide with the keyboard on and practice unfinished
- **THEN** the guide opens on the practice page instead of offering to finish setup

#### Scenario: Restart before the usage pages were seen
- **WHEN** Nepali has been typed in practice, the last page was not reached, and the app is restarted during a trip from the guide with the keyboard on
- **THEN** the guide opens by itself on the first page on how to use the keyboard

#### Scenario: Restart after everything was seen
- **WHEN** setup is finished, the last page was reached, and the app is restarted during a trip from the guide
- **THEN** the guide does not open by itself

#### Scenario: Restart with the keyboard still off
- **WHEN** the app is restarted during a trip from the guide and the keyboard is not found on
- **THEN** the guide does not open by itself, nothing is counted as seen, and the trip is forgotten

### Requirement: Practice comes before the usage pages
Once the guide has been shown on first launch, whenever it later opens by itself for someone whose keyboard is on but who has not typed Nepali with a keyboard yet, it SHALL start on the practice page.

#### Scenario: Keyboard turned on after leaving the guide
- **WHEN** a person closes the guide, turns NepType on later in Settings, and opens the app
- **THEN** the guide opens by itself once, on the practice page

### Requirement: Finding the keyboard on is counted once per trip
The app SHALL record the "keyboard seen" event exactly once for a trip to Settings from the guide that ends with the keyboard on, whether or not iOS restarted the app. The record SHALL contain no typed text and no names of other keyboards.

#### Scenario: Trip ended by a restart
- **WHEN** the app starts again after a trip from the guide and the keyboard is on
- **THEN** one "keyboard seen" event is recorded, and later launches record none for that trip

#### Scenario: Normal return
- **WHEN** the person comes back to the running app with the keyboard on, and the app is launched again later
- **THEN** one "keyboard seen" event is recorded in all

#### Scenario: Back to the first page after the trip
- **WHEN** a trip has been counted, the person goes back to the first page, leaves the app without using the guide's button, and returns
- **THEN** no further "keyboard seen" event is recorded
