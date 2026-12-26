## Context

`context` in `engine/src/core.rs` picks each word's choice, then goes over the sentence once to make verbs agree with their subject. That pass already knows whether the subject is हामी, where a sentence ends, and how `hau` becomes हौँ. It does nothing for `-aun`.

The sentence reaches the engine in two ways:

| | Document (typing pads, website) | Keyboard session (phones, Mac input source) |
| --- | --- | --- |
| What `context` gets | The whole text, read again on each change | Up to four committed Roman words and the one being typed |
| Next word | Seen, and an earlier word can still change | Never seen: `Session::commit` hands the word to the app at the space |

So in a session the word being typed always looks like the last word of the sentence.

The Windows and Linux keyboards send only the word being typed, so none of these rules reach them.

Measured on pull request 371 (`53ccb63`), in both Nepali modes:

| Typed as a document | Now | Want |
| --- | --- | --- |
| `hami haun`, `hami nepali haun` | हामी हान, हामी नेपाली हान | हौँ |
| `hami garaun`, `aba garaun`, `hami sunaun` | गराउन, गराउन, सुनाउन | गरौँ, गरौँ, सुनौँ |
| `basaun parchha`, `bachchalai khelaun man lagyo` | बसौँ पर्छ, बच्चालाई खेलौँ मन लाग्यो | बसाउन, खेलाउन |
| `hami garaun parchha`, `hami sunaun chahanchhau` | हामी गराउन पर्छ, हामी सुनाउन चाहन्छौँ | no change |
| `hami ghar banaun`, `hami jaun kapal milaun` | हामी घर बनाउन, हामी जाऔँ कपाल मिलाउन | बनाऔँ, मिलाऔँ |
| `khelaun khelaun lagyo`, `hami aayau kaam garaun` | खेलौँ खेलौँ लाग्यो, हामी आयौँ काम गराउन | no change |

## Goals / Non-Goals

**Goals:**
- Steps 4 and 5 of issue 368, by rules rather than a list of sentences.
- No sentence that is right today becomes wrong, above all on keyboards, where it could not be corrected by typing on.

**Non-Goals:**
- Steps 3 and 6 of the issue (counting औँ and औं together, endings, `pachaun`), and `raun`, `naun`, `bhaun`.
- Questions with no हामी or अब (`k garaun`, के गरौँ). They look like the same rule, but the issue does not cover them.
- "Let us" for -ाउनु verbs (बनाऔँ, लगाऔँ) typed alone or without हामी or अब, where it stays a choice as today.
- `jaun kapal milaun` with no हामी or अब.
- Changing a word a keyboard has already committed.

## Decisions

### A session does not count the word being typed as the end

`context` gets an internal variant that is told whether the end of the text is the end of the sentence. Documents say yes. `Session::candidates` says no, unless the suffix it already splits off holds a sentence mark. The public `context` keeps its signature and meaning, so the ABI does not change.

Only the new "let us" rule uses the flag. The existing agreement rules keep treating the word as the end, so nothing else changes on keyboards.

The alternative was the same rule everywhere. On a phone, `hami garaun parchha` would then commit गरौँ before `parchha` is typed and give हामी गरौँ पर्छ, which is right today. Without the rule, गरौँ is one tap away as the second choice. Some keyboards commit a word and its mark separately; there the mark is not in the session and the order simply stays as it is.

`haun` needs no such care: no "to do" form competes with हौँ, so it works in sessions too.

### Only a real end of sentence counts

The existing `ends_clause` also accepts a comma and joiners such as `ra`. For `-aun` those are not enough: in `hami padhaun ra sikaun chahanchhau` (we want to teach and train) both verbs are -आउन. The rule therefore uses `ends_sentence` or the end of the document, and lets one closing particle (`na`, `hai`, `la`) come first. `ends_sentence` takes any full stop, but two or more in a row are a pause (`hami garaun... parchha`), so this rule does not count them. It passes over emoji, and takes the Windows line break. `Session::terminal` and `render` already treat them that way.

### A finished verb before it keeps -आउन

In `hami aayau kaam garaun` (we came to get work done) the sentence already has its verb, and -आउन says why. The rule looks back from the verb to हामी, अब or a joiner (`CLAUSE_JOINERS`) right after a finished verb, whichever is nearest, and is skipped if it meets a finished verb. So `hami aayau aba kaam garaun` is गरौँ, while the `ra` in `hami gayau kapal ra daari milaun` only joins two nouns. It reads the words after the agreement rules have corrected them, and needs no flag. A verb before `pachhi`, `pani` or `bhane` (`AFTER_PARTICIPLE`) is not finished. Neither is an earlier "let us" (जाऔँ).

An earlier -aun verb still written -आउन in that stretch also stops the rule. `hami padhaun ra sikaun` would otherwise be पढाउन र सिकौँ, since only the last verb ends the sentence. Leaving both as before is simpler than changing the earlier word. Devanagari already in the text is not among the engine's words, so the rule is skipped where the sentence holds any.

A small new helper says what a finished verb is:

- a word ending in -छ, -छु, -छौ, -छन्, -छैन or -दैन, but not in -च्छ (स्वच्छ); in -थ्यो; in -यौ; in -एनौ or -ैनौ; in -नुभयो or -नुभएन; or in -उँला or -औँला. Each counts with or without a final nasal, and with the vowel sign as well as the letter (गरेनौँ, गरौँला);
- हो, हौँ, हुन्, थिए, आए, गए, and the verbs in `NO_OBJECT` (भयो, गयो, आयो, पुग्यो and so on);
- other verbs whose subject is a thing, as in `aba garo paryo`: पर्‍यो, लाग्यो, सकियो, सिद्धियो, मिल्यो, रह्यो, चल्यो, पाइयो, चाहियो and होला, and the negatives होइन, भएन, थिएन, परेन, लागेन, मिलेन, पुगेन, सकिएन and रहेन. They are listed in the helper, not in `NO_OBJECT`, which the agreement rules use, and are compared without the zero-width joiner, as `LIKED` is;
- not छ as the number six: before बजे, जना, वटा, ओटा, घण्टा, मिनेट, दिन, हप्ता, महिना, वर्ष, गते, पटक or चोटि, with or without an ending (दिनमा), it is no verb;
- never सयौँ, कयौँ, कैयौँ or औँला (finger).

`ends_like_verb` is not used, and stays as it is for the agreement rules: it takes any -यो and most -े, so यो, त्यो, भरे and बजे would switch "let us" off, and it misses हौँ, जाउँला and गएनौँ. A test on the engine's verb evidence was tried on `trusted-words.tsv`. It still took यो, त्यो, हरियो, बलियो, बजे and बारे for verbs. These endings avoid that, because after हामी a verb agrees with it. A bare -ला is left out because of जिल्ला, महिला, बेला and पहिला, so होला is listed by itself. After अब, a past verb with an object (पकायो) is not seen, which is rare before such an -आउन.

### After a लाई word only गर्नु and भेट्नु

With someone as the object the -ाउनु verb is usually meant: `hami bachchalai padhaun` is not "let us study the child". A higher ratio does not separate these, because `pugaun` (415) and `jitaun` (72) also mean पुगाउनु and जिताउनु there. So after a word ending in लाई the rule applies only to `garaun` (उसलाई मद्दत गरौँ) and `bhetaun` (उसलाई भेटौँ). After मलाई or हामीलाई not even these two apply: `aba malai kaam garaun` is about having it done. Any verb missing from this short list stays as it is today.

### Which verb "let us" is of

The short verb is not always the one meant: `aba ghar banaun` is बनाऔँ (let us build), not बनौँ (let us become). `verbs` in `verb_forms.rs` already adds up how often each verb's forms are used. Using the same endings on `trusted-words.tsv`:

| Key | Consonant verb | -ाउनु verb | Ratio | "Let us" |
| --- | --- | --- | --- | --- |
| `garaun` | 105,156 | 2,123 | 49.5 | गरौँ |
| `padhaun` | 792 | 136 | 5.8 | पढौँ |
| `milaun` | 2,068 | 554 | 3.7 | मिलाऔँ |
| `sunaun` | 773 | 222 | 3.5 | सुनौँ |
| `bolaun` | 798 | 288 | 2.8 | बोलौँ |
| `sikaun` | 362 | 167 | 2.2 | सिकौँ |
| `dekhaun` | 1,766 | 1,088 | 1.6 | देखाऔँ |
| `chalaun` | 1,114 | 686 | 1.6 | as before |
| `lagaun` | 3,967 | 2,730 | 1.5 | लगाऔँ |
| `banaun` | 8,682 | 6,330 | 1.4 | बनाऔँ |
| `manaun` | 1,215 | 1,097 | 1.1 | मनाऔँ |
| `uthaun` | 356 | 567 | 0.6 | as before |

The short verb is taken from a ratio of 2. Below that, and for verbs with only an -ाउनु form (`pathaun`), it is the -ाउनु verb's own -ाऔँ form. Both come from the word's choices, those with the same consonants first, so `chunaun` stays चुनौँ and is not छुनौँ. A verb with other consonants is used only when the written word is no verb typed so: `sutaun` (जुटाउन) is सुतौँ, but `chapaun` is चपाऔँ, not छापौँ.

Three decisions by the maintainer (25 December 2026):

- `hami jaun kapal milaun` is हामी जाऔँ कपाल मिलाऔँ. An earlier "let us" does not keep -आउन, and मिलौँ is wrong with an object.
- Finished हामी and अब sentences use -ाऔँ for verbs like बनाउनु, घटाउनु and मनाउनु: `hami ghar banaun`, `hami kharcha ghataun`, `aba dashain manaun`.
- `chadhaun`, `bhagaun`, `lukaun`, `dekhaun` and `bujhaun` take -ाऔँ too, although the short verb can be meant: -आउन is wrong there for either verb.

The ratio cannot see an object, so two short lists correct it:

- मिल्नु, घट्नु, डुब्नु, फुट्नु, टुट्नु, खस्नु, ढल्नु, दुख्नु, चर्नु, उड्नु, पच्नु, पाक्नु, घुल्नु, चुक्नु and पर्नु are about a thing or an animal, or take no object where the -ाउनु verb is the everyday one with an object, so they are never "let us" here, nor with न- before them. They come from going through every verb in `trusted-words.tsv` that got the short form. Where -ाऔँ is not among the choices (`charaun`, `pachaun`) the word stays as before.
- `badhaun`, `chalaun`, `uthaun` and `pugaun` can be either (`aba aghi badhaun` is बढौँ), so they stay as before.

One-syllable stems (आउन, पाउन, ल्याउन) and `-aaun` are left alone. A list of allowed verbs was the alternative. It would be exact for the listed verbs, but every other verb would need a report first.

### The words before which -आउन is required are matched as verb forms

The next word's chosen Devanagari must be one of the six stems with a verb ending, not just start with the same letters, so परिवार and पर्वत are not taken for पर्नु. Longer forms are matched by how their ending starts (पर्ने-, सक्नु-, लागिरह-) rather than listed. पर्दा before a postposition is the curtain. For मन, the word after it must be a form of लाग्नु or पर्नु, or छ, छैन, थियो or थिएन. The rule is skipped when the word before is the same Roman word: `khelaun khelaun lagyo` (felt like playing) is खेलौँ खेलौँ लाग्यो and is right today. The rule only replaces a consonant-stem "let us" form, so गाउँ, ठाउँ and ordinals such as सातौँ are never touched. The -ाउन form is taken from the word's choices: `kataun` gives कटाउन, not काटाउन. It may lose an ा but not gain one, so `namanaun` is not नामनाउन.

### Where the rules go

All three go in the existing subject pass, using its `subject`, `ends_sentence` and `gap`. `haun` is हौँ whenever `subject` is हामी. It does not use the nearest-pronoun check of the `hau` branch, because the typed `n` already rules out हौ: `hami ra timi sathi haun` is हौँ. A separate `ko` makes the pass read हामी as a possessor, so `hami ko` right before `haun` is accepted as well. अब is remembered per sentence and is cleared where `subject` is. The -आउन rule comes before the "let us" rule. New values are set only when they are among the word's candidates, as the pass's `set` helper does, so choices are reordered and never lost. Picked and learned words are applied after `context` and still win.

## Risks / Trade-offs

- [In a document, the last word shows गरौँ until the next word is typed, then changes to गराउन] → The past-tense rules already behave this way.
- [Phone users see little of the "let us" rule] → Accepted. गरौँ is the second choice there, and learning can move it up for people who pick it.
- [`hami garaun` can be an unfinished note, meant as गराउन] → गराउन is the second choice.
- [`hami uslai kaam garaun` can mean गराउन (have him work) but becomes गरौँ] → Accepted for `uslai maddat garaun` and `uslai phone garaun`. गराउन is the second choice.
- [`chadhaun`, `bhagaun`, `lukaun`, `dekhaun` and `bujhaun` can also be the short verb (let us board, run, hide, see, understand) but become -ाऔँ] → Decided by the maintainer. चढौँ, देखौँ and भागौं are choices; लुकौँ and बुझौँ are not, as before this change.
- [Few public examples] → The accuracy check must pass before merging, but the public sets have few such sentences. The sentence tests carry most of the proof.
- [No Nepali reader has reviewed the example sentences] → The maintainer reviews them with this spec.
