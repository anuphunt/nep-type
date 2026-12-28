//! Sessions, the voice gate and the C interface against a runtime that is only pretended.
//! tests/library.rs uses the real one.
use crate::{ffi::*, runtime::Api, session::*};
use serde_json::Value;
use std::{
    ffi::{c_char, c_int, c_uchar, c_ulonglong, c_void, CStr},
    ptr::{null, null_mut},
    sync::{
        atomic::{AtomicBool, AtomicUsize, Ordering::SeqCst},
        Mutex, MutexGuard,
    },
    time::Duration,
};

/// The library keeps one model and one session, so these tests take turns.
static TURN: Mutex<()> = Mutex::new(());
static ANSWER: Mutex<&str> = Mutex::new("");
static HEARD: Mutex<Vec<f32>> = Mutex::new(vec![]);
static LOADS: AtomicUsize = AtomicUsize::new(0);
static CALLS: AtomicUsize = AtomicUsize::new(0);
/// While set, a transcription does not end.
static HOLD: AtomicBool = AtomicBool::new(false);
static INSIDE: AtomicBool = AtomicBool::new(false);
const SAID: &str = "म office जान्छु";
const TEXT: &str = r#"{"text":" म office जान्छु ","language":"ne"}"#;

unsafe fn write(text: &str, out: *mut c_char, capacity: c_int) -> c_int {
    if text == "failure" {
        return -1;
    }
    if text.len() + 1 > capacity as usize {
        return -1;
    }
    std::ptr::copy_nonoverlapping(text.as_ptr(), out.cast(), text.len());
    *out.add(text.len()) = 0;
    0
}
unsafe extern "C" fn load(_: *const c_uchar, _: c_ulonglong) -> c_int {
    LOADS.fetch_add(1, SeqCst);
    std::thread::sleep(Duration::from_millis(20));
    0
}
unsafe extern "C" fn transcribe(pcm: *const f32, samples: c_int, language: *const c_char, keywords: *const c_char, _: c_int, out: *mut c_char, capacity: c_int) -> c_int {
    CALLS.fetch_add(1, SeqCst);
    assert_eq!(CStr::from_ptr(language).to_bytes(), b"ne");
    assert!(keywords.is_null());
    *HEARD.lock().unwrap() = std::slice::from_raw_parts(pcm, samples as usize).to_vec();
    INSIDE.store(true, SeqCst);
    while HOLD.load(SeqCst) {
        std::thread::sleep(Duration::from_millis(1));
    }
    INSIDE.store(false, SeqCst);
    let answer = *ANSWER.lock().unwrap();
    if answer == "too long" {
        let text = format!(r#"{{"text":"{}"}}"#, "क".repeat(100_000));
        return write(&text, out, capacity);
    }
    write(answer, out, capacity)
}
unsafe extern "C" fn stream(_: *const f32, _: c_int, _: *const c_char, _: *const c_char, out: *mut c_char, capacity: c_int) -> c_int {
    let call = CALLS.fetch_add(1, SeqCst);
    write([r#"{"text":"म","pending":"office"}"#, r#"{"text":"","pending":"office जान्छु"}"#][call.min(1)], out, capacity)
}
unsafe extern "C" fn stream_stop(out: *mut c_char, capacity: c_int) -> c_int {
    write(r#"{"text":"office जान्छु"}"#, out, capacity)
}
unsafe extern "C" fn last_error() -> *const c_char {
    if *ANSWER.lock().unwrap() == "too long" {
        return c"output buffer is too small: 300011 bytes needed".as_ptr();
    }
    c"the runtime heard: secret words".as_ptr()
}
unsafe extern "C" fn set_threads(threads: c_int) {
    assert!((1..=4).contains(&threads));
}
unsafe extern "C" fn reset() {}
const FAKE: Api = Api { load, transcribe, stream, stream_stop, last_error, set_threads, reset };

fn turn(answer: &'static str) -> MutexGuard<'static, ()> {
    let turn = TURN.lock().unwrap_or_else(|poisoned| poisoned.into_inner());
    *ANSWER.lock().unwrap() = answer;
    HOLD.store(false, SeqCst);
    CALLS.store(0, SeqCst);
    LOADS.store(0, SeqCst);
    pretend_loaded(FAKE);
    turn
}

/// `seconds` of a tone that rises and falls like syllables.
fn speech(rate: u32, seconds: f64) -> Vec<f32> {
    (0..(rate as f64 * seconds) as usize)
        .map(|n| {
            let t = n as f64 / rate as f64;
            let syllable = (std::f64::consts::PI * 4.0 * t).sin().powi(2) + 0.02;
            (0.2 * syllable * (2.0 * std::f64::consts::PI * 300.0 * t).sin()) as f32
        })
        .collect()
}
/// Low-level noise, the same every time.
fn noise(rate: u32, seconds: f64, level: f32) -> Vec<f32> {
    let mut seed = 1u32;
    (0..(rate as f64 * seconds) as usize)
        .map(|_| {
            seed = seed.wrapping_mul(1664525).wrapping_add(1013904223);
            (seed as f32 / u32::MAX as f32 - 0.5) * 2.0 * level
        })
        .collect()
}
fn feed(session: *mut c_void, samples: &[f32]) -> Vec<i32> {
    samples.chunks(1600).map(|part| unsafe { neptype_voice_session_feed_f32(session, part.as_ptr(), part.len() as i32) }).collect()
}
fn json(raw: *mut c_char) -> Value {
    assert!(!raw.is_null());
    let value = serde_json::from_slice(unsafe { CStr::from_ptr(raw) }.to_bytes()).unwrap();
    unsafe { neptype_voice_string_destroy(raw) };
    value
}
fn finish(session: *mut c_void) -> Value {
    json(unsafe { neptype_voice_session_finish(session) })
}
fn run(parts: &[&[f32]]) -> (Vec<i32>, Value) {
    let session = neptype_voice_session_start(16000);
    assert!(!session.is_null());
    let states = feed(session, &parts.concat());
    let result = finish(session);
    unsafe { neptype_voice_session_destroy(session) };
    (states, result)
}
fn message() -> String {
    unsafe { CStr::from_ptr(neptype_voice_last_error()) }.to_str().unwrap().to_owned()
}
/// Runs `during` while the runtime is transcribing in finish on another thread.
fn while_finishing(session: *mut c_void, during: impl FnOnce()) -> Value {
    HOLD.store(true, SeqCst);
    let address = session as usize;
    let finishing = std::thread::spawn(move || finish(address as *mut c_void));
    while !INSIDE.load(SeqCst) {
        std::thread::sleep(Duration::from_millis(1));
    }
    during();
    HOLD.store(false, SeqCst);
    finishing.join().unwrap()
}

#[test]
fn speech_gives_the_raw_text_without_outer_spaces() {
    let _turn = turn(TEXT);
    let (states, result) = run(&[&speech(16000, 1.0)]);
    assert_eq!(states[1..], [1; 9]);
    assert_eq!(result["status"], "ok");
    assert_eq!(result["text"], SAID);
    assert_eq!((result["code"].as_i64(), result["audio_ms"].as_i64()), (Some(0), Some(1000)));
    assert!(result["speech_ms"].as_i64().unwrap() >= 500);
}

#[test]
fn nothing_quiet_or_short_reaches_the_runtime() {
    let _turn = turn(TEXT);
    let mut click = vec![0.0; 48000];
    for (n, sample) in click[16000..16080].iter_mut().enumerate() {
        *sample = if n % 2 == 0 { 0.9 } else { -0.9 };
    }
    for audio in [vec![], vec![0.0; 80000], noise(16000, 0.8, 0.003), noise(16000, 8.0, 0.003), click, speech(16000, 0.2)] {
        let (_, result) = run(&[&audio]);
        assert_eq!((result["status"].as_str(), result["text"].as_str()), (Some("no_speech"), Some("")));
    }
    assert_eq!(CALLS.load(SeqCst), 0);
}

#[test]
fn silence_is_trimmed_to_300_ms_on_both_sides() {
    let _turn = turn(TEXT);
    let mut said = speech(16000, 1.0);
    said[0] = 0.111;
    let (_, result) = run(&[&vec![0.0; 48000], &said, &vec![0.0; 24000]]);
    assert_eq!(result["status"], "ok");
    let heard = HEARD.lock().unwrap();
    let start = heard.iter().position(|sample| *sample == 0.111).expect("the first sound is kept");
    assert!((4800..=7040).contains(&start), "{start} samples before the speech");
    assert!(heard[start..start + 16000] == said[..]);
    let after = heard.len() - start - 16000;
    assert!((3200..=5440).contains(&after), "{after} samples after the speech");
}

#[test]
fn a_pause_is_reported_and_speaking_again_goes_on() {
    let _turn = turn(TEXT);
    let said = speech(16000, 1.0);
    let (states, _) = run(&[&vec![0.0; 16000], &said, &vec![0.0; 40000], &said]);
    let mut order = states.clone();
    order.dedup();
    assert_eq!(order, [0, 1, 2, 1]);
    // 1 s of silence, 1 s of speech, 2.0 s without speech: 40 chunks of 100 ms.
    let pause = states.iter().position(|state| *state == 2).unwrap();
    assert!((38..=41).contains(&pause), "state 2 after chunk {pause}");
    let kept = HEARD.lock().unwrap().len();
    assert!(kept > 16000 * 4, "both parts and the pause are kept: {kept}");
    // The same chunks give the same states.
    assert_eq!(run(&[&vec![0.0; 16000], &said, &vec![0.0; 40000], &said]).0, states);
}

/// Speech whose loudest parts are about -51 dBFS, in a room at about -85 dBFS.
fn soft_speech(seconds: f64) -> Vec<f32> {
    speech(16000, seconds).iter().zip(noise(16000, seconds, 0.0001)).map(|(said, room)| said * 0.02 + room).collect()
}

#[test]
fn soft_speech_in_a_quiet_room_is_heard() {
    let _turn = turn(TEXT);
    let room = noise(16000, 2.5, 0.0001);
    let said = soft_speech(2.0);
    let (states, result) = run(&[&room, &said, &room]);
    assert_eq!((result["status"].as_str(), result["text"].as_str()), (Some("ok"), Some(SAID)));
    assert!(result["speech_ms"].as_i64().unwrap() >= 500, "{result}");
    let mut order = states;
    order.dedup();
    assert_eq!(order, [0, 1, 2]);
    // The room around it is trimmed as it is around louder speech.
    let kept = HEARD.lock().unwrap().len();
    assert!((32000..=32000 + 2 * 7040).contains(&kept), "{kept} samples kept");
}

#[test]
fn a_short_soft_sound_is_not_speech() {
    let _turn = turn(TEXT);
    let room = noise(16000, 2.5, 0.0001);
    let (states, result) = run(&[&room, &soft_speech(0.2), &room]);
    assert!(states.iter().all(|state| *state == 0), "{states:?}");
    assert_eq!(result["status"], "no_speech");
    assert_eq!(CALLS.load(SeqCst), 0);
}

#[test]
fn soft_sounds_around_louder_speech_are_left_out() {
    let _turn = turn(TEXT);
    let room = noise(16000, 1.0, 0.0001);
    let (soft, said) = (soft_speech(1.0), speech(16000, 1.0));
    let (_, result) = run(&[&soft, &room, &said, &room, &soft]);
    assert_eq!(result["status"], "ok");
    let kept = HEARD.lock().unwrap().len();
    assert!((16000..=16000 + 2 * 7040).contains(&kept), "{kept} samples kept");
}

#[test]
fn a_loud_steady_room_is_not_speech_for_long() {
    let _turn = turn(r#"{"text":""}"#);
    let (states, result) = run(&[&noise(16000, 8.0, 0.2)]);
    assert_eq!(*states.last().unwrap(), 2);
    assert_eq!(result["status"], "no_speech");
}

#[test]
fn room_noise_next_to_digital_silence_is_not_speech() {
    let _turn = turn(TEXT);
    // About -45 dBFS, so above the quietest speech.
    let room = noise(16000, 6.0, 0.01);
    for (at, zeros) in [(0, 320), (0, 3200), (0, 480), (0, 48000), (16000, 16000), (40100, 160)] {
        let (states, result) = run(&[&room[..at], &vec![0.0; zeros], &room[at..]]);
        assert!(states.iter().all(|state| *state == 0), "{zeros} zeros at {at}");
        assert_eq!(result["status"], "no_speech");
    }
    // Almost silent starts: the last bit of a 16-bit sample, and a constant offset.
    let dither: Vec<f32> = noise(16000, 0.2, 1.0).iter().map(|sample| sample.signum() / 32768.0).collect();
    for start in [dither, vec![0.001; 3200]] {
        let (states, result) = run(&[&start, &room]);
        assert!(states.iter().all(|state| *state == 0));
        assert_eq!(result["status"], "no_speech");
    }
    assert_eq!(CALLS.load(SeqCst), 0);
    // A word after them is still heard, also through a microphone that gives zeros between words.
    let said = speech(16000, 1.0);
    for parts in [[&vec![0.0; 3200], &room, &said], [&vec![0.0; 48000], &said, &vec![0.0; 16000]]] {
        let (_, result) = run(&[parts[0], parts[1], parts[2]]);
        assert_eq!(result["status"], "ok");
        assert!(result["speech_ms"].as_i64().unwrap() >= 500, "{result}");
    }
}

#[test]
fn audio_past_120_seconds_is_ignored() {
    let _turn = turn(TEXT);
    let session = neptype_voice_session_start(16000);
    let states = feed(session, &speech(16000, 121.0));
    assert_eq!((states[1198], states[1199], states[1209]), (1, 3, 3));
    let result = finish(session);
    assert_eq!((result["status"].as_str(), result["text"].as_str()), (Some("limit"), Some(SAID)));
    assert_eq!(result["audio_ms"], 120000);
    unsafe { neptype_voice_session_destroy(session) };
    assert!(HEARD.lock().unwrap().len() <= 120 * 16000);

    let (states, result) = run(&[&vec![0.0; 121 * 16000]]);
    assert_eq!(*states.last().unwrap(), 3);
    assert_eq!(result["status"], "no_speech");
    *ANSWER.lock().unwrap() = r#"{"text":"  "}"#;
    assert_eq!(run(&[&speech(16000, 121.0)]).1["status"], "no_speech");
}

#[test]
fn integers_and_floats_and_bad_floats() {
    let _turn = turn(TEXT);
    let integers: Vec<i16> = speech(16000, 1.0).iter().map(|sample| (sample * 32768.0) as i16).collect();
    let session = neptype_voice_session_start(16000);
    unsafe { neptype_voice_session_feed_i16(session, integers.as_ptr(), integers.len() as i32) };
    assert_eq!(finish(session)["status"], "ok");
    unsafe { neptype_voice_session_destroy(session) };
    let from_integers = HEARD.lock().unwrap().clone();
    let floats: Vec<f32> = integers.iter().map(|sample| *sample as f32 / 32768.0).collect();
    run(&[&floats]);
    assert!(from_integers == *HEARD.lock().unwrap());

    let mut bad = speech(16000, 1.0);
    bad[4000..4006].copy_from_slice(&[f32::NAN, f32::INFINITY, f32::NEG_INFINITY, 7.0, -7.0, 0.5]);
    assert_eq!(run(&[&bad]).1["status"], "ok");
    let heard = HEARD.lock().unwrap();
    assert!(heard.windows(6).any(|window| window == [0.0, 0.0, 0.0, 1.0, -1.0, 0.5]));
}

#[test]
fn other_rates_become_16_khz() {
    let _turn = turn(TEXT);
    for rate in [44100, 48000] {
        let session = neptype_voice_session_start(rate);
        feed(session, &speech(rate, 2.0));
        assert_eq!(finish(session)["audio_ms"], 2000);
        unsafe { neptype_voice_session_destroy(session) };
        let heard = HEARD.lock().unwrap().len();
        assert!((30000..=32320).contains(&heard), "{rate}: {heard}");
    }
}

#[test]
fn what_is_wrong_is_refused_with_its_code() {
    let _turn = turn(TEXT);
    let sample = [0.0f32];
    unsafe {
        for rate in [0, 8000, 22050, 96000] {
            assert!(neptype_voice_session_start(rate).is_null());
            assert_eq!(neptype_voice_last_error_code(), -1);
        }
        let session = neptype_voice_session_start(16000);
        assert_eq!(neptype_voice_session_feed_f32(session, null(), 1), -1);
        assert_eq!(neptype_voice_session_feed_f32(session, sample.as_ptr(), -1), -1);
        assert_eq!(neptype_voice_session_feed_f32(session, sample.as_ptr(), 0), 0);
        assert_eq!(neptype_voice_session_feed_i16(null_mut(), [0i16].as_ptr(), 1), -1);
        assert_eq!(neptype_voice_session_feed_f32(null_mut(), sample.as_ptr(), 1), -1);
        assert!(neptype_voice_session_partial(null_mut()).is_null());
        assert!(neptype_voice_session_finish(null_mut()).is_null());
        assert_eq!(neptype_voice_last_error_code(), -1);
        neptype_voice_session_cancel(null_mut());
        neptype_voice_session_destroy(null_mut());
        neptype_voice_string_destroy(null_mut());

        assert!(neptype_voice_session_start(16000).is_null());
        assert_eq!(neptype_voice_last_error_code(), -5);
        neptype_voice_session_destroy(session);
        let session = neptype_voice_session_start(16000);
        assert!(!session.is_null());
        assert_eq!(finish(session)["status"], "no_speech");
        assert_eq!(neptype_voice_session_feed_f32(session, sample.as_ptr(), 1), -7);
        neptype_voice_session_destroy(session);
        let session = neptype_voice_session_start(16000);
        neptype_voice_session_cancel(session);
        assert_eq!(neptype_voice_session_feed_f32(session, sample.as_ptr(), 1), -7);
        neptype_voice_session_destroy(session);
    }
}

#[test]
fn a_runtime_failure_is_reported_without_its_words() {
    let _turn = turn("failure");
    let (_, result) = run(&[&speech(16000, 1.0)]);
    assert_eq!((result["status"].as_str(), result["code"].as_i64()), (Some("error"), Some(-6)));
    assert_eq!(result["text"], "");
    assert_eq!(neptype_voice_last_error_code(), -6);
    assert_eq!(message(), "The speech runtime reported a failure");
    *ANSWER.lock().unwrap() = "not JSON";
    assert_eq!(run(&[&speech(16000, 1.0)]).1["status"], "error");
}

#[test]
fn a_transcript_larger_than_the_buffer_is_asked_for_again() {
    let _turn = turn("too long");
    let (_, result) = run(&[&speech(16000, 1.0)]);
    assert_eq!(result["text"].as_str().unwrap().chars().count(), 100_000);
    assert_eq!(CALLS.load(SeqCst), 2);
}

#[test]
fn finishing_twice_gives_the_same_result() {
    let _turn = turn(TEXT);
    let session = neptype_voice_session_start(16000);
    feed(session, &speech(16000, 1.0));
    let first = finish(session);
    unsafe { neptype_voice_session_cancel(session) };
    assert_eq!(finish(session), first);
    assert_eq!(first["text"], SAID);
    assert_eq!(CALLS.load(SeqCst), 1);
    unsafe { neptype_voice_session_destroy(session) };
}

#[test]
fn cancel_discards_everything() {
    let _turn = turn(TEXT);
    let session = neptype_voice_session_start(16000);
    feed(session, &speech(16000, 1.0));
    unsafe { neptype_voice_session_cancel(session) };
    let result = finish(session);
    assert_eq!((result["status"].as_str(), result["text"].as_str()), (Some("cancelled"), Some("")));
    let partial = json(unsafe { neptype_voice_session_partial(session) });
    assert_eq!((partial["committed"].as_str(), partial["pending"].as_str()), (Some(""), Some("")));
    assert_eq!(CALLS.load(SeqCst), 0);
    unsafe { neptype_voice_session_destroy(session) };
}

#[test]
fn cancel_and_partial_do_not_wait_for_the_runtime() {
    let _turn = turn(TEXT);
    let session = neptype_voice_session_start(16000);
    feed(session, &speech(16000, 1.0));
    let result = while_finishing(session, || {
        let partial = json(unsafe { neptype_voice_session_partial(session) });
        assert_eq!((partial["state"].as_i64(), partial["audio_ms"].as_i64()), (Some(1), Some(1000)));
        assert_eq!(unsafe { neptype_voice_session_feed_f32(session, [0.0].as_ptr(), 1) }, -7);
        unsafe { neptype_voice_session_cancel(session) };
        assert!(INSIDE.load(SeqCst));
    });
    assert_eq!((result["status"].as_str(), result["text"].as_str()), (Some("cancelled"), Some("")));
    unsafe { neptype_voice_session_destroy(session) };
}

#[test]
fn unload_cancels_the_session_and_waits_for_the_runtime() {
    let _turn = turn(TEXT);
    let session = neptype_voice_session_start(16000);
    feed(session, &speech(16000, 1.0));
    let mut unloading = None;
    let result = while_finishing(session, || {
        unloading = Some(std::thread::spawn(|| neptype_voice_unload()));
        std::thread::sleep(Duration::from_millis(50));
        assert!(!unloading.as_ref().unwrap().is_finished());
    });
    unloading.unwrap().join().unwrap();
    assert_eq!(result["status"], "cancelled");
    assert_eq!(neptype_voice_loaded(), 0);
    assert!(neptype_voice_session_start(16000).is_null());
    assert_eq!(neptype_voice_last_error_code(), -3);
    assert_eq!(pretend_load(true), 0);
    assert!(neptype_voice_session_start(16000).is_null());
    assert_eq!(neptype_voice_last_error_code(), -5);
    unsafe { neptype_voice_session_destroy(session) };
    let session = neptype_voice_session_start(16000);
    assert!(!session.is_null());
    unsafe { neptype_voice_session_destroy(session) };
}

#[test]
fn loading() {
    let _turn = turn(TEXT);
    neptype_voice_unload();
    assert_eq!(pretend_load(false), -4);
    assert_eq!(neptype_voice_loaded(), 0);
    // Two at once: the second waits and finds the model loaded.
    let both = [(); 2].map(|_| std::thread::spawn(|| pretend_load(true)));
    assert!(both.into_iter().all(|load| load.join().unwrap() == 0));
    assert_eq!(LOADS.load(SeqCst), 1);
    // Another file changes nothing, also for a session.
    let session = neptype_voice_session_start(16000);
    feed(session, &speech(16000, 1.0));
    assert_eq!(pretend_load(false), -4);
    assert_eq!(pretend_load(true), 0);
    assert_eq!((neptype_voice_loaded(), LOADS.load(SeqCst)), (1, 1));
    assert_eq!(finish(session)["text"], SAID);
    unsafe { neptype_voice_session_destroy(session) };
}

#[test]
fn the_pieces_of_a_streamed_text_join_up() {
    let _turn = turn(TEXT);
    let audio = vec![0.0; 40000];
    assert_eq!(FAKE.transcribe_streaming(&audio), Ok(SAID.to_owned()));
}

#[test]
fn statuses_have_the_names_of_the_contract() {
    let names = [Status::Ok, Status::NoSpeech, Status::Limit, Status::Cancelled, Status::Error].map(Status::name);
    assert_eq!(names, ["ok", "no_speech", "limit", "cancelled", "error"]);
}
