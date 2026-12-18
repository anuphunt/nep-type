# Proposal

## Why

In Nepali + EN and All Nepali on iPhone, pressing Return while a word is being typed adds a new line to a search box instead of running the search (issue 258, seen on google.com in Safari). The keyboard inserts the word and the line break as one string, so the page receives a key named `म\n` and never an Enter key.

## What Changes

- Return pressed while a word is being typed finishes the word, then reaches the host as a separate Return press.
- Keys pressed before that Return has been sent wait for it and then run one at a time, so fast typing keeps its order.
- The Return and the keys waiting behind it are dropped if the field has changed or become a protected field before they run. The finished word stays.
- No change to Return when no word is being typed, to English mode, to Space or punctuation, or to the other platforms.

## Capabilities

### New Capabilities
- `ios-keyboard-return`: what the Return key of the iPhone keyboard writes and sends to the field being typed in.

### Modified Capabilities

None. `openspec/specs/` has no specs yet.

## Impact

- `platforms/ios/NepTypeKeyboard/KeyboardViewController.swift`: the Return key action.
- `platforms/ios/Tests/SimulatorHost/main.swift`: three checks that read the text in the same instant as Return, plus new checks.
- No engine, data format, dependency, permission or privacy change.
