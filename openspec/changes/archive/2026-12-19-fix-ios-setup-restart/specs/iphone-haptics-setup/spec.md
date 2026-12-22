# Spec Delta

## ADDED Requirements

### Requirement: Full Access already allowed is not asked for again
The guide SHALL NOT show the page once the NepType keyboard has been used with Full Access on. If the keyboard has never been used with Full Access on and the person has not been sent to Settings for it, the guide SHALL offer the page once, at its end.

#### Scenario: Full Access allowed during the trip
- **WHEN** the person allows Full Access, iOS restarts the app, and they type Nepali with NepType in practice and finish the guide
- **THEN** the guide closes without showing the page

#### Scenario: Full Access not allowed
- **WHEN** the person turns on NepType only, the app is closed another way, and they finish the guide after starting it again
- **THEN** the page is offered once
