## MODIFIED Requirements

### Requirement: Names and code with capitals stay as typed
A word that My words matches SHALL be written as saved, and the rules below SHALL NOT apply to it. For any other word that starts with a small letter and has a capital inside, the engine SHALL use the first of these that applies:

1. A word that ends in two or more capitals, and `pH` and `mAh`, stay as typed.
2. A word that starts with `i` or `e` and then a capital is Nepali only when that capital and every other are `T`, `D` or `N` and a common Nepali word agrees. Otherwise it stays as typed.
3. A word that a common Nepali word agrees with is Nepali. So is a word whose capitals are all `T`, `D` or `N` when its letters without capitals are a reviewed word or read naturally as a known Nepali word, however rare (`anauTha`, `karaNaharuko`).
4. A word stays as typed when it has a capital that names no letter, when its parts at each capital are all English words, when each part has three or more letters, or when its first part is `x` or has two or more letters and none of `a`, `e`, `i`, `o`, `u`.
5. A word whose capitals are all `T`, `D` or `N` is Nepali. Any other word stays as typed.

A word that stays as typed SHALL still take a Nepali ending as the requirement for short forms and names says.

#### Scenario: Names and code
- **WHEN** the person types `iPhone`, `iPad`, `iTunes`, `eSewa`, `eTicket`, `macOS`, `getData`, `userName`, `onTap`, `toDo`, `myTeam`, `openAI`, `sitaRam`, `anupDhakal`, `getFile`, `dataTable`, `findSchema`, `dbName` or `jsData` in either Nepali mode
- **THEN** the text stays as typed

#### Scenario: Units and science
- **WHEN** the person types `mAh`, `pH`, `mRNA` or `tRNA`
- **THEN** the text stays as typed

#### Scenario: Nepali before English parts
- **WHEN** the person types `paTan`, whose parts are both English words
- **THEN** the first choice is पाटन

#### Scenario: A Nepali word starting with i
- **WHEN** the person types `iTa`
- **THEN** इँटा or इटा is the first choice

#### Scenario: A name the person saved
- **WHEN** My words has `esewa` → इसेवा and the person types `eSewa` in either Nepali mode
- **THEN** the first choice is इसेवा, and `eSewa` is among the others
