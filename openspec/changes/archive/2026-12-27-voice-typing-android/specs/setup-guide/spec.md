## MODIFIED Requirements

### Requirement: Pages that stay at the top
The typing practice page, the voice practice page and the iPhone haptic feedback page SHALL keep their body directly under the heading, whether or not they fit. On a short phone the typing practice page SHALL still scroll to its field when the keyboard opens. On the voice practice page the title SHALL start at the same height as on the balanced pages, the buttons SHALL stay at the bottom, and the microphone button SHALL keep its place while the page's state changes.

#### Scenario: Practice with the keyboard open
- **WHEN** the typing practice page is shown on a tall phone
- **THEN** its first step sits directly under the title

#### Scenario: Voice practice changes state
- **WHEN** the voice practice page goes from start to listening and then to nothing heard
- **THEN** the title and the microphone button stay where they were
