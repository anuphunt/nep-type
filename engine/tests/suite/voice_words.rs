//! The voice rules for spoken numbers and English words written in Devanagari. The transcripts
//! are shared with scripts/verify-dictated-text.sh.
use neptype_engine::{core::*, dispatch, fallback, voice};
use serde_json::{json, Value};
use std::collections::{BTreeSet, HashSet};

const NUMBER_WORDS: &str = include_str!("../../data/nepali-number-words.tsv");
const ENGLISH_WORDS: &str = include_str!("../../data/voice-loanwords.tsv");
const CASES: &str = include_str!("../../../evaluation/voice/normalization/cases.tsv");
const ORDINARY: &str = include_str!("../../../evaluation/voice/normalization/ordinary.tsv");

fn rows(data: &'static str) -> Vec<Vec<&'static str>> {
    data.lines().filter(|line| !line.starts_with('#')).map(|line| line.split('\t').collect()).collect()
}

fn repeated<'a>(words: impl IntoIterator<Item = &'a str>) -> Vec<&'a str> {
    let mut seen = HashSet::new();
    words.into_iter().filter(|word| !seen.insert(*word)).collect()
}

fn said(raw: &str, mode: u8, flags: u32) -> (String, Option<String>) {
    let done = voice::text(raw, "", "", mode, flags).unwrap();
    (done.text.trim_end().into(), done.original)
}

#[test]
fn every_transcript_gives_its_text_and_can_be_put_back() {
    let cases = rows(CASES);
    assert!(cases.len() > 150);
    for case in cases {
        let mode = ["mixed", "english", "nepali"].iter().position(|mode| *mode == case[1]).unwrap() as u8;
        let (text, original) = said(case[0], mode, case[2].parse().unwrap());
        assert_eq!(text, case[3], "{case:?}");
        if text != case[0] {
            assert_eq!(original, Some(format!("{} ", case[0])), "{case:?}");
        } else {
            assert_eq!(original, None, "{case:?}");
        }
    }
}

#[test]
fn ordinary_sentences_stay() {
    for sentence in rows(ORDINARY) {
        assert_eq!(said(sentence[0], 0, 3), (sentence[0].into(), None));
    }
}

#[test]
fn the_number_words_are_complete_and_say_one_thing_each() {
    assert!(NUMBER_WORDS.lines().next().unwrap().starts_with('#') && NUMBER_WORDS.contains("MIT"));
    let table = rows(NUMBER_WORDS);
    let values: BTreeSet<u8> = table.iter().filter(|row| row[0] == "number").map(|row| row[1].parse().unwrap()).collect();
    assert_eq!(values, (0..=99).collect());
    // An ending and a joining word.
    assert_eq!(repeated(table.iter().flat_map(|row| row[2].split(' '))), ["देखि"]);
    for row in table.iter().filter(|row| row[0] == "number") {
        for word in row[2].split(' ') {
            assert_eq!(said(&format!("{word} बजे"), 0, 2).0, format!("{} बजे", row[1]), "{word}");
            let value: u32 = row[1].parse().unwrap();
            if value > 0 {
                assert_eq!(said(&format!("दुई हजार {word}मा"), 0, 2).0, format!("{}मा", 2000 + value), "{word}");
            }
        }
    }
}

#[test]
fn the_english_words_are_unambiguous_and_stay_english_when_typed() {
    assert!(ENGLISH_WORDS.lines().next().unwrap().starts_with('#') && ENGLISH_WORDS.contains("MIT"));
    let list = rows(ENGLISH_WORDS);
    assert_eq!(repeated(list.iter().map(|row| row[0])), Vec::<&str>::new());
    assert_eq!(repeated(["फोन", "फिल्म", "फोन"]), ["फोन"]);
    let numbers: HashSet<&str> = rows(NUMBER_WORDS).iter().flat_map(|row| row[2].split(' ')).collect();
    for row in &list {
        let (spelling, word) = (row[0], row[1]);
        assert!(!numbers.contains(spelling), "{spelling} is a word of the number rule");
        assert!(spelling.chars().all(|c| ('\u{900}'..='\u{97f}').contains(&c)), "{spelling}");
        assert!(word.chars().all(|c| c.is_ascii_lowercase()), "{word}");
        assert_eq!(render(word, 0, &Default::default()).text, word, "typed {word}");
        assert_eq!(said(spelling, 0, 1).0, word);
        for (mode, flags) in [(0, 2), (1, 3), (2, 3)] {
            assert_eq!(said(spelling, mode, flags), (spelling.into(), None));
        }
    }
}

#[test]
fn every_english_word_takes_every_ending() {
    let list = rows(ENGLISH_WORDS);
    let numbers: HashSet<&str> = rows(NUMBER_WORDS).iter().flat_map(|row| row[2].split(' ')).collect();
    let listed: HashSet<&str> = list.iter().map(|row| row[0]).collect();
    // The parts of an ending as the spec lists them, in every combination.
    let parts = [
        "हरू हरु",
        "सँग संग सँगै सित देखि सम्म द्वारा मध्ये माथि मुनि बीच बिच भित्र भित्रै बाहिर तिर तिरै पछि पछी अघि बारे भन्दा जस्तो जस्ता जस्ती \
         जस्तै अनुसार प्रति सम्बन्धी तर्फ सहित भरि भरी भर समेत मार्फत विरुद्ध अन्तर्गत लगायत बाहेक बिना झैँ",
        "को का की ले लाई लाइ मा बाट बाटै मै कै",
        "नै पनि मात्र चाहिँ कि",
    ];
    let mut endings = vec![String::new()];
    for part in parts {
        let longer: Vec<String> = endings.iter().flat_map(|start| part.split(' ').map(move |word| format!("{start}{word}"))).collect();
        endings.extend(longer);
    }
    endings.remove(0);
    assert_eq!(fallback::ending_forms().filter(|ending| !endings.iter().any(|known| known == ending)).collect::<Vec<_>>(), Vec::<&str>::new());
    for row in &list {
        for ending in &endings {
            let form = format!("{}{ending}", row[0]);
            assert!(!listed.contains(form.as_str()) && !numbers.contains(form.as_str()), "{form}");
            let expected = if form.starts_with("मेनुका") { form.clone() } else { format!("{} {ending}", row[1]) };
            assert_eq!(said(&form, 0, 1).0, expected);
        }
    }
    for name in ["मेनुकाले", "मेनुकानै"] {
        assert_eq!(said(name, 0, 1), (name.into(), None));
    }
}

#[test]
fn a_dictated_ending_reads_like_one_typed_as_a_word() {
    assert_eq!(said("फोनको", 0, 1).0, "phone को");
    assert_eq!(render("phone ko", 0, &Default::default()).text, "phone को");
}

#[test]
fn spellings_that_only_the_derived_data_knows_stay() {
    let listed: HashSet<&str> = rows(ENGLISH_WORDS).iter().map(|row| row[0]).collect();
    let mut tried = 0;
    for key in ["school", "police", "doctor", "table", "bus", "call"] {
        let spelling = english_spelling(key).unwrap();
        if !listed.contains(spelling) {
            assert_eq!(said(spelling, 0, 3).0, spelling);
            tried += 1;
        }
    }
    assert!(tried >= 3);
}

#[test]
fn both_changes_are_put_back_in_a_document() {
    let raw = "मेरो प्रोजेक्ट पाँच सय रुपैयाँ";
    let act = |state: &Value, action: Value| dispatch(&json!({"op":"composer","state":state,"actions":[action]})).unwrap();
    let source = |response: &Value| response["state"]["current"]["source"].as_str().unwrap().to_owned();
    let start = act(&Value::Null, json!({"op":"mode","mode":0}));
    let done = act(&start["state"], json!({"op":"voice","raw":raw,"flags":3,"caret":0}));
    assert_eq!(source(&done), "मेरो project 500 रुपैयाँ ");
    assert_eq!(done["voiceRestore"], format!("{raw} "));
    let back = act(&done["state"], json!({"op":"voiceRestore"}));
    assert_eq!(source(&back), format!("{raw} "));
    let plain = act(&start["state"], json!({"op":"voice","raw":raw,"flags":0,"caret":0}));
    assert_eq!(source(&plain), format!("{raw} "));
}
