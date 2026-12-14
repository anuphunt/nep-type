use crate::packed::{self, Packed, Section};
use serde::Deserialize;
use std::{
    collections::{HashMap, HashSet},
    sync::OnceLock,
};

/// The dictionary pack container. It is embedded unless the build has `external-pack`:
/// Android maps the container from the app's install-time asset pack ([`load_pack`]) and
/// Apple builds map the one copy shipped in the app bundle ([`load_pack_file`]), so it is
/// not repeated in every executable that links the engine.
#[cfg(not(feature = "external-pack"))]
pub static PACK: &[u8] = include_bytes!("../data/neptype.pack");
#[cfg(feature = "external-pack")]
static LOADED: OnceLock<&'static [u8]> = OnceLock::new();
/// The pack container's bytes. With `external-pack` this panics until the pack has been
/// loaded.
pub fn pack() -> &'static [u8] {
    #[cfg(not(feature = "external-pack"))]
    return PACK;
    #[cfg(feature = "external-pack")]
    return LOADED.get().copied().expect("Dictionary pack not loaded");
}
fn packed() -> &'static Packed {
    packed::packed_from_static(pack())
}
/// Whether `data` is a valid container carrying the identity named by the embedded
/// manifest. The fingerprint is a hash of the sources written into the container's
/// identity bytes; the file itself is covered by the APK or app bundle signature, so the
/// chunks are not rehashed on every keyboard start.
pub fn pack_matches_manifest(data: &[u8]) -> bool {
    #[derive(Deserialize)]
    struct Identity {
        bytes: usize,
        id: String,
    }
    let Ok(expected) = serde_json::from_str::<Identity>(MANIFEST) else { return false };
    let Some(header) = packed::header(data) else { return false };
    let id: String = header.identity.iter().map(|b| format!("{b:02x}")).collect();
    header.raw_len == expected.bytes && id == expected.id
}
#[cfg(feature = "external-pack")]
fn keep(data: &'static [u8]) -> bool {
    pack_matches_manifest(data) && LOADED.set(data).is_ok()
}
/// Maps the pack from `length` bytes at `offset` in the open file `fd` (an uncompressed
/// APK asset) and keeps it for the life of the process. The mapping is read-only and
/// paged in on demand, like the embedded copy. Returns whether the pack is ready.
#[cfg(feature = "external-pack")]
pub fn load_pack(fd: i32, offset: u64, length: usize) -> bool {
    LOADED.get().is_some() || crate::mapped::map(fd, offset, length, keep).is_some() || LOADED.get().is_some()
}
/// Maps the pack from the file at `path` (Apple builds: the copy in the app bundle) and
/// keeps it for the life of the process. Fails with a readable reason when the file is
/// missing, or is not the pack this library was built for.
#[cfg(feature = "external-pack")]
pub fn load_pack_file(path: &std::path::Path) -> Result<(), String> {
    if LOADED.get().is_some() {
        return Ok(());
    }
    match crate::mapped::map_file(path, "dictionary pack", keep) {
        Ok(_) => Ok(()),
        Err(_) if LOADED.get().is_some() => Ok(()),
        Err(e) => Err(e),
    }
}
pub const MANIFEST: &str = include_str!("../data/manifest.json");
/// Word forms from Nepali Wikipedia with how often each appears, sorted by UTF-8 bytes.
/// Built by scripts/build-trusted-wordlist.py; see data/sources/WIKIPEDIA-NE-ATTRIBUTION.txt.
pub static TRUSTED: &str = include_str!("../data/trusted-words.tsv");
/// Common English words (SCOWL sizes 10-35), sorted; built by scripts/build-english-common.py.
pub static ENGLISH_COMMON: &str = include_str!("../data/english-common-words.txt");
/// Apps, brands, technology and other everyday English words the common list lacks, sorted.
pub static ENGLISH_EVERYDAY: &str = include_str!("../data/english-everyday-words.txt");
/// Common English words that are also everyday Nepali words (din, man, her), sorted.
pub static ENGLISH_OR_NEPALI: &str = include_str!("../data/english-or-nepali-words.txt");
/// English words as written in Nepali (स्कुल for school), from CMUdict pronunciations;
/// built by scripts/build-english-nepali.py.
pub static ENGLISH_NEPALI: &str = include_str!("../data/english-nepali.tsv");
pub fn english_nepali(key: &str) -> Option<&'static str> {
    static WORDS: OnceLock<HashMap<&'static str, &'static str>> = OnceLock::new();
    WORDS
        .get_or_init(|| ENGLISH_NEPALI.lines().filter(|l| !l.starts_with('#')).filter_map(|l| l.split_once('\t')).collect())
        .get(key)
        .copied()
}
/// Hindi and other non-Nepali words that are never suggested; written by
/// scripts/build-trusted-wordlist.py. NepType works only with Nepali.
pub static NON_NEPALI: &str = include_str!("../data/non-nepali-words.txt");
/// Whether `word` is a Hindi (or other non-Nepali) word that must not be suggested. A
/// single syllable such as भी or था is a letter combination people practise, so it is
/// not blocked; only longer words are.
pub fn non_nepali(word: &str) -> bool {
    use unicode_segmentation::UnicodeSegmentation;
    static WORDS: OnceLock<HashSet<&'static str>> = OnceLock::new();
    WORDS.get_or_init(|| NON_NEPALI.lines().filter(|l| !l.starts_with('#') && !l.is_empty()).collect()).contains(word)
        && word.graphemes(true).count() > 1
}
/// Evaluation only (`--features holdout`): words listed one per line in the file named by
/// NEPTYPE_HOLDOUT_WORDS are treated as absent from the bundled dictionary. The inventory
/// was built from all Aksharantar splits, so it holds the benchmark's test words; hiding
/// them shows what the engine does for words it has never seen. Never built into an app.
#[cfg(feature = "holdout")]
pub fn held_out(word: &str) -> bool {
    static WORDS: OnceLock<HashSet<String>> = OnceLock::new();
    WORDS
        .get_or_init(|| {
            std::env::var("NEPTYPE_HOLDOUT_WORDS")
                .ok()
                .map(|path| std::fs::read_to_string(path).expect("Readable holdout word list"))
                .unwrap_or_default()
                .lines()
                .map(|l| l.trim().to_string())
                .filter(|l| !l.is_empty())
                .collect()
        })
        .contains(word)
}
#[cfg(not(feature = "holdout"))]
#[inline(always)]
pub fn held_out(_word: &str) -> bool {
    false
}
#[derive(Deserialize)]
struct CommonPreferences {
    spellings: HashMap<String, Vec<String>>,
}
#[derive(Deserialize)]
struct Meta {
    lexicon: HashMap<String, Vec<String>>,
    common: HashSet<String>,
}
pub struct Dictionaries {
    pub lexicon: HashMap<String, Vec<String>>,
    pub common: HashSet<String>,
    /// Reviewed spellings, sorted. Many everyday words exist only here and not in the pool.
    reviewed: Vec<String>,
    english: &'static [u8],
    pool: &'static [u8],
    aliases: Section,
    aksh: Section,
}
impl Dictionaries {
    pub fn shared() -> &'static Self {
        static DATA: OnceLock<Dictionaries> = OnceLock::new();
        DATA.get_or_init(|| {
            let pack = packed();
            let mut at = 40;
            let mut part = || {
                let start = at + 4;
                let len = pack.u32at(at);
                at = start + len;
                Section::new(pack, start, len)
            };
            let meta_section = part();
            let mut meta: Meta = match meta_section.raw_slice() {
                Some(bytes) => serde_json::from_slice(bytes).expect("Canonical dictionary metadata"),
                None => serde_json::from_slice(&meta_section.to_vec()).expect("Canonical dictionary metadata"),
            };
            let english_section = part();
            let english: &'static [u8] = english_section.raw_slice().unwrap_or_else(|| leaked(english_section.to_vec()));
            // The pool is hammered by prefix search on every unknown word; keep
            // it resident, zero-copy when it ships verbatim.
            let pool_section = part();
            let pool: &'static [u8] = pool_section.raw_slice().unwrap_or_else(|| leaked(pool_section.to_vec()));
            let aliases = part();
            let aksh = part();
            // Keep the product's established common spellings without loading
            // either retired bulk index. This small, versioned preference set
            // is independent of the unchanged source pack and its audit IDs.
            let preferences: CommonPreferences = serde_json::from_str(include_str!(
                "../data/common-spelling-preferences.json"
            )).expect("Common spelling preferences");
            for values in meta.lexicon.values_mut() {
                values.retain(|v| !held_out(v));
            }
            meta.lexicon.extend(preferences.spellings);
            // NepType works only with Nepali: drop Hindi spellings from every entry.
            for values in meta.lexicon.values_mut() {
                values.retain(|v| !non_nepali(v));
            }
            meta.lexicon.retain(|_, values| !values.is_empty());
            let mut reviewed: Vec<String> = meta.lexicon.values().flatten().cloned().collect();
            reviewed.sort();
            reviewed.dedup();
            Self {
                reviewed,
                lexicon: meta.lexicon,
                common: meta.common,
                english,
                pool,
                aliases,
                aksh,
            }
        })
    }
    pub fn id(&self) -> String {
        packed().identity_hex()
    }
    pub fn known(&self, key: &str) -> bool {
        let mut low = 0;
        let mut high = self.english.len();
        let data = self.english;
        while low < high {
            let mid = (low + high) / 2;
            let mut start = mid;
            while start > low && data[start - 1] != b'\n' {
                start -= 1;
            }
            let mut end = start;
            while end < data.len() && data[end] != b'\n' {
                end += 1;
            }
            match data[start..end].cmp(key.as_bytes()) {
                std::cmp::Ordering::Equal => return true,
                std::cmp::Ordering::Less => low = end + 1,
                _ => high = start,
            }
        }
        false
    }
    /// The trusted list's body: every line after the header.
    fn trusted_body() -> &'static [u8] {
        let data = TRUSTED.as_bytes();
        let start = if data.first() == Some(&b'#') {
            data.iter().position(|b| *b == b'\n').map_or(data.len(), |i| i + 1)
        } else {
            0
        };
        &data[start..]
    }
    /// The first trusted line whose word is not before `target`, as (word, count).
    fn trusted_from(target: &[u8]) -> Option<(&'static [u8], u32)> {
        let data = Self::trusted_body();
        let line_at = |mut at: usize| {
            while at > 0 && data[at - 1] != b'\n' {
                at -= 1;
            }
            let end = data[at..].iter().position(|b| *b == b'\n').map_or(data.len(), |i| at + i);
            (at, end)
        };
        let (mut low, mut high) = (0, data.len());
        // Find the first line whose word is >= target.
        while low < high {
            let (start, end) = line_at((low + high) / 2);
            let word = data[start..end].split(|b| *b == b'\t').next().unwrap_or(&[]);
            if word < target {
                low = end + 1;
            } else {
                high = start;
            }
        }
        if low >= data.len() {
            return None;
        }
        let (start, end) = line_at(low);
        let mut parts = data[start..end].split(|b| *b == b'\t');
        let word = parts.next()?;
        let count = std::str::from_utf8(parts.next()?).ok()?.parse().ok()?;
        Some((word, count))
    }
    /// Whether `key` is a common English word, as opposed to a rare word, a name or a
    /// Nepali-looking word that the larger English list also contains.
    pub fn english_common(&self, key: &str) -> bool {
        static WORDS: OnceLock<Vec<&'static str>> = OnceLock::new();
        let words = WORDS.get_or_init(|| ENGLISH_COMMON.lines().filter(|l| !l.starts_with('#')).collect());
        words.binary_search(&key).is_ok()
    }
    /// Whether Nepali + EN keeps `key` in Roman letters whatever words are around it: a common
    /// English word, app, brand or technology word that is not also an everyday Nepali word.
    /// One- and two-letter inputs are letters and syllables, so the context decides those.
    pub fn stays_english(&self, key: &str) -> bool {
        static EVERYDAY: OnceLock<Vec<&'static str>> = OnceLock::new();
        let everyday = EVERYDAY.get_or_init(|| ENGLISH_EVERYDAY.lines().filter(|l| !l.starts_with('#')).collect());
        key.len() > 2 && (everyday.binary_search(&key).is_ok() || (self.english_common(key) && !self.either_language(key)))
    }
    /// Whether `key` is both a common English word and an everyday Nepali word (man, pet, her).
    pub fn either_language(&self, key: &str) -> bool {
        static EITHER: OnceLock<Vec<&'static str>> = OnceLock::new();
        EITHER.get_or_init(|| ENGLISH_OR_NEPALI.lines().filter(|l| !l.starts_with('#')).collect()).binary_search(&key).is_ok()
    }
    /// How often `word` appears in the trusted list; 0 when it is not there.
    pub fn frequency(&self, word: &str) -> u32 {
        Self::trusted_from(word.as_bytes()).filter(|(w, _)| *w == word.as_bytes()).map_or(0, |(_, c)| c)
    }
    /// Whether any trusted word starts with `prefix`.
    pub fn trusted_starts(&self, prefix: &str) -> bool {
        Self::trusted_from(prefix.as_bytes()).is_some_and(|(w, _)| w.starts_with(prefix.as_bytes()))
    }
    fn spelling(&self, id: usize) -> String {
        spelling_in(self.pool, id)
    }
    /// The first inventory spelling that is not before `target` in byte order.
    fn spelling_from(&self, target: &[u8]) -> Option<Vec<u8>> {
        let pool = self.pool;
        let count = slice_u32(pool, 0);
        let blocks = slice_u32(pool, 4);
        let base = 8 + blocks * 4;
        let first = |block: usize| {
            let mut at = base + slice_u32(pool, 8 + block * 4);
            slice_varint(pool, &mut at);
            let len = slice_varint(pool, &mut at);
            pool[at..at + len].to_vec()
        };
        let (mut low, mut high) = (0, blocks);
        while low < high {
            let mid = (low + high) / 2;
            if first(mid).as_slice() <= target { low = mid + 1 } else { high = mid }
        }
        if low == 0 {
            return (blocks > 0).then(|| first(0));
        }
        let block = low - 1;
        let mut at = base + slice_u32(pool, 8 + block * 4);
        let mut value = Vec::new();
        for _ in 0..(count - block * 32).min(32) {
            let prefix = slice_varint(pool, &mut at);
            let len = slice_varint(pool, &mut at);
            value.truncate(prefix);
            value.extend_from_slice(&pool[at..at + len]);
            at += len;
            if value.as_slice() >= target {
                return Some(value);
            }
        }
        (low < blocks).then(|| first(low))
    }
    /// Whether `word` is a spelling in the inventory.
    pub fn spelled(&self, word: &str) -> bool {
        self.reviewed.binary_search_by(|w| w.as_str().cmp(word)).is_ok()
            || (!held_out(word) && self.spelling_from(word.as_bytes()).is_some_and(|found| found == word.as_bytes()))
    }
    /// Whether any inventory spelling starts with `prefix`.
    pub fn spelling_starts(&self, prefix: &str) -> bool {
        let at = self.reviewed.partition_point(|w| w.as_str() < prefix);
        self.reviewed.get(at).is_some_and(|w| w.starts_with(prefix)) || self.spelling_from(prefix.as_bytes()).is_some_and(|found| found.starts_with(prefix.as_bytes()))
    }
    fn lookup(&self, key: &str, data: Section) -> Vec<String> {
        if key.is_empty() || !key.bytes().all(|b| b.is_ascii_lowercase()) {
            return vec![];
        }
        let count = data.u32at(0);
        let base = 4 + count * 4;
        let block_key = |i: usize| {
            let mut p = base + data.u32at(4 + i * 4);
            assert_eq!(data.varint(&mut p), 0);
            let len = data.varint(&mut p);
            data.bytes(p, len)
        };
        let mut low = 0;
        let mut high = count;
        while low < high {
            let mid = (low + high) / 2;
            if block_key(mid).as_slice() <= key.as_bytes() {
                low = mid + 1
            } else {
                high = mid
            }
        }
        if low == 0 {
            return vec![];
        }
        let block = low - 1;
        let start = base + data.u32at(4 + block * 4);
        let end = if block + 1 < count {
            base + data.u32at(8 + block * 4)
        } else {
            data.len()
        };
        // Read the one block once; decoding it from the slice avoids a chunk-cache
        // lock and allocation for every varint and key byte.
        let rows = data.bytes(start, end - start);
        let mut p = 0;
        let mut word = Vec::new();
        while p < rows.len() {
            let prefix = slice_varint(&rows, &mut p);
            let len = slice_varint(&rows, &mut p);
            word.truncate(prefix);
            word.extend_from_slice(&rows[p..p + len]);
            p += len;
            let n = slice_varint(&rows, &mut p);
            let mut ids = Vec::with_capacity(n);
            for _ in 0..n {
                ids.push(slice_varint(&rows, &mut p));
            }
            match word.as_slice().cmp(key.as_bytes()) {
                std::cmp::Ordering::Equal => {
                    return ids.into_iter().map(|id| self.spelling(id)).collect()
                }
                std::cmp::Ordering::Greater => return vec![],
                _ => {}
            }
        }
        vec![]
    }
    pub fn aliases(&self, key: &str) -> Vec<String> {
        // Compatibility method for the former external-alias API.
        self.typos(key)
    }
    pub fn typos(&self, key: &str) -> Vec<String> {
        let mut values = self.lookup(key, self.aliases);
        values.retain(|v| !non_nepali(v) && !held_out(v));
        values
    }
    pub fn aksh(&self, key: &str) -> Vec<String> {
        // Compatibility method; no Aksharantar dictionary remains in the pack.
        self.intentional(key)
    }
    pub fn intentional(&self, key: &str) -> Vec<String> {
        let mut values = self.lookup(key, self.aksh);
        values.retain(|v| !non_nepali(v) && !held_out(v));
        values
    }
    /// Stream the embedded rows for exhaustive source verification without
    /// materializing the 29 million Roman keys in memory.
    pub fn visit_rows(&self, typos: bool, mut visit: impl FnMut(&str, &[String])) {
        let data = if typos { self.aliases } else { self.aksh };
        // Streaming verification reads every row, so decompress the section and
        // the spelling pool once instead of inflating chunks per field.
        let bytes = data.to_vec();
        let spelling = |id: usize| spelling_in(self.pool, id);
        let blocks = slice_u32(&bytes, 0);
        let mut at = 4 + blocks * 4;
        let mut key = Vec::new();
        while at < bytes.len() {
            let prefix = slice_varint(&bytes, &mut at);
            let len = slice_varint(&bytes, &mut at);
            key.truncate(prefix);
            key.extend_from_slice(&bytes[at..at + len]);
            at += len;
            let count = slice_varint(&bytes, &mut at);
            let values: Vec<String> = (0..count).map(|_| spelling(slice_varint(&bytes, &mut at))).collect();
            visit(std::str::from_utf8(&key).unwrap(), &values);
        }
    }
}

fn slice_u32(data: &[u8], at: usize) -> usize {
    u32::from_le_bytes(data[at..at + 4].try_into().unwrap()) as usize
}

fn leaked(bytes: Vec<u8>) -> &'static [u8] {
    Box::leak(bytes.into_boxed_slice())
}

fn slice_varint(data: &[u8], at: &mut usize) -> usize {
    let (mut value, mut shift) = (0, 0);
    loop {
        let byte = data[*at];
        *at += 1;
        value |= ((byte & 127) as usize) << shift;
        if byte < 128 {
            return value;
        }
        shift += 7;
        assert!(shift < usize::BITS as usize, "Oversized dictionary integer");
    }
}

/// Decode one spelling from an already-decompressed pool.
fn spelling_in(pool: &[u8], id: usize) -> String {
    let count = slice_u32(pool, 0);
    assert!(id < count);
    let blocks = slice_u32(pool, 4);
    let base = 8 + blocks * 4;
    let mut at = base + slice_u32(pool, 8 + (id / 32) * 4);
    let mut value = Vec::new();
    for _ in 0..=id % 32 {
        let prefix = slice_varint(pool, &mut at);
        let len = slice_varint(pool, &mut at);
        value.truncate(prefix);
        value.extend_from_slice(&pool[at..at + len]);
        at += len;
    }
    String::from_utf8(value).expect("UTF-8 dictionary spelling")
}
