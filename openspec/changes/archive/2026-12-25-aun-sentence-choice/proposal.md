## Why

A Roman word in `-aun` can be "let us" (गरौँ) or "to have done" (गराउन). Alone, the engine can only go by which is more common in writing, so `hami garaun` gives हामी गराउन, `basaun parchha` gives बसौँ पर्छ, and `hami haun` gives हामी हान (GitHub issue 368, steps 4 and 5). The sentence usually says which one is meant.

## What Changes

- `haun` after हामी as the subject is हौँ, also in `hami ko haun` (who are we).
- At the end of a finished sentence whose subject is हामी, or that has अब and no other subject, a verb in `-aun` is the "let us" form: `hami garaun` is हामी गरौँ. It stays as it is after another finished verb (`hami aayau kaam garaun`, we came to get work done), after a लाई word unless the verb is गर्नु or भेट्नु, and where it is joined to another -aun verb (`hami padhaun ra sikaun`).
- Before a verb that needs "to do" (पर्छ, सक्छ, लाग्यो, थाल्यो, खोज्यो, चाहन्छ, or मन with लाग्यो, पर्छ or छ), the "let us" form gives way to -आउन: `basaun parchha` is बसाउन पर्छ. The repeated `khelaun khelaun lagyo` (felt like playing) keeps खेलौँ खेलौँ.
- "Let us" is of the verb that is meant: गरौँ where the short verb is clearly the more common, otherwise the -ाऔँ form of the verb in -ाउनु. `hami ghar banaun` is हामी घर बनाऔँ, not बनौँ (let us become), and `hami jaun kapal milaun` is हामी जाऔँ कपाल मिलाऔँ. `badhaun`, `chalaun`, `uthaun` and `pugaun` can be either and stay as they are.
- Keyboards that commit each word at the space cannot see the next word. There the second rule applies only once the sentence mark is typed with the word, so a correct `hami garaun parchha` never turns into हामी गरौँ पर्छ.
- The word typed alone keeps the choices and order it has after pull request 371.

## Capabilities

### New Capabilities
- `aun-verb-choice`: how the sentence decides between the forms a Roman word in `-aun` can stand for.

### Modified Capabilities

None.

## Impact

- `engine/src/core.rs`: the subject pass in `context`, and how `Session` asks it about an unfinished sentence.
- `engine/src/verb_forms.rs`: the "let us" and -आउन forms of a key, chosen by how common each verb is.
- `engine/tests/suite/`: sentence and keyboard session tests.
- The typing pads, the website, the iOS and Android keyboards and the Mac input source get the change through the engine. The Windows and Linux keyboards look up one word at a time without the words before it, so they do not change. No platform code, ABI, dictionary or data source changes.
- Depends on pull request 371, which puts "let us" among the first choices for these words.
