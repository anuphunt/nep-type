//! "Space before ।" (issue 388): one no-break space before the purnabiram, for people who turn
//! it on. Everything the other tests expect holds while it is off.
use neptype_engine::{core::*, dispatch, learning::Table, voice};
use serde_json::{json, Value};
use std::ffi::{c_char, c_void, CStr, CString};
use std::io::Write;
use std::process::{Command, Stdio};

/// The purnabiram with its space.
const MARK: &str = "\u{a0}।";

extern "C" {
    fn neptype_engine_create(directory: *const c_char) -> *mut c_void;
    fn neptype_engine_destroy(engine: *mut c_void);
    fn neptype_engine_set_purnabiram_space(engine: *mut c_void, on: i32) -> bool;
    fn neptype_engine_candidates(engine: *mut c_void, roman: *const c_char, mode: i32) -> *mut c_void;
    fn neptype_engine_document(engine: *mut c_void, source: *const c_char, mode: i32, caret: i32, choice: *const c_char) -> *mut c_void;
    fn neptype_engine_full_stop(before: *const c_char, mode: i32) -> *mut c_void;
    fn neptype_engine_full_stop_for(engine: *mut c_void, before: *const c_char, mode: i32) -> *mut c_void;
    fn neptype_engine_continued_candidates(word: *const c_char, spelled: *const c_char, roman: *const c_char, mode: i32) -> *mut c_void;
    fn neptype_engine_continued_candidates_for(engine: *mut c_void, word: *const c_char, spelled: *const c_char, roman: *const c_char, mode: i32) -> *mut c_void;
    fn neptype_engine_voice_text(engine: *mut c_void, raw: *const c_char, before: *const c_char, after: *const c_char, mode: i32, flags: u32) -> *mut c_void;
    fn neptype_result_output(result: *const c_void) -> *const c_char;
    fn neptype_result_candidate_count(result: *const c_void) -> i32;
    fn neptype_result_candidate(result: *const c_void, index: i32) -> *const c_char;
    fn neptype_result_destroy(result: *mut c_void);
}

fn ask(op: &str, source: &str, mode: u8, on: bool) -> Value {
    dispatch(&json!({"op":op,"source":source,"mode":mode,"purnabiramSpace":on})).unwrap()
}
fn render(source: &str) -> String {
    ask("render", source, 0, true)["text"].as_str().unwrap().into()
}

#[test]
fn a_full_stop_brings_its_space() {
    let stop = |before: &str| full_stop(before, 0, true).map(|s| (s.choices(), s.replaces_space));
    assert_eq!(stop("घर"), Some(([MARK, "."], false)));
    assert_eq!(stop("घर "), Some(([MARK, "."], true)));
    assert_eq!(stop("घर\u{a0}"), Some(([MARK, "."], true)));
    assert_eq!(stop("म office "), Some(([MARK, "."], true)));
    // A short form keeps its full stop; the purnabiram is still the other choice.
    assert_eq!(stop("डा"), Some(([".", MARK], false)));
    assert_eq!(full_stop("डा", 0, true).unwrap().mark, ".");
}

#[test]
fn the_setting_does_not_change_when_a_purnabiram_is_written() {
    for before in ["घर", "घर ", "घर  ", "घर।", "", "ok ", "म office", "म office ", "३", "डा ", "घर\n"] {
        for mode in 0..3 {
            let (off, on) = (full_stop(before, mode, false), full_stop(before, mode, true));
            assert_eq!(off.as_ref().map(|s| (s.mark == ".", s.replaces_space)), on.as_ref().map(|s| (s.mark == ".", s.replaces_space)), "{before:?} {mode}");
        }
    }
}

#[test]
fn the_choices_start_with_the_mark_as_written() {
    for (before, choices) in [
        ("घर\u{a0}।", vec![MARK, "."]),
        ("घर ।", vec![" ।", "."]),
        ("घर।", vec!["।", "."]),
        ("घर.", vec![".", MARK]),
        ("म office\u{a0}।", vec![MARK, "."]),
        ("घर  ।", vec![]),
        ("घर", vec![]),
    ] {
        assert_eq!(full_stop_choices(before, 0, true), choices, "{before:?}");
        assert!(full_stop_choices(before, 1, true).is_empty());
    }
    // Off, a purnabiram after a space is left alone.
    assert!(full_stop_choices("घर ।", 0, false).is_empty());
}

#[test]
fn a_purnabiram_key_asks_what_to_write() {
    for (before, replaces) in [("घर", false), ("घर ", true), ("घर\u{a0}", true), ("ok", false), ("३", false), ("घर\nघर", false)] {
        assert_eq!(ask("purnabiram", before, 0, true), json!({"mark":MARK,"replacesSpace":replaces}), "{before:?}");
        assert_eq!(ask("purnabiram", before, 0, false), Value::Null);
        assert_eq!(ask("purnabiram", before, 1, true), Value::Null);
    }
    for before in ["", " ", "घर\n", "घर\n ", "घर  ", "घर \u{a0}", "घर।", "घर। ", "घर॥"] {
        assert_eq!(ask("purnabiram", before, 0, true), Value::Null, "{before:?}");
    }
}

#[test]
fn suggestions_show_the_space() {
    let session = |on| dispatch(&json!({"op":"session","state":{},"purnabiramSpace":on,"actions":[{"op":"append","text":"ghar."}]})).unwrap();
    let candidates = |on: bool| Session { roman: "ghar.".into(), purnabiram_space: on, ..Default::default() }.candidates();
    let on = candidates(true);
    assert_eq!(on[..2], ["घर\u{a0}।", "घर."]);
    assert_eq!(on.last().unwrap(), "ghar.");
    assert_eq!(on.iter().map(|word| word.replace(MARK, "।")).collect::<Vec<_>>(), candidates(false));
    // It comes with each call and is not kept in the session.
    assert!(!session(true)["state"].to_string().contains("purnabiram"));
    assert_eq!(session(true)["state"], session(false)["state"]);
    assert_ne!(session(true), session(false));
}

#[test]
fn a_pad_writes_the_space() {
    for (source, output) in [
        ("ghar.", "घर\u{a0}।"),
        ("ghar .", "घर\u{a0}।"),
        ("ghar\u{a0}.", "घर\u{a0}।"),
        ("ghar  .", "घर  ।"),
        ("ghar\n.", "घर\n."),
        ("(ma ghar janchu.)", "(म घर जान्छु\u{a0}।)"),
        ("(ma ghar janchu).", "(म घर जान्छु)\u{a0}।"),
        ("ghar?", "घर?"),
        ("ghar!", "घर!"),
        ("ghar,", "घर,"),
        ("ghar॥", "घर॥"),
        ("da. ram", "डा. राम"),
        ("म घर जान्छु। भोलि आउँछु।", "म घर जान्छु। भोलि आउँछु।"),
        ("घर ।", "घर ।"),
    ] {
        assert_eq!(render(source), output, "{source:?}");
    }
    assert_eq!(ask("render", "ghar.", 1, true)["text"], "ghar.");
    assert_eq!(ask("render", "ghar.", 2, true)["text"], "घर\u{a0}।");
    assert_eq!(ask("render", "ghar .", 0, false)["text"], "घर ।");
}

#[test]
fn words_after_a_spaced_stop_keep_their_place() {
    for source in ["ghar. ma ghar .", "ghar . ma ghar."] {
        let rendered = ask("render", source, 0, true);
        let text: Vec<u16> = rendered["text"].as_str().unwrap().encode_utf16().collect();
        assert_eq!(String::from_utf16(&text).unwrap(), "घर\u{a0}। म घर\u{a0}।");
        for word in serde_json::from_value::<Vec<Value>>(rendered["words"].clone()).unwrap() {
            let at = |snake: &str, camel: &str| word.get(snake).or(word.get(camel)).unwrap().as_u64().unwrap() as usize;
            let range = at("output_start", "outputStart")..at("output_end", "outputEnd");
            assert_eq!(String::from_utf16(&text[range]).unwrap(), word["value"].as_str().unwrap());
        }
    }
}

#[test]
fn flipping_the_setting_in_a_pad_is_no_edit() {
    let mut pad = Composer::default();
    pad.set_source("ma".into());
    pad.set_source("ghar.".into());
    let before = serde_json::to_value(&pad).unwrap();
    let mut flip = |on: bool| {
        neptype_engine::composer_update(&mut pad, &json!({"op":"composer","actions":[{"op":"purnabiramSpace","on":on}]})).unwrap();
        (pad.rendered().text, pad.current.source.clone(), serde_json::to_value(&pad).unwrap())
    };
    let (text, source, _) = flip(true);
    assert_eq!((text.as_str(), source.as_str()), ("घर\u{a0}।", "ghar."));
    let (text, _, after) = flip(false);
    assert_eq!(text, "घर।");
    assert_eq!(after, before);
    let undone = dispatch(&json!({"op":"pad","state":before,"source":"ghar.","mode":0,"caret":5,"purnabiramSpace":true,"operation":"undo"})).unwrap();
    assert_eq!(undone["source"], "ma");
}

#[test]
fn a_mark_typed_after_a_pick_takes_its_space() {
    let token = serde_json::to_value(tokens("pani").remove(0)).unwrap();
    let picked = dispatch(&json!({"op":"pad","source":"pani","mode":0,"caret":4,"choice":"पानी","token":token,"purnabiramSpace":true})).unwrap();
    assert_eq!(picked["source"], "pani ");
    for (typed, output) in [("pani ।", "पानी।"), ("pani .", "पानी\u{a0}।")] {
        let after = dispatch(&json!({"op":"pad","state":picked["state"],"source":typed,"mode":0,"caret":6,"purnabiramSpace":true})).unwrap();
        assert_eq!(after["rendered"]["text"], output);
    }
}

#[test]
fn a_learned_word_has_no_space() {
    let learn = |word: &str| {
        let mut table = Table::default();
        table.pick_in("pani.", word, 0, true, 1_800_000_000);
        table
    };
    assert_eq!(learn("पानी\u{a0}।"), learn("पानी।"));
    assert!(learn("पानी\u{a0}।").text().contains("\"पानी\""));
}

#[test]
fn a_transcript_follows_the_flag() {
    let raw = "म घर जान्छु। भोलि आउँछु ।";
    for mode in [0, 2] {
        let said = voice::text(raw, "", "", mode, voice::PURNABIRAM_SPACE).unwrap();
        assert_eq!(said.text, "म घर जान्छु\u{a0}। भोलि आउँछु\u{a0}। ");
        assert_eq!(said.original, None);
    }
    assert_eq!(voice::text(raw, "", "", 0, 0).unwrap().text, format!("{raw} "));
    assert_eq!(voice::text(raw, "", "", 1, voice::PURNABIRAM_SPACE).unwrap().text, format!("{raw} "));
    // The words as said are spaced the same way.
    let changed = voice::text("मेरो प्रोजेक्ट सकियो।", "", "", 0, voice::PURNABIRAM_SPACE | 1).unwrap();
    assert_eq!(changed.original.as_deref(), Some("मेरो प्रोजेक्ट सकियो\u{a0}। "));
}

#[test]
fn a_pad_dictates_by_its_own_setting() {
    let raw = "म घर जान्छु।";
    for (on, flags, output) in [(true, 0, "म घर जान्छु\u{a0}। "), (false, 8, "म घर जान्छु। ")] {
        let mut pad = Composer::default();
        pad.purnabiram_space = on;
        let inserted = neptype_engine::composer_update(&mut pad, &json!({"op":"composer","actions":[{"op":"voice","raw":raw,"caret":0,"flags":flags}]})).unwrap();
        assert_eq!(pad.rendered().text, output);
        assert_eq!(inserted["caret"], output.encode_utf16().count());
    }
}

#[test]
fn the_c_functions_follow_the_engine() {
    unsafe fn read(result: *mut c_void) -> Option<(String, Vec<String>)> {
        if result.is_null() {
            return None;
        }
        let text = |raw| CStr::from_ptr(raw).to_str().unwrap().to_string();
        let values = (0..neptype_result_candidate_count(result)).map(|i| text(neptype_result_candidate(result, i))).collect();
        let output = text(neptype_result_output(result));
        neptype_result_destroy(result);
        Some((output, values))
    }
    let c = |text: &str| CString::new(text).unwrap();
    let (none, word, stop, ghar) = (c(""), c("घर"), c("."), c("ghar."));
    let null = std::ptr::null_mut();
    unsafe {
        let engine = neptype_engine_create(none.as_ptr());
        for on in [false, true, false] {
            let mark = if on { MARK } else { "।" };
            assert!(neptype_engine_set_purnabiram_space(engine, on as i32));
            assert_eq!(read(neptype_engine_full_stop_for(engine, word.as_ptr(), 0)).unwrap(), (mark.into(), vec![mark.into(), ".".into()]));
            assert_eq!(read(neptype_engine_candidates(engine, ghar.as_ptr(), 0)).unwrap().1[0], format!("घर{mark}"));
            assert_eq!(read(neptype_engine_document(engine, ghar.as_ptr(), 0, 5, std::ptr::null())).unwrap().0, format!("घर{mark}"));
            let continued = read(neptype_engine_continued_candidates_for(engine, word.as_ptr(), c("ghar").as_ptr(), ghar.as_ptr(), 0)).unwrap().1;
            assert!(continued.contains(&format!("घर{mark}")), "{continued:?}");
            // The older functions have no engine to follow.
            assert_eq!(read(neptype_engine_full_stop(word.as_ptr(), 0)).unwrap().0, "।");
            let continued = read(neptype_engine_continued_candidates(word.as_ptr(), c("ghar").as_ptr(), ghar.as_ptr(), 0)).unwrap().1;
            assert!(!continued.iter().any(|value| value.contains('\u{a0}')));
        }
        let voiced = read(neptype_engine_voice_text(engine, c("घर।").as_ptr(), none.as_ptr(), none.as_ptr(), 0, 8)).unwrap();
        assert_eq!(voiced.0, "घर\u{a0}। ");
        assert!(!neptype_engine_set_purnabiram_space(engine, 2));
        assert!(!neptype_engine_set_purnabiram_space(null, 1));
        assert!(neptype_engine_full_stop_for(null, word.as_ptr(), 0).is_null());
        assert!(neptype_engine_full_stop_for(engine, word.as_ptr(), 3).is_null());
        assert!(neptype_engine_continued_candidates_for(null, word.as_ptr(), stop.as_ptr(), stop.as_ptr(), 0).is_null());
        neptype_engine_destroy(engine);
    }
}

#[test]
fn the_conformance_tool_takes_the_setting_per_request() {
    let requests = [
        json!({"id":"a","op":"create"}),
        json!({"id":"a","op":"append","text":"ghar.","purnabiramSpace":true}),
        json!({"id":"a","op":"state"}),
        json!({"id":"a","op":"full_stop","before":"घर ","purnabiramSpace":true}),
        json!({"id":"a","op":"full_stop","before":"घर "}),
    ];
    let mut tool = Command::new(env!("CARGO_BIN_EXE_neptype-conformance")).stdin(Stdio::piped()).stdout(Stdio::piped()).spawn().unwrap();
    let mut input = tool.stdin.take().unwrap();
    requests.iter().for_each(|request| writeln!(input, "{request}").unwrap());
    drop(input);
    let output = tool.wait_with_output().unwrap().stdout;
    let answers: Vec<Value> = String::from_utf8(output).unwrap().lines().map(|line| serde_json::from_str(line).unwrap()).collect();
    assert_eq!(answers[1]["state"]["candidates"][0], "घर\u{a0}।");
    assert_eq!(answers[2]["state"]["candidates"][0], "घर।");
    assert_eq!(answers[3]["result"], json!({"choices":[MARK,"."],"replacesSpace":true}));
    assert_eq!(answers[4]["result"], json!({"choices":["।","."],"replacesSpace":true}));
}

#[test]
fn a_mark_typed_after_a_picked_word_keeps_one_space() {
    let mut session = Session { mode: 0, purnabiram_space: true, ..Default::default() };
    for key in ["p", "a", "n", "i", "."] {
        session.append(key);
    }
    let first = session.candidates()[0].clone();
    let picked = session.candidates().into_iter().find(|c| c.ends_with(MARK) && *c != first).unwrap();
    assert!(session.select(&picked));
    session.append(")");
    assert_eq!(session.candidates()[0], format!("{picked})"));
}

/// The text before it is not known then, so only the mark is written.
#[test]
fn a_full_stop_on_its_own_gets_no_space() {
    for mode in [0, 2] {
        let mut s = Session { mode, purnabiram_space: true, ..Default::default() };
        s.append(".");
        assert_eq!(s.candidates(), ["।", "."]);
        assert_eq!(s.commit(true, false).as_deref(), Some("।"));
    }
}
