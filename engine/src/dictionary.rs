use serde::Deserialize;
use std::{
    collections::{HashMap, HashSet},
    sync::OnceLock,
};

/// The dictionary pack. It is embedded unless the build has `external-pack`: Android maps
/// it from the app's install-time asset pack ([`load_pack`]) and Apple builds map the one
/// copy shipped in the app bundle ([`load_pack_file`]), so it is not repeated in every
/// executable that links the engine. Tests and examples (`checkout-pack`) read it from
/// this checkout for the same reason.
#[cfg(not(any(feature = "external-pack", feature = "checkout-pack")))]
static PACK: &[u8] = include_bytes!("../data/neptype.pack");
#[cfg(feature = "external-pack")]
static LOADED: OnceLock<&'static [u8]> = OnceLock::new();
/// The pack's bytes. With `external-pack` this panics until the pack has been loaded.
pub fn pack() -> &'static [u8] {
    #[cfg(not(any(feature = "external-pack", feature = "checkout-pack")))]
    return PACK;
    #[cfg(all(feature = "checkout-pack", not(feature = "external-pack")))]
    return checkout_pack();
    #[cfg(feature = "external-pack")]
    return LOADED.get().copied().expect("Dictionary pack not loaded");
}
/// The pack in the checkout this program was built from.
#[cfg(all(feature = "checkout-pack", not(feature = "external-pack")))]
fn checkout_pack() -> &'static [u8] {
    static DATA: OnceLock<&'static [u8]> = OnceLock::new();
    DATA.get_or_init(|| {
        let path = std::path::Path::new(concat!(env!("CARGO_MANIFEST_DIR"), "/data/neptype.pack"));
        #[cfg(unix)]
        let data = crate::mapped::map_file(path, "dictionary pack", pack_matches_manifest);
        #[cfg(not(unix))]
        let data = std::fs::read(path)
            .map_err(|e| format!("Cannot open the dictionary pack at {}: {e}", path.display()))
            .and_then(|d| if pack_matches_manifest(&d) { Ok(&*d.leak()) } else { Err(format!("The dictionary pack at {} does not match the manifest", path.display())) });
        data.unwrap_or_else(|e| panic!("{e}. Run python3 scripts/engine-data.py check"))
    })
}
/// Whether `data` is exactly the pack named by the embedded manifest: its size, schema
/// marker and fingerprint. The fingerprint is a hash of the pack's sources, written into
/// bytes 8..40; the file itself is covered by the APK or app bundle signature, so the
/// whole pack is not rehashed on every keyboard start.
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
#[cfg(feature = "external-pack")]
fn keep(data: &'static [u8]) -> bool {
    pack_matches_manifest(data) && LOADED.set(data).is_ok()
}
/// Maps the pack from `length` bytes at `offset` in the open file `fd` (an uncompressed
/// APK asset) and keeps it for the life of the process. The mapping is read-only and
/// paged in on demand, like the embedded copy. Returns whether the pack is ready.
#[cfg(all(feature = "external-pack", unix))]
pub fn load_pack(fd: i32, offset: u64, length: usize) -> bool {
    LOADED.get().is_some() || crate::mapped::map(fd, offset, length, keep).is_some() || LOADED.get().is_some()
}
/// Maps the pack from the file at `path` (Apple: the copy in the app bundle; Windows: the
/// copy beside the engine DLL, shared by the 32-bit and 64-bit keyboards) and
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
    /// Spellings of word forms, which decide what is typed but are not everyday words that
    /// completions put forward.
    forms: HashMap<String, Vec<String>>,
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
    /// The reviewed everyday words (common-spelling-preferences.json), sorted.
    everyday: Vec<String>,
    /// The Roman spellings that common-spelling-preferences.json sets.
    settled: HashSet<String>,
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
            let mut everyday: Vec<String> = preferences.spellings.values().flatten().filter(|w| !non_nepali(w)).cloned().collect();
            everyday.sort();
            everyday.dedup();
            let settled = preferences.forms.keys().chain(preferences.spellings.keys()).cloned().collect();
            meta.lexicon.extend(preferences.forms);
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
                everyday,
                settled,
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
    /// Where each trusted line starts, so a search never has to look for line breaks.
    fn trusted_lines() -> &'static [u32] {
        static LINES: OnceLock<Vec<u32>> = OnceLock::new();
        LINES.get_or_init(|| {
            let mut at = 0;
            let mut lines = Vec::new();
            for line in TRUSTED.split_inclusive('\n') {
                if !(at == 0 && line.starts_with('#')) {
                    lines.push(at as u32);
                }
                at += line.len();
            }
            lines.shrink_to_fit();
            lines
        })
    }
    /// The first trusted line whose word is not before `target`, as (word, count).
    fn trusted_from(target: &[u8]) -> Option<(&'static [u8], u32)> {
        let lines = Self::trusted_lines();
        let word_at = |start: u32| {
            let line = &TRUSTED.as_bytes()[start as usize..];
            &line[..line.iter().position(|b| matches!(b, b'\t' | b'\n')).unwrap_or(line.len())]
        };
        let start = *lines.get(lines.partition_point(|&start| word_at(start) < target))?;
        let line = TRUSTED[start as usize..].lines().next()?;
        let (word, rest) = line.split_once('\t')?;
        Some((word.as_bytes(), rest.split('\t').next()?.parse().ok()?))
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
    /// Whether the word for `key` is set in common-spelling-preferences.json rather than generated.
    pub fn settled(&self, key: &str) -> bool {
        self.settled.contains(key)
    }
    /// Whether any everyday word starts with `prefix`.
    pub fn everyday_starts(&self, prefix: &str) -> bool {
        self.everyday.get(self.everyday.partition_point(|w| w.as_str() < prefix)).is_some_and(|w| w.starts_with(prefix))
    }
    /// Whether `word` is in the reviewed everyday list.
    pub fn everyday(&self, word: &str) -> bool {
        self.everyday.binary_search_by(|w| w.as_str().cmp(word)).is_ok()
    }
    /// Every trusted or everyday word that starts with `prefix`, with its trusted count.
    pub fn starting_with(&self, prefix: &str) -> Vec<(&str, u32)> {
        let mut out = Vec::new();
        if let Some((first, _)) = Self::trusted_from(prefix.as_bytes()) {
            let body = TRUSTED.as_bytes();
            let at = first.as_ptr() as usize - body.as_ptr() as usize;
            for line in body[at..].split(|b| *b == b'\n').take_while(|l| l.starts_with(prefix.as_bytes())) {
                let Some((word, count)) = std::str::from_utf8(line).ok().and_then(|l| l.split_once('\t')) else { break };
                out.push((word, count.parse().unwrap_or(0)));
            }
        }
        let at = self.everyday.partition_point(|w| w.as_str() < prefix);
        for word in self.everyday[at..].iter().take_while(|w| w.starts_with(prefix)) {
            if self.frequency(word) == 0 {
                out.push((word, 0));
            }
        }
        out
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
