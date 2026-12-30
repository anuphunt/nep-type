//! Voice transcripts: the text that is inserted, and how a document keeps it.
use neptype_engine::{core::*, dispatch, voice};
use serde_json::{json, Value};
use std::ffi::{c_char, c_void, CStr, CString};
use std::io::Write;
use std::process::{Command, Stdio};

const MIXED: u8 = 0;
const ENGLISH: u8 = 1;
const NEPALI: u8 = 2;

fn said(raw: &str, before: &str, after: &str, mode: u8, flags: u32) -> String {
    voice::text(raw, before, after, mode, flags).unwrap().text
}

extern "C" {
    fn neptype_engine_create(directory: *const c_char) -> *mut c_void;
    fn neptype_engine_destroy(engine: *mut c_void);
    fn neptype_engine_voice_text(engine: *mut c_void, raw: *const c_char, before: *const c_char, after: *const c_char, mode: i32, flags: u32) -> *mut c_void;
    fn neptype_result_output(result: *const c_void) -> *const c_char;
    fn neptype_result_candidate_count(result: *const c_void) -> i32;
    fn neptype_result_candidate(result: *const c_void, index: i32) -> *const c_char;
    fn neptype_result_destroy(result: *mut c_void);
}
/// The output and candidates through the C ABI, or None for NULL.
unsafe fn through_c(engine: *mut c_void, raw: *const c_char, before: *const c_char, after: *const c_char, mode: i32, flags: u32) -> Option<(String, Vec<String>)> {
    let result = neptype_engine_voice_text(engine, raw, before, after, mode, flags);
    if result.is_null() {
        return None;
    }
    let text = |raw| CStr::from_ptr(raw).to_str().unwrap().to_string();
    let values = (0..neptype_result_candidate_count(result)).map(|i| text(neptype_result_candidate(result, i))).collect();
    let output = text(neptype_result_output(result));
    neptype_result_destroy(result);
    Some((output, values))
}

#[test]
fn spaces_fit_the_text_around() {
    assert_eq!(said("घर जान्छु", "म", "", MIXED, 0), " घर जान्छु ");
    assert_eq!(said("घर जान्छु", "", "", MIXED, 0), "घर जान्छु ");
    assert_eq!(said("  घर \n  जान्छु ", "म ", " अनि", MIXED, 0), "घर जान्छु");
    for opening in ["(", "[", "{", "“", "‘", "«", "\"", "'", "उसले \"", "उसले '", "(\"", "[\"", "{'", " ", "\n"] {
        assert!(!said("घर", opening, "", MIXED, 0).starts_with(' '), "{opening:?}");
    }
    for other in ["\"घर\"", "घर'", ")", "।", ",", "”", "5", "👋"] {
        assert!(said("घर", other, "", MIXED, 0).starts_with(' '), "{other:?}");
    }
    for closing in [")", "]", "}", "”", "’", "»", "।", "॥", ".", ",", "!", "?", ";", ":", "…", "\"", "'", " ", "\n"] {
        assert!(!said("घर", "", closing, MIXED, 0).ends_with(' '), "{closing:?}");
    }
    for other in ["घर", "(", "“", "a", "5"] {
        assert!(said("घर", "", other, MIXED, 0).ends_with(' '), "{other:?}");
    }
    assert_eq!(said("घर", "उसले \"", "\"", MIXED, 0), "घर");
}

#[test]
fn no_word_is_read_as_roman_nepali_or_rewritten() {
    for mode in [MIXED, ENGLISH] {
        for raw in ["ma office जान्छु", "पाँच सय रुपैयाँ", "मेरो प्रोजेक्ट सकियो", "तिमी कहाँ छौ", "WiFi को Password"] {
            for flags in [0, 4, 128, 132] {
                let done = voice::text(raw, "", "", mode, flags).unwrap();
                assert_eq!(done.text, format!("{raw} "));
                assert_eq!(done.original, None);
            }
        }
    }
    let sentence = said("तिमी कहाँ छौ", "", "", NEPALI, 0);
    assert_eq!(sentence, "तिमी कहाँ छौ ");
}

#[test]
fn digits_follow_the_mode_and_the_setting() {
    assert_eq!(said("5 जना", "", "", NEPALI, 4), "५ जना ");
    assert_eq!(said("5 जना", "", "", NEPALI, 0), "5 जना ");
    assert_eq!(said("5 जना", "", "", MIXED, 4), "५ जना ");
    assert_eq!(said("5 जना", "", "", MIXED, 0), "5 जना ");
    assert_eq!(said("5 जना", "", "", ENGLISH, 4), "5 जना ");
    assert_eq!(said("3.5 covid19 a5@example.com `x 5`", "", "", NEPALI, 4), "३.५ covid19 a5@example.com `x 5` ");
    // Another script for the digits is not another word.
    assert_eq!(voice::text("5 जना", "", "", NEPALI, 4).unwrap().original, None);
}

#[test]
fn all_nepali_spells_english_as_typing_does() {
    let done = voice::text("म office जान्छु", "घर", "", NEPALI, 0).unwrap();
    assert_eq!(done.text, " म अफिस जान्छु ");
    assert_eq!(done.original.as_deref(), Some(" म office जान्छु "));
    for word in ["office", "Facebook", "computer", "MEETING", "phone"] {
        let key = word.to_lowercase();
        let spelled = english_spelling(&key).unwrap();
        assert_eq!(said(word, "", "", NEPALI, 0).trim(), spelled);
        assert_eq!(render(&key, NEPALI, &Default::default()).text, spelled, "typed {key}");
    }
    // Typing reads this as Roman Nepali; a dictated Latin word is always English.
    assert_eq!(render("time", NEPALI, &Default::default()).text, "टिम");
    for (word, spelled) in [("time", "टाइम"), ("iPhone", "आइफोन")] {
        assert_eq!(said(word, "", "", NEPALI, 0).trim(), spelled);
    }
    for kept in ["ok", "zzqxv", "covid19", "ma", "https://office.com", "phone@office.com", "`phone`", "office.phone", "office/phone"] {
        assert_eq!(voice::text(kept, "", "", NEPALI, 0).unwrap().text, format!("{kept} "));
    }
}

#[test]
fn the_c_function_takes_any_surroundings_and_refuses_bad_arguments() {
    let c = |text: &str| CString::new(text).unwrap();
    let null = std::ptr::null();
    unsafe {
        let engine = neptype_engine_create(std::ptr::null());
        let raw = c("घर");
        assert_eq!(through_c(engine, raw.as_ptr(), null, null, 0, 0), Some(("घर ".into(), vec![])));
        let long = c(&"क".repeat(400_000));
        assert!(long.as_bytes().len() > 1 << 20);
        assert_eq!(through_c(engine, raw.as_ptr(), long.as_ptr(), long.as_ptr(), 0, 0).unwrap().0, " घर ");
        let broken = CString::new(b"\xff\xfe".to_vec()).unwrap();
        assert_eq!(through_c(engine, raw.as_ptr(), broken.as_ptr(), broken.as_ptr(), 0, 0).unwrap().0, " घर ");
        let ends_well = CString::new(b"\xff ".to_vec()).unwrap();
        assert_eq!(through_c(engine, raw.as_ptr(), ends_well.as_ptr(), c("।").as_ptr(), 0, 0).unwrap().0, "घर");
        for blank in ["", " ", " \n\t "] {
            assert_eq!(through_c(engine, c(blank).as_ptr(), null, null, 0, 0), None);
        }
        assert_eq!(through_c(engine, null, null, null, 0, 0), None);
        assert_eq!(through_c(engine, broken.as_ptr(), null, null, 0, 0), None);
        assert_eq!(through_c(engine, c(&"a".repeat(65_537)).as_ptr(), null, null, 0, 0), None);
        assert!(through_c(engine, c(&"a".repeat(65_536)).as_ptr(), null, null, 0, 0).is_some());
        for mode in [-1, 3] {
            assert_eq!(through_c(engine, raw.as_ptr(), null, null, mode, 0), None);
        }
        assert_eq!(through_c(std::ptr::null_mut(), raw.as_ptr(), null, null, 0, 0), None);
        neptype_engine_destroy(engine);
    }
}

#[test]
fn the_conformance_tool_gives_the_same_as_the_c_function() {
    let cases = [
        ("म office जान्छु", "घर", "।", 2, 4), ("ma office जान्छु", "", "", 0, 0), ("5 जना", "\"", "\"", 2, 4),
        (" ", "", "", 0, 0), ("good morning", "a", "b", 1, 3),
        ("मेरो प्रोजेक्ट पाँच सय रुपैयाँ", "घर", "।", 0, 3),
    ];
    let mut input = json!({"id":"a","op":"create"}).to_string() + "\n";
    for (raw, before, after, mode, flags) in cases {
        let language = ["nepali", "english", "allNepali"][mode as usize];
        input += &(json!({"id":"a","op":"voice_text","raw":raw,"before":before,"after":after,"flags":flags,"language":language}).to_string() + "\n");
    }
    // The session's own state is untouched.
    input += &(json!({"id":"a","op":"append","text":"m"}).to_string() + "\n");
    input += &(json!({"id":"a","op":"voice_text","raw":"घर"}).to_string() + "\n");
    input += &(json!({"id":"a","op":"append","text":"a"}).to_string() + "\n");
    let mut tool = Command::new(env!("CARGO_BIN_EXE_neptype-conformance")).stdin(Stdio::piped()).stdout(Stdio::piped()).spawn().unwrap();
    tool.stdin.take().unwrap().write_all(input.as_bytes()).unwrap();
    let output = String::from_utf8(tool.wait_with_output().unwrap().stdout).unwrap();
    let answers: Vec<Value> = output.lines().map(|line| serde_json::from_str(line).unwrap()).collect();
    let c = |text: &str| CString::new(text).unwrap();
    unsafe {
        let engine = neptype_engine_create(std::ptr::null());
        for ((raw, before, after, mode, flags), answer) in cases.into_iter().zip(&answers[1..]) {
            let direct = through_c(engine, c(raw).as_ptr(), c(before).as_ptr(), c(after).as_ptr(), mode, flags);
            assert_eq!(answer["result"], direct.map_or(Value::Null, |(output, candidates)| json!({"output":output,"candidates":candidates})), "{answer}");
        }
        neptype_engine_destroy(engine);
    }
    let last = &answers[answers.len() - 1];
    assert!(last.to_string().contains("\"ma\""), "{last}");
}

/// A pad that keeps its state between requests, as a frontend does.
struct Pad(Value);
impl Pad {
    fn new(mode: u8) -> Self {
        let mut pad = Pad(Value::Null);
        pad.act(json!({"op":"mode","mode":mode}));
        pad
    }
    fn act(&mut self, action: Value) -> Value {
        let response = dispatch(&json!({"op":"composer","state":self.0,"actions":[action]})).unwrap();
        self.0 = response["state"].clone();
        response
    }
    fn source(&self) -> String {
        self.0["current"]["source"].as_str().unwrap().into()
    }
    fn shown(&mut self) -> String {
        dispatch(&json!({"op":"composer","state":self.0})).unwrap()["rendered"]["text"].as_str().unwrap().into()
    }
    /// Types `text` at a UTF-16 position, one character at a time.
    fn type_at(&mut self, mut at: usize, text: &str) {
        for c in text.chars() {
            let mut source = self.source();
            source.insert(byte_at(&source, at), c);
            at += c.len_utf16();
            let response = self.act(json!({"op":"source","text":source,"caret":at}));
            at = response["caret"].as_u64().map_or(at, |at| at as usize);
        }
    }
    fn voice(&mut self, raw: &str, caret: usize, end: usize) -> Value {
        self.act(json!({"op":"voice","raw":raw,"flags":0,"caret":caret,"selectionEnd":end}))
    }
    fn choose(&mut self, index: usize, value: &str) {
        let token = tokens(&self.source()).remove(index);
        self.act(json!({"op":"choose","token":token,"value":value}));
    }
    fn end(&self) -> usize {
        units(&self.source())
    }
}

#[test]
fn an_insertion_is_one_undo_step_and_leaves_the_text_around_alone() {
    let around = "https://neptype.com 👋 नमस्ते ";
    let mut pad = Pad::new(MIXED);
    pad.act(json!({"op":"source","text":format!("{around}घर")}));
    let before = pad.0.clone();
    let caret = units(around);
    let response = pad.voice("ma office जान्छु", caret, caret);
    assert_eq!(pad.source(), format!("{around}ma office जान्छु घर"));
    assert_eq!(response["caret"], caret + units("ma office जान्छु "));
    assert!(response.get("voiceRestore").is_none());
    assert_eq!(pad.shown(), pad.source());
    pad.act(json!({"op":"undo"}));
    assert_eq!(pad.0["current"], before["current"]);
    pad.act(json!({"op":"redo"}));
    assert_eq!(pad.shown(), format!("{around}ma office जान्छु घर"));
    // A selection is replaced, and the caret is still counted in UTF-16 units.
    let mut pad = Pad::new(MIXED);
    pad.act(json!({"op":"source","text":"👋 राम घर"}));
    let response = pad.voice("office", 3, 6);
    assert_eq!(pad.source(), "👋 office घर");
    assert_eq!(response["caret"], 9);
    // Blank speech changes nothing, not even the history.
    let same = pad.0.clone();
    assert!(pad.voice("  ", 0, 0).get("caret").is_none());
    assert_eq!(pad.0, same);
}

#[test]
fn dictated_words_stay_whatever_is_typed_next_to_them() {
    let mut pad = Pad::new(MIXED);
    pad.voice("ma office", 0, 0);
    pad.type_at(pad.end(), "ma ghar janchu ");
    // Typed words are still read with the words before them: "at the office".
    assert_eq!(pad.shown(), "ma office मा घर जान्छु ");
    // The same word typed in front of it, first at the start and then right next to it.
    let mut pad = Pad::new(MIXED);
    pad.voice("ma", 0, 0);
    pad.type_at(0, "ma ");
    assert_eq!(pad.shown(), "म ma ");
    pad.type_at(3, "ma ");
    assert_eq!(pad.shown(), "म म ma ");
    pad.type_at(pad.end(), "ma ");
    assert_eq!(pad.shown(), "म म ma म ");
    // Removing the typed ones again leaves the dictated one.
    pad.act(json!({"op":"source","text":"ma ma ma ","caret":0}));
    assert_eq!(pad.shown(), "म ma म ");
}

#[test]
fn choices_and_learned_spellings_of_typed_words_survive_an_insertion() {
    let own = candidates("ma").into_iter().nth(1).unwrap();
    for (at, expected) in [(3, format!("{own} ma घर")), (0, format!("ma {own} घर"))] {
        let mut pad = Pad::new(MIXED);
        pad.type_at(0, "ma ghar");
        pad.choose(0, &own);
        pad.voice("ma", at, at);
        assert_eq!(pad.shown(), expected);
    }
    let mut pad = Pad::new(MIXED);
    pad.act(json!({"op":"preferences","values":{"office":"अफिस"}}));
    pad.type_at(0, "office ");
    assert_eq!(pad.shown(), "अफिस ");
    pad.voice("office", 7, 7);
    pad.type_at(pad.end(), "office ");
    assert_eq!(pad.shown(), "अफिस office अफिस ");
}

#[test]
fn modes_change_only_the_digits_of_dictated_text() {
    let mut pad = Pad::new(NEPALI);
    pad.act(json!({"op":"nepaliDigits","on":true}));
    pad.act(json!({"op":"voice","raw":"5 जना ok","flags":4,"caret":0}));
    assert_eq!(pad.source(), "5 जना ok ");
    assert_eq!(pad.shown(), "५ जना ok ");
    // Nepali + EN with its own choice, off.
    pad.act(json!({"op":"mode","mode":0}));
    pad.act(json!({"op":"nepaliDigits","on":false}));
    assert_eq!(pad.shown(), "5 जना ok ");
    let mut pad = Pad::new(MIXED);
    pad.voice("ma office गएँ", 0, 0);
    for mode in [NEPALI, ENGLISH, MIXED] {
        pad.act(json!({"op":"mode","mode":mode}));
        assert_eq!(pad.shown(), "ma office गएँ ");
    }
}

#[test]
fn editing_or_choosing_ends_the_protection_of_that_word_only() {
    let mut pad = Pad::new(MIXED);
    pad.voice("ma ghar ma", 0, 0);
    // ghar becomes ghara: typed text again.
    pad.type_at(7, "a");
    assert_eq!(pad.shown(), format!("ma {} ma ", render("ghara", MIXED, &Default::default()).text));
    pad.act(json!({"op":"undo"}));
    assert_eq!(pad.shown(), "ma ghar ma ");
    pad.choose(1, "घर");
    assert_eq!(pad.shown(), "ma घर ma ");
    pad.type_at(pad.end(), "ma ");
    assert_eq!(pad.shown(), "ma घर ma म ");
    for _ in 0..3 {
        pad.act(json!({"op":"undo"}));
    }
    assert_eq!(pad.shown(), "ma घर ma ");
    pad.act(json!({"op":"undo"}));
    assert_eq!(pad.shown(), "ma ghar ma ");
    pad.type_at(pad.end(), "ghar ");
    assert_eq!(pad.shown(), "ma ghar ma घर ");
}

#[test]
fn a_full_stop_takes_the_space_of_dictated_text() {
    let mut pad = Pad::new(MIXED);
    pad.voice("म घर जान्छु", 0, 0);
    pad.type_at(pad.end(), ".");
    assert_eq!(pad.shown(), "म घर जान्छु।");
    let mut pad = Pad::new(MIXED);
    pad.voice("good morning", 0, 0);
    pad.type_at(pad.end(), ".");
    assert_eq!(pad.shown(), "good morning.");
}

#[test]
fn a_mark_before_a_word_leaves_the_space_between_them() {
    let mut pad = Pad::new(MIXED);
    pad.act(json!({"op":"source","text":"घर राम्रो छ"}));
    let caret = pad.voice("phone", 0, 0)["caret"].as_u64().unwrap() as usize;
    assert_eq!(pad.source(), "phone घर राम्रो छ");
    pad.type_at(caret, ",");
    assert_eq!(pad.source(), "phone ,घर राम्रो छ");
}

#[test]
fn the_words_said_can_be_put_back_until_the_next_edit() {
    let mut pad = Pad::new(NEPALI);
    pad.type_at(0, "ma ");
    let response = pad.voice("office जान्छु", 3, 3);
    assert_eq!(response["voiceRestore"], "office जान्छु ");
    assert_eq!(pad.shown(), "म अफिस जान्छु ");
    let response = pad.act(json!({"op":"voiceRestore"}));
    assert_eq!(pad.shown(), "म office जान्छु ");
    assert_eq!(response["caret"], pad.end());
    pad.act(json!({"op":"undo"}));
    assert_eq!(pad.shown(), "म अफिस जान्छु ");
    // Once is enough, and an undo is an edit too.
    let same = pad.source();
    assert!(pad.act(json!({"op":"voiceRestore"})).get("caret").is_none());
    assert_eq!(pad.source(), same);
    let mut pad = Pad::new(NEPALI);
    pad.voice("office", 0, 0);
    pad.type_at(pad.end(), "k");
    let same = pad.0.clone();
    pad.act(json!({"op":"voiceRestore"}));
    assert_eq!(pad.0["current"], same["current"]);
    // Digits alone leave nothing to put back.
    let mut pad = Pad::new(NEPALI);
    assert!(pad.act(json!({"op":"voice","raw":"5 जना","flags":4,"caret":0})).get("voiceRestore").is_none());
}

#[test]
fn a_document_without_dictation_saves_what_it_always_did() {
    let mut pad = Pad::new(MIXED);
    pad.type_at(0, "ma ghar ");
    let saved = pad.0.to_string();
    assert!(!saved.contains("voice"), "{saved}");
}
