//! One fixed band-limited resampler, so the text does not depend on who captured the audio.
//! A polyphase windowed sinc: every output sample is worked out from absolute positions, so
//! the chunk sizes the audio arrives in make no difference.
use crate::memory::{drop_front, erase, reserve, shorten};

/// With these the band up to 6.6 kHz passes unchanged and 8.2 kHz and above is gone.
const ZERO_CROSSINGS: f64 = 24.0;
/// The middle of the slope, as a share of the 8 kHz a 16 kHz signal can hold.
const PASSBAND: f64 = 0.925;
const KAISER_BETA: f64 = 8.0;
const LANES: usize = 8;

pub struct Resampler {
    up: usize,
    down: usize,
    /// Taps on each side of the output position.
    half: usize,
    /// `up` filters of `2 * half` taps.
    taps: Vec<f32>,
    /// Input still needed; `history[0]` is the sample at `first`.
    history: Vec<f32>,
    first: i64,
    received: i64,
    produced: i64,
}

fn gcd(a: usize, b: usize) -> usize {
    if b == 0 { a } else { gcd(b, a % b) }
}

/// Modified Bessel function of the first kind, order 0.
fn bessel(x: f64) -> f64 {
    let (mut sum, mut term, mut k) = (1.0, 1.0, 1.0);
    while term > sum * 1e-12 {
        term *= (x / (2.0 * k)).powi(2);
        sum += term;
        k += 1.0;
    }
    sum
}

impl Resampler {
    pub fn new(from: u32, to: u32) -> Self {
        let divisor = gcd(from as usize, to as usize);
        let (up, down) = (to as usize / divisor, from as usize / divisor);
        // Cutoff as a share of the input rate, and the filter's reach in input samples.
        let cutoff = 0.5 * (to as f64 / from as f64).min(1.0) * PASSBAND;
        let reach = ZERO_CROSSINGS / (2.0 * cutoff);
        let half = (reach.ceil() as usize).next_multiple_of(LANES / 2);
        let mut taps = Vec::with_capacity(up * 2 * half);
        for phase in 0..up {
            let offset = phase as f64 / up as f64;
            let filter: Vec<f64> = (0..2 * half)
                .map(|tap| {
                    let x = tap as f64 - (half as f64 - 1.0) - offset;
                    let edge = x / half as f64;
                    if edge.abs() >= 1.0 {
                        return 0.0;
                    }
                    let angle = 2.0 * std::f64::consts::PI * cutoff * x;
                    let sinc = if x == 0.0 { 1.0 } else { angle.sin() / angle };
                    sinc * bessel(KAISER_BETA * (1.0 - edge * edge).sqrt())
                })
                .collect();
            // Every phase passes a constant level unchanged.
            let sum: f64 = filter.iter().sum();
            taps.extend(filter.iter().map(|value| (value / sum) as f32));
        }
        Self { up, down, half, taps, history: vec![0.0; half], first: -(half as i64), received: 0, produced: 0 }
    }

    /// Converts `input`, appending what can be worked out so far to `output`.
    pub fn push(&mut self, input: &[f32], output: &mut Vec<f32>) {
        reserve(&mut self.history, input.len());
        self.history.extend_from_slice(input);
        self.received += input.len() as i64;
        self.run(self.received, output);
        let position = self.produced * self.down as i64 / self.up as i64;
        let unused = (position - self.half as i64 + 1 - self.first).clamp(0, self.history.len() as i64);
        drop_front(&mut self.history, unused as usize);
        self.first += unused;
    }

    /// The last samples, which need audio that never came: silence stands in for it.
    pub fn finish(&mut self, output: &mut Vec<f32>) {
        reserve(&mut self.history, self.half);
        self.history.resize(self.history.len() + self.half, 0.0);
        let end = self.received;
        let total = (end * self.up as i64 + self.down as i64 - 1) / self.down as i64;
        self.received += self.half as i64;
        self.run(self.received, output);
        let extra = (self.produced - total).max(0) as usize;
        shorten(output, output.len().saturating_sub(extra));
        erase(&mut self.history);
    }

    fn run(&mut self, available: i64, output: &mut Vec<f32>) {
        let width = 2 * self.half;
        let ready = available * self.up as i64 / self.down as i64 + 1 - self.produced;
        reserve(output, ready.max(0) as usize);
        loop {
            let at = self.produced * self.down as i64;
            let (whole, phase) = (at / self.up as i64, (at % self.up as i64) as usize);
            if whole + self.half as i64 >= available {
                return;
            }
            let start = (whole - self.half as i64 + 1 - self.first) as usize;
            let samples = &self.history[start..start + width];
            let filter = &self.taps[phase * width..][..width];
            // Fixed lanes: the compiler can use vector instructions, and every machine adds
            // in the same order.
            let mut sums = [0.0f32; LANES];
            for (a, b) in samples.chunks_exact(LANES).zip(filter.chunks_exact(LANES)) {
                for lane in 0..LANES {
                    sums[lane] += a[lane] * b[lane];
                }
            }
            output.push(sums.iter().sum());
            self.produced += 1;
        }
    }
}

impl Drop for Resampler {
    fn drop(&mut self) {
        erase(&mut self.history);
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn tone(rate: u32, hertz: f64, seconds: f64) -> Vec<f32> {
        (0..(rate as f64 * seconds) as usize)
            .map(|n| (0.5 * (2.0 * std::f64::consts::PI * hertz * n as f64 / rate as f64).sin()) as f32)
            .collect()
    }
    fn convert(input: &[f32], from: u32, chunk: usize) -> Vec<f32> {
        let mut resampler = Resampler::new(from, 16000);
        let mut output = vec![];
        for part in input.chunks(chunk) {
            resampler.push(part, &mut output);
        }
        resampler.finish(&mut output);
        output
    }
    fn level(samples: &[f32]) -> f64 {
        let middle = &samples[samples.len() / 4..samples.len() * 3 / 4];
        10.0 * (middle.iter().map(|s| (*s as f64).powi(2)).sum::<f64>() / middle.len() as f64).log10()
    }

    #[test]
    fn a_tone_keeps_its_length_level_and_frequency() {
        for rate in [44100, 48000] {
            for hertz in [100.0, 1000.0, 6500.0] {
                let output = convert(&tone(rate, hertz, 1.0), rate, 960);
                assert_eq!(output.len(), 16000);
                let expected = tone(16000, hertz, 1.0);
                let worst = output[200..15800].iter().zip(&expected[200..15800]).map(|(a, b)| (a - b).abs()).fold(0.0, f32::max);
                assert!(worst < 0.002, "{rate} Hz, {hertz} Hz tone: off by {worst}");
            }
        }
    }

    #[test]
    fn sound_above_the_new_band_does_not_fold_back() {
        for rate in [44100, 48000] {
            for hertz in [8700.0, 10000.0, 15000.0, 20000.0] {
                let output = convert(&tone(rate, hertz, 1.0), rate, 960);
                assert!(level(&output) < -70.0, "{rate} Hz, {hertz} Hz tone: {} dBFS left", level(&output));
            }
        }
    }

    /// The same filter in double precision, straight from its formula. Machines may round the last
    /// bit differently, so two of them are at most one step of a 16-bit sample apart.
    #[test]
    fn output_is_within_half_a_step_of_a_double_precision_reference() {
        for rate in [44100u32, 48000] {
            let mut seed = 1u32;
            let input: Vec<f32> = (0..rate / 5)
                .map(|_| {
                    seed = seed.wrapping_mul(1664525).wrapping_add(1013904223);
                    (seed >> 8) as f32 / (1 << 23) as f32 - 1.0
                })
                .collect();
            let cutoff = 0.5 * 16000.0 / rate as f64 * PASSBAND;
            let half = ((ZERO_CROSSINGS / (2.0 * cutoff)).ceil() as i64 + 3) / 4 * 4;
            let mut worst = 0.0f64;
            for (n, value) in convert(&input, rate, 441).iter().enumerate() {
                let at = n as i64 * rate as i64;
                let whole = at.div_euclid(16000);
                let offset = at.rem_euclid(16000) as f64 / 16000.0;
                let (mut sum, mut weights) = (0.0, 0.0);
                for k in 1 - half..=half {
                    let x = k as f64 - offset;
                    let edge = x / half as f64;
                    if edge.abs() >= 1.0 {
                        continue;
                    }
                    let angle = 2.0 * std::f64::consts::PI * cutoff * x;
                    let weight = if x == 0.0 { 1.0 } else { angle.sin() / angle } * bessel(KAISER_BETA * (1.0 - edge * edge).sqrt());
                    weights += weight;
                    sum += weight * input.get((whole + k) as usize).copied().unwrap_or(0.0) as f64;
                }
                worst = worst.max((sum / weights - *value as f64).abs());
            }
            assert!(worst < 0.5 / 32768.0, "{rate} Hz: off by {worst}");
        }
    }

    /// A vector that grows by itself at least doubles.
    #[test]
    fn output_does_not_grow_while_it_is_filled() {
        for rate in [44100, 48000] {
            let mut output = vec![];
            Resampler::new(rate, 16000).push(&tone(rate, 700.0, 1.0), &mut output);
            assert!(output.capacity() < output.len() + 100, "{} for {}", output.capacity(), output.len());
        }
    }

    #[test]
    fn chunk_sizes_make_no_difference() {
        for rate in [44100, 48000] {
            let input = tone(rate, 700.0, 0.5);
            let whole = convert(&input, rate, input.len());
            for chunk in [1, 7, 441, 4800] {
                assert_eq!(convert(&input, rate, chunk), whole);
            }
        }
    }
}
