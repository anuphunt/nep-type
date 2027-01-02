//! A small statistical model of how Roman letters are written in Nepali, for words no
//! list holds.
//!
//! A word pair is read as a chain of small units, each one or two Roman letters with
//! zero to two Nepali characters ("kh" with ख, "a" with nothing, "n" with ं). The model
//! holds how likely each unit is after the three before it, learned from the training
//! split of the dictionary's Roman-Nepali pairs (engine/examples/translit_train.rs; the
//! validation and test splits are never read). `decode` lists the most likely Nepali
//! spellings of a Roman word and `score` says how likely one given spelling is.
use std::{collections::HashMap, sync::OnceLock};

/// The model. It is embedded unless the build has `external-model` (Apple builds), which
/// maps the one copy shipped in the app bundle; see [`load_model_file`].
#[cfg(not(feature = "external-model"))]
pub static MODEL: &[u8] = include_bytes!("../data/translit.model");
#[cfg(feature = "external-model")]
static LOADED: OnceLock<&'static [u8]> = OnceLock::new();
/// The model's bytes. With `external-model` this panics until the model has been loaded.
pub fn model() -> &'static [u8] {
    #[cfg(not(feature = "external-model"))]
    return MODEL;
    #[cfg(feature = "external-model")]
    return LOADED.get().copied().expect("Transliteration model not loaded");
}
/// Whether `data` is exactly the data/translit.model this library was built from: its
/// marker, size and SHA-256 (recorded by build.rs).
#[cfg(feature = "external-model")]
pub fn model_matches_build(data: &[u8]) -> bool {
    use sha2::{Digest, Sha256};
    let expected: usize = env!("NEPTYPE_MODEL_BYTES").parse().unwrap();
    data.len() == expected
        && data.starts_with(MAGIC)
        && Sha256::digest(data).iter().map(|b| format!("{b:02x}")).collect::<String>() == env!("NEPTYPE_MODEL_SHA256")
}
/// Maps the model from the file at `path` and keeps it for the life of the process.
#[cfg(feature = "external-model")]
pub fn load_model_file(path: &std::path::Path) -> Result<(), String> {
    if LOADED.get().is_some() {
        return Ok(());
    }
    let keep = |data: &'static [u8]| model_matches_build(data) && LOADED.set(data).is_ok();
    match crate::mapped::map_file(path, "transliteration model", keep) {
        Ok(_) => Ok(()),
        Err(_) if LOADED.get().is_some() => Ok(()),
        Err(e) => Err(e),
    }
}
const MAGIC: &[u8; 8] = b"NTXLIT1\0";
pub const BOS: u16 = 0;
pub const EOS: u16 = 1;
/// Units longer than this many Roman letters or Nepali characters are not used.
pub const MAX_ROMAN: usize = 2;
pub const MAX_NEPALI: usize = 2;
/// Scores are natural-log probabilities in steps of 1/256.
pub const SCALE: f64 = 256.0;
const NO_VALUE: i16 = i16::MIN;
/// The score of a unit the model has never seen in any context.
const UNSEEN: i32 = -(20.0 * SCALE) as i32;
/// The longest context a model file may use (its own order may be shorter).
const CONTEXT: usize = 6;

pub fn gram_hash(gram: &[u16]) -> u64 {
    hash_end(gram.iter().fold(hash_start(gram.len()), hash_step))
}
fn hash_start(len: usize) -> u64 {
    0xcbf29ce484222325 ^ len as u64
}
fn hash_step(h: u64, id: &u16) -> u64 {
    let h = (h ^ *id as u64).wrapping_mul(0x100000001b3);
    h ^ (h >> 29)
}
fn hash_end(h: u64) -> u64 {
    h.wrapping_mul(0x9e3779b97f4a7c15)
}

/// Serialise a model: the units, then an open-addressing table of n-gram scores.
/// `grams` maps a unit chain to (score of its last unit after the others, back-off
/// weight when the chain is the context), either of which may be absent.
pub fn build(order: usize, units: &[(String, String)], grams: &HashMap<Vec<u16>, (Option<f64>, Option<f64>)>) -> Vec<u8> {
    let quantise = |v: Option<f64>| v.map_or(NO_VALUE, |v| (v * SCALE).round().clamp(-32000.0, 32000.0) as i16);
    let mut out = MAGIC.to_vec();
    out.extend((order as u32).to_le_bytes());
    out.extend((units.len() as u32).to_le_bytes());
    for (roman, nepali) in units {
        out.push(roman.len() as u8);
        out.extend(roman.as_bytes());
        out.push(nepali.len() as u8);
        out.extend(nepali.as_bytes());
    }
    let size = grams.len() * 20 / 17 + 1;
    let mut table = vec![0u8; size * 8];
    for (gram, (p, bow)) in grams {
        let h = gram_hash(gram);
        let fingerprint = ((h >> 32) as u32) | 1;
        let mut at = (h % size as u64) as usize;
        while u32::from_le_bytes(table[at * 8..at * 8 + 4].try_into().unwrap()) != 0 {
            at = (at + 1) % size;
        }
        table[at * 8..at * 8 + 4].copy_from_slice(&fingerprint.to_le_bytes());
        table[at * 8 + 4..at * 8 + 6].copy_from_slice(&quantise(*p).to_le_bytes());
        table[at * 8 + 6..at * 8 + 8].copy_from_slice(&quantise(*bow).to_le_bytes());
    }
    out.extend((size as u32).to_le_bytes());
    out.extend(table);
    out
}

pub struct Model<'a> {
    order: usize,
    /// The Nepali side of each unit; ids 0 and 1 are the word start and end.
    nepali: Vec<&'a str>,
    /// Units by their Roman letters.
    by_roman: HashMap<&'a [u8], Vec<u16>>,
    table: &'a [u8],
    slots: usize,
}

#[derive(Clone)]
struct Path {
    score: i32,
    context: [u16; CONTEXT],
    out: String,
}

/// What every unit after one context shares, for each number of units left out of it.
struct Before {
    /// What backing off from each longer context costs in total so far.
    penalties: [i32; CONTEXT + 2],
    /// The hash of a chain of the context and one more unit, up to that unit. None when the
    /// model has no chain that starts with the context, so no unit after it needs looking up.
    chains: [Option<u64>; CONTEXT + 1],
}

impl<'a> Model<'a> {
    pub fn parse(data: &'a [u8]) -> Option<Self> {
        if data.len() < 20 || &data[..8] != MAGIC {
            return None;
        }
        let u32at = |at: usize| u32::from_le_bytes(data[at..at + 4].try_into().unwrap()) as usize;
        let (order, count) = (u32at(8), u32at(12));
        let mut at = 16;
        let mut nepali = vec!["", ""];
        let mut by_roman: HashMap<&[u8], Vec<u16>> = HashMap::new();
        for id in 0..count {
            let len = data[at] as usize;
            let roman = &data[at + 1..at + 1 + len];
            at += 1 + len;
            let len = data[at] as usize;
            nepali.push(std::str::from_utf8(&data[at + 1..at + 1 + len]).ok()?);
            at += 1 + len;
            by_roman.entry(roman).or_default().push(id as u16 + 2);
        }
        let size = u32at(at);
        let table = &data[at + 4..at + 4 + size * 8];
        Some(Self { order: order.min(CONTEXT + 1), nepali, by_roman, table, slots: size })
    }
    pub fn shared() -> Option<&'static Model<'static>> {
        static SHARED: OnceLock<Option<Model<'static>>> = OnceLock::new();
        SHARED.get_or_init(|| Model::parse(model())).as_ref()
    }
    fn lookup(&self, h: u64) -> Option<(i16, i16)> {
        let fingerprint = ((h >> 32) as u32) | 1;
        let mut at = (h % self.slots as u64) as usize;
        loop {
            let entry = &self.table[at * 8..at * 8 + 8];
            let found = u32::from_le_bytes(entry[..4].try_into().unwrap());
            if found == 0 {
                return None;
            }
            if found == fingerprint {
                return Some((i16::from_le_bytes(entry[4..6].try_into().unwrap()), i16::from_le_bytes(entry[6..8].try_into().unwrap())));
            }
            at = (at + 1) % self.slots;
        }
    }
    fn before(&self, context: &[u16; CONTEXT]) -> Before {
        let mut out = Before { penalties: [0; CONTEXT + 2], chains: [None; CONTEXT + 1] };
        for skip in (CONTEXT + 1 - self.order)..=CONTEXT {
            let units = &context[skip..];
            // The model holds the context of every chain it holds.
            let found = if units.is_empty() { Some((NO_VALUE, NO_VALUE)) } else { self.lookup(gram_hash(units)) };
            let bow = found.map_or(NO_VALUE, |(_, bow)| bow);
            out.penalties[skip + 1] = out.penalties[skip] + if bow == NO_VALUE { 0 } else { bow as i32 };
            out.chains[skip] = found.map(|_| units.iter().fold(hash_start(units.len() + 1), hash_step));
        }
        out
    }
    /// How likely `unit` is after a context, backing off to shorter contexts.
    fn unit_score(&self, before: &Before, unit: u16) -> i32 {
        for skip in (CONTEXT + 1 - self.order)..=CONTEXT {
            let Some(chain) = before.chains[skip] else { continue };
            if let Some((p, _)) = self.lookup(hash_end(hash_step(chain, &unit))).filter(|(p, _)| *p != NO_VALUE) {
                return before.penalties[skip] + p as i32;
            }
        }
        before.penalties[CONTEXT + 1] + UNSEEN
    }
    /// The most likely Nepali spellings of the lowercase Roman `word`, best first, with
    /// their scores. `allow(text, complete)` can reject a partial or finished spelling.
    pub fn decode_where(&self, word: &str, beam: usize, want: usize, allow: impl Fn(&str, bool) -> bool) -> Vec<(i32, String)> {
        let letters = word.as_bytes();
        let n = letters.len();
        if n == 0 || n > 40 || !letters.iter().all(u8::is_ascii_lowercase) {
            return vec![];
        }
        let mut beams: Vec<Vec<Path>> = vec![Vec::new(); n + 1];
        beams[0].push(Path { score: 0, context: [BOS; CONTEXT], out: String::new() });
        for i in 0..n {
            let mut paths = std::mem::take(&mut beams[i]);
            paths.sort_by(|a, b| b.score.cmp(&a.score).then_with(|| a.out.cmp(&b.out)));
            let mut seen: Vec<(&str, [u16; CONTEXT])> = Vec::new();
            let mut kept: Vec<&Path> = Vec::new();
            for path in &paths {
                if kept.len() >= beam {
                    break;
                }
                // Paths are the same state when the units the model looks back at match.
                let used = CONTEXT + 1 - self.order;
                if !seen.iter().any(|(out, context)| *out == path.out && context[used..] == path.context[used..]) {
                    seen.push((&path.out, path.context));
                    kept.push(path);
                }
            }
            // Many paths differ only before the units the model looks back at, so they share what
            // follows: each score is looked up once.
            let mut shared: Vec<(&[u16], Before, HashMap<u16, i32>)> = Vec::new();
            for path in kept {
                let context = &path.context[CONTEXT + 1 - self.order..];
                let at = shared.iter().position(|(seen, _, _)| *seen == context).unwrap_or_else(|| {
                    shared.push((context, self.before(&path.context), HashMap::new()));
                    shared.len() - 1
                });
                let (_, before, scores) = &mut shared[at];
                for size in 1..=MAX_ROMAN.min(n - i) {
                    let Some(units) = self.by_roman.get(&letters[i..i + size]) else { continue };
                    for &unit in units {
                        let piece = self.nepali[unit as usize];
                        let mut out = String::with_capacity(path.out.len() + piece.len());
                        out.push_str(&path.out);
                        out.push_str(piece);
                        if !allow(&out, false) {
                            continue;
                        }
                        let mut context = path.context;
                        context.rotate_left(1);
                        context[CONTEXT - 1] = unit;
                        let score = *scores.entry(unit).or_insert_with(|| self.unit_score(before, unit));
                        beams[i + size].push(Path { score: path.score + score, context, out });
                    }
                }
            }
        }
        let mut finished: Vec<(i32, String)> = Vec::new();
        for path in std::mem::take(&mut beams[n]) {
            if path.out.is_empty() || !allow(&path.out, true) {
                continue;
            }
            let score = path.score + self.unit_score(&self.before(&path.context), EOS);
            match finished.iter_mut().find(|(_, out)| *out == path.out) {
                Some(entry) => entry.0 = entry.0.max(score),
                None => finished.push((score, path.out)),
            }
        }
        finished.sort_by(|a, b| b.0.cmp(&a.0).then_with(|| a.1.cmp(&b.1)));
        finished.truncate(want);
        finished
    }
    pub fn decode(&self, word: &str, beam: usize, want: usize) -> Vec<(i32, String)> {
        self.decode_where(word, beam, want, |_, _| true)
    }
    /// How likely `word` is to be written as `target`; None when no chain of units gives it.
    pub fn score(&self, word: &str, target: &str) -> Option<i32> {
        self.decode_where(word, 8, 1, |text, complete| if complete { text == target } else { target.starts_with(text) }).first().map(|(score, _)| *score)
    }
}
