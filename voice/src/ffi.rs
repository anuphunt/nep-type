//! The C interface of shared/include/neptype_voice.h.
use crate::{
    model,
    runtime::{self, Api, Unavailable},
    session::{Path as Way, Session, Status},
};
use serde_json::json;
use std::{
    cell::RefCell,
    ffi::{c_char, c_void, CStr, CString},
    path::PathBuf,
    ptr::null_mut,
    sync::{Arc, Mutex, MutexGuard},
};

const INVALID_ARGUMENT: (i32, &str) = (-1, "An argument is not valid");
const UNSUPPORTED: (i32, &str) = (-2, "Voice typing is not available in this build");
const NOT_LOADED: (i32, &str) = (-3, "The speech model is not loaded");
const MODEL_FILE: i32 = -4;
const BUSY: (i32, &str) = (-5, "Another voice session has not been destroyed yet");
const RUNTIME_FAILED: (i32, &str) = (-6, "The speech runtime reported a failure");
const ENDED: (i32, &str) = (-7, "The voice session has ended");
const RUNTIME_LIBRARY: i32 = -8;

struct Library {
    path: Option<PathBuf>,
    api: Option<Api>,
    loaded: bool,
    /// The session that has not been destroyed yet.
    live: Option<Arc<Session>>,
}
static LIBRARY: Mutex<Library> = Mutex::new(Library { path: None, api: None, loaded: false, live: None });
/// Held around every call into the runtime, which keeps one model for the whole process.
/// Taken before LIBRARY, never after it.
static RUNTIME: Mutex<()> = Mutex::new(());

fn library() -> MutexGuard<'static, Library> {
    LIBRARY.lock().unwrap_or_else(|poisoned| poisoned.into_inner())
}
fn runtime_calls() -> MutexGuard<'static, ()> {
    RUNTIME.lock().unwrap_or_else(|poisoned| poisoned.into_inner())
}

thread_local! {
    static LAST: RefCell<(i32, CString)> = RefCell::new((0, CString::default()));
}

/// Remembers a failure for this thread. The texts are all this library's own, so none can
/// hold what was said.
fn fail((code, text): (i32, &'static str)) -> i32 {
    LAST.with(|last| *last.borrow_mut() = (code, CString::new(text).unwrap_or_default()));
    code
}

unsafe fn path(raw: *const c_char) -> Option<PathBuf> {
    if raw.is_null() {
        return None;
    }
    let raw = CStr::from_ptr(raw);
    #[cfg(unix)]
    let path = PathBuf::from(<std::ffi::OsStr as std::os::unix::ffi::OsStrExt>::from_bytes(raw.to_bytes()));
    #[cfg(not(unix))]
    let path = PathBuf::from(raw.to_str().ok()?);
    (!path.as_os_str().is_empty()).then_some(path)
}

fn owned(value: serde_json::Value) -> *mut c_char {
    CString::new(value.to_string()).map_or(null_mut(), CString::into_raw)
}

#[no_mangle]
pub extern "C" fn neptype_voice_abi_version() -> u32 {
    1
}

#[no_mangle]
pub extern "C" fn neptype_voice_model_id() -> *const c_char {
    concat!(env!("VOICE_MODEL_ID"), "\0").as_ptr().cast()
}

#[no_mangle]
pub extern "C" fn neptype_voice_supported() -> i32 {
    runtime::SUPPORTED as i32
}

/// # Safety
/// `absolute_path` is NULL or a NUL-terminated string.
#[no_mangle]
pub unsafe extern "C" fn neptype_voice_set_runtime_library(absolute_path: *const c_char) -> i32 {
    if !runtime::NEEDS_LIBRARY {
        return 0;
    }
    let Some(path) = path(absolute_path).filter(|path| path.is_absolute()) else {
        return fail(INVALID_ARGUMENT);
    };
    if !path.is_file() || std::fs::File::open(&path).is_err() {
        return fail((RUNTIME_LIBRARY, "The speech runtime library is missing or cannot be read"));
    }
    library().path = Some(path);
    0
}

/// Checks the model through `with_model` and gives it to the runtime unless it has it already.
fn load(with_model: impl FnOnce(&mut dyn FnMut(&[u8]) -> bool) -> Result<bool, &'static str>) -> i32 {
    if !runtime::SUPPORTED {
        return fail(UNSUPPORTED);
    }
    let _calls = runtime_calls();
    let (path, api, loaded) = {
        let library = library();
        (library.path.clone(), library.api, library.loaded)
    };
    let api = match api.map_or_else(|| runtime::open(path.as_deref()), Ok) {
        Ok(api) => api,
        Err(Unavailable::Unsupported) => return fail(UNSUPPORTED),
        Err(Unavailable::Library(text)) => return fail((RUNTIME_LIBRARY, text)),
    };
    library().api = Some(api);
    match with_model(&mut |bytes| loaded || api.load(bytes).is_ok()) {
        Err(text) => fail((MODEL_FILE, text)),
        Ok(false) => fail(RUNTIME_FAILED),
        Ok(true) => {
            library().loaded = true;
            0
        }
    }
}

/// # Safety
/// `model_path` is NULL or a NUL-terminated string.
#[no_mangle]
pub unsafe extern "C" fn neptype_voice_load_path(model_path: *const c_char) -> i32 {
    let path = path(model_path);
    load(|use_model| model::with_path(path.as_deref().ok_or(model::UNREADABLE)?, use_model))
}

#[no_mangle]
pub extern "C" fn neptype_voice_load_fd(fd: i32, offset: i64, length: i64) -> i32 {
    if !runtime::SUPPORTED {
        return fail(UNSUPPORTED);
    }
    if cfg!(not(unix)) || fd < 0 || offset < 0 || length < 0 {
        return fail(INVALID_ARGUMENT);
    }
    #[cfg(unix)]
    return load(|use_model| model::with_descriptor(fd, offset, length, use_model));
    #[cfg(not(unix))]
    unreachable!()
}

#[no_mangle]
pub extern "C" fn neptype_voice_loaded() -> i32 {
    library().loaded as i32
}

#[no_mangle]
pub extern "C" fn neptype_voice_unload() {
    let cancel = |library: &Library| {
        if let Some(live) = &library.live {
            live.cancel();
        }
    };
    // First, so that a finish that waits for its turn does not transcribe.
    cancel(&library());
    let _calls = runtime_calls();
    let mut library = library();
    cancel(&library);
    if std::mem::take(&mut library.loaded) {
        if let Some(api) = library.api {
            api.reset();
        }
    }
}

fn start(sample_rate: u32, way: Way) -> *mut c_void {
    let failure = {
        let mut library = library();
        match (library.api, library.loaded) {
            _ if !runtime::SUPPORTED => UNSUPPORTED,
            (Some(api), true) => match Session::new(sample_rate, api, way) {
                None => INVALID_ARGUMENT,
                Some(_) if library.live.is_some() => BUSY,
                Some(session) => {
                    let session = Arc::new(session);
                    library.live = Some(session.clone());
                    return Box::into_raw(Box::new(session)).cast();
                }
            },
            _ => NOT_LOADED,
        }
    };
    fail(failure);
    null_mut()
}

#[no_mangle]
pub extern "C" fn neptype_voice_session_start(sample_rate: u32) -> *mut c_void {
    start(sample_rate, Way::Whole)
}

/// A session that gives the runtime the audio piece by piece at finish. Only the accuracy
/// check uses it, to compare the two ways; it is not in the C header.
pub fn start_streaming_session(sample_rate: u32) -> *mut c_void {
    start(sample_rate, Way::Streaming)
}

/// Sets the runtime's threads for a measurement; the next load sets them back. Not in the C header.
pub fn set_threads_for_measurement(threads: i32) {
    let _calls = runtime_calls();
    let api = library().api;
    if let Some(api) = api {
        unsafe { (api.set_threads)(threads) }
    }
}

/// Ends the session and gives the 16 kHz audio the runtime would have been given, for
/// comparing platforms. Not in the C header.
///
/// # Safety
/// `raw` is NULL or a session that was not destroyed.
pub unsafe fn session_prepared_audio(raw: *mut c_void) -> Option<Vec<f32>> {
    session(raw)?.prepared()
}

unsafe fn session<'a>(raw: *mut c_void) -> Option<&'a Arc<Session>> {
    let session = raw.cast::<Arc<Session>>().as_ref();
    if session.is_none() {
        fail(INVALID_ARGUMENT);
    }
    session
}

unsafe fn feed<T: Copy>(raw: *mut c_void, pcm: *const T, samples: i32, convert: fn(T) -> f32) -> i32 {
    let Some(session) = session(raw) else { return INVALID_ARGUMENT.0 };
    if pcm.is_null() || samples < 0 {
        return fail(INVALID_ARGUMENT);
    }
    let pcm = std::slice::from_raw_parts(pcm, samples as usize);
    session.feed(pcm.iter().map(|sample| convert(*sample))).unwrap_or_else(|_| fail(ENDED))
}

/// # Safety
/// `raw` is NULL or a session that was not destroyed; `pcm` is NULL or holds `samples` values.
#[no_mangle]
pub unsafe extern "C" fn neptype_voice_session_feed_i16(raw: *mut c_void, pcm: *const i16, samples: i32) -> i32 {
    feed(raw, pcm, samples, |sample| sample as f32 / 32768.0)
}

/// # Safety
/// As for `neptype_voice_session_feed_i16`.
#[no_mangle]
pub unsafe extern "C" fn neptype_voice_session_feed_f32(raw: *mut c_void, pcm: *const f32, samples: i32) -> i32 {
    feed(raw, pcm, samples, |sample| sample)
}

/// # Safety
/// `raw` is NULL or a session that was not destroyed.
#[no_mangle]
pub unsafe extern "C" fn neptype_voice_session_partial(raw: *mut c_void) -> *mut c_char {
    let Some(session) = session(raw) else { return null_mut() };
    let (state, audio_ms) = session.state();
    owned(json!({"state": state, "committed": "", "pending": "", "audio_ms": audio_ms}))
}

/// # Safety
/// `raw` is NULL or a session that was not destroyed.
#[no_mangle]
pub unsafe extern "C" fn neptype_voice_session_finish(raw: *mut c_void) -> *mut c_char {
    let Some(session) = session(raw) else { return null_mut() };
    let outcome = session.finish(&RUNTIME);
    let code = if outcome.status == Status::Error { fail(RUNTIME_FAILED) } else { 0 };
    owned(json!({
        "status": outcome.status.name(), "code": code, "text": outcome.text,
        "audio_ms": outcome.audio_ms, "speech_ms": outcome.speech_ms,
    }))
}

/// # Safety
/// `raw` is NULL or a session that was not destroyed.
#[no_mangle]
pub unsafe extern "C" fn neptype_voice_session_cancel(raw: *mut c_void) {
    if let Some(session) = session(raw) {
        session.cancel();
    }
}

/// # Safety
/// `raw` is NULL or a session that was not destroyed and that no other thread is using.
#[no_mangle]
pub unsafe extern "C" fn neptype_voice_session_destroy(raw: *mut c_void) {
    if raw.is_null() {
        return;
    }
    let session = Box::from_raw(raw.cast::<Arc<Session>>());
    session.cancel();
    let mut library = library();
    if library.live.as_ref().is_some_and(|live| Arc::ptr_eq(live, &session)) {
        library.live = None;
    }
}

#[no_mangle]
pub extern "C" fn neptype_voice_last_error_code() -> i32 {
    LAST.with(|last| last.borrow().0)
}

#[no_mangle]
pub extern "C" fn neptype_voice_last_error() -> *const c_char {
    LAST.with(|last| last.borrow().1.as_ptr())
}

/// # Safety
/// `value` is NULL or a string this library returned and that was not destroyed.
#[no_mangle]
pub unsafe extern "C" fn neptype_voice_string_destroy(value: *mut c_char) {
    if !value.is_null() {
        let mut bytes = CString::from_raw(value).into_bytes();
        bytes.fill(0);
        std::hint::black_box(&bytes);
    }
}

/// For tests: a loaded library that uses `api`, with no session.
#[cfg(test)]
pub(crate) fn pretend_loaded(api: Api) {
    let mut library = library();
    (library.api, library.loaded, library.live) = (Some(api), true, None);
}
/// For tests: a load whose file is or is not the pinned one.
#[cfg(test)]
pub(crate) fn pretend_load(pinned: bool) -> i32 {
    load(|use_model| if pinned { Ok(use_model(b"model")) } else { Err(model::NOT_PINNED) })
}
