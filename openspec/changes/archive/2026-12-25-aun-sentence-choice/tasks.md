## 1. Before starting

- [x] 1.1 Confirm pull request 371 is merged, and branch from `main`
- [x] 1.2 Save the choices for the words and sentences the spec says must not change, to compare with at the end

## 2. Engine

- [x] 2.1 In `engine/src/verb_forms.rs`, add functions that pick a word's "let us" form and its -ाउन form from its choices, by how common each verb is, reusing `verbs`
- [x] 2.2 In `engine/src/core.rs`, write `haun` as हौँ when `subject` is हामी, or when `hami ko` comes right before it
- [x] 2.3 Add the rule that puts -ाउन before a form of पर्नु, सक्नु, लाग्नु, थाल्नु, खोज्नु or चाहनु, and before मन with a form of लाग्नु or पर्नु or with छ, छैन, थियो or थिएन; skip it when the previous word is the same Roman word
- [x] 2.4 Add the internal variant of `context` that is told whether the text's end is the sentence's end; keep the public `context` as it is
- [x] 2.5 Add the "let us" rule for हामी and अब, with the limit of 2 as a named constant, and the -ाऔँ form where the -ाउनु verb is meant (see the design); skip it when a finished verb stands between हामी, अब or a joiner and the verb, using a new helper (see the design) and leaving `ends_like_verb` alone; skip it after a लाई word unless the verb is गर्नु or भेट्नु and the word is not मलाई or हामीलाई; skip it after an -aun verb still written -आउन, and where the sentence holds Devanagari; do not count repeated dots as the end
- [x] 2.6 Have `Session::candidates` pass "not finished" unless the typed suffix has a sentence mark (repeated dots are not one)

## 3. Tests

Engine tests in `engine/tests/suite/`, each in modes 0 and 2 where the spec says both.

- [x] 3.1 `haun` is हौँ after हामी, with and without words between, in `hami ra timi sathi haun` and `hami ko haun`, and unchanged without हामी
- [x] 3.2 `haun` is हौँ first in a `Session` with हामी in its context
- [x] 3.3 "Let us" at the end of a हामी or अब sentence, including before a mark, an emoji or a Windows line break and before `na` and `hai`, but not before a comma or a digit, and after look-alikes of a verb (`hami yo kaam garaun`, `aba tyo geet sunaun`, `hami bhare bhetaun`, `hami 5 baje bhetaun`, and छ as six in `aba chha baje bhetaun` and `hami chha jana bhetaun`) and `aba bida chha bhane garaun`
- [x] 3.4 -आउन kept when the sentence goes on, including after `ra` and after `...`, with another subject, and after a finished verb (`hami aayau kaam garaun`, `hami gayau kapal milaun`, `hami aayeka hau kaam garaun`, `hami jaula kapal milaun`, `hami gayenau kaam garaun`, `aba samaya bhayo kaam garaun`, `aba garo paryo kaam garaun`, `aba sajilo hola kaam garaun`, `aba time milena kaam garaun`, `aba aama aaunubhayo kaam garaun`, `aba baaki rahena kaam garaun`), after a `ra` between nouns, in `hami padhaun ra sikaun` and with Devanagari in the sentence; गरौँ in `hami aayau aba kaam garaun`
- [x] 3.5 -ाऔँ for `banaun`, `lagaun`, `manaun`, `pathaun` and `ghataun`, and after an earlier "let us" (`hami jaun kapal milaun`); `badhaun`, `chalaun`, `uthaun`, `pugaun`, `chunaun` and `saraun` unchanged; उडाऔँ and चपाऔँ, and `pachaun` and `dhalaun` unchanged
- [x] 3.6 After a लाई word: `padhaun` and `bolaun` unchanged, `bhetaun` and `garaun` "let us", but `garaun` unchanged after मलाई and हामीलाई
- [x] 3.7 गाउँ, ठाउँ, खाउँ, पाउन and `garaaun` unchanged in हामी and अब sentences
- [x] 3.8 -आउन before each of the six verbs and before मन with लाग्यो, पर्छ and छ; longer forms (सक्नुहुन्छ, खोज्दा, पर्नेछ, लागिरहेको); कटाउन and फलाउन from the choices, and `namanaun` unchanged; `khelaun khelaun lagyo` and `basaun basaun lagne` unchanged; not before परिवार, पर्वत or पर्दा the curtain; गाउँ, ठाउँ and सातौँ unchanged
- [x] 3.9 A `Session` with `hami` gives गराउन then गरौँ for `garaun`, `गराउन...` first for `garaun...`, and `गरौँ?` first for `garaun?`
- [x] 3.10 The replaced word and the Roman letters stay choices, and a picked or learned word wins
- [x] 3.11 The words typed alone, `milaun` among them, keep their choices and order; English mode and literals unchanged

## 4. Checks

- [x] 4.1 `cargo test --locked --release --manifest-path engine/Cargo.toml` passes
- [x] 4.2 `bash scripts/verify-accuracy.sh` passes with no broken cases and the baseline unchanged; if a case changes, record it in the pull request
- [x] 4.3 `npm --prefix landing-page test` passes
- [x] 4.4 Compare with the choices saved in 1.2 and explain every difference

## 5. Manual checks

- [ ] 5.1 Manual: a Nepali reader confirms the example sentences in the spec
- [ ] 5.2 Manual: on a phone, type `hami garaun parchha` and `hami haun` and confirm हामी गराउन पर्छ and हामी हौँ
