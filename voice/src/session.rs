//! One utterance: audio in, state out, one transcript at the end. Everything is in memory.
use crate::{
    gate::Gate,
    resample::Resampler,
    runtime::{Api, Failed},
};
use std::sync::Mutex;

pub const RATE: u32 = 16000;
/// The longest utterance, in seconds of audio.
const LIMIT_SECONDS: u32 = 120;
/// Feed state when the limit is reached.
const LIMIT_REACHED: i32 = 3;

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Status {
    Ok,
    NoSpeech,
    Limit,
    Cancelled,
    Error,
}

impl Status {
    pub fn name(self) -> &'static str {
        match self {
            Self::Ok => "ok",
            Self::NoSpeech => "no_speech",
            Self::Limit => "limit",
            Self::Cancelled => "cancelled",
            Self::Error => "error",
        }
    }
}

#[derive(Clone, PartialEq, Eq, Debug)]
pub struct Outcome {
    pub status: Status,
    pub text: String,
    pub audio_ms: u64,
    pub speech_ms: u32,
}

#[derive(PartialEq, Eq)]
enum Phase {
    Open,
    /// finish took the audio; the runtime may be working on it.
    Finishing,
    Done(Outcome),
    Cancelled,
}

struct Inner {
    phase: Phase,
    gate: Gate,
    resampler: Option<Resampler>,
    /// Reused for each chunk's 16 kHz samples.
    converted: Vec<f32>,
    received: u64,
    state: i32,
}

/// How the gated audio is given to the runtime.
#[derive(Clone, Copy, PartialEq, Eq, Default)]
pub enum Path {
    #[default]
    Whole,
    /// Measured by the accuracy check, not used by the C interface.
    Streaming,
}

pub struct Session {
    rate: u32,
    api: Api,
    path: Path,
    inner: Mutex<Inner>,
    /// Held by the one call of finish that transcribes.
    finishing: Mutex<()>,
}

/// The session no longer takes audio.
#[derive(Debug, PartialEq, Eq)]
pub struct Ended;

fn erase(samples: &mut [f32]) {
    samples.fill(0.0);
    // The zeros are written even though nothing reads them again.
    std::hint::black_box(samples);
}

impl Session {
    /// None for a sample rate the library does not take.
    pub fn new(rate: u32, api: Api, path: Path) -> Option<Self> {
        let resampler = match rate {
            RATE => None,
            44100 | 48000 => Some(Resampler::new(rate, RATE)),
            _ => return None,
        };
        let inner = Inner { phase: Phase::Open, gate: Gate::with_room(LIMIT_SECONDS as usize), resampler, converted: vec![], received: 0, state: 0 };
        Some(Self { rate, api, path, inner: Mutex::new(inner), finishing: Mutex::new(()) })
    }

    fn inner(&self) -> std::sync::MutexGuard<'_, Inner> {
        self.inner.lock().unwrap_or_else(|poisoned| poisoned.into_inner())
    }

    /// Takes a chunk and returns the state after it.
    pub fn feed(&self, samples: impl ExactSizeIterator<Item = f32>) -> Result<i32, Ended> {
        let mut inner = self.inner();
        if inner.phase != Phase::Open {
            return Err(Ended);
        }
        let limit = LIMIT_SECONDS as u64 * self.rate as u64;
        let room = (limit - inner.received) as usize;
        let taken = samples.len().min(room);
        inner.received += taken as u64;
        let mut chunk: Vec<f32> =
            samples.take(taken).map(|s| if s.is_finite() { s.clamp(-1.0, 1.0) } else { 0.0 }).collect();
        let Inner { gate, resampler, converted, .. } = &mut *inner;
        match resampler {
            Some(resampler) => {
                resampler.push(&chunk, converted);
                gate.push(converted);
                erase(converted);
                converted.clear();
            }
            None => gate.push(&chunk),
        }
        erase(&mut chunk);
        inner.state = if inner.received == limit { LIMIT_REACHED } else { inner.gate.heard() as i32 };
        Ok(inner.state)
    }

    pub fn state(&self) -> (i32, u64) {
        let inner = self.inner();
        (inner.state, self.milliseconds(inner.received))
    }

    fn milliseconds(&self, samples: u64) -> u64 {
        samples * 1000 / self.rate as u64
    }

    /// Transcribes what was fed, holding `runtime` meanwhile. A second call gives the same
    /// result.
    pub fn finish(&self, runtime: &Mutex<()>) -> Outcome {
        let _one = self.finishing.lock().unwrap_or_else(|poisoned| poisoned.into_inner());
        let mut inner = self.inner();
        let audio_ms = self.milliseconds(inner.received);
        match &inner.phase {
            Phase::Done(outcome) => return outcome.clone(),
            Phase::Cancelled => return Self::cancelled(audio_ms),
            Phase::Open | Phase::Finishing => {}
        }
        let (audio, speech_ms) = inner.take_audio();
        inner.phase = Phase::Finishing;
        let limited = inner.state == LIMIT_REACHED;
        // Cancel, partial and feed answer while the runtime works.
        drop(inner);

        let text = audio.map(|mut audio| {
            let _calls = runtime.lock().unwrap_or_else(|poisoned| poisoned.into_inner());
            let text = match self.path {
                // Cancelled while waiting for its turn.
                _ if self.inner().phase == Phase::Cancelled => Ok(String::new()),
                Path::Whole => self.api.transcribe(&audio),
                Path::Streaming => self.api.transcribe_streaming(&audio),
            };
            erase(&mut audio);
            text
        });
        let (status, text) = match text {
            Some(Err(Failed)) => (Status::Error, String::new()),
            Some(Ok(text)) if !text.is_empty() => (if limited { Status::Limit } else { Status::Ok }, text),
            _ => (Status::NoSpeech, String::new()),
        };
        let mut inner = self.inner();
        if inner.phase == Phase::Cancelled {
            return Self::cancelled(audio_ms);
        }
        let outcome = Outcome { status, text, audio_ms, speech_ms };
        inner.phase = Phase::Done(outcome.clone());
        outcome
    }

    fn cancelled(audio_ms: u64) -> Outcome {
        Outcome { status: Status::Cancelled, text: String::new(), audio_ms, speech_ms: 0 }
    }

    /// Ends the session and returns the audio the runtime would have been given.
    pub fn prepared(&self) -> Option<Vec<f32>> {
        let mut inner = self.inner();
        let audio = inner.take_audio().0;
        inner.phase = Phase::Cancelled;
        audio
    }

    /// Discards the audio and any text. Never waits for the runtime. A result that finish
    /// already gave stays.
    pub fn cancel(&self) {
        let mut inner = self.inner();
        if matches!(inner.phase, Phase::Done(_)) {
            return;
        }
        inner.phase = Phase::Cancelled;
        inner.gate.erase();
        erase(&mut inner.converted);
        inner.resampler = None;
    }
}

impl Inner {
    /// The rest of the audio through the gate: what to transcribe and the speech in it.
    fn take_audio(&mut self) -> (Option<Vec<f32>>, u32) {
        if let Some(resampler) = &mut self.resampler {
            resampler.finish(&mut self.converted);
            self.gate.push(&self.converted);
            erase(&mut self.converted);
        }
        let audio = self.gate.finish();
        let speech_ms = self.gate.speech_ms();
        self.gate.erase();
        (audio, speech_ms)
    }
}

impl Drop for Session {
    fn drop(&mut self) {
        self.cancel();
        if let Phase::Done(outcome) = &mut self.inner().phase {
            let mut text = std::mem::take(&mut outcome.text).into_bytes();
            text.fill(0);
            std::hint::black_box(&text);
        }
    }
}
