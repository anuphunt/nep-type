//! My words: the list and its limits, where a saved word goes among the suggestions, Nepali
//! endings on it, and that an empty list changes nothing.
use neptype_engine::{
    core::{Composer, Token},
    dispatch,
    my_words::{MyWords, Newer, Problem},
};
use serde_json::{json, Value};

fn list(entries: &[(&str, &str)]) -> MyWords {
    let mut words = MyWords::default();
    for (roman, word) in entries {
        words.change(None, Some((roman, word)), false).unwrap();
    }
    words
}
fn map(entries: &[(&str, &str)]) -> Value {
    json!(list(entries))
}
fn session(typed: &str, mode: u8, extra: Value) -> Value {
    let mut request = json!({"op":"session","mode":mode,"actions":[{"op":"append","text":typed}]});
    request.as_object_mut().unwrap().extend(extra.as_object().unwrap().clone());
    dispatch(&request).unwrap()
}
fn strings(value: &Value) -> Vec<String> {
    serde_json::from_value(value.clone()).unwrap()
}
fn offered(typed: &str, mode: u8, entries: &[(&str, &str)]) -> Vec<String> {
    strings(&session(typed, mode, json!({"myWords":map(entries)}))["candidates"])
}
fn full() -> MyWords {
    let letters = |n: usize| -> String { [n / 676, n / 26 % 26, n % 26].iter().map(|n| char::from(b'a' + *n as u8)).collect() };
    let mut words = MyWords::default();
    for n in 0..500 {
        words.change(None, Some((&format!("saved{}", letters(n)), "शब्द")), false).unwrap();
    }
    words
}

#[test]
fn stored_text_is_read_with_care() {
    for text in ["", "{", "[]", "null", r#"{"words":{"ram":"राम"}}"#, r#"{"v":1}"#, r#"{"v":1,"words":[]}"#] {
        assert_eq!(MyWords::parse(text), Ok(MyWords::default()), "{text}");
    }
    assert_eq!(MyWords::parse(r#"{"v":2,"words":{"ram":"राम"}}"#), Err(Newer));
    let text = r#"{"v":1,"words":{"Ram":"रामु","ram1":"क","x":7,"y":"","neptype":"नेप्टाइप"}}"#;
    assert_eq!(MyWords::parse(text).unwrap().text(), r#"{"v":1,"words":{"neptype":"नेप्टाइप","ram":"रामु"}}"#);
}

#[test]
fn entries_have_limits() {
    let save = |roman: &str, word: &str| {
        let mut words = MyWords::default();
        words.change(None, Some((roman, word)), false).map(|()| words.text())
    };
    for roman in ["ram1", "ram bdr", "राम", "", "ram-bdr"] {
        assert_eq!(save(roman, "राम"), Err(Problem::Spelling), "{roman}");
    }
    for word in ["", "  ", "राम\nबहादुर", "a\u{7}b"] {
        assert_eq!(save("ram", word), Err(Problem::Word), "{word}");
    }
    assert_eq!(save("RamBdr", "  राम बहादुर ").unwrap(), r#"{"v":1,"words":{"rambdr":"राम बहादुर"}}"#);
    assert!(save(&"a".repeat(64), &"क".repeat(64)).is_ok());
    assert_eq!(save(&"a".repeat(65), "क"), Err(Problem::Long));
    assert_eq!(save("a", &"क".repeat(65)), Err(Problem::Long));
}

#[test]
fn a_change_happens_whole_or_not_at_all() {
    let mut words = list(&[("sujal", "सुजल"), ("neptyp", "नेप्टाइप")]);
    let before = words.clone();
    assert_eq!(words.change(None, Some(("Sujal", "सुजाल")), false), Err(Problem::Exists("सुजल".into())));
    assert_eq!(words.change(Some("neptyp"), Some(("sujal", "नेप्टाइप")), false), Err(Problem::Exists("सुजल".into())));
    assert_eq!(words, before);
    words.change(None, Some(("sujal", "सुजल")), false).unwrap();
    assert_eq!(words, before);
    words.change(None, Some(("Sujal", "सुजाल")), true).unwrap();
    words.change(Some("neptyp"), Some(("neptype", "नेप्टाइप")), false).unwrap();
    assert_eq!(words.entries().collect::<Vec<_>>(), [("neptype", "नेप्टाइप"), ("sujal", "सुजाल")]);
    words.change(Some("neptype"), Some(("neptype", "NepType")), false).unwrap();
    words.change(Some("sujal"), None, false).unwrap();
    assert_eq!(words.text(), r#"{"v":1,"words":{"neptype":"NepType"}}"#);
}

#[test]
fn a_full_list_refuses_and_keeps_everything() {
    let mut words = full();
    let before = words.clone();
    assert_eq!(words.change(None, Some(("another", "अर्को")), true), Err(Problem::Full));
    assert_eq!(words, before);
    // An entry can still be edited, and its spelling changed.
    words.change(Some("savedaaa"), Some(("another", "अर्को")), false).unwrap();
    assert_eq!(words.entries().count(), 500);
}

#[test]
fn the_query_gives_the_list_to_store_and_show() {
    let ask = |extra: Value| {
        let mut request = json!({"op":"myWords","table":r#"{"v":1,"words":{"sujal":"सुजल"}}"#});
        request.as_object_mut().unwrap().extend(extra.as_object().unwrap().clone());
        dispatch(&request).unwrap()
    };
    let added = ask(json!({"set":{"roman":"Neptype","value":"नेप्टाइप"}}));
    assert_eq!(added["table"], r#"{"v":1,"words":{"neptype":"नेप्टाइप","sujal":"सुजल"}}"#);
    assert_eq!(added["words"], json!({"neptype":"नेप्टाइप","sujal":"सुजल"}));
    assert_eq!(added["entries"], json!([{"roman":"neptype","word":"नेप्टाइप"},{"roman":"sujal","word":"सुजल"}]));
    assert_eq!(added["error"], Value::Null);
    let taken = ask(json!({"set":{"roman":"sujal","value":"सुजाल"}}));
    assert_eq!((&taken["error"], &taken["present"]), (&json!("exists"), &json!("सुजल")));
    assert_eq!(taken["words"], json!({"sujal":"सुजल"}));
    assert_eq!(ask(json!({"set":{"roman":"sujal","value":"सुजाल","replace":true}}))["words"]["sujal"], "सुजाल");
    assert_eq!(ask(json!({"remove":"sujal"}))["table"], r#"{"v":1,"words":{}}"#);
    assert_eq!(dispatch(&json!({"op":"myWords","table":r#"{"v":2}"#,"remove":"a"})).unwrap(), Value::Null);
}

#[test]
fn a_saved_word_comes_first_in_both_nepali_modes() {
    let saved = [("neptype", "नेप्टाइप"), ("iphone", "iPhone"), ("sam", "sam"), ("esewa", "इसेवा"), ("rambdr", "राम बहादुर")];
    for mode in [0, 2] {
        for (typed, first) in [
            ("neptype", "नेप्टाइप"), ("NepType", "नेप्टाइप"), ("NEPTYPE", "नेप्टाइप"), ("iphone", "iPhone"), ("Sam", "Sam"), ("eSewa", "इसेवा"),
            ("rambdr", "राम बहादुर"), ("neptype,", "नेप्टाइप,"), ("(neptype)", "(नेप्टाइप)"), ("neptypema", "नेप्टाइपमा"), ("neptypeko", "नेप्टाइपको"),
            ("neptypeharulai", "नेप्टाइपहरूलाई"), ("iphoneko", "iPhoneको"), ("Samko", "Samको"),
        ] {
            let choices = offered(typed, mode, &saved);
            assert_eq!(choices[0], first, "{typed} in {mode}");
            assert!(choices.iter().any(|c| c == typed), "{typed} in {mode}: {choices:?}");
        }
        // The others keep their order.
        let without: Vec<String> = offered("neptype", mode, &[]).into_iter().filter(|c| c != "नेप्टाइप").collect();
        assert_eq!(offered("neptype", mode, &saved)[1..], without);
        assert_eq!(offered("pani", mode, &saved), offered("pani", mode, &[]));
    }
    assert_eq!(session("iphone", 0, json!({"myWords":map(&saved)}))["markedText"], "iPhone");
}

#[test]
fn endings_leave_words_of_their_own_alone() {
    for mode in [0, 2] {
        assert_eq!(offered("janma", mode, &[("jan", "ज्यान")])[..2], ["जन्म", "ज्यानमा"]);
        assert_eq!(offered("rama", mode, &[("ra", "रा")]), offered("rama", mode, &[]));
        assert_eq!(offered("ramko", mode, &[("ram", "राम्"), ("ramko", "रामको")])[0], "रामको");
    }
    // The longest spelling is used.
    assert_eq!(list(&[("nep", "क"), ("nepma", "ख")]).find("nepmako").unwrap().word, "खको");
    assert_eq!(list(&[("nep", "क")]).find("nepmako"), None);
}

#[test]
fn a_saved_word_goes_before_a_short_form_and_a_learned_word() {
    let choices = offered("da.", 0, &[("da", "दा")]);
    assert_eq!(choices[0], "दा।");
    assert!(choices.contains(&"डा.".to_string()), "{choices:?}");
    let learned = json!({"pani":"पानी"});
    let both = session("pani", 0, json!({"learned":learned,"myWords":{"pani":"पनी"}}));
    assert_eq!(strings(&both["candidates"])[..3], ["पनी", "पानी", "पनि"]);
    assert_eq!(strings(&session("pani", 0, json!({"learned":learned}))["candidates"])[0], "पानी");
}

#[test]
fn a_word_picked_or_taken_up_again_stays_first() {
    let request = |actions: Value| dispatch(&json!({"op":"session","mode":0,"myWords":{"ram":"रामु"},"actions":actions})).unwrap();
    let resumed = request(json!([{"op":"resume","before":"राम","after":"","typed":"ram"}]));
    assert_eq!(strings(&resumed["candidates"])[..2], ["राम", "रामु"]);
    let picked = request(json!([{"op":"append","text":"ram"},{"op":"select","text":"रम"},{"op":"append","text":"ko"}]));
    assert_eq!(strings(&picked["candidates"])[0], "रमको");
    assert!(!resumed["state"].to_string().contains("रामु"), "the list is not part of the state");
}

#[test]
fn text_that_is_not_a_word_stays_as_typed() {
    let saved = [("neptype", "नेप्टाइप"), ("com", "कम"), ("esewa", "इसेवा")];
    for typed in ["neptype.com", "me@neptype.com", "https://neptype.com/neptype", "`neptype`", "#neptype", "@eSewa", "#eSewa", "neptype1", "src/neptype", "my_neptype"] {
        for mode in [0, 2] {
            assert_eq!(offered(typed, mode, &saved), offered(typed, mode, &[]), "{typed}");
            assert_eq!(offered(typed, mode, &saved)[0], typed);
            assert_eq!(pad(typed, mode, &saved).rendered().text, pad(typed, mode, &[]).rendered().text, "{typed}");
        }
    }
    // Text joined at a comma.
    assert_eq!(offered("ramro,eSewa", 0, &saved)[0], "राम्रो,इसेवा");
}

fn pad(text: &str, mode: u8, entries: &[(&str, &str)]) -> Composer {
    let mut pad = Composer::default();
    pad.my_words = list(entries);
    pad.set_mode(mode);
    pad.set_source(text.into());
    pad
}
fn word(pad: &Composer, at: usize) -> Token {
    pad.words().into_iter().find(|token| token.start == at).unwrap()
}

#[test]
fn the_pad_writes_saved_words() {
    let saved = [("neptype", "नेप्टाइप"), ("da", "दा"), ("jan", "ज्यान"), ("iphone", "iPhone")];
    for (typed, written) in [("neptype ma", "नेप्टाइप मा"), ("da. ram", "दा। राम"), ("NepType iphoneko", "नेप्टाइप iPhoneको"), ("janma", "जन्म")] {
        for mode in [0, 2] {
            assert_eq!(pad(typed, mode, &saved).rendered().text, written);
        }
    }
    assert_eq!(pad("neptype", 1, &saved).rendered().text, "neptype");
}

#[test]
fn picks_in_the_pad_undo_and_redo() {
    let mut pad = pad("neptype", 0, &[("neptype", "नेप्टाइप")]);
    pad.choose(&word(&pad, 0), "neptype".into());
    assert_eq!(pad.rendered().text, "neptype");
    pad.undo();
    assert_eq!(pad.rendered().text, "नेप्टाइप");
    pad.redo();
    assert_eq!(pad.rendered().text, "neptype");
    pad.choose(&word(&pad, 0), "नेप्टाइप".into());
    assert_eq!(pad.rendered().text, "नेप्टाइप");
    // A word that is never offered without the list can be picked too, and stays picked.
    let mut pad = self::pad("ram", 0, &[("ram", "रामु")]);
    pad.choose(&word(&pad, 0), "राम".into());
    pad.choose(&word(&pad, 0), "रामु".into());
    pad.my_words = MyWords::default();
    pad.set_source("ram ghar".into());
    assert_eq!(pad.rendered().text, "रामु घर");
}

#[test]
fn a_changed_list_leaves_the_words_in_the_pad() {
    let mut pad = pad("neptype eSewa", 0, &[("neptype", "नेप्टाइप"), ("esewa", "इसेवा")]);
    assert_eq!(pad.rendered().text, "नेप्टाइप इसेवा");
    pad.my_words = MyWords::default();
    pad.set_source("neptype eSewa ghar".into());
    assert_eq!(pad.rendered().text, "नेप्टाइप इसेवा घर");
    pad.set_source("ma neptype eSewa ghar".into());
    assert_eq!(pad.rendered().text, "म नेप्टाइप इसेवा घर");
    // Picked, then deleted from the list.
    let mut pad = self::pad("eSewa", 0, &[("esewa", "इसेवा")]);
    pad.choose(&word(&pad, 0), "eSewa".into());
    assert_eq!(pad.rendered().text, "eSewa");
    pad.choose(&word(&pad, 0), "इसेवा".into());
    pad.my_words = MyWords::default();
    pad.set_source("eSewa ghar".into());
    assert_eq!(pad.rendered().text, "इसेवा घर");
    // Added while the text is open: only new words get it.
    let mut pad = self::pad("ram eSewa", 0, &[]);
    pad.my_words = list(&[("ram", "रामु"), ("esewa", "इसेवा")]);
    pad.set_source("ram eSewa ram".into());
    assert_eq!(pad.rendered().text, "राम eSewa रामु");
}

#[test]
fn dictation_moves_saved_words_with_the_text() {
    let mut pad = pad("neptype", 0, &[("neptype", "नेप्टाइप")]);
    pad.my_words = MyWords::default();
    pad.voice("घर", 0, 0, 0).unwrap();
    assert!(pad.rendered().text.contains("घर") && pad.rendered().text.ends_with("नेप्टाइप"), "{}", pad.rendered().text);
}

#[test]
fn keyboard_and_pad_agree() {
    let saved = [("neptype", "नेप्टाइप"), ("jan", "ज्यान"), ("sam", "sam"), ("esewa", "इसेवा"), ("pani", "पनी"), ("iphone", "iPhone")];
    for typed in ["neptype", "neptypema", "janma", "Sam", "samko", "eSewa", "pani", "iphoneko", "ghar"] {
        for mode in [0, 2] {
            let first = offered(typed, mode, &saved)[0].clone();
            let pad = pad(typed, mode, &saved);
            assert_eq!(pad.rendered().text, first, "{typed}");
            let reply = dispatch(&json!({"op":"composer","state":pad,"choicesFor":word(&pad, 0)})).unwrap();
            assert_eq!(strings(&reply["choices"])[0], first, "{typed}");
            let at = dispatch(&json!({"op":"composer","state":pad,"choicesFor":1})).unwrap();
            assert_eq!((&at["choices"], &at["word"]), (&reply["choices"], &json!(word(&pad, 0))));
            let reply = dispatch(&json!({"op":"pad","source":typed,"mode":mode,"caret":1,"myWords":map(&saved)})).unwrap();
            assert_eq!((strings(&reply["candidates"])[0].as_str(), reply["rendered"]["text"].as_str().unwrap()), (first.as_str(), first.as_str()), "{typed}");
        }
    }
}

#[test]
fn a_spelling_with_a_saved_word_learns_nothing() {
    let pick = |table: &str, roman: &str, value: &str, saved: Value| {
        dispatch(&json!({"op":"learned","table":table,"now":1_800_000_000,"myWords":saved,"pick":{"roman":roman,"value":value,"mode":0}})).unwrap()
    };
    let mut table = String::new();
    for _ in 0..2 {
        table = pick(&table, "sujal", "शुजल", json!({}))["table"].as_str().unwrap().into();
    }
    for _ in 0..10 {
        for (roman, value) in [("sujal", "सुजल"), ("sujal,", "सुजल,"), ("Sujalko", "सुजलको")] {
            assert_eq!(pick(&table, roman, value, json!({"sujal":"सुजाल"}))["table"], table.as_str(), "{roman}");
        }
    }
    let learned = pick(&table, "ram1", "x", json!({}))["preferences"].clone();
    assert_eq!(strings(&session("sujal", 0, json!({"learned":learned,"myWords":{"sujal":"सुजाल"}}))["candidates"])[..2], ["सुजाल", "शुजल"]);
    assert_eq!(strings(&session("sujal", 0, json!({"learned":learned}))["candidates"])[0], "शुजल");
    // A word of its own still learns, and picks can put the saved word before it.
    let saved = json!({"jan":"ज्यान"});
    assert_ne!(pick("", "janma", "जनम", saved.clone())["table"], r#"{"v":1,"spellings":{}}"#);
    let mut table = String::new();
    for _ in 0..3 { table = pick(&table, "janma", "ज्यानमा", saved.clone())["table"].as_str().unwrap().to_string(); }
    let learned = pick(&table, "ram1", "x", json!({}))["preferences"].clone();
    for mode in [0, 2] {
        assert_eq!(strings(&session("janma", mode, json!({"learned":learned,"myWords":saved}))["candidates"])[..2], ["ज्यानमा", "जन्म"]);
        assert_eq!(strings(&session("janma", mode, json!({"learned":learned}))["candidates"])[0], "जन्म");
        let mut pad = Composer::default();
        pad.set_mode(mode);
        pad.my_words = list(&[("jan", "ज्यान")]);
        pad.set_preferences(serde_json::from_value(learned.clone()).unwrap());
        pad.set_source("janma".into());
        let reply = dispatch(&json!({"op":"composer","state":pad,"choicesFor":1})).unwrap();
        assert_eq!((strings(&reply["choices"])[0].as_str(), pad.rendered().text.as_str()), ("ज्यानमा", "ज्यानमा"));
        // The entry goes, and what was learned from it too. The word in the text stays.
        pad.set_my_words(MyWords::default());
        assert_eq!(pad.rendered().text, "ज्यानमा");
        pad.set_source("janma janma".into());
        assert_eq!(pad.rendered().text, "ज्यानमा जन्म");
        // Both apps send the list and then the learned words when the entry is back.
        pad.set_my_words(list(&[("jan", "ज्यान")]));
        pad.set_preferences(serde_json::from_value(learned.clone()).unwrap());
        pad.set_source("janma janma janma".into());
        assert_eq!(pad.rendered().text, "ज्यानमा जन्म ज्यानमा");
    }
}

#[test]
fn english_leaves_saved_words_alone() {
    let ask = |before: &str, mode: u8, saved: Value| dispatch(&json!({"op":"englishSuggestions","before":before,"after":"","mode":mode,"myWords":saved})).unwrap();
    for mode in [0, 1] {
        assert_eq!(ask("teh", mode, json!({}))["correction"], "the");
        for typed in ["teh", "Teh", "TEH"] {
            let reply = ask(typed, mode, json!({"teh":"तेह"}));
            assert_eq!(reply["correction"], Value::Null, "{typed}");
            assert!(!reply.to_string().contains("तेह"));
        }
        // Written like a saved word of another spelling.
        assert_eq!(ask("teh", mode, json!({"tehh":"teh"}))["correction"], Value::Null);
    }
    assert_eq!(ask("tehko", 1, json!({"teh":"तेह"})), ask("tehko", 1, json!({})));
    assert_eq!(ask("iphone", 1, json!({"iphone":"iPhone"}))["suggestions"][0], "iPhone");
    // Capitals that get no English suggestions still get the saved word.
    assert_eq!(ask("iPHone", 1, json!({"iphone":"iPhone"}))["suggestions"], json!(["iPhone"]));
    assert!(!ask("iPhone", 1, json!({"iphone":"iPhone"})).to_string().contains(r#""suggestions":["iPhone"#));
    assert_eq!(ask("`teh", 1, json!({"teh":"तेह"})), Value::Null);
}

#[test]
fn a_word_leads_to_its_entry() {
    let found = |roman: &str, written: &str| {
        let table = r#"{"v":1,"words":{"iphone":"iPhone","neptype":"नेप्टाइप","rambdr":"राम बहादुर","sam":"sam"}}"#;
        dispatch(&json!({"op":"myWords","table":table,"find":{"roman":roman,"written":written}})).unwrap()["found"]["roman"].as_str().map(String::from)
    };
    for (roman, written, key) in [
        ("neptype", "", "neptype"), ("NepTypema,", "", "neptype"), ("ramro,neptype", "", "neptype"), ("neptype,ramro", "", "neptype"), ("", "नेप्टाइप", "neptype"), ("", "नेप्टाइपहरूलाई", "neptype"),
        ("", "नेप्टाइप।", "neptype"), ("", "नेप्टाइप,राम्रो", "neptype"), ("neptype,ramro", "नेप्टाइप,राम्रो", "neptype"), ("", "बहादुर", "rambdr"), ("bahadur", "बहादुर", "rambdr"), ("", "Samko", "sam"), ("", "iPhoneको", "iphone"),
    ] {
        assert_eq!(found(roman, written).as_deref(), Some(key).filter(|_| written != "Samko"), "{roman} {written}");
    }
    assert_eq!(found("", "Samको").as_deref(), Some("sam"));
    for (roman, written) in [("pani", "पानी"), ("neptype.com", ""), ("", "iphone"), ("", ""), ("", "नेप्टाइपर")] {
        assert_eq!(found(roman, written), None, "{roman} {written}");
    }
}

#[test]
fn an_empty_list_changes_nothing() {
    for (typed, mode) in [("neptype", 0), ("da.", 0), ("eSewa", 2), ("janma", 2), ("ramro,iPhone", 0), ("teh", 0)] {
        assert_eq!(session(typed, mode, json!({})), session(typed, mode, json!({"myWords":{}})), "{typed}");
        let composer = |extra: Value| {
            let mut request = json!({"op":"pad","source":typed,"mode":mode,"caret":1});
            request.as_object_mut().unwrap().extend(extra.as_object().unwrap().clone());
            dispatch(&request).unwrap()
        };
        assert_eq!(composer(json!({})), composer(json!({"myWords":{}})), "{typed}");
    }
}

/// `cargo test --release my_words_time -- --ignored --nocapture`
#[test]
#[ignore]
fn my_words_time() {
    let typed = ["neptype", "janma", "ramro", "savedabcko", "kathmandu"];
    for (name, words) in [("0", json!({})), ("500", json!(full()))] {
        let request = |typed: &str| json!({"op":"session","mode":0,"myWords":words,"actions":[{"op":"append","text":typed}]}).to_string();
        typed.iter().for_each(|typed| drop(neptype_engine::query(&request(typed)).unwrap()));
        let requests: Vec<String> = typed.iter().map(|typed| request(typed)).collect();
        let start = std::time::Instant::now();
        (0..200).for_each(|_| requests.iter().for_each(|request| drop(neptype_engine::query(request).unwrap())));
        println!("{name} entries: {:.3} ms a query", start.elapsed().as_secs_f64() * 1000.0 / (200 * requests.len()) as f64);
    }
}
