# voice-text-normalization Specification

## Purpose

Defines how the typing engine rewrites words in a voice transcript: Nepali number words
into digits, and reviewed Devanagari-written English loanwords into English.
## Requirements
### Requirement: Word rules are switched by flag bits

The engine's transcript processing SHALL apply the loanword rule only when flag bit 0
(value 1) is set and the number rule only when flag bit 1 (value 2) is set, for both
`neptype_engine_voice_text` and the composer's `voice` action. With neither bit set the
output SHALL be exactly what the `voice-text` spec defines. The rules SHALL NOT apply to
typed text.

#### Scenario: Flags off

- **WHEN** the transcript is `मेरो प्रोजेक्ट पाँच सय रुपैयाँ` and flags is 0
- **THEN** no word is changed

#### Scenario: Each bit is independent

- **WHEN** the same transcript is processed in Nepali + EN mode with flags 1, then with flags 2
- **THEN** the first output changes only `प्रोजेक्ट` and the second changes only `पाँच सय`

#### Scenario: Typing is unaffected

- **WHEN** `bash scripts/verify-accuracy.sh` is run after this change
- **THEN** the typing baseline is unchanged

### Requirement: Both rules default to on and each has a setting

Every platform that offers voice typing SHALL store two settings, "English words in
English" (Nepali label "अङ्ग्रेजी शब्द अङ्ग्रेजीमै") and "Numbers as digits" (Nepali label
"सङ्ख्या अङ्कमा"), both on by default, and SHALL pass them as the flag bits. The engine
SHALL hold no voice setting of its own.

#### Scenario: Defaults

- **WHEN** voice typing is used on a fresh install in Nepali + EN mode
- **THEN** bits 0 and 1 are both set in the flags passed

#### Scenario: A setting is turned off

- **WHEN** the person turns "Numbers as digits" off
- **THEN** later transcripts are processed with bit 1 clear and number words stay words

### Requirement: Number patterns are matched before loanwords

The engine SHALL match number patterns on the words of the transcript as the model wrote
them, and SHALL then apply the loanword rule to the words no number match used. No word
of the number table (number words, multipliers, decimal words, blocking words, units, labels, counters and spans) SHALL be in the loanword list.

#### Scenario: A label that is an English loan

- **WHEN** the transcript is `कोठा नम्बर सात` in Nepali + EN mode with flags 3
- **THEN** the output contains `कोठा नम्बर 7`

#### Scenario: A unit that is an English loan

- **WHEN** the transcript contains `पाँच मिनेट` with flags 3, and again with flags 2
- **THEN** both outputs contain `5 मिनेट`

#### Scenario: The lists do not overlap

- **WHEN** the engine's tests run
- **THEN** they fail if any number-vocabulary word is also a loanword entry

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

### Requirement: The number rule judges whole runs

With bit 1 set, in Nepali + EN and All Nepali mode, the engine SHALL take each maximal
run of adjacent run words and SHALL convert it only when the whole run matches exactly one
of the patterns in the requirements below and no requirement keeps it as words. Otherwise
every word of the run SHALL stay as written. The engine SHALL NOT convert part of a run.
Run words are number words, multipliers, decimal words and blocking words. A word with a
digit in it SHALL be treated as a blocking word. Latin words of the table SHALL be matched
without regard to case. In English mode the number rule SHALL NOT apply.

#### Scenario: An approximation before a unit

- **WHEN** the transcript contains `दस पन्ध्र मिनेट`
- **THEN** it stays `दस पन्ध्र मिनेट`

#### Scenario: Two numbers before a multiplier

- **WHEN** the transcript contains `बीस पच्चीस हजार`
- **THEN** it is unchanged

#### Scenario: A year said as two halves

- **WHEN** the transcript contains `बीस बयासी साल`
- **THEN** it is unchanged

#### Scenario: Approximate hundreds

- **WHEN** the transcript contains `पाँच छ सय रुपैयाँ`
- **THEN** it is unchanged

#### Scenario: English mode

- **WHEN** the transcript is `पाँच सय रुपैयाँ`, the mode is English and flags is 3
- **THEN** it is unchanged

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

### Requirement: A number the model may have written only in part stays as words

The engine SHALL keep a run as words when a word beside it may belong to the number,
because the speech model often garbles the last word of one (`उन्नाइस सय सरसठी` for 1967).
An unknown word below is a Devanagari word that is not in the table and that the engine's
Nepali word counts do not hold, with or without one ending of the endings list. A word that is
one letter added, left out or changed away from a number word or multiplier other than `छ`
counts as held only from 50 uses on. The run stays when:

- it has no ending, and the next word begins with a number word or multiplier other than
  `छ` and is not in the table (`सातजना`, `सयजना`), or is one of the words that only look like
  a number word with an ending (`तिनको`);
- the word before or after it is an unknown word and the beginning, at least three
  characters long, of a number word (`पन्चान`);
- it is a compound number, a digit run or a decimal without an ending, and the next word is an
  unknown word; or it is a digit run and the word before it
  is an unknown word;
- the run before it stays as words and one unknown word alone stands between the two;
- it is 10 to 99 सय with nothing after सय and no ending, and a next word exists that is not
  `छ`, a unit or a counter;
- the next word is `छ`, which may be the six of 106 (`एक सय छ जना`), unless `छ` is the last
  word of the transcript or the word after it is one that follows the verb: तर, अनि, भने, रे,
  नि or है.

#### Scenario: Garbled last word of a year

- **WHEN** the transcript contains `उन्नाइस सय गानब्बेमा`, and again `दुई हजार बयाससीमा`
- **THEN** both are unchanged

#### Scenario: Garbled multiplier

- **WHEN** the transcript contains `दुई हजार पाँच सए रुपैयाँ`, `एक लाख पचास हजर रुपैयाँ`, `एक लाख पचास हज्जार रुपैयाँ`, `एक लाख पाँच हज्जार पाँच सय रुपैयाँ` or `पाँच हजर बीस रुपैयाँ`
- **THEN** it is unchanged

#### Scenario: A rare word that is no number

- **WHEN** the transcript contains `पाँच हजार चाहियो`
- **THEN** the output contains `5000 चाहियो`

#### Scenario: Garbled into another Nepali word

- **WHEN** the transcript contains `उन्नाइस सय क्षेत्रसम्म`
- **THEN** it is unchanged

#### Scenario: A counter joined to the last number word

- **WHEN** the transcript contains `दुई हजार सातजना`, and again `दुई हजार पाँच सयजना`
- **THEN** both are unchanged

#### Scenario: First half of a garbled number word

- **WHEN** the transcript contains `पन्चान नब्बे रुपैयाँ`
- **THEN** it is unchanged

#### Scenario: An ordinary word after a round number

- **WHEN** the transcript contains `पाँच सय मान्छे`, and again `दुई हजार जना`
- **THEN** the outputs contain `500 मान्छे` and `2000 जना`

#### Scenario: Six after a round number

- **WHEN** the transcript contains `एक सय छ जना आए`, `एक सय छ मान्छे आए`, `दुई हजार छ सालमा`, `दुई हजार छ असोजमा` or `दुई हजार छ मा`
- **THEN** it is unchanged

#### Scenario: The verb after a round number, then another clause

- **WHEN** the transcript contains `तलब पचास हजार छ तर पुग्दैन`
- **THEN** the output contains `50000 छ तर`

#### Scenario: Three with an ending that is also a pronoun

- **WHEN** the transcript contains `दुई हजार तिनको चुनाव`, and again `दुई हजार तिनमा`
- **THEN** the first is unchanged and the second gives `2003मा`

#### Scenario: Garbled digit

- **WHEN** the transcript contains `नौ आठ चार एक दुई तीन चार पाँच सात दुए`, or `तीन दशमलव पाँच दुए`
- **THEN** it is unchanged

#### Scenario: Twenty-five hundred

- **WHEN** the transcript contains `पच्चीस सय रुपैयाँ`, and again `पच्चीस सय जना`
- **THEN** the outputs contain `2500 रुपैयाँ` and `2500 जना`

#### Scenario: A round year with an ending

- **WHEN** the transcript contains `अठार सयको दशक`
- **THEN** the output contains `1800को दशक`, although `दशक` begins with a spelling of ten

### Requirement: A single number word converts only beside a unit or label

A run of one number word SHALL be replaced with digits when it directly precedes a unit
word, or directly follows a label word and is not followed by a counter or a span of time,
and SHALL otherwise stay a word. Counters and spans count with or without an ending.

- Units: रुपैयाँ, रुपियाँ, डलर, बजे, गते, प्रतिशत, पर्सेन्ट, डिग्री, किलो, ग्राम, लिटर,
  मिलिमिटर, सेन्टिमिटर, मिटर, किलोमिटर, माइल, मिनेट, सेकेन्ड; and in Latin letters, where the
  model writes them as English: dollar, percent, degree, kilo, gram, liter, litre,
  millimeter, centimeter, meter, metre, kilometer, kilometre, mile, minute, second, and
  their plurals with s.
- Labels: नम्बर and number.
- Counters: जना, वटा, ओटा, पटक, चोटि.
- Spans of time: दिन, हप्ता, महिना, वर्ष, बर्ष, साल, घण्टा.

पैसा, spans of time and कक्षा SHALL NOT be units or labels. एक SHALL
stay a word before मिनेट, सेकेन्ड, minute and second, and after a label.

#### Scenario: Clock time

- **WHEN** the transcript is `म पाँच बजे आउँछु`
- **THEN** the output contains `5 बजे`

#### Scenario: Unit in Latin letters

- **WHEN** the transcript contains `पाँच dollar`, and again `असी Kilometer`
- **THEN** the outputs contain `5 dollar` and `80 Kilometer`

#### Scenario: After a label

- **WHEN** the transcript contains `कोठा नम्बर सात`
- **THEN** the output contains `नम्बर 7`

#### Scenario: Counting after a label

- **WHEN** the transcript contains `नम्बर दुई वटा छन्`, `तिम्रो नम्बर एक पटक देऊ` or `नम्बर दुई दिनदेखि लागेन`
- **THEN** it is unchanged

#### Scenario: One minute

- **WHEN** the transcript is `एक मिनेट पर्ख`
- **THEN** it is unchanged

#### Scenario: Ordinary use stays a word

- **WHEN** the transcript is `एक जना साथी आयो`
- **THEN** the output contains `एक जना` and no digit

#### Scenario: One day

- **WHEN** the transcript is `एक दिन म बजार गएँ`
- **THEN** it is unchanged

#### Scenario: No unit

- **WHEN** the transcript is `मलाई दुई चाहियो`
- **THEN** `दुई` stays a word

### Requirement: Joined numbers are not half converted

When the first of two joined runs stays as words, the second SHALL stay as words too. Two runs are joined when one of र, वा, कि, या, अथवा, देखि, to, or and and stands alone between them, or when the
first ends in देखि and the second follows directly. A run of one number word SHALL also stay
a word when one of those words stands between it and any run before or after it.

A run SHALL also stay as words when the word directly before it is a `छ` that is not part of a
run, or when only a joining word stands between such a `छ` and it, because "six or seven" is
said that way. This does not hold for a `छ` that follows `बाँकी`, `कति` or a participle, which is the verb.

#### Scenario: Two numbers before one unit

- **WHEN** the transcript contains `दुई वा तीन बजे`, `दस या पन्ध्र मिनेट`, `दस to पन्ध्र मिनेट` or `दसदेखि पन्ध्र मिनेट`
- **THEN** it is unchanged

#### Scenario: Two numbers before one multiplier

- **WHEN** the transcript contains `दुई वा तीन हजार रुपैयाँ`, `दसदेखि पन्ध्र हजार रुपैयाँ` or `पाँच कि छ सय रुपैयाँ`
- **THEN** it is unchanged

#### Scenario: An approximation that starts with six

- **WHEN** the transcript contains `छ सात सय रुपैयाँ`, `पाँच छ सात सय रुपैयाँ`, `छ सात बजे`, `छ वा सात सय रुपैयाँ` or `छ देखि दस हजार रुपैयाँ`
- **THEN** it is unchanged

#### Scenario: The verb before an amount

- **WHEN** the transcript contains `काम बाँकी छ पाँच सय रुपैयाँ देऊ`
- **THEN** the output contains `छ 500 रुपैयाँ`

#### Scenario: An approximation joined to a number

- **WHEN** the transcript contains `दस पन्ध्र वा बीस मिनेट`
- **THEN** it is unchanged

#### Scenario: Part of the number is left out

- **WHEN** the transcript contains `एक सय बीस वा तीस रुपैयाँ`
- **THEN** the output has no `30`

#### Scenario: Two whole numbers

- **WHEN** the transcript contains `एक सय पचास र दुई सयका`, and again `दुई हजार आठदेखि आठ प्रतिशत`
- **THEN** the outputs contain `150 र 200का` and `2008देखि 8 प्रतिशत`

#### Scenario: Two numbers, each with its unit

- **WHEN** the transcript contains `दस बजेदेखि एघार बजे`
- **THEN** the output contains `10 बजेदेखि 11 बजे`

### Requirement: Spoken digit runs and decimals are written as digits

A run of four or more single-digit words SHALL be replaced with the digits joined without
spaces, unless it counts up or down by one from its first word to its last, is one group of two or three words said again and again (`दुई तीन दुई तीन`), has `छ` as its
first word or right after it, or is followed by a unit, a counter or a span of time. A run made of a number (one number word or a valid compound), one decimal word
(दशमलव, पोइन्ट or point), and then either one or more single-digit words or one number
word from 10 to 99 SHALL be replaced with a decimal number written with a point. A run of
two or three single-digit words SHALL stay as words.

#### Scenario: A phone number

- **WHEN** the transcript contains `नौ आठ चार एक दुई तीन`
- **THEN** the output contains `984123`

#### Scenario: A phone number that may end in six

- **WHEN** the transcript contains `नौ आठ चार एक दुई छ`
- **THEN** it is unchanged

#### Scenario: The verb before a phone number

- **WHEN** the transcript is `मेरो नम्बर छ नौ आठ चार एक दुई तीन`
- **THEN** it is unchanged

#### Scenario: A decimal

- **WHEN** the transcript contains `तीन दशमलव पाँच`
- **THEN** the output contains `3.5`

#### Scenario: A decimal with a two-digit fraction

- **WHEN** the transcript contains `तीन दशमलव पच्चीस`
- **THEN** the output contains `3.25`

#### Scenario: Point

- **WHEN** the transcript contains `तीन पोइन्ट पाँच`, and again `छ point पाँच`
- **THEN** the outputs contain `3.5` and `6.5`

#### Scenario: A decimal before a multiplier

- **WHEN** the transcript contains `तीन दशमलव पाँच लाख`
- **THEN** it is unchanged

#### Scenario: Two digit words

- **WHEN** the transcript contains `दुई चार दिन`
- **THEN** it stays `दुई चार दिन`

#### Scenario: Counting

- **WHEN** the transcript is `दुई तीन दुई तीन जना गए`, `एक दुई चार पाँच जना`, `एक दुई तीन भन`, `एक दुई तीन चार पाँच`, `पाँच चार तीन दुई एक` or `एक दुई तीन एक दुई तीन`
- **THEN** it is unchanged

### Requirement: The verb छ is not read as six

The word `छ` without an ending SHALL count as the number six only when the next word is a
multiplier, a decimal word or one of the units of time (बजे, गते, मिनेट, सेकेन्ड, minute, second and
their plurals; with or without an ending), or when it is inside a digit run or the fraction
of a decimal and is not the last word of that run. It SHALL NOT count as six directly after `बाँकी`, `कति` or a word ending in एको, ेको, एका, ेका, एकी, ेकी, दै or ने, which take the verb. A compound number whose last word is `छ` without an ending SHALL stay as words. In every other position it SHALL NOT be part of a run and SHALL stay `छ`.

#### Scenario: After a compound

- **WHEN** the transcript is `मेरो तलब पचास हजार छ`
- **THEN** the output contains `50000 छ`

#### Scenario: After a decimal

- **WHEN** the transcript is `तापक्रम तीन दशमलव पाँच छ`
- **THEN** the output contains `3.5 छ`

#### Scenario: After two digit words

- **WHEN** the transcript contains `दुई चार छ`
- **THEN** it is unchanged

#### Scenario: After a label

- **WHEN** the transcript is `मसँग तिम्रो नम्बर छ`
- **THEN** it is unchanged

#### Scenario: After a participle, before a unit or multiplier

- **WHEN** the transcript contains `महँगो भएको छ रुपैयाँ कमजोर भयो`, or `काम बाँकी छ लाख कोसिस गरे पनि`
- **THEN** it is unchanged

#### Scenario: Before a unit that is not of time

- **WHEN** the transcript contains `भाउ कति छ किलोको`, `महँगो छ किलोको`, `भाउ पाँच सय छ किलोको` or `तलब पचास हजार छ रुपैयाँ बढेन`
- **THEN** it is unchanged

#### Scenario: Six o'clock

- **WHEN** the transcript contains `छ बजे`
- **THEN** the output contains `6 बजे`

#### Scenario: Six hundred

- **WHEN** the transcript contains `छ सय रुपैयाँ`
- **THEN** the output contains `600 रुपैयाँ`

#### Scenario: Six with an ending

- **WHEN** the transcript contains `दुई हजार छमा`
- **THEN** the output contains `2006मा`

### Requirement: Number and unit words may carry an ending

The engine SHALL recognise a number word, a multiplier or a unit word that is followed
directly, without a space, by one of मा, को, का, की, ले, लाई, बाट, सम्म, तिर, देखि, पछि, अघि or
भन्दा. A number word or multiplier with an ending SHALL end its run, and the digits SHALL
be written with the ending attached. Words that only look like that SHALL NOT count as
number words: नौका, and तिनको, तिनका, तिनकी, तिनले, तिनलाई and तिनबाट, which are the pronoun.

#### Scenario: A year with an ending

- **WHEN** the transcript contains `दुई हजार बयासीमा`
- **THEN** the output contains `2082मा`

#### Scenario: A multiplier with an ending

- **WHEN** the transcript contains `चार सयबाट`
- **THEN** the output contains `400बाट`

#### Scenario: A unit with an ending

- **WHEN** the transcript contains `पाँच बजेतिर`
- **THEN** the output contains `5 बजेतिर`

#### Scenario: A single number word with an ending

- **WHEN** the transcript contains `पाँचमा` with no unit or label beside it
- **THEN** it is unchanged

#### Scenario: A boat is not nine

- **WHEN** the transcript contains `पाँच सय नौका`
- **THEN** it is unchanged

### Requirement: Words that are not plain figures stay as words

The number rule SHALL NOT change ordinals, and SHALL NOT change any run that contains a
blocking word: साढे, डेढ, अढाई, सवा, पौने, डबल, ट्रिपल, हन्ड्रेड, थाउजेन्ड, or in Latin letters double, triple,
zero, one to nineteen, twenty, thirty, forty, fifty, sixty, seventy, eighty, ninety, hundred,
thousand, lakh or crore. A word
the table does not hold SHALL NOT be treated as a number word.

#### Scenario: Ordinal

- **WHEN** the transcript contains `पहिलो पटक`
- **THEN** it is unchanged

#### Scenario: Half past

- **WHEN** the transcript contains `साढे पाँच बजे`
- **THEN** it is unchanged

#### Scenario: Double

- **WHEN** the transcript contains `नौ आठ डबल चार एक दुई तीन`, and again with `double`
- **THEN** both are unchanged

#### Scenario: A digit said in English

- **WHEN** the transcript contains `नौ आठ zero चार एक दुई तीन`
- **THEN** it is unchanged

#### Scenario: English number words

- **WHEN** the transcript contains `twenty five percent` or `पाँच सय twenty five रुपैयाँ`
- **THEN** it is unchanged

### Requirement: The number-word table is reviewed and Nepali

`engine/data/nepali-number-words.tsv` SHALL be a project-authored file with its licence
in its header, compiled into the engine, holding the Nepali number words 0 to 99 with
their spelling variants, the multipliers (सय is 100), the decimal words, the blocking words,
the unit, label, counter, span, joining-word and endings lists, the words that follow the verb छ and the words that only look
like a number word with an ending. It SHALL hold Nepali forms and the Latin-letter words named in this spec
only, no Hindi forms. A form the model writes that is Hindi, or that could stand for two
numbers, SHALL be left out.

#### Scenario: Every value has a word

- **WHEN** the engine's tests run
- **THEN** they fail unless every value from 0 to 99 has at least one Nepali word and no word is listed twice, except देखि, which is both an ending and a joining word

#### Scenario: A recorded variant is accepted

- **WHEN** the transcript contains a compound whose last word is a spelling variant listed in the table
- **THEN** the output has the same digits as with the main spelling

#### Scenario: A Hindi form

- **WHEN** the transcript contains `उन्नाइस सौ नब्बे`
- **THEN** it is unchanged

### Requirement: The unchanged transcript is offered after any word change

Whenever either rule changed a word, the result's first candidate SHALL be the unchanged
transcript with the same spacing, so one action restores the whole phrase.

#### Scenario: Restore after digits

- **WHEN** `पाँच सय` became `500`
- **THEN** candidate 0 contains `पाँच सय` and choosing it puts the phrase back exactly as transcribed

#### Scenario: Restore after both rules

- **WHEN** one phrase had a loanword and a number changed
- **THEN** candidate 0 has both as the model wrote them

### Requirement: Text-only regression check

The repository SHALL have a check, `scripts/verify-dictated-text.sh`, that needs no audio,
no speech model and no voice library. It SHALL pass hand-written transcript cases
through the engine and compare each output with its expected text; SHALL require that a
committed file of ordinary Nepali sentences, in which number words are used as words,
comes out unchanged with both rules on in Nepali + EN mode; and SHALL run both rules
over the committed reference sentences of the voice accuracy set and fail when a word is
changed that the committed baseline does not list. CI SHALL run it for pull requests
that touch the engine or the check's own files.

#### Scenario: A case fails

- **WHEN** an output differs from its expected text
- **THEN** the check fails and shows the transcript, the expected text and the output

#### Scenario: An ordinary sentence is changed

- **WHEN** a rule changes any word of a sentence in the ordinary-sentences file
- **THEN** the check fails and shows the sentence and the word

#### Scenario: A list entry hits reference text

- **WHEN** a new loanword or unit entry changes a word in the reference sentences that the baseline does not list
- **THEN** the check fails and lists the sentence and the word

#### Scenario: Baseline update is deliberate

- **WHEN** the check is run with `--update`
- **THEN** the baseline of changed words is rewritten and the difference appears in the pull request

#### Scenario: Runs without the voice runtime

- **WHEN** the check runs on a machine with no model file and no Cactus file
- **THEN** it completes

