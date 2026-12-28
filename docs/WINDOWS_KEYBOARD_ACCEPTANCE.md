# Windows keyboard release acceptance

Record build SHA, Windows version/architecture, app version, input layout and exact results. All rows below are **NOT RUN** until desktop evidence is attached. Native TSF/portable tests are recorded separately; they do not fill these rows.

| Area | Required check | Status |
| --- | --- | --- |
| Clean install | Install on a clean Windows 10/11 account; Nepali profile appears; Win+Space switches both ways; normal default remains | NOT RUN |
| Notepad | `namaste ma office janchu`, repeated identical words, punctuation, numbers and URLs; no duplicates/lost text | NOT RUN |
| Word / Office | Same text; Enter/Tab, selection replacement, mouse selection, Ctrl+Z/redo, rich formatting; native undo grouping | NOT RUN |
| Chromium | Textarea, contenteditable, document editor, forms, autocomplete and composition events | NOT RUN |
| Firefox | Same browser checks, including selection and composing event behavior | NOT RUN |
| Secure / literal | Password, PIN, URL/email/number fields, disabled/read-only edits remain literal; engine never sees protected text | NOT RUN |
| Editing | Backspace to empty; delete before/after a commit; Home/End/arrows; selected text; mouse cursor move during a word | NOT RUN |
| Choices | Visible default, original Ctrl+1, Ctrl+2–4, Up/Down, Escape, repeated/held keys and stale choices | NOT RUN |
| Modes | Ctrl+Shift+Space turns English on/off and Ctrl+Shift+Alt+Space swaps Nepali + EN / All Nepali; English stays per app and a Nepali mode change holds in every app; "Remember my language for each app" keeps English after an app restart and erases the list when turned off; modifiers, AltGr, dead keys, non-US layouts and Caps Lock | NOT RUN |
| Focus | Switch fields, tabs, apps and IMEs mid-word; original retained, composition ends, popup disappears | NOT RUN |
| Recovery | Host rejects lock/edit/composition; app closes/crashes mid-word; no deferred replay of ordinary typing (characters typed during a dictation are held and entered after the phrase); new contexts recover | NOT RUN |
| Accessibility | Screen reader announces choices; high contrast, 100/150/200% DPI, multi-monitor bounds | NOT RUN |
| Privacy | Offline network capture; no typed-text logs, clipboard changes or unexpected files | NOT RUN |
| Distribution | Signed installer/DLL, upgrade, rollback, unregister, locked DLLs, restart/sign-out | NOT RUN |
| Architectures | Native x64 and ARM64 independently; explicitly document x86 application coverage | NOT RUN |
| Voice: first use | Practise once on the pad's first run; the shortcut asks before the microphone is used; two phrases in Notepad and in a browser land in the right place | NOT RUN |
| Voice: apps | Word 64-bit and 32-bit, Chrome, Edge, Firefox, an Electron app and Excel: phrases, selection replacement, undo and redo one phrase at a time, letters typed while speaking, another field on the same page | NOT RUN |
| Voice: microphone | Access off in Windows Settings (Windows 10 and 11), no microphone, one unplugged mid-sentence, a Bluetooth headset, one used by another app; Windows' own icon goes away after each way of stopping | NOT RUN |
| Voice: window | Never takes focus; screen edges, second monitor, 100% and 200%, high contrast, Narrator | NOT RUN |
| Voice: where it is off | Password fields, UAC prompt and lock screen, console, app run as administrator, Store app, English mode, switched off in the menu | NOT RUN |
| Voice: privacy | Offline network capture while dictating; no audio or text in files, logs or crash reports | NOT RUN |
| Voice: shortcut and start | Ctrl+Shift+Alt+M does nothing else in Word, Excel, Chrome, Edge, Firefox, VS Code and Teams; the helper starts from each of them, also with Defender's Office child-process rule on, and its switch is the one in the pad's menu | NOT RUN |
| Voice: interruptions | Helper killed while listening; app switched or screen locked mid-sentence; 8 seconds of silence; more than 2 minutes without a pause; the clipboard stays as it was until Copy is pressed | NOT RUN |
| Voice: setup | Install, upgrade and uninstall with the helper running: nothing is ended by force, and files and installed size are right after a restart | NOT RUN |
| Voice: speed and memory | Time from the end of a phrase to its text, first start, memory and battery on an ordinary PC | NOT RUN |

The installer has voice typing (Beta). No person has tried it on a real Windows PC. GitHub's Windows machine runs its checks without a microphone or a person; those results are in the workflow's `verification.json` and do not fill the voice rows.

The Mac keyboard is outside this Windows acceptance matrix. The product owner has confirmed it works; stale Mac prototype notes do not override that testing.
