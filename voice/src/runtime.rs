//! The speech runtime behind one small table of functions: load, transcribe, stream, reset.
//! Everything else in the crate knows only this interface, so another runtime would be another
//! `Api`. Nothing here passes the runtime's own messages on; they are third-party text.
use std::ffi::{c_char, c_int, c_uchar, c_ulonglong, CStr, CString};

/// The functions of the pinned runtime's C header that the library uses.
#[derive(Clone, Copy)]
pub struct Api {
    pub load: unsafe extern "C" fn(*const c_uchar, c_ulonglong) -> c_int,
    pub transcribe: unsafe extern "C" fn(*const f32, c_int, *const c_char, *const c_char, c_int, *mut c_char, c_int) -> c_int,
    pub stream: unsafe extern "C" fn(*const f32, c_int, *const c_char, *const c_char, *mut c_char, c_int) -> c_int,
    pub stream_stop: unsafe extern "C" fn(*mut c_char, c_int) -> c_int,
    pub last_error: unsafe extern "C" fn() -> *const c_char,
    pub set_threads: unsafe extern "C" fn(c_int),
    pub reset: unsafe extern "C" fn(),
}

/// The runtime reported a failure.
#[derive(Debug, PartialEq, Eq)]
pub struct Failed;

/// Room for any transcript of 120 s of speech with the runtime's JSON around it.
const OUTPUT: usize = 256 * 1024;
/// Audio given to each streaming call.
const STREAM_CHUNK: usize = 16000;
/// The runtime's messages are only read for "<n> bytes needed", never past this.
const LARGEST_OUTPUT: usize = 16 * 1024 * 1024;

impl Api {
    pub fn load(&self, model: &[u8]) -> Result<(), Failed> {
        let cores = std::thread::available_parallelism().map_or(1, |n| n.get());
        let status = unsafe { (self.load)(model.as_ptr(), model.len() as c_ulonglong) };
        if status != 0 {
            return Err(Failed);
        }
        unsafe { (self.set_threads)(cores.min(4) as c_int) };
        Ok(())
    }

    pub fn reset(&self) {
        unsafe { (self.reset)() }
    }

    /// The text of a whole clip.
    pub fn transcribe(&self, audio: &[f32]) -> Result<String, Failed> {
        let language = language();
        let json = self.output(|out, size| unsafe {
            (self.transcribe)(audio.as_ptr(), audio.len() as c_int, language.as_ptr(), std::ptr::null(), 0, out, size)
        }, true)?;
        Ok(json["text"].as_str().ok_or(Failed)?.trim().to_owned())
    }

    /// The text of the same clip given piece by piece. Every call returns only the words it
    /// settled. Used to compare the two ways; the library itself uses whole clips.
    pub fn transcribe_streaming(&self, audio: &[f32]) -> Result<String, Failed> {
        let language = language();
        let mut words: Vec<String> = vec![];
        for part in audio.chunks(STREAM_CHUNK) {
            let json = self.output(|out, size| unsafe {
                (self.stream)(part.as_ptr(), part.len() as c_int, language.as_ptr(), std::ptr::null(), out, size)
            }, false)?;
            words.push(json["text"].as_str().ok_or(Failed)?.trim().to_owned());
        }
        let json = self.output(|out, size| unsafe { (self.stream_stop)(out, size) }, false)?;
        words.push(json["text"].as_str().ok_or(Failed)?.trim().to_owned());
        words.retain(|word| !word.is_empty());
        Ok(words.join(" "))
    }

    /// Runs `call` with an output buffer and reads the JSON it wrote. `again`: the call can be
    /// repeated, so a buffer that was too small is replaced once by one of the size asked for.
    fn output(&self, call: impl Fn(*mut c_char, c_int) -> c_int, again: bool) -> Result<serde_json::Value, Failed> {
        let mut buffer = vec![0u8; OUTPUT];
        let mut status = call(buffer.as_mut_ptr().cast(), buffer.len() as c_int);
        if status < 0 && again {
            if let Some(size) = self.needed().filter(|size| *size > buffer.len()) {
                buffer.fill(0);
                buffer.resize(size + 1, 0);
                status = call(buffer.as_mut_ptr().cast(), buffer.len() as c_int);
            }
        }
        let end = buffer.iter().position(|b| *b == 0).unwrap_or(buffer.len());
        let json = if status < 0 { None } else { serde_json::from_slice(&buffer[..end]).ok() };
        buffer.fill(0);
        json.ok_or(Failed)
    }

    fn needed(&self) -> Option<usize> {
        let message = unsafe { (self.last_error)() };
        if message.is_null() {
            return None;
        }
        let message = unsafe { CStr::from_ptr(message) }.to_str().ok()?;
        let (before, _) = message.split_once(" bytes needed")?;
        let digits = before.rsplit(|c: char| !c.is_ascii_digit()).next()?;
        digits.parse().ok().filter(|size| *size <= LARGEST_OUTPUT)
    }
}

fn language() -> CString {
    CString::new(env!("VOICE_LANGUAGE")).expect("the language tag has no NUL")
}

/// Why the runtime cannot be used.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
#[allow(dead_code)] // which one can happen depends on the target
pub enum Unavailable {
    Unsupported,
    Library(&'static str),
}

#[cfg(runtime = "static")]
mod pinned {
    use super::*;
    extern "C" {
        fn cactus_load(model: *const c_uchar, bytes: c_ulonglong) -> c_int;
        fn cactus_transcribe(pcm: *const f32, samples: c_int, language: *const c_char, keywords: *const c_char, word_timestamps: c_int, out: *mut c_char, capacity: c_int) -> c_int;
        fn cactus_stream_transcribe_process(pcm: *const f32, samples: c_int, language: *const c_char, keywords: *const c_char, out: *mut c_char, capacity: c_int) -> c_int;
        fn cactus_stream_transcribe_stop(out: *mut c_char, capacity: c_int) -> c_int;
        fn cactus_last_error() -> *const c_char;
        fn cactus_set_threads(threads: c_int);
        fn cactus_reset();
    }
    pub fn open(_: Option<&std::path::Path>) -> Result<Api, Unavailable> {
        Ok(Api {
            load: cactus_load,
            transcribe: cactus_transcribe,
            stream: cactus_stream_transcribe_process,
            stream_stop: cactus_stream_transcribe_stop,
            last_error: cactus_last_error,
            set_threads: cactus_set_threads,
            reset: cactus_reset,
        })
    }
}

#[cfg(runtime = "stub")]
mod pinned {
    use super::*;
    pub fn open(_: Option<&std::path::Path>) -> Result<Api, Unavailable> {
        Err(Unavailable::Unsupported)
    }
}

#[cfg(runtime = "shared")]
mod pinned {
    use super::*;
    use std::{ffi::c_void, path::Path};

    /// Opens the pinned library from the absolute path the platform configured. This is the
    /// only place the voice library loads code.
    pub fn open(path: Option<&Path>) -> Result<Api, Unavailable> {
        let path = path.ok_or(Unavailable::Library("The speech runtime library's path was not set"))?;
        // Signing an app changes the file, so on the Mac the hash is checked before signing
        // (scripts/voice-runtime.py) and the app's signature covers the shipped copy.
        if !cfg!(target_os = "macos") {
            let bytes = std::fs::read(path).map_err(|_| Unavailable::Library("The speech runtime library cannot be read"))?;
            if crate::model::sha256(&bytes) != env!("VOICE_LIBRARY_SHA256") {
                return Err(Unavailable::Library("The speech runtime library is not the pinned file"));
            }
        }
        let library = system::open_library(path).ok_or(Unavailable::Library("The system did not open the speech runtime library"))?;
        // SAFETY: the names and types are those of the pinned header, and the library stays
        // open for the life of the process.
        unsafe {
            Ok(Api {
                load: std::mem::transmute::<*mut c_void, _>(symbol(library, c"cactus_load")?),
                transcribe: std::mem::transmute::<*mut c_void, _>(symbol(library, c"cactus_transcribe")?),
                stream: std::mem::transmute::<*mut c_void, _>(symbol(library, c"cactus_stream_transcribe_process")?),
                stream_stop: std::mem::transmute::<*mut c_void, _>(symbol(library, c"cactus_stream_transcribe_stop")?),
                last_error: std::mem::transmute::<*mut c_void, _>(symbol(library, c"cactus_last_error")?),
                set_threads: std::mem::transmute::<*mut c_void, _>(symbol(library, c"cactus_set_threads")?),
                reset: std::mem::transmute::<*mut c_void, _>(symbol(library, c"cactus_reset")?),
            })
        }
    }

    unsafe fn symbol(library: *mut c_void, name: &CStr) -> Result<*mut c_void, Unavailable> {
        let address = system::find(library, name.as_ptr());
        if address.is_null() {
            return Err(Unavailable::Library("The speech runtime library lacks a function"));
        }
        Ok(address)
    }

    #[cfg(unix)]
    mod system {
        use super::*;
        use std::os::unix::ffi::OsStrExt;
        const RTLD_NOW: c_int = 2;
        // Local: the Linux library exports C++ operators that must not replace the program's.
        #[cfg(target_os = "macos")]
        const RTLD_LOCAL: c_int = 4;
        #[cfg(not(target_os = "macos"))]
        const RTLD_LOCAL: c_int = 0;
        extern "C" {
            fn dlopen(path: *const c_char, flags: c_int) -> *mut c_void;
            fn dlsym(library: *mut c_void, name: *const c_char) -> *mut c_void;
        }
        pub fn open_library(path: &Path) -> Option<*mut c_void> {
            let path = CString::new(path.as_os_str().as_bytes()).ok()?;
            let library = unsafe { dlopen(path.as_ptr(), RTLD_NOW | RTLD_LOCAL) };
            (!library.is_null()).then_some(library)
        }
        pub unsafe fn find(library: *mut c_void, name: *const c_char) -> *mut c_void {
            dlsym(library, name)
        }
    }

    #[cfg(windows)]
    mod system {
        use super::*;
        use std::os::windows::ffi::OsStrExt;
        /// The library's own needs come only from its folder and the system folder.
        const SEARCH_DLL_LOAD_DIR: u32 = 0x100;
        const SEARCH_SYSTEM32: u32 = 0x800;
        #[link(name = "kernel32")]
        extern "system" {
            fn LoadLibraryExW(path: *const u16, file: *mut c_void, flags: u32) -> *mut c_void;
            fn GetProcAddress(library: *mut c_void, name: *const c_char) -> *mut c_void;
        }
        pub fn open_library(path: &Path) -> Option<*mut c_void> {
            let path: Vec<u16> = path.as_os_str().encode_wide().chain([0]).collect();
            let library = unsafe { LoadLibraryExW(path.as_ptr(), std::ptr::null_mut(), SEARCH_DLL_LOAD_DIR | SEARCH_SYSTEM32) };
            (!library.is_null()).then_some(library)
        }
        pub unsafe fn find(library: *mut c_void, name: *const c_char) -> *mut c_void {
            GetProcAddress(library, name)
        }
    }
}
pub use pinned::open;

/// True where the pinned runtime exists for this target.
pub const SUPPORTED: bool = !cfg!(runtime = "stub");
/// True where the platform must say where the runtime library is.
pub const NEEDS_LIBRARY: bool = cfg!(runtime = "shared");
