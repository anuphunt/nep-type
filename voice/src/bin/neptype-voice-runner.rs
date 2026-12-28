//! Runs recordings through the voice library and writes one JSON object a line. For the
//! accuracy check, the privacy checks and platform tests; it is not part of any package.
//!
//!   neptype-voice-runner --model FILE [--runtime LIBRARY] [options] RECORDING...
//!
//! A recording is a mono WAV (16-bit or float), or with --pcm-rate HZ bare 16-bit samples.
//!   --chunk-ms N     how much audio each feed call gets (100)
//!   --rate HZ        convert a 16 kHz recording to this rate first
//!   --format i16     feed 16-bit samples instead of floats
//!   --continuous     dictate as an app does: a new session after every pause, and the
//!                    microphone turned off by the rules every platform follows
//!   --streaming      give the runtime the audio piece by piece (measurement only)
//!   --no-text        leave the text out, so that any of it in the output was printed by a library
//!   --cancel         cancel each session instead of finishing it
//!   --measure        time and memory of one recording instead of its text
//!   --samples        write the 16 kHz samples the runtime would get: for each recording their
//!                    number (32 bits), then the samples as 32-bit floats
use neptype_voice::*;
use serde_json::{json, Value};
use std::{
    ffi::{c_void, CStr, CString},
    io::Write,
    time::Instant,
};

fn stop(text: &str) -> ! {
    eprintln!("neptype-voice-runner: {text}");
    std::process::exit(2)
}

fn last_error() -> String {
    unsafe { CStr::from_ptr(neptype_voice_last_error()) }.to_string_lossy().into_owned()
}

/// Mono 16-bit or 32-bit float WAV: its rate and samples.
fn wav(bytes: &[u8]) -> Option<(u32, Vec<f32>)> {
    let word = |at: usize| Some(u32::from_le_bytes(bytes.get(at..at + 4)?.try_into().ok()?));
    if bytes.get(..4)? != b"RIFF" || bytes.get(8..12)? != b"WAVE" {
        return None;
    }
    let (mut at, mut format) = (12, None);
    loop {
        let size = word(at + 4)? as usize;
        let body = at + 8;
        match bytes.get(at..at + 4)? {
            b"fmt " => {
                let half = |at: usize| Some(u16::from_le_bytes(bytes.get(at..at + 2)?.try_into().ok()?));
                // An extensible header keeps the real format in its sub-format field.
                let kind = if half(body)? == 0xfffe { half(body + 24)? } else { half(body)? };
                if half(body + 2)? != 1 {
                    return None;
                }
                format = Some((kind, half(body + 14)?, word(body + 4)?));
            }
            b"data" => {
                let data = bytes.get(body..(body + size).min(bytes.len()))?;
                let (kind, bits, rate) = format?;
                let samples = match (kind, bits) {
                    (1, 16) => data.chunks_exact(2).map(|b| i16::from_le_bytes([b[0], b[1]]) as f32 / 32768.0).collect(),
                    (3, 32) => data.chunks_exact(4).map(|b| f32::from_le_bytes([b[0], b[1], b[2], b[3]])).collect(),
                    _ => return None,
                };
                return Some((rate, samples));
            }
            _ => {}
        }
        at = body + size + size % 2;
    }
}

#[derive(Default)]
struct Options {
    chunk_ms: usize,
    rate: Option<u32>,
    pcm_rate: Option<u32>,
    continuous: bool,
    samples: bool,
    no_text: bool,
    cancel: bool,
    measure: bool,
    integers: bool,
    streaming: bool,
}

fn recording(file: &str, options: &Options) -> (u32, Vec<f32>) {
    let bytes = std::fs::read(file).unwrap_or_else(|_| stop("a recording cannot be read"));
    let (rate, samples) = match options.pcm_rate {
        Some(rate) => (rate, bytes.chunks_exact(2).map(|b| i16::from_le_bytes([b[0], b[1]]) as f32 / 32768.0).collect()),
        None => wav(&bytes).unwrap_or_else(|| stop("a file is not a mono 16-bit or float WAV")),
    };
    match options.rate {
        Some(wanted) if wanted != rate => {
            let mut converted = vec![];
            let mut resampler = neptype_voice::resample::Resampler::new(rate, wanted);
            resampler.push(&samples, &mut converted);
            resampler.finish(&mut converted);
            (wanted, converted)
        }
        _ => (rate, samples),
    }
}

fn start(rate: u32, options: &Options) -> *mut c_void {
    let session = if options.streaming { start_streaming_session(rate) } else { neptype_voice_session_start(rate) };
    if session.is_null() {
        stop(&last_error());
    }
    session
}

fn feed(session: *mut c_void, samples: &[f32], options: &Options) -> i32 {
    unsafe {
        if options.integers {
            let samples: Vec<i16> = samples.iter().map(|s| (s * 32768.0).round() as i16).collect();
            neptype_voice_session_feed_i16(session, samples.as_ptr(), samples.len() as i32)
        } else {
            neptype_voice_session_feed_f32(session, samples.as_ptr(), samples.len() as i32)
        }
    }
}

/// Finishes and destroys the session.
fn finish(session: *mut c_void) -> Value {
    let started = Instant::now();
    unsafe {
        let raw = neptype_voice_session_finish(session);
        let mut result: Value = serde_json::from_slice(CStr::from_ptr(raw).to_bytes()).unwrap_or_default();
        result["finish_ms"] = json!(started.elapsed().as_secs_f64() * 1000.0);
        neptype_voice_string_destroy(raw);
        neptype_voice_session_destroy(session);
        result
    }
}

fn transcribe(rate: u32, samples: &[f32], options: &Options) -> Value {
    let session = start(rate, options);
    let (mut states, mut slowest) = (vec![], 0.0f64);
    for part in samples.chunks((rate as usize * options.chunk_ms / 1000).max(1)) {
        let started = Instant::now();
        let state = feed(session, part, options);
        slowest = slowest.max(started.elapsed().as_secs_f64());
        if states.last() != Some(&state) {
            states.push(state);
        }
    }
    if options.cancel {
        unsafe { neptype_voice_session_cancel(session) };
    }
    let mut result = finish(session);
    result["slowest_feed_ms"] = json!(slowest * 1000.0);
    result["states"] = json!(states);
    result
}

/// One dictation: the microphone is on until the rules of the platform contract end it.
fn dictate(rate: u32, samples: &[f32], options: &Options) -> Value {
    const NOTHING_HEARD_MS: usize = 8_000;
    const LONGEST_MS: usize = 300_000;
    let chunk = (rate as usize * options.chunk_ms / 1000).max(1);
    let (mut phrases, mut session, mut session_start) = (vec![], start(rate, options), 0);
    let ms = |samples: usize| samples * 1000 / rate as usize;
    let mut fed = 0;
    let mut reason = "stopped";
    for part in samples.chunks(chunk) {
        let state = feed(session, part, options);
        fed += part.len();
        let over = match state {
            0 if ms(fed - session_start) >= NOTHING_HEARD_MS => Some("nothing heard"),
            3 => Some("limit"),
            _ if ms(fed) >= LONGEST_MS => Some("longest dictation"),
            _ => None,
        };
        if let Some(over) = over {
            reason = over;
            break;
        }
        if state == 2 {
            let phrase = finish(session);
            let ended = phrase["status"] != "ok";
            phrases.push(phrase);
            (session, session_start) = (start(rate, options), fed);
            if ended {
                reason = "no text";
                break;
            }
        }
    }
    let last = finish(session);
    if last["status"] == "ok" || last["status"] == "limit" {
        phrases.push(last);
    }
    json!({"phrases": phrases, "off": reason, "off_ms": ms(fed)})
}

/// Resident memory now, in bytes.
fn memory() -> Option<u64> {
    let id = std::process::id().to_string();
    let output = std::process::Command::new("ps").args(["-o", "rss=", "-p", &id]).output().ok()?;
    Some(String::from_utf8(output.stdout).ok()?.trim().parse::<u64>().ok()? * 1024)
}

/// Finishes a session on another thread; gives its time, and what `partial` took meanwhile and
/// the most memory seen, in milliseconds and bytes.
fn finish_watched(rate: u32, samples: &[f32], options: &Options) -> (f64, f64, Option<u64>) {
    let session = start(rate, options);
    for part in samples.chunks(rate as usize / 10) {
        feed(session, part, options);
    }
    let address = session as usize;
    let finishing = std::thread::spawn(move || {
        let started = Instant::now();
        unsafe { neptype_voice_string_destroy(neptype_voice_session_finish(address as *mut c_void)) };
        started.elapsed().as_secs_f64() * 1000.0
    });
    let (mut partial, mut most) = (0.0f64, memory());
    while !finishing.is_finished() {
        let started = Instant::now();
        unsafe { neptype_voice_string_destroy(neptype_voice_session_partial(session)) };
        partial = partial.max(started.elapsed().as_secs_f64() * 1000.0);
        most = most.max(memory());
    }
    let time = finishing.join().unwrap_or(f64::NAN);
    unsafe { neptype_voice_session_destroy(session) };
    (time, partial, most.max(memory()))
}

fn main() {
    let (mut model, mut runtime, mut files) = (None, None, vec![]);
    let mut options = Options { chunk_ms: 100, ..Options::default() };
    let mut arguments = std::env::args().skip(1);
    let number = |value: String| value.parse::<u32>().unwrap_or_else(|_| stop("an option needs a number"));
    while let Some(argument) = arguments.next() {
        let mut value = || arguments.next().unwrap_or_else(|| stop("an option has no value"));
        match argument.as_str() {
            "--model" => model = Some(value()),
            "--runtime" => runtime = Some(value()),
            "--chunk-ms" => options.chunk_ms = number(value()) as usize,
            "--rate" => options.rate = Some(number(value())),
            "--pcm-rate" => options.pcm_rate = Some(number(value())),
            "--continuous" => options.continuous = true,
            "--samples" => options.samples = true,
            "--no-text" => options.no_text = true,
            "--cancel" => options.cancel = true,
            "--measure" => options.measure = true,
            "--format" => options.integers = value() == "i16",
            "--streaming" => options.streaming = true,
            _ => files.push(argument),
        }
    }
    let text = |value: String| CString::new(value).unwrap_or_else(|_| stop("a path holds a NUL"));
    let before = if options.measure { memory() } else { None };
    let started = Instant::now();
    unsafe {
        if let Some(path) = runtime {
            if neptype_voice_set_runtime_library(text(path).as_ptr()) != 0 {
                stop(&last_error());
            }
        }
        let model = text(model.unwrap_or_else(|| stop("--model is needed")));
        if neptype_voice_load_path(model.as_ptr()) != 0 {
            stop(&last_error());
        }
    }
    if options.samples {
        for file in files {
            let (rate, samples) = recording(&file, &options);
            let session = start(rate, &options);
            for part in samples.chunks((rate as usize * options.chunk_ms / 1000).max(1)) {
                feed(session, part, &options);
            }
            let prepared = unsafe { session_prepared_audio(session) }.unwrap_or_default();
            unsafe { neptype_voice_session_destroy(session) };
            let mut bytes = (prepared.len() as u32).to_le_bytes().to_vec();
            bytes.extend(prepared.iter().flat_map(|sample| sample.to_le_bytes()));
            std::io::stdout().write_all(&bytes).unwrap_or_else(|_| stop("standard output is closed"));
        }
        return;
    }
    let load_ms = started.elapsed().as_secs_f64() * 1000.0;
    if options.measure {
        // The first run is the one a person waits for, so it is not left out.
        let file = files.first().unwrap_or_else(|| stop("--measure needs a recording"));
        let (rate, samples) = recording(file, &options);
        let cores = std::thread::available_parallelism().map_or(1, |n| n.get());
        let (_, partial, most) = finish_watched(rate, &samples, &options);
        let mut threads = json!({});
        let used = cores.min(4);
        for count in (1..=used).filter(|count| [1, 2, used].contains(count)) {
            set_threads_for_measurement(count as i32);
            let mut times: Vec<f64> = (0..5).map(|_| transcribe(rate, &samples, &options)["finish_ms"].as_f64().unwrap_or(f64::NAN)).collect();
            times.sort_by(f64::total_cmp);
            threads[count.to_string()] = json!({"median_ms": times[2], "slowest_ms": times[4]});
        }
        println!("{}", json!({
            "audio_ms": samples.len() as u64 * 1000 / rate as u64, "load_ms": load_ms, "threads_used": used,
            "finish_ms": threads, "slowest_partial_ms": partial,
            "extra_memory": before.zip(most).map(|(before, most)| most.saturating_sub(before)),
        }));
        return;
    }
    println!("{}", json!({
        "model": unsafe { CStr::from_ptr(neptype_voice_model_id()) }.to_string_lossy(),
        "load_ms": load_ms,
    }));
    for file in files {
        let (rate, samples) = recording(&file, &options);
        let mut result =
            if options.continuous { dictate(rate, &samples, &options) } else { transcribe(rate, &samples, &options) };
        result["file"] = json!(std::path::Path::new(&file).file_name().map(|name| name.to_string_lossy()));
        if options.no_text {
            result["text"] = json!(null);
        }
        println!("{result}");
    }
}
