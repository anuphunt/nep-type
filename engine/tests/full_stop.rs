//! The full stop after Nepali words: the purnabiram by default, the full stop one choice
//! away, and Nepali short forms (डा., प्रा., वि.सं.) written with a full stop (issue 66).
use neptype_engine::core::{self, Session};
use std::collections::HashMap;

fn render(source: &str, mode: u8) -> String {
    core::render(source, mode, &HashMap::new()).text
}

fn session(roman: &str) -> Vec<String> {
    Session { roman: roman.into(), ..Default::default() }.candidates()
}

#[test]
fn a_sentence_still_ends_with_the_purnabiram() {
    assert_eq!(render("ghar.", 0), "घर।");
    assert_eq!(render("ma ghar janchu. timi?", 0), "म घर जान्छु। तिमी?");
    assert_eq!(render("dr. ram", 0), "dr. ram");
}

#[test]
fn nepali_short_forms_keep_the_full_stop() {
    assert_eq!(render("pra. shyam", 0), "प्रा. श्याम");
    assert_eq!(render("da. ram", 2), "डा. राम");
    assert_eq!(render("bi.sam. 2082", 0), "वि.सं. 2082");
    assert_eq!(render("i.sam. 2025", 2), "ई.सं. 2025");
    // Without the full stop they are ordinary words.
    assert_eq!(render("mero nam ram ho.", 2), "मेरो नाम राम हो।");
    // English mode is untouched.
    assert_eq!(render("da. ram", 1), "da. ram");
}

#[test]
fn the_keyboard_offers_the_full_stop_after_the_purnabiram() {
    let ghar = session("ghar.");
    assert_eq!(ghar[0], "घर।");
    assert_eq!(ghar[1], "घर.");
    assert_eq!(ghar.last().unwrap(), "ghar.");
    assert_eq!(session("da.")[0], "डा.");
    assert_eq!(session("pra.")[0], "प्रा.");
    assert_eq!(session("bi.sam."), vec!["वि.सं.".to_string(), "bi.sam.".to_string()]);
}

#[test]
fn a_short_form_does_not_end_the_sentence() {
    let mut s = Session { roman: "da.".into(), ..Default::default() };
    assert_eq!(s.commit(true, false).as_deref(), Some("डा."));
    assert!(s.sentence_has_nepali);
}
