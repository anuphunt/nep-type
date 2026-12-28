//! The voice gate: decides which part of a session's 16 kHz audio is speech.
//! The speech runtime invents words from near-silence, so it only ever gets what this keeps.
use crate::memory::{drop_front, erase, shorten};

/// 20 ms at 16 kHz.
pub const FRAME: usize = 320;
pub const FRAME_MS: u32 = 20;
/// A speech frame is this far above the background, in dB.
const ABOVE_FLOOR: f32 = 10.0;
/// ... and never quieter than this, in dBFS.
const QUIETEST_SPEECH: f32 = -50.0;
/// The same for a session that has too little speech above that: a soft voice or a microphone
/// with little gain. Only for those, because the quiet sounds around louder speech cost words.
const QUIETEST_SOFT_SPEECH: f32 = -60.0;
/// Until 3 s have been heard the background is not taken to be louder than this, so audio
/// that starts in the middle of a word is still heard. After that a loud room is known.
const LOUDEST_FLOOR: f32 = -40.0;
/// The background is the quietest frame of the last 3 s of sound.
const FLOOR_FRAMES: usize = 150;
/// 2 ms of exact zeros in a frame: a microphone that is starting or dropped out. That is no
/// background, and one such frame would make any room noise after it look like speech.
const NO_SOUND: usize = 32;
/// In dBFS. Below this a frame is no background either: a starting microphone can also give
/// the last bit of a 16-bit sample or a constant offset. A quiet room is louder.
const QUIETEST_FLOOR: f32 = -75.0;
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

/// Where the speech is among the kept audio, for one lowest level of speech.
#[derive(Default)]
struct Speech {
    /// Speech or not, the newest frame in bit 0.
    window: u32,
    /// 300 ms before the first speech, once there is any.
    start: Option<usize>,
    /// End of the last speech.
    end: usize,
    frames: usize,
    quiet_frames: usize,
}

impl Speech {
    /// Takes whether the newest frame, which ends at `kept`, is speech.
    fn frame(&mut self, speech: bool, kept: usize) {
        self.window = (self.window << 1 | speech as u32) & ((1 << WINDOW) - 1);
        let talking = self.window.count_ones() as usize >= NEEDED;
        if self.start.is_none() {
            if talking {
                self.start = Some(kept.saturating_sub((MARGIN + WINDOW) * FRAME));
                self.frames = self.window.count_ones() as usize;
                self.end = kept;
            }
        } else if talking && speech {
            self.frames += 1;
            self.end = kept;
            self.quiet_frames = 0;
        } else {
            self.quiet_frames += 1;
        }
    }

    fn is_enough(&self) -> bool {
        self.frames >= MINIMUM_SPEECH
    }
}

#[derive(Default)]
pub struct Gate {
    /// Samples not yet a whole frame.
    partial: Vec<f32>,
    /// Audio from 300 ms before the first speech on, or the last frames while waiting.
    kept: Vec<f32>,
    /// Levels of the last frames that were sound all through.
    levels: std::collections::VecDeque<f32>,
    speech: Speech,
    /// The same with QUIETEST_SOFT_SPEECH.
    soft: Speech,
}

fn level(frame: &[f32]) -> f32 {
    let mean = frame.iter().sum::<f32>() / frame.len() as f32;
    // Without the mean, so a microphone's constant offset is not taken for sound.
    let power = frame.iter().map(|s| (s - mean) * (s - mean)).sum::<f32>() / frame.len() as f32;
    10.0 * power.max(1e-12).log10()
}

fn has_no_sound(frame: &[f32]) -> bool {
    let mut zeros = 0;
    frame.iter().any(|sample| {
        zeros = if *sample == 0.0 { zeros + 1 } else { 0 };
        zeros == NO_SOUND
    })
}

impl Gate {
    /// Room for this much audio from the start, so that no copy is left behind by growing.
    /// The system gives the memory as it is filled.
    pub fn with_room(seconds: usize) -> Self {
        Self { partial: Vec::with_capacity(FRAME), kept: Vec::with_capacity((seconds + 1) * 16000), ..Self::default() }
    }

    pub fn push(&mut self, mut samples: &[f32]) {
        while !samples.is_empty() {
            let (next, rest) = samples.split_at((FRAME - self.partial.len()).min(samples.len()));
            self.partial.extend_from_slice(next);
            samples = rest;
            if self.partial.len() == FRAME {
                let mut frame = std::mem::take(&mut self.partial);
                self.frame(&frame);
                shorten(&mut frame, 0);
                self.partial = frame;
            }
        }
    }

    fn frame(&mut self, frame: &[f32]) {
        let loudness = level(frame);
        if !has_no_sound(frame) && loudness >= QUIETEST_FLOOR {
            if self.levels.len() == FLOOR_FRAMES {
                self.levels.pop_front();
            }
            self.levels.push_back(loudness);
        }
        let most = if self.levels.len() < FLOOR_FRAMES { LOUDEST_FLOOR } else { 0.0 };
        let floor = self.levels.iter().copied().fold(most, f32::min);
        let clear = loudness >= floor + ABOVE_FLOOR;
        self.kept.extend_from_slice(frame);
        self.speech.frame(clear && loudness >= QUIETEST_SPEECH, self.kept.len());
        self.soft.frame(clear && loudness >= QUIETEST_SOFT_SPEECH, self.kept.len());
        // All speech is soft speech too, so this one starts first.
        if self.soft.start.is_none() {
            // Enough for the 300 ms before the first of the 8 frames that may start speech.
            let keep = (MARGIN + WINDOW - 1) * FRAME;
            let extra = self.kept.len().saturating_sub(keep);
            drop_front(&mut self.kept, extra);
        }
    }

    /// The speech that counts: soft speech only when there is enough of it and not of the other.
    fn found(&self) -> &Speech {
        if !self.speech.is_enough() && self.soft.is_enough() { &self.soft } else { &self.speech }
    }

    pub fn heard(&self) -> Heard {
        let found = self.found();
        match (found.start, found.quiet_frames >= PAUSE) {
            (None, _) => Heard::Waiting,
            (_, false) => Heard::Speech,
            (_, true) => Heard::Pause,
        }
    }

    pub fn speech_ms(&self) -> u32 {
        self.found().frames as u32 * FRAME_MS
    }

    /// The audio to transcribe, or None when there was too little speech.
    pub fn finish(&mut self) -> Option<Vec<f32>> {
        if !self.partial.is_empty() {
            let padding = vec![0.0; FRAME - self.partial.len()];
            self.push(&padding);
        }
        let mut kept = std::mem::take(&mut self.kept);
        let found = self.found();
        let Some(start) = found.start.filter(|_| found.is_enough()) else {
            erase(&mut kept);
            return None;
        };
        let end = (found.end + MARGIN * FRAME).min(kept.len());
        shorten(&mut kept, end);
        drop_front(&mut kept, start);
        Some(kept)
    }

    pub fn erase(&mut self) {
        erase(&mut self.partial);
        erase(&mut self.kept);
        *self = Self::default();
    }
}
