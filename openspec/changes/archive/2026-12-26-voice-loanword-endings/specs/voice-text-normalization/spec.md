# voice-text-normalization Delta

## MODIFIED Requirements

### Requirement: Reviewed loanwords are written in English in Nepali + EN mode

With bit 0 set in Nepali + EN mode, the engine SHALL replace a Devanagari word with its
English spelling when, and only when, the whole word is in the reviewed loanword list, or the
word is not in it but is a listed spelling directly followed by one Nepali ending. In the
second case it SHALL write the English word, one space and the ending unchanged.

An ending is one or more of these parts, each at most once and in this order:

1. a plural: हरू, हरु;
2. a postposition: सँग, संग, सँगै, सित, देखि, सम्म, द्वारा, मध्ये, माथि, मुनि, बीच, बिच, भित्र, भित्रै,
   बाहिर, तिर, तिरै, पछि, पछी, अघि, बारे, भन्दा, जस्तो, जस्ता, जस्ती, जस्तै, अनुसार, प्रति, सम्बन्धी,
   तर्फ, सहित, भरि, भरी, भर, समेत, मार्फत, विरुद्ध, अन्तर्गत, लगायत, बाहेक, बिना, झैँ;
3. a case ending: को, का, की, ले, लाई, लाइ, मा, बाट, बाटै, मै, कै;
4. a particle: नै, पनि, मात्र, चाहिँ, कि.

A word with anything else after the listed spelling SHALL stay as written, and so SHALL a
combined form that is also another Nepali word or name and is held as an exception, alone or with
an ending after it. मेनुका is one.

The engine SHALL NOT use the pronunciation-derived English-in-Nepali data for this and SHALL NOT
apply the rule in All Nepali or English mode.

#### Scenario: Listed word

- **WHEN** the transcript is `मेरो प्रोजेक्ट सकियो` in Nepali + EN mode with bit 0 set
- **THEN** the output contains `project` in place of `प्रोजेक्ट` and the other words are unchanged

#### Scenario: Word that is also Nepali

- **WHEN** the transcript contains `कल`
- **THEN** it stays `कल`

#### Scenario: Word only in the derived data

- **WHEN** the transcript contains a Devanagari word that `english-nepali.tsv` maps to English but the reviewed list does not hold
- **THEN** it stays in Devanagari

#### Scenario: Word with a Nepali ending

- **WHEN** the transcript is `मेरो फोनको ब्याट्री सकियो` in Nepali + EN mode with bit 0 set
- **THEN** the output contains `मेरो phone को battery सकियो`

#### Scenario: Plural, alone and with an ending

- **WHEN** the transcript contains `फाइलहरू`, and again `फाइलहरूमा`
- **THEN** the output contains `file हरू`, and `file हरूमा`

#### Scenario: Ending with emphasis

- **WHEN** the transcript contains `एयरपोर्टमै`
- **THEN** the output contains `airport मै`

#### Scenario: Parts of an ending in their order

- **WHEN** the transcript contains `बैंकसँगको`, `टिमहरूबीचको` or `फिल्महरुमा`
- **THEN** the output contains `bank सँगको`, `team हरूबीचको` or `film हरुमा`

#### Scenario: Joined particle

- **WHEN** the transcript contains `फोननै` or `फोनकि`
- **THEN** the output contains `phone नै` or `phone कि`

#### Scenario: Two case endings in a row

- **WHEN** the transcript contains `फोनकोमा`
- **THEN** it stays `फोनकोमा`

#### Scenario: Another word that starts with a listed spelling

- **WHEN** the transcript contains `अफिसर`
- **THEN** it stays `अफिसर`

#### Scenario: Name that looks like a listed word with an ending

- **WHEN** the transcript contains `मेनुका दिदी आउनुभयो`, `मेनुकानै`, and again `मेनुको`
- **THEN** the first two are unchanged and the last gives `menu को`

#### Scenario: City that starts with a listed word

- **WHEN** the transcript contains `बैङ्कक` or `बैंकक`
- **THEN** it is unchanged

#### Scenario: Unlisted word with an ending

- **WHEN** the transcript contains `कलको` or `स्कुलमा`
- **THEN** it is unchanged

#### Scenario: Rule switched off

- **WHEN** the transcript contains `फोनको` and bit 0 is not set
- **THEN** it stays `फोनको`

#### Scenario: Same as typing the ending as a word

- **WHEN** `फोनको` is dictated and `phone ko` is typed, both in Nepali + EN mode with bit 0 set for the dictation
- **THEN** both give `phone को`

#### Scenario: All Nepali mode

- **WHEN** the transcript contains `फोन` and `फोनको`, the mode is All Nepali and bit 0 is set
- **THEN** no Devanagari word is replaced with English

### Requirement: The loanword list is reviewed, unambiguous and Nepali

`engine/data/voice-loanwords.tsv` SHALL be a project-authored file with its licence in
its header, compiled into the engine. Each Devanagari spelling SHALL appear once with
exactly one English word, in lower case, and typing that word in Nepali + EN mode SHALL
keep it in Latin letters. An English word MAY have several spellings. A spelling that a
reviewer judges to be also an ordinary Nepali word, a part that Nepali compounds are split
into (पत्र कार), two different English words, a title before a name or a word of Nepali
institution names SHALL be left out, and the list SHALL contain Nepali spellings only, no
Hindi spellings. The dictionary pack and its manifest SHALL NOT change.

A spelling that forms another Nepali word or name together with one ending of the loanword rule
SHALL be left out too, unless that combined form is held as an exception.

Entries MAY come from the read set of the mixed recordings and SHALL NOT be chosen from the
held-out set.

#### Scenario: Word seen only in the held-out set

- **WHEN** a Devanagari spelling is known only because a held-out recording produced it
- **THEN** it is not proposed for the list

#### Scenario: Typing agrees

- **WHEN** the English word of any entry is typed in Nepali + EN mode
- **THEN** it stays in Latin letters

#### Scenario: Duplicate spelling is rejected

- **WHEN** the list holds the same Devanagari spelling twice
- **THEN** the engine's tests fail and name the spelling

#### Scenario: The dictionary pack is untouched

- **WHEN** `python3 scripts/engine-data.py check` runs after this change
- **THEN** it passes with `engine/data/manifest.json` unchanged

#### Scenario: Spelling that forms a name with an ending

- **WHEN** the engine's tests join every listed spelling with every ending
- **THEN** each exception stays as written, alone and with an ending, every other form gives the English word, a space and the ending, and no form is itself a listed spelling or a word of the number table

### Requirement: Compound numbers are written as digits

A run of two or more words SHALL be replaced with its digits, with no separators, when it
is one valid number in Nepali grouping: scaled groups in strictly descending order of
खर्ब, अर्ब, करोड, लाख and हजार, each a group followed by its multiplier, then at most one
last group without one. A group is a number word from 1 to 99; or a number word followed by
सय and then an optional number word from 1 to 99. The number word before सय SHALL be from 1
to 9, except that it MAY be up to 99 when the whole number is that one group. A group before
हजार or लाख SHALL NOT contain सय. A multiplier with no number word before it SHALL NOT count
as a number. A run whose last word is एक with ले, लाई, बाट, तिर, पछि or अघि, directly
after a multiplier, SHALL stay as words (`पचास हजार एकतिर राख`: to one side). A run whose last
word is एक without an ending, directly after a multiplier, SHALL be
converted only when nothing follows it, or when रुपैयाँ, रुपियाँ, डलर, dollar, dollars,
प्रतिशत, पर्सेन्ट or percent does, because before anything else the एक mostly belongs to the
price (`पाँच सय एक किलोको`: 500 for one kilo).

#### Scenario: Hundreds

- **WHEN** the transcript is `पाँच सय रुपैयाँ`
- **THEN** the output contains `500 रुपैयाँ`

#### Scenario: Hundreds and a remainder

- **WHEN** the transcript contains `पाँच सय पच्चीस रुपैयाँ`
- **THEN** the output contains `525 रुपैयाँ`

#### Scenario: A year

- **WHEN** the transcript contains `दुई हजार बयासी`
- **THEN** the output contains `2082`

#### Scenario: A year in hundreds

- **WHEN** the transcript contains `उन्नाइस सय नब्बे`
- **THEN** the output contains `1990`

#### Scenario: Thousands, hundreds and a remainder

- **WHEN** the transcript contains `दुई हजार पाँच सय पचास`
- **THEN** the output contains `2550`

#### Scenario: Lakh

- **WHEN** the transcript contains `एक लाख पचास हजार`
- **THEN** the output contains `150000`

#### Scenario: Hundreds of crores

- **WHEN** the transcript contains `दुई सय करोड`
- **THEN** the output contains `2000000000`

#### Scenario: Two numbers said one after the other

- **WHEN** the transcript contains `तिन हजार तेह्र सय`, and again `पाँच सय पाँच हजार`
- **THEN** both are unchanged

#### Scenario: A price for one

- **WHEN** the transcript contains `पाँच सय एक किलोको`, `पाँच सय एक प्लेटको`, `बीस हजार एक महिनाको` or `पाँच सय एक पटक`, with only bit 1 set
- **THEN** it is unchanged

#### Scenario: A price for one of an English word

- **WHEN** the transcript contains `पाँच सय एक प्लेटको` in Nepali + EN mode with flags 3
- **THEN** its number words stay and the output contains `पाँच सय एक plate को`

#### Scenario: One with an ending after an amount

- **WHEN** the transcript contains `पचास हजार एकतिर राख` or `पाँच सय एकलाई देऊ`, and again `दुई हजार एकमा`
- **THEN** the first two are unchanged and the last gives `2001मा`

#### Scenario: An amount that ends in one

- **WHEN** the transcript contains `पाँच सय एक रुपैयाँ`
- **THEN** the output contains `501 रुपैयाँ`

#### Scenario: Not a compound

- **WHEN** the transcript contains `पाँच दुई`
- **THEN** it stays `पाँच दुई`

#### Scenario: A bare multiplier

- **WHEN** the transcript contains `हजार रुपैयाँ`
- **THEN** it is unchanged
