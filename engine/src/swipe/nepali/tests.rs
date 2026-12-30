use super::super::tests::center;
use super::*;
use serde_json::json;
use std::cell::Cell;

thread_local! {
    pub(super) static CONVERTED: Cell<usize> = const { Cell::new(0) };
    /// Which word lists this test has asked for.
    pub(super) static NEPALI_LIST: Cell<bool> = const { Cell::new(false) };
    pub(in crate::swipe) static ENGLISH_LIST: Cell<bool> = const { Cell::new(false) };
}

const NEPALI_ENGLISH: u8 = 0;
const ALL_NEPALI: u8 = 2;

fn request(letters: &str, mode: u8, state: Value, learned: Value) -> Value {
    // The phone layout of the accuracy checks.
    let recorded: Value = serde_json::from_str(include_str!("../../../tests/fixtures/english-swipe.json")).unwrap();
    let mut request = json!({"keys": recorded["keys"], "case": "lower"});
    request["points"] = letters.chars().map(|c| json!(center(&request, c))).collect();
    request["mode"] = json!(mode);
    request["state"] = state;
    request["learned"] = learned;
    request
}

fn after(before: &str) -> Value {
    let context: Vec<&str> = before.split_whitespace().collect();
    json!({"roman": "", "context": context, "selection": 0, "mode": 0})
}

fn answer(request: &Value) -> Vec<Choice> {
    let mode = request["mode"].as_u64().unwrap() as u8;
    super::decode(request, mode)
}

fn swipe(letters: &str, mode: u8, before: &str) -> Vec<Choice> {
    answer(&request(letters, mode, after(before), json!({})))
}

fn texts(choices: &[Choice]) -> Vec<&str> {
    choices.iter().map(|c| c.text.as_str()).collect()
}

fn found(score: f64, spelling: &'static str, word: Word) -> Found {
    Found { score, spelling, path: folded(spelling), word }
}

fn english(form: &'static str, score: f64) -> Found {
    let entry = Box::leak(Box::new(LexEntry { key: english::key(form), form, score: 0.0 }));
    found(score, &entry.key, Word::English(entry))
}

fn order(mode: u8, ranked: &[Found]) -> Vec<Choice> {
    choices(Session { mode, ..Default::default() }, english::Case::Lower, ranked)
}

/// Letters to swipe and the words before them.
const SAMPLE: [(&str, &str); 25] = [
    ("ma", ""), ("pani", ""), ("pani", "tato"), ("pani", "ma"), ("nepalko", ""), ("janchu", "ma ghar"),
    ("ghar", "mero"), ("ramro", ""), ("cha", "ramro"), ("ko", "ram"), ("man", ""), ("man", "the"),
    ("din", "yo"), ("office", "ma"), ("computer", "mero"), ("meeting", ""), ("the", ""), ("please", ""),
    ("report", "please send the"), ("kitab", "yo"), ("bholi", ""), ("khana", "ma"), ("school", ""), ("film", "sathi sanga"), ("london", ""),
];

#[test]
fn every_listed_word_is_in_devanagari() {
    let words = WORDS.lines().filter(|l| !l.starts_with('#')).map(|l| l.split('\t').next().unwrap());
    for word in words {
        assert!(word.chars().all(|c| ('\u{900}'..='\u{97f}').contains(&c) || "\u{200c}\u{200d}".contains(c)), "{word}");
    }
}

#[test]
fn a_mode_builds_only_its_own_lists() {
    let used = |mode: u8| {
        NEPALI_LIST.with(|c| c.set(false));
        ENGLISH_LIST.with(|c| c.set(false));
        let request = request("pani", mode, after(""), json!({}));
        assert_eq!(super::super::warm(&request)["ready"], true);
        super::super::decode(&request);
        (NEPALI_LIST.with(Cell::get), ENGLISH_LIST.with(Cell::get))
    };
    assert_eq!(used(NEPALI_ENGLISH), (true, true));
    assert_eq!(used(1), (false, true));
    assert_eq!(used(ALL_NEPALI), (true, false));
}

fn typed(before: &Session, letters: &str) -> Session {
    let mut session = before.clone();
    session.append(letters);
    session.commit(true, true);
    session
}

/// The state the next word is written from, without the learned words that come with each call.
fn state(session: &Session) -> Value {
    serde_json::to_value(session).unwrap()
}

#[test]
fn a_swiped_word_leaves_the_context_of_a_typed_one() {
    for mode in [NEPALI_ENGLISH, ALL_NEPALI] {
        let empty = Session { mode, ..Default::default() };
        let sentence = ["mero", "yo", "ramro", "ghar"].iter().fold(empty.clone(), |s, w| typed(&s, w));
        for before in [empty, sentence] {
            for (text, roman) in [("जान्छु", "janchu"), ("office", "office"), ("don't", "don't"), ("iPhone", "iPhone")] {
                if mode == ALL_NEPALI && !native(text) && roman == "office" {
                    continue; // All Nepali writes अफिस for it.
                }
                let mut session = before.clone();
                assert!(session.swiped(text, roman));
                assert_eq!(state(&session), state(&typed(&before, roman)), "{roman} in mode {mode}");
            }
        }
    }
}

#[test]
fn a_swiped_word_is_refused_while_one_is_typed() {
    let mut session = Session { roman: "mer".into(), context: vec!["yo".into()], ..Default::default() };
    let before = state(&session);
    assert!(!session.swiped("घर", "ghar"));
    assert_eq!(state(&session), before);
}

#[test]
fn a_kept_copy_holds_no_trace_of_the_first_word() {
    let kept = typed(&Session::default(), "tato");
    let mut first = kept.clone();
    first.swiped("पनि", "pani");
    let mut second = kept.clone();
    second.swiped("panic", "panic");
    assert_eq!(second.context, ["tato", "panic"]);
}

#[test]
fn spellings_support_a_word_but_do_not_win_by_number() {
    assert!(together(&[0.0, -0.5]) > together(&[0.0, -20.0]));
    assert!(together(&[-1.0, -1.0, -1.0, -1.0]) < together(&[-0.5]));
    assert_eq!(together(&[-1.0, -1.0]), together(&[-1.0]));
}

#[test]
fn unusable_requests_give_nothing() {
    let good = request("pani", ALL_NEPALI, after(""), json!({}));
    assert!(!answer(&good).is_empty());
    for (field, value) in [
        ("points", json!([])),
        ("points", json!("pani")),
        ("points", json!([[10.0, 10.0], [11.0, 10.0]])),
        ("keys", json!([])),
        ("state", json!("pani")),
        ("state", json!({"roman": 5})),
        ("mode", json!(7)),
        ("mode", json!("nepali")),
        ("mode", json!(-1)),
    ] {
        let mut bad = good.clone();
        bad[field] = value.clone();
        assert_eq!(super::super::decode(&bad)["choices"], json!([]), "{field} {value}");
    }
}

#[test]
fn nothing_is_written_inside_inline_code() {
    let earlier = json!({"roman": "", "context": [], "selection": 0, "mode": 0, "code_before_token": true});
    let typing = json!({"roman": "`ls", "context": [], "selection": 0, "mode": 0});
    for state in [earlier, typing] {
        for mode in [NEPALI_ENGLISH, ALL_NEPALI] {
            assert!(answer(&request("pani", mode, state.clone(), json!({}))).is_empty(), "{state}");
        }
    }
}

#[test]
fn every_usual_spelling_writes_the_word_once() {
    for letters in ["janchu", "janchhu", "jaanchu"] {
        for mode in [NEPALI_ENGLISH, ALL_NEPALI] {
            let choices = swipe(letters, mode, "");
            assert_eq!(choices[0].text, "जान्छु", "{letters}");
            assert_eq!(texts(&choices).iter().filter(|t| **t == "जान्छु").count(), 1);
        }
    }
}

#[test]
fn letters_of_both_languages_follow_the_words_before() {
    assert_eq!(swipe("man", NEPALI_ENGLISH, "")[0].text, "मन");
    assert_eq!(swipe("man", NEPALI_ENGLISH, "the")[0].text, "man");
}

#[test]
fn nepali_words_before_do_not_hide_a_clear_english_word() {
    assert_eq!(swipe("computer", NEPALI_ENGLISH, "yo mero ramro naya")[0].text, "computer");
}

#[test]
fn a_swipe_writes_what_typing_and_space_would() {
    for learned in [json!({}), json!({"pani": "पानी", "ghar": "घार", "office": "अफिस"})] {
        for mode in [NEPALI_ENGLISH, ALL_NEPALI] {
            for (letters, before) in SAMPLE {
                let request = request(letters, mode, after(before), learned.clone());
                let written = answer(&request).remove(0);
                let mut typed: Session = serde_json::from_value(request["state"].clone()).unwrap();
                typed.mode = mode;
                typed.set_learned(serde_json::from_value(learned.clone()).unwrap());
                typed.append(&written.roman.to_lowercase());
                let expected = typed.candidates().into_iter().find(|t| mode == NEPALI_ENGLISH || native(t));
                assert_eq!(Some(written.text), expected, "{before} {letters} in mode {mode}");
            }
        }
    }
}

#[test]
fn a_joined_ending_is_part_of_the_word() {
    assert_eq!(swipe("nepalko", ALL_NEPALI, "")[0].text, "नेपालको");
}

#[test]
fn another_reading_of_the_letters_is_beside_the_word() {
    assert_eq!(texts(&swipe("pani", ALL_NEPALI, ""))[..2], ["पनि", "पानी"]);
    assert_eq!(texts(&swipe("pani", ALL_NEPALI, "tato"))[..2], ["पानी", "पनि"]);
}

#[test]
fn a_learned_word_is_written() {
    for mode in [NEPALI_ENGLISH, ALL_NEPALI] {
        assert_eq!(answer(&request("pani", mode, after(""), json!({"pani": "पानी"})))[0].text, "पानी");
    }
    // Also for a name that the English list writes with capitals.
    let learned = json!({"whatsapp": "ह्वाट्सएप"});
    assert_eq!(answer(&request("whatsapp", NEPALI_ENGLISH, after(""), learned))[0].text, "ह्वाट्सएप");
}

#[test]
fn a_word_learned_for_one_spelling_covers_its_path() {
    let choices = answer(&request("pani", ALL_NEPALI, after(""), json!({"paani": "पानि"})));
    assert_eq!(choices[0], Choice { text: "पानि".into(), roman: "paani".into() });
}

#[test]
fn an_ending_swiped_alone_is_its_own_word() {
    assert_eq!(swipe("ko", NEPALI_ENGLISH, "ram")[0], Choice { text: "को".into(), roman: "ko".into() });
}

#[test]
fn the_word_being_typed_is_the_word_before() {
    let typing = json!({"roman": "tato", "context": [], "selection": 0, "mode": 2});
    assert_eq!(answer(&request("pani", ALL_NEPALI, typing, json!({})))[0].text, "पानी");
}

#[test]
fn all_nepali_writes_an_english_word_in_nepali() {
    for learned in [json!({}), json!({"office": "office"})] {
        let choices = answer(&request("office", ALL_NEPALI, after(""), learned));
        assert_eq!(choices[0].text, "अफिस");
        assert!(texts(&choices).contains(&"office"));
    }
}

#[test]
fn all_nepali_offers_no_other_roman_word() {
    for (letters, before) in SAMPLE {
        let choices = swipe(letters, ALL_NEPALI, before);
        assert!(native(&choices[0].text), "{letters}");
        let roman: Vec<&Choice> = choices.iter().filter(|c| !native(&c.text)).collect();
        assert_eq!(roman.len(), 1, "{letters}");
        assert_eq!(roman[0].text, choices[0].roman);
    }
}

#[test]
fn both_languages_in_one_sentence() {
    assert_eq!(swipe("ma", NEPALI_ENGLISH, "")[0].text, "म");
    assert_eq!(swipe("office", NEPALI_ENGLISH, "ma")[0].text, "office");
    assert_eq!(swipe("janchu", NEPALI_ENGLISH, "ma office")[0].text, "जान्छु");
}

#[test]
fn the_other_language_is_on_the_first_page_when_close() {
    let ranked = |behind: f64| {
        vec![
            found(0.0, "kitab", Word::Nepali("किताब")),
            found(-0.1, "ghar", Word::Nepali("घर")),
            found(-0.2, "ramro", Word::Nepali("राम्रो")),
            found(-0.3, "bholi", Word::Nepali("भोलि")),
            english("computer", -behind),
        ]
    };
    let place = |behind| texts(&order(NEPALI_ENGLISH, &ranked(behind))).iter().position(|t| *t == "computer");
    assert_eq!(place(MARGIN - 0.01), Some(1));
    assert!(place(MARGIN + 0.01) > Some(2));
}

#[test]
fn ten_choices_end_with_the_spelling() {
    let words = ["घर", "राम्रो", "भोलि", "खाना", "नाम", "काम", "दाल", "भात", "हिमाल", "बजार", "साथी"];
    let spellings = ["ghar", "ramro", "bholi", "khana", "nam", "kam", "dal", "bhat", "himal", "bajar", "sathi"];
    let mut ranked = vec![found(0.0, "kitab", Word::Nepali("किताब"))];
    ranked.extend(words.iter().zip(spellings).enumerate().map(|(i, (word, s))| found(-1.0 - i as f64, s, Word::Nepali(word))));
    let choices = order(ALL_NEPALI, &ranked);
    assert_eq!(choices.len(), 10);
    assert_eq!(choices[9], Choice { text: "kitab".into(), roman: "kitab".into() });
}

#[test]
fn the_english_word_with_the_same_letters_is_offered_once() {
    let choices = swipe("man", NEPALI_ENGLISH, "");
    let places: Vec<usize> = texts(&choices).iter().enumerate().filter(|(_, t)| **t == "man").map(|(i, _)| i).collect();
    assert_eq!(choices[0].text, "मन");
    assert_eq!(places.len(), 1, "{choices:?}");
    assert!(places[0] < 3, "{choices:?}");
}

#[test]
fn a_name_is_not_offered_again_in_small_letters() {
    let mut request = request("london", NEPALI_ENGLISH, after(""), json!({}));
    for (case, name) in [("lower", "London"), ("title", "London"), ("upper", "LONDON")] {
        request["case"] = json!(case);
        let choices = answer(&request);
        assert_eq!(choices[0].text, "लन्डन");
        let roman: Vec<&str> = texts(&choices).into_iter().filter(|t| t.eq_ignore_ascii_case("london")).collect();
        assert_eq!(roman, [name], "{case}");
    }
}

#[test]
fn capitals_change_roman_choices_only() {
    let mut request = request("man", NEPALI_ENGLISH, after(""), json!({}));
    let lower = answer(&request);
    request["case"] = json!("title");
    let title = answer(&request);
    assert_eq!(title[0], Choice { text: "मन".into(), roman: "man".into() });
    assert!(title.iter().any(|c| c.text == "Man"));
    assert_eq!(lower.len(), title.len());
    for choice in title.iter().filter(|c| !native(&c.text)) {
        assert_eq!(choice.roman, choice.text);
    }
}

#[test]
fn a_swipe_converts_at_most_four_spellings() {
    for (letters, before) in SAMPLE {
        for mode in [NEPALI_ENGLISH, ALL_NEPALI] {
            CONVERTED.with(|c| c.set(0));
            swipe(letters, mode, before);
            let count = CONVERTED.with(Cell::get);
            assert!((1..=4).contains(&count), "{letters}: {count}");
        }
    }
}

/// What a swipe gives with `words` in My words.
fn with_my_words(letters: &str, mode: u8, learned: serde_json::Value, words: serde_json::Value) -> Vec<Choice> {
    let mut request = request(letters, mode, after(""), learned);
    request["myWords"] = words;
    answer(&request)
}

#[test]
fn a_word_from_my_words_is_written_before_a_learned_one() {
    for mode in [NEPALI_ENGLISH, ALL_NEPALI] {
        let choices = with_my_words("pani", mode, json!({"pani": "पानी"}), json!({"pani": "पानि"}));
        assert_eq!(choices[0].text, "पानि");
        assert!(texts(&choices).contains(&"pani"), "{choices:?}");
        // Saved under another spelling of the same path.
        let choices = with_my_words("pani", mode, json!({"pani": "पानी"}), json!({"paani": "पानि"}));
        assert_eq!(choices[0], Choice { text: "पानि".into(), roman: "paani".into() });
        // With an ending, as when typed.
        assert_eq!(with_my_words("gharko", mode, json!({}), json!({"ghar": "घार"}))[0].text, "घारको");
    }
}

#[test]
fn a_roman_word_from_my_words_is_written_as_saved() {
    let choices = with_my_words("office", NEPALI_ENGLISH, json!({}), json!({"office": "OFFICE-2"}));
    assert_eq!(choices[0], Choice { text: "OFFICE-2".into(), roman: "office".into() });
    assert!(texts(&choices).contains(&"office"), "{choices:?}");
    for (letters, word) in [("iphone", "iPhone"), ("ram", "RAM"), ("london", "London")] {
        let choices = with_my_words(letters, NEPALI_ENGLISH, json!({}), json!({letters: word}));
        assert_eq!(choices[0], Choice { text: word.into(), roman: letters.into() });
    }
    assert_eq!(with_my_words("london", NEPALI_ENGLISH, json!({}), json!({"london": "london"}))[0].text, "london");
    assert_eq!(with_my_words("office", ALL_NEPALI, json!({}), json!({"office": "OFFICE-2"}))[0].text, "अफिस");
}
