use crate::{core::*, dictionary::Dictionaries};
use std::{
    ffi::{c_char, c_void, CString},
    sync::Mutex,
};
struct Handle {
    composer: Mutex<Composer>,
}
struct ResultHandle {
    strings: Vec<CString>,
    start: i32,
    length: i32,
}
fn cstring(s: String) -> CString {
    CString::new(s).unwrap_or_default()
}
unsafe fn input<'a>(raw: *const c_char, limit: usize) -> Option<&'a str> {
    if raw.is_null() {
        return None;
    }
    let mut len = 0;
    while len <= limit && *raw.add(len) != 0 {
        len += 1;
    }
    if len > limit {
        return None;
    }
    std::str::from_utf8(std::slice::from_raw_parts(raw.cast(), len)).ok()
}
/// The engine's "Space before ।" setting.
unsafe fn purnabiram_space(engine: *mut c_void) -> bool {
    (&*engine.cast::<Handle>()).composer.lock().is_ok_and(|composer| composer.purnabiram_space)
}
fn result(
    output: String,
    token: String,
    start: i32,
    length: i32,
    candidates: Vec<String>,
) -> *mut c_void {
    let mut strings = vec![cstring(output), cstring(token)];
    strings.extend(candidates.into_iter().map(cstring));
    Box::into_raw(Box::new(ResultHandle {
        strings,
        start,
        length,
    }))
    .cast()
}
#[no_mangle]
pub extern "C" fn neptype_engine_abi_version() -> u32 {
    6
}
#[no_mangle]
pub unsafe extern "C" fn neptype_engine_create(directory: *const c_char) -> *mut c_void {
    // Dictionaries are embedded byte-for-byte in every target. A nonempty legacy
    // directory must still exist, so accidental bad adapter paths fail visibly.
    if !directory.is_null() {
        let Some(path) = input(directory, 32768) else {
            return std::ptr::null_mut();
        };
        if !path.is_empty() && !std::path::Path::new(path).is_dir() {
            return std::ptr::null_mut();
        }
    }
    let _ = Dictionaries::shared();
    Box::into_raw(Box::new(Handle {
        composer: Mutex::new(Composer::default()),
    }))
    .cast()
}
#[no_mangle]
pub unsafe extern "C" fn neptype_engine_destroy(raw: *mut c_void) {
    if !raw.is_null() {
        drop(Box::from_raw(raw.cast::<Handle>()));
    }
}
#[no_mangle]
pub unsafe extern "C" fn neptype_engine_candidates(
    raw: *mut c_void,
    roman: *const c_char,
    mode: i32,
) -> *mut c_void {
    if raw.is_null() || !(0..=2).contains(&mode) {
        return std::ptr::null_mut();
    }
    let Some(text) = input(roman, 256) else {
        return std::ptr::null_mut();
    };
    let mut session = Session {
        mode: mode as u8,
        purnabiram_space: purnabiram_space(raw),
        ..Default::default()
    };
    let mut values = if text.is_empty() {
        vec![]
    } else if session.append(text) {
        session.candidates()
    } else {
        vec![text.into()]
    };
    if mode != 1 {
        if let Ok(composer) = (&*raw.cast::<Handle>()).composer.lock() {
            composer.order_preferences(text, &mut values);
        }
    }
    result(String::new(), text.into(), -1, 0, values)
}
#[no_mangle]
pub unsafe extern "C" fn neptype_engine_touched_word(
    before: *const c_char,
    after: *const c_char,
    typed: *const c_char,
) -> *mut c_void {
    let (Some(before), Some(after), Some(typed)) = (input(before, 4096), input(after, 4096), input(typed, 256)) else {
        return std::ptr::null_mut();
    };
    let Some(word) = crate::resume::touched(before, after) else {
        return std::ptr::null_mut();
    };
    let Some((roman, tail)) = crate::resume::spelling(&word.before, &word.after, typed) else {
        return std::ptr::null_mut();
    };
    result(
        format!("{}{}", word.before, word.after),
        roman,
        units(&word.before) as i32,
        if word.editable { tail as i32 } else { -1 },
        vec![],
    )
}
#[no_mangle]
pub unsafe extern "C" fn neptype_engine_continued_candidates(
    word: *const c_char,
    spelled: *const c_char,
    roman: *const c_char,
    mode: i32,
) -> *mut c_void {
    continued(word, spelled, roman, mode, false)
}
/// `neptype_engine_continued_candidates` by the engine's own settings (ABI 5).
#[no_mangle]
pub unsafe extern "C" fn neptype_engine_continued_candidates_for(
    engine: *mut c_void,
    word: *const c_char,
    spelled: *const c_char,
    roman: *const c_char,
    mode: i32,
) -> *mut c_void {
    if engine.is_null() {
        return std::ptr::null_mut();
    }
    continued(word, spelled, roman, mode, purnabiram_space(engine))
}
unsafe fn continued(word: *const c_char, spelled: *const c_char, roman: *const c_char, mode: i32, space: bool) -> *mut c_void {
    if !(0..=2).contains(&mode) {
        return std::ptr::null_mut();
    }
    let (Some(word), Some(spelled), Some(roman)) = (input(word, 4096), input(spelled, 256), input(roman, 256)) else {
        return std::ptr::null_mut();
    };
    let values = Session::continued(word, spelled, roman, mode as u8, space);
    result(String::new(), roman.into(), -1, 0, values)
}
#[no_mangle]
pub unsafe extern "C" fn neptype_engine_full_stop(before: *const c_char, mode: i32) -> *mut c_void {
    stop_after(before, mode, false)
}
/// `neptype_engine_full_stop` by the engine's own settings (ABI 5).
#[no_mangle]
pub unsafe extern "C" fn neptype_engine_full_stop_for(engine: *mut c_void, before: *const c_char, mode: i32) -> *mut c_void {
    if engine.is_null() {
        return std::ptr::null_mut();
    }
    stop_after(before, mode, purnabiram_space(engine))
}
unsafe fn stop_after(before: *const c_char, mode: i32, space: bool) -> *mut c_void {
    let (Some(before), true) = (input(before, 4096), (0..=2).contains(&mode)) else {
        return std::ptr::null_mut();
    };
    let Some(stop) = full_stop(before, mode as u8, space) else {
        return std::ptr::null_mut();
    };
    result(stop.mark.into(), String::new(), -1, stop.replaces_space as i32, stop.choices().map(String::from).to_vec())
}
#[no_mangle]
pub unsafe extern "C" fn neptype_engine_document(
    raw: *mut c_void,
    source: *const c_char,
    mode: i32,
    caret: i32,
    choice: *const c_char,
) -> *mut c_void {
    if raw.is_null() || !(0..=2).contains(&mode) {
        return std::ptr::null_mut();
    }
    let Some(text) = input(source, 1_048_576) else {
        return std::ptr::null_mut();
    };
    if caret < 0 || caret as usize > units(text) {
        return std::ptr::null_mut();
    }
    let selected = if choice.is_null() {
        None
    } else {
        let Some(value) = input(choice, 4096) else {
            return std::ptr::null_mut();
        };
        Some(value)
    };
    let handle = &*raw.cast::<Handle>();
    let Ok(mut composer) = handle.composer.lock() else {
        return std::ptr::null_mut();
    };
    composer.set_source(text.into());
    composer.set_mode(mode as u8);
    let token = if mode == 1 {
        None
    } else {
        active(text, caret as usize)
    };
    let mut values = vec![];
    let choices = composer.context();
    if let Some(ref token) = token {
        if let Some(c) = choices.iter().find(|c| c.token == *token) {
            values = contextual_candidates(c, mode as u8);
            composer.order_preferences(&token.text, &mut values);
        }
        if let Some(value) = selected {
            if !values.iter().any(|v| v == value) {
                return std::ptr::null_mut();
            }
            composer.choose(token, value.into());
        }
    } else if selected.is_some() {
        return std::ptr::null_mut();
    }
    result(
        composer.rendered_from(choices).text,
        token.as_ref().map(|t| t.text.clone()).unwrap_or_default(),
        token.as_ref().map(|t| t.start as i32).unwrap_or(-1),
        token.map(|t| (t.end - t.start) as i32).unwrap_or(0),
        values,
    )
}
/// The text next to the caret: at most 16 bytes of it decide the spacing. Any length is fine,
/// and bytes that are not UTF-8 count as letters.
unsafe fn beside<'a>(raw: *const c_char, end: bool) -> std::borrow::Cow<'a, str> {
    if raw.is_null() {
        return "".into();
    }
    let bytes = std::ffi::CStr::from_ptr(raw).to_bytes();
    let near = bytes.len().min(16);
    String::from_utf8_lossy(if end { &bytes[bytes.len() - near..] } else { &bytes[..near] })
}
#[no_mangle]
pub unsafe extern "C" fn neptype_engine_voice_text(
    engine: *mut c_void,
    raw: *const c_char,
    before: *const c_char,
    after: *const c_char,
    mode: i32,
    flags: u32,
) -> *mut c_void {
    if engine.is_null() || !(0..=2).contains(&mode) {
        return std::ptr::null_mut();
    }
    let Some(said) = input(raw, 65_536) else {
        return std::ptr::null_mut();
    };
    match crate::voice::text(said, &beside(before, true), &beside(after, false), mode as u8, flags) {
        Some(voiced) => result(voiced.text, String::new(), -1, 0, voiced.original.into_iter().collect()),
        None => std::ptr::null_mut(),
    }
}
/// Write 0–9 as ०–९ in later documents (`on` is 0 or 1). See `Composer::nepali_digits`.
#[no_mangle]
pub unsafe extern "C" fn neptype_engine_set_nepali_digits(raw: *mut c_void, on: i32) -> bool {
    if raw.is_null() || !(0..=1).contains(&on) {
        return false;
    }
    let Ok(mut composer) = (&*raw.cast::<Handle>()).composer.lock() else {
        return false;
    };
    composer.nepali_digits = on == 1;
    true
}
/// Write a no-break space before the purnabiram from now on (`on` is 0 or 1). ABI 5.
#[no_mangle]
pub unsafe extern "C" fn neptype_engine_set_purnabiram_space(raw: *mut c_void, on: i32) -> bool {
    if raw.is_null() || !(0..=1).contains(&on) {
        return false;
    }
    let Ok(mut composer) = (&*raw.cast::<Handle>()).composer.lock() else {
        return false;
    };
    composer.purnabiram_space = on == 1;
    true
}
/// Replaces a handle's local pad preferences. No globals, disk access or networking.
#[no_mangle]
pub unsafe extern "C" fn neptype_engine_set_preferences(
    raw: *mut c_void,
    json: *const c_char,
) -> bool {
    if raw.is_null() {
        return false;
    }
    let Some(value) = input(json, 524_288) else {
        return false;
    };
    let Ok(values) = serde_json::from_str(value) else {
        return false;
    };
    let Ok(mut composer) = (&*raw.cast::<Handle>()).composer.lock() else {
        return false;
    };
    composer.set_preferences(values);
    true
}
/// The stored table of learned word choices; NULL is an empty one.
unsafe fn learned_table<'a>(raw: *const c_char) -> Option<&'a str> {
    if raw.is_null() {
        Some("")
    } else {
        input(raw, crate::learning::MAX_TEXT)
    }
}
fn learned_text(value: Result<String, crate::learning::Newer>) -> *mut c_char {
    value.map(|text| cstring(text).into_raw()).unwrap_or(std::ptr::null_mut())
}
/// Counts a word for a Roman spelling and returns the table to store. `mode` is the typing
/// mode the word was offered in. `picked` is 1 when the
/// person chose the word and 0 when it was the first suggestion and was written without a pick.
/// `now` is Unix seconds. NULL for invalid input or a table from a newer version.
#[no_mangle]
pub unsafe extern "C" fn neptype_learned_pick(
    table: *const c_char,
    roman: *const c_char,
    value: *const c_char,
    mode: i32,
    picked: i32,
    now: i64,
) -> *mut c_char {
    let (Some(table), Some(roman), Some(value), true) = (learned_table(table), input(roman, 256), input(value, 4096), (0..=2).contains(&mode) && (0..=1).contains(&picked)) else {
        return std::ptr::null_mut();
    };
    learned_text(crate::learning::pick(table, roman, value, mode as u8, picked == 1, now))
}
/// Adds spellings saved by an earlier version: `saved` came first, `pending` waited for a
/// second pick. Each is a JSON object of Roman spelling to word, or NULL for none.
#[no_mangle]
pub unsafe extern "C" fn neptype_learned_import(
    table: *const c_char,
    saved: *const c_char,
    pending: *const c_char,
    now: i64,
) -> *mut c_char {
    unsafe fn map(raw: *const c_char) -> Option<std::collections::BTreeMap<String, String>> {
        if raw.is_null() {
            return Some(Default::default());
        }
        serde_json::from_str(input(raw, 524_288)?).ok()
    }
    let (Some(table), Some(saved), Some(pending)) = (learned_table(table), map(saved), map(pending)) else {
        return std::ptr::null_mut();
    };
    learned_text(crate::learning::import(table, &saved, &pending, now))
}
/// The word that comes first for each spelling, as the JSON object
/// `neptype_engine_set_preferences` takes.
#[no_mangle]
pub unsafe extern "C" fn neptype_learned_preferences(table: *const c_char) -> *mut c_char {
    let Some(table) = learned_table(table) else {
        return std::ptr::null_mut();
    };
    learned_text(crate::learning::preferences(table).map(|values| serde_json::to_string(&values).unwrap_or_default()))
}
#[no_mangle]
pub unsafe extern "C" fn neptype_result_output(raw: *mut c_void) -> *const c_char {
    if raw.is_null() {
        std::ptr::null()
    } else {
        (&*raw.cast::<ResultHandle>()).strings[0].as_ptr()
    }
}
#[no_mangle]
pub unsafe extern "C" fn neptype_result_token(raw: *mut c_void) -> *const c_char {
    if raw.is_null() {
        std::ptr::null()
    } else {
        (&*raw.cast::<ResultHandle>()).strings[1].as_ptr()
    }
}
#[no_mangle]
pub unsafe extern "C" fn neptype_result_token_start(raw: *mut c_void) -> i32 {
    if raw.is_null() {
        -1
    } else {
        (&*raw.cast::<ResultHandle>()).start
    }
}
#[no_mangle]
pub unsafe extern "C" fn neptype_result_token_length(raw: *mut c_void) -> i32 {
    if raw.is_null() {
        0
    } else {
        (&*raw.cast::<ResultHandle>()).length
    }
}
#[no_mangle]
pub unsafe extern "C" fn neptype_result_candidate_count(raw: *mut c_void) -> i32 {
    if raw.is_null() {
        0
    } else {
        ((&*raw.cast::<ResultHandle>()).strings.len() - 2) as i32
    }
}
#[no_mangle]
pub unsafe extern "C" fn neptype_result_candidate(raw: *mut c_void, index: i32) -> *const c_char {
    if raw.is_null() || index < 0 {
        return std::ptr::null();
    }
    (&*raw.cast::<ResultHandle>())
        .strings
        .get(index as usize + 2)
        .map(|s| s.as_ptr())
        .unwrap_or(std::ptr::null())
}
#[no_mangle]
pub unsafe extern "C" fn neptype_result_destroy(raw: *mut c_void) {
    if !raw.is_null() {
        drop(Box::from_raw(raw.cast::<ResultHandle>()));
    }
}
#[no_mangle]
pub unsafe extern "C" fn neptype_engine_query(request: *const c_char) -> *mut c_char {
    let Some(text) = input(request, 8 * 1024 * 1024) else {
        return std::ptr::null_mut();
    };
    match crate::query(text) {
        Ok(value) => cstring(value).into_raw(),
        Err(_) => std::ptr::null_mut(),
    }
}
#[no_mangle]
pub extern "C" fn neptype_composer_create() -> *mut c_void {
    Box::into_raw(Box::new(Handle {
        composer: Mutex::new(Composer::default()),
    }))
    .cast()
}
#[no_mangle]
pub unsafe extern "C" fn neptype_composer_clone(raw: *mut c_void) -> *mut c_void {
    if raw.is_null() {
        return std::ptr::null_mut();
    }
    let Ok(composer) = (&*raw.cast::<Handle>()).composer.lock() else {
        return std::ptr::null_mut();
    };
    Box::into_raw(Box::new(Handle {
        composer: Mutex::new(composer.clone()),
    }))
    .cast()
}
#[no_mangle]
pub unsafe extern "C" fn neptype_composer_query(
    raw: *mut c_void,
    request: *const c_char,
) -> *mut c_char {
    if raw.is_null() {
        return std::ptr::null_mut();
    }
    let Some(text) = input(request, 8 * 1024 * 1024) else {
        return std::ptr::null_mut();
    };
    let Ok(value) = serde_json::from_str(text) else {
        return std::ptr::null_mut();
    };
    let Ok(mut composer) = (&*raw.cast::<Handle>()).composer.lock() else {
        return std::ptr::null_mut();
    };
    match crate::composer_update(&mut composer, &value)
        .and_then(|v| serde_json::to_string(&v).map_err(|e| e.to_string()))
    {
        Ok(value) => cstring(value).into_raw(),
        Err(_) => std::ptr::null_mut(),
    }
}
#[no_mangle]
pub unsafe extern "C" fn neptype_string_destroy(raw: *mut c_char) {
    if !raw.is_null() {
        drop(CString::from_raw(raw));
    }
}
/// Android maps the dictionary from its asset pack before the first lookup: `length`
/// bytes at `offset` in the open file `fd`. Returns 1 when the pack is ready, else 0.
/// Builds with the pack embedded ignore the arguments and return 1.
#[no_mangle]
pub extern "C" fn neptype_engine_load_pack(fd: i32, offset: i64, length: i64) -> i32 {
    #[cfg(all(feature = "external-pack", unix))]
    {
        let (Ok(offset), Ok(length)) = (u64::try_from(offset), usize::try_from(length)) else { return 0 };
        crate::dictionary::load_pack(fd, offset, length) as i32
    }
    // Windows has no file descriptors to map: it loads the pack by path (neptype_engine_load_data).
    #[cfg(all(feature = "external-pack", not(unix)))]
    {
        let _ = (fd, offset, length);
        0
    }
    #[cfg(not(feature = "external-pack"))]
    {
        let _ = (fd, offset, length);
        1
    }
}
/// Apple builds map the dictionary pack and the transliteration model from the one copy
/// of each in the app bundle before the first lookup; Windows maps the pack beside the
/// engine DLL. Paths are UTF-8. Returns NULL when both are ready,
/// otherwise a message saying which file is missing or damaged (free it with
/// neptype_string_destroy). Data a build embeds needs no path: its argument is ignored.
#[no_mangle]
pub unsafe extern "C" fn neptype_engine_load_data(pack_path: *const c_char, model_path: *const c_char) -> *mut c_char {
    #[cfg(any(feature = "external-pack", feature = "external-model"))]
    fn path<'a>(raw: *const c_char, what: &str) -> Result<&'a std::path::Path, String> {
        if raw.is_null() {
            return Err(format!("This NepType build reads the {what} from a file, but no path was given"));
        }
        let bytes = unsafe { std::ffi::CStr::from_ptr(raw) }.to_bytes();
        #[cfg(unix)]
        {
            use std::os::unix::ffi::OsStrExt;
            Ok(std::path::Path::new(std::ffi::OsStr::from_bytes(bytes)))
        }
        #[cfg(not(unix))]
        std::str::from_utf8(bytes).map(std::path::Path::new).map_err(|_| format!("The path to the {what} is not UTF-8"))
    }
    let load = || -> Result<(), String> {
        #[cfg(feature = "external-pack")]
        crate::dictionary::load_pack_file(path(pack_path, "dictionary pack")?)?;
        #[cfg(feature = "external-model")]
        crate::translit::load_model_file(path(model_path, "transliteration model")?)?;
        let _ = (pack_path, model_path);
        Ok(())
    };
    match load() {
        Ok(()) => std::ptr::null_mut(),
        Err(message) => cstring(message).into_raw(),
    }
}
/// The folder a platform keeps word updates in; None for no path or one that is not UTF-8.
#[cfg(not(target_arch = "wasm32"))]
unsafe fn words_folder<'a>(folder: *const c_char) -> Option<&'a std::path::Path> {
    input(folder, 32768).filter(|path| !path.is_empty()).map(std::path::Path::new)
}
/// Runs `work` and gives `failed` when it panics, so a word update can never end the app or
/// keyboard that asked.
#[cfg(not(target_arch = "wasm32"))]
fn caught<T>(failed: T, work: impl FnOnce() -> T) -> T {
    std::panic::catch_unwind(std::panic::AssertUnwindSafe(work)).unwrap_or(failed)
}
/// The word rules this engine understands: 1 for files under `v1`. Does not settle the words
/// in use. ABI 6, like the other neptype_words functions.
#[cfg(not(target_arch = "wasm32"))]
#[no_mangle]
pub extern "C" fn neptype_words_compatibility() -> u32 {
    caught(0, crate::words::compatibility)
}
/// The revision to download, given the `length` bytes of the published latest.json: 0 when
/// there is nothing newer, -1 when they cannot be read. Does not settle the words in use.
#[cfg(not(target_arch = "wasm32"))]
#[no_mangle]
pub unsafe extern "C" fn neptype_words_wanted(folder: *const c_char, latest: *const c_char, length: usize) -> i64 {
    let Some(folder) = words_folder(folder) else { return -1 };
    if latest.is_null() || length > crate::words::MOST_LATEST_BYTES {
        return -1;
    }
    let latest = std::slice::from_raw_parts(latest.cast(), length);
    caught(-1, || crate::words::wanted(folder, latest).map_or(-1, i64::from))
}
/// Saves a downloaded word file for the next time the engine is loaded. Returns 0 when it is
/// saved, 1 when it is refused, 2 when it is not newer, 3 when it cannot be written. Does not
/// change or settle the words in use.
#[cfg(not(target_arch = "wasm32"))]
#[no_mangle]
pub unsafe extern "C" fn neptype_words_save(folder: *const c_char, data: *const u8, length: usize) -> i32 {
    use crate::words::Saved;
    if data.is_null() || length > crate::words::MOST_BYTES {
        return 1;
    }
    let Some(folder) = words_folder(folder) else { return 3 };
    let data = std::slice::from_raw_parts(data, length);
    match caught(Saved::NotWritten, || crate::words::save(folder, data)) {
        Saved::Saved => 0,
        Saved::Refused => 1,
        Saved::NotNewer => 2,
        Saved::NotWritten => 3,
    }
}
/// Settles the words in use: the word update saved in `folder` when it is newer than the
/// built-in words, otherwise those. Call it once, after the pack is loaded and before
/// anything else; later calls change nothing. Returns the revision in use.
#[cfg(not(target_arch = "wasm32"))]
#[no_mangle]
pub unsafe extern "C" fn neptype_words_load(folder: *const c_char) -> i64 {
    match words_folder(folder) {
        Some(folder) => caught(None, || Some(crate::words::load(folder))).map_or_else(|| neptype_words_revision(), i64::from),
        None => neptype_words_revision(),
    }
}
/// The revision of the words in use, which settles them on the built-in words when nothing
/// was loaded.
#[cfg(not(target_arch = "wasm32"))]
#[no_mangle]
pub extern "C" fn neptype_words_revision() -> i64 {
    caught(0, || i64::from(crate::words::Words::shared().revision()))
}
#[no_mangle]
pub extern "C" fn neptype_dictionary_id() -> *const c_char {
    static ID: std::sync::OnceLock<CString> = std::sync::OnceLock::new();
    ID.get_or_init(|| cstring(Dictionaries::shared().id()))
        .as_ptr()
}
