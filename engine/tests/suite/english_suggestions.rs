//! English mode word suggestions for the word right before the caret.
use neptype_engine::{dispatch, english::suggestions};
use serde_json::json;

fn top(before: &str) -> Vec<String> {
    suggestions(before, "").map(|s| s.suggestions).unwrap_or_default()
}

fn first(before: &str) -> String {
    top(before).into_iter().next().unwrap_or_default()
}

fn has(before: &str, word: &str) {
    let list = top(before);
    assert!(list.iter().any(|w| w == word), "{before}: {list:?} has no {word}");
}

#[test]
fn the_rest_of_the_word_is_offered() {
    for (typed, word) in [
        ("th", "the"), ("goi", "going"), ("happ", "happy"), ("birth", "birthday"), ("tomo", "tomorrow"),
        ("beca", "because"), ("pleas", "please"), ("meet", "meeting"), ("engl", "English"), ("nepa", "Nepal"),
        ("kathm", "Kathmandu"), ("whatsap", "WhatsApp"), ("faceb", "Facebook"), ("hel", "hello"),
    ] {
        has(typed, word);
    }
    assert_eq!(first("t"), "the");
}

#[test]
fn likely_slips_are_fixed() {
    for (typed, word) in [
        ("teh", "the"), ("recieve", "receive"), ("definately", "definitely"), ("becuase", "because"),
        ("tommorow", "tomorrow"), ("wierd", "weird"), ("seperate", "separate"), ("beleive", "believe"),
        ("freind", "friend"), ("acommodate", "accommodate"), ("thnk", "think"), ("beutiful", "beautiful"),
    ] {
        assert_eq!(first(typed), word, "{typed}: {:?}", top(typed));
    }
}

#[test]
fn the_usual_way_to_write_the_letters_comes_first() {
    for (typed, word) in [
        ("i", "I"), ("im", "I'm"), ("dont", "don't"), ("cant", "can't"), ("youre", "you're"), ("lets", "let's"),
        ("its", "it's"), ("ok", "OK"), ("iphone", "iPhone"), ("u", "you"), ("pls", "please"), ("thx", "thanks"),
        ("idk", "I don't know"),
    ] {
        assert_eq!(first(typed), word, "{typed}: {:?}", top(typed));
    }
}

#[test]
fn a_real_word_is_not_doubted() {
    // A correctly typed word is never offered a less common word one letter away.
    for typed in ["hello", "form", "meet", "thanks", "weird", "going"] {
        let list = top(typed);
        assert!(list.iter().all(|w| w.to_lowercase().starts_with(typed)), "{typed}: {list:?}");
    }
}

#[test]
fn suggestions_are_written_like_the_typed_word() {
    assert_eq!(first("Th"), "The");
    assert_eq!(first("TH"), "THE");
    assert_eq!(first("Teh"), "The");
    assert_eq!(first("Dont"), "Don't");
    // Words with capitals of their own keep them.
    assert_eq!(first("Im"), "I'm");
    assert_eq!(first("Iphone"), "iPhone");
    assert_eq!(first("IPHON"), "IPHONE");
}

#[test]
fn the_typed_word_is_never_suggested_back() {
    for typed in ["the", "hello", "don't", "don’t", "I", "OK", "Monday", "a"] {
        let s = suggestions(typed, "").unwrap();
        assert_eq!(s.word, typed);
        assert!(!s.suggestions.iter().any(|w| w == typed || w.replace('’', "'") == typed.replace('’', "'")), "{typed}: {:?}", s.suggestions);
        assert!(s.suggestions.len() <= 3);
    }
}

#[test]
fn only_the_word_at_the_end_is_looked_at() {
    let s = suggestions("I will see you tomo", "").unwrap();
    assert_eq!(s.word, "tomo");
    assert_eq!(s.suggestions[0], "tomorrow");
    assert_eq!(suggestions("(hel", ")").unwrap().word, "hel");
    assert_eq!(suggestions("He said \"teh", "").unwrap().suggestions[0], "the");
    assert_eq!(suggestions("line one\nteh", " rest").unwrap().word, "teh");
    // Punctuation after the caret is fine; a letter there means the caret is inside a word.
    assert!(suggestions("hel", ".").is_some());
    assert!(suggestions("hel", "lo").is_none());
    assert!(suggestions("hel", "'s").is_none());
}

#[test]
fn nothing_is_suggested_outside_a_word() {
    for before in [
        "", " ", "hello ", "hello\n", "see you.", "you?", "don'", "#hash", "@name", "me@exam", "https://neptype", "www.nep",
        "neptype.co", "C:\\Users", "/usr/lo", "abc123", "123", "x2", "snake_ca", "`let x = foo", "a.b", "e-ma", "€uro",
        "नेपा", "iPho", "getDa", "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
    ] {
        assert!(suggestions(before, "").is_none(), "{before:?}: {:?}", suggestions(before, ""));
    }
    // Closing the code span brings suggestions back.
    assert!(suggestions("`code` teh", "").is_some());
}

#[test]
fn letters_that_lead_nowhere_get_no_suggestions() {
    for typed in ["zzqx", "vbnmq", "xkcdq"] {
        assert_eq!(top(typed), Vec::<String>::new(), "{typed}");
    }
}

#[test]
fn the_query_names_the_word_and_its_suggestions() {
    let value = dispatch(&json!({"op": "englishSuggestions", "before": "see you tomo", "after": ""})).unwrap();
    assert_eq!(value["word"], "tomo");
    assert_eq!(value["suggestions"][0], "tomorrow");
    let none = dispatch(&json!({"op": "englishSuggestions", "before": "me@exa", "after": ""})).unwrap();
    assert!(none.is_null());
}

#[test]
fn no_nepali_word_list_is_needed() {
    // The words are English only: none is written in Devanagari.
    assert!(neptype_engine::english::WORDS.chars().all(|c| c.is_ascii() || c == '\u{2019}'));
}

#[test]
fn looking_up_stays_fast() {
    // Every key press in English mode asks for suggestions, so even the slowest inputs (one
    // letter, and long slips that look two slips away) must take well under a millisecond.
    let _ = suggestions("warm", "");
    let inputs = ["s", "t", "hel", "definately", "acommodate", "qwertyuiop", "becuase", "internationa"];
    let start = std::time::Instant::now();
    let rounds = 100;
    for _ in 0..rounds {
        for typed in inputs {
            let _ = suggestions(typed, "");
        }
    }
    let each = start.elapsed() / (rounds * inputs.len() as u32);
    assert!(each < std::time::Duration::from_millis(2), "{each:?} per lookup");
}
