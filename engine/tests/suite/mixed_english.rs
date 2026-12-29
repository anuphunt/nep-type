//! Nepali + EN keeps everyday English words, apps and brands in Roman letters, alone and next to
//! Nepali words, and lets the context decide only words that are also Nepali words (issue 112).
use neptype_engine::{core, dictionary};
use std::collections::HashMap;

fn render(source: &str, mode: u8) -> String {
    core::render(source, mode, &HashMap::new()).text
}

#[test]
fn everyday_english_words_stay_english() {
    for word in ["download", "bus", "cafe", "sale", "hospital", "see", "hosting", "excel", "football", "selfie", "hotspot", "smartphone", "java", "signup", "gamer"] {
        assert_eq!(render(word, 0), word);
        assert_eq!(render(&format!("mero {word}"), 0), format!("मेरो {word}"));
        assert_eq!(render(&format!("mero {word} ramro cha"), 0), format!("मेरो {word} राम्रो छ"));
    }
}

#[test]
fn apps_and_brands_stay_english() {
    for word in ["netflix", "github", "tiktok", "snapchat", "samsung", "uber", "openai", "canva"] {
        assert_eq!(render(word, 0), word);
        assert_eq!(render(&format!("mero {word} ramro cha"), 0), format!("मेरो {word} राम्रो छ"));
    }
    assert_eq!(render("mero Netflix", 0), "मेरो Netflix");
}

#[test]
fn the_name_neptype_stays_as_typed() {
    for word in ["NepType", "Neptype", "neptype", "NEPTYPE"] {
        assert_eq!(render(word, 0), word);
        assert_eq!(render(&format!("ma {word} use garchhu"), 0), format!("म {word} use गर्छु"));
        assert_eq!(render(&format!("{word} download gara"), 0), format!("{word} download गर"));
        // All Nepali writes the name in Nepali letters, beside an English word too.
        assert_eq!(render(&format!("{word} download gara"), 2), "नेप्टाइप डाउनलोड गर");
        for mode in [0, 2] {
            let choices = core::Session { roman: word.into(), mode, ..Default::default() }.candidates();
            assert_eq!(choices[0], if mode == 0 { word } else { "नेप्टाइप" }, "{mode}: {choices:?}");
            assert!(["नेप्टाइप", word].iter().all(|w| choices.iter().any(|c| c == w)), "{mode}: {choices:?}");
        }
    }
    assert_eq!(render("neptypeko", 0), "नेप्टाइपको");
}

#[test]
fn the_nepali_spelling_is_still_offered() {
    for (word, nepali) in [("download", "डाउनलोड"), ("bus", "बस"), ("netflix", "नेटफ्लिक्स"), ("tiktok", "टिकटक")] {
        let choice = core::context(word, 0).remove(0);
        let offered = core::contextual_candidates(&choice, 0);
        assert_eq!(offered[0], word);
        assert!(offered[1..].iter().any(|c| c == nepali), "{word}: {offered:?}");
    }
}

#[test]
fn a_nepali_word_after_an_english_word_is_nepali() {
    assert_eq!(render("mero wifi chaldaina", 0), "मेरो wifi चल्दैन");
}

#[test]
fn words_of_both_languages_follow_the_context() {
    assert_eq!(render("mero man", 0), "मेरो मन");
    assert_eq!(render("tin din", 0), "तीन दिन");
    assert_eq!(render("garna sake", 0), "गर्न सके");
    assert_eq!(render("for the sake of it", 0), "for the sake of it");
}

#[test]
fn pet_is_the_stomach_unless_the_sentence_is_english() {
    assert_eq!(render("pet", 0), "पेट");
    assert_eq!(render("mero pet dukhyo", 0), "मेरो पेट दुख्यो");
    assert_eq!(render("my pet is sick", 0), "my pet is sick");
    assert_eq!(render("i have a pet", 0), "i have a pet");
    let choice = core::context("pet", 0).remove(0);
    assert!(core::contextual_candidates(&choice, 0).contains(&"pet".to_string()));
}

#[test]
fn nepali_words_that_look_english_come_first_in_nepali() {
    for (typed, nepali) in [
        ("kin", "किन"), ("nun", "नुन"), ("dine", "दिने"), ("re", "रे"), ("chin", "चीन"),
        ("pat", "पात"), ("tan", "तन"), ("hare", "हरे"), ("mama", "मामा"), ("ram", "राम"),
    ] {
        assert_eq!(render(typed, 0), nepali);
        let choice = core::context(typed, 0).remove(0);
        assert!(core::contextual_candidates(&choice, 0).contains(&typed.to_string()), "{typed} is still offered");
    }
    assert_eq!(render("dal ma nun dherai bhayo", 0), "दाल मा नुन धेरै भयो");
    assert_eq!(render("malai dine kura", 0), "मलाई दिने कुरा");
    assert_eq!(render("ram ghar aayo", 0), "राम घर आयो");
    assert_eq!(render("the hare is fast", 0), "the hare is fast");
    assert_eq!(render("my mama is here", 0), "my mama is here");
    assert_eq!(render("RAM", 0), "RAM");
}

#[test]
fn a_word_of_both_languages_stays_english_in_an_english_sentence() {
    for sentence in ["we dine at home", "he broke his chin", "i love my mama", "our pet dog", "my chin hurts", "i want to dine out", "she has a pet"] {
        assert_eq!(render(sentence, 0), sentence);
    }
    // English nouns alone do not make a sentence English.
    assert_eq!(render("birthday ko gift k dine", 0), "birthday को gift के दिने");
    assert_eq!(render("mero phone ko ram kam cha", 0), "मेरो phone को राम काम छ");
}

#[test]
fn names_and_places_are_still_nepali() {
    assert_eq!(render("paris ramro sahar ho", 0), "पेरिस राम्रो सहर हो");
    assert_eq!(render("dev", 0), "देव");
    assert_eq!(render("sita", 0), "सीता");
    assert_eq!(render("sita pokhara gayeki chin", 0), "सीता पोखरा गएकी छिन");
    assert_eq!(render("sita", 2), "सीता");
}

#[test]
fn names_keep_their_final_aa() {
    for (typed, name) in [
        ("gita", "गीता"),
        ("mina", "मिना"),
        ("kamala", "कमला"),
        ("bimala", "विमला"),
        ("nirmala", "निर्मला"),
        ("sabita", "सबिता"),
        ("asmita", "अस्मिता"),
        ("dipa", "दीपा"),
        ("rupa", "रूपा"),
        ("nita", "नीता"),
    ] {
        for mode in [0, 2] {
            assert_eq!(render(typed, mode), name);
            assert!(render(&format!("{typed} ghar ma chha"), mode).starts_with(name));
        }
    }
    // The song stays one choice away from the name.
    assert!(core::candidates("gita").contains(&"गीत".to_string()));
}

#[test]
fn all_nepali_mode_still_writes_english_words_in_nepali() {
    assert_eq!(render("download", 2), "डाउनलोड");
    assert_eq!(render("netflix", 2), "नेटफ्लिक्स");
}

#[test]
fn the_word_lists_are_sorted_and_do_not_overlap() {
    let words = |text: &'static str| text.lines().filter(|l| !l.starts_with('#')).collect::<Vec<_>>();
    let (common, everyday, either) =
        (words(dictionary::ENGLISH_COMMON), words(dictionary::ENGLISH_EVERYDAY), words(dictionary::ENGLISH_OR_NEPALI));
    for list in [&everyday, &either] {
        assert!(list.windows(2).all(|w| w[0] < w[1]), "sorted, no repeats");
        assert!(list.iter().all(|w| w.len() > 2 && w.bytes().all(|b| b.is_ascii_lowercase())));
    }
    assert!(everyday.iter().all(|w| common.binary_search(w).is_err()));
    assert!(either.iter().all(|w| common.binary_search(w).is_ok()));
}
