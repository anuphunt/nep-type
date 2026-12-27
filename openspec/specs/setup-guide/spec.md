# setup-guide Specification

## Purpose
How the first-run setup guide in the iPhone and Android apps lays out its pages, so they look balanced on tall phones and stay usable on small phones and with large text.

## Requirements

### Requirement: Centred headings
Every setup page SHALL centre its title horizontally, together with the explanatory line or the "Keyboard is on" status shown directly under it. Steps, pictures and other body text SHALL keep their own alignment.

#### Scenario: Page with a title and an explanatory line
- **WHEN** a page with a title and an explanatory line is shown
- **THEN** both are centred across the page, including when they wrap onto more lines

#### Scenario: Keyboard already on
- **WHEN** the first page is shown while the keyboard is on
- **THEN** the "Keyboard is on" status is centred under the title

### Requirement: Fixed title and buttons
The balanced pages are the turn-on page (including its "not on yet" form), modes, choices, report and privacy. On them the title SHALL start at the same height at the top, and the buttons SHALL stay at the bottom.

#### Scenario: Moving between pages
- **WHEN** the person moves from one balanced page to the next
- **THEN** the title's top edge stays at the same height

### Requirement: Balanced free space
Free space is the height of the page area left after the heading and the body. A balanced page fits when at least 16 points (dp on Android) are free. When it fits, one third of the free space SHALL go above the body, but at least 24 and at most 110 points, and the rest below. If less than 24 is free, all of it SHALL go above the body.

#### Scenario: Tall phone
- **WHEN** a page has 240 points of free space
- **THEN** the body starts 80 points below the heading and 160 points are left below it

#### Scenario: Very tall free space
- **WHEN** a page has more than 330 points of free space
- **THEN** the body starts 110 points below the heading

#### Scenario: Little free space
- **WHEN** a page has 30 points of free space
- **THEN** the body starts 24 points below the heading

#### Scenario: Page height changes
- **WHEN** the available height or the body's height changes while a balanced page is open
- **THEN** the space is shared out again for the new size

### Requirement: Pages that stay at the top
The typing practice page, the voice practice page and the iPhone haptic feedback page SHALL keep their body directly under the heading, whether or not they fit. On a short phone the typing practice page SHALL still scroll to its field when the keyboard opens. On the voice practice page the title SHALL start at the same height as on the balanced pages, the buttons SHALL stay at the bottom, and the microphone button SHALL keep its place while the page's state changes.

#### Scenario: Practice with the keyboard open
- **WHEN** the typing practice page is shown on a tall phone
- **THEN** its first step sits directly under the title

#### Scenario: Voice practice changes state
- **WHEN** the voice practice page goes from start to listening and then to nothing heard
- **THEN** the title and the microphone button stay where they were

### Requirement: Balanced pages that do not fit
When a balanced page does not fit, it SHALL start at the top, with 16 points between heading and body, and scroll. The buttons SHALL stay visible.

#### Scenario: Small phone or large text
- **WHEN** a balanced page does not fit because of the screen or text size
- **THEN** the title is visible first, all content can be reached by scrolling, and the buttons stay at the bottom
