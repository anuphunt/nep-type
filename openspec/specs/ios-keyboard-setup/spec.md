# ios-keyboard-setup Specification

## Purpose
Describes how the iPhone app's keyboard setup guide carries on after a person goes to Settings, whether iOS kept the app running or restarted it, so that nobody misses the practice step and each trip is counted once.
## Requirements
### Requirement: Setup continues after iOS restarts the app
When the app starts again after the guide sent the person to Settings to turn the keyboard on, and the keyboard is found on, the app SHALL open the guide by itself where setup stands: practice if Nepali has not been typed with a keyboard yet, otherwise the pages on how to use it. It SHALL NOT open the guide if setup is finished and those pages were already seen.

When the app starts again after the voice practice page sent the person to Settings, the app SHALL instead open, whether or not the keyboard is found on: if the trip began in the guide, the page after the voice page when it was for Full Access, and the voice page in its start state when it was for the microphone; if it began on the practice page opened from the app's settings, the practice page on its own when it was for the microphone and the app starts within 10 minutes, and otherwise nothing. A trip SHALL be used at most once and SHALL be forgotten when the person comes back to the running app.

#### Scenario: Restart after turning the keyboard on
- **WHEN** the guide opens Settings, the person turns NepType on, and iOS restarts the app before the guide sees the return
- **THEN** the guide opens by itself on the practice page

#### Scenario: Restart on a second trip
- **WHEN** the guide has already opened by itself once, and the app is restarted during another trip from the guide with the keyboard on and practice unfinished
- **THEN** the guide opens on the practice page instead of offering to finish setup

#### Scenario: Restart before the usage pages were seen
- **WHEN** Nepali has been typed in practice, the last page was not reached, and the app is restarted during a trip to turn the keyboard on with the keyboard on
- **THEN** the guide opens by itself on the first page on how to use the keyboard

#### Scenario: Restart after everything was seen
- **WHEN** setup is finished, the last page was reached, and the app is restarted during a trip to turn the keyboard on
- **THEN** the guide does not open by itself

#### Scenario: Restart with the keyboard still off
- **WHEN** the app is restarted during a trip to turn the keyboard on and the keyboard is not found on
- **THEN** the guide does not open by itself, nothing is counted as seen, and the trip is forgotten

#### Scenario: Full Access allowed from the voice page
- **WHEN** the person opens Settings from the voice page's success state, allows Full Access, and iOS restarts the app
- **THEN** the guide opens by itself on the privacy page, and the pages before it are not shown again

#### Scenario: Microphone allowed from the voice page
- **WHEN** the person opens Settings from the voice page to turn the microphone on, and iOS restarts the app
- **THEN** the guide opens by itself on the voice page in its start state

#### Scenario: Microphone allowed from the app's settings
- **WHEN** the person opened the practice page from the app's settings, went to Settings to turn the microphone on, iOS restarted the app, and they return after 1 minute
- **THEN** the practice page opens on its own and the setup guide does not

#### Scenario: Full Access allowed from the app's settings
- **WHEN** the person opened the practice page from the app's settings, went to Settings from its success state, allowed Full Access, and iOS restarted the app
- **THEN** neither the setup guide nor the practice page opens by itself

#### Scenario: Next launch
- **WHEN** the guide has opened by itself after a trip from the voice page and the person closes it and starts the app again
- **THEN** that trip opens nothing again

### Requirement: Practice comes before the usage pages
Once the guide has been shown on first launch, whenever it later opens by itself for someone whose keyboard is on but who has not typed Nepali with a keyboard yet, it SHALL start on the practice page.

#### Scenario: Keyboard turned on after leaving the guide
- **WHEN** a person closes the guide, turns NepType on later in Settings, and opens the app
- **THEN** the guide opens by itself once, on the practice page

### Requirement: Finding the keyboard on is counted once per trip
The app SHALL record the "keyboard seen" event exactly once for a trip to Settings from the guide to turn the keyboard on that ends with the keyboard on, whether or not iOS restarted the app. A trip from the voice practice page SHALL record none. The record SHALL contain no typed text and no names of other keyboards.

#### Scenario: Trip ended by a restart
- **WHEN** the app starts again after a trip to turn the keyboard on and the keyboard is on
- **THEN** one "keyboard seen" event is recorded, and later launches record none for that trip

#### Scenario: Normal return
- **WHEN** the person comes back to the running app with the keyboard on, and the app is launched again later
- **THEN** one "keyboard seen" event is recorded in all

#### Scenario: Back to the first page after the trip
- **WHEN** a trip has been counted, the person goes back to the first page, leaves the app without using the guide's button, and returns
- **THEN** no further "keyboard seen" event is recorded

#### Scenario: Trip from the voice page
- **WHEN** iOS restarts the app during a trip to Settings from the voice page
- **THEN** no "keyboard seen" event is recorded for it

