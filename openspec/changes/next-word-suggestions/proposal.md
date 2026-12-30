## Why

After a finished word and a space, the phone keyboards' bar is empty. Issue #123 asks for the next word, learned from the person's own typing: in a rough trial, word pairs from Wikipedia had the right next word in their top three for only 8% of everyday sentences.

## What Changes

- With **Suggest next word** on, the Android and iPhone keyboards offer up to two words after a word and a space, from pairs typed at least twice. Only a tap writes one.
- It works for Nepali words in Nepali + EN and All Nepali.
- Everything the bar shows today comes first.
- Keyboard settings gets the switch, off by default, and **Clear learned next words**.
- Nothing is learned in password, email, web address, number or code fields, or where the field turns suggestions or learning off.
- Pairs stay on the phone and out of backups. The privacy page explains this.

Not in this change: English next words (#104), the reviewed phrase list (#124), desktop keyboards, typing pads and the website, more than one previous word, removing a single pair, sync, import and export.

### Decided by the maintainer

1. **Off by default.** NepType would be storing which words a person writes together for the first time, so people should choose it.
2. **Both Nepali modes.** In Nepali + EN an English word ends the pair.
3. **Clear removes only the pairs.** The row is "Clear learned next words"; spellings learned from picks (#273) stay.
4. **The limit stays at 2,000 pairs,** with part of the table reserved for pairs typed only once.
5. **Rewriting several words can count a pair twice.** This is a known limit.

## Capabilities

### New Capabilities

- `next-word-suggestions`: how the phone keyboards learn, show, store and clear next words.

### Modified Capabilities

- `android-keyboard-top-bar`: next words come between the paste offer and the empty bar.

## Impact

- Engine: new `engine/src/next_words.rs` and a `nextWords` query. Ranking and the dictionary do not change.
- iPhone and Android: a `NextWords` store, the bar and the settings panel.
- Website: `landing-page/legal-pages.mjs`.
- No new permissions, network access or analytics. The iPhone keyboard does not need Full Access for this.
