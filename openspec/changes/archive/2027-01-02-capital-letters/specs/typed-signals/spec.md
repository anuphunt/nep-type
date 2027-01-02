## ADDED Requirements

### Requirement: Nepali typed with Caps Lock is written in Nepali
In Nepali + EN, words all in capitals with only spaces between them SHALL be one **run**. When a run has a word that is plainly Nepali, every word of the run that is Nepali SHALL be written as its small letters are in that place. When it has none, every word of the run SHALL stay as typed, so a name, a shop or a headline is never half converted. A word with a small first letter and capitals after it SHALL count as part of a run.

A **well-known Nepali word** SHALL mean a reviewed word, not a common English one, that is an everyday word or is seen at least 20 times in the trusted list, or at least 100 times when an English list also has its letters (`mero`, and not `oncology`). These SHALL be **plainly Nepali**:

- a well-known Nepali word of four or more letters that is in the engine's fixed list of pronouns, question words and everyday sentence words, or is a verb form that ends a sentence (`MERO`, `KASTO`, `AAJA`, `CHHAINA`);
- a word of four or more letters that is a well-known Nepali word of three or more letters with a Nepali ending, and that the engine reads that way (`NEPALMA`, and not `SHARMA` or `JANAKI`);
- `KO`, `LE`, `LAI`, `HO` or `CHA` right after a well-known Nepali word of four or more letters (`ANUP KO`).

A name or a noun (`NEPAL`, `ANUP`, `GHAR`) SHALL NOT be plainly Nepali by itself.

In a run that has a plainly Nepali word, a word of two or three letters is Nepali when it is a well-known Nepali word, a Nepali ending, `HO`, `HAU`, or one of the surnames `RAI`, `OLI`, `JHA` and `SAH`. A longer word is Nepali when it is a well-known Nepali word, has a Nepali ending as above, or is no common English word and its first Nepali reading is natural, or its usual spelling as a loan, and is seen at least 5 times in the trusted list (`SURESH`). Units and the fixed list of short forms SHALL stay as typed.

A document SHALL be read whole. A keyboard session hands over each word before the next is typed, so there the words before the first plainly Nepali word SHALL stay as typed, and the words after it SHALL be written as in a document, whatever the person picked for the words before. A Nepali word that the person picks for letters in capitals, or that they taught the keyboard, SHALL count as plainly Nepali for the words after it. The capitals as typed SHALL stay a choice, and so SHALL the Nepali readings of a word that stays. Anything but spaces between two words SHALL end the run, and capitals that touch a letter outside ASCII (`ÉMERO`) SHALL stay as typed. All Nepali SHALL read words all in capitals as before, apart from a short form with an ending in capitals.

#### Scenario: A sentence
- **WHEN** the person types `MERO GHAR RAMRO CHHA`, `MERO NAAM ANUP HO` or `MERO NAAM ANUP DHAKAL HO` in Nepali + EN, in a document or word by word on a keyboard
- **THEN** the text is `मेरो घर राम्रो छ`, `मेरो नाम अनुप हो` or `मेरो नाम अनुप ढकाल हो`

#### Scenario: A name
- **WHEN** the person types `ANUP DHAKAL`, `SITA SHRESTHA`, `KIRAN GURUNG` or `MAYA RAI` in Nepali + EN, in a document or on a keyboard
- **THEN** the text stays as typed

#### Scenario: A company or a headline
- **WHEN** the person types `NEPAL RASTRA BANK`, `BREAKING NEWS FROM NEPAL`, `NEPAL IVF CENTER` or `POKHARA PET SHOP` in Nepali + EN, in a document or on a keyboard
- **THEN** the text stays as typed

#### Scenario: A name that starts with a plain word
- **WHEN** the person types `HAMRO PATRO` in Nepali + EN
- **THEN** the text is `हाम्रो पात्रो`

#### Scenario: One word
- **WHEN** the person types `NEPAL`, `ANUP` or `KATHMANDU` alone in Nepali + EN
- **THEN** the text stays as typed, and नेपाल, अनुप or काठमाडौं is the second choice

#### Scenario: One plain word
- **WHEN** the person types `MERO`, `NEPALMA` or `CHHAINA` alone in Nepali + EN
- **THEN** the first choice is मेरो, नेपालमा or छैन, and the capitals are a choice

#### Scenario: A name before the plain word
- **WHEN** the person types `ANUP GHAR GAYO` in Nepali + EN
- **THEN** a document gives `अनुप घर गयो`, and a keyboard gives `ANUP GHAR गयो`

#### Scenario: They
- **WHEN** the person types `UNIHARU CHHAN` in Nepali + EN, in a document or on a keyboard
- **THEN** the text is `उनीहरू छन्`

#### Scenario: Picking the Nepali name
- **WHEN** the person types `ANUP` on a keyboard in Nepali + EN, picks अनुप and types `DHAKAL`
- **THEN** the first choice is ढकाल

#### Scenario: Short forms stay
- **WHEN** the person types `NATO`, `FIFA`, `NASA`, `NEPSE`, `SEBON`, `SAARC`, `UNESCO`, `KTM`, `NEA`, `UML`, `PM`, `TV`, `OK` or `MA` alone in Nepali + EN
- **THEN** the text stays as typed

#### Scenario: English and short forms in a Nepali sentence
- **WHEN** the person types `MERO OFFICE MA CHHA`, `MERO KTM` or `MERO ATM HARAYO` in Nepali + EN, in a document or on a keyboard
- **THEN** the text is `मेरो OFFICE मा छ`, `मेरो KTM` or `मेरो ATM हरायो`

#### Scenario: A long run
- **WHEN** the person types `MERO GHAR MA KO CHA RA HO` in Nepali + EN
- **THEN** the text is the same in a document and on a keyboard

#### Scenario: English in capitals
- **WHEN** the person types `I AM GOING HOME`, `ONCOLOGY DEPARTMENT`, `AQUA PARK` or `SALE OPEN NOW` in Nepali + EN
- **THEN** the text stays as typed

#### Scenario: A new sentence
- **WHEN** a keyboard session has committed `MERO!` or `MERO,` and the person types `GHAR`
- **THEN** the first choice is `GHAR`

## MODIFIED Requirements

### Requirement: A capital inside a word names its letter
In both Nepali modes, the engine SHALL read a capital after the first letter of a word that starts in lower case as the letter it stands for: `T` ट, `Th` ठ, `D` ड, `Dh` ढ, `N` ण, `S` and `Sh` ष, `R` ऋ, `A` आ, `I` ई, `U` ऊ, `K` ख, `G` घ, `J` झ, `B` भ, `P` फ and `C` छ. An `h` or `H` after a capital SHALL belong to its letter (`TH` ठ, `SH` ष, `Bh` भ, `Ch` छ). `GY` and `Gy` SHALL be read as ज्ञ, `M` as `m`, ं or ँ, and `H` after a vowel as `h` or ः. `R` before a consonant SHALL be read as ऋ with no vowel typed. A word SHALL count as common for a spelling with these capitals when it is common for the letters they stand for (`sukha` for `suKa`, `angreji` for `aMgrejI`), or is common with its ः left out. Any other capital SHALL name no letter, and no word agrees with it. Suggestions that agree with every capital SHALL go before those that do not. Among those that agree, the first that is a common Nepali word SHALL go first, and the rest SHALL keep their order. If none is common, all SHALL keep their order. When no suggestion agrees and every capital is `T`, `D` or `N`, the engine SHALL offer first the likeliest reading with the named letters put in. When a capital is any other letter, the word SHALL be read as Nepali only if a common Nepali word agrees. The letters as typed SHALL stay a choice.

#### Scenario: The reported word
- **WHEN** the person types `gaNe` in either Nepali mode
- **THEN** the first choice is गणे, and गने and `gaNe` are among the choices

#### Scenario: A listed word that agrees goes first
- **WHEN** the person types `puraNa`, `guNa`, `paTi`, `saTTa`, `gaDa`, `paTan` or `khaNDa`
- **THEN** the first choice is पुराण, गुण, पाटी, सट्टा, गाडा, पाटन or खण्ड

#### Scenario: Words that were already right
- **WHEN** the person types `miTho` or `kaThmanDu` in either Nepali mode
- **THEN** the first choice is मिठो or काठमाडौं, as before

#### Scenario: Words that had no suggestions
- **WHEN** the person types `guN`, `noT`, `roD`, `laDain`, `koTe` or `gaNeko`
- **THEN** the first choice is गुण, नोट, रोड, लडाइँ, कोटे or गणेको

#### Scenario: Other capitals
- **WHEN** the person types `nepAl`, `lAgi`, `bhaSha`, `raShtra`, `kRishna` or `saMsAr`
- **THEN** the first choice is नेपाल, लागि, भाषा, राष्ट्र, कृष्ण or संसार

#### Scenario: In a sentence
- **WHEN** the person types `yo guNa ho` in either Nepali mode
- **THEN** the text is `यो गुण हो`

#### Scenario: The same letters without capitals
- **WHEN** the person types `gane`, `guna`, `pati` or `gada`
- **THEN** the first choice is the same as before this change

#### Scenario: Breathy letters
- **WHEN** the person types `suKa`, `muKh`, `baGh`, `saPha`, `maJi`, `maCha`, `maCHa` or `paCHi` in either Nepali mode
- **THEN** the first choice is सुख, मुख, बाघ, सफा, माझी, माछा, माछा or पछि

#### Scenario: ऋ, nasal marks and visarga
- **WHEN** the person types `kRpA`, `pRthvI`, `aMgrejI`, `priyaMka`, `siMha` or `duHkha` in either Nepali mode
- **THEN** the first choice is कृपा, पृथ्वी, अंग्रेजी, प्रियंका, सिंह or दुःख

#### Scenario: GY
- **WHEN** the person types `viGYAn` or `viGyan` in either Nepali mode
- **THEN** the first choice is विज्ञान

### Requirement: A capital first letter says nothing
The engine SHALL NOT read a capital first letter as a named letter by itself, because phones and sentence starts write it. A word with a capital first letter and a named capital after it SHALL be read by the capitals after the first, and among suggestions that agree with those, one that also agrees with the first SHALL go first. Only `T`, `D` and `N` SHALL be read this way, and a word whose parts at each capital are all English words SHALL have the same choices as before. These rules SHALL order only the Nepali choices: a word that stays in Roman letters in Nepali + EN SHALL still stay so. When the first letter is a capital `T` or `D` and no other letter is a capital, the first Nepali choice SHALL stay first, and the first choice that is in the trusted list, is read naturally from the letters and starts with the letter the capital names SHALL come right after it. This SHALL apply to words of three or more letters. A word all in capitals SHALL be read as its own requirement says.

#### Scenario: Sentence start
- **WHEN** the person types `Dar`, `Mero`, `Timi` or `Nepal`
- **THEN** the first Nepali choice is the same as for the small letters

#### Scenario: Capital first and inside
- **WHEN** the person types `GaNe` or `DaDa`
- **THEN** the first Nepali choice is गणे, or for `DaDa` डाडा or डाँडा

#### Scenario: English names
- **WHEN** the person types `YouTube` or `LinkedIn` in All Nepali
- **THEN** the text is `युट्युब` or `लिंक्डइन`, as before

#### Scenario: Names in Nepali + EN
- **WHEN** the person types `TikTok` or `McDonald` in Nepali + EN
- **THEN** the text stays as typed

#### Scenario: The capital moves a word up
- **WHEN** the person types `Tal` or `Dar` in either Nepali mode
- **THEN** the first two Nepali choices are तल and टल, or दर and डर

### Requirement: Names and code with capitals stay as typed
For a word that starts with a small letter and has a capital inside, the engine SHALL use the first of these that applies:

1. `pH`, `mAh`, `kPa`, `pKa` and `naCl` stay as typed, and so does a word that ends in `able` or `ible`.
2. A word that starts with `i` or `e` and then a capital is Nepali only when that capital and every other are `T`, `D` or `N` and a common Nepali word agrees. Otherwise it stays as typed.
3. A word of four or more letters whose letters after the first are all capitals is read as a word all in capitals when its small letters are a well-known Nepali word. Otherwise it stays as typed.
4. A word that a common Nepali word agrees with is Nepali. So is a word that does not end in two or more capitals and whose capitals are all `T`, `D` or `N`, when its letters without capitals are a reviewed word or read naturally as a known Nepali word, however rare (`anauTha`, `karaNaharuko`).
5. A word stays as typed when its parts are all English words, when one part is an English word and every other is an English word or a sure Nepali word of four or more letters, when one part is an English word and the last is a single capital other than `T`, `D` or `N` (`minY`), when its last part is `X`, `Y`, `Z` or `Id`, when each part has three or more letters, or when its first part is `x` or has two or more letters and none of `a`, `e`, `i`, `o`, `u`. For English words, a run of capitals is one part (`chat`, `AI`), and a part has two or more letters.
6. A word whose small letters are a sure Nepali word is Nepali, and its capitals are a slip: its choices are those of the small letters.
7. A word that ends in two or more capitals, or has a capital that names no letter, stays as typed.
8. A word whose capitals are all `T`, `D` or `N` is Nepali. Any other word stays as typed.

A **sure Nepali word** SHALL mean a reviewed or common Nepali word whose letters are not an English word.

A word that stays as typed SHALL still take a Nepali ending as the requirement for short forms and names says.

#### Scenario: Names and code
- **WHEN** the person types `iPhone`, `iPad`, `iTunes`, `eSewa`, `eTicket`, `macOS`, `getData`, `userName`, `onTap`, `toDo`, `myTeam`, `openAI`, `sitaRam`, `anupDhakal`, `getFile`, `dataTable`, `findSchema`, `dbName` or `jsData` in either Nepali mode
- **THEN** the text stays as typed

#### Scenario: Units and science
- **WHEN** the person types `mAh`, `pH`, `kPa`, `pKa`, `mRNA` or `tRNA`
- **THEN** the text stays as typed

#### Scenario: Nepali before English parts
- **WHEN** the person types `paTan`, whose parts are both English words
- **THEN** the first choice is पाटन

#### Scenario: A Nepali word starting with i
- **WHEN** the person types `iTa`
- **THEN** इँटा or इटा is the first choice

#### Scenario: Capitals at the end
- **WHEN** the person types `tapAI`, `timIlAI` or `gharmA` in either Nepali mode
- **THEN** the first choice is तपाईं, तिमीलाई or घरमा

#### Scenario: A slip of Shift
- **WHEN** the person types `saBai`, `ramRO` or `ramrO` in either Nepali mode
- **THEN** the first choice is the same as the first Nepali choice for `sabai`, `ramro` or `ramro`, and the letters as typed are a choice

#### Scenario: Caps Lock with Shift
- **WHEN** the person types `mERO`, `gHAR` or `nEPAL` in either Nepali mode
- **THEN** the first choice is मेरो, घर or नेपाल

#### Scenario: Names with the new letters
- **WHEN** the person types `getKey`, `userCount`, `myBook`, `webPage`, `gitHub`, `toJson`, `onClick`, `payPal`, `userID`, `chatAI`, `minY`, `endY`, `maxY`, `mailE`, `gaId`, `eSIM`, `iOS`, `isNepali`, `onNepaliDigits` or `getDrawable` in either Nepali mode
- **THEN** the text stays as typed

### Requirement: An unfinished word with capitals has suggestions
While a word with a named capital is unfinished and the rules above read it as Nepali, the engine SHALL offer Nepali choices and completions as it does for the same letters in lower case, with completions that disagree with a capital left out when any agrees. A word that rule 7 or 8 keeps as typed SHALL keep its Roman letters as the first choice and SHALL be offered only the completions that agree with its capitals. A word that rule 1, 2, 3 or 5 keeps as typed SHALL be offered no completions.

#### Scenario: Typing काठमाडौं
- **WHEN** the person has typed `kaThm` in All Nepali
- **THEN** the first choice is in Nepali letters and the completions include काठमाडौँ or काठमाडौं

#### Scenario: Typing नेपाल
- **WHEN** the person has typed `nepA` in All Nepali
- **THEN** the first choice is `nepA` and the completions include नेपाल

#### Scenario: Names have no completions
- **WHEN** the person types `sitaRam` or `mAh`
- **THEN** there are no completions

#### Scenario: Typing तपाईं
- **WHEN** the person has typed `tapA` in All Nepali
- **THEN** the completions or choices include तपाईं

### Requirement: A short form or name keeps its letters before a Nepali ending
In both Nepali modes, two or more capitals followed by a Nepali ending in lower case SHALL be written with the capitals kept and the ending in Nepali. A name that stays as typed, or an English name with a capital inside, followed by an ending of two or more letters SHALL be written the same way, unless the letters from its last capital are an English word (`getFile`, `dataTable`) or the word ends in `able` or `ible` (`getDrawable`). When the capitals are one vowel typed twice, as in `AAma`, the word SHALL be read in lower case instead. A short form in the engine's fixed list (`SHORT_FORMS` in `signals.rs`, which leaves out `US`, `UN` and `UNI` because उस, उन and उनी take the same endings) followed by a Nepali ending in capitals SHALL be written the same way, unless the whole word in small letters is a reviewed Nepali word or an English word. A short form of two letters SHALL NOT be split from a word that reads naturally as a known Nepali word, and `TU`, `KU` and `CS` SHALL NOT be split at all (`TUKI` टुकी). In All Nepali, a short form with a usual Nepali spelling SHALL take it, the one it has alone (`NATOKO` नाटोको). The former suggestions and the letters as typed SHALL stay choices.

#### Scenario: Short forms
- **WHEN** the person types `ATMma paisa chaina`, `USAma`, `TVma`, `IDko`, `USko`, `UNko` or `PDFharu` in Nepali + EN
- **THEN** the text is `ATMमा पैसा छैन`, `USAमा`, `TVमा`, `IDको`, `USको`, `UNको` or `PDFहरू`

#### Scenario: Names
- **WHEN** the person types `iPhoneko`, `eSewabata` or `WhatsAppma` in Nepali + EN
- **THEN** the text is `iPhoneको`, `eSewaबाट` or `WhatsAppमा`

#### Scenario: A slip of the shift key
- **WHEN** the person types `AAma`
- **THEN** the first choice is आमा

#### Scenario: The ending in capitals
- **WHEN** the person types `TVMA`, `USAMA` or `ATMBATA` in Nepali + EN
- **THEN** the text is `TVमा`, `USAमा` or `ATMबाट`

#### Scenario: Words that look like a short form and an ending
- **WHEN** the person types `IDLE`, `USMA` or `UNKI` in Nepali + EN
- **THEN** the text stays as typed
