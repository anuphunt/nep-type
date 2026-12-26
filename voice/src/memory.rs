//! Buffers that held a voice leave nothing of it in memory that is given back.

/// Writes zeros even where nothing reads them again.
pub fn erase(samples: &mut [f32]) {
    samples.fill(0.0);
    std::hint::black_box(samples);
}

/// Makes room for `more` samples. Growing by itself, a vector would leave its old copy behind.
pub fn reserve(samples: &mut Vec<f32>, more: usize) {
    let needed = samples.len() + more;
    if needed > samples.capacity() {
        let mut larger = Vec::with_capacity(needed.max(samples.capacity() * 2));
        larger.extend_from_slice(samples);
        erase(samples);
        *samples = larger;
    }
}

/// Removes the first samples; the place the rest moved away from is zeroed.
pub fn drop_front(samples: &mut Vec<f32>, count: usize) {
    samples.copy_within(count.., 0);
    shorten(samples, samples.len() - count);
}

/// Keeps the first `length` samples and zeroes the others.
pub fn shorten(samples: &mut Vec<f32>, length: usize) {
    if length < samples.len() {
        erase(&mut samples[length..]);
        samples.truncate(length);
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn nothing_is_left_behind_the_end() {
        let mut samples: Vec<f32> = (1..=100).map(|n| n as f32).collect();
        drop_front(&mut samples, 30);
        assert_eq!((samples.len(), samples[0], samples[69]), (70, 31.0, 100.0));
        shorten(&mut samples, 50);
        shorten(&mut samples, 60);
        assert_eq!((samples.len(), samples[49]), (50, 80.0));
        // All 100 were written above.
        let written = unsafe { std::slice::from_raw_parts(samples.as_ptr(), 100) };
        assert!(written[50..].iter().all(|sample| *sample == 0.0));
        let before = samples.clone();
        reserve(&mut samples, 1000);
        assert!(samples.capacity() >= 1050);
        assert_eq!(samples, before);
    }
}
