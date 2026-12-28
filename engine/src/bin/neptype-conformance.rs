//! JSON-lines host adapter. The Linux IBus transport uses this same Rust core.
use neptype_engine::{core::{full_stop, nepali_digits_default, Session}, resume, voice};
use serde_json::{json, Value};
use std::{
    collections::HashMap,
    io::{self, BufRead, Write},
};
fn state(s: &Session) -> Value {
    json!({"roman":s.roman,"candidates":s.candidates(),"markedText":s.marked(),"composingText":s.composing_text(),"composing":!s.roman.is_empty(),"language":(["nepali","english","allNepali"][s.mode as usize])})
}
const LANGUAGES: [&str; 3] = ["nepali", "english", "allNepali"];
/// The mode a request names, or the session's.
fn requested_mode(request: &Value, s: &Session) -> Option<u8> {
    match request["language"].as_str() {
        Some(language) => LANGUAGES.iter().position(|l| *l == language).map(|m| m as u8),
        None => Some(s.mode),
    }
}
/// Append a whole typed token. With Nepali digits on, each digit is typed as
/// a digit key would be, so a number shows ०-९ while `roman` keeps 0-9.
/// `before` is the host's text before the token: a number after letters stays 0-9.
fn append(s: &mut Session, text: &str, nepali_digits: bool, before: &str) -> bool {
    if !nepali_digits {
        return s.append(text);
    }
    if s.mode == 1 || text.is_empty() || !text.chars().all(|c| ('!'..='~').contains(&c)) {
        return false;
    }
    text.chars().all(|c| {
        let localize = c.is_ascii_digit() && s.digit_keys(before, true, false, false).starts_with('०');
        s.append_key(c.encode_utf8(&mut [0; 4]), localize)
    })
}
fn main() {
    let mut sessions: HashMap<String, Session> = HashMap::new();
    let mut out = io::BufWriter::new(io::stdout());
    for line in io::stdin().lock().lines() {
        let Ok(line) = line else { break };
        let mut response = json!({"id":"","ok":false});
        if let Ok(r) = serde_json::from_str::<Value>(&line) {
            let id = r["id"].as_str().unwrap_or("");
            let op = r["op"].as_str().unwrap_or("");
            response["id"] = json!(id);
            if id.is_empty() {
                response["error"] = json!("empty session id");
            } else if op == "create" {
                if sessions.contains_key(id) {
                    response["error"] = json!("session already exists");
                } else {
                    let s = Session::default();
                    response["ok"] = json!(true);
                    response["state"] = state(&s);
                    sessions.insert(id.into(), s);
                }
            } else if op == "destroy" {
                if let Some(s) = sessions.get(id) {
                    if !s.roman.is_empty() {
                        response["error"] = json!("composition must be committed or cancelled");
                        response["state"] = state(s);
                    } else {
                        sessions.remove(id);
                        response["ok"] = json!(true);
                    }
                } else {
                    response["error"] = json!("unknown session");
                }
            } else if let Some(s) = sessions.get_mut(id) {
                let mut error = None;
                // "Space before ।" comes with each request that needs it.
                s.purnabiram_space = r["purnabiramSpace"].as_bool().unwrap_or(false);
                response["ok"] = json!(true);
                match op {
                    "state" => {}
                    "touched_word" => {
                        let (before, after) = (r["before"].as_str().unwrap_or(""), r["after"].as_str().unwrap_or(""));
                        response["result"] = resume::touched(before, after)
                            .and_then(|w| resume::spelling(&w.before, &w.after, "").map(|(roman, tail)| {
                                json!({"before":w.before,"after":w.after,"editable":w.editable,"roman":roman,"tail":tail})
                            }))
                            .unwrap_or(Value::Null);
                    }
                    "full_stop" => {
                        response["result"] = full_stop(r["before"].as_str().unwrap_or(""), s.mode, s.purnabiram_space)
                            .map_or(Value::Null, |stop| json!({"choices":stop.choices(),"replacesSpace":stop.replaces_space}));
                    }
                    "continued" => {
                        let text = |key: &str| r[key].as_str().unwrap_or("");
                        response["result"] = json!(Session::continued(text("word"), text("spelled"), text("text"), s.mode, s.purnabiram_space));
                    }
                    "append" => {
                        if let Some(text) = r["text"].as_str() {
                            let before = r["before"].as_str().unwrap_or("");
                            response["accepted"] = json!(append(s, text, r["nepaliDigits"].as_bool().unwrap_or(false), before));
                        } else {
                            error = Some("text required")
                        }
                    }
                    "voice_text" => {
                        if let Some(mode) = requested_mode(&r, s) {
                            let text = |key: &str| r[key].as_str().unwrap_or("");
                            let flags = r["flags"].as_u64().unwrap_or(0) as u32;
                            response["result"] = voice::text(text("raw"), text("before"), text("after"), mode, flags)
                                .map_or(Value::Null, |v| json!({"output":v.text,"candidates":Vec::from_iter(v.original)}));
                        } else {
                            error = Some("invalid language")
                        }
                    }
                    "nepaliDigitsDefault" => {
                        if let Some(mode) = requested_mode(&r, s) {
                            response["result"] = json!(nepali_digits_default(mode))
                        } else {
                            error = Some("invalid language")
                        }
                    }
                    "backspace" => response["accepted"] = json!(s.backspace()),
                    "cycle" => {
                        if let Some(delta) = r["delta"].as_i64() {
                            s.cycle(delta)
                        } else {
                            error = Some("delta required")
                        }
                    }
                    "select" => {
                        if let Some(text) = r["text"].as_str() {
                            response["accepted"] = json!(s.select(text));
                        } else {
                            error = Some("text required")
                        }
                    }
                    "commit" => {
                        response["result"] = json!(s.commit(
                            r["keepContext"].as_bool().unwrap_or(false),
                            r["keepLiteralState"].as_bool().unwrap_or(false)
                        ))
                    }
                    "cancel" => response["result"] = json!(s.cancel()),
                    "set_language" => {
                        if let Some(m) = LANGUAGES
                            .iter()
                            .position(|s| Some(*s) == r["language"].as_str())
                        {
                            if s.roman.is_empty() {
                                s.reset();
                                s.mode = m as u8;
                            } else {
                                error = Some("composition must be committed or cancelled")
                            }
                        } else {
                            error = Some("invalid language")
                        }
                    }
                    "reset" => {
                        if s.roman.is_empty() {
                            s.reset()
                        } else {
                            error = Some("composition must be committed or cancelled")
                        }
                    }
                    _ => error = Some("unknown operation"),
                }
                if let Some(e) = error {
                    response["ok"] = json!(false);
                    response["error"] = json!(e);
                }
                response["state"] = state(s);
            } else {
                response["error"] = json!("unknown session");
            }
        } else {
            response["error"] = json!("invalid request");
        }
        if writeln!(out, "{response}")
            .and_then(|_| out.flush())
            .is_err()
        {
            break;
        }
    }
}
