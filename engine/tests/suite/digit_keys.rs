use neptype_engine::{core::Session, dispatch};
use serde_json::json;

const ASCII: &str = "0123456789";
const NEPALI: &str = "०१२३४५६७८९";

#[test]
fn digit_layout_uses_mode_field_preference_and_composition() {
    for mode in [0, 1, 2] {
        let mut session = Session { mode, ..Session::default() };
        assert_eq!(session.digit_keys("", false, false, false), ASCII);
        assert_eq!(session.digit_keys("", true, true, false), ASCII);
        // Only All Nepali types Nepali digits: Nepali + EN and English keep 0–9.
        let expected = if mode == 2 { NEPALI } else { ASCII };
        assert_eq!(session.digit_keys("", true, false, false), expected);
        for roman in [".", ":", "+", "-", "(717)"] {
            session.roman = roman.into();
            assert_eq!(session.digit_keys("३.", true, false, false), expected);
        }
        for roman in ["ram", "covid", "ram123@", "`123"] {
            session.roman = roman.into();
            assert_eq!(session.digit_keys(roman, true, false, false), ASCII);
        }
        session.roman.clear();
        assert_eq!(session.digit_keys("email123@", true, false, false), ASCII);
        assert_eq!(session.digit_keys("`a value ", true, false, false), ASCII);
        assert_eq!(session.digit_keys("`a value` ", true, false, false), expected);
    }
    let mut code = Session { mode: 2, code_before_token: true, ..Session::default() };
    assert_eq!(code.digit_keys("", true, false, true), ASCII);
    code.append("`");
    assert_eq!(code.digit_keys("`previous `", true, false, false), NEPALI);
}

fn ascii_digits(text: &str) -> String {
    text.chars().map(|c| match c {
        '०'..='९' => char::from_u32('0' as u32 + (c as u32 - '०' as u32)).unwrap(),
        c => c,
    }).collect()
}

// Replay digit taps and the Android append-or-commit path against the same
// sessions that the keyboard uses. This does not emulate an InputConnection.
fn replay(input: &str, enabled: bool, mode: u8, literal_field: bool) -> String {
    let mut session = Session { mode, ..Session::default() };
    let mut committed = String::new();
    for key in input.chars() {
        let mut localize = false;
        if key.is_ascii_digit() {
            let before = format!("{committed}{}", session.roman);
            let layout = dispatch(&json!({
                "op": "digitKeys", "state": session, "before": before,
                "enabled": enabled, "literalField": literal_field,
            })).unwrap();
            localize = layout.as_str().unwrap() == NEPALI;
        }
        let reply = dispatch(&json!({
            "op": "session", "state": session, "actions": [{
                "op": "append", "text": key.to_string(), "localizeDigit": localize,
            }],
        })).unwrap();
        if !literal_field && reply["trace"][0]["accepted"] == true {
            session = serde_json::from_value(reply["state"].clone()).unwrap();
        } else {
            if let Some(word) = session.commit(key == ' ', key == ' ') {
                committed.push_str(&word);
            }
            committed.push(key);
        }
    }
    committed.push_str(&session.commit(false, false).unwrap_or_default());
    committed
}

#[test]
fn digit_taps_keep_literal_text_and_localize_numeric_sequences() {
    for mode in [0, 2] {
        for text in ["ram123@example.com", "covid19", "`ram1 ghar`", "`3.5 and 42`",
                     "123ram@example.com", "5kg", "4G", "2nd", "123@example.com"] {
            assert_eq!(replay(text, true, mode, false), text);
            assert_eq!(replay(text, false, mode, false), text);
        }
        for (typed, localized) in [
            ("3.5", "३.५"), ("10:30", "१०:३०"),
            ("+1 (717) 555-0100", "+१ (७१७) ५५५-०१००"),
            ("3 baje", "३ बजे"), ("3baje", "३बजे"), ("`42` 7", "`42` ७"),
            ("`unfinished 3\n5", "`unfinished 3\n५"),
        ] {
            let expected = if mode == 2 { localized.to_string() } else { ascii_digits(localized) };
            assert_eq!(replay(typed, true, mode, false), expected, "{typed} mode {mode}");
        }
        assert_eq!(replay("3 baje", false, mode, false), "3 बजे");
    }
    // Nepali + EN keeps 0–9 even with the switch on.
    assert_eq!(replay("3 baje", true, 0, false), "3 बजे");
    let text = "ram123@example.com 3.5 10:30 +1 (717) 555-0100";
    assert_eq!(replay(text, true, 1, false), text);
    assert_eq!(replay(text, true, 0, true), text);
    assert_eq!(replay(text, true, 2, true), text);
}

#[test]
fn digits_stay_localized_next_to_common_symbols() {
    for mode in [0, 2] {
        for (typed, localized) in [
            ("2083/08/29", "२०८३/०८/२९"),
            ("50%", "५०%"),
            ("5?", "५?"),
            ("$50", "$५०"),
        ] {
            let expected = if mode == 2 { localized } else { typed };
            assert_eq!(replay(typed, true, mode, false), expected, "{typed} mode {mode}");
            assert_eq!(replay(typed, false, mode, false), typed);
            assert_eq!(replay(typed, true, 1, false), typed);
            assert_eq!(replay(typed, true, mode, true), typed);
        }
    }
}

#[test]
fn a_clipped_line_does_not_treat_a_lone_visible_closer_as_an_opener() {
    let session = Session { mode: 2, ..Session::default() };
    assert_eq!(session.digit_keys("clipped code` ", true, false, true), NEPALI);
    assert_eq!(session.digit_keys("clipped\n`new code ", true, false, true), ASCII);
    assert_eq!(session.digit_keys("`old line\n", true, false, false), NEPALI);
}

#[test]
fn only_the_active_numeric_composition_is_provisional() {
    let mut mixed = Session::default();
    assert!(mixed.append_key("5", true));
    assert_eq!(mixed.composing_text(), "5", "Nepali + EN keeps 0-9");
    let mut session = Session { mode: 2, ..Session::default() };
    assert!(session.append_key("5", true));
    assert_eq!(session.roman, "5");
    assert_eq!(session.composing_text(), "५");
    assert!(session.append("k"));
    assert_eq!(session.composing_text(), "5k");
    assert!(session.backspace());
    assert_eq!(session.composing_text(), "५");
    assert_eq!(session.commit(false, false).as_deref(), Some("५"));
    // Old text (including pasted text) is not part of the next composition.
    assert!(session.append("g"));
    assert_eq!(session.composing_text(), "g");
    session.reset();
    assert!(session.append_key("2", true));
    assert!(session.backspace());
    assert!(session.append("3"));
    assert_eq!(session.composing_text(), "3");
}

#[test]
fn without_a_saved_choice_only_all_nepali_types_nepali_digits() {
    for (mode, default, keys) in [(0, false, ASCII), (1, false, ASCII), (2, true, NEPALI)] {
        assert_eq!(dispatch(&json!({"op": "nepaliDigitsDefault", "mode": mode})).unwrap(), json!(default));
        let state = Session { mode, ..Session::default() };
        let layout = |extra: serde_json::Value| {
            let mut request = json!({"op": "digitKeys", "state": state, "before": ""});
            request.as_object_mut().unwrap().extend(extra.as_object().unwrap().clone());
            dispatch(&request).unwrap()
        };
        assert_eq!(layout(json!({})), json!(keys), "mode {mode}");
        assert_eq!(layout(json!({"enabled": null})), json!(keys), "mode {mode}");
        // A saved choice applies only in All Nepali: Nepali + EN and English always keep 0–9.
        assert_eq!(layout(json!({"enabled": true})), json!(keys), "mode {mode}");
        assert_eq!(layout(json!({"enabled": false})), json!(ASCII));
    }
}

// The whole-text form, used by the typing pads and the Windows keyboard. It must give the
// same numbers as typing on the keys.
fn render(source: &str, mode: u8, digits: bool) -> String {
    dispatch(&json!({"op": "render", "source": source, "mode": mode, "nepaliDigits": digits})).unwrap()["text"]
        .as_str().unwrap().to_string()
}

#[test]
fn rendered_text_writes_numbers_with_nepali_digits_when_on() {
    for mode in [0, 2] {
        for (source, nepali) in [
            ("3 baje", "३ बजे"), ("3.5", "३.५"), ("10:30", "१०:३०"), ("2083/08/29", "२०८३/०८/२९"),
            ("50%", "५०%"), ("$50", "$५०"), ("5?", "५?"), ("+1 (717) 555-0100", "+१ (७१७) ५५५-०१००"),
            ("5,000", "५,०००"), ("रु500", "रु५००"),
        ] {
            let on = render(source, mode, true);
            if mode == 2 {
                assert_eq!(on, nepali, "{source} mode {mode}");
            } else {
                assert!(!on.chars().any(|c| ('०'..='९').contains(&c)), "{source} mode {mode}");
            }
            assert!(!render(source, mode, false).chars().any(|c| ('०'..='९').contains(&c)), "{source} off");
        }
        for literal in ["5kg", "4G", "2nd", "covid19", "ram123@gmail.com", "123ram@gmail.com", "`3.5 and 42`",
                        "http://a.com/5", "1_000", "rs.500", "10:30pm", "3.5kg"] {
            assert!(!render(literal, mode, true).chars().any(|c| ('०'..='९').contains(&c)), "{literal} mode {mode}");
        }
    }
    // English writes everything as typed.
    assert_eq!(render("3 baje", 1, true), "3 baje");
    // Text outside code still changes; text inside it does not.
    assert_eq!(render("`a 5` 6", 2, true), "`a 5` ६");
}

#[test]
fn the_pad_and_composer_keep_the_digits_setting_until_changed() {
    let mut composer = neptype_engine::core::Composer::default();
    let pad = |c: &mut neptype_engine::core::Composer, extra: serde_json::Value| {
        let mut request = json!({"op": "pad", "source": "3 baje", "mode": 2, "caret": 0});
        request.as_object_mut().unwrap().extend(extra.as_object().unwrap().clone());
        neptype_engine::composer_update(c, &request).unwrap()["rendered"]["text"].as_str().unwrap().to_string()
    };
    assert_eq!(pad(&mut composer, json!({})), "3 बजे");
    assert_eq!(pad(&mut composer, json!({"nepaliDigits": true})), "३ बजे");
    assert_eq!(pad(&mut composer, json!({})), "३ बजे");
    neptype_engine::composer_update(&mut composer, &json!({"op": "composer", "actions": [{"op": "nepaliDigits", "on": false}]})).unwrap();
    assert_eq!(pad(&mut composer, json!({})), "3 बजे");
}
