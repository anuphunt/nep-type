use neptype_engine::{core::Session, dispatch};
use serde_json::{json, Value};

#[test]
fn session_trace_and_final_suggestions_match_each_step() {
    let append = json!({"op":"append","text":"nep"});
    let cycle = json!({"op":"cycle","delta":1});
    let cancel = json!({"op":"cancel"});
    for actions in [
        vec![],
        vec![append.clone()],
        vec![append.clone(), cycle.clone()],
        vec![append, cycle, cancel],
    ] {
        let response = dispatch(&json!({"op":"session","actions":actions})).unwrap();
        let mut session = Session::default();
        let check = |session: &Session, value: &Value| {
            assert_eq!(value["candidates"], json!(session.candidates()));
            assert_eq!(value["markedText"], session.marked());
        };
        assert_eq!(response["trace"].as_array().unwrap().len(), actions.len());
        for (i, action) in actions.iter().enumerate() {
            match action["op"].as_str().unwrap() {
                "append" => {
                    session.append("nep");
                }
                "cycle" => session.cycle(1),
                "cancel" => {
                    session.cancel();
                }
                _ => unreachable!(),
            }
            check(&session, &response["trace"][i]);
        }
        check(&session, &response);
    }
}

#[test]
fn empty_batch_keeps_out_of_range_selection_clamped() {
    let session = Session {
        roman: "nep".into(),
        selection: 9999,
        ..Session::default()
    };
    let response = dispatch(&json!({"op":"session","state":session})).unwrap();
    assert_eq!(response["markedText"], session.candidates().last().unwrap().as_str());
}

#[test]
fn localized_digit_preserves_composing_text_and_suggestions() {
    let response = dispatch(&json!({
        "op": "session", "mode": 2,
        "actions": [{"op": "append", "text": "5", "localizeDigit": true}]
    })).unwrap();
    assert_eq!(response["composingText"], "५");
    let mixed = dispatch(&json!({
        "op": "session", "mode": 0,
        "actions": [{"op": "append", "text": "5", "localizeDigit": true}]
    })).unwrap();
    assert_eq!(mixed["composingText"], "5", "Nepali + EN keeps 0-9");
    assert_eq!(response["candidates"], response["trace"][0]["candidates"]);
    assert_eq!(response["markedText"], response["trace"][0]["markedText"]);
}

#[test]
#[ignore = "manual timing comparison"]
fn time_single_action_requests() {
    let requests = ["n", "ne", "nep", "nepa", "nepal"].map(|word|
        json!({"op":"session","actions":[{"op":"append","text":word}]}));
    for _ in 0..6 {
        let start = std::time::Instant::now();
        for _ in 0..200 {
            for request in &requests {
                std::hint::black_box(dispatch(request).unwrap());
            }
        }
        eprintln!("1000 requests: {:?}", start.elapsed());
    }
}
