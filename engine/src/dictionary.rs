use serde::Deserialize;
use std::{
    collections::{HashMap, HashSet},
    sync::OnceLock,
};

/// The dictionary pack, embedded in every build except Android's (`external-pack`), which
/// maps the same file from the app's install-time asset pack; see [`load_pack`].
#[cfg(not(feature = "external-pack"))]
pub static PACK: &[u8] = include_bytes!("../data/neptype.pack");
#[cfg(feature = "external-pack")]
static LOADED: OnceLock<&'static [u8]> = OnceLock::new();
/// The pack's bytes. With `external-pack` this panics until [`load_pack`] has succeeded.
pub fn pack() -> &'static [u8] {
    #[cfg(not(feature = "external-pack"))]
    return PACK;
    #[cfg(feature = "external-pack")]
    return LOADED.get().copied().expect("Dictionary pack not loaded");
}
/// Whether `data` is exactly the pack named by the embedded manifest: its size, schema
/// marker and fingerprint. The fingerprint is a hash of the pack's sources, written into
/// bytes 8..40; the file itself is covered by the APK signature, so the whole pack is not
/// rehashed on every keyboard start.
pub fn pack_matches_manifest(data: &[u8]) -> bool {
    #[derive(Deserialize)]
    struct Identity {
        bytes: usize,
        id: String,
    }
    let Ok(expected) = serde_json::from_str::<Identity>(MANIFEST) else { return false };
    let id: String = data.get(8..40).unwrap_or_default().iter().map(|b| format!("{b:02x}")).collect();
    data.len() == expected.bytes && data.starts_with(b"NEPTYPE3") && id == expected.id
}
/// Maps the pack from `length` bytes at `offset` in the open file `fd` (an uncompressed
/// APK asset) and keeps it for the life of the process. The mapping is read-only and
/// paged in on demand, like the embedded copy. Returns whether the pack is ready.
#[cfg(feature = "external-pack")]
pub fn load_pack(fd: i32, offset: u64, length: usize) -> bool {
    use std::ffi::c_void;
    extern "C" {
        fn mmap(addr: *mut c_void, len: usize, prot: i32, flags: i32, fd: i32, offset: i64) -> *mut c_void;
        fn munmap(addr: *mut c_void, len: usize) -> i32;
    }
    const PROT_READ: i32 = 1;
    const MAP_PRIVATE: i32 = 2;
    // A multiple of every Android page size (4, 16 and 64 KiB).
    const ALIGN: u64 = 64 * 1024;
    if LOADED.get().is_some() {
        return true;
    }
    let start = offset - offset % ALIGN;
    let skip = (offset - start) as usize;
    let Some(span) = length.checked_add(skip) else { return false };
    let Ok(file_offset) = i64::try_from(start) else { return false };
    // SAFETY: a fresh private read-only mapping; it is never unmapped once accepted.
    let base = unsafe { mmap(std::ptr::null_mut(), span, PROT_READ, MAP_PRIVATE, fd, file_offset) };
    if base.is_null() || base as isize == -1 {
        return false;
    }
    let data: &'static [u8] = unsafe { std::slice::from_raw_parts(base.cast::<u8>().add(skip), length) };
    if !pack_matches_manifest(data) || LOADED.set(data).is_err() {
        unsafe { munmap(base, span) };
        return LOADED.get().is_some();
    }
    true
}
pub const MANIFEST: &str = include_str!("../data/manifest.json");
/// Word forms from Nepali Wikipedia with how often each appears, sorted by UTF-8 bytes.
/// Built by scripts/build-trusted-wordlist.py; see data/sources/WIKIPEDIA-NE-ATTRIBUTION.txt.
pub static TRUSTED: &str = include_str!("../data/trusted-words.tsv");
/// Common English words (SCOWL sizes 10-35), sorted; built by scripts/build-english-common.py.
pub static ENGLISH_COMMON: &str = include_str!("../data/english-common-words.txt");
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
    aliases: &'static [u8],
    aksh: &'static [u8],
}
fn u32at(data: &[u8], at: usize) -> usize {
    u32::from_le_bytes(data[at..at + 4].try_into().unwrap()) as usize
}
fn varint(data: &[u8], at: &mut usize) -> usize {
    let (mut value, mut shift) = (0, 0);
    loop {
        let b = data[*at];
        *at += 1;
        value |= ((b & 127) as usize) << shift;
        if b < 128 { return value; }
        shift += 7;
        assert!(shift < usize::BITS as usize, "Oversized dictionary integer");
    }
}
impl Dictionaries {
    pub fn shared() -> &'static Self {
        static DATA: OnceLock<Dictionaries> = OnceLock::new();
        DATA.get_or_init(|| {
            let pack = pack();
            assert_eq!(&pack[..8], b"NEPTYPE3");
            let mut at = 40;
            let mut part = || {
                let len = u32at(pack, at);
                at += 4;
                let bytes = &pack[at..at + len];
                at += len;
                bytes
            };
            let mut meta: Meta = serde_json::from_slice(part()).expect("Canonical dictionary metadata");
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
                english: part(),
                pool: part(),
                aliases: part(),
                aksh: part(),
            }
        })
    }
    pub fn id(&self) -> String {
        pack()[8..40].iter().map(|b| format!("{b:02x}")).collect()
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
    /// How often `word` appears in the trusted list; 0 when it is not there.
    pub fn frequency(&self, word: &str) -> u32 {
        Self::trusted_from(word.as_bytes()).filter(|(w, _)| *w == word.as_bytes()).map_or(0, |(_, c)| c)
    }
    /// Whether any trusted word starts with `prefix`.
    pub fn trusted_starts(&self, prefix: &str) -> bool {
        Self::trusted_from(prefix.as_bytes()).is_some_and(|(w, _)| w.starts_with(prefix.as_bytes()))
    }
    fn spelling(&self, id: usize) -> String {
        let count = u32at(self.pool, 0);
        assert!(id < count);
        let blocks = u32at(self.pool, 4);
        let base = 8 + blocks * 4;
        let mut at = base + u32at(self.pool, 8 + (id / 32) * 4);
        let mut value = Vec::new();
        for _ in 0..=id % 32 {
            let prefix = varint(self.pool, &mut at);
            let len = varint(self.pool, &mut at);
            value.truncate(prefix);
            value.extend_from_slice(&self.pool[at..at + len]);
            at += len;
        }
        String::from_utf8(value).expect("UTF-8 dictionary spelling")
    }
    /// The first inventory spelling that is not before `target` in byte order.
    fn spelling_from(&self, target: &[u8]) -> Option<Vec<u8>> {
        let pool = self.pool;
        let count = u32at(pool, 0);
        let blocks = u32at(pool, 4);
        let base = 8 + blocks * 4;
        let first = |block: usize| {
            let mut at = base + u32at(pool, 8 + block * 4);
            varint(pool, &mut at);
            let len = varint(pool, &mut at);
            &pool[at..at + len]
        };
        let (mut low, mut high) = (0, blocks);
        while low < high {
            let mid = (low + high) / 2;
            if first(mid) <= target { low = mid + 1 } else { high = mid }
        }
        if low == 0 {
            return (blocks > 0).then(|| first(0).to_vec());
        }
        let block = low - 1;
        let mut at = base + u32at(pool, 8 + block * 4);
        let mut value = Vec::new();
        for _ in 0..(count - block * 32).min(32) {
            let prefix = varint(pool, &mut at);
            let len = varint(pool, &mut at);
            value.truncate(prefix);
            value.extend_from_slice(&pool[at..at + len]);
            at += len;
            if value.as_slice() >= target {
                return Some(value);
            }
        }
        (low < blocks).then(|| first(low).to_vec())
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
    fn lookup(&self, key: &str, data: &[u8]) -> Vec<String> {
        if key.is_empty() || !key.bytes().all(|b| b.is_ascii_lowercase()) {
            return vec![];
        }
        let count = u32at(data, 0);
        let base = 4 + count * 4;
        let block_key = |i: usize| {
            let mut p = base + u32at(data, 4 + i * 4);
            assert_eq!(varint(data, &mut p), 0);
            let len = varint(data, &mut p);
            &data[p..p + len]
        };
        let mut low = 0;
        let mut high = count;
        while low < high {
            let mid = (low + high) / 2;
            if block_key(mid) <= key.as_bytes() {
                low = mid + 1
            } else {
                high = mid
            }
        }
        if low == 0 {
            return vec![];
        }
        let block = low - 1;
        let mut at = base + u32at(data, 4 + block * 4);
        let end = if block + 1 < count {
            base + u32at(data, 8 + block * 4)
        } else {
            data.len()
        };
        let mut word = Vec::new();
        while at < end {
            let prefix = varint(data, &mut at);
            let len = varint(data, &mut at);
            word.truncate(prefix);
            word.extend_from_slice(&data[at..at + len]);
            at += len;
            let n = varint(data, &mut at);
            let mut ids = Vec::with_capacity(n);
            for _ in 0..n {
                ids.push(varint(data, &mut at));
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
        let blocks = u32at(data, 0);
        let mut at = 4 + blocks * 4;
        let mut key = Vec::new();
        while at < data.len() {
            let prefix = varint(data, &mut at);
            let len = varint(data, &mut at);
            key.truncate(prefix);
            key.extend_from_slice(&data[at..at + len]);
            at += len;
            let count = varint(data, &mut at);
            let values: Vec<String> = (0..count)
                .map(|_| self.spelling(varint(data, &mut at)))
                .collect();
            visit(std::str::from_utf8(&key).unwrap(), &values);
        }
    }
}
