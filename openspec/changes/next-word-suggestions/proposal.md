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

### For the maintainer to decide

1. **Off by default?** Proposed: yes. Fewer people will find it, but NepType would be storing which words a person writes together for the first time.
2. **Which modes?** Proposed: both Nepali modes. In Nepali + EN an English word ends the pair.
3. **What does Clear remove?** Proposed: only the pairs. If it should also remove spellings learned from picks (#273), the row becomes "Clear learned words" and `learned-word-choices` gets a matching requirement.

## Capabilities

### New Capabilities

- `next-word-suggestions`: how the phone keyboards learn, show, store and clear next words.

### Modified Capabilities

None.

## Impact

- Engine: new `engine/src/next_words.rs` and a `nextWords` query. Ranking and the dictionary do not change.
- iPhone and Android: a `NextWords` store, the bar and the settings panel.
- Website: `landing-page/legal-pages.mjs`.
- No new permissions, network access or analytics. The iPhone keyboard does not need Full Access for this.
