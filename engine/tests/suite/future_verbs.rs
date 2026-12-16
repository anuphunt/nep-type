use neptype_engine::{core, dispatch};
use serde_json::json;

fn render(source: &str, mode: u8) -> String {
    dispatch(&json!({"op":"render","source":source,"mode":mode})).unwrap()["text"].as_str().unwrap().to_string()
}

#[test]
fn first_person_future_verbs_are_built_from_the_verb() {
    for (typed, expected) in [
        ("khaula", "खाउँला"),
        ("gaula", "गाउँला"),
        ("sunaula", "सुनाउँला"),
        ("garula", "गरुँला"),
        ("diula", "दिउँला"),
        ("dekhauli", "देखाउँली"),
        ("banauli", "बनाउँली"),
        ("garuli", "गरुँली"),
        ("jamla", "जाम्ला"),
        ("khamla", "खाम्ला"),
        ("aamla", "आम्ला"),
        ("lagamla", "लगाम्ला"),
    ] {
        assert_eq!(core::candidates(typed)[0], expected, "{typed}");
        for mode in [0, 2] {
            assert_eq!(render(typed, mode), expected, "{typed} in mode {mode}");
        }
    }
    // The word that used to come first stays a suggestion, and so do the Roman letters.
    assert!(core::candidates("khaula").contains(&"खोला".to_string()));
    assert!(core::candidates("khaula").contains(&"khaula".to_string()));
    // A name in the English list does not push the verb down (Paula).
    assert_eq!(core::candidates("paula")[0], "पाउँला");
}

#[test]
fn a_reviewed_spelling_still_wins() {
    // The owner chose जाऊली for jauli; the built form is the next choice.
    let jauli = core::candidates("jauli");
    assert_eq!(jauli[0], "जाऊली");
    assert_eq!(jauli[1], "जाउँली");
}

#[test]
fn words_that_only_end_like_verbs_are_left_alone() {
    for (typed, expected) in [("bijuli", "बिजुली"), ("chuli", "चुली"), ("goli", "गोली")] {
        assert_eq!(core::future_form(typed), None, "{typed}");
        assert_eq!(core::candidates(typed)[0], expected, "{typed}");
    }
    assert_eq!(core::future_form("ula"), None);
    assert_eq!(core::future_form("mla"), None);
    assert_eq!(render("ma pani jaula", 0), "म पनि जाउँला");
    assert_eq!(render("jaula", 1), "jaula");
}

#[test]
fn other_chat_verb_forms_are_built_from_the_verb() {
    for (typed, expected) in [
        ("gauxa", "गाउँछ"),
        ("khauchhu", "खाउँछु"),
        ("khayena", "खाएन"),
        ("payena", "पाएन"),
        ("khayina", "खाइनँ"),
        ("gayina", "गइनँ"),
        ("nabola", "नबोल"),
        ("nabasa", "नबस"),
        ("gardae", "गर्दै"),
        ("malae", "मलाई"),
    ] {
        assert_eq!(core::candidates(typed)[0], expected, "{typed}");
        for mode in [0, 2] {
            assert_eq!(render(typed, mode), expected, "{typed} in mode {mode}");
        }
    }
    // What the word used to be stays a suggestion.
    assert!(core::candidates("gardae").contains(&"गर्दा".to_string()));
    assert_eq!(render("malae bhok lagyo", 0), "मलाई भोक लाग्यो");
    assert_eq!(render("brae", 2), "ब्रे");
}

#[test]
fn common_words_that_look_like_these_forms_stay_first() {
    for (typed, expected) in [
        ("gayena", "गएन"),
        ("bhae", "भए"),
        ("khae", "खाए"),
        ("nagara", "नगर"),
        ("nadi", "नदी"),
        ("namuna", "नमुना"),
        ("nagarpalika", "नगरपालिका"),
    ] {
        assert_eq!(core::candidates(typed)[0], expected, "{typed}");
    }
    // na + a vowel verb's -na form is not the command of a look-alike consonant verb.
    for (typed, wrong) in [("nakhana", "नखन"), ("nakhaana", "नखन"), ("najana", "नजान"), ("napina", "नपिन")] {
        assert_ne!(core::candidates(typed)[0], wrong, "{typed}");
    }
}
