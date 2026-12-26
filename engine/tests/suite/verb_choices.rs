//! One Roman spelling often stands for several verb forms (jaula is जाउँला, जाऔँला or जाऔला).
//! Every form is offered near the front, and the Roman letters stay a choice.
use neptype_engine::{core, dispatch, verb_forms};
use serde_json::json;

fn render(source: &str, mode: u8) -> String {
    dispatch(&json!({"op":"render","source":source,"mode":mode})).unwrap()["text"].as_str().unwrap().to_string()
}

/// `first` is the first Nepali choice, and each of `offered` is within the first five of them.
fn check(words: &[(&str, &str, &[&str])]) {
    for (typed, first, offered) in words {
        let all = core::candidates(typed);
        let nepali: Vec<&String> = all.iter().filter(|c| core::native(c)).collect();
        assert_eq!(nepali[0], first, "{typed}: {all:?}");
        for form in *offered {
            assert!(nepali.iter().take(5).any(|c| c == form), "{typed} should offer {form}: {all:?}");
        }
        assert!(all.iter().any(|c| c == typed), "{typed} keeps its Roman letters: {all:?}");
        assert_eq!(core::unique(all.clone()), all, "{typed}");
    }
}

#[test]
fn future_of_vowel_stems() {
    check(&[
        ("jaaula", "जाउँला", &["जाऔँला", "जाऔला"]),
        ("jaula", "जाउँला", &["जाऔँला", "जाऔला"]),
        ("jaunla", "जाउँला", &["जाऔँला"]),
        ("khaula", "खाउँला", &["खाऔँला", "खाऔला"]),
        ("aaula", "आउँला", &["आऔँला", "आऔला"]),
        ("sunaula", "सुनाउँला", &["सुनाऔँला", "सुनाऔला"]),
    ]);
}

#[test]
fn requests_and_wishes() {
    check(&[
        ("jau", "जाऊ", &["जाऔँ", "जाउँ"]),
        ("aau", "आऊ", &["आऔँ", "आउँ"]),
        ("khau", "खाउ", &["खाऊ", "खाऔँ", "खाउँ"]),
        ("basau", "बसाउ", &["बसौँ", "बसौ", "बसाऊ"]),
        ("herau", "हेरौँ", &["हेरौ"]),
        ("garau", "गरौँ", &["गराउ", "गरौ"]),
        ("banau", "बनाउ", &["बनाऊ", "बनाऔँ"]),
        ("pathau", "पठाउ", &["पठाऊ", "पठाऔँ"]),
    ]);
}

#[test]
fn past_with_and_without_the_nasal() {
    check(&[
        ("bhaye", "भए", &["भएँ"]),
        ("bhae", "भए", &["भएँ"]),
        ("dekhe", "देखे", &["देखेँ"]),
        ("gare", "गरे", &["गरेँ"]),
        ("lekhe", "लेखे", &["लेखेँ"]),
        ("sune", "सुने", &["सुनेँ"]),
        ("gaye", "गए", &["गएँ"]),
        ("khaye", "खाएँ", &["खाए"]),
        ("aaye", "आए", &["आएँ"]),
    ]);
    // The nasal belongs at the end; the spelling with it elsewhere is gone.
    assert!(!core::candidates("dekhe").contains(&"देँखे".to_string()));
}

#[test]
fn past_negatives() {
    check(&[
        ("garina", "गरिन", &["गरिनँ", "गरिन्"]),
        ("khaina", "खाइनँ", &["खाइन्"]),
        ("khaaina", "खाइन", &["खाइनँ", "खाइन्"]),
        ("aaina", "आइन", &["आइनँ", "आइन्"]),
        ("bhaina", "भइन", &["भइनँ", "भइन्"]),
        ("dekhina", "देखिन", &["देखिनँ", "देखिन्"]),
    ]);
}

#[test]
fn present_negatives() {
    check(&[
        ("gardina", "गर्दिन", &["गर्दिनँ"]),
        ("jaandina", "जान्दिन", &["जान्दिनँ", "जाँदिन", "जाँदिनँ"]),
        ("jadina", "जाँदिन", &["जाँदिनँ"]),
        ("khaandina", "खाँदिन", &["खाँदिनँ"]),
        ("aaudina", "आउँदिन", &["आउँदिनँ"]),
    ]);
}

#[test]
fn to_do_and_let_them_do() {
    check(&[
        ("aaun", "आउन", &["आऊन्", "आउँ"]),
        ("jaun", "जाऔँ", &["जाउँ", "जाऊन्", "जोन"]),
        ("jaaun", "जाउँ", &["जाऔँ", "जाऊन्"]),
        ("khaun", "खाउँ", &["खाऔँ", "खाऊन्"]),
    ]);
    for mode in [0, 2] {
        assert_eq!(render("ghar jaun", mode), "घर जाऔँ", "mode {mode}");
        assert_eq!(render("khaina", mode), "खाइनँ", "mode {mode}");
    }
}

/// -aun after a consonant is "let us" of one verb and -ाउन of another (issue 368).
#[test]
fn let_us_typed_with_aun() {
    // A rare "let me" gives way, and stays the second choice.
    for (typed, first, second) in [
        ("basaun", "बसौँ", "बसाउँ"),
        ("khelaun", "खेलौँ", "खेलाउँ"),
        ("samjhaun", "सम्झौँ", "सम्झाउँ"),
        ("kataun", "काटौँ", "कटाउँ"),
        ("chunaun", "चुनौँ", "चुनाउँ"),
        ("falaun", "फालौँ", "फलाउँ"),
    ] {
        assert_eq!(core::candidates(typed)[..2], [first, second], "{typed}");
        for mode in [0, 2] {
            assert_eq!(render(typed, mode), first, "{typed} mode {mode}");
        }
    }
    // A common -ाउन word stays first, with "let us" right after it.
    for (typed, first, second) in [
        ("garaun", "गराउन", "गरौँ"),
        ("sunaun", "सुनाउन", "सुनौँ"),
        ("padhaun", "पढाउन", "पढौँ"),
        ("uthaun", "उठाउन", "उठौँ"),
        ("dekhaun", "देखाउन", "देखौँ"),
        ("bolaun", "बोलाउन", "बोलौँ"),
        ("chalaun", "चलाउन", "चलौँ"),
        ("lagaun", "लगाउन", "लागौँ"),
        ("banaun", "बनाउन", "बनौँ"),
        ("milaun", "मिलाउन", "मिलौँ"),
    ] {
        assert_eq!(core::candidates(typed)[..2], [first, second], "{typed}");
    }
    // The forms that made room are still offered.
    for (typed, form) in [("sunaun", "सुनाउँ"), ("sunaun", "सुनाऔँ"), ("lagaun", "लगाउँ"), ("basaun", "बसाउन"), ("basaun", "बसाऔँ")] {
        assert!(core::candidates(typed).iter().any(|c| c == form), "{typed} should offer {form}");
    }
    // Other words in -aun, and a long aa typed out, are as before.
    for (typed, first) in [
        ("gaun", "गाउँ"),
        ("thaun", "ठाउँ"),
        ("paun", "पाउन"),
        ("napaun", "नपाउँ"),
        ("kaun", "काउँ"),
        ("garaaun", "गराउन"),
        ("basaaun", "बसाउँ"),
        ("sataun", "सातौँ"),
        ("hajaraun", "हजारौँ"),
    ] {
        assert_eq!(core::candidates(typed)[0], first, "{typed}");
    }
}

#[test]
fn the_subject_still_decides() {
    for (typed, expected) in [
        ("ma ghar gaye", "म घर गएँ"),
        ("u ghar gaye", "ऊ घर गए"),
        ("maile dekhe", "मैले देखेँ"),
        ("uniharule dekhe", "उनीहरूले देखे"),
        ("maile gare", "मैले गरेँ"),
        ("ma pani jaula", "म पनि जाउँला"),
    ] {
        assert_eq!(render(typed, 0), expected, "{typed}");
    }
}

#[test]
fn other_words_are_left_alone() {
    for typed in [
        "mahina", "madina", "jaina", "dina", "bina", "hune", "jane", "ghare", "ke", "pahile", "nau", "bhau", "rau", "kanun", "bijuli", "bus", "au",
        // Past forms of जानु typed with one a, not "sang".
        "gaina", "gayina", "gayin", "gayinan",
    ] {
        assert!(verb_forms::forms(typed).is_empty(), "{typed}: {:?}", verb_forms::forms(typed));
    }
    for (typed, first) in [("mahina", "महिना"), ("jaina", "जैन"), ("basina", "बेसिन"), ("gau", "गाउँ"), ("hune", "हुने"), ("thulo", "ठूलो")] {
        assert_eq!(core::candidates(typed)[0], first, "{typed}");
    }
}

#[test]
fn english_words_stay_english() {
    for word in ["base", "sake", "sale", "care", "more", "are", "bureau", "gain", "china"] {
        assert_eq!(render(word, 0), word);
        assert_eq!(render(word, 1), word);
    }
    for word in ["dekhe", "jaula", "garina", "jaun"] {
        assert_eq!(render(word, 1), word);
    }
    assert_eq!(render("the base is strong", 0), "the base is strong");
}
