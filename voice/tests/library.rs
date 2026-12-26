//! The library with the real speech runtime and model, through its C interface only. Needs what
//! scripts/fetch-voice-runtime.py and evaluation/voice/clips.py fetch. On a target without a
//! runtime the same file tests the stub.
use neptype_voice::*;
use serde_json::Value;
use std::{
    ffi::{c_void, CStr, CString},
    path::{Path, PathBuf},
    ptr::null,
    sync::{Mutex, MutexGuard},
};

/// The library keeps one model and one session for the process, so the tests take turns.
static TURN: Mutex<()> = Mutex::new(());
fn turn() -> MutexGuard<'static, ()> {
    TURN.lock().unwrap_or_else(|poisoned| poisoned.into_inner())
}

fn root() -> PathBuf {
    Path::new(env!("CARGO_MANIFEST_DIR")).join("..").canonicalize().unwrap()
}
fn c(path: &Path) -> CString {
    // Windows' long form of a path starts with \\?\, which is an absolute path too.
    CString::new(path.to_str().unwrap()).unwrap()
}
fn load(path: &Path) -> i32 {
    unsafe { neptype_voice_load_path(c(path).as_ptr()) }
}
fn message() -> String {
    unsafe { CStr::from_ptr(neptype_voice_last_error()) }.to_str().unwrap().into()
}

#[test]
fn the_interface_is_version_1_and_names_its_model() {
    assert_eq!(neptype_voice_abi_version(), 1);
    let id = unsafe { CStr::from_ptr(neptype_voice_model_id()) }.to_str().unwrap();
    let (name, revision) = id.split_once('@').unwrap();
    assert!(!name.is_empty() && revision.len() == 40 && revision.bytes().all(|b| b.is_ascii_hexdigit()), "{id}");
}

#[test]
#[cfg(runtime = "stub")]
fn a_stub_refuses_everything_and_needs_no_file() {
    use std::ptr::null_mut;
    let _turn = turn();
    unsafe {
        assert_eq!(neptype_voice_supported(), 0);
        assert_eq!(neptype_voice_set_runtime_library(null()), 0);
        assert_eq!(neptype_voice_load_path(c"/nowhere".as_ptr()), -2);
        assert_eq!(neptype_voice_last_error_code(), -2);
        assert_eq!(neptype_voice_load_fd(0, 0, 1), -2);
        assert_eq!(neptype_voice_loaded(), 0);
        for rate in [16000, 8000] {
            assert!(neptype_voice_session_start(rate).is_null());
            assert_eq!(neptype_voice_last_error_code(), -2);
        }
        neptype_voice_unload();
        neptype_voice_session_cancel(null_mut());
        neptype_voice_session_destroy(null_mut());
        neptype_voice_string_destroy(null_mut());
    }
    let _ = (load as fn(&Path) -> i32, message as fn() -> String, root as fn() -> PathBuf);
    let _: Option<(Value, *mut c_void)> = None;
}

#[cfg(not(runtime = "stub"))]
mod real {
    use super::*;

    fn stage() -> PathBuf {
        root().join("build/voice-runtime")
    }
    fn model() -> PathBuf {
        let model = stage().join("voice-model.bin");
        assert!(model.is_file(), "run python3 scripts/fetch-voice-runtime.py");
        model
    }
    #[cfg(runtime = "shared")]
    fn runtime_library() -> PathBuf {
        let name = if cfg!(windows) { "libcactus.dll" } else if cfg!(target_os = "macos") { "libcactus.dylib" } else { "libcactus.so" };
        let library = stage().join(env!("VOICE_TARGET")).join(name);
        assert!(library.is_file(), "run python3 scripts/fetch-voice-runtime.py --target {}", env!("VOICE_TARGET"));
        library
    }
    /// A library that has its model.
    fn ready() -> MutexGuard<'static, ()> {
        let turn = turn();
        #[cfg(runtime = "shared")]
        assert_eq!(unsafe { neptype_voice_set_runtime_library(c(&runtime_library()).as_ptr()) }, 0);
        assert_eq!(load(&model()), 0, "{}", message());
        turn
    }
    /// The 16 kHz samples of one pinned recording of Nepali only, after a 58-byte header.
    fn clip(id: &str) -> Vec<f32> {
        let file = root().join(format!("evaluation/voice/audio/fleurs/{id}.wav"));
        let bytes = std::fs::read(file).expect("run python3 evaluation/voice/clips.py");
        let data = bytes.windows(4).position(|w| w == b"data").unwrap() + 8;
        bytes[data..].chunks_exact(4).map(|b| f32::from_le_bytes(b.try_into().unwrap())).collect()
    }
    fn heard(parts: &[&[f32]], rate: u32) -> Value {
        unsafe {
            let session = neptype_voice_session_start(rate);
            assert!(!session.is_null(), "{}", message());
            for part in parts.concat().chunks(rate as usize / 10) {
                assert!(neptype_voice_session_feed_f32(session, part.as_ptr(), part.len() as i32) >= 0);
            }
            finished(session)
        }
    }
    unsafe fn finished(session: *mut c_void) -> Value {
        let raw = neptype_voice_session_finish(session);
        let value = serde_json::from_slice(CStr::from_ptr(raw).to_bytes()).unwrap();
        neptype_voice_string_destroy(raw);
        neptype_voice_session_destroy(session);
        value
    }
    fn text(value: &Value) -> &str {
        assert_eq!(value["status"], "ok", "{value}");
        value["text"].as_str().unwrap()
    }
    const NEPALI: &str = "10159955177531491607";

    #[test]
    fn a_sentence_gives_its_words() {
        let _turn = ready();
        assert_eq!(neptype_voice_supported(), 1);
        assert_eq!(neptype_voice_loaded(), 1);
        let audio = clip(NEPALI);
        let result = heard(&[&audio], 16000);
        let words = text(&result);
        // This clip has three wrong words in the baseline, so most of the reference is there.
        let manifest: Value = serde_json::from_slice(&std::fs::read(root().join("evaluation/voice/manifest.json")).unwrap()).unwrap();
        let reference = manifest["fleurs"]["clips"].as_array().unwrap().iter().find(|c| c["id"] == NEPALI).unwrap()["reference"].as_str().unwrap();
        let expected: Vec<&str> = reference.split_whitespace().collect();
        let found = expected.iter().filter(|word| words.split(' ').any(|w| w == word.trim_matches(['।', ',']))).count();
        assert!(found * 5 >= expected.len() * 3, "{found} of {}: {words}", expected.len());
        // Nepali speech gives no Latin letters.
        assert!(words.chars().all(|c| c == ' ' || ('\u{900}'..='\u{97f}').contains(&c)), "{words}");
        assert_eq!(result["code"], 0);
        assert!(result["speech_ms"].as_u64().unwrap() > 1000);
    }

    #[test]
    fn the_first_word_after_silence_is_kept() {
        let _turn = ready();
        let audio = clip(NEPALI);
        let plain = heard(&[&audio], 16000);
        let late = heard(&[&[0.0; 48000], &audio], 16000);
        assert_eq!(text(&plain).split(' ').next(), text(&late).split(' ').next());
    }

    #[test]
    fn unloading_and_loading_gives_the_same_text() {
        let _turn = ready();
        let audio = clip(NEPALI);
        let before = heard(&[&audio], 16000);
        neptype_voice_unload();
        assert_eq!(neptype_voice_loaded(), 0);
        assert!(neptype_voice_session_start(16000).is_null());
        assert_eq!(neptype_voice_last_error_code(), -3);
        assert_eq!(load(&model()), 0);
        assert_eq!(heard(&[&audio], 16000), before);
    }

    #[test]
    fn a_wrong_file_is_refused_and_the_loaded_model_stays() {
        let _turn = ready();
        let audio = clip(NEPALI);
        let before = heard(&[&audio], 16000);
        let folder = std::env::temp_dir().join(format!("neptype-voice-test-{}", std::process::id()));
        std::fs::create_dir_all(&folder).unwrap();
        let bytes = std::fs::read(model()).unwrap();
        let mut changed = bytes.clone();
        changed[bytes.len() / 2] ^= 1;
        let (other, short) = (folder.join("changed"), folder.join("short"));
        std::fs::write(&other, &changed).unwrap();
        std::fs::write(&short, &bytes[..bytes.len() - 1]).unwrap();
        for loaded in [true, false] {
            for file in [&other, &short, &folder.join("missing"), &folder] {
                assert_eq!(load(file), -4, "{}", file.display());
                assert_eq!(neptype_voice_last_error_code(), -4);
                assert_eq!(neptype_voice_loaded(), loaded as i32);
            }
            if loaded {
                assert_eq!(heard(&[&audio], 16000), before);
                neptype_voice_unload();
            }
        }
        assert_eq!(unsafe { neptype_voice_load_path(null()) }, -4);
        std::fs::remove_dir_all(folder).unwrap();
    }

    #[test]
    #[cfg(unix)]
    fn an_open_file_works_like_a_path_and_stays_as_it_was() {
        use std::io::{Seek, SeekFrom, Write};
        use std::os::fd::AsRawFd;
        let _turn = ready();
        let audio = clip(NEPALI);
        let before = heard(&[&audio], 16000);
        neptype_voice_unload();
        let bytes = std::fs::read(model()).unwrap();
        let path = std::env::temp_dir().join(format!("neptype-voice-package-{}", std::process::id()));
        let mut package = std::fs::File::options().create(true).truncate(true).read(true).write(true).open(&path).unwrap();
        std::fs::remove_file(&path).unwrap();
        // As inside an app package: not at the start, nor at a page, and with more after it.
        package.write_all(&[7; 5001]).unwrap();
        package.write_all(&bytes).unwrap();
        package.write_all(&[7; 100]).unwrap();
        package.seek(SeekFrom::Start(123)).unwrap();
        let (fd, size) = (package.as_raw_fd(), bytes.len() as i64);
        assert_eq!(neptype_voice_load_fd(fd, 5000, size), -4);
        assert_eq!(neptype_voice_load_fd(fd, 5001, size - 1), -4);
        assert_eq!(neptype_voice_load_fd(fd, 6000, size), -4, "the range ends after the file");
        for (fd, offset, length) in [(-1, 0, size), (fd, -1, size), (fd, 0, -1)] {
            assert_eq!(neptype_voice_load_fd(fd, offset, length), -1);
        }
        assert_eq!(neptype_voice_load_fd(fd, 5001, size), 0, "{}", message());
        assert_eq!(package.stream_position().unwrap(), 123);
        package.write_all(b"still open").unwrap();
        drop(package);
        assert_eq!(heard(&[&audio], 16000), before);
    }

    #[test]
    #[cfg(windows)]
    fn an_open_file_is_refused_on_windows() {
        let _turn = turn();
        assert_eq!(neptype_voice_load_fd(0, 0, 1), -1);
    }

    #[test]
    #[cfg(runtime = "static")]
    fn a_linked_in_runtime_needs_no_path() {
        assert_eq!(unsafe { neptype_voice_set_runtime_library(null()) }, 0);
        assert_eq!(unsafe { neptype_voice_set_runtime_library(c"relative".as_ptr()) }, 0);
    }

    /// Every way the shared library can be wrong, each in a process that has not opened it yet.
    #[test]
    #[cfg(runtime = "shared")]
    fn a_wrong_runtime_library_only_stops_voice_typing() {
        let run = |case: &str| {
            let done = std::process::Command::new(std::env::current_exe().unwrap())
                .args(["--exact", "real::one_wrong_runtime_library", "--nocapture"])
                .env("NEPTYPE_VOICE_CASE", case)
                .output()
                .unwrap();
            assert!(done.status.success(), "{case}: {}", String::from_utf8_lossy(&done.stderr));
        };
        ["no path", "missing", "another file", "not a library", "removed", "present"].into_iter().for_each(run);
    }
    #[test]
    #[cfg(runtime = "shared")]
    fn one_wrong_runtime_library() {
        let Ok(case) = std::env::var("NEPTYPE_VOICE_CASE") else { return };
        let _turn = turn();
        let set = |path: &Path| unsafe { neptype_voice_set_runtime_library(c(path).as_ptr()) };
        let folder = std::env::temp_dir().join(format!("neptype-voice-library-{}", std::process::id()));
        std::fs::create_dir_all(&folder).unwrap();
        let copy = folder.join(runtime_library().file_name().unwrap());
        unsafe {
            assert_eq!(neptype_voice_set_runtime_library(null()), -1);
            assert_eq!(neptype_voice_set_runtime_library(c"libcactus.so".as_ptr()), -1);
            assert_eq!(neptype_voice_set_runtime_library(c"./libcactus.so".as_ptr()), -1);
        }
        let expected = match case.as_str() {
            "no path" => -8,
            "missing" => {
                assert_eq!(set(&copy), -8);
                -8
            }
            // Another library: the hash refuses it where the file is checked, and on the Mac it
            // lacks the functions.
            "another file" => {
                let other = std::env::current_exe().unwrap();
                assert_eq!(set(&other), 0);
                -8
            }
            "not a library" => {
                std::fs::write(&copy, b"not a library").unwrap();
                assert_eq!(set(&copy), 0);
                -8
            }
            "removed" => {
                std::fs::copy(runtime_library(), &copy).unwrap();
                assert_eq!(set(&copy), 0);
                std::fs::remove_file(&copy).unwrap();
                -8
            }
            _ => {
                assert_eq!(set(&runtime_library()), 0);
                0
            }
        };
        assert_eq!(load(&model()), expected, "{case}: {}", message());
        assert_eq!(neptype_voice_loaded(), (expected == 0) as i32);
        assert!(expected == 0 || neptype_voice_session_start(16000).is_null());
        std::fs::remove_dir_all(folder).unwrap();
    }
}
