pub mod bikram_sambat;
pub mod completions;
pub mod core;
pub mod dictionary;
pub mod emoji;
pub mod english;
pub mod fallback;
pub mod learning;
pub mod my_words;
pub mod resume;
pub mod shortcuts;
pub mod signals;
pub mod swipe;
pub mod translit;
pub mod verb_forms;
pub mod voice;
pub mod voice_words;
pub mod words;
mod ffi;
#[cfg(any(feature = "external-pack", feature = "external-model", all(feature = "checkout-pack", unix)))]
mod mapped;
use core::*;
use dictionary::Dictionaries;
use my_words::MyWords;
use shortcuts::Shortcuts;
use serde_json::{json, Value};
use std::collections::HashMap;

fn mode(v: &Value) -> u8 {
    v.get("mode").and_then(Value::as_u64).unwrap_or(0).min(2) as u8
}
fn text<'a>(v: &'a Value, key: &str) -> &'a str {
    v.get(key).and_then(Value::as_str).unwrap_or("")
}
/// The person's own words, which come with every request that uses them.
fn my_words(request: &Value) -> MyWords {
    MyWords::checked(&request["myWords"])
}
/// The phone's own local day; none when it is missing or not three numbers.
fn today(request: &Value) -> Option<bikram_sambat::Day> {
    serde_json::from_value(request["today"].clone()).ok()
}
pub fn dispatch(request: &Value) -> Result<Value, String> {
    let s = text(request, "source");
    let m = mode(request);
    let space = request["purnabiramSpace"].as_bool().unwrap_or(false);
    let d = Dictionaries::shared();
    let overrides: HashMap<usize, String> = request
        .get("overrides")
        .and_then(|v| serde_json::from_value(v.clone()).ok())
        .unwrap_or_default();
    let op = text(request, "op");
    Ok(match op {
        "info" => {
            json!({"dictionary":serde_json::from_str::<Value>(dictionary::MANIFEST).unwrap(),"engine":"rust","version":env!("CARGO_PKG_VERSION")})
        }
        "analyze" => {
            json!({"tokens":tokens(s),"context":context(s,m),"candidates":candidates(s),"experimental":experimental(s),"aksharantar":aksharantar(s),"phonetic":phonetic(s),"known":d.known(&s.to_lowercase()),"usesAksharantar":uses_aksh(s),"output":render(s,m,&overrides).text})
        }
        "tokens" => json!(tokens(s)),
        "phonetic" => json!(phonetic(s)),
        "known" => json!(d.known(&s.to_lowercase())),
        "candidates" => json!(candidates(s)),
        "completions" => json!(completions::completions(s, m)),
        // The flag, animal or greeting the word to be written names; null for none.
        "emoji" => json!(emoji::emoji(s)),
        "englishSuggestions" => {
            // English mode is the legacy default (1); do not use shared `mode()` (default 0).
            let requested = request.get("mode").and_then(Value::as_u64).unwrap_or(1).min(2) as u8;
            let clipped_before = request.get("clippedBefore").and_then(Value::as_bool).unwrap_or(false);
            let line_state = core::parse_line_state(request.get("lineState"));
            // What the caller's Session writes for the word, when it has one.
            let written = request.get("written").and_then(Value::as_str);
            json!(english::suggestions_beside(
                text(request, "before"),
                text(request, "after"),
                requested,
                clipped_before,
                line_state,
                written,
                &my_words(request),
            ))
        }
        "lineState" => {
            let action = request.get("action").and_then(Value::as_str).unwrap_or("seed");
            let mut state = core::parse_line_state(request.get("state")).unwrap_or_default();
            match action {
                "seed" => {
                    state = core::LineState::seed(
                        text(request, "before"),
                        request.get("clippedBefore").and_then(Value::as_bool).unwrap_or(false),
                    );
                }
                "append" => state.append(text(request, "text")),
                "backspace" => state.backspace(text(request, "removed").chars().next()),
                "reset" => state = core::LineState::default(),
                _ => return Err("Unknown lineState action".into()),
            }
            json!(state)
        }
        "swipe" => json!(swipe::decode(request)),
        "swipeWarm" => json!(swipe::warm(request)),
        "experimental" => json!(experimental(s)),
        "aksharantar" => json!(aksharantar(s)), // legacy protocol name
        "dictionaryCandidates" => json!(Dictionaries::shared().intentional(&s.to_lowercase())),
        "typoCandidates" => json!(Dictionaries::shared().typos(&s.to_lowercase())),
        "usesAksharantar" => json!(uses_aksh(s)),
        "context" => json!(context(s, m)),
        "contextualCandidates" => json!(contextual_candidates(
            &serde_json::from_value(request["choice"].clone()).map_err(|e| e.to_string())?,
            m
        )),
        "fullStop" => json!(full_stop(s, m, space)),
        "fullStopChoices" => json!(full_stop_choices(s, m, space)),
        // For a key that types । itself, and a double Space; null where only । goes in.
        "purnabiram" => json!(purnabiram(s, m, space)),
        "render" => json!(render_with_settings(s, m, &overrides, request["nepaliDigits"].as_bool().unwrap_or(false), space)),
        "pad" | "composer" => {
            let mut composer: Composer = request
                .get("state")
                .and_then(|v| serde_json::from_value(v.clone()).ok())
                .unwrap_or_default();
            let mut value = composer_update(&mut composer, request)?;
            value["state"] = serde_json::to_value(&composer).map_err(|e| e.to_string())?;
            value
        }
        "retainChoices" => {
            let choices: HashMap<usize, String> =
                serde_json::from_value(request.get("choices").cloned().unwrap_or(json!({})))
                    .map_err(|e| e.to_string())?;
            json!(retain_choices(text(request, "old"), s, &choices))
        }
        // Learned word choices. `table` is the text the frontend stores; the reply holds the text
        // to store and the word that comes first for each spelling. An import runs before a pick.
        // The reply is null for a table saved by a newer NepType, which must be left as stored.
        "learned" => {
            let now = request["now"].as_i64().unwrap_or(0);
            let Ok(mut table) = learning::Table::parse(text(request, "table")) else {
                return Ok(Value::Null);
            };
            if let Some(import) = request.get("import").filter(|v| v.is_object()) {
                let map = |key: &str| serde_json::from_value(import.get(key).cloned().unwrap_or(json!({}))).unwrap_or_default();
                table.import(&map("saved"), &map("pending"), now);
            }
            if let Some(pick) = request.get("pick").filter(|v| v.is_object()) {
                let picked = pick["picked"].as_bool().unwrap_or(true);
                table.pick_beside(text(pick, "roman"), text(pick, "value"), mode(pick), picked, now, &my_words(request));
            }
            json!({"table":table.text(),"preferences":table.preferences()})
        }
        // The person's own words. `table` is the text the frontend stores; the reply holds the text
        // to store, the words to send with each request, the entries in the order to show them, and
        // why a change was refused. The reply is null for a list saved by a newer NepType, which
        // must be left as stored. `remove` and `set` together are one change. `find` gives the
        // entry a word typed as `roman`, or already `written` in the text, comes from.
        "myWords" => {
            let Ok(mut words) = MyWords::parse(text(request, "table")) else {
                return Ok(Value::Null);
            };
            let set = request.get("set").filter(|v| v.is_object());
            let error = words
                .change(
                    request.get("remove").and_then(Value::as_str),
                    set.map(|set| (text(set, "roman"), text(set, "value"))),
                    set.is_some_and(|set| set["replace"].as_bool().unwrap_or(false)),
                )
                .err();
            let present = match &error {
                Some(my_words::Problem::Exists(present)) => Some(present),
                _ => None,
            };
            let entry = |(roman, word): (&str, &str)| json!({"roman":roman,"word":word});
            let found = request.get("find").filter(|v| v.is_object()).and_then(|find| {
                words.entry_typed(text(find, "roman"), m).or_else(|| words.entry_written(text(find, "written")))
            });
            json!({
                "table":words.text(),
                "words":words,
                "entries":words.entries().map(entry).collect::<Vec<_>>(),
                "error":error.as_ref().map(my_words::Problem::name),
                "present":present,
                "found":found.map(entry),
            })
        }
        "shortcuts" => {
            let Ok(mut list) = Shortcuts::parse(text(request, "table")) else {
                return Ok(Value::Null);
            };
            // A place that is not a number is past the end of any list.
            let place = |value: &Value| value.as_u64().map_or(usize::MAX, |at| at as usize);
            let change = if let Some(item) = request.get("add") {
                Some(shortcuts::Change::Add(item))
            } else if let Some(replace) = request.get("replace") {
                Some(shortcuts::Change::Replace(place(&replace["at"]), &replace["item"]))
            } else if let Some(at) = request.get("remove") {
                Some(shortcuts::Change::Remove(place(at)))
            } else {
                request.get("move").map(|moved| shortcuts::Change::Move(place(&moved["from"]), place(&moved["to"])))
            };
            let error = change.and_then(|change| list.change(change).err());
            let today = today(request);
            let items = list.items().iter().map(|item| {
                let mut value = json!(item);
                value["now"] = json!(today.and_then(|today| item.now(today)));
                value
            });
            json!({"table":list.text(),"items":items.collect::<Vec<_>>(),"error":error.map(|error| error.name())})
        }
        // Every date format, in the order of the form, as it writes `today`.
        "shortcutDates" => {
            let today = today(request);
            json!(bikram_sambat::Format::ALL.map(|format| {
                let calendar = if format.nepali_calendar() { "nepali" } else { "english" };
                json!({"date":format,"calendar":calendar,"text":today.and_then(|today| format.text(today))})
            }))
        }
        "touchedWord" => json!(resume::touched(text(request, "before"), text(request, "after"))),
        "nepaliDigitsDefault" => json!(nepali_digits_default(m)),
        "digitKeys" => {
            let session: Session = request.get("state")
                .and_then(|v| serde_json::from_value(v.clone()).ok())
                .unwrap_or(Session { mode: m, ..Default::default() });
            // Without a saved choice, the typing mode decides.
            let enabled = request["enabled"].as_bool().unwrap_or_else(|| nepali_digits_default(session.mode));
            json!(session.digit_keys(
                text(request, "before"),
                enabled,
                request["literalField"].as_bool().unwrap_or(false),
                request["clippedBefore"].as_bool().unwrap_or(false),
            ))
        }
        "session" => {
            let mut session: Session = request
                .get("state")
                .and_then(|v| serde_json::from_value(v.clone()).ok())
                .unwrap_or(Session {
                    mode: m,
                    ..Default::default()
                });
            // The learned words come with every call and are never part of the state.
            if let Some(learned) = request.get("learned").and_then(|v| serde_json::from_value(v.clone()).ok()) {
                session.set_learned(learned);
            }
            session.my_words = my_words(request);
            session.purnabiram_space = space;
            let actions = request
                .get("actions")
                .and_then(Value::as_array)
                .cloned()
                .unwrap_or_default();
            let mut trace = Vec::new();
            let mut last = None;
            for action in actions {
                let mut accepted = None;
                let mut result = None;
                match text(&action, "op") {
                    "append" => accepted = Some(session.append_key(
                        text(&action, "text"),
                        action["localizeDigit"].as_bool().unwrap_or(false),
                    )),
                    "backspace" => accepted = Some(session.backspace()),
                    "resume" => {
                        accepted = Some(session.resume(
                            text(&action, "before"),
                            text(&action, "after"),
                            text(&action, "typed"),
                        ))
                    }
                    "cycle" => session.cycle(action["delta"].as_i64().unwrap_or(1)),
                    "select" => accepted = Some(session.select(text(&action, "text"))),
                    "swiped" => accepted = Some(session.swiped(text(&action, "text"), text(&action, "roman"))),
                    "complete" => accepted = Some(session.complete(text(&action, "text"))),
                    "commit" => {
                        result = session.commit(
                            action["keepContext"].as_bool().unwrap_or(false),
                            action["keepLiteralState"].as_bool().unwrap_or(false),
                        )
                    }
                    "cancel" => result = session.cancel(),
                    "reset" => session.reset(),
                    "setMode" => {
                        session.reset();
                        session.mode = mode(&action);
                    }
                    _ => return Err("Unknown session operation".into()),
                }
                let (candidates, marked) = session.suggestions();
                trace.push(json!({"roman":session.roman,"context":session.context,"selection":session.selection,"candidates":candidates,"markedText":marked,"accepted":accepted,"result":result}));
                last = Some((candidates, marked));
            }
            // An empty batch still needs suggestions for the incoming state.
            let (candidates, marked) = last.unwrap_or_else(|| session.suggestions());
            json!({"state":session,"candidates":candidates,"markedText":marked,"composingText":session.composing_text(),"trace":trace})
        }
        _ => return Err("Unknown engine operation".into()),
    })
}
// Stateful adapters keep history in Rust. Only the current view crosses the ABI.
pub fn composer_update(c: &mut Composer, request: &Value) -> Result<Value, String> {
    if request["myWords"].is_object() {
        c.set_my_words(my_words(request));
    }
    if let Some(values) = request.get("preferences") {
        c.set_preferences(serde_json::from_value(values.clone()).map_err(|e| e.to_string())?);
    }
    let requested = request["caret"].as_u64().map(|caret| caret as usize);
    // The composer action being handled owns the caret (the live keyboard moves it).
    let mut caret = requested;
    // Where the caret goes when an edit moved it: the space a choice added, or the mark that took it.
    let mut moved = None;
    // The words a transcript had, when a voice action changed one.
    let mut restore = None;
    if let Some(on) = request["nepaliDigits"].as_bool() {
        c.nepali_digits = on;
    }
    if let Some(on) = request["purnabiramSpace"].as_bool() {
        c.purnabiram_space = on;
    }
    if text(request, "op") == "pad" {
        let source = text(request, "source");
        if source.len() > 1_048_576 {
            return Err("Document is too large".into());
        }
        match text(request, "operation") {
            "undo" => c.undo(),
            "redo" => c.redo(),
            _ => {
                if let Some(index) = c.set_source_at(source.into(), requested) {
                    moved = requested.map(|caret| caret_after(caret, index));
                }
                c.set_mode(mode(request));
                if let Some(value) = request.get("choice").and_then(Value::as_str) {
                    let token: Token = serde_json::from_value(request["token"].clone())
                        .map_err(|e| e.to_string())?;
                    moved = c.choose_at(&token, value.into(), requested).or(moved);
                }
            }
        }
    } else if text(request, "op") == "composer" {
        if let Some(actions) = request.get("actions").and_then(Value::as_array) {
            for action in actions {
                if let Some(value) = action["caret"].as_u64() {
                    caret = Some(value as usize);
                }
                match text(action, "op") {
                    "source" => {
                        if let Some(index) = c.set_source_at(text(action, "text").into(), caret) {
                            moved = caret.map(|caret| caret_after(caret, index));
                        }
                    }
                    "mode" => c.set_mode(mode(action)),
                    "nepaliDigits" => c.nepali_digits = action["on"].as_bool().unwrap_or(false),
                    "purnabiramSpace" => c.purnabiram_space = action["on"].as_bool().unwrap_or(false),
                    "choose" => {
                        let token: Token = serde_json::from_value(action["token"].clone())
                            .map_err(|e| e.to_string())?;
                        moved = c.choose_at(&token, text(action, "value").into(), caret).or(moved);
                    }
                    "voice" => {
                        let at = caret.unwrap_or(usize::MAX);
                        let end = action["selectionEnd"].as_u64().map_or(at, |end| end as usize);
                        let flags = action["flags"].as_u64().unwrap_or(0) as u32;
                        if let Some(done) = c.voice(text(action, "raw"), flags, at, end) {
                            moved = Some(done.caret);
                            caret = moved;
                            restore = done.restore;
                        }
                    }
                    "voiceRestore" => {
                        if let Some(done) = c.voice_restore() {
                            moved = Some(done.caret);
                            caret = moved;
                            restore = None;
                        }
                    }
                   "clear" => {
                        if !c.current.source.is_empty() {
                            c.set_source(String::new());
                            c.current.undo_clear_caret = caret;
                        }
                    }
                    "undo" => {
                        moved = c.current.undo_clear_caret;
                        c.undo();
                    }
                    "redo" => c.redo(),
                    "preferences" => c.set_preferences(
                        serde_json::from_value(action["values"].clone())
                            .map_err(|e| e.to_string())?,
                    ),
                    "myWords" => c.set_my_words(MyWords::checked(&action["values"])),
                    _ => return Err("Unknown composer operation".into()),
                }
            }
        }
    } else {
        return Err("Unknown composer request".into());
    }
    if let Some(values) = request.get("restoreChoices").and_then(Value::as_object) {
        for token in c.words() {
            if let Some(value) = values.get(&token.start.to_string()).and_then(Value::as_str) {
                c.restore_choice(&token, value);
            }
        }
    }
    let mut value = json!({"state":{"current":c.current},"canUndo":!c.past.is_empty(),"canRedo":!c.future.is_empty()});
    let pad = text(request, "op") == "pad";
    let token = if pad && c.current.mode != 1 {
        let caret = request["caret"].as_u64().unwrap_or(0) as usize;
        c.words().into_iter().find(|w| !w.literal && caret >= w.start && caret <= w.end)
    } else {
        None
    };
    let render = request["deferRender"].as_bool() != Some(true);
    // The text and the suggestions come from one reading of the document.
    let choices = if render || token.is_some() { c.context() } else { vec![] };
    let candidates = token.as_ref().map(|token| c.choices_in(&choices, token)).unwrap_or_default();
    if render {
        value["rendered"] = json!(c.rendered_from(choices));
    }
    if pad {
        value["source"] = json!(c.current.source);
        value["mode"] = json!(c.current.mode);
        value["active"] = json!(token);
        value["candidates"] = json!(candidates);
    }
    // One word of the text, given as a caret in it or as the word, with its suggestions in the
    // order to show them. The word is null where the caret touches none that can be changed.
    if let Some(wanted) = request.get("choicesFor") {
        let token = match wanted.as_u64() {
            Some(caret) => c.words().into_iter().find(|w| !w.literal && w.start as u64 <= caret && caret <= w.end as u64),
            None => serde_json::from_value::<Token>(wanted.clone()).ok(),
        };
        value["choices"] = json!(token.as_ref().map(|token| c.choices(token)).unwrap_or_default());
        value["word"] = json!(token);
    }
    if let Some(restore) = restore {
        value["voiceRestore"] = json!(restore);
    }
    if let Some(moved) = moved {
        value["caret"] = json!(moved.min(units(&c.current.source)));
    }
    Ok(value)
}
/// The caret after a key that took the space at `index` out.
fn caret_after(caret: usize, index: usize) -> usize {
    if caret > index {
        caret - 1
    } else {
        caret
    }
}
pub fn query(request: &str) -> Result<String, String> {
    if request.len() > 8 * 1024 * 1024 {
        return Err("Request is too large".into());
    }
    let value: Value = serde_json::from_str(request).map_err(|e| e.to_string())?;
    serde_json::to_string(&dispatch(&value)?).map_err(|e| e.to_string())
}
#[cfg(target_arch = "wasm32")]
mod wasm {
    use wasm_bindgen::prelude::*;
    #[wasm_bindgen(js_name=query)]
    pub fn query(request: &str) -> Result<String, JsValue> {
        super::query(request).map_err(|e| JsValue::from_str(&e))
    }
    #[wasm_bindgen]
    pub struct PadEngine {
        composer: super::Composer,
    }
    impl Default for PadEngine {
        fn default() -> Self {
            Self::new()
        }
    }
    #[wasm_bindgen]
    impl PadEngine {
        #[wasm_bindgen(constructor)]
        pub fn new() -> Self {
            Self {
                composer: super::Composer::default(),
            }
        }
        pub fn request(&mut self, request: &str) -> Result<String, JsValue> {
            let value: super::Value =
                serde_json::from_str(request).map_err(|e| JsValue::from_str(&e.to_string()))?;
            let result = super::composer_update(&mut self.composer, &value)
                .map_err(|e| JsValue::from_str(&e))?;
            serde_json::to_string(&result).map_err(|e| JsValue::from_str(&e.to_string()))
        }
    }
    #[wasm_bindgen(js_name=dictionaryId)]
    pub fn dictionary_id() -> String {
        super::Dictionaries::shared().id()
    }
}
