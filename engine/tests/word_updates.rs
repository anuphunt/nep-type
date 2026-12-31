//! Word updates from end to end: a signed file is saved, loaded and typed with. The words in
//! use are settled once for each process, so every test runs its body in one of its own.
use neptype_engine::{
    core::{self, Composer},
    dispatch, english, learning,
    my_words::MyWords,
    words::{self, Words},
};
use serde_json::{json, Value};
use std::{
    ffi::{c_char, c_void, CStr, CString},
    fs,
    path::{Path, PathBuf},
    process::Command,
};

extern "C" {
    fn neptype_engine_create(directory: *const c_char) -> *mut c_void;
    fn neptype_dictionary_id() -> *const c_char;
    fn neptype_engine_query(request: *const c_char) -> *mut c_char;
    fn neptype_learned_pick(table: *const c_char, roman: *const c_char, value: *const c_char, mode: i32, picked: i32, now: i64) -> *mut c_char;
    fn neptype_engine_continued_candidates(word: *const c_char, spelled: *const c_char, roman: *const c_char, mode: i32) -> *mut c_void;
    fn neptype_words_compatibility() -> u32;
    fn neptype_words_wanted(folder: *const c_char, latest: *const c_char, length: usize) -> i64;
    fn neptype_words_save(folder: *const c_char, data: *const u8, length: usize) -> i32;
    fn neptype_words_load(folder: *const c_char) -> i64;
    fn neptype_words_revision() -> i64;
}
fn c(text: &str) -> CString {
    CString::new(text).unwrap()
}
fn path(folder: &Path) -> CString {
    c(folder.to_str().unwrap())
}

/// Runs `body` in a process of its own with an empty folder; `name` is the test's own name.
fn alone(name: &str, body: impl FnOnce(&Path)) {
    const CASE: &str = "NEPTYPE_WORD_UPDATE_CASE";
    if let Some(folder) = std::env::var_os(CASE) {
        return body(Path::new(&folder));
    }
    let folder = std::env::temp_dir().join(format!("neptype-word-update-{name}-{}", std::process::id()));
    let _ = fs::remove_dir_all(&folder);
    fs::create_dir_all(&folder).unwrap();
    let output = Command::new(std::env::current_exe().unwrap()).args([name, "--exact"]).env(CASE, &folder).output().unwrap();
    let _ = fs::remove_dir_all(&folder);
    let text = String::from_utf8_lossy(&output.stdout);
    assert!(output.status.success() && text.contains("1 passed"), "{text}{}", String::from_utf8_lossy(&output.stderr));
}

/// The revision `n` after the built-in one. Asking the engine would settle the words.
fn after(n: i64) -> i64 {
    let built_in: Value = serde_json::from_str(include_str!("../data/word-update.json")).unwrap();
    built_in["revision"].as_i64().unwrap() + n
}
/// The built-in lists as a word update, before a test changes them.
fn lists() -> Value {
    let data = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("data");
    let text = |name: &str| fs::read_to_string(data.join(name)).unwrap();
    let plain = |name: &str| text(name).lines().filter(|l| !l.is_empty() && !l.starts_with('#')).map(String::from).collect::<Vec<_>>();
    let common: Value = serde_json::from_str(&text("common-spelling-preferences.json")).unwrap();
    json!({
        "compatibility": 1, "published": "2027-01-10", "license": "MIT",
        "spellings": common["spellings"], "forms": common["forms"],
        "english_everyday": plain("english-everyday-words.txt"), "english_or_nepali": plain("english-or-nepali-words.txt"),
        "non_nepali": plain("non-nepali-words.txt"), "nepali_keep": plain("nepali-keep-words.txt"),
    })
}
fn add(lists: &mut Value, list: &str, word: &str) {
    let mut words: Vec<String> = serde_json::from_value(lists[list].clone()).unwrap();
    words.push(word.into());
    words.sort();
    words.dedup();
    lists[list] = json!(words);
}
fn save(folder: &Path, revision: i64, mut lists: Value) -> i32 {
    lists["revision"] = json!(revision);
    let file = words::sign_for_tests(lists.to_string().as_bytes());
    unsafe { neptype_words_save(path(folder).as_ptr(), file.as_ptr(), file.len()) }
}
fn load(folder: &Path) -> i64 {
    unsafe { neptype_words_load(path(folder).as_ptr()) }
}
/// Saves the built-in lists with `change` made to them, and loads them.
fn use_words(folder: &Path, change: impl FnOnce(&mut Value)) {
    let mut lists = lists();
    change(&mut lists);
    assert_eq!(save(folder, after(1), lists), 0);
    assert_eq!(load(folder), after(1));
}
fn first(roman: &str) -> String {
    core::candidates(roman)[0].clone()
}
/// A Roman spelling no list has, so only a word update can give it this word.
fn with_new_word(lists: &mut Value) {
    lists["spellings"]["qwxqz"] = json!(["नेप्टाइप"]);
}

#[test]
fn a_saved_file_is_typed_with() {
    alone("a_saved_file_is_typed_with", |folder| {
        use_words(folder, |lists| {
            with_new_word(lists);
            add(lists, "nepali_keep", "teh");
        });
        assert_eq!(first("qwxqz"), "नेप्टाइप");
        assert_eq!(english::suggestions("teh", "").and_then(|s| s.correction), None);
        assert_eq!(english::suggestions("recieve", "").and_then(|s| s.correction).as_deref(), Some("receive"));
        assert_eq!(unsafe { neptype_words_revision() }, after(1));
    });
}
#[test]
fn each_plain_list_is_used() {
    alone("each_plain_list_is_used", |folder| {
        assert_ne!(lists()["english_everyday"].as_array().unwrap().iter().find(|w| *w == "netflix"), None);
        use_words(folder, |lists| {
            let everyday = lists["english_everyday"].as_array().unwrap().iter().filter(|w| *w != "netflix").cloned().collect::<Vec<_>>();
            lists["english_everyday"] = json!(everyday);
            add(lists, "english_or_nepali", "water");
            add(lists, "non_nepali", "पानी");
        });
        let d = neptype_engine::dictionary::Dictionaries::shared();
        assert!(!d.stays_english("netflix") && d.either_language("water") && !d.stays_english("water"));
        assert!(!core::candidates("pani").contains(&"पानी".to_string()));
    });
}
#[test]
fn the_built_in_words_are_used_without_a_file() {
    alone("the_built_in_words_are_used_without_a_file", |folder| {
        assert_eq!(load(&folder.join("missing")), after(0));
        assert_ne!(first("qwxqz"), "नेप्टाइप");
        assert_eq!(english::suggestions("teh", "").and_then(|s| s.correction).as_deref(), Some("the"));
    });
}
#[test]
fn a_damaged_file_gives_the_built_in_words() {
    alone("a_damaged_file_gives_the_built_in_words", |folder| {
        let mut lists = lists();
        with_new_word(&mut lists);
        assert_eq!(save(folder, after(1), lists), 0);
        let mut data = fs::read(folder.join(words::FILE)).unwrap();
        *data.last_mut().unwrap() ^= 1;
        fs::write(folder.join(words::FILE), data).unwrap();
        assert_eq!(load(folder), after(0));
        assert_ne!(first("qwxqz"), "नेप्टाइप");
    });
}
#[test]
fn asking_and_saving_do_not_settle_the_words() {
    alone("asking_and_saving_do_not_settle_the_words", |folder| {
        let latest = format!(r#"{{"revision":{}}}"#, after(1));
        let wanted = |folder: *const c_char| unsafe { neptype_words_wanted(folder, latest.as_ptr().cast(), latest.len()) };
        assert_eq!(unsafe { neptype_words_compatibility() }, 1);
        assert_eq!(wanted(path(folder).as_ptr()), after(1));
        assert_eq!(wanted(std::ptr::null()), -1);
        assert_eq!(unsafe { neptype_words_wanted(path(folder).as_ptr(), std::ptr::null(), 5) }, -1);
        assert_eq!(unsafe { neptype_words_save(path(folder).as_ptr(), std::ptr::null(), 5) }, 1);
        assert_eq!(unsafe { neptype_words_save(path(folder).as_ptr(), b"none".as_ptr(), 4) }, 1);
        use_words(folder, with_new_word);
        assert_eq!(first("qwxqz"), "नेप्टाइप");
    });
}
#[test]
fn words_saved_while_typing_wait_for_the_next_start() {
    alone("words_saved_while_typing_wait_for_the_next_start", |folder| {
        use_words(folder, with_new_word);
        assert_eq!(first("qwxqz"), "नेप्टाइप");
        let mut newer = lists();
        newer["spellings"]["qwxqz"] = json!(["नेपटाइप"]);
        assert_eq!(save(folder, after(2), newer), 0);
        assert_eq!(first("qwxqz"), "नेप्टाइप");
        assert_eq!(unsafe { neptype_words_revision() }, after(1));
        let latest = format!(r#"{{"revision":{}}}"#, after(2));
        assert_eq!(unsafe { neptype_words_wanted(path(folder).as_ptr(), latest.as_ptr().cast(), latest.len()) }, 0);
        assert_eq!(load(folder), after(1));
    });
}

/// Loading after `call` changes nothing and returns the built-in revision.
fn too_late(name: &str, call: impl FnOnce()) {
    alone(name, |folder| {
        let mut lists = lists();
        with_new_word(&mut lists);
        assert_eq!(save(folder, after(1), lists), 0);
        call();
        assert_eq!(load(folder), after(0));
        assert_ne!(first("qwxqz"), "नेप्टाइप");
    });
}
#[test]
fn too_late_after_create() {
    too_late("too_late_after_create", || assert!(!unsafe { neptype_engine_create(std::ptr::null()) }.is_null()));
}
#[test]
fn too_late_after_dictionary_id() {
    too_late("too_late_after_dictionary_id", || assert_eq!(unsafe { CStr::from_ptr(neptype_dictionary_id()) }.count_bytes(), 64));
}
#[test]
fn too_late_after_a_query() {
    too_late("too_late_after_a_query", || {
        assert!(!unsafe { neptype_engine_query(c(r#"{"op":"candidates","source":"pani"}"#).as_ptr()) }.is_null());
    });
}
#[test]
fn too_late_after_revision() {
    too_late("too_late_after_revision", || assert_eq!(unsafe { neptype_words_revision() }, after(0)));
}
#[test]
fn too_late_after_a_learned_pick() {
    too_late("too_late_after_a_learned_pick", || {
        let text = unsafe { neptype_learned_pick(std::ptr::null(), c("pani").as_ptr(), c("पानी").as_ptr(), 0, 1, 1_800_000_000) };
        assert!(!text.is_null());
    });
}
#[test]
fn too_late_after_continued_candidates() {
    too_late("too_late_after_continued_candidates", || {
        unsafe { neptype_engine_continued_candidates(c("घर").as_ptr(), c("ghar").as_ptr(), c("gharma").as_ptr(), 0) };
    });
}

// Learned words: `pani` offers पनि first and पानी later.
const LEARNED: &str = r#"{"v":1,"spellings":{"pani":{"t":1800000000,"words":{"पानी":400}}}}"#;
/// What typing `pani` offers with पानी learned.
fn learned() -> Vec<String> {
    let preferences = learning::preferences(LEARNED).ok().unwrap();
    assert_eq!(preferences.get("pani").map(String::as_str), Some("पानी"));
    let request = json!({"op":"session","mode":0,"learned":preferences,"actions":[{"op":"append","text":"pani"}]});
    serde_json::from_value(dispatch(&request).unwrap()["candidates"].clone()).unwrap()
}
#[test]
fn a_learned_word_leads_with_the_built_in_words() {
    alone("a_learned_word_leads_with_the_built_in_words", |_| assert_eq!(learned()[0], "पानी"));
}
#[test]
fn a_learned_word_leads_over_a_new_first_spelling() {
    alone("a_learned_word_leads_over_a_new_first_spelling", |folder| {
        use_words(folder, |lists| lists["spellings"]["pani"] = json!(["पनी", "पनि", "पानी"]));
        assert_eq!(first("pani"), "पनी");
        let offered = learned();
        assert_eq!(offered[0], "पानी");
        assert!(offered.contains(&"pani".to_string()), "the typed word is offered: {offered:?}");
    });
}
#[test]
fn a_learned_word_that_is_no_longer_offered_gives_way() {
    alone("a_learned_word_that_is_no_longer_offered_gives_way", |folder| {
        let removed = "नेप्टाइप";
        // A word only the lists offer, so removing it takes it away.
        use_words(folder, |lists| lists["spellings"]["qwxqz"] = json!(["नेपटाइप"]));
        assert!(!core::candidates("qwxqz").contains(&removed.to_string()));
        let request = json!({"op":"session","mode":0,"learned":{"qwxqz":removed},"actions":[{"op":"append","text":"qwxqz"}]});
        assert_eq!(dispatch(&request).unwrap()["candidates"][0], "नेपटाइप");
    });
}
#[test]
fn a_learned_word_that_is_blocked_gives_way() {
    alone("a_learned_word_that_is_blocked_gives_way", |folder| {
        use_words(folder, |lists| add(lists, "non_nepali", "पानी"));
        let offered = learned();
        assert_eq!(offered[0], "पनि");
        assert!(!offered.contains(&"पानी".to_string()));
    });
}

// My words: the person saved पानी for `pani`.
fn my_words_come_first(name: &str, change: impl FnOnce(&mut Value)) {
    alone(name, |folder| {
        use_words(folder, change);
        let stored = r#"{"v":1,"words":{"pani":"पानी"}}"#;
        let words = MyWords::parse(stored).unwrap();
        for mode in [0, 2] {
            let keyboard = json!({"op":"session","mode":mode,"myWords":words,"actions":[{"op":"append","text":"pani"}]});
            let reply = dispatch(&keyboard).unwrap();
            assert_eq!(reply["candidates"][0], "पानी", "keyboard, mode {mode}");
            let mut pad = Composer::default();
            let request = json!({"op":"pad","mode":mode,"myWords":words,"source":"pani","caret":4});
            let reply = neptype_engine::composer_update(&mut pad, &request).unwrap();
            assert_eq!(reply["rendered"]["text"], "पानी", "pad, mode {mode}: {reply}");
            assert_eq!(reply["candidates"][0], "पानी", "pad, mode {mode}");
        }
        assert_eq!(words.text(), stored);
    });
}
#[test]
fn my_words_lead_over_a_new_first_spelling() {
    my_words_come_first("my_words_lead_over_a_new_first_spelling", |lists| lists["spellings"]["pani"] = json!(["पनी", "पनि"]));
}
#[test]
fn my_words_lead_after_the_word_is_removed() {
    my_words_come_first("my_words_lead_after_the_word_is_removed", |lists| {
        lists["spellings"]["pani"] = json!(["पनि"]);
        lists["forms"].as_object_mut().unwrap().remove("pani");
    });
}
#[test]
fn my_words_lead_after_the_word_is_blocked() {
    my_words_come_first("my_words_lead_after_the_word_is_blocked", |lists| add(lists, "non_nepali", "पानी"));
}

// Saved drafts.
fn draft(source: &str, choices: Value) -> (Composer, Value) {
    let mut pad = Composer::default();
    let request = json!({"op":"pad","mode":0,"source":source,"caret":0,"restoreChoices":choices});
    let reply = neptype_engine::composer_update(&mut pad, &request).unwrap();
    (pad, reply)
}
#[test]
fn a_draft_keeps_a_chosen_spelling_that_is_no_longer_offered() {
    alone("a_draft_keeps_a_chosen_spelling_that_is_no_longer_offered", |folder| {
        use_words(folder, |lists| lists["spellings"]["qwxqz"] = json!(["नेपटाइप"]));
        assert!(!core::candidates("qwxqz").contains(&"नेप्टाइप".to_string()));
        let (mut pad, reply) = draft("qwxqz ghar", json!({"0": "नेप्टाइप"}));
        assert_eq!(reply["rendered"]["text"], "नेप्टाइप घर");
        // Typing and tapping still insert only what is offered.
        let token = pad.words()[1].clone();
        pad.choose(&token, "अर्कै".into());
        assert_eq!(pad.rendered_from(pad.context()).text, "नेप्टाइप घर");
        // The choice is an undo step, as before.
        pad.undo();
        assert_eq!(pad.rendered_from(pad.context()).text, "नेपटाइप घर");
    });
}
#[test]
fn a_draft_keeps_a_chosen_word_with_a_capital_inside() {
    alone("a_draft_keeps_a_chosen_word_with_a_capital_inside", |folder| {
        use_words(folder, |lists| {
            for table in ["spellings", "forms"] {
                lists[table].as_object_mut().unwrap().remove("chindina");
            }
        });
        let (pad, reply) = draft("chinDina", json!({}));
        assert!(pad.words()[0].literal, "the word is literal without the entry");
        assert_eq!(reply["rendered"]["text"], "chinDina");
        assert_eq!(draft("chinDina", json!({"0": "चिन्दिनँ"})).1["rendered"]["text"], "चिन्दिनँ");
    });
}
#[test]
fn the_words_in_use_are_the_built_in_ones_here() {
    // The tests that follow share this process, which loads no word update.
    if std::env::var_os("NEPTYPE_WORD_UPDATE_CASE").is_none() {
        assert_eq!(i64::from(Words::shared().revision()), after(0));
    }
}
#[test]
fn a_draft_keeps_a_word_picked_from_my_words_after_its_entry_is_deleted() {
    assert_eq!(draft("ma eSewa bata", json!({"3": "ईसेवा"})).1["rendered"]["text"], "म ईसेवा बाट");
}
#[test]
fn a_saved_choice_never_replaces_text_that_stays_as_typed() {
    for source in ["https://eSewa.com", "eSewa@mail.com", "/usr/eSewa", "`eSewa`", "@eSewa", "#eSewa", "x/eSewa"] {
        let plain = draft(source, json!({})).1["rendered"]["text"].clone();
        let choices: Value = (0..source.len()).map(|at| (at.to_string(), json!("ईसेवा"))).collect::<serde_json::Map<_, _>>().into();
        assert_eq!(draft(source, choices).1["rendered"]["text"], plain, "{source}");
    }
}
#[test]
fn a_saved_choice_that_fits_no_word_is_ignored() {
    let long = "क".repeat(342);
    assert_eq!(draft("eSewa", json!({"0": "क".repeat(341)})).1["rendered"]["text"], "क".repeat(341));
    for choices in [json!({"1": "घर"}), json!({"9": "घर"}), json!({"0": long}), json!({"0": "घ\nर"}), json!({"0": ""}), json!({"0": " "}), json!({"0": 5})] {
        assert_eq!(draft("eSewa", choices.clone()).1["rendered"]["text"], "eSewa", "{choices}");
    }
    let mut pad = Composer::default();
    let request = json!({"op":"pad","mode":1,"source":"pani","caret":0,"restoreChoices":{"0":"पानी"}});
    assert_eq!(neptype_engine::composer_update(&mut pad, &request).unwrap()["rendered"]["text"], "pani");
}
