use neptype_engine::{core::*, dispatch};
use serde_json::{json, Value};

fn word(source: &str, index: usize) -> Value {
    serde_json::to_value(tokens(source).remove(index)).unwrap()
}
/// A pad request that picks पानी for the word "pani".
fn pick(source: &str, caret: usize) -> Value {
    dispatch(&json!({"op":"pad","source":source,"mode":0,"caret":caret,"choice":"पानी","token":word(source,1)}))
        .unwrap()
}
fn pad(state: &Value, request: Value) -> Value {
    let mut request = request;
    request["state"] = state.clone();
    dispatch(&request).unwrap()
}
fn compose(state: &Value, actions: Value) -> Value {
    pad(state, json!({"op":"composer","actions":actions}))
}

#[test]
fn a_choice_at_the_end_of_its_word_adds_one_space() {
    let response = pick("ma pani", 7);
    assert_eq!(response["source"], "ma pani ");
    assert_eq!(response["caret"], 8);
    assert_eq!(response["rendered"]["text"], "म पानी ");
    let undone = pad(&response["state"], json!({"op":"pad","source":"ma pani ","mode":0,"caret":8,"operation":"undo"}));
    assert_eq!(undone["source"], "ma pani");
    assert_eq!(undone["rendered"]["text"], "म पनि");
}

#[test]
fn a_word_without_a_caret_or_with_text_after_it_keeps_its_place() {
    // Whitespace already follows the word.
    let spaced = dispatch(&json!({"op":"pad","source":"ma pani ","mode":0,"caret":7,"choice":"पानी","token":word("ma pani ",1)})).unwrap();
    assert_eq!(spaced["source"], "ma pani ");
    assert!(spaced.get("caret").is_none());
    // The caret is inside the word, and another word follows it.
    for (caret, source) in [(5, "ma pani cha"), (7, "ma pani cha")] {
        let response = dispatch(&json!({"op":"pad","source":source,"mode":0,"caret":caret,"choice":"पानी","token":word(source,1)})).unwrap();
        assert_eq!(response["source"], source, "caret {caret}");
        assert!(response.get("caret").is_none(), "caret {caret}");
        assert_eq!(response["rendered"]["text"], "म पानी छ");
    }
    // A caller that passes no caret keeps the old behavior.
    let mut composer = Composer::default();
    composer.set_source("ma pani".into());
    composer.choose(&tokens("ma pani").remove(1), "पानी".into());
    assert_eq!(composer.current.source, "ma pani");
    assert_eq!(composer.rendered().text, "म पानी");
}

#[test]
fn utf16_offsets_place_the_space_after_the_word() {
    let source = "👋 ma pani";
    assert_eq!(tokens(source)[1].start, 6);
    let response = pick(source, 10);
    assert_eq!(response["source"], "👋 ma pani ");
    assert_eq!(response["caret"], 11);
    assert_eq!(response["rendered"]["text"], "👋 म पानी ");
}

#[test]
fn a_mark_after_the_word_keeps_its_space_out() {
    // The word ends at the full stop, so the pick adds nothing.
    let response = dispatch(&json!({"op":"pad","source":"ma.","mode":0,"caret":2,"choice":"म","token":word("ma.",0)})).unwrap();
    assert_eq!(response["source"], "ma.");
    assert!(response.get("caret").is_none());
    assert_eq!(response["rendered"]["text"], "म।");
}

#[test]
fn a_pick_before_a_new_line_writes_its_space() {
    let source = "ma pani\ncha";
    let response = dispatch(&json!({"op":"pad","source":source,"mode":0,"caret":7,"choice":"पानी","token":word(source,1)})).unwrap();
    assert_eq!(response["source"], "ma pani \ncha");
    assert_eq!(response["caret"], 8);
    let typed = pad(&response["state"], json!({"op":"pad","source":"ma pani .\ncha","mode":0,"caret":9}));
    assert_eq!(typed["source"], "ma pani.\ncha");
    assert_eq!(typed["caret"], 8);
}

#[test]
fn a_space_after_the_added_space_is_not_doubled() {
    let response = pick("ma pani", 7);
    let typed = pad(&response["state"], json!({"op":"pad","source":"ma pani  ","mode":0,"caret":9}));
    assert_eq!(typed["source"], "ma pani ");
    assert_eq!(typed["caret"], 8);
    // The same text, so the pick and its space stay one undo step.
    let undone = pad(&typed["state"], json!({"op":"pad","source":"ma pani ","mode":0,"caret":8,"operation":"undo"}));
    assert_eq!(undone["source"], "ma pani");
}

#[test]
fn a_mark_typed_after_the_space_takes_its_place() {
    for mark in ['.', ',', '?', '!', ';', ':', ')', '।'] {
        let response = pick("ma pani", 7);
        let typed = pad(&response["state"], json!({"op":"pad","source":format!("ma pani {mark}"),"mode":0,"caret":9}));
        assert_eq!(typed["source"], format!("ma pani{mark}"), "{mark}");
        assert_eq!(typed["caret"], 8, "{mark}");
    }
    // Other text keeps the space, and spends the mark rule with it.
    let response = pick("ma pani", 7);
    let typed = pad(&response["state"], json!({"op":"pad","source":"ma pani c","mode":0,"caret":9}));
    assert_eq!(typed["source"], "ma pani c");
    let later = pad(&typed["state"], json!({"op":"pad","source":"ma pani c .","mode":0,"caret":11}));
    assert_eq!(later["source"], "ma pani c .");
}

#[test]
fn a_redraw_without_an_edit_keeps_the_mark_rule() {
    let response = pick("ma pani", 7);
    let same = pad(&response["state"], json!({"op":"pad","source":"ma pani ","mode":0,"caret":8}));
    let typed = pad(&same["state"], json!({"op":"pad","source":"ma pani .","mode":0,"caret":9}));
    assert_eq!(typed["source"], "ma pani.");
}

#[test]
fn composer_actions_carry_the_caret_and_the_space() {
    let response = compose(&Value::Null, json!([
        {"op":"source","text":"ma pani","caret":7},
        {"op":"choose","token":word("ma pani",1),"value":"पानी","caret":7}
    ]));
    assert_eq!(response["state"]["current"]["source"], "ma pani ");
    assert_eq!(response["caret"], 8);
    let typed = compose(&response["state"], json!([{"op":"source","text":"ma pani .","caret":9}]));
    assert_eq!(typed["state"]["current"]["source"], "ma pani.");
    assert_eq!(typed["caret"], 8);
    let undone = compose(&typed["state"], json!([{"op":"undo"}]));
    assert_eq!(undone["state"]["current"]["source"], "ma pani ");
    // The pick and the space it brought are one step.
    let undone = compose(&undone["state"], json!([{"op":"undo"}]));
    assert_eq!(undone["state"]["current"]["source"], "ma pani");
    assert_eq!(undone["state"]["current"]["overrides"], json!({}));
}

