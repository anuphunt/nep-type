//! Train engine/data/translit.model (see src/translit.rs) from Roman-Nepali word pairs.
//!
//!     cargo run --release --example translit_train -- train.tsv model.out [valid.tsv] [min3] [min4]
//!
//! `train.tsv` holds "roman<TAB>nepali" lines: the *training* split of the dictionary's
//! source pairs only. The optional `valid.tsv` (the validation split) is only scored, to
//! report how often the model alone gets an unseen word right.
//!
//! 1. Pairs are aligned into units of 1-2 Roman letters and 0-2 Nepali characters by
//!    expectation-maximisation over every possible chain (many-to-many alignment).
//! 2. Each pair's best chain is counted as 1- to 4-unit sequences.
//! 3. Sequence scores use Kneser-Ney counts with absolute discounting and interpolation;
//!    3- and 4-unit sequences seen fewer than `min3` and `min4` times (2 and 2, a 17.6 MB
//!    file) are dropped to keep the file small.
use neptype_engine::translit::{self, Model, BOS, EOS, MAX_NEPALI, MAX_ROMAN};
use std::{
    collections::HashMap,
    hash::{BuildHasherDefault, Hasher},
};

#[derive(Default)]
struct Mix(u64);
impl Hasher for Mix {
    fn finish(&self) -> u64 {
        self.0
    }
    fn write(&mut self, bytes: &[u8]) {
        for b in bytes {
            self.0 = (self.0 ^ *b as u64).wrapping_mul(0x100000001b3);
        }
    }
    fn write_u64(&mut self, v: u64) {
        let x = (v ^ (v >> 31)).wrapping_mul(0x9e3779b97f4a7c15);
        self.0 = x ^ (x >> 29);
    }
}
type Map<V> = HashMap<u64, V, BuildHasherDefault<Mix>>;

struct Pair {
    roman: Vec<u8>,
    nepali: Vec<u16>,
}

fn unit_key(roman: &[u8], nepali: &[u16]) -> u64 {
    let mut key = (roman.len() as u64) << 48 | (nepali.len() as u64) << 52;
    for (i, b) in roman.iter().enumerate() {
        key |= (*b as u64) << (8 * i);
    }
    for (i, c) in nepali.iter().enumerate() {
        key |= (*c as u64) << (16 + 16 * i);
    }
    key
}
fn unit_text(key: u64) -> (String, String) {
    let (r, n) = ((key >> 48 & 15) as usize, (key >> 52 & 15) as usize);
    let roman: String = (0..r).map(|i| (key >> (8 * i)) as u8 as char).collect();
    let nepali: String = (0..n).map(|i| char::from_u32((key >> (16 + 16 * i)) as u16 as u32).unwrap()).collect();
    (roman, nepali)
}

fn read(path: &str) -> Vec<Pair> {
    std::fs::read_to_string(path)
        .expect("Readable pair file")
        .lines()
        .filter_map(|line| {
            let mut parts = line.split('\t');
            let (roman, nepali) = (parts.next()?.to_lowercase(), parts.next()?);
            let chars: Vec<char> = nepali.chars().collect();
            let fits = !roman.is_empty()
                && roman.len() <= 40
                && roman.bytes().all(|b| b.is_ascii_lowercase())
                && !chars.is_empty()
                && chars.len() <= MAX_NEPALI * roman.len()
                && chars.iter().all(|c| ('\u{0900}'..='\u{097f}').contains(c) || *c == '\u{200c}' || *c == '\u{200d}');
            fits.then(|| Pair { roman: roman.into_bytes(), nepali: chars.into_iter().map(|c| c as u16).collect() })
        })
        .collect()
}

/// One pass of expectation: how much of each unit every pair's chains use.
fn expect(pairs: &[Pair], prob: Option<&Map<f64>>) -> Map<f64> {
    let threads = std::thread::available_parallelism().map_or(4, |n| n.get());
    let chunk = pairs.len().div_ceil(threads).max(1);
    let parts: Vec<Map<f64>> = std::thread::scope(|scope| {
        let handles: Vec<_> = pairs
            .chunks(chunk)
            .map(|part| {
                scope.spawn(move || {
                    let mut counts: Map<f64> = Map::default();
                    let (mut alpha, mut beta) = (Vec::new(), Vec::new());
                    for pair in part {
                        let (n, m) = (pair.roman.len(), pair.nepali.len());
                        let at = |i: usize, j: usize| i * (m + 1) + j;
                        let p = |i: usize, a: usize, j: usize, b: usize| {
                            let key = unit_key(&pair.roman[i..i + a], &pair.nepali[j..j + b]);
                            prob.map_or(1.0, |t| t.get(&key).copied().unwrap_or(0.0))
                        };
                        alpha.clear();
                        alpha.resize((n + 1) * (m + 1), 0.0f64);
                        beta.clear();
                        beta.resize((n + 1) * (m + 1), 0.0f64);
                        alpha[0] = 1.0;
                        for i in 0..n {
                            for j in 0..=m {
                                let here = alpha[at(i, j)];
                                if here == 0.0 {
                                    continue;
                                }
                                for a in 1..=MAX_ROMAN.min(n - i) {
                                    for b in 0..=MAX_NEPALI.min(m - j) {
                                        alpha[at(i + a, j + b)] += here * p(i, a, j, b);
                                    }
                                }
                            }
                        }
                        let total = alpha[at(n, m)];
                        if total <= 0.0 || !total.is_finite() {
                            continue;
                        }
                        beta[at(n, m)] = 1.0;
                        for i in (0..n).rev() {
                            for j in (0..=m).rev() {
                                let mut sum = 0.0;
                                for a in 1..=MAX_ROMAN.min(n - i) {
                                    for b in 0..=MAX_NEPALI.min(m - j) {
                                        let after = beta[at(i + a, j + b)];
                                        if after > 0.0 {
                                            sum += p(i, a, j, b) * after;
                                        }
                                    }
                                }
                                beta[at(i, j)] = sum;
                            }
                        }
                        for i in 0..n {
                            for j in 0..=m {
                                let here = alpha[at(i, j)];
                                if here == 0.0 {
                                    continue;
                                }
                                for a in 1..=MAX_ROMAN.min(n - i) {
                                    for b in 0..=MAX_NEPALI.min(m - j) {
                                        let after = beta[at(i + a, j + b)];
                                        if after > 0.0 {
                                            let weight = here * p(i, a, j, b) * after / total;
                                            if weight > 1e-9 {
                                                *counts.entry(unit_key(&pair.roman[i..i + a], &pair.nepali[j..j + b])).or_insert(0.0) += weight;
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                    counts
                })
            })
            .collect();
        handles.into_iter().map(|h| h.join().unwrap()).collect()
    });
    let mut counts: Map<f64> = Map::default();
    for part in parts {
        for (key, value) in part {
            *counts.entry(key).or_insert(0.0) += value;
        }
    }
    let total: f64 = counts.values().sum();
    counts.retain(|_, v| {
        *v /= total;
        *v > 1e-10
    });
    counts
}

/// The single most likely chain of units for a pair.
fn best_chain(pair: &Pair, prob: &Map<f64>) -> Option<Vec<u64>> {
    let (n, m) = (pair.roman.len(), pair.nepali.len());
    let at = |i: usize, j: usize| i * (m + 1) + j;
    let mut best = vec![f64::NEG_INFINITY; (n + 1) * (m + 1)];
    let mut from = vec![(0u8, 0u8); (n + 1) * (m + 1)];
    best[0] = 0.0;
    for i in 0..n {
        for j in 0..=m {
            let here = best[at(i, j)];
            if here == f64::NEG_INFINITY {
                continue;
            }
            for a in 1..=MAX_ROMAN.min(n - i) {
                for b in 0..=MAX_NEPALI.min(m - j) {
                    if let Some(p) = prob.get(&unit_key(&pair.roman[i..i + a], &pair.nepali[j..j + b])) {
                        let score = here + p.ln();
                        if score > best[at(i + a, j + b)] {
                            best[at(i + a, j + b)] = score;
                            from[at(i + a, j + b)] = (a as u8, b as u8);
                        }
                    }
                }
            }
        }
    }
    if best[at(n, m)] == f64::NEG_INFINITY {
        return None;
    }
    let (mut i, mut j) = (n, m);
    let mut chain = Vec::new();
    while i > 0 {
        let (a, b) = from[at(i, j)];
        let (a, b) = (a as usize, b as usize);
        chain.push(unit_key(&pair.roman[i - a..i], &pair.nepali[j - b..j]));
        i -= a;
        j -= b;
    }
    chain.reverse();
    Some(chain)
}

type Grams<V> = HashMap<u128, V>;
fn pack(gram: &[u16]) -> u128 {
    gram.iter().fold(0u128, |key, id| key << 16 | *id as u128)
}
fn unpack(key: u128, n: usize) -> Vec<u16> {
    (0..n).map(|i| (key >> (16 * (n - 1 - i))) as u16).collect()
}

fn main() {
    let args: Vec<String> = std::env::args().collect();
    let (train, out) = (&args[1], &args[2]);
    let valid = args.get(3).filter(|s| *s != "-");
    let min3: u32 = args.get(4).and_then(|s| s.parse().ok()).unwrap_or(2);
    let min4: u32 = args.get(5).and_then(|s| s.parse().ok()).unwrap_or(2);
    const DISCOUNT: f64 = 0.75;
    const MIN_UNIT: u32 = 5;

    let pairs = read(train);
    eprintln!("{} training pairs", pairs.len());
    let mut prob = expect(&pairs, None);
    for round in 1..=7 {
        prob = expect(&pairs, Some(&prob));
        eprintln!("alignment round {round}: {} units", prob.len());
    }

    // Best chains, then unit ids for units used often enough.
    let chains: Vec<Vec<u64>> = pairs.iter().filter_map(|pair| best_chain(pair, &prob)).collect();
    let mut used: Map<u32> = Map::default();
    for chain in &chains {
        for unit in chain {
            *used.entry(*unit).or_insert(0) += 1;
        }
    }
    let mut kept: Vec<(u64, u32)> = used.into_iter().filter(|(_, count)| *count >= MIN_UNIT).collect();
    kept.sort_by(|a, b| b.1.cmp(&a.1).then(a.0.cmp(&b.0)));
    let ids: Map<u16> = kept.iter().enumerate().map(|(i, (key, _))| (*key, i as u16 + 2)).collect();
    let units: Vec<(String, String)> = kept.iter().map(|(key, _)| unit_text(*key)).collect();
    eprintln!("{} aligned pairs, {} units kept", chains.len(), units.len());
    for (key, count) in kept.iter().take(40) {
        let (r, n) = unit_text(*key);
        eprint!("{r}:{n}:{count}  ");
    }
    eprintln!();

    // Count sequences of 1 to `order` units, padded with the word start. ORDER (4 to 7)
    // sets how many units a sequence holds; sequences of five or more use MIN_LONG.
    let order: usize = std::env::var("ORDER").ok().and_then(|v| v.parse().ok()).unwrap_or(4).clamp(2, 7);
    let min_long: u32 = std::env::var("MIN_LONG").ok().and_then(|v| v.parse().ok()).unwrap_or(min4);
    let mut counts: Vec<Grams<u32>> = vec![Grams::default(); order];
    for chain in &chains {
        let Some(mut sequence) = chain.iter().map(|unit| ids.get(unit).copied()).collect::<Option<Vec<u16>>>() else { continue };
        sequence.push(EOS);
        let mut padded = vec![BOS; order - 1];
        padded.extend(sequence);
        for end in order - 1..padded.len() {
            for n in 1..=order {
                *counts[n - 1].entry(pack(&padded[end + 1 - n..=end])).or_insert(0) += 1;
            }
        }
    }

    // Kneser-Ney counts: below the longest sequences, a sequence counts once for each
    // different unit seen before it, so a unit common only after one neighbour is not
    // taken for a common unit. Sequences at the word start keep their plain counts.
    let raw = counts.clone();
    {
        for n in (1..order).rev() {
            let mut continuation: Grams<u32> = Grams::default();
            for key in raw[n].keys() {
                let mask = (1u128 << (16 * n)) - 1;
                *continuation.entry(key & mask).or_insert(0) += 1;
            }
            for (key, count) in counts[n - 1].iter_mut() {
                let first = (key >> (16 * (n - 1))) as u16;
                if first != BOS {
                    *count = continuation.get(key).copied().unwrap_or(1);
                }
            }
        }
    }

    // Probabilities, lowest order first.
    let minimum: Vec<u32> = (1..=order).map(|n| match n { 1 | 2 => 1, 3 => min3, 4 => min4, _ => min_long }).collect();
    let mut p: Vec<Grams<f64>> = vec![Grams::default(); order];
    let mut bow: Vec<Grams<f64>> = vec![Grams::default(); order]; // bow[n-1]: contexts of n units
    let total: f64 = counts[0].values().map(|c| *c as f64).sum();
    for (key, count) in &counts[0] {
        p[0].insert(*key, *count as f64 / total);
    }
    let lower = |p: &[Grams<f64>], bow: &[Grams<f64>], gram: &[u16]| -> f64 {
        // Probability of the last unit of `gram` given the rest, from the orders built so far.
        let mut weight = 1.0;
        for start in 0..gram.len() {
            let n = gram.len() - start;
            if let Some(value) = p[n - 1].get(&pack(&gram[start..])) {
                return weight * value;
            }
            if n > 1 {
                weight *= bow[n - 2].get(&pack(&gram[start..gram.len() - 1])).copied().unwrap_or(1.0);
            }
        }
        weight * 1e-9
    };
    for n in 2..=order {
        let mut context_total: Grams<f64> = Grams::default();
        let mut context_kept: Grams<f64> = Grams::default();
        for (key, count) in &counts[n - 1] {
            let context = key >> 16;
            *context_total.entry(context).or_insert(0.0) += *count as f64;
            if raw[n - 1][key] >= minimum[n - 1] {
                *context_kept.entry(context).or_insert(0.0) += *count as f64 - DISCOUNT;
            }
        }
        for (context, kept) in &context_kept {
            bow[n - 2].insert(*context, (1.0 - kept / context_total[context]).max(1e-6));
        }
        let mut level: Grams<f64> = Grams::default();
        for (key, count) in &counts[n - 1] {
            if raw[n - 1][key] < minimum[n - 1] {
                continue;
            }
            let gram = unpack(*key, n);
            let context = key >> 16;
            let value = (*count as f64 - DISCOUNT) / context_total[&context] + bow[n - 2][&context] * lower(&p, &bow, &gram[1..]);
            level.insert(*key, value);
        }
        p[n - 1] = level;
    }
    let mut grams: HashMap<Vec<u16>, (Option<f64>, Option<f64>)> = HashMap::new();
    for n in 1..=order {
        for (key, value) in &p[n - 1] {
            grams.entry(unpack(*key, n)).or_default().0 = Some(value.ln());
        }
        if n < order {
            for (key, value) in &bow[n - 1] {
                grams.entry(unpack(*key, n)).or_default().1 = Some(value.ln());
            }
        }
    }
    let data = translit::build(order, &units, &grams);
    eprintln!("{} sequences kept, model is {} bytes", grams.len(), data.len());
    std::fs::write(out, &data).expect("Writable model path");

    for valid in valid.map(|v| v.split(',').collect::<Vec<_>>()).unwrap_or_default() {
        let model = Model::parse(&data).expect("Model round trip");
        let text = std::fs::read_to_string(valid).expect("Readable validation file");
        let (mut n, mut first, mut five) = (0, 0, 0);
        for (index, line) in text.lines().enumerate() {
            let mut parts = line.split('\t');
            let (Some(roman), Some(nepali)) = (parts.next(), parts.next()) else { continue };
            let found = model.decode(&roman.to_lowercase(), 16, 5);
            n += 1;
            let rank = found.iter().position(|(_, w)| nepali.split('|').any(|t| t == w));
            first += (rank == Some(0)) as usize;
            five += rank.is_some() as usize;
            if index % 140 == 0 && std::env::var("QUIET").is_err() {
                eprintln!("  {roman} -> {:?} (wanted {nepali})", found.iter().take(3).map(|(_, w)| w.as_str()).collect::<Vec<_>>());
            }
        }
        eprintln!("{valid}: {n} words, model alone first {:.1}%, top five {:.1}%", 100.0 * first as f64 / n as f64, 100.0 * five as f64 / n as f64);
    }
}
