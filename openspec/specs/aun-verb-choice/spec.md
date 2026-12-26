# aun-verb-choice Specification

## Purpose
Defines how the shared engine uses the sentence to write a Roman word in `-aun`: "let us" (गरौँ, बनाऔँ) in a finished हामी or अब sentence, "to do" (गराउन) before a verb that needs it, and हामी हौँ, while the word typed alone and the person's own choice stay as they are.

## Requirements
### Requirement: haun after हामी is हौँ
In Nepali + EN and in All Nepali, the engine SHALL write `haun` as हौँ when the subject of its sentence is हामी, including with other words between them, and in `hami ko haun`. This SHALL hold in a document and in a keyboard session that still has हामी in its context.

#### Scenario: Right after the subject
- **WHEN** the person types `hami haun` in either Nepali mode
- **THEN** the text is `हामी हौँ`

#### Scenario: With words between
- **WHEN** the person types `hami nepali haun` or `hami sabai nepali haun` in either Nepali mode
- **THEN** the text is `हामी नेपाली हौँ` or `हामी सबै नेपाली हौँ`

#### Scenario: With someone else
- **WHEN** the person types `hami ra timi sathi haun` in either Nepali mode
- **THEN** the text is `हामी र तिमी साथी हौँ`

#### Scenario: Who are we
- **WHEN** the person types `hami ko haun` in either Nepali mode
- **THEN** the text is `हामी को हौँ`

#### Scenario: On a keyboard
- **WHEN** a keyboard session has committed `hami` and `nepali` and the person types `haun`
- **THEN** the first choice is हौँ

#### Scenario: No हामी
- **WHEN** the person types `haun`, `timi haun` or `ma haun`
- **THEN** the first choice for `haun` is the same as before this change

### Requirement: A finished हामी or अब sentence takes "let us"
In both Nepali modes, the engine SHALL write a verb in `-aun` as its "let us" form when all of these hold:

- the verb ends the sentence: a sentence mark, a line break or the end of the document follows, with at most one of the particles `na`, `hai` or `la` in between. Emoji after the verb are passed over. A comma or a digit does not end the sentence. Two or more dots in a row are not a sentence mark and do not end it;
- the subject of the sentence is हामी, or the sentence has `aba` before the verb and names no other subject;
- no finished verb, such as आयौँ, हौँ, जाउँला, गएनौँ, छ, भयो, पर्‍यो or होला, comes between that हामी or `aba` and the verb, unless `aba`, or a joining word such as `ra` or `ani` right after it, follows it. A `ra` between two nouns does not count. An earlier "let us" such as जाऔँ is not a finished verb. A verb before `pachhi`, `pani` or `bhane` is not finished, and words that only look alike, such as यो, त्यो, भरे and बजे, are not verbs. Neither is छ as the number six, before a word such as बजे, जना or दिन;
- no word ending in लाई comes before the verb in the sentence, unless the verb is गर्नु or भेट्नु and the word is not मलाई or हामीलाई;
- no earlier verb in `-aun` in the same clause is written -आउन, so two joined verbs keep the same form;
- the sentence before the verb holds no letters already in Devanagari.

The form SHALL be one of the word's choices, picked by verb:

- the consonant-stem verb's (गरौँ, सुनौँ) when that verb is at least twice as common as the -ाउनु verb with the same Roman spelling, and is not one of what happens to a thing or an animal: मिल्नु, घट्नु, डुब्नु, फुट्नु, टुट्नु, खस्नु, ढल्नु, दुख्नु, चर्नु, उड्नु, पच्नु, पाक्नु, घुल्नु, चुक्नु or पर्नु, also with न- (not) before it;
- otherwise the -ाउनु verb's own -ाऔँ form (बनाऔँ, मिलाऔँ, पठाऔँ), when the word is now written as that verb's -ाउन form. Where it is not one of the word's choices (`pachaun`, `dhalaun`), the word stays as before this change.

`chadhaun`, `bhagaun`, `lukaun`, `dekhaun` and `bujhaun` SHALL take -ाऔँ, although the short verb can be meant.

`badhaun`, `chalaun`, `uthaun` and `pugaun` SHALL stay as before this change, since either verb can be meant. So SHALL a word already written as "let us" (चुनौँ), words such as गाउँ, ठाउँ, खाउँ, आउन and पाउन, and anything typed `-aaun`.

#### Scenario: After हामी
- **WHEN** the document is `hami garaun`, `hami milera kaam garaun` or `hami sunaun`
- **THEN** the text is `हामी गरौँ`, `हामी मिलेर काम गरौँ` or `हामी सुनौँ`

#### Scenario: After अब
- **WHEN** the document is `aba garaun` or `aba kaam garaun`
- **THEN** the text is `अब गरौँ` or `अब काम गरौँ`

#### Scenario: With a particle
- **WHEN** the document is `hami garaun na` or `hami garaun hai`
- **THEN** `garaun` is written गरौँ

#### Scenario: The sentence goes on
- **WHEN** the document is `hami garaun parchha`, `hami sunaun chahanchhau` or `hami padhaun ra sikaun chahanchhau`
- **THEN** the verbs in `-aun` are written गराउन, सुनाउन, and पढाउन and सिकाउन, as before this change

#### Scenario: A pause
- **WHEN** the document is `hami garaun... parchha` or `hami garaun...`
- **THEN** `garaun` is written गराउन, as before this change

#### Scenario: The sentence already has its verb
- **WHEN** the document is `hami aayau kaam garaun` or `hami gayau kapal milaun`
- **THEN** the text is `हामी आयौँ काम गराउन` or `हामी गयौँ कपाल मिलाउन`, as before this change

#### Scenario: Other finished verbs
- **WHEN** the document is `hami aayeka hau kaam garaun`, `hami jaula kapal milaun`, `hami gayenau kaam garaun` or `aba samaya bhayo kaam garaun`
- **THEN** the last word is गराउन, मिलाउन, गराउन or गराउन, as before this change

#### Scenario: A finished verb about a thing
- **WHEN** the document is `aba garo paryo kaam garaun`, `aba sajilo hola kaam garaun` or `aba time milena kaam garaun`
- **THEN** `garaun` is written गराउन, as before this change

#### Scenario: Words that only look like a finished verb
- **WHEN** the document is `hami yo kaam garaun`, `aba tyo geet sunaun`, `hami bhare bhetaun` or `hami 5 baje bhetaun`
- **THEN** the last word is गरौँ, सुनौँ, भेटौँ or भेटौँ

#### Scenario: Six, not a verb
- **WHEN** the document is `aba chha baje bhetaun` or `hami chha jana bhetaun`
- **THEN** the text is `अब छ बजे भेटौँ` or `हामी छ जना भेटौँ`

#### Scenario: A condition
- **WHEN** the document is `aba bida chha bhane garaun`
- **THEN** the text is `अब बिदा छ भने गरौँ`

#### Scenario: A new clause after that verb
- **WHEN** the document is `hami aayau aba kaam garaun`
- **THEN** the text is `हामी आयौँ अब काम गरौँ`

#### Scenario: Someone is the object
- **WHEN** the document is `hami bachchalai padhaun` or `hami sathilai bolaun`
- **THEN** the verb is written पढाउन or बोलाउन, as before this change

#### Scenario: A verb that takes लाई itself
- **WHEN** the document is `hami uslai bhetaun` or `hami uslai maddat garaun`
- **THEN** the text is `हामी उसलाई भेटौँ` or `हामी उसलाई मद्दत गरौँ`

#### Scenario: We are the object
- **WHEN** the document is `aba malai kaam garaun` or `aba hamilai kaam garaun`
- **THEN** `garaun` is written गराउन, as before this change

#### Scenario: Another subject
- **WHEN** the document is `aba ma garaun` or `hamilai padhaun`
- **THEN** the verb is written गराउन or पढाउन, as before this change

#### Scenario: The verb in -ाउनु is meant
- **WHEN** the document is `hami ghar banaun`, `hami kharcha ghataun`, `aba dashain manaun` or `aba pathaun`
- **THEN** the verb is written बनाऔँ, घटाऔँ, मनाऔँ or पठाऔँ

#### Scenario: The short verb takes no object
- **WHEN** the document is `aba changa udaun`, `hami khana chapaun`, `hami khana pachaun` or `aba chhat dhalaun`
- **THEN** the verb is written उडाऔँ or चपाऔँ, or stays पचाउन or ढलाउन

#### Scenario: After an earlier "let us"
- **WHEN** the document is `hami jaun kapal milaun` or `hami jaun kaam garaun`
- **THEN** the text is `हामी जाऔँ कपाल मिलाऔँ` or `हामी जाऔँ काम गरौँ`

#### Scenario: Either verb can be meant
- **WHEN** the document is `aba badhaun`, `aba chalaun`, `aba uthaun` or `aba pugaun`
- **THEN** the verb is written बढाउन, चलाउन, उठाउन or पुगाउन, as before this change

#### Scenario: Already "let us"
- **WHEN** the document is `hami chunaun` or `aba saraun`
- **THEN** the verb is written चुनौँ or सारौँ, as before this change

#### Scenario: Joined words
- **WHEN** the document is `hami padhaun ra sikaun` or `hami gayau kapal ra daari milaun`
- **THEN** the verbs in `-aun` are written पढाउन and सिकाउन, and मिलाउन, as before this change

#### Scenario: An emoji after the verb
- **WHEN** the document is `hami garaun 🙏`
- **THEN** the text is `हामी गरौँ 🙏`

#### Scenario: Devanagari already in the text
- **WHEN** the document is `aba मैले kaam garaun`
- **THEN** the text is `अब मैले काम गराउन`, as before this change

#### Scenario: Not a consonant-stem verb
- **WHEN** the document is `hami gaun`, `hami tyo thaun`, `aba khaun`, `aba paun` or `aba hami garaaun`
- **THEN** the last word is गाउँ, ठाउँ, खाउँ, पाउन or गराउन, as before this change

### Requirement: A keyboard does not guess that the sentence is finished
In a keyboard session, where a word is committed before the next one is typed, the engine SHALL treat the word being typed as the end of the sentence only when a sentence mark is part of what is being typed; two or more dots in a row are not one. Otherwise the first choice SHALL be the same as before this change, and the "let us" form SHALL stay among the first two choices for `garaun`, `sunaun` and `padhaun`.

#### Scenario: No mark yet
- **WHEN** a keyboard session has committed `hami` and the person types `garaun`
- **THEN** the first choice is गराउन and the second is गरौँ

#### Scenario: With a mark
- **WHEN** a keyboard session has committed `hami` and the person types `garaun?`
- **THEN** the first choice is `गरौँ?`

#### Scenario: With repeated dots
- **WHEN** a keyboard session has committed `hami` and the person types `garaun...`
- **THEN** the first choice is `गराउन...`, as before this change

### Requirement: "To do" comes before a verb that needs it
In a document in either Nepali mode, the engine SHALL write a verb in `-aun` as its -ाउन form, instead of a "let us" form, when the next word is a form of पर्नु, सक्नु, लाग्नु, थाल्नु, खोज्नु or चाहनु, or is मन followed by a form of लाग्नु or पर्नु or by छ, छैन, थियो or थिएन. Longer forms of the six count too, such as सक्नुहुन्छ, खोज्दा, पर्नेछ and लागिरहेको, but not पर्दा before a postposition (the curtain). Only spaces may stand between them. The -ाउन form is the first of the word's choices with the same consonants as the "let us" form and no ा that form lacks. Without one the word stays as before this change. When the word before is the same Roman word, the engine SHALL leave both as before this change.

#### Scenario: Before पर्छ and सक्छ
- **WHEN** the document is `basaun parchha` or `basaun sakchha`
- **THEN** the text is `बसाउन पर्छ` or `बसाउन सक्छ`

#### Scenario: Longer forms
- **WHEN** the document is `basaun saknuhunchha`, `basaun khojda`, `basaun parnechha` or `basaun lagiraheko`
- **THEN** `basaun` is written बसाउन

#### Scenario: The form comes from the choices
- **WHEN** the document is `kapal kataun parchha` or `falaun parchha`
- **THEN** the verb is written कटाउन or फलाउन

#### Scenario: No such form
- **WHEN** the document is `dashain namanaun parchha`
- **THEN** `namanaun` is written नमानौँ, as before this change

#### Scenario: Before मन
- **WHEN** the document is `bachchalai khelaun man lagyo`, `bachchalai khelaun man parchha` or `bachchalai khelaun man chha`
- **THEN** the text is `बच्चालाई खेलाउन मन लाग्यो`, `बच्चालाई खेलाउन मन पर्छ` or `बच्चालाई खेलाउन मन छ`

#### Scenario: The repeated "feel like" form
- **WHEN** the document is `khelaun khelaun lagyo` or `basaun basaun lagne`
- **THEN** the text is `खेलौँ खेलौँ लाग्यो` or `बसौँ बसौँ लाग्ने`, as before this change

#### Scenario: Inside a हामी sentence
- **WHEN** the document is `hami basaun khojchhau`
- **THEN** `basaun` is written बसाउन

#### Scenario: Another word that only looks alike
- **WHEN** the document is `aba basaun pariwar sanga`
- **THEN** `basaun` is written बसौँ, because परिवार is not a form of पर्नु

#### Scenario: Not a "let us" form
- **WHEN** `gaun`, `thaun` or `sataun` comes before `parchha`
- **THEN** the word is गाउँ, ठाउँ or सातौँ, as before this change

### Requirement: Every form stays a choice, and the person's choice wins
When the sentence changes the first choice, the engine SHALL keep the word it replaced and the typed Roman letters among the choices. A word the person picked, or one learned from their picks, SHALL be used instead of the sentence's choice.

#### Scenario: The replaced word
- **WHEN** the document is `hami garaun`
- **THEN** the choices for `garaun` start with गरौँ, then गराउन, and include `garaun`

#### Scenario: A picked word
- **WHEN** the person picks गराउन for `garaun` in `hami garaun`
- **THEN** the text is `हामी गराउन`

#### Scenario: A learned word
- **WHEN** a keyboard session has learned गराउन for `garaun`, has committed `hami`, and the person types `garaun?`
- **THEN** the first choice is `गराउन?`

### Requirement: The word alone is not changed
The engine SHALL give the same choices in the same order as before this change for a word in `-aun` typed alone, and SHALL change nothing in English mode or for words typed as literals.

#### Scenario: Alone
- **WHEN** the person types only `garaun`, `sunaun`, `basaun`, `banaun`, `milaun`, `lagaun` or `aaun`
- **THEN** the choices and their order are the same as before this change

#### Scenario: English and literals
- **WHEN** the document is `hami garaun` in English mode, or has `garaun` in backticks in a Nepali mode
- **THEN** `garaun` stays in Roman letters
