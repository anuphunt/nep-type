//! The voice gate: decides which part of a session's 16 kHz audio is speech.
//! The speech runtime invents words from near-silence, so it only ever gets what this keeps.

/// 20 ms at 16 kHz.
pub const FRAME: usize = 320;
pub const FRAME_MS: u32 = 20;
/// A speech frame is this far above the background, in dB.
const ABOVE_FLOOR: f32 = 10.0;
/// ... and never quieter than this, in dBFS.
const QUIETEST_SPEECH: f32 = -50.0;
/// Until 3 s have been heard the background is not taken to be louder than this, so audio
/// that starts in the middle of a word is still heard. After that a loud room is known.
const LOUDEST_FLOOR: f32 = -40.0;
/// The background is the quietest frame of the last 3 s.
const FLOOR_FRAMES: usize = 150;
/// Speech is 5 speech frames in any 8, about 100 ms.
const WINDOW: usize = 8;
const NEEDED: usize = 5;
/// 300 ms kept before the start and after the end of speech.
const MARGIN: usize = 15;
/// 2.0 s without speech ends a phrase.
const PAUSE: usize = 100;
/// 300 ms of speech frames, below which there is nothing to transcribe.
const MINIMUM_SPEECH: usize = 15;

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Heard {
    Waiting = 0,
    Speech = 1,
    Pause = 2,
}

#[derive(Default)]
pub struct Gate {
    /// Samples not yet a whole frame.
    partial: Vec<f32>,
    /// Audio from 300 ms before the first speech on, or the last frames while waiting.
    kept: Vec<f32>,
    levels: std::collections::VecDeque<f32>,
    /// Speech or not, the newest frame in bit 0.
    window: u32,
    started: bool,
    speech_frames: usize,
    quiet_frames: usize,
    /// End of the last speech in `kept`.
    speech_end: usize,
}

fn level(frame: &[f32]) -> f32 {
    let mean = frame.iter().sum::<f32>() / frame.len() as f32;
    // Without the mean, so a microphone's constant offset is not taken for sound.
    let power = frame.iter().map(|s| (s - mean) * (s - mean)).sum::<f32>() / frame.len() as f32;
    10.0 * power.max(1e-12).log10()
}

impl Gate {
    /// Room for this much audio from the start, so that no copy is left behind by growing.
    /// The system gives the memory as it is filled.
    pub fn with_room(seconds: usize) -> Self {
        Self { kept: Vec::with_capacity((seconds + 1) * 16000), ..Self::default() }
    }

    pub fn push(&mut self, samples: &[f32]) {
        self.partial.extend_from_slice(samples);
        let whole = self.partial.len() / FRAME * FRAME;
        let mut ready = std::mem::take(&mut self.partial);
        self.partial.extend_from_slice(&ready[whole..]);
        for frame in ready[..whole].chunks_exact(FRAME) {
            self.frame(frame);
        }
        ready.fill(0.0);
    }

    fn frame(&mut self, frame: &[f32]) {
        let loudness = level(frame);
        if self.levels.len() == FLOOR_FRAMES {
            self.levels.pop_front();
        }
        self.levels.push_back(loudness);
        let most = if self.levels.len() < FLOOR_FRAMES { LOUDEST_FLOOR } else { 0.0 };
        let floor = self.levels.iter().copied().fold(most, f32::min);
        let speech = loudness >= QUIETEST_SPEECH && loudness >= floor + ABOVE_FLOOR;
        self.window = (self.window << 1 | speech as u32) & ((1 << WINDOW) - 1);
        self.kept.extend_from_slice(frame);
        let talking = self.window.count_ones() as usize >= NEEDED;
        if !self.started {
            if talking {
                self.started = true;
                self.speech_frames = self.window.count_ones() as usize;
                self.speech_end = self.kept.len();
            } else {
                // Enough for the 300 ms before the first of the 8 frames that may start speech.
                let keep = (MARGIN + WINDOW - 1) * FRAME;
                let extra = self.kept.len().saturating_sub(keep);
                self.kept[..extra].fill(0.0);
                self.kept.drain(..extra);
            }
            return;
        }
        if talking && speech {
            self.speech_frames += 1;
            self.speech_end = self.kept.len();
            self.quiet_frames = 0;
        } else {
            self.quiet_frames += 1;
        }
    }

    pub fn heard(&self) -> Heard {
        match (self.started, self.quiet_frames >= PAUSE) {
            (false, _) => Heard::Waiting,
            (true, false) => Heard::Speech,
            (true, true) => Heard::Pause,
        }
    }

    pub fn speech_ms(&self) -> u32 {
        self.speech_frames as u32 * FRAME_MS
    }

    /// The audio to transcribe, or None when there was too little speech.
    pub fn finish(&mut self) -> Option<Vec<f32>> {
        if !self.partial.is_empty() {
            let padding = vec![0.0; FRAME - self.partial.len()];
            self.push(&padding);
        }
        let mut kept = std::mem::take(&mut self.kept);
        if self.speech_frames < MINIMUM_SPEECH {
            kept.fill(0.0);
            return None;
        }
        let end = (self.speech_end + MARGIN * FRAME).min(kept.len());
        kept[end..].fill(0.0);
        kept.truncate(end);
        Some(kept)
    }

    pub fn erase(&mut self) {
        self.partial.fill(0.0);
        self.kept.fill(0.0);
        *self = Self::default();
    }
}
