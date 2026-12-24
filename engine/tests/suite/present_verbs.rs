use neptype_engine::{core, dispatch};
use serde_json::json;

fn render(source: &str, mode: u8) -> String {
    dispatch(&json!({"op":"render","source":source,"mode":mode})).unwrap()["text"].as_str().unwrap().to_string()
}

#[test]
fn the_nasal_of_a_present_verb_need_not_be_typed() {
    for (typed, expected) in [
        ("jadaina", "जाँदैन"),
        ("jaadaina", "जाँदैन"),
        ("jandaina", "जाँदैन"),
        ("jadina", "जाँदिन"),
        ("jadainan", "जाँदैनन्"),
        ("jadainathyo", "जाँदैनथ्यो"),
        ("khadaina", "खाँदैन"),
        ("khadina", "खाँदिन"),
        ("khandina", "खाँदिन"),
        ("dekhdina", "देख्दिन"),
        ("mandina", "मान्दिन"),
        ("audina", "आउँदिन"),
        ("sunaudaina", "सुनाउँदैन"),
        ("pathaudaina", "पठाउँदैन"),
        ("lagaudaina", "लगाउँदैन"),
        ("piudaina", "पिउँदैन"),
        ("dhudaina", "धुँदैन"),
        ("bhetauda", "भेटाउँदा"),
        ("bachaudai", "बचाउँदै"),
        ("khadaichhu", "खाँदैछु"),
    ] {
        assert_eq!(core::candidates(typed)[0], expected, "{typed}");
        for mode in [0, 2] {
            assert_eq!(render(typed, mode), expected, "{typed} in mode {mode}");
        }
    }
    // The Roman letters stay a choice, and are kept in English mode.
    assert!(core::candidates("jadaina").contains(&"jadaina".to_string()));
    assert_eq!(render("jadaina", 1), "jadaina");
    assert_eq!(render("ma office jadina", 0), "म office जाँदिन");
}

#[test]
fn x_is_chha_in_a_continuing_verb() {
    for (typed, expected) in [("jadaixa", "जाँदैछ"), ("jadaixu", "जाँदैछु"), ("gardaixa", "गर्दैछ"), ("gardaixan", "गर्दैछन्"), ("bhandaixu", "भन्दैछु"), ("hudaixa", "हुँदैछ"), ("taxi", "taxi")] {
        assert_eq!(core::candidates(typed)[0], expected, "{typed}");
    }
    assert_eq!(core::present_form("taxi"), None);
}

#[test]
fn one_d_may_stand_for_two() {
    for (typed, expected) in [("hidaina", "हिँड्दैन"), ("hiddaina", "हिँड्दैन"), ("padaina", "पढ्दैन"), ("ladaina", "लड्दैन"), ("chhodaina", "छोड्दैन")] {
        assert_eq!(core::candidates(typed)[0], expected, "{typed}");
    }
}

#[test]
fn words_that_only_end_like_present_verbs_are_left_alone() {
    for (typed, expected) in [
        ("khada", "खडा"),
        ("ladai", "लडाइँ"),
        ("pudina", "पुदिना"),
        ("madina", "मदिना"),
        ("karauda", "करोड"),
        ("banda", "बन्द"),
        ("anda", "अण्डा"),
        ("dhanda", "धन्दा"),
        ("badhai", "बधाई"),
        ("gardaina", "गर्दैन"),
        ("hudaina", "हुँदैन"),
        ("linda", "लिन्डा"),
        ("handa", "ह्यान्ड"),
        ("mardaichhan", "मर्दैछन्"),
        ("hunuhundainathyo", "हुनुहुँदैनथ्यो"),
    ] {
        assert_eq!(core::candidates(typed)[0], expected, "{typed}");
    }
    for typed in ["daina", "dai", "da", "sunday", "disdain"] {
        assert_eq!(core::present_form(typed), None, "{typed}");
    }
}
