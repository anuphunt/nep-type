//! Learned word choices: scores that fade, a word that comes first only when it clearly
//! leads, eviction of the least recently used spelling, and import of earlier saved spellings.
use neptype_engine::{
    core::{candidates, Session},
    dispatch,
    learning::{self, Newer, Table},
};
use serde_json::{json, Value};
use std::collections::BTreeMap;
use std::ffi::{c_char, CStr, CString};

extern "C" {
    fn neptype_engine_abi_version() -> u32;
    fn neptype_learned_pick(table: *const c_char, roman: *const c_char, value: *const c_char, mode: i32, picked: i32, now: i64) -> *mut c_char;
    fn neptype_learned_import(table: *const c_char, saved: *const c_char, pending: *const c_char, now: i64) -> *mut c_char;
    fn neptype_learned_preferences(table: *const c_char) -> *mut c_char;
    fn neptype_string_destroy(value: *mut c_char);
}

const DAY: i64 = 86_400;
const START: i64 = 1_800_000_000;
/// The engine's own first word in these rule tests.
const OWN: &str = "पनि";
const OTHER: &str = "पानी";
const EMPTY: &str = r#"{"v":1,"spellings":{}}"#;

fn own(_: &str) -> Option<String> {
    Some(OWN.into())
}
fn pick(table: &mut Table, word: &str, times: usize, now: i64) {
    for _ in 0..times {
        table.pick("pani", word, true, now, &own);
    }
}
fn used(table: &mut Table, word: &str, now: i64) {
    table.pick("pani", word, false, now, &own);
}
fn first(table: &Table) -> Option<String> {
    table.preferences().get("pani").cloned()
}
fn stored(table: &Table) -> Value {
    serde_json::from_str(&table.text()).unwrap()
}
fn points(table: &Table, word: &str) -> u64 {
    stored(table)["spellings"]["pani"]["words"][word].as_u64().unwrap_or(0)
}
fn map(pairs: &[(&str, &str)]) -> BTreeMap<String, String> {
    pairs.iter().map(|(roman, word)| (roman.to_string(), word.to_string())).collect()
}

#[test]
fn damaged_text_is_an_empty_table_and_the_next_pick_stores_a_valid_one() {
    for text in ["", "not json", "[]", r#"{"spellings":{}}"#, r#"{"v":0,"spellings":{}}"#] {
        let mut table = Table::parse(text).unwrap();
        assert_eq!(table, Table::default(), "{text}");
        pick(&mut table, OTHER, 1, START);
        assert_eq!(Table::parse(&table.text()).unwrap(), table);
        assert_eq!(table.text(), format!(r#"{{"v":1,"spellings":{{"pani":{{"t":{START},"words":{{"{OTHER}":100}}}}}}}}"#));
    }
}

#[test]
fn an_entry_outside_the_limits_is_dropped_alone() {
    let text = json!({"v":1,"spellings":{
        "pani":{"t":START,"words":{OTHER:300,"bad\nword":200,"":100,"big":401,"zero":0}},
        "Pani":{"t":START,"words":{OTHER:300}},
        "a.b":{"t":START,"words":{OTHER:300}},
        "empty":{"t":START,"words":{}},
        "five":{"t":START,"words":{"a":5,"b":4,"c":3,"d":2,"e":1}},
    }})
    .to_string();
    let table = Table::parse(&text).unwrap();
    assert_eq!(
        stored(&table)["spellings"],
        json!({"pani":{"t":START,"words":{OTHER:300}},"five":{"t":START,"words":{"a":5,"b":4,"c":3,"d":2}}})
    );
}

#[test]
fn a_table_from_a_newer_version_is_refused() {
    let newer = r#"{"v":2,"spellings":{}}"#;
    assert_eq!(Table::parse(newer), Err(Newer));
    assert_eq!(learning::pick(newer, "pani", OTHER, 0, true, START), Err(Newer));
    assert_eq!(learning::preferences(newer), Err(Newer));
    let reply = dispatch(&json!({"op":"learned","table":newer,"now":START,"pick":{"roman":"pani","value":OTHER}})).unwrap();
    assert_eq!(reply, Value::Null);
}

#[test]
fn old_picks_count_less() {
    let mut table = Table::default();
    pick(&mut table, OTHER, 4, START);
    assert_eq!(points(&table, OTHER), 400);
    // Two half-lives: 400 counts as 100 before the pick of another word takes its 50.
    pick(&mut table, OWN, 1, START + 180 * DAY);
    assert_eq!(points(&table, OTHER), 50);
    assert_eq!(points(&table, OWN), 100);
    let mut same = Table::default();
    pick(&mut same, OTHER, 4, START);
    pick(&mut same, OTHER, 1, START + 180 * DAY);
    assert_eq!(points(&same, OTHER), 200);
}

#[test]
fn two_picks_on_one_day_keep_their_weight() {
    let mut table = Table::default();
    pick(&mut table, OTHER, 2, START);
    assert_eq!(points(&table, OTHER), 200);
}

#[test]
fn a_clock_that_went_back_fades_nothing() {
    let mut table = Table::default();
    pick(&mut table, OTHER, 1, START);
    pick(&mut table, OTHER, 1, START - 100 * DAY);
    assert_eq!(points(&table, OTHER), 200);
    assert_eq!(stored(&table)["spellings"]["pani"]["t"], START - 100 * DAY);
}

#[test]
fn an_unset_clock_fades_nothing_and_is_never_stored() {
    let mut table = Table::default();
    pick(&mut table, OTHER, 1, START);
    // A flat battery: the phone thinks it is 1970.
    pick(&mut table, OTHER, 1, 3_600);
    assert_eq!(points(&table, OTHER), 200);
    assert_eq!(stored(&table)["spellings"]["pani"]["t"], START);
    pick(&mut table, OTHER, 1, START + DAY);
    assert_eq!(points(&table, OTHER), 298, "one day of fading, not decades");

    // A spelling first picked with the clock unset is not faded by the first real time.
    let mut early = Table::default();
    pick(&mut early, OTHER, 2, 3_600);
    pick(&mut early, OTHER, 1, START);
    assert_eq!(points(&early, OTHER), 300);
    assert_eq!(stored(&early)["spellings"]["pani"]["t"], START);

    let mut used_early = Table::default();
    pick(&mut used_early, OTHER, 2, START);
    let before = used_early.clone();
    used(&mut used_early, OTHER, 3_600);
    assert_eq!(used_early, before, "a use with an unset clock is ignored");
}

#[test]
fn a_word_comes_first_only_when_it_clearly_leads() {
    let mut table = Table::default();
    pick(&mut table, OTHER, 1, START);
    assert_eq!(first(&table), None, "one pick is not enough");
    pick(&mut table, OTHER, 1, START + 90 * DAY);
    assert_eq!(points(&table, OTHER), 150);
    assert_eq!(first(&table).as_deref(), Some(OTHER), "two picks within 90 days");

    let mut apart = Table::default();
    pick(&mut apart, OTHER, 1, START);
    pick(&mut apart, OTHER, 1, START + 91 * DAY);
    assert_eq!(points(&apart, OTHER), 149);
    assert_eq!(first(&apart), None, "two picks 91 days apart");
}

#[test]
fn the_roman_word_as_typed_can_come_first() {
    let mut table = Table::default();
    table.pick("Pani", "Pani", true, START, &own);
    table.pick("pani", "pani", true, START, &own);
    assert_eq!(first(&table).as_deref(), Some("pani"));
    // All Nepali never offers the Roman word first on its own.
    let mut session = Session { mode: 2, ..Default::default() };
    session.append("Pani");
    assert_ne!(session.candidates()[0], "Pani");
    session.set_learned(table.preferences().into_iter().collect());
    assert_eq!(session.candidates()[0], "Pani");
    assert_eq!(session.marked(), "Pani");
}

#[test]
fn a_stray_pick_does_not_erase_a_learned_word() {
    let mut table = Table::default();
    pick(&mut table, OTHER, 3, START);
    pick(&mut table, OWN, 1, START + 30 * DAY);
    assert_eq!(first(&table).as_deref(), Some(OTHER), "picked three times, a stray pick a month later");
    assert_eq!((points(&table, OTHER), points(&table, OWN)), (188, 100));

    let mut twice = Table::default();
    pick(&mut twice, OTHER, 2, START);
    pick(&mut twice, OWN, 1, START);
    assert_eq!(first(&twice).as_deref(), Some(OTHER), "picked twice, a stray pick the same day");

    // Long after, the stray pick wins the first place back for the engine, but erases nothing.
    let mut late = Table::default();
    pick(&mut late, OTHER, 3, START);
    pick(&mut late, OWN, 1, START + 80 * DAY);
    assert_eq!(first(&late), None);
    pick(&mut late, OTHER, 1, START + 80 * DAY);
    assert_eq!(first(&late).as_deref(), Some(OTHER), "one more pick restores it");
}

#[test]
fn seconds_between_picks_take_no_points() {
    let mut table = Table::default();
    pick(&mut table, OTHER, 1, START);
    pick(&mut table, OTHER, 1, START + 3);
    assert_eq!(points(&table, OTHER), 200);
    pick(&mut table, OWN, 1, START + 7);
    assert_eq!((points(&table, OTHER), points(&table, OWN)), (150, 100));
    assert_eq!(first(&table).as_deref(), Some(OTHER), "one stray pick a few seconds later");
}

#[test]
fn fading_starts_a_day_after_the_last_pick() {
    for (seconds, expected) in [(1, 200), (DAY - 1, 200), (DAY, 199)] {
        let mut table = Table::default();
        pick(&mut table, OTHER, 1, START);
        pick(&mut table, OTHER, 1, START + seconds);
        assert_eq!(points(&table, OTHER), expected, "{seconds} seconds apart");
        assert_eq!(stored(&table)["spellings"]["pani"]["t"], START + seconds, "the time of the last pick");
    }
}

#[test]
fn three_picks_of_another_word_replace_the_strongest_one() {
    let mut table = Table::default();
    pick(&mut table, OTHER, 7, START);
    assert_eq!(points(&table, OTHER), 400);
    pick(&mut table, "पाणि", 1, START);
    assert_eq!(first(&table).as_deref(), Some(OTHER));
    pick(&mut table, "पाणि", 1, START);
    assert_eq!(first(&table).as_deref(), Some(OTHER));
    pick(&mut table, "पाणि", 1, START);
    assert_eq!(first(&table).as_deref(), Some("पाणि"));
    assert_eq!((points(&table, OTHER), points(&table, "पाणि")), (250, 300));
}

#[test]
fn two_picks_of_the_engines_word_bring_its_order_back() {
    let mut table = Table::default();
    pick(&mut table, OTHER, 2, START);
    pick(&mut table, OWN, 2, START);
    assert_eq!(first(&table).as_deref(), Some(OWN), "the engine's own word leads again");
    assert_eq!(points(&table, OTHER), 100, "lowered, not erased");
    pick(&mut table, OWN, 2, START);
    assert_eq!(table, Table::default(), "with only the engine's word left, nothing is stored");
}

#[test]
fn a_pick_of_the_word_that_comes_first_keeps_it_first() {
    let mut table = Table::default();
    pick(&mut table, OTHER, 5, START);
    // Three years on the old score has faded to almost nothing; a pick must not demote it.
    pick(&mut table, OTHER, 1, START + 1095 * DAY);
    assert_eq!(first(&table).as_deref(), Some(OTHER));
    let mut by_use = Table::default();
    pick(&mut by_use, OTHER, 5, START);
    used(&mut by_use, OTHER, START + 1095 * DAY);
    assert_eq!(first(&by_use).as_deref(), Some(OTHER));
}

#[test]
fn picks_that_are_not_learned() {
    let mut table = Table::default();
    pick(&mut table, OWN, 3, START);
    assert_eq!(table, Table::default(), "the engine's first word with nothing stored");
    for (roman, word) in [("name@example.com", "x"), ("", "x"), ("pani2", "x"), ("pani", ""), ("pani", "a\tb"), (&"a".repeat(65), "x"), ("pani", &"क".repeat(342))] {
        table.pick(roman, word, true, START, &own);
        assert_eq!(table, Table::default(), "{roman} {}", word.len());
    }
}

#[test]
fn the_real_first_suggestion_stores_nothing() {
    let offered = candidates("pani");
    let table = learning::pick("", "pani", &offered[0], 0, true, START).unwrap();
    assert_eq!(table, EMPTY);
    let other = offered.iter().find(|word| **word != offered[0] && *word != "pani").unwrap();
    let table = learning::pick("", "pani", other, 0, true, START).unwrap();
    assert_eq!(learning::preferences(&table).unwrap().len(), 0);
    let table = learning::pick(&table, "PANI", other, 0, true, START).unwrap();
    assert_eq!(learning::preferences(&table).unwrap(), map(&[("pani", other)]));
    assert_eq!(learning::pick("", "pani", other, 1, true, START).unwrap(), EMPTY, "English mode offers nothing to pick");
}

#[test]
fn the_engines_own_first_word_follows_the_typing_mode() {
    // All Nepali writes office as अफिस: picking it there is picking the first suggestion.
    assert_eq!(learning::own_first("office", 2).as_deref(), Some("अफिस"));
    assert_eq!(learning::pick("", "office", "अफिस", 2, true, START).unwrap(), EMPTY);
    // Nepali + EN keeps bus as typed, so बस is a word a person can teach it there.
    assert_eq!(learning::own_first("bus", 0).as_deref(), Some("bus"));
    let once = learning::pick("", "bus", "बस", 0, true, START).unwrap();
    let twice = learning::pick(&once, "bus", "बस", 0, true, START).unwrap();
    assert_eq!(learning::preferences(&twice).unwrap(), map(&[("bus", "बस")]));
    let reply = dispatch(&json!({"op":"session","mode":0,"learned":{"bus":"बस"},"actions":[{"op":"append","text":"bus"}]})).unwrap();
    assert_eq!(reply["candidates"][0], "बस");
    assert!(reply["candidates"].as_array().unwrap().contains(&json!("bus")));
    // Picking the Roman word, the engine's own first word here, undoes it.
    let mut table = twice;
    for _ in 0..2 {
        table = learning::pick(&table, "bus", "bus", 0, true, START).unwrap();
    }
    assert_eq!(learning::preferences(&table).unwrap(), map(&[("bus", "bus")]));
    for _ in 0..2 {
        table = learning::pick(&table, "bus", "bus", 0, true, START).unwrap();
    }
    assert_eq!(table, EMPTY);
}

#[test]
fn a_word_used_every_day_keeps_full_strength() {
    let mut table = Table::default();
    pick(&mut table, OTHER, 5, START);
    for day in 1..=365 {
        used(&mut table, OTHER, START + day * DAY);
    }
    assert_eq!(points(&table, OTHER), 400);
    assert_eq!(stored(&table)["spellings"]["pani"]["t"], START + 365 * DAY);
}

#[test]
fn a_use_counts_once_a_day_and_only_for_the_word_that_comes_first() {
    let mut table = Table::default();
    pick(&mut table, OTHER, 2, START);
    let before = table.clone();
    used(&mut table, OTHER, START + DAY - 1);
    used(&mut table, OWN, START + 5 * DAY);
    used(&mut table, OTHER, START - DAY);
    assert_eq!(table, before);
    used(&mut table, OTHER, START + DAY);
    assert_eq!(points(&table, OTHER), 298);
    assert_eq!(first(&table).as_deref(), Some(OTHER));

    let mut waiting = Table::default();
    pick(&mut waiting, OTHER, 1, START);
    used(&mut waiting, OTHER, START + 5 * DAY);
    used(&mut waiting, OWN, START + 5 * DAY);
    assert_eq!(points(&waiting, OTHER), 100, "a word that does not come first is not kept fresh");
    let mut empty = Table::default();
    used(&mut empty, OWN, START);
    assert_eq!(empty, Table::default());
}

#[test]
fn a_use_takes_nothing_from_other_words() {
    let mut table = Table::default();
    pick(&mut table, OTHER, 3, START);
    pick(&mut table, OWN, 1, START);
    assert_eq!((points(&table, OTHER), points(&table, OWN)), (250, 100));
    used(&mut table, OTHER, START + DAY);
    assert_eq!((points(&table, OTHER), points(&table, OWN)), (348, 99), "only fading lowers the other word");
}

/// 256 spellings, each picked on its own day; `aama` on the last one.
fn full() -> Table {
    let mut table = Table::default();
    for index in 0..255i64 {
        let roman: String = format!("w{index:03}").chars().map(|c| if c.is_ascii_digit() { (b'a' + c as u8 - b'0') as char } else { c }).collect();
        table.pick(&roman, OTHER, true, START + index * DAY, &own);
    }
    table.pick("aama", OTHER, true, START + 300 * DAY, &own);
    assert_eq!(stored(&table)["spellings"].as_object().unwrap().len(), 256);
    table
}

#[test]
fn a_full_table_drops_the_spelling_used_least_recently() {
    let mut table = full();
    table.pick("naya", OTHER, true, START + 301 * DAY, &own);
    let spellings = stored(&table)["spellings"].clone();
    assert_eq!(spellings.as_object().unwrap().len(), 256);
    assert!(spellings.get("aama").is_some(), "alphabetically first but used today");
    assert!(spellings.get("naya").is_some());
    assert!(spellings.get("waaa").is_none(), "the one picked longest ago");
    assert!(spellings.get("waab").is_some());
    // Picking for a spelling already stored removes nothing.
    table.pick("aama", OTHER, true, START + 302 * DAY, &own);
    assert_eq!(stored(&table)["spellings"].as_object().unwrap().len(), 256);
}

#[test]
fn a_fifth_word_removes_the_weakest_other_word() {
    let text = json!({"v":1,"spellings":{"pani":{"t":START,"words":{"a":400,"b":300,"c":200,"d":100}}}}).to_string();
    let mut four = Table::parse(&text).unwrap();
    pick(&mut four, "e", 1, START);
    assert_eq!(stored(&four)["spellings"]["pani"]["words"], json!({"a":350,"b":250,"c":150,"e":100}));
    // The word just picked is never the one removed, even as the weakest.
    let text = json!({"v":1,"spellings":{"pani":{"t":START,"words":{"a":400,"b":400,"c":400,"d":400}}}}).to_string();
    let mut strong = Table::parse(&text).unwrap();
    pick(&mut strong, "e", 1, START);
    assert_eq!(stored(&strong)["spellings"]["pani"]["words"], json!({"b":350,"c":350,"d":350,"e":100}));
}

#[test]
fn saved_spellings_from_earlier_versions_keep_their_place() {
    let mut table = Table::default();
    table.import(&map(&[("pani", OTHER), ("Office", "office"), ("bad key", "x")]), &map(&[("ghar", "घर"), ("pani", "पाणि")]), START);
    assert_eq!(table.preferences(), map(&[("pani", OTHER), ("office", "office")]));
    assert_eq!(
        stored(&table)["spellings"],
        json!({"ghar":{"t":START,"words":{"घर":100}},"office":{"t":START,"words":{"office":300}},"pani":{"t":START,"words":{OTHER:300,"पाणि":100}}})
    );
    // A saved word survives one stray pick, like a word picked three times.
    pick(&mut table, OWN, 1, START + DAY);
    assert_eq!(first(&table).as_deref(), Some(OTHER));
    // A waiting word needs one more pick.
    table.pick("ghar", "घर", true, START + DAY, &own);
    assert_eq!(table.preferences().get("ghar").map(String::as_str), Some("घर"));
}

#[test]
fn a_second_import_changes_nothing() {
    let saved = map(&[("pani", OTHER), ("ghar", "घर")]);
    let mut table = Table::default();
    table.import(&saved, &BTreeMap::new(), START);
    pick(&mut table, OWN, 1, START);
    let before = table.clone();
    table.import(&saved, &map(&[("pani", "पाणि")]), START + DAY);
    assert_eq!(table, before);
}

#[test]
fn every_saved_spelling_fits_before_any_waiting_one() {
    let key = |prefix: char, index: usize| format!("{prefix}{}{}", (b'a' + (index / 26) as u8) as char, (b'a' + (index % 26) as u8) as char);
    let saved: BTreeMap<String, String> = (0..256).map(|i| (key('s', i), OTHER.to_string())).collect();
    let pending: BTreeMap<String, String> = (0..256).map(|i| (key('a', i), OTHER.to_string())).collect();
    let mut table = Table::default();
    table.import(&saved, &pending, START);
    let preferences = table.preferences();
    assert_eq!(preferences.len(), 256);
    assert!(saved.keys().all(|roman| preferences.contains_key(roman)));
}

#[test]
fn the_learned_query_imports_then_picks() {
    let reply = dispatch(&json!({"op":"learned","now":START,"import":{"saved":{"ghar":"घर"},"pending":{"pani":OTHER}},
        "pick":{"roman":"pani","value":OTHER,"mode":0,"picked":true}}))
    .unwrap();
    assert_eq!(reply["preferences"], json!({"ghar":"घर","pani":OTHER}));
    let table = reply["table"].as_str().unwrap();
    assert_eq!(learning::preferences(table).unwrap(), map(&[("ghar", "घर"), ("pani", OTHER)]));
    let used = dispatch(&json!({"op":"learned","table":table,"now":START + DAY,"pick":{"roman":"pani","value":OTHER,"picked":false}})).unwrap();
    assert_ne!(used["table"], reply["table"]);
    let empty = dispatch(&json!({"op":"learned","now":START})).unwrap();
    assert_eq!(empty, json!({"table":EMPTY,"preferences":{}}));
}

unsafe fn take(raw: *mut c_char) -> Option<String> {
    if raw.is_null() {
        return None;
    }
    let text = CStr::from_ptr(raw).to_str().unwrap().to_string();
    neptype_string_destroy(raw);
    Some(text)
}

#[test]
fn the_c_functions_match_the_rust_ones() {
    let c = |text: &str| CString::new(text).unwrap();
    unsafe {
        assert_eq!(neptype_engine_abi_version(), 3);
        let saved = c(&json!({"ghar":"घर"}).to_string());
        let table = take(neptype_learned_import(std::ptr::null(), saved.as_ptr(), std::ptr::null(), START)).unwrap();
        assert_eq!(table, learning::import("", &map(&[("ghar", "घर")]), &BTreeMap::new(), START).unwrap());
        let mut picked = table.clone();
        for _ in 0..2 {
            picked = take(neptype_learned_pick(c(&picked).as_ptr(), c("pani").as_ptr(), c(OTHER).as_ptr(), 0, 1, START)).unwrap();
        }
        assert_eq!(take(neptype_learned_preferences(c(&picked).as_ptr())).unwrap(), json!({"ghar":"घर","pani":OTHER}).to_string());
        assert_eq!(take(neptype_learned_preferences(std::ptr::null())).unwrap(), "{}");
        let unused = take(neptype_learned_pick(c(&picked).as_ptr(), c("pani").as_ptr(), c(OTHER).as_ptr(), 0, 0, START + 5)).unwrap();
        assert_eq!(unused, picked);
        let newer = c(r#"{"v":9}"#);
        assert!(neptype_learned_pick(newer.as_ptr(), c("pani").as_ptr(), c(OTHER).as_ptr(), 0, 1, START).is_null());
        assert!(neptype_learned_preferences(newer.as_ptr()).is_null());
        assert!(neptype_learned_import(newer.as_ptr(), std::ptr::null(), std::ptr::null(), START).is_null());
        assert!(neptype_learned_pick(std::ptr::null(), c("pani").as_ptr(), c(OTHER).as_ptr(), 0, 2, START).is_null());
        assert!(neptype_learned_pick(std::ptr::null(), c("pani").as_ptr(), c(OTHER).as_ptr(), 3, 1, START).is_null());
        assert!(neptype_learned_import(std::ptr::null(), c("[1]").as_ptr(), std::ptr::null(), START).is_null());
    }
}

fn session(learned: Value, actions: Value) -> Value {
    dispatch(&json!({"op":"session","mode":0,"learned":learned,"actions":actions})).unwrap()
}
fn order(learned: Value, actions: Value) -> Vec<Value> {
    session(learned, actions)["candidates"].as_array().unwrap().clone()
}
/// The second suggestion for `pani`: a word to learn.
fn second() -> String {
    let offered = candidates("pani");
    offered.iter().find(|word| **word != offered[0] && *word != "pani").unwrap().clone()
}

#[test]
fn a_session_puts_the_learned_word_first() {
    let learned = second();
    let typed = json!([{"op":"append","text":"pani"}]);
    let before = order(json!({}), typed.clone());
    let reply = session(json!({"pani":learned}), typed);
    let after = reply["candidates"].as_array().unwrap();
    assert_ne!(before[0], json!(learned));
    assert_eq!(after[0], json!(learned));
    assert_eq!(reply["markedText"], json!(learned));
    assert!(after.contains(&json!("pani")), "the Roman word stays");
    let mut expected = before.clone();
    expected.retain(|word| *word != json!(learned));
    assert_eq!(after[1..], expected[..], "only the learned word moves");
}

#[test]
fn the_learned_words_are_not_part_of_the_session_state() {
    let learned = second();
    let reply = session(json!({"pani":learned}), json!([{"op":"append","text":"pani"}]));
    assert!(reply["state"].get("learned").is_none());
    // An older copy of the state orders by the words that come with the call.
    let later = dispatch(&json!({"op":"session","state":reply["state"],"learned":{},"actions":[]})).unwrap();
    assert_ne!(later["candidates"][0], json!(learned));
    let again = dispatch(&json!({"op":"session","state":reply["state"],"learned":{"pani":learned},"actions":[{"op":"reset"},{"op":"setMode","mode":2},{"op":"append","text":"pani"}]})).unwrap();
    assert_eq!(again["candidates"][0], json!(learned));
}

#[test]
fn punctuation_stays_around_a_learned_word() {
    let learned = second();
    let with = order(json!({"pani":learned}), json!([{"op":"append","text":"pani,"}]));
    assert_eq!(with[0], json!(format!("{learned},")));
    let quoted = order(json!({"pani":learned}), json!([{"op":"append","text":"(pani"}]));
    assert_eq!(quoted[0], json!(format!("({learned}")));
    // The pads' path, from the same learned words, writes the same word.
    for (source, written) in [("pani", learned.clone()), ("pani,", format!("{learned},"))] {
        let pad = dispatch(&json!({"op":"pad","preferences":{"pani":learned},"source":source,"mode":0,"caret":4})).unwrap();
        assert_eq!(pad["rendered"]["text"], json!(written), "{source}");
        assert_eq!(pad["candidates"][0], json!(learned), "{source}");
    }
}

#[test]
fn a_session_keeps_the_engines_order_where_nothing_is_learned_for_the_word() {
    let learned = second();
    for actions in [
        json!([{"op":"append","text":"pani2"}]),
        json!([{"op":"append","text":"ghar"}]),
        json!([{"op":"resume","before":"पानी","after":"","typed":"pani"},{"op":"append","text":"ko"}]),
    ] {
        assert_eq!(order(json!({"pani":learned}), actions.clone()), order(json!({}), actions.clone()), "{actions}");
    }
    // A word that is not offered for the letters moves nothing, and entries outside the limits are dropped.
    let typed = json!([{"op":"append","text":"pani"}]);
    assert_eq!(order(json!({"pani":"घर","a b":"x","ghar":""}), typed.clone()), order(json!({}), typed.clone()));
    let mut session = Session::default();
    session.set_learned([("pani", "घर"), ("a b", "x"), ("ghar", ""), ("GHAR", "घर")].into_iter().map(|(k, v)| (k.to_string(), v.to_string())).collect());
    assert_eq!(session.learned, [("pani", "घर"), ("ghar", "घर")].into_iter().map(|(k, v)| (k.to_string(), v.to_string())).collect());
    // A new person: the same reply as before this change, with no trace of learning.
    let plain = dispatch(&json!({"op":"session","mode":0,"actions":typed})).unwrap();
    assert_eq!(plain["candidates"], json!(candidates_of_a_plain_session()));
    assert!(plain["state"].get("learned").is_none());
}
fn candidates_of_a_plain_session() -> Vec<String> {
    let mut session = Session::default();
    session.append("pani");
    session.candidates()
}

#[test]
fn marks_typed_around_a_word_are_not_part_of_its_spelling() {
    // A keyboard hands over what was typed and written as they are.
    let once = learning::pick("", "(pani,", "(पानी,", 0, true, START).unwrap();
    let twice = learning::pick(&once, "pani.", "पानी।", 0, true, START).unwrap();
    assert_eq!(twice, learning::pick(&learning::pick("", "pani", "पानी", 0, true, START).unwrap(), "pani", "पानी", 0, true, START).unwrap());
    assert_eq!(learning::preferences(&twice).unwrap(), map(&[("pani", "पानी")]));
    // A use with a comma counts for the word, and the word kept as typed is still the Roman word.
    let later = START + 3 * 86_400;
    assert_eq!(
        learning::pick(&twice, "pani,", "पानी,", 0, false, later).unwrap(),
        learning::pick(&twice, "pani", "पानी", 0, false, later).unwrap()
    );
    assert_ne!(learning::pick(&twice, "pani,", "पानी,", 0, false, later).unwrap(), twice);
    assert_eq!(
        learning::pick(&twice, "pani!", "pani!", 0, true, START).unwrap(),
        learning::pick(&twice, "pani", "pani", 0, true, START).unwrap()
    );
    // Marks alone, or marks inside a word, are no spelling.
    assert_eq!(learning::pick("", "...", "...", 0, true, START).unwrap(), EMPTY);
    assert_eq!(learning::pick("", "pa,ni", "पानी", 0, true, START).unwrap(), EMPTY);
}
