//! The polite past typed the way it is said (issue 128): lekhnubhako is लेख्नुभएको, with
//! -nubhaka for -नुभएका and -nubhaki for -नुभएकी.
use neptype_engine::core;

const VERBS: [(&str, &str); 24] = [
    ("garnu", "गर्नु"),
    ("hunu", "हुनु"),
    ("bhannu", "भन्नु"),
    ("aaunu", "आउनु"),
    ("jaanu", "जानु"),
    ("janu", "जानु"),
    ("basnu", "बस्नु"),
    ("lekhnu", "लेख्नु"),
    ("rakhnu", "राख्नु"),
    ("dekhnu", "देख्नु"),
    ("dinu", "दिनु"),
    ("linu", "लिनु"),
    ("khanu", "खानु"),
    ("sunnu", "सुन्नु"),
    ("padhnu", "पढ्नु"),
    ("bujhnu", "बुझ्नु"),
    ("sodhnu", "सोध्नु"),
    ("kholnu", "खोल्नु"),
    ("pathaunu", "पठाउनु"),
    ("banaunu", "बनाउनु"),
    ("bolaunu", "बोलाउनु"),
    ("sikaunu", "सिकाउनु"),
    ("hernu", "हेर्नु"),
    ("bitnu", "बित्नु"),
];

#[test]
fn every_verb_of_the_issue_has_the_full_ending_first() {
    let endings = [("bhako", "भएको"), ("bhaako", "भएको"), ("bhaeko", "भएको"), ("bhaka", "भएका"), ("bhaki", "भएकी")];
    for (roman, verb) in VERBS {
        for (typed, written) in endings {
            let key = format!("{roman}{typed}");
            let all = core::candidates(&key);
            assert_eq!(all[0], format!("{verb}{written}"), "{key}: {all:?}");
            assert_eq!(all.last(), Some(&key), "{key} keeps its Roman letters");
            for mode in [0, 2] {
                let session = core::Session { roman: key.clone(), mode, ..Default::default() };
                assert_eq!(session.candidates()[0], format!("{verb}{written}"), "{key} in mode {mode}");
            }
        }
    }
}

#[test]
fn the_spoken_spelling_stays_a_choice() {
    for (typed, spoken) in [("garnubhako", "गर्नुभाको"), ("basnubhako", "बस्नुभाको"), ("hernubhako", "हेर्नुभाको")] {
        let all = core::candidates(typed);
        assert!(all.iter().any(|c| c == spoken), "{typed} should offer {spoken}: {all:?}");
    }
}

#[test]
fn the_ending_alone_and_other_words_are_left_alone() {
    for (typed, kept) in [("bhako", "भएको"), ("bhaeko", "भएको"), ("anubhav", "अनुभव")] {
        assert_eq!(core::candidates(typed)[0], kept, "{typed}");
    }
}
