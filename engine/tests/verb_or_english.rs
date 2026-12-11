//! Words that are both a common English word and a common Nepali past verb (base is बसे),
//! and "th" read as थ when Nepali text does not use the ठ spelling (issue 61).
use neptype_engine::core;
use std::collections::HashMap;

fn render(source: &str, mode: u8) -> String {
    core::render(source, mode, &HashMap::new()).text
}

#[test]
fn base_between_nepali_words_is_the_verb() {
    let sentence = "tyo fulbari ujadiyela kehi chhina base theu.";
    assert_eq!(render(sentence, 0), "त्यो फुलबारी उजाडिएला केही छिन बसे थेउ।");
    assert_eq!(render(sentence, 2), "त्यो फुलबारी उजाडिएला केही छिन बसे थेउ।");
    assert_eq!(render("garna sake", 0), "गर्न सके");
}

#[test]
fn base_in_an_english_sentence_stays_english() {
    assert_eq!(render("the base is strong", 0), "the base is strong");
    assert_eq!(render("for the sake of it", 0), "for the sake of it");
    // The English word's Nepali spelling stays available.
    assert!(core::candidates("base").contains(&"बेस".to_string()));
}

#[test]
fn th_is_tha_when_the_retroflex_spelling_is_unused() {
    assert_eq!(core::candidates("theu")[0], "थेउ");
    assert!(core::candidates("theu").contains(&"ठेउ".to_string()));
    // Words Nepali text spells with ठ keep it.
    assert_eq!(render("thulo", 0), "ठूलो");
}
