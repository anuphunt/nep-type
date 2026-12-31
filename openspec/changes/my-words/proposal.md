## Why

People can only teach NepType a word it already offers, by picking it twice. When a name or brand is never offered, there is no way to add it, and no dictionary can hold everyone's names ([issue 315](https://github.com/anuphunt/nep-type/issues/315)). It has been asked for twice: as a list of one's own words, and as an "Add to dictionary" choice while typing.

## What Changes

- **My words**: a list a person fills in by hand. Each entry is a Roman spelling and what NepType writes for it, for example `neptype` → नेप्टाइप or `iphone` → `iPhone`.
- In Nepali + EN and All Nepali, the saved word is the first suggestion for its spelling. The other suggestions and the Roman word as typed stay available.
- A saved word goes before a learned one, never fades, and changes only when the person changes it.
- Nepali endings work on saved words: `neptypema` gives नेप्टाइपमा and `iphoneko` gives `iPhoneको`.
- In English mode, a saved spelling is never auto-corrected, and a saved English word is offered as a suggestion.
- Words are added, edited and deleted in the app's settings. They can also be added from the keyboard's full list of suggestions.
- The list stays on the device, survives app updates, and is left out of word reports, analytics and phone backups.
- The shared engine does the matching, the limits and the stored format. The apps hold the screens and the storage.

**Platforms:** this change covers the engine, iPhone and Android (each keyboard and its app's typing pad). Mac and Windows follow in their own change, using the same engine code. Linux and the website come third. The spec already fixes where My words sits and what it says on all six, in as few words as possible.

### Not in this change

- Mac, Windows, Linux and website screens.
- Sync between devices, import and export.
- Completing a saved word from its first letters, swiping a saved word, and changing what voice typing writes.
- Adding a word from the keyboard in English mode. An entry applies in every mode, so saving `Sujal` there would also stop `sujal` from becoming सुजल in Nepali.
- Suggesting words to add. Nothing is added without the person asking.

## Capabilities

### New Capabilities

- `my-words`: the person's own list of words: how entries match, their place among the suggestions, endings, adding and editing on phones, storage and privacy.

### Modified Capabilities

- `learned-word-choices`: a learned word comes first only where no saved word does, and picks are not counted for a spelling whose saved word comes first.
- `typed-signals`: a name with capitals inside that the person saved is written as saved instead of staying as typed.

## Impact

- **Engine:** new `engine/src/my_words.rs`; `core.rs` (`Session`, `Composer`, tokens), `english.rs`, `learning.rs`, `lib.rs` (a `myWords` query and a `myWords` field on existing requests). No new C function: the phones use the JSON query. Later platforms can add one.
- **Swift core:** `Sources/NepaliCore` (`MyWords`, `InputSession`, `Composer`, `LearnedChoices`, `Transliterator`). The Mac apps share it and pass no list.
- **iPhone:** the keyboard's full list, a new panel, the app's settings page and the App Group container.
- **Android:** the keyboard's full list, a new panel, a new activity opened from Settings, and a device-protected preferences file.
- **Privacy policy:** `landing-page/legal-pages.mjs` says what is kept on the phone.
- With an empty list every result is the same as today, so the accuracy baseline does not change.
