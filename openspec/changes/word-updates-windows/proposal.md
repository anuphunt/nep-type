# Proposal

## Why

`word-updates-core` lets reviewed word fixes reach people between app releases, but nothing on
Windows fetches them. Windows also needs its own answers: the keyboard runs inside other people's
apps, must never use the network, and must find the saved words from sandboxed, elevated and 32-bit
apps alike.

## What Changes

- The typing pad (`NepType.exe`), normally the hidden copy Windows starts at sign-in, checks
  neptype.com for new words about once a day. The keyboard never does.
- Word checks are separate from the app updater: their own key, times and timer. Turning off
  "Check for updates automatically" does not stop them.
- Downloaded words are saved for the signed-in Windows account, in a folder that sandboxed apps may
  read but not change.
- The keyboard and the pad load the saved words before they first use the engine. Apps opened after
  the save use the new words. Apps left open keep the words they started with until they are
  reopened or, where the engine unloads, until the person switches the keyboard away and back.
- A hidden, empty pad starts its engine again when newer words were saved. Nothing is restarted
  while a person can see it.
- Word reports opened for a word in the pad carry the word revision in use.
- The More menu, the installer text and the privacy policy say that word fixes are checked.

There is no setting to turn this off and no notice when words change. The rules for the file, its
signature, timing and requests are in `word-updates-core` and are not repeated here.

## Capabilities

### New Capabilities

- `windows-word-updates`: what checks for words on Windows and when, where the saved words are and
  who may change them, when they start to apply in the pad and in other apps, and what people are
  told.

### Modified Capabilities

None.

## Impact

- **Depends on** `word-updates-core`, including the C++ `Engine` and `NepaliDigitsDefaults` that take
  a words folder (its task 3.2). No release may contain this change before the maintainer's public
  keys are committed.
- **Pad**: `main.cpp`, `pad_document_worker.hpp`, `report_link.hpp`, and new headers for checking and
  for the words folder. WinHTTP, which is part of Windows, is loaded at run time. No new library is
  shipped.
- **Keyboard**: `tsf/live_service.cpp` passes the words folder to the engine. No network code.
- **Installer**: the text in `preview.txt`. Setup and removal steps do not change.
- **CI**: one more Windows job, which builds engines that accept the test key and never packages them.
- **Website**: the privacy policy in English and Nepali, and the report form text if another platform
  has not changed it already.
- **Releases**: each Windows release that reads word updates is added to
  `engine/data/word-update-releases.json`.
