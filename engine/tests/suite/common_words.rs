use neptype_engine::{core::*, dispatch};
use serde_json::json;
use std::collections::HashMap;

/// Everyday words, each with every spelling that is acceptable as the first choice.
#[test]
fn everyday_words_come_first() {
    let mut wrong = Vec::new();
    for line in include_str!("../../../shared/fixtures/common-words.tsv").lines() {
        let mut fields = line.split('\t');
        let roman = fields.next().unwrap();
        let accepted: Vec<&str> = fields.collect();
        let first = candidates(roman).remove(0);
        if !accepted.contains(&first.as_str()) {
            wrong.push(format!("{roman}: {first}, expected {accepted:?}"));
        }
    }
    assert!(wrong.is_empty(), "{}", wrong.join("\n"));
}

#[test]
fn chat_spellings_and_number_words_convert_in_sentences() {
    for (roman, nepali) in [
        ("ma ghar janxu", "म घर जान्छु"),
        ("malai thaha xaina", "मलाई थाहा छैन"),
        ("ek dui tin char", "एक दुई तीन चार"),
        ("sarkar le naya niyam banayo", "सरकार ले नयाँ नियम बनायो"),
        ("yo kina ramro saga garirachhaina?", "यो किन राम्रो सँग गरिराछैन?"),
        ("tara veg momo mitho cha", "तर veg मःमः मिठो छ"),
    ] {
        assert_eq!(render(roman, 0, &HashMap::new()).text, nepali, "{roman}");
    }
}

#[test]
fn everyday_english_is_not_converted() {
    for sentence in [
        "I have a meeting at the office today and I will call you later",
        "he sat here with me and we had tea",
        "can you tell me what is going on with the project",
        "the car is not working so I am taking the bus home",
        "my mama said the baba was sleeping",
        "open a tin can of beans",
        "the char type in java holds one letter",
        "let me know if you need anything else",
    ] {
        assert_eq!(render(sentence, 0, &HashMap::new()).text, sentence);
    }
}

#[test]
fn roman_input_stays_available() {
    for roman in ["garxu", "tin", "sarkar", "na"] {
        let session = dispatch(&json!({"op":"session","actions":[{"op":"append","text":roman}]})).unwrap();
        assert!(session["candidates"].as_array().unwrap().iter().any(|v| v == roman), "{roman}");
    }
}

/// Everyday English words in Nepali chat: kept in English in Nepali + EN, and written
/// the way Nepali writes them in All Nepali (#23).
#[test]
fn chat_loanwords_keep_english_or_use_the_nepali_spelling() {
    for (roman, nepali) in [
        ("uncle", "अङ्कल"),
        ("sir", "सर"),
        ("mobile", "मोबाइल"),
        ("college", "कलेज"),
        ("sorry", "सरी"),
        ("password", "पासवर्ड"),
        ("cousin", "कजिन"),
        ("call", "कल"),
        ("video", "भिडियो"),
        ("birthday", "बर्थडे"),
        ("homework", "होमवर्क"),
        ("result", "रिजल्ट"),
        ("message", "म्यासेज"),
        ("update", "अपडेट"),
        ("laptop", "ल्यापटप"),
        ("facebook", "फेसबुक"),
        ("online", "अनलाइन"),
        ("offline", "अफलाइन"),
    ] {
        assert_eq!(render(roman, 0, &HashMap::new()).text, roman, "{roman} in Nepali + EN");
        assert_eq!(render(roman, 2, &HashMap::new()).text, nepali, "{roman} in All Nepali");
    }
    assert_eq!(render("papa lai call garchu", 0, &HashMap::new()).text, "पापा लाई call गर्छु");
    assert_eq!(render("college ko result aayo", 2, &HashMap::new()).text, "कलेज को रिजल्ट आयो");
}
