//! Whole words offered while one is being typed. Examples are not taken from evaluation/realtext.
use neptype_engine::{completions::completions, core, dispatch};
use serde_json::json;

fn has(typed: &str, word: &str) {
    let list = completions(typed, 0);
    assert!(list.iter().any(|w| w == word), "{typed}: {list:?} has no {word}");
}

#[test]
fn everyday_words_are_offered_early() {
    for (typed, word) in [
        ("namas", "नमस्ते"), ("dhany", "धन्यवाद"), ("bho", "भोलि"), ("pari", "परिवार"), ("bidy", "विद्यालय"),
        ("janm", "जन्मदिन"), ("tark", "तरकारी"), ("kath", "काठमाडौँ"), ("asp", "अस्पताल"), ("khu", "खुसी"),
        ("mal", "मलाई"), ("ekd", "एकदम"), ("chah", "चाहिन्छ"),
    ] {
        has(typed, word);
    }
}

#[test]
fn the_word_people_write_comes_before_its_bare_stem() {
    for (typed, word, stem) in [("garira", "गरिरहेको", "गरिरहे"), ("bhaira", "भइरहेको", "भइरहे")] {
        has(typed, word);
        assert!(!completions(typed, 0).iter().any(|w| w == stem), "{typed}");
    }
    // A stem that is a word of its own still leads its forms.
    assert_eq!(completions("nepa", 0)[0], "नेपाल");
}

#[test]
fn an_h_left_out_as_it_is_said() {
    for (typed, word) in [("bain", "बहिनी"), ("kail", "कहिले")] {
        has(typed, word);
    }
}

#[test]
fn a_whole_word_with_its_h_left_out_offers_the_full_word() {
    for (typed, word, read) in [("baini", "बहिनी", "बैनी"), ("pailo", "पहिलो", "पाइलो"), ("kaile", "कहिले", "कैले")] {
        let choices = core::candidates(typed);
        assert_eq!(choices[0], word, "{typed}: {choices:?}");
        assert!(choices.iter().any(|c| c == read) && choices.iter().any(|c| c == typed), "{typed}: {choices:?}");
    }
    // A common word read from the letters themselves stays first.
    for (typed, word) in [("paila", "पाइला"), ("mailo", "मैलो"), ("bhailo", "भैलो")] {
        assert_eq!(core::candidates(typed)[0], word, "{typed}");
    }
}

#[test]
fn a_word_that_starts_with_an_english_one() {
    for typed in ["motorsa", "motorsai"] {
        has(typed, "मोटरसाइकल");
    }
    // In All Nepali; Nepali + EN keeps a finished English word quiet.
    for typed in ["motor", "motors"] {
        assert!(completions(typed, 2).iter().any(|w| w == "मोटरसाइकल"), "{typed}");
        assert_eq!(completions(typed, 0), Vec::<String>::new(), "{typed}");
    }
}

#[test]
fn everyday_words_beside_official_words_and_place_names() {
    assert!(["कान्छा", "कान्छी"].contains(&completions("kanch", 0)[0].as_str()));
    assert_eq!(completions("prash", 0), ["प्रशासन", "प्रश्न"]);
    // The place is still reached with one more letter.
    has("kanchanp", "कंचनपुर");
}

#[test]
fn no_stray_nasal_at_the_end() {
    assert_eq!(completions("kinabh", 0), ["किनभने"]);
    has("tapa", "तपाईं");
}

#[test]
fn one_spelling_of_a_word_but_both_of_two_words() {
    let list = completions("tapa", 0);
    assert_eq!(list[0], "तपाईं");
    assert_eq!(list.iter().filter(|w| w.starts_with("तपाई")).count(), 1, "{list:?}");
    has("sakin", "सकिनँ");
}

#[test]
fn spelled_as_the_engine_writes_the_whole_word() {
    for (typed, word, formal) in [("sunda", "सुन्दर", "सुंदर"), ("jindag", "जिन्दगी", "जिंदगी"), ("sancha", "संचालन", "सञ्चालन"), ("saha", "सहर", "शहर")] {
        has(typed, word);
        assert!(!completions(typed, 0).iter().any(|w| w == formal), "{typed}");
    }
}

#[test]
fn nothing_for_short_english_or_literal_input() {
    for typed in ["", "n", "na", "school", "love", "iPhone", "getData", "NASA", "a1b", "nam.", "na@x", "नमस"] {
        assert_eq!(completions(typed, 0), Vec::<String>::new(), "{typed}");
    }
    assert_eq!(completions("namas", 1), Vec::<String>::new());
    assert!(completions("comp", 0).iter().all(|w| !w.starts_with('स')));
    assert_eq!(completions("Namas", 2), completions("namas", 2));
}

#[test]
fn few_distinct_and_never_an_existing_choice() {
    for typed in ["nam", "nepa", "nepal", "garn", "hajur", "kath", "sath", "pra", "timi", "mero", "bis", "ghar", "samac", "uni"] {
        let list = completions(typed, 0);
        let choices = core::candidates(typed);
        assert!(list.len() <= 2, "{typed}: {list:?}");
        assert!(list.iter().all(|w| core::native(w) && !choices.contains(w)), "{typed}: {list:?}");
        assert!(list.len() < 2 || list[0] != list[1]);
    }
}

#[test]
fn choices_and_space_do_not_change() {
    let choices = core::candidates("namas");
    let session = json!({"op": "session", "actions": [{"op": "append", "text": "namas"}, {"op": "commit"}]});
    let before = dispatch(&session).unwrap();
    assert_eq!(dispatch(&json!({"op": "completions", "source": "namas", "mode": 0})).unwrap(), json!(completions("namas", 0)));
    assert_eq!(core::candidates("namas"), choices);
    assert_eq!(dispatch(&session).unwrap(), before);
    assert!(!choices.iter().any(|w| w == "नमस्ते"));
}

#[test]
fn a_listed_misspelling_does_not_move_its_word_up() {
    // Issue 352: stithi and paristithi are read as स्थिति and परिस्थिति without making those
    // everyday words, so the completions are as they were before.
    assert_eq!(completions("sthi", 0), ["स्थित", "स्थिति"]);
    assert_eq!(completions("paris", 0), ["परिषद्", "परिसर"]);
    assert_eq!(completions("paristh", 0), ["परिस्थिति", "पारिस्थितिक"]);
}

#[test]
fn aushadi_alias_leaves_unfinished_word_completions_unchanged() {
    assert_eq!(completions("aus", 0), ["औसत", "औषधि"]);
    assert_eq!(completions("ausa", 0), ["औसत", "औषधि"]);
    for typed in ["aush", "ausad", "aushad", "ausadh", "aushadh"] {
        assert_eq!(completions(typed, 0), ["औषधि", "औषधीय"], "{typed}");
    }
}
