//! What a person types on purpose beyond the plain letters: capitals inside a word, short
//! forms, units, counting words after digits, and spellings that name a sound more exactly.
//! `core::candidates` and `core::context` build their lists for the lowercase letters first
//! and then apply these.
use crate::core::{english_spelling, native, phonetic, plain_candidates, unique};
use crate::dictionary::Dictionaries;
use crate::fallback;
use std::collections::{HashMap, HashSet};
use std::hash::Hash;
use std::sync::{Mutex, OnceLock};

/// Marks a keyboard takes before and after a word without losing its Nepali choices.
/// `Session::parts` and `learning::word_parts` both read these.
pub(crate) const BEFORE: &str = "(\"'[*~";
pub(crate) const AFTER: &str = ".,!?;:)']\"*~|%-/";

type Cache<K, V> = OnceLock<Mutex<HashMap<K, V>>>;
/// `make(key)`, kept for the next call. `make` may use this cache for other keys.
fn cached<K: Hash + Eq + Clone, V: Clone>(cache: &'static Cache<K, V>, key: &K, make: impl FnOnce() -> V) -> V {
    let cache = cache.get_or_init(Default::default);
    if let Some(hit) = cache.lock().unwrap().get(key) {
        return hit.clone();
    }
    let value = make();
    let mut cache = cache.lock().unwrap();
    if cache.len() >= 2048 {
        cache.clear();
    }
    cache.insert(key.clone(), value.clone());
    value
}

/// `plain_candidates`, kept: the checks here ask for the same few spellings many times.
pub(crate) fn plain(key: &str) -> Vec<String> {
    static CACHE: Cache<String, Vec<String>> = OnceLock::new();
    cached(&CACHE, &key.to_string(), || plain_candidates(key))
}

/// Whether `word` is a reviewed word for the lowercase letters `key`, or a word seen at least
/// 20 times that the usual reading rules read from them, with or without a nasal mark.
pub(crate) fn common(key: &str, word: &str) -> bool {
    let d = Dictionaries::shared();
    if !native(word) {
        return false;
    }
    if d.lexicon.get(key).is_some_and(|v| v.iter().any(|w| w == word)) {
        return true;
    }
    d.frequency(&word.replace('\u{200d}', "")) >= fallback::WEIGHTS.min_count_over_generated && {
        let bare = word.replace('\u{200d}', "");
        fallback::natural_reading(key, &bare) || fallback::natural_reading(key, &bare.replace(['ँ', 'ं'], ""))
    }
}
pub(crate) fn english(key: &str) -> bool {
    let d = Dictionaries::shared();
    d.english_common(key) || d.common.contains(key) || d.stays_english(key)
}
/// A word of two or more letters that is Nepali whatever is beside it (dai, ghar), and that
/// Nepali + EN does not keep in Roman letters (git).
pub(crate) fn sure(word: &str) -> bool {
    static CACHE: Cache<String, bool> = OnceLock::new();
    let key = word.to_ascii_lowercase();
    key.len() >= 2
        && cached(&CACHE, &key, || {
            !english(&key)
                && plain_candidates(&key).iter().find(|c| native(c)).is_some_and(|c| common(&key, c))
                && crate::core::context(&key, 0).first().is_some_and(|c| native(&c.preferred))
        })
}

// ---- Capitals -------------------------------------------------------------------------

fn has_inner_capital(word: &str) -> bool {
    word.is_ascii() && word.bytes().skip(1).any(|b| b.is_ascii_uppercase()) && word.bytes().any(|b| b.is_ascii_lowercase())
}
fn starts_small(word: &str) -> bool {
    word.starts_with(|c: char| c.is_ascii_lowercase())
}
/// The capitals after the first letter.
fn inner_capitals(word: &str) -> impl Iterator<Item = char> + '_ {
    word.chars().skip(1).filter(char::is_ascii_uppercase)
}
fn only_tdn(word: &str) -> bool {
    inner_capitals(word).all(|c| matches!(c, 'T' | 'D' | 'N'))
}
fn ends_in_capitals(word: &str) -> bool {
    word.bytes().rev().take_while(u8::is_ascii_uppercase).count() >= 2
}
fn is_able(word: &str) -> bool {
    word.ends_with("able") || word.ends_with("ible")
}
/// The word split before each capital (getData: get, Data).
fn parts(word: &str) -> Vec<&str> {
    let mut cuts: Vec<usize> = word.char_indices().skip(1).filter(|(_, c)| c.is_ascii_uppercase()).map(|(i, _)| i).collect();
    cuts.insert(0, 0);
    cuts.push(word.len());
    cuts.windows(2).map(|w| &word[w[0]..w[1]]).collect()
}
fn english_part(part: &str) -> bool {
    part.len() >= 2 && english(&part.to_ascii_lowercase())
}
fn english_parts(word: &str) -> bool {
    parts(word).iter().all(|part| english_part(part))
}
/// `parts` with a run of capitals as one part (chatAI: chat, AI).
fn run_parts(word: &str) -> Vec<&str> {
    let bytes = word.as_bytes();
    let mut cuts: Vec<usize> = (1..word.len()).filter(|&i| bytes[i].is_ascii_uppercase() && !bytes[i - 1].is_ascii_uppercase()).collect();
    cuts.insert(0, 0);
    cuts.push(word.len());
    cuts.windows(2).map(|w| &word[w[0]..w[1]]).collect()
}
/// A name with an English word in it: every part is English or a longer Nepali word
/// (isNepali), or the last part is one capital (minY).
fn part_english(word: &str) -> bool {
    let parts = run_parts(word);
    let last = parts[parts.len() - 1];
    parts.iter().any(|p| english_part(p)) && ((last.len() == 1 && !matches!(last, "T" | "D" | "N")) || parts.iter().all(|p| english_part(p) || (p.len() >= 4 && sure(p))))
}

/// The capitals after the first letter that name a letter by themselves, and its signs.
const NAMED: [(char, &str); 11] = [
    ('A', "ाआैऐौऔ"), ('I', "ीई"), ('U', "ूऊ"), ('S', "ष"), ('R', "ृऋ"), ('K', "ख"), ('G', "घ"), ('J', "झ"), ('B', "भ"), ('P', "फ"), ('C', "छ"),
];
/// Whether the G at `at` is the start of ज्ञ (viGYAn).
fn gya(word: &[u8], at: usize) -> bool {
    word[at] == b'G' && word.get(at + 1).is_some_and(|b| b.eq_ignore_ascii_case(&b'y'))
}
/// Whether a capital inside `word` names no letter (getFile, minY).
fn has_unnamed(word: &str) -> bool {
    let bytes = word.as_bytes();
    (1..bytes.len()).any(|i| bytes[i].is_ascii_uppercase() && !b"TDNSRAIUMHKGJBPC".contains(&bytes[i]) && !(bytes[i] == b'Y' && gya(bytes, i - 1)))
}
/// The small letters of `word`, and the spelling with the letters its capitals stand for
/// when that differs (suKa: suka, sukha; aMgrejI: amgreji, angreji).
fn keys(word: &str) -> Vec<String> {
    let bytes = word.as_bytes();
    let mut other = String::new();
    for (i, b) in bytes.iter().enumerate() {
        let next = bytes.get(i + 1).map(u8::to_ascii_lowercase);
        let before_consonant = next.is_some_and(|n| !b"aeiouy".contains(&n));
        other.push(b.to_ascii_lowercase() as char);
        if i == 0 {
            continue;
        }
        match b {
            b'K' | b'G' | b'J' | b'B' | b'P' if next != Some(b'h') && !gya(bytes, i) => other.push('h'),
            b'C' if next != Some(b'h') => other.push_str("hh"),
            b'R' if before_consonant => other.push('i'),
            b'M' if before_consonant && !next.is_some_and(|n| b"pbmh".contains(&n)) => {
                other.pop();
                other.push('n');
            }
            _ => {}
        }
    }
    unique([word.to_ascii_lowercase(), other])
}
/// `common` for a word with capitals inside: for its small letters or those the capitals
/// stand for, or with the ः an H may be left out (दुःख for dukha).
fn common_in(word: &str, written: &str) -> bool {
    keys(word).iter().any(|key| {
        common(key, written) || (written.contains('ः') && word.contains('H') && common(&key.replace("hk", "k").replace("hp", "p").replace("hs", "s"), &written.replace('ः', "")))
    })
}

#[derive(Clone, Copy, PartialEq)]
enum Sound {
    T,
    D,
    N,
}
/// The t, d and n letters of typed text: the sound, whether h follows, whether it is a capital.
fn typed_sounds(word: &str) -> Vec<(Sound, bool, bool)> {
    let bytes = word.as_bytes();
    bytes
        .iter()
        .enumerate()
        .filter_map(|(i, b)| {
            let sound = match b.to_ascii_lowercase() {
                b't' => Sound::T,
                b'd' => Sound::D,
                b'n' => Sound::N,
                _ => return None,
            };
            let h = sound != Sound::N && bytes.get(i + 1).is_some_and(|b| b.eq_ignore_ascii_case(&b'h'));
            Some((sound, h, i > 0 && b.is_ascii_uppercase()))
        })
        .collect()
}
fn written_sound(c: char) -> Option<Sound> {
    Some(match c {
        'त' | 'थ' | 'ट' | 'ठ' => Sound::T,
        'द' | 'ध' | 'ड' | 'ढ' => Sound::D,
        'न' | 'ण' | 'ङ' | 'ञ' | 'ं' => Sound::N,
        _ => return None,
    })
}
/// For each capital T, D or N of `word`, the letter it names and where `written` has the
/// letter it lines up with. None when they do not line up. `unfinished` lets `written` go on.
fn lined_up(word: &str, written: &[char], unfinished: bool) -> Option<Vec<(usize, char)>> {
    let typed = typed_sounds(word);
    let mut out = vec![];
    for nasal in [false, true] {
        let typed: Vec<_> = typed.iter().filter(|t| (t.0 == Sound::N) == nasal).collect();
        if !typed.iter().any(|t| t.2) {
            continue;
        }
        let places = |marks: bool| -> Vec<(usize, Sound)> {
            written
                .iter()
                .enumerate()
                .filter(|(_, c)| marks || **c != 'ं')
                .filter_map(|(i, c)| Some((i, written_sound(*c)?)))
                .filter(|(_, s)| (*s == Sound::N) == nasal)
                .collect()
        };
        let fits = |at: &Vec<(usize, Sound)>| {
            (at.len() == typed.len() || (unfinished && at.len() > typed.len())) && at.iter().zip(&typed).all(|(a, t)| a.1 == t.0)
        };
        let at = [places(true), places(false)].into_iter().find(fits)?;
        for ((i, _), (sound, h, capital)) in at.into_iter().zip(typed) {
            if *capital {
                out.push((i, match (sound, h) {
                    (Sound::T, false) => 'ट',
                    (Sound::T, true) => 'ठ',
                    (Sound::D, false) => 'ड',
                    (Sound::D, true) => 'ढ',
                    (Sound::N, _) => 'ण',
                }));
            }
        }
    }
    Some(out)
}
/// Whether the Nepali `written` has the letter every capital inside `word` names.
fn agrees(word: &str, written: &str, unfinished: bool) -> bool {
    if !native(written) {
        return false;
    }
    let count = |signs: &str| written.chars().filter(|c| signs.contains(*c)).count();
    if has_unnamed(word) {
        return false;
    }
    let bytes = word.as_bytes();
    let clusters = (1..bytes.len()).filter(|&i| gya(bytes, i)).count();
    if written.matches("ज्ञ").count() < clusters {
        return false;
    }
    for (capital, signs) in NAMED {
        let named = inner_capitals(word).filter(|c| *c == capital).count() - if capital == 'G' { clusters } else { 0 };
        if named > 0 && count(signs) < named {
            return false;
        }
    }
    let letters: Vec<char> = written.chars().collect();
    lined_up(word, &letters, unfinished).is_some_and(|places| {
        places.iter().all(|(i, want)| {
            // खंड is खण्ड: before ट ठ ड ढ the mark is ण.
            letters[*i] == *want || (*want == 'ण' && letters[*i] == 'ं' && letters.get(i + 1).is_some_and(|c| ('ट'..='ढ').contains(c)))
        })
    })
}
/// The likeliest reading of the lowercase letters with the letters the capitals name put in.
fn built(word: &str, list: &[String]) -> Option<String> {
    let key = word.to_ascii_lowercase();
    let put = |reading: &str| {
        let mut letters: Vec<char> = reading.chars().collect();
        for (i, want) in lined_up(word, &letters, false)? {
            if letters[i] != 'ं' {
                letters[i] = want;
            }
        }
        Some(letters.into_iter().collect::<String>())
    };
    list.iter()
        .find(|c| native(c))
        .filter(|c| fallback::natural_reading(&key, c))
        .and_then(|c| put(c))
        .or_else(|| put(&phonetic(&key)))
}
/// `list` with the choices that agree with the capitals first, a common Nepali word leading
/// them, and the built reading when none agrees.
fn by_capitals(word: &str, list: Vec<String>) -> Vec<String> {
    let key = word.to_ascii_lowercase();
    let (mut agreeing, rest): (Vec<String>, Vec<String>) = list.into_iter().partition(|c| agrees(word, c, false));
    if agreeing.is_empty() {
        agreeing = fallback::modelled(&key).into_iter().map(|(w, _, _)| w).filter(|w| agrees(word, w, false) && common_in(word, w)).take(2).collect();
    }
    if agreeing.is_empty() && only_tdn(word) {
        agreeing.extend(built(word, &rest));
    }
    // A capital first letter decides only between choices that agree with the rest.
    let whole = |c: &String| !word.starts_with(['T', 'D', 'N']) || agrees(&format!("a{word}"), c, false);
    let lead = agreeing
        .iter()
        .position(|c| common_in(word, c) && whole(c))
        .or_else(|| agreeing.iter().position(|c| common_in(word, c)))
        .or_else(|| agreeing.iter().position(whole));
    if let Some(at) = lead {
        let first = agreeing.remove(at);
        agreeing.insert(0, first);
    }
    agreeing.extend(rest);
    unique(agreeing)
}

/// Whether lowercase letters are a reviewed word or read naturally as a known Nepali word,
/// however rare: karanaharuko is कारणहरूको.
fn known_reading(key: &str) -> bool {
    let d = Dictionaries::shared();
    d.lexicon.contains_key(key)
        || plain_candidates(key).iter().find(|c| native(c)).is_some_and(|c| d.frequency(c) >= fallback::WEIGHTS.min_count && fallback::natural_reading(key, c))
}
/// Whether a common Nepali word has the letter every capital inside `word` names.
fn agreed(word: &str) -> bool {
    let fits = |c: &String| agrees(word, c, false) && common_in(word, c);
    !has_unnamed(word)
        && keys(word).iter().any(|key| plain_candidates(key).iter().any(fits) || fallback::modelled(key).iter().any(|(c, _, _)| fits(c)))
}
/// Caps Lock with Shift held for the first letter (mERO).
fn caps_slip(word: &str) -> bool {
    word.len() >= 4 && starts_small(word) && word.bytes().skip(1).all(|b| b.is_ascii_uppercase())
}
/// How a word that starts small and has a capital inside is taken.
#[derive(Clone, Copy, PartialEq)]
pub(crate) enum Capitals {
    /// No capital inside, or a capital first letter.
    None,
    Nepali,
    /// A name, code or unit: as typed.
    Name,
    /// As typed, but it may be the start of a Nepali word (nepA).
    Unfinished,
}
pub(crate) fn capitals(word: &str) -> Capitals {
    if !starts_small(word) || !has_inner_capital(word) {
        return Capitals::None;
    }
    static CACHE: Cache<String, Capitals> = OnceLock::new();
    cached(&CACHE, &word.to_string(), || {
        if matches!(word, "pH" | "mAh" | "kPa" | "pKa" | "naCl") {
            return Capitals::Name;
        }
        let key = word.to_ascii_lowercase();
        let nepali = || agreed(word);
        if word.starts_with(['i', 'e']) && word.as_bytes()[1].is_ascii_uppercase() {
            return if only_tdn(word) && nepali() { Capitals::Nepali } else { Capitals::Name };
        }
        if caps_slip(word) {
            return if reviewed(&key).is_some() { Capitals::Nepali } else { Capitals::Name };
        }
        if is_able(word) {
            return Capitals::Name;
        }
        let ending = ends_in_capitals(word);
        if nepali() || (!ending && only_tdn(word) && known_reading(&key)) {
            return Capitals::Nepali;
        }
        // dbName, jsData, xNode: the first part has no vowel. Only the first part, because a word
        // being typed can end in one (kaThm).
        let code = parts(word).first().is_some_and(|part| *part == "x" || (part.len() >= 2 && !part.to_ascii_lowercase().contains(['a', 'e', 'i', 'o', 'u'])));
        if code || english_parts(word) || part_english(word) || word.ends_with(['X', 'Y', 'Z']) || word.ends_with("Id") || parts(word).iter().all(|p| p.len() >= 3) {
            return Capitals::Name;
        }
        // A slip of Shift: saBai is सबै.
        if sure(&key) {
            return Capitals::Nepali;
        }
        if ending || has_unnamed(word) {
            return Capitals::Name;
        }
        if only_tdn(word) { Capitals::Nepali } else { Capitals::Unfinished }
    })
}
/// Whether a word with a capital inside stays as typed.
pub(crate) fn keeps_inner_capital(word: &str) -> bool {
    matches!(capitals(word), Capitals::Name | Capitals::Unfinished) && short_form(word).is_none()
}
/// Whether the capitals inside a word with a capital first letter choose among its readings.
fn capital_first(word: &str) -> bool {
    !starts_small(word) && has_inner_capital(word) && only_tdn(word) && !english_parts(word)
}
/// `completions` that fit the capitals typed so far.
pub(crate) fn fitting(word: &str, completions: Vec<String>) -> Vec<String> {
    if !has_inner_capital(word) {
        return completions;
    }
    let agreeing: Vec<String> = completions.iter().filter(|c| agrees(word, c, true)).cloned().collect();
    if agreeing.is_empty() && capitals(word) != Capitals::Unfinished { completions } else { agreeing }
}

// ---- Words all in capitals ------------------------------------------------------------

/// Short forms that stay in capitals beside Nepali and before an ending in capitals (TVMA).
/// US, UN and UNI are left out: उस, उन and उनी take the same endings (USMA, UNKI, UNIHARU).
const SHORT_FORMS: [&str; 77] = [
    "AIG", "AIIMS", "APF", "ATM", "BB", "BBA", "BBS", "BIS", "CAAN", "CCTV", "CDO", "CEE", "CEO", "CIAA", "CIB", "CPN", "CS", "CTEVT", "CV", "DAO", "DIG", "DNA", "DSP", "DV", "EGP", "EU",
    "FIFA", "FM", "GDP", "GPA", "GPS", "ID", "IELTS", "INGO", "IOE", "IPO", "IVF", "JEE", "KTM", "KU", "LED", "MBA", "MBBS", "MP", "NARC", "NASA", "NAST", "NATO", "NEA", "NEPSE", "NGO",
    "NOC", "NPL", "NRB", "NRN", "NTC", "OCT", "OTP", "PC", "PDF", "PM", "PP", "PSC", "QR", "SAARC", "SEE", "SLC", "SMS", "SSP", "TOEFL", "TU", "TV", "UML", "UNDP", "UNESCO",
    "UNICEF", "USA",
];
pub(crate) fn all_capitals(word: &str) -> bool {
    !word.is_empty() && word.bytes().all(|b| b.is_ascii_uppercase())
}
/// How often a word that the English list also has (mero, ho) must be seen in Nepali text.
const WELL_USED: u32 = 100;
/// The Nepali of a reviewed word that is not an English one, nor the Devanagari of one (oncology).
fn reviewed(key: &str) -> Option<&'static str> {
    let d = Dictionaries::shared();
    let word = d.lexicon.get(key)?.first().filter(|w| native(w) && !english(key))?;
    let least = if d.known(key) || english_spelling(key).is_some() { WELL_USED } else { fallback::WEIGHTS.min_count_over_generated };
    (d.frequency(word) >= least || (d.everyday(word) && !d.known(key))).then_some(word)
}
/// Words only a Nepali sentence has: whose, who, what, when, where, how much, and the everyday
/// words that open one. Names and nouns (NEPAL, MAYA, GHAR) are left out, because shops, banks
/// and headlines are called by them.
const PLAINLY_NEPALI: [&str; 75] = [
    "मेरो", "मेरा", "मेरी", "हाम्रो", "हाम्रा", "हाम्री", "तिम्रो", "तिम्रा", "तिम्री", "तेरो", "तेरा", "तेरी", "उसको", "उनको", "यसको", "त्यसको", "आफ्नो", "आफ्ना", "आफ्नी",
    "हामी", "तिमी", "तपाईं", "तपाईँ", "उनी", "उहाँ", "यिनी", "मलाई", "हामीलाई", "तिमीलाई", "उसलाई", "उनलाई", "मैले", "तैंले", "तैँले", "उसले", "उनले", "यसले", "त्यसले",
    "कस्तो", "कस्ता", "कस्ती", "यस्तो", "त्यस्तो", "किन", "कति", "कसरी", "कहिले", "कसले", "कसको", "कसलाई", "कहाँ", "यहाँ", "त्यहाँ", "जहाँ", "आज", "भोलि", "हिजो", "अहिले",
    "पहिले", "पछि", "सधैं", "सधैँ", "सबै", "धेरै", "केही", "कोही", "राम्रो", "ठीक", "ठिक", "छिटो", "बिस्तारै", "किनभने", "धन्यवाद", "माफ", "भने",
];
/// How a verb that ends a sentence is written (छ, गर्छु, आयो, हुनुहुन्छ, गर्नुस्, जान्छौँ).
const VERB_ENDINGS: [&str; 22] =
    ["छ", "छु", "छौ", "छौं", "छौँ", "छन्", "छिन्", "छस्", "छैन", "छैनन्", "छैनौ", "छैनौं", "छैनौँ", "यो", "दैन", "दैनन्", "होइन", "थिए", "थिएन", "नुस्", "होला", "एको"];
/// Whether `key` is a reviewed word before an ending and is read that way (nepalma, tapaiko),
/// not a name that only looks like one (sharma, janaki).
fn inflected(key: &str) -> bool {
    !english(key)
        && (3..key.len()).any(|at| {
            let (stem, rest) = key.split_at(at);
            let Some(ending) = fallback::ending(rest).filter(|_| !SHORT_FORMS.contains(&stem.to_ascii_uppercase().as_str())) else { return false };
            reviewed(stem).is_some_and(|stem| plain(key).iter().find(|c| native(c)).and_then(|w| w.strip_suffix(ending)) == Some(stem))
        })
}
/// Whether a word of four or more letters in capitals is sure to be Nepali typed with Caps
/// Lock, whatever is beside it (MERO, CHHAINA, NEPALMA).
fn plainly_nepali(key: &str) -> bool {
    key.len() >= 4 && !SHORT_FORMS.contains(&key.to_ascii_uppercase().as_str()) && (reviewed(key).is_some_and(|w| PLAINLY_NEPALI.contains(&w) || VERB_ENDINGS.iter().any(|e| w.ends_with(e))) || inflected(key))
}
/// A short word that makes a sentence of the Nepali word in capitals before it (ANUP KO GHAR).
fn joins(key: &str) -> bool {
    matches!(key, "ko" | "le" | "lai" | "ho" | "cha")
}
/// Whether a word in capitals is Nepali in a run of them that is (MERO NAAM ANUP DHAKAL HO).
fn nepali_in_run(word: &str) -> bool {
    let key = word.to_ascii_lowercase();
    if !all_capitals(word) || SHORT_FORMS.contains(&word) || unit(word) || word.len() < 2 {
        return false;
    }
    if word.len() < 4 {
        return reviewed(&key).is_some() || fallback::ending(&key).is_some() || matches!(key.as_str(), "ho" | "hau" | "rai" | "oli" | "jha" | "sah");
    }
    // Beside plain Nepali the small letters decide, so a name both languages have converts too
    // (SURESH ACHARYA), when Nepali text uses the word.
    reviewed(&key).is_some()
        || inflected(&key)
        || (!english(&key)
            && plain(&key).iter().find(|c| native(c)).is_some_and(|c| {
                let bare = c.replace('\u{200d}', "");
                Dictionaries::shared().frequency(&bare) >= fallback::WEIGHTS.min_count
                    && (fallback::natural_reading(&key, &bare) || english_spelling(&key) == Some(c.as_str()))
            }))
}
/// Which of `words` are Nepali typed with Caps Lock, and whether a word after them would be in
/// such a run. Words in capitals with only spaces between them are a run: all its Nepali words
/// are written in Nepali when one of them is plainly Nepali, and none otherwise, so a name or a
/// headline is never half written in it (ANUP DHAKAL). `running` says that the word before the
/// last one is in such a run, as `Session::capitals` keeps it.
pub(crate) fn caps_lock(words: &[crate::core::Token], text: &[u16], running: bool) -> (Vec<bool>, bool) {
    let spaces = |from: usize, to: usize| text[from..to].iter().all(|u| *u == 32 || *u == 9);
    // Not part of a longer word the tokenizer split at a letter outside ASCII (ÉMERO).
    let letter = |at: Option<usize>| at.and_then(|at| text.get(at)).is_some_and(|u| *u > 127 && char::from_u32(u32::from(*u)).is_some_and(char::is_alphabetic));
    let part = |w: &crate::core::Token| {
        !w.literal && (all_capitals(&w.text) || caps_slip(&w.text)) && !letter(w.start.checked_sub(1)) && !letter(Some(w.end))
    };
    let mut nepali = vec![false; words.len()];
    let (mut at, mut sure) = (0, false);
    while at < words.len() {
        let first = at;
        at += 1;
        if !part(&words[first]) {
            sure = false;
            continue;
        }
        while at < words.len() && part(&words[at]) && spaces(words[at - 1].end, words[at].start) {
            at += 1;
        }
        let run = &words[first..at];
        let keys: Vec<String> = run.iter().map(|w| w.text.to_ascii_lowercase()).collect();
        sure = (running && at == words.len() && (first == 0 || run.len() > 1))
            || keys.iter().any(|key| plainly_nepali(key))
            || keys.windows(2).any(|pair| joins(&pair[1]) && pair[0].len() >= 4 && reviewed(&pair[0]).is_some());
        if sure {
            for (is, word) in nepali[first..at].iter_mut().zip(run) {
                *is = nepali_in_run(&word.text);
            }
        }
    }
    (nepali, sure && words.last().is_some_and(|w| spaces(w.end, text.len())))
}
/// A short form before a Nepali ending in capitals (TVMA: TV, मा).
fn capital_ending(word: &str) -> Option<(&str, &'static str)> {
    let key = word.to_ascii_lowercase();
    let d = Dictionaries::shared();
    if d.lexicon.contains_key(&key) || d.known(&key) || SHORT_FORMS.contains(&word) {
        return None;
    }
    // Two letters are easily the start of a Nepali word (TUKI is टुकी).
    let first = if known_reading(&key) || word.starts_with("TU") || word.starts_with("KU") || word.starts_with("CS") { 3 } else { 2 };
    (first..word.len().saturating_sub(1)).rev().find_map(|at| SHORT_FORMS.contains(&&word[..at]).then(|| fallback::ending(&key[at..])).flatten().map(|ending| (&word[..at], ending)))
}

// ---- Short forms, units and numbers ---------------------------------------------------

/// A short form or a name with a Nepali ending: the letters kept and the ending in Nepali
/// (ATMma: ATM, मा; iPhoneko: iPhone, को).
pub(crate) fn short_form(word: &str) -> Option<(&str, &'static str)> {
    if !word.is_ascii() || !word.bytes().any(|b| b.is_ascii_uppercase()) {
        return None;
    }
    let caps = word.bytes().take_while(u8::is_ascii_uppercase).count();
    if caps == word.len() {
        return capital_ending(word);
    }
    if caps >= 2 && word.bytes().skip(caps).all(|b| b.is_ascii_lowercase()) {
        let doubled = caps == 2 && matches!(&word[..2], "AA" | "EE" | "II" | "OO" | "UU");
        return if doubled { None } else { Some((&word[..caps], fallback::ending(&word[caps..])?)) };
    }
    if !has_inner_capital(word) || capitals(word) == Capitals::Nepali && !name_with_ending(word) {
        return None;
    }
    split_name(word)
}
/// The longest ending of two or more letters after a name with a capital inside.
fn split_name(word: &str) -> Option<(&str, &'static str)> {
    let last = word.rfind(|c: char| c.is_ascii_uppercase())?;
    // getFile, dataTable: the last part is an English word, not a name with ले or मा.
    if is_able(word) || Dictionaries::shared().known(&word[last..].to_ascii_lowercase()) {
        return None;
    }
    (last + 1..word.len().saturating_sub(1)).find_map(|at| {
        let ending = fallback::ending(&word[at..])?;
        let stem = &word[..at];
        let name = if starts_small(stem) {
            capitals(stem) == Capitals::Name
        } else {
            has_inner_capital(stem) && (Dictionaries::shared().known(&stem.to_ascii_lowercase()) || english_parts(stem))
        };
        name.then_some((stem, ending))
    })
}
/// myTeamko: letters that could be built into Nepali, but the word is a name with an ending
/// and no Nepali word has these letters.
fn name_with_ending(word: &str) -> bool {
    let key = word.to_ascii_lowercase();
    split_name(word).is_some() && !(only_tdn(word) && known_reading(&key)) && !sure(&key) && !agreed(word)
}
/// How a short form with an ending is written, the usual Nepali spelling after the letters.
fn short_form_choices(word: &str) -> Vec<String> {
    let Some((stem, ending)) = short_form(word) else { return vec![] };
    let mut out = vec![format!("{stem}{ending}")];
    if stem.bytes().all(|b| b.is_ascii_uppercase()) {
        let key = stem.to_ascii_lowercase();
        // The spelling the short form has alone (NATO: नाटो).
        let known = english_spelling(&key).is_some() || Dictionaries::shared().lexicon.get(&key).is_some_and(|v| v.iter().any(|w| native(w)));
        let usual = known.then(|| plain_candidates(&key).into_iter().find(|w| native(w))).flatten();
        out.extend(usual.map(|usual| format!("{usual}{ending}")));
    }
    out
}
const UNITS: [&str; 19] =
    ["kg", "gm", "mg", "km", "cm", "mm", "ml", "ltr", "ft", "kb", "mb", "gb", "tb", "kw", "hr", "hrs", "kmph", "mbps", "mah"];
pub(crate) fn unit(word: &str) -> bool {
    word == "mA" || UNITS.contains(&word.to_ascii_lowercase().as_str())
}
const COUNTING: [(&str, &str); 16] = [
    ("ta", "टा"), ("wata", "वटा"), ("vata", "वटा"), ("ota", "ओटा"), ("jana", "जना"), ("baje", "बजे"), ("din", "दिन"), ("barsa", "वर्ष"),
    ("barsha", "वर्ष"), ("mahina", "महिना"), ("ghanta", "घण्टा"), ("patak", "पटक"), ("hajar", "हजार"), ("lakh", "लाख"), ("karod", "करोड"),
    ("rupaiya", "रुपैयाँ"),
];
/// The Nepali written for letters joined to a number: a counting word (5jana) or an ending (2081ko).
pub(crate) fn counted(letters: &str) -> Option<&'static str> {
    if letters == "mA" {
        return None;
    }
    let key = letters.to_ascii_lowercase();
    COUNTING.iter().find(|(r, _)| *r == key).map(|(_, n)| *n).or_else(|| fallback::ending(&key))
}
fn digit(unit: Option<&u16>) -> bool {
    unit.is_some_and(|u| (0x30..=0x39).contains(u) || (0x966..=0x96f).contains(u))
}
/// Two or more letters with no vowel that no Nepali word is read from (hjr). All Nepali writes
/// an English one that has a usual Nepali spelling (dvd) that way.
fn spells_nothing(word: &str, mode: u8) -> bool {
    static CACHE: Cache<String, bool> = OnceLock::new();
    let key = word.to_ascii_lowercase();
    key.len() >= 2
        && key.bytes().all(|b| b.is_ascii_lowercase() && !b"aeiouy".contains(&b))
        && (mode != 2 || english_spelling(&key).is_none())
        && cached(&CACHE, &key, || !plain_candidates(&key).iter().any(|c| common(&key, c)))
}

// ---- The word a signal decides --------------------------------------------------------

/// What the word at `start..end` of `text` is written as when the typing itself says so, or
/// None when the sentence decides. `preferred` is the sentence's choice.
pub(crate) fn decided(word: &str, start: usize, text: &[u16], mode: u8, preferred: &str) -> Option<String> {
    if start > 0 && digit(text.get(start - 1)) && text.get(start - 1).is_some_and(|u| *u < 0x80) {
        if let Some(written) = counted(word) {
            return Some(written.into());
        }
    }
    let after_number = start > 0 && (digit(text.get(start - 1)) || (start > 1 && text[start - 1] == 32 && digit(text.get(start - 2))));
    if word == "Rs" || (after_number && unit(word)) {
        return Some(word.into());
    }
    let short = short_form_choices(word);
    if !short.is_empty() {
        return short.get(usize::from(mode == 2)).or(short.first()).cloned();
    }
    if capitals(word) == Capitals::Nepali || (capital_first(word) && native(preferred)) {
        return crate::core::candidates(word).into_iter().find(|c| native(c));
    }
    spells_nothing(word, mode).then(|| word.into())
}
/// The choices for `word` with its signals applied to `list`, the choices for its letters.
pub(crate) fn applied(word: &str, mut list: Vec<String>) -> Vec<String> {
    let key = word.to_ascii_lowercase();
    // eak follows ek, including एकलाई after एक्लै, so the extra-a spelling offers the same words.
    if let Some(shorter) = extra_a_choices(&key) {
        let mut seen = HashSet::new();
        let mut merged: Vec<String> = shorter.into_iter().filter(|c| native(c) && seen.insert(c.clone())).collect();
        merged.extend(list.into_iter().filter(|c| seen.insert(c.clone())));
        list = merged;
    } else if let (Some(better), Some(at)) = (better(&key), list.iter().position(|c| native(c))) {
        list.retain(|c| *c != better);
        list.insert(at.min(list.len()), better);
    }
    if matches!(key.as_str(), "om" | "aum") && !list.iter().any(|c| c == "ॐ") {
        let at = list.iter().position(|c| native(c)).map_or(0, |at| at + 1);
        list.insert(at, "ॐ".into());
    }
    // A capital T or D at the start says little, as phones write it, so the word it names goes
    // second (Tal: तल, टल).
    let named = match word.as_bytes() {
        [b'T', b'h', ..] => Some('ठ'),
        [b'T', ..] => Some('ट'),
        [b'D', b'h', ..] => Some('ढ'),
        [b'D', ..] => Some('ड'),
        _ => None,
    };
    if let Some(named) = named.filter(|_| word.len() >= 3 && word.bytes().skip(1).all(|b| b.is_ascii_lowercase())) {
        if let Some(first) = list.iter().position(|c| native(c)).filter(|at| !list[*at].starts_with(named)) {
            let fits = |c: &String| c.starts_with(named) && Dictionaries::shared().frequency(c) > 0 && fallback::natural_reading(&key, c);
            if let Some(at) = list.iter().position(fits) {
                let choice = list.remove(at);
                list.insert(first + 1, choice);
            }
        }
    }
    if capital_first(word) {
        let at = list.iter().position(|c| native(c)).unwrap_or(list.len());
        let rest = list.split_off(at);
        list.extend(by_capitals(word, rest));
    }
    let mut short = short_form_choices(word);
    if !short.is_empty() {
        short.extend(list);
        list = unique(short);
    }
    list
}
/// The choices for a word that starts small and is Nepali by its capitals.
pub(crate) fn capital_choices(word: &str) -> Vec<String> {
    let key = word.to_ascii_lowercase();
    let mut list = applied(&key, plain_candidates(&key));
    list.retain(|c| *c != key);
    // A slip of Shift or Caps Lock gives the choices of the small letters.
    if !caps_slip(word) && (only_tdn(word) || agreed(word)) {
        for other in keys(word).iter().skip(1) {
            list.extend(plain_candidates(other).into_iter().filter(|c| native(c)));
        }
        list = by_capitals(word, unique(list));
    }
    list.push(word.into());
    list
}

// ---- Spellings ------------------------------------------------------------------------

/// The Nepali word that goes before the engine's first Nepali choice for the lowercase
/// letters `key`: a respelling that reaches a common word, or a more exact reading.
pub(crate) fn better(key: &str) -> Option<String> {
    static CACHE: Cache<String, Option<String>> = OnceLock::new();
    if key.len() < 3 || key.len() > fallback::MAX_LETTERS || !key.bytes().all(|b| b.is_ascii_lowercase()) {
        return None;
    }
    cached(&CACHE, &key.to_string(), || {
        if key == "chin" {
            return Some("चीन".into());
        }
        // The extra-a spelling can already be first among the plain choices and still lose
        // in a sentence, where the preferred reading is the older एअक्क of eakka.
        if let Some(word) = extra_a_after_e(key) {
            return Some(word);
        }
        let list = plain_candidates(key);
        let first = list.iter().find(|c| native(c))?;
        respelled(key, first).or_else(|| exact(key, first)).filter(|w| w != first)
    })
}
/// The first choice for another spelling of the word, when it is a common Nepali word.
fn reached(key: &str) -> Option<String> {
    plain_candidates(key).into_iter().find(|c| native(c)).filter(|c| common(key, c))
}
/// Chat sometimes writes ए as ea: eak is एक, as eauta is already एउटा. The extra a is
/// dropped only for those two stems, so English ea (each, easy) and एअर stay as they are.
/// The shorter spelling is read with `candidates`, which is safe: ek and euta do not start
/// with eak or eaut, so this does not recurse.
fn extra_a_after_e(key: &str) -> Option<String> {
    extra_a_choices(key).and_then(|list| list.into_iter().find(|c| native(c)))
}
fn extra_a_choices(key: &str) -> Option<Vec<String>> {
    if !(key.starts_with("eak") || key.starts_with("eaut")) {
        return None;
    }
    if Dictionaries::shared().lexicon.contains_key(key) {
        return None;
    }
    let shorter = format!("e{}", &key[2..]);
    let list = crate::core::candidates(&shorter);
    list.iter().find(|c| native(c)).is_some_and(|c| c.starts_with('ए')).then_some(list)
}
fn respelled(key: &str, first: &str) -> Option<String> {
    if let Some(word) = extra_a_after_e(key).filter(|w| w != first) {
        return Some(word);
    }
    if key.contains("gny") {
        if let Some(word) = reached(&key.replace("gny", "gy")).filter(|w| w.contains("ज्ञ")) {
            return Some(word);
        }
    }
    if let Some(at) = key.find("nch").filter(|at| !key[at + 3..].starts_with('h') && english_spelling(key).is_none()) {
        let d = Dictionaries::shared();
        let other = format!("{}nych{}", &key[..at], &key[at + 3..]);
        let mut words: Vec<String> = fallback::modelled(&other).into_iter().map(|(w, _, _)| w).collect();
        words.push(phonetic(key).replace("न्च", "ञ्च"));
        let best = words.into_iter().filter(|w| w.contains("ञ्च") && common(&other, w)).max_by_key(|w| d.frequency(w));
        if let Some(word) = best.filter(|w| d.frequency(w) > d.frequency(first)) {
            return Some(word);
        }
    }
    if common(key, first) {
        return None;
    }
    let bytes = key.as_bytes();
    let consonant = |i: usize| bytes.get(i).is_some_and(|b| !b"aeiou".contains(b));
    let mut other = String::new();
    for (i, c) in key.char_indices() {
        other.push(c);
        if c == 'r' && (i == 0 || consonant(i - 1)) && consonant(i + 1) {
            other.push('i');
        }
    }
    if other != key {
        if let Some(word) = reached(&other).filter(|w| w.contains(['ृ', 'ऋ'])) {
            return Some(word);
        }
    }
    [1, 2].into_iter().find_map(|most| {
        let mut other = String::new();
        let mut rest = key;
        while let Some(c) = rest.chars().next() {
            let run = rest.len() - rest.trim_start_matches(c).len();
            let keep = if run >= 3 && "aeiou".contains(c) { most } else { run };
            other.extend(std::iter::repeat_n(c, keep));
            rest = &rest[run..];
        }
        (other != key).then(|| reached(&other)).flatten()
    })
}
/// `word` with i and u in one length.
fn one_length(word: &str) -> String {
    word.chars().map(|c| match c { 'ी' => 'ि', 'ू' => 'ु', 'ई' => 'इ', 'ऊ' => 'उ', c => c }).collect()
}
/// `word` without what an added h or आ changes.
fn plain_sounds(word: &str) -> String {
    let word = one_length(word).replace('ै', "इ").replace('ौ', "उ").replace('ा', "").replace('आ', "अ");
    word.chars()
        .map(|c| match c {
            'ख' => 'क', 'घ' => 'ग', 'छ' => 'च', 'झ' => 'ज', 'ठ' => 'ट', 'ढ' => 'ड', 'थ' => 'त', 'ध' => 'द', 'फ' => 'प', 'भ' => 'ब',
            c => c,
        })
        .collect()
}
/// A first choice this many times more common keeps its place (कसरी for kesari).
const FAR_MORE: u32 = 4;
/// The most common word that reads every letter as typed, when the first choice is a rarer
/// word with an added h or आ, or no usual reading at all.
fn exact(key: &str, first: &str) -> Option<String> {
    // A typed final a may be आ (gala is गला), so it says nothing about the letters.
    if key.ends_with('a') {
        return None;
    }
    let d = Dictionaries::shared();
    let plain = phonetic(key);
    let typed = one_length(&plain);
    if one_length(first) == typed {
        return None;
    }
    let mut words = plain_candidates(key);
    words.extend(fallback::modelled(key).into_iter().map(|(w, _, _)| w));
    words.push(plain.clone());
    let word = words.into_iter().filter(|w| native(w) && one_length(w) == typed).max_by_key(|w| d.frequency(w))?;
    let (count, before) = (d.frequency(&word), d.frequency(first));
    let reviewed = d.lexicon.get(key).is_some_and(|v| v.iter().any(|w| w == first));
    let changed = !reviewed && plain_sounds(first) == plain_sounds(&plain) && count >= 2 * before && common(key, &word);
    // रक for rok changes a typed vowel. A choice with no reading cost at all (मःमः, गई) was put
    // there by a rule of its own, and an English loan (bus) is not read letter by letter.
    let unread = fallback::reading_cost(key, first).is_some_and(|cost| !fallback::natural_reading(key, first) && cost > 0)
        && english_spelling(key).is_none()
        && before < FAR_MORE * count
        && common(key, &word);
    (changed || unread).then_some(word)
}

/// The spelling a learned word is kept under: a word with a capital after its first letter and
/// at least one small letter keeps its capitals but the first; any other word is lowercase.
pub fn learned_key(word: &str) -> String {
    if !has_inner_capital(word) {
        return word.to_ascii_lowercase();
    }
    let mut key = word.to_string();
    key[..1].make_ascii_lowercase();
    key
}

// ---- Text typed joined ----------------------------------------------------------------

/// The words of joined text that is written in Nepali, by their place in `text`: a pair of
/// sure Nepali words (dai-bhai), or the letters after a number (5jana). None for any other.
pub(crate) fn joined_words<'a>(source: &str, start: usize, text: &'a str) -> Option<Vec<(usize, &'a str)>> {
    let digits = text.len() - text.trim_start_matches(|c: char| c.is_ascii_digit()).len();
    if digits > 0 {
        let word = &text[digits..];
        let joined = source[..start].ends_with(|c: char| c.is_ascii_alphanumeric() || "@_/\\".contains(c));
        return (!joined && word.bytes().all(|b| b.is_ascii_alphabetic()) && counted(word).is_some()).then(|| vec![(digits, word)]);
    }
    // A path keeps the full stops after it (chha/chhaina.).
    let pair = text.trim_end_matches('.');
    if !pair.contains(['-', '/']) || !pair.bytes().all(|b| b.is_ascii_alphabetic() || b"-/".contains(&b)) {
        return None;
    }
    let after = &source[start + pair.len()..];
    let name = after.trim_start_matches('.').starts_with(|c: char| c.is_ascii_alphanumeric()) && after.starts_with('.');
    let touches = |c: char| c.is_alphanumeric() || "/~\\@-_".contains(c);
    if name || after.starts_with(touches) || source[..start].ends_with(|c| touches(c) || c == '.') {
        return None;
    }
    let mut at = 0;
    let words: Vec<(usize, &str)> = pair
        .split(['-', '/'])
        .map(|word| {
            let place = at;
            at += word.len() + 1;
            (place, word)
        })
        .collect();
    words.iter().all(|(_, word)| sure(word)).then_some(words)
}

// ---- chori ----------------------------------------------------------------------------

/// Whether `written` is a verb that takes चोरी before it: a form of गर्नु, or theft happening.
pub(crate) fn theft_verb(written: &str) -> bool {
    let word = written.replace('\u{200d}', "");
    matches!(word.as_str(), "भयो" | "हुन्छ" | "भएको" | "हुने") || (word.starts_with("गर") && !["गरिब", "गरीब", "गरिमा", "गरम", "गरुड", "गरल", "गर्भ", "गर्मी", "गर्व", "गर्दन", "गर्जन", "गर्त"].iter().any(|w| word.starts_with(w)))
}
/// Whether the word before chori says whose or which daughter: a possessive, a number word or
/// a word for her place in the family (mero, uski, euta, kanchhi).
pub(crate) fn daughters(typed: &str, written: &str) -> bool {
    typed.ends_with("ro")
        || ["को", "की", "का"].iter().any(|e| written.ends_with(e))
        || matches!(written, "मेरी" | "तिम्री" | "हाम्री" | "तेरी" | "आफ्नी" | "सानी" | "ठूली" | "जेठी" | "माइली" | "साइँली" | "काइँली" | "कान्छी" | "राम्री" | "एक्ली")
        || number_word(typed)
}
/// Whether the word before chin counts moments (ek, kehi, aadha).
pub(crate) fn counts_moments(typed: &str, written: &str) -> bool {
    number_word(typed) || matches!(written, "एक" | "एकै" | "केही" | "यस" | "त्यस" | "यही" | "त्यही" | "हरेक" | "प्रत्येक" | "आधा" | "छिन")
}
/// A number word that counts people (euta, dui).
pub(crate) fn number_word(word: &str) -> bool {
    matches!(
        word,
        "ek" | "euta" | "eutaa" | "euti" | "yauta" | "yeuta" | "dui" | "duita" | "duiti" | "duiwata" | "tin" | "teen" | "tinta" | "tinwata" | "char" | "charwata" | "charta" | "panch"
            | "panchwata" | "chha" | "saat" | "sat" | "aath" | "nau" | "das"
    )
}
