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

fn lookup(before: &str, extra: serde_json::Value) -> serde_json::Value {
    let mut request = json!({"op": "englishSuggestions", "before": before, "after": ""});
    request.as_object_mut().unwrap().extend(extra.as_object().unwrap().clone());
    dispatch(&request).unwrap()
}

fn correction(before: &str, mode: u8) -> Option<String> {
    lookup(before, json!({"mode": mode})).get("correction").and_then(|v| v.as_str()).map(str::to_string)
}

#[test]
fn autocorrect_mode_defaults_to_english_and_response_carries_optional_correction() {
    let omitted = dispatch(&json!({"op": "englishSuggestions", "before": "teh", "after": ""})).unwrap();
    let explicit = dispatch(&json!({"op": "englishSuggestions", "before": "teh", "after": "", "mode": 1})).unwrap();
    assert_eq!(omitted, explicit);
    assert_eq!(omitted["word"], "teh");
    assert_eq!(omitted["suggestions"][0], "the");
    assert_eq!(omitted["correction"], "the");
    assert_eq!(lookup("teh", json!({"mode": 0}))["correction"], "the");
    let all_nepali = lookup("teh", json!({"mode": 2}));
    assert_eq!(all_nepali["word"], "teh");
    assert!(all_nepali.get("correction").is_none());
    // No candidate: correction is absent, not null.
    let form = lookup("form", json!({}));
    assert!(form.get("correction").is_none());
    // Suggestions without a word return null as before.
    assert!(dispatch(&json!({"op": "englishSuggestions", "before": "me@exa", "after": ""})).unwrap().is_null());
}

#[test]
fn autocorrect_handles_case_slips_and_keeps_intentional_words() {
    for (typed, expected) in [
        ("teh", "the"), ("Teh", "The"), ("dont", "don't"), ("Dont", "Don't"),
        ("i", "I"), ("thier", "their"),
    ] {
        for mode in [1, 0] {
            assert_eq!(correction(typed, mode).as_deref(), Some(expected), "{typed} mode {mode}");
        }
    }
    for word in ["form", "from", "u", "thx", "API", "iPhone", "NepType", "hel", "wich", "awng"] {
        for mode in [1, 0] {
            assert_eq!(correction(word, mode), None, "{word} mode {mode}");
        }
    }
    let wich = lookup("wich", json!({}));
    assert_eq!(wich["suggestions"], json!(["which", "with", "rich"]));
    assert!(wich.get("correction").is_none());
    let awng = lookup("awng", json!({}));
    assert_eq!(awng["suggestions"][0], "awing");
    assert!(awng.get("correction").is_none());
}

#[test]
fn protected_tokens_and_literal_contexts_never_correct() {
    for before in [
        "https://teh.com", "me@teh", "`teh`", "src/teh", "#teh", "word 123teh", "३teh",
        "नेपालीteh", "C:\\teh", "`code teh",
    ] {
        for mode in [1, 0] {
            assert_eq!(correction(before, mode), None, "{before} mode {mode}");
        }
    }
    assert_eq!(correction("`code` teh", 1).as_deref(), Some("the"));
    assert!(dispatch(&json!({"op": "englishSuggestions", "before": "teh", "after": "s"})).unwrap().is_null());
}

#[test]
fn line_parity_allows_ordinary_context_and_protects_long_code_spans() {
    // Existing clipped context with no visible backtick still corrects.
    for mode in [1, 0] {
        let value = lookup("ordinary existing message teh", json!({"mode": mode, "clippedBefore": true}));
        assert_eq!(value["correction"], "the", "mode {mode}");
    }
    // Visible unmatched backtick suppresses; exact line-start parity decides.
    assert_eq!(correction("`open teh", 1), None);
    assert_eq!(correction("closed `open teh", 1), None);
    assert_eq!(correction("`closed` teh", 1).as_deref(), Some("the"));
    assert_eq!(correction("line\n`open teh", 1), None);
    assert_eq!(correction("line\n`closed` teh", 1).as_deref(), Some("the"));
    let clipped_open = lookup("clipped `open teh", json!({"mode": 0, "clippedBefore": true}));
    assert!(clipped_open.get("correction").is_none());

    // A long span typed through the keyboard is tracked from its opening backtick even when
    // the available host suffix no longer shows it.
    let state = dispatch(&json!({"op": "lineState", "action": "seed", "before": "", "clippedBefore": false})).unwrap();
    assert_eq!(state["inside"], false);
    let typed = format!("`{}", "abcdefghij".repeat(6));
    let opened = dispatch(&json!({"op": "lineState", "action": "append", "state": state, "text": typed})).unwrap();
    assert_eq!(opened["inside"], true);
    let visible_suffix = format!("{} teh", "abcdefghij".repeat(2));
    let clipped = lookup(&visible_suffix, json!({"mode": 0, "clippedBefore": true, "lineState": opened}));
    assert!(clipped.get("correction").is_none());
    let full_long = format!("{} teh", "a".repeat(60));
    assert_eq!(correction(&format!("`{full_long}"), 1), None);
    let closed = dispatch(&json!({"op": "lineState", "action": "append", "state": opened, "text": "`"})).unwrap();
    assert_eq!(closed["inside"], false);
    let after_close = format!("{}` teh", "a".repeat(60));
    let allowed = lookup(&after_close, json!({"mode": 1, "clippedBefore": true, "lineState": closed}));
    assert_eq!(allowed["correction"], "the");

    // Backspace updates parity from the tracked state.
    let removed = dispatch(&json!({"op": "lineState", "action": "backspace", "state": opened, "removed": "`"})).unwrap();
    assert_eq!(removed["inside"], false);
}

#[test]
fn nepali_guard_protects_words_names_places_and_chat_in_both_modes() {
    for mode in [1, 0] {
        for word in [
            "sita", "binod", "didi", "jasto", "ramesh", "suresh", "kathmandu", "nepal",
            "nepali", "pokhara", "dipesh", "bikash", "pani", "hunxa", "monday", "tuesday",
            "december",
        ] {
            assert_eq!(correction(word, mode), None, "{word} mode {mode}");
        }
        for word in ["sita", "binod", "didi", "jasto"] {
            let value = lookup(word, json!({"mode": mode}));
            assert_eq!(value["word"], word);
        }
    }
    // All Nepali never returns an English correction.
    assert_eq!(correction("teh", 2), None);
    assert_eq!(correction("dont", 2), None);
    // Nepali context suppresses an unknown Roman token in Nepali + EN only.
    assert_eq!(correction("ma ghar wrold", 0), None);
    assert_eq!(correction("ma ghar wrold", 1).as_deref(), Some("world"));
    for word in ["khaen", "ghamle"] {
        assert_eq!(correction(word, 0), None, "{word}");
    }
    // Existing Devanagari text beside the new word is Nepali context too.
    assert_eq!(correction("म घर wrold", 0), None);
    // Real English words with sentence-start capitals stay as typed.
    for (typed, wrong) in [("Well", "We'll"), ("Its", "It's"), ("Actions", "Action")] {
        assert_eq!(correction(typed, 1), None, "{typed} must not become {wrong}");
    }
}

#[test]
fn session_reseed_uses_visible_line_parity() {
    let mut session = neptype_engine::core::Session::default();
    session.reseed_line("clipped `code ", true);
    assert!(session.code_before_token);
    session.reseed_line("clipped code ", true);
    assert!(!session.code_before_token);
    session.reseed_line("`closed` ", false);
    assert!(!session.code_before_token);
}

#[test]
fn nepali_en_says_which_suggestions_belong_in_its_bar() {
    let ask = |before: &str, mode: u8| dispatch(&json!({"op":"englishSuggestions","before":before,"after":"","mode":mode})).unwrap();
    let its = ask("its", 0);
    assert_eq!(its["nepaliEnglish"], json!(["it's"]));
    assert_eq!(its["suggestions"], json!(["it's", "itself"]));
    assert!(its.get("correction").is_none());
    let told = dispatch(&json!({"op":"englishSuggestions","before":"hello, london","after":"","mode":0,"written":"लन्डन"})).unwrap();
    for answer in [told, ask("pani", 0), ask("the", 0), ask("its", 1), ask("its", 2), ask("teh", 0)] {
        assert!(answer.get("nepaliEnglish").is_none(), "{answer}");
    }
}
