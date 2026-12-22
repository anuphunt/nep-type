# Tasks

## 1. Remember the trip

- [x] 1.1 In `KeyboardSetup.swift`, store the trip when the guide opens Settings, clear it in `checkReturn()`, and add the claim that launch uses; verify with new container checks that a claim is true once after a restart with the keyboard on, and false after a normal return
- [x] 1.2 Add a container check that a claim with the keyboard off is false and forgets the trip

## 2. Open and count at launch

- [x] 2.1 In `AppDelegate.swift`, make `offerOpenPrompt()` claim the trip, record one seen event and open the guide where setup stands; let the container test host replace `AppAnalytics.shared`; verify with a container check that a new controller over the same defaults opens practice and records one seen event
- [x] 2.2 Add a container check that a normal return followed by a new launch records one seen event in all
- [x] 2.3 Add a container check that turning the keyboard on after closing the guide opens practice at the next launch
- [x] 2.4 Add a container check that a second trip after the one-time opening was used still opens practice
- [x] 2.5 Add a container check that finished setup with the last page reached opens no guide after a restart, and one that finished setup with the last page not reached opens the usage pages
- [x] 2.6 In `KeyboardSetup.swift`, stop `checkQuietly()` counting a keyboard already known on when page 1 was shown; verify with a container check that after a claimed trip, Back and `checkQuietly()` still leave one seen event

## 3. Integration

- [x] 3.1 Run the container tests with `NepTypeMobile/Tests/run.sh` on a simulator and build the app for Release; both pass
- [x] 3.2 On a simulator, install the Release build, turn NepType on and allow Full Access from the guide, and confirm that iOS ends the app, the guide reopens on practice, and it finishes without the Full Access page
- [x] 3.3 On a simulator, turn on NepType only, close the app from outside, finish the guide after starting it again, and confirm that the haptic feedback page is offered

## 4. Manual

- [ ] 4.1 Manual: repeat 3.2 on a real iPhone with a TestFlight build
