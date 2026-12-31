//! The small word lists that fix how words are written, and the signed file that can replace
//! them between app releases (a word update).
//!
//! The lists built into the engine are always there. A platform may save a newer signed file
//! with [`save`] at any time and have it used with [`load`] before the engine does anything
//! else. The words in use are settled once, on first use, and never change while the library
//! stays loaded. The engine never uses the network: platforms fetch the file.
//!
//! A word file is one line `NEPTYPE-WORDS <base64 Ed25519 signature>` and then the JSON that
//! the signature covers.
use serde::Deserialize;
use std::{
    collections::HashMap,
    sync::{Mutex, OnceLock},
};

/// Roman spelling to the words suggested for it, best first.
pub type Spellings = HashMap<String, Vec<String>>;

/// The compatibility number and revision of the built-in lists.
#[derive(Deserialize)]
struct BuiltIn {
    compatibility: u32,
    revision: u32,
}
fn built_in() -> &'static BuiltIn {
    static DATA: OnceLock<BuiltIn> = OnceLock::new();
    DATA.get_or_init(|| serde_json::from_str(include_str!("../data/word-update.json")).expect("Built-in word revision"))
}
/// The word file format and word rules this engine understands; `v1` in the download address.
pub fn compatibility() -> u32 {
    built_in().compatibility
}

/// The lists as they are read, from the engine's own files or from a word update. Fields the
/// engine does not know are ignored; a missing list is an error.
#[derive(Deserialize)]
struct Lists {
    spellings: Spellings,
    forms: Spellings,
    english_everyday: Vec<String>,
    english_or_nepali: Vec<String>,
    non_nepali: Vec<String>,
    nepali_keep: Vec<String>,
}
impl Lists {
    fn embedded() -> Self {
        #[derive(Deserialize)]
        struct Preferences {
            spellings: Spellings,
            forms: Spellings,
        }
        let preferences: Preferences =
            serde_json::from_str(include_str!("../data/common-spelling-preferences.json")).expect("Common spelling preferences");
        let plain = |text: &str| text.lines().filter(|l| !l.is_empty() && !l.starts_with('#')).map(String::from).collect();
        Self {
            spellings: preferences.spellings,
            forms: preferences.forms,
            english_everyday: plain(crate::dictionary::ENGLISH_EVERYDAY),
            english_or_nepali: plain(crate::dictionary::ENGLISH_OR_NEPALI),
            non_nepali: plain(crate::dictionary::NON_NEPALI),
            nepali_keep: plain(crate::english::NEPALI_KEEP_WORDS),
        }
    }
}

/// The word lists in use.
pub struct Words {
    revision: u32,
    /// Taken by the dictionary, which merges them into its own table.
    spellings: Mutex<Option<(Spellings, Spellings)>>,
    // Sorted by UTF-8 bytes.
    english_everyday: Vec<String>,
    english_or_nepali: Vec<String>,
    non_nepali: Vec<String>,
    nepali_keep: Vec<String>,
}
static WORDS: OnceLock<Words> = OnceLock::new();
fn listed(list: &[String], word: &str) -> bool {
    list.binary_search_by(|w| w.as_str().cmp(word)).is_ok()
}
impl Words {
    fn new(revision: u32, lists: Lists) -> Self {
        Self {
            revision,
            spellings: Mutex::new(Some((lists.spellings, lists.forms))),
            english_everyday: lists.english_everyday,
            english_or_nepali: lists.english_or_nepali,
            non_nepali: lists.non_nepali,
            nepali_keep: lists.nepali_keep,
        }
    }
    fn embedded() -> Self {
        Self::new(built_in().revision, Lists::embedded())
    }
    /// The words in use; the built-in ones when nothing was loaded before the first call.
    pub fn shared() -> &'static Self {
        WORDS.get_or_init(Self::embedded)
    }
    pub fn revision(&self) -> u32 {
        self.revision
    }
    /// The `spellings` and `forms` tables, moved out so they are not held twice. Only the
    /// dictionary takes them, once.
    pub(crate) fn take_spellings(&self) -> (Spellings, Spellings) {
        self.spellings.lock().ok().and_then(|mut s| s.take()).expect("Spellings are taken once")
    }
    /// An app, brand or other English word that Nepali + EN keeps in Roman letters.
    pub fn english_everyday(&self, word: &str) -> bool {
        listed(&self.english_everyday, word)
    }
    /// An English word that is also an everyday Nepali word.
    pub fn english_or_nepali(&self, word: &str) -> bool {
        listed(&self.english_or_nepali, word)
    }
    /// A word that is not Nepali and must not be suggested.
    pub fn non_nepali(&self, word: &str) -> bool {
        listed(&self.non_nepali, word)
    }
    /// A Roman Nepali word that English autocorrect leaves alone.
    pub fn nepali_keep(&self, word: &str) -> bool {
        listed(&self.nepali_keep, word)
    }
}

#[cfg(not(target_arch = "wasm32"))]
pub use update::*;

/// Reading, choosing and saving word updates. The website's typing pad has none of this.
#[cfg(not(target_arch = "wasm32"))]
mod update {
    use super::*;
    use ed25519_dalek::{Signature, VerifyingKey};
    use std::{
        fs::{self, File},
        io::{Read, Write},
        path::{Path, PathBuf},
        sync::atomic::{AtomicU32, Ordering},
        time::Duration,
    };
    use unicode_normalization::is_nfc;

    /// The saved word update in the folder a platform chooses.
    pub const FILE: &str = "words.txt";
    /// Largest word file read; the lists are about 130 KB.
    pub const MOST_BYTES: usize = 2 * 1024 * 1024;
    /// Largest `latest.json` read.
    pub const MOST_LATEST_BYTES: usize = 1024;
    /// Highest revision accepted, which is also the highest a word report can carry.
    pub const MOST_REVISION: u32 = 999_999_999;
    const PREFIX: &[u8] = b"NEPTYPE-WORDS ";
    const SIGNATURE_LETTERS: usize = 88;
    const MOST_LETTERS: usize = 64;
    const MOST_SPELLINGS: usize = 16;
    /// A temporary file this old belongs to a save that never finished.
    const ABANDONED: Duration = Duration::from_secs(60 * 60);
    /// Public keys a word update may be signed with, main key first. Empty until the
    /// maintainer creates them, and then every file is refused.
    pub(super) const KEYS: &str = include_str!("../data/word-update-keys.txt");

    /// Decodes standard base64 with padding; None for anything not written exactly that way.
    fn base64<const N: usize>(text: &[u8]) -> Option<[u8; N]> {
        if text.len() != N.div_ceil(3) * 4 {
            return None;
        }
        let padding = (3 - N % 3) % 3;
        let (letters, end) = text.split_at(text.len() - padding);
        if end.iter().any(|b| *b != b'=') {
            return None;
        }
        let (mut out, mut at, mut bits, mut held) = ([0; N], 0, 0u32, 0);
        for letter in letters {
            let value = match letter {
                b'A'..=b'Z' => letter - b'A',
                b'a'..=b'z' => letter - b'a' + 26,
                b'0'..=b'9' => letter - b'0' + 52,
                b'+' => 62,
                b'/' => 63,
                _ => return None,
            };
            bits = bits << 6 | u32::from(value);
            held += 6;
            if held >= 8 {
                held -= 8;
                out[at] = (bits >> held) as u8;
                at += 1;
                bits &= (1 << held) - 1;
            }
        }
        (at == N && bits == 0).then_some(out)
    }

    pub(super) fn key_lines(text: &str) -> impl Iterator<Item = &str> {
        text.lines().map(str::trim).filter(|l| !l.is_empty() && !l.starts_with('#'))
    }
    pub(super) fn key(line: &str) -> Option<VerifyingKey> {
        VerifyingKey::from_bytes(&base64::<32>(line.as_bytes())?).ok()
    }
    /// The keys this build accepts. Tests also accept their own key; `cargo build` never does.
    pub(super) fn keys() -> Vec<VerifyingKey> {
        #[allow(unused_mut)]
        let mut keys: Vec<VerifyingKey> = key_lines(KEYS).filter_map(key).collect();
        #[cfg(feature = "checkout-pack")]
        keys.push(test_key().verifying_key());
        keys
    }
    /// The key tests sign with. It is made from a public phrase, so it protects nothing, and
    /// only builds with `checkout-pack` (tests and examples) accept it.
    #[cfg(feature = "checkout-pack")]
    pub fn test_key() -> ed25519_dalek::SigningKey {
        use sha2::{Digest, Sha256};
        ed25519_dalek::SigningKey::from_bytes(&Sha256::digest(b"NepType word update test key: not a secret").into())
    }

    /// A word file with this content, signed with the test key.
    #[cfg(feature = "checkout-pack")]
    pub fn sign_for_tests(content: &[u8]) -> Vec<u8> {
        signed_with(&test_key(), content)
    }
    #[cfg(feature = "checkout-pack")]
    pub(super) fn signed_with(key: &ed25519_dalek::SigningKey, content: &[u8]) -> Vec<u8> {
        use ed25519_dalek::Signer;
        const LETTERS: &[u8; 64] = b"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
        let mut file = PREFIX.to_vec();
        for part in key.sign(content).to_bytes().chunks(3) {
            let bits = (0..3).fold(0, |bits, i| bits << 8 | usize::from(*part.get(i).unwrap_or(&0)));
            file.extend((0..4).map(|i| if i <= part.len() { LETTERS[bits >> (18 - 6 * i) & 63] } else { b'=' }));
        }
        file.push(b'\n');
        file.extend_from_slice(content);
        file
    }

    /// Why a word file was refused.
    #[derive(Debug, PartialEq, Eq)]
    pub enum Refused {
        TooLarge,
        /// Not a word file, or not signed with a key this build accepts.
        Signature,
        /// Made for another version of the word rules.
        Compatibility(u32),
        /// Signed, but the lists cannot be used.
        Content(String),
    }
    impl std::fmt::Display for Refused {
        fn fmt(&self, f: &mut std::fmt::Formatter) -> std::fmt::Result {
            match self {
                Self::TooLarge => write!(f, "larger than {MOST_BYTES} bytes"),
                Self::Signature => write!(f, "not signed with an accepted key"),
                Self::Compatibility(found) => write!(f, "made for compatibility {found}, not {}", compatibility()),
                Self::Content(why) => write!(f, "{why}"),
            }
        }
    }

    pub(super) fn check(lists: &Lists) -> Result<(), String> {
        let roman = |word: &str| !word.is_empty() && word.len() <= MOST_LETTERS && word.bytes().all(|b| b.is_ascii_lowercase());
        let written = |word: &str| {
            !word.trim().is_empty() && word.chars().count() <= MOST_LETTERS && !word.chars().any(char::is_control) && is_nfc(word)
        };
        for (name, list) in [("spellings", &lists.spellings), ("forms", &lists.forms)] {
            for (key, values) in list {
                if !roman(key) {
                    return Err(format!("{name}: {key:?} is not 1 to {MOST_LETTERS} letters a to z"));
                }
                if values.is_empty() || values.len() > MOST_SPELLINGS {
                    return Err(format!("{name}: {key:?} has {} spellings", values.len()));
                }
                if let Some(value) = values.iter().find(|v| !written(v)) {
                    return Err(format!("{name}: {key:?} has the unusable spelling {value:?}"));
                }
            }
        }
        for (name, list, romanized) in [
            ("english_everyday", &lists.english_everyday, true),
            ("english_or_nepali", &lists.english_or_nepali, true),
            ("non_nepali", &lists.non_nepali, false),
            ("nepali_keep", &lists.nepali_keep, true),
        ] {
            if let Some(word) = list.iter().find(|w| if romanized { !roman(w) } else { !written(w) }) {
                return Err(format!("{name}: unusable word {word:?}"));
            }
            if let Some(pair) = list.windows(2).find(|w| w[0] >= w[1]) {
                return Err(format!("{name}: {:?} is repeated or out of order", pair[1]));
            }
        }
        Ok(())
    }

    /// What follows the first line, when one of `keys` signed it.
    fn signed_content<'a>(data: &'a [u8], keys: &[VerifyingKey]) -> Option<&'a [u8]> {
        let rest = data.strip_prefix(PREFIX)?;
        let (signature, rest) = rest.split_at_checked(SIGNATURE_LETTERS)?;
        let content = rest.strip_prefix(b"\n")?;
        let signature = Signature::from_bytes(&base64::<64>(signature)?);
        keys.iter().any(|key| key.verify_strict(content, &signature).is_ok()).then_some(content)
    }

    /// Reads a word file: its size, its signature, and only then what it holds.
    pub(super) fn read(data: &[u8], keys: &[VerifyingKey]) -> Result<Words, Refused> {
        #[derive(Deserialize)]
        struct Header {
            compatibility: u32,
            revision: u32,
        }
        if data.len() > MOST_BYTES {
            return Err(Refused::TooLarge);
        }
        let content = signed_content(data, keys).ok_or(Refused::Signature)?;
        let unusable = |e: serde_json::Error| Refused::Content(e.to_string());
        let header: Header = serde_json::from_slice(content).map_err(unusable)?;
        if header.compatibility != compatibility() {
            return Err(Refused::Compatibility(header.compatibility));
        }
        if !(1..=MOST_REVISION).contains(&header.revision) {
            return Err(Refused::Content(format!("revision {} is out of range", header.revision)));
        }
        let lists: Lists = serde_json::from_slice(content).map_err(unusable)?;
        check(&lists).map_err(Refused::Content)?;
        Ok(Words::new(header.revision, lists))
    }
    /// Which key of data/word-update-keys.txt signed a word file: 0 for the main key, 1 for the
    /// backup. None for a file no committed key signed, the test key included.
    pub fn signed_by(data: &[u8]) -> Option<usize> {
        let keys: Vec<VerifyingKey> = key_lines(KEYS).filter_map(key).collect();
        keys.iter().position(|key| signed_content(data, std::slice::from_ref(key)).is_some())
    }
    /// The revision of a word file this build would use, whatever revision is built in.
    pub fn inspect(data: &[u8]) -> Result<u32, Refused> {
        read(data, &keys()).map(|words| words.revision)
    }

    pub(super) fn saved(folder: &Path) -> Option<Words> {
        let mut data = Vec::new();
        File::open(folder.join(FILE)).ok()?.take(MOST_BYTES as u64 + 1).read_to_end(&mut data).ok()?;
        read(&data, &keys()).ok()
    }
    pub(super) fn choose(saved: Option<Words>, built_in: u32) -> Words {
        saved.filter(|words| words.revision > built_in).unwrap_or_else(Words::embedded)
    }
    /// Highest revision available without a download.
    fn have(folder: &Path) -> u32 {
        saved(folder).map_or(0, |words| words.revision).max(built_in().revision)
    }

    /// Settles the words in use: the saved word update when it is newer than the built-in
    /// words. Does nothing once words are in use. Returns the revision in use. Never writes,
    /// as some keyboards can only read the folder.
    pub fn load(folder: &Path) -> u32 {
        WORDS.get_or_init(|| choose(saved(folder), built_in().revision)).revision
    }

    /// The revision to download, given the published `latest.json`; 0 when there is nothing
    /// newer, None when `latest` cannot be read.
    pub fn wanted(folder: &Path, latest: &[u8]) -> Option<u32> {
        #[derive(Deserialize)]
        struct Latest {
            revision: u32,
        }
        if latest.len() > MOST_LATEST_BYTES {
            return None;
        }
        let latest: Latest = serde_json::from_slice(latest).ok()?;
        (latest.revision <= MOST_REVISION).then(|| if latest.revision > have(folder) { latest.revision } else { 0 })
    }

    #[derive(Debug, PartialEq, Eq)]
    pub enum Saved {
        Saved,
        Refused,
        NotNewer,
        NotWritten,
    }
    /// Saves a downloaded word file for the next time the engine is loaded, if it is newer
    /// than what the device has. The words in use do not change.
    pub fn save(folder: &Path, data: &[u8]) -> Saved {
        static SAVING: Mutex<()> = Mutex::new(());
        let Ok(revision) = inspect(data) else { return Saved::Refused };
        let _one_at_a_time = SAVING.lock().unwrap_or_else(|e| e.into_inner());
        if revision <= have(folder) {
            return Saved::NotNewer;
        }
        if fs::create_dir_all(folder).is_err() {
            return Saved::NotWritten;
        }
        remove_abandoned(folder);
        let temporary = temporary(folder);
        let write = || -> std::io::Result<()> {
            let mut file = File::create(&temporary)?;
            file.write_all(data)?;
            file.sync_all()
        };
        let result = if write().is_err() {
            Saved::NotWritten
        } else if revision <= have(folder) {
            // Another process saved the same or a newer one meanwhile.
            Saved::NotNewer
        } else if fs::rename(&temporary, folder.join(FILE)).is_err() {
            Saved::NotWritten
        } else {
            Saved::Saved
        };
        if result != Saved::Saved {
            let _ = fs::remove_file(&temporary);
        }
        result
    }
    fn temporary(folder: &Path) -> PathBuf {
        static COUNT: AtomicU32 = AtomicU32::new(0);
        folder.join(format!("{FILE}.{}-{}.tmp", std::process::id(), COUNT.fetch_add(1, Ordering::Relaxed)))
    }
    /// Removes what interrupted saves left, but not a file another process may be writing.
    fn remove_abandoned(folder: &Path) {
        for entry in fs::read_dir(folder).into_iter().flatten().flatten() {
            let name = entry.file_name();
            let ours = name.to_str().is_some_and(|n| n.starts_with(FILE) && n.ends_with(".tmp"));
            let old = || entry.metadata().and_then(|m| m.modified()).is_ok_and(|t| t.elapsed().is_ok_and(|age| age > ABANDONED));
            if ours && old() {
                let _ = fs::remove_file(entry.path());
            }
        }
    }
}

#[cfg(all(test, feature = "checkout-pack", not(target_arch = "wasm32")))]
mod tests {
    use super::*;
    use serde_json::{json, Value};
    use std::{fs, path::PathBuf};

    /// A revision `n` after the built-in one, so these tests hold whatever is published.
    fn after(n: u32) -> u32 {
        built_in().revision + n
    }
    fn content(revision: u32) -> Value {
        json!({
            "compatibility": compatibility(), "revision": revision, "published": "2027-01-10", "license": "MIT",
            "spellings": {"haina": ["होइन", "हैन"], "veg": ["veg"]}, "forms": {"khutama": ["खुट्टामा"]},
            "english_everyday": ["netflix", "wifi"], "english_or_nepali": ["din", "man"],
            "non_nepali": ["अपन", "अपने"], "nepali_keep": ["binod", "sita"],
        })
    }
    fn file(content: &Value) -> Vec<u8> {
        sign_for_tests(content.to_string().as_bytes())
    }
    fn changed(field: &str, value: Value) -> Vec<u8> {
        let mut content = content(after(1));
        content[field] = value;
        file(&content)
    }
    #[track_caller]
    fn refused(data: &[u8], reason: &str) {
        match inspect(data) {
            Err(Refused::Content(why)) => assert!(why.contains(reason), "{why:?} does not mention {reason:?}"),
            other => panic!("{other:?}"),
        }
    }
    /// An empty folder of its own, removed when the test ends.
    struct Folder(PathBuf);
    impl Folder {
        fn new(name: &str) -> Self {
            let path = std::env::temp_dir().join(format!("neptype-words-{name}-{}", std::process::id()));
            let _ = fs::remove_dir_all(&path);
            fs::create_dir_all(&path).unwrap();
            Self(path)
        }
        fn files(&self) -> Vec<String> {
            let mut names: Vec<String> = fs::read_dir(&self.0).unwrap().map(|e| e.unwrap().file_name().into_string().unwrap()).collect();
            names.sort();
            names
        }
        fn revision(&self) -> Option<u32> {
            fs::read(self.0.join(FILE)).ok().map(|data| inspect(&data).unwrap())
        }
    }
    impl Drop for Folder {
        fn drop(&mut self) {
            let _ = fs::remove_dir_all(&self.0);
        }
    }

    #[test]
    fn the_built_in_lists_pass_the_checks() {
        assert_eq!(check(&Lists::embedded()), Ok(()));
    }
    #[test]
    fn every_committed_public_key_can_be_read() {
        assert_eq!(key_lines(KEYS).count(), key_lines(KEYS).filter_map(key).count());
    }
    #[test]
    fn a_missing_list_is_refused() {
        for list in ["spellings", "forms", "english_everyday", "english_or_nepali", "non_nepali", "nepali_keep"] {
            let mut content = content(after(1));
            content.as_object_mut().unwrap().remove(list);
            refused(&file(&content), list);
        }
    }
    #[test]
    fn unusable_spellings_are_refused() {
        for list in ["spellings", "forms"] {
            refused(&changed(list, json!({"haina": []})), "has 0 spellings");
            refused(&changed(list, json!({"haina": vec!["होइन"; 17]})), "has 17 spellings");
            for value in ["", "  ", "होइन\n", "\u{0}", &"क".repeat(65), "क\u{0958}", "e\u{0301}"] {
                refused(&changed(list, json!({"haina": ["हैन", value]})), "unusable spelling");
            }
            for key in ["", "Haina", "hai na", "haina1", "हैन", &"a".repeat(65)] {
                refused(&changed(list, json!({key: ["हैन"]})), "letters a to z");
            }
            assert!(inspect(&changed(list, json!({"a".repeat(64): vec!["क".repeat(64); 16]}))).is_ok());
        }
    }
    #[test]
    fn unusable_plain_lists_are_refused() {
        for (list, first, second) in [
            ("english_everyday", "netflix", "wifi"),
            ("english_or_nepali", "din", "man"),
            ("non_nepali", "अपन", "अपने"),
            ("nepali_keep", "binod", "sita"),
        ] {
            refused(&changed(list, json!([second, first])), "out of order");
            refused(&changed(list, json!([first, first])), "repeated");
            refused(&changed(list, json!([""])), "unusable word");
            refused(&changed(list, json!(["क".repeat(65)])), "unusable word");
            assert!(inspect(&changed(list, json!([]))).is_ok());
        }
        for list in ["english_everyday", "english_or_nepali", "nepali_keep"] {
            refused(&changed(list, json!(["Wifi"])), "unusable word");
        }
        refused(&changed("non_nepali", json!(["क\u{0958}"])), "unusable word");
    }
    #[test]
    fn a_field_the_engine_does_not_know_is_ignored() {
        assert_eq!(inspect(&changed("later", json!({"a": 1}))), Ok(after(1)));
    }
    #[test]
    fn a_revision_outside_the_range_is_refused() {
        refused(&changed("revision", json!(0)), "out of range");
        refused(&changed("revision", json!(1_000_000_000)), "out of range");
        refused(&changed("revision", json!(-1)), "");
        refused(&changed("revision", json!("5")), "");
    }
    #[test]
    fn a_file_for_other_word_rules_is_refused() {
        // Checked before the lists, which another version may lay out differently.
        let data = sign_for_tests(format!(r#"{{"compatibility":{},"revision":{}}}"#, compatibility() + 1, after(1)).as_bytes());
        assert_eq!(inspect(&data), Err(Refused::Compatibility(compatibility() + 1)));
    }
    #[test]
    fn one_changed_byte_anywhere_is_refused() {
        let data = file(&content(after(1)));
        assert_eq!(inspect(&data), Ok(after(1)));
        for at in 0..data.len() {
            let mut bad = data.clone();
            bad[at] ^= 1;
            assert_eq!(inspect(&bad), Err(Refused::Signature), "byte {at}");
        }
    }
    #[test]
    fn a_cut_empty_or_huge_file_is_refused() {
        let data = file(&content(after(1)));
        for length in 0..data.len() {
            assert_eq!(inspect(&data[..length]), Err(Refused::Signature), "{length} bytes");
        }
        assert_eq!(inspect(&[data.as_slice(), b" "].concat()), Err(Refused::Signature));
        // Correctly signed, so only the size is wrong.
        let padded = |length: usize| {
            let mut text = content(after(1)).to_string();
            text.push_str(&" ".repeat(length - text.len()));
            sign_for_tests(text.as_bytes())
        };
        let first_line = data.iter().position(|b| *b == b'\n').unwrap() + 1;
        assert_eq!(inspect(&padded(MOST_BYTES - first_line)), Ok(after(1)));
        assert_eq!(inspect(&padded(MOST_BYTES - first_line + 1)), Err(Refused::TooLarge));
    }
    #[test]
    fn the_main_and_the_backup_key_are_accepted_and_no_other() {
        let key = |n: u8| ed25519_dalek::SigningKey::from_bytes(&[n; 32]);
        let accepted = [key(1).verifying_key(), key(2).verifying_key()];
        let text = content(after(1)).to_string();
        for n in [1, 2] {
            assert_eq!(read(&signed_with(&key(n), text.as_bytes()), &accepted).map(|w| w.revision), Ok(after(1)));
        }
        assert_eq!(signed_by(&file(&content(after(1)))), None, "the test key is not a committed key");
        assert_eq!(read(&signed_with(&key(3), text.as_bytes()), &accepted).err(), Some(Refused::Signature));
        assert_eq!(read(&signed_with(&key(1), text.as_bytes()), &[]).err(), Some(Refused::Signature));
    }
    #[test]
    fn a_saved_file_is_used_only_when_it_is_newer_than_the_built_in_words() {
        let words = || read(&file(&content(42)), &keys()).ok();
        assert_eq!(choose(words(), 41).revision, 42);
        assert!(choose(words(), 41).nepali_keep("binod") && !choose(words(), 41).nepali_keep("ramesh"));
        for built_in_revision in [42, 45] {
            let chosen = choose(words(), built_in_revision);
            assert_eq!(chosen.revision, built_in().revision);
            assert!(chosen.nepali_keep("ramesh"));
        }
        assert_eq!(choose(None, 0).revision, built_in().revision);
    }
    #[test]
    fn a_missing_or_damaged_saved_file_counts_as_none() {
        let folder = Folder::new("damaged");
        assert!(saved(&folder.0).is_none());
        for data in [Vec::new(), b"NEPTYPE-WORDS ".to_vec(), vec![b' '; MOST_BYTES + 1], file(&content(after(3)))[..200].to_vec()] {
            fs::write(folder.0.join(FILE), data).unwrap();
            assert!(saved(&folder.0).is_none());
        }
        fs::remove_file(folder.0.join(FILE)).unwrap();
        fs::create_dir(folder.0.join(FILE)).unwrap();
        assert!(saved(&folder.0).is_none());
    }
    #[test]
    fn only_a_newer_revision_is_saved() {
        let folder = Folder::new("newer");
        assert_eq!(save(&folder.0, &file(&content(after(5)))), Saved::Saved);
        for revision in [after(5), after(4)] {
            assert_eq!(save(&folder.0, &file(&content(revision))), Saved::NotNewer);
            assert_eq!(folder.revision(), Some(after(5)));
        }
        assert_eq!(save(&folder.0, b"NEPTYPE-WORDS nothing"), Saved::Refused);
        assert_eq!(save(&folder.0, &file(&content(after(6)))), Saved::Saved);
        assert_eq!(folder.revision(), Some(after(6)));
        assert_eq!(folder.files(), [FILE]);
        if after(0) > 0 {
            assert_eq!(save(&Folder::new("built-in").0, &file(&content(after(0)))), Saved::NotNewer);
        }
    }
    #[test]
    fn a_damaged_saved_file_does_not_stop_a_new_one() {
        let folder = Folder::new("replace-damaged");
        fs::write(folder.0.join(FILE), "damaged").unwrap();
        assert_eq!(save(&folder.0, &file(&content(after(1)))), Saved::Saved);
        assert_eq!(folder.revision(), Some(after(1)));
    }
    #[test]
    fn the_wanted_revision_is_the_published_one_when_it_is_newer() {
        let folder = Folder::new("wanted");
        let latest = |revision: u32| format!(r#"{{"revision":{revision}}}"#);
        assert_eq!(wanted(&folder.0, latest(after(0)).as_bytes()), Some(0));
        assert_eq!(wanted(&folder.0, latest(after(2)).as_bytes()), Some(after(2)));
        save(&folder.0, &file(&content(after(2))));
        assert_eq!(wanted(&folder.0, latest(after(2)).as_bytes()), Some(0));
        assert_eq!(wanted(&folder.0, latest(after(3)).as_bytes()), Some(after(3)));
        // A damaged saved file is downloaded again.
        fs::write(folder.0.join(FILE), "damaged").unwrap();
        assert_eq!(wanted(&folder.0, latest(after(2)).as_bytes()), Some(after(2)));
        for bad in ["", "{}", "<html>", r#"{"revision":-1}"#, r#"{"revision":"3"}"#, r#"{"revision":1000000000}"#] {
            assert_eq!(wanted(&folder.0, bad.as_bytes()), None, "{bad}");
        }
        assert_eq!(wanted(&folder.0, format!("{:<1025}", latest(after(3))).as_bytes()), None);
    }
    #[test]
    fn a_folder_that_does_not_exist_yet_is_made() {
        let folder = Folder::new("new");
        assert_eq!(save(&folder.0.join("words/v1"), &file(&content(after(1)))), Saved::Saved);
    }
    #[test]
    #[cfg(unix)]
    fn a_folder_that_cannot_be_written_keeps_the_earlier_file() {
        use std::os::unix::fs::PermissionsExt;
        let folder = Folder::new("read-only");
        save(&folder.0, &file(&content(after(1))));
        fs::set_permissions(&folder.0, fs::Permissions::from_mode(0o555)).unwrap();
        // The administrator can write anywhere, so there is nothing to test then.
        let writable = fs::write(folder.0.join("probe"), "").is_ok();
        let result = save(&folder.0, &file(&content(after(2))));
        fs::set_permissions(&folder.0, fs::Permissions::from_mode(0o755)).unwrap();
        if !writable {
            assert_eq!(result, Saved::NotWritten);
            assert_eq!(folder.revision(), Some(after(1)));
            assert_eq!(folder.files(), [FILE]);
        }
    }
    #[test]
    fn a_save_that_never_finished_is_ignored_and_later_removed() {
        let folder = Folder::new("interrupted");
        save(&folder.0, &file(&content(after(1))));
        let (old, new) = (folder.0.join("words.txt.1-0.tmp"), folder.0.join("words.txt.2-0.tmp"));
        for path in [&old, &new] {
            fs::write(path, &file(&content(after(9)))[..300]).unwrap();
        }
        let two_hours_ago = std::time::SystemTime::now() - std::time::Duration::from_secs(7200);
        fs::File::options().write(true).open(&old).unwrap().set_modified(two_hours_ago).unwrap();
        assert_eq!(saved(&folder.0).unwrap().revision, after(1));
        assert_eq!(save(&folder.0, &file(&content(after(2)))), Saved::Saved);
        assert_eq!(folder.revision(), Some(after(2)));
        assert_eq!(folder.files(), [FILE, "words.txt.2-0.tmp"]);
    }
    #[test]
    fn two_savers_at_once_leave_the_newest_file_whole() {
        let folder = Folder::new("together");
        std::thread::scope(|threads| {
            for n in 1..=8 {
                let path = &folder.0;
                threads.spawn(move || assert!(matches!(save(path, &file(&content(after(n)))), Saved::Saved | Saved::NotNewer)));
            }
        });
        assert_eq!(folder.revision(), Some(after(8)));
        assert_eq!(folder.files(), [FILE]);
    }
}
