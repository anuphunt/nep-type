//! Suggestions for Roman spellings the dictionary has no entry for.
//!
//! A Roman word can be read many ways: `a` may be अ or आ, `t` may be त or ट,
//! two consonants may or may not form a conjunct. Every reading has a cost.
//! `known` searches the readings cheapest-first and keeps those that are real
//! words in the bundled spelling inventory. `raw` returns the cheapest readings
//! without consulting the inventory, for words it does not contain.
use crate::dictionary::Dictionaries;
use std::{
    cmp::Reverse,
    collections::{BinaryHeap, HashMap},
    sync::{Mutex, OnceLock},
};

type Options = &'static [(&'static str, u32)];

/// Cost of a reading that ordinary Nepali romanization rarely intends.
const UNUSUAL: u32 = 20;
const HALANT_INITIAL: u32 = 0;
const HALANT_GLIDE: u32 = 2;
const HALANT_MID: u32 = 0;
const BARE_INITIAL: u32 = 12;
const BARE_GLIDE: u32 = 7;
const BARE_MID: u32 = 3;
const ANUSVARA: u32 = 1;
const CHANDRABINDU: u32 = 4;
const DOUBLE_AS_SINGLE: u32 = 3;
/// `dd` typed for द्ध, as in "shradda" for श्रद्धा. Costs more than the literal द्द of "mudda".
const DD_AS_DDHA: u32 = 3;
/// `nj` typed for ञ्ज, as in "sanjal" for सञ्जाल. Costs more than the literal न्ज of "injin".
const NJ_AS_NYANJA: u32 = 2;
/// A final e that is not pronounced, as in "kane" → केन.
const FINAL_SILENT_E: u32 = 20;
const YA_AFTER_I: u32 = 3;
const YA_AFTER_OTHER: u32 = 18;
const WA_AFTER_U: u32 = 3;
const SPLIT_DIGRAPH: u32 = 5;
const FINAL_HALANT: u32 = 8;
/// A vowel letter written directly after another vowel.
const HIATUS: u32 = 2;
/// "aau" is आउ, not अ followed by औ.
const HIATUS_AFTER_INHERENT: u32 = 6;
/// A chandrabindu nobody typed, as in "jadai" for जाँदै.
const UNTYPED_CANDRA: u32 = 5;
/// "ye" after a vowel written as the vowel ए, as in "gaye" for गए.
const YE_AS_E: u32 = 3;
/// m written as ं before य, र, ल, व, श, स or ह, as in "samvidhan" for संविधान.
const ANUSVARA_BEFORE_GLIDE: u32 = 2;
/// न written before a velar instead of ङ or a nasal mark.
const DENTAL_BEFORE_VELAR: u32 = 3;
/// x read as छ where no vowel follows, as in "garxn".
const X_AS_CHHA: u32 = 6;
/// x read as क्स before a vowel at the start of a word or after a consonant, where
/// chat Nepali means छ (xa, garxu).
const X_BEFORE_VOWEL: u32 = 3;
/// How much cheaper a direct reading must be than a known word to be listed
/// before it. Unusual readings cost 20 or more, so a known word that needs one
/// gives way to a clean direct reading; the inventory lacks some everyday words.
const KNOWN_BONUS: u32 = 19;
/// Stop once readings cost this much more than the best word found.
const MARGIN: u32 = 30;
const SEARCH_LIMIT: usize = 6000;
const BEAM_WIDTH: usize = 12;
pub(crate) const MAX_LETTERS: usize = 40;
/// Inputs this short are letters or syllables; the trusted list does not reorder them.
pub(crate) const SHORT_INPUT: usize = 3;
const GLIDES: &str = "रयवल";

fn consonant(chunk: &[u8]) -> Option<Options> {
    Some(match chunk {
        b"ksh" => &[("क्ष", 0)],
        // "shh" may be typed for ष, but it also occurs in compounds (desh + haru), so it
        // is only an extra reading, never forced.
        b"shh" => &[("ष", 3)],
        b"chh" => &[("छ", 0), ("च्छ", 8)],
        b"tch" => &[("च", 4)],
        b"kh" => &[("ख", 0)],
        b"gh" => &[("घ", 0)],
        b"ch" => &[("च", 0), ("छ", 4)],
        b"jh" => &[("झ", 0)],
        b"th" => &[("थ", 0), ("ठ", 3)],
        b"dh" => &[("ध", 0), ("ढ", 3)],
        b"ph" => &[("फ", 0)],
        b"bh" => &[("भ", 0)],
        b"sh" => &[("श", 0), ("ष", 3)],
        b"ng" => &[("ङ", 2)],
        b"ny" => &[("ञ", 6)],
        b"gy" => &[("ज्ञ", 0)],
        b"jn" => &[("ज्ञ", 0)],
        b"gn" => &[("ज्ञ", 4)],
        b"ck" => &[("क", 0)],
        b"rh" => &[("ढ", 6)],
        b"wh" => &[("व", 2)],
        b"k" => &[("क", 0)],
        b"g" => &[("ग", 0)],
        b"c" => &[("क", 1), ("स", 6), ("च", 7)],
        b"j" => &[("ज", 0)],
        b"t" => &[("त", 0), ("ट", 3)],
        b"d" => &[("द", 0), ("ड", 3)],
        b"n" => &[("न", 0), ("ण", 4), ("ङ", 5)],
        b"p" => &[("प", 0)],
        b"b" => &[("ब", 0), ("व", 6)],
        b"m" => &[("म", 0)],
        b"y" => &[("य", 0)],
        b"r" => &[("र", 0)],
        b"l" => &[("ल", 0)],
        b"w" => &[("व", 0)],
        b"v" => &[("व", 0), ("भ", 20)],
        b"s" => &[("स", 0), ("श", 4), ("ष", 8), ("ज", 21)],
        b"h" => &[("ह", 0)],
        b"f" => &[("फ", 0)],
        b"q" => &[("क", 0)],
        b"x" => &[("क्स", 0), ("छ", X_AS_CHHA), ("क्ष", 6)],
        b"z" => &[("ज", 0)],
        _ => return None,
    })
}

/// Vowel signs after a consonant, then the independent forms.
fn vowel(chunk: &[u8]) -> Option<(Options, Options)> {
    Some(match chunk {
        b"aa" => (&[("ा", 0)], &[("आ", 0)]),
        b"ai" => (
            &[("ै", 0), ("ाइ", 3), ("ाई", 3), ("ाय", 8), ("े", 24)],
            &[("ऐ", 0), ("आइ", 3), ("आई", 3)],
        ),
        b"au" => (&[("ौ", 0), ("ाउ", 3), ("ाऊ", 6), ("ो", 22)], &[("औ", 0), ("आउ", 3)]),
        b"ee" | b"ii" => (&[("ी", 0), ("ि", 4)], &[("ई", 0), ("इ", 4)]),
        b"oo" | b"uu" => (&[("ू", 0), ("ु", 2)], &[("ऊ", 0), ("उ", 2)]),
        b"ei" => (&[("ै", 5)], &[("ऐ", 5)]),
        b"ou" => (&[("ौ", 3), ("ाउ", 6), ("ु", 20)], &[("औ", 3)]),
        b"ea" => (&[("ी", 6)], &[("ई", 6)]),
        b"ie" => (&[("ी", 5), ("ाइ", 20)], &[]),
        b"ri" => (&[("ृ", 4)], &[("ऋ", 4)]),
        b"ey" => (&[("े", 3), ("ी", 4)], &[("ए", 3)]),
        b"ay" => (&[("े", 4)], &[("ए", 4)]),
        b"ew" => (&[("्यू", 20), ("्यु", 20)], &[]),
        b"ye" => (&[], &[("ए", YE_AS_E)]),
        b"a" => (&[("", 0), ("ा", 4), ("े", 24), ("्या", 26)], &[("अ", 0), ("आ", 3), ("ए", 24)]),
        b"i" => (&[("ि", 0), ("ी", 3), ("ाइ", 24)], &[("इ", 0), ("ई", 2), ("आइ", 24)]),
        b"u" => (
            &[("ु", 0), ("ू", 3), ("", 24), ("्यु", 22), ("्यू", 22)],
            &[("उ", 0), ("ऊ", 3), ("अ", 24)],
        ),
        b"e" => (&[("े", 0), ("", 22), ("ि", 22)], &[("ए", 0), ("इ", 22)]),
        b"o" => (&[("ो", 0), ("", 20), ("ा", 24)], &[("ओ", 0)]),
        b"y" => (&[("ी", 5)], &[]),
        _ => return None,
    })
}

/// What the output ends with.
#[derive(Clone, Copy, PartialEq, Eq, PartialOrd, Ord)]
enum Last {
    Start,
    /// A consonant written from the first letter of the word.
    First,
    Consonant,
    Vowel,
    /// The unwritten vowel of a consonant, typed as "a".
    Inherent,
    VowelI,
    VowelU,
    Nasal,
    Halant,
}

struct Step {
    next: usize,
    text: String,
    cost: u32,
    /// The output ends in a consonant that still carries its inherent vowel.
    pending: bool,
    last: Last,
}

fn is_vowel_last(last: Last) -> bool {
    matches!(last, Last::Vowel | Last::Inherent | Last::VowelI | Last::VowelU)
}

/// Every way to read the letters starting at `i`.
fn steps(word: &[u8], i: usize, pending: bool, last: Last, out: &mut Vec<Step>) {
    let n = word.len();
    let after_consonant = matches!(last, Last::First | Last::Consonant);
    // A chandrabindu after a vowel, before a consonant, that was not typed.
    if i > 0 && i < n && !pending && is_vowel_last(last) && !b"aeiouy".contains(&word[i]) {
        out.push(Step { next: i, text: "ँ".into(), cost: UNTYPED_CANDRA, pending: false, last: Last::Nasal });
    }
    for size in [3, 2, 1] {
        if i + size > n {
            continue;
        }
        let chunk = &word[i..i + size];
        let end = i + size == n;
        if let Some(options) = consonant(chunk) {
            for &(dev, base) in options {
                let mut cost = base;
                if chunk == b"c" && i + 1 < n && b"eiy".contains(&word[i + 1]) {
                    // Before e, i and y the letter c usually sounds like s.
                    match dev {
                        "स" => cost -= 5,
                        "क" => cost += 5,
                        _ => {}
                    }
                }
                if chunk == b"x" && i + 1 < n && b"aeiou".contains(&word[i + 1]) {
                    // Nepali chat writes छ as x before a vowel at the start of a word or
                    // after a consonant: xa, xoro, garxas. Between vowels x is usually
                    // English क्स (taxi, dixon, laxer), so छ is not offered there.
                    let chat = i == 0 || !b"aeiouy".contains(&word[i - 1]);
                    match dev {
                        "छ" if !chat => continue,
                        "छ" => cost = 0,
                        "क्स" if chat => cost += X_BEFORE_VOWEL,
                        _ => {}
                    }
                }
                if chunk == b"n" {
                    let velar = !end && b"kg".contains(&word[i + 1]);
                    match dev {
                        "न" if velar => cost += DENTAL_BEFORE_VELAR,
                        "ङ" if !velar => cost = UNUSUAL,
                        _ => {}
                    }
                }
                if chunk == b"h" && i > 0 && b"kgcjtdpbsh".contains(&word[i - 1]) && after_consonant {
                    cost += SPLIT_DIGRAPH;
                }
                if pending {
                    let glide = GLIDES.contains(dev.chars().next().unwrap());
                    let initial = last == Last::First;
                    // The infinitive ending -नु always joins its stem: बुझ्नु, गर्नु.
                    let infinitive = chunk == b"n" && &word[i + 1..] == b"u";
                    let (halant, bare) = if infinitive {
                        (0, UNUSUAL)
                    } else if initial {
                        (HALANT_INITIAL, BARE_INITIAL)
                    } else if glide {
                        (HALANT_GLIDE, BARE_GLIDE)
                    } else {
                        (HALANT_MID, BARE_MID)
                    };
                    out.push(Step { next: i + size, text: format!("्{dev}"), cost: cost + halant, pending: true, last: Last::Consonant });
                    out.push(Step { next: i + size, text: dev.into(), cost: cost + bare, pending: true, last: Last::Consonant });
                } else {
                    let last = if i == 0 { Last::First } else { Last::Consonant };
                    out.push(Step { next: i + size, text: dev.into(), cost, pending: true, last });
                }
            }
        }
        // A doubled letter may stand for a single consonant, as in "cotton".
        if size == 2 && chunk[0] == chunk[1] && consonant(chunk).is_none() {
            if let Some(options) = consonant(&chunk[..1]) {
                for &(dev, base) in options {
                    let cost = base + DOUBLE_AS_SINGLE;
                    if pending {
                        out.push(Step { next: i + 2, text: format!("्{dev}"), cost: cost + HALANT_MID, pending: true, last: Last::Consonant });
                        out.push(Step { next: i + 2, text: dev.into(), cost: cost + BARE_MID, pending: true, last: Last::Consonant });
                    } else {
                        out.push(Step { next: i + 2, text: dev.into(), cost, pending: true, last: Last::Consonant });
                    }
                }
            }
        }
        // Chat spelling writes conjuncts with fewer letters than the Sanskrit cluster:
        // dd for द्ध (shradda, yudda) and nj for ञ्ज (anjali, sanjal). The literal
        // readings stay, so मुद्दा and इन्जिन keep their own letters. An English word
        // keeps its usual Nepali spelling (budd is बड, judd is जड).
        let english_word = std::str::from_utf8(word).ok().is_some_and(|w| Dictionaries::shared().known(w));
        if size == 2 && !english_word && (chunk == b"dd" || chunk == b"nj") {
            let (dev, cost) = if chunk == b"dd" { ("द्ध", DD_AS_DDHA) } else { ("ञ्ज", NJ_AS_NYANJA) };
            if pending {
                let glide = GLIDES.contains(dev.chars().next().unwrap());
                let initial = last == Last::First;
                let (halant, bare) = if initial {
                    (HALANT_INITIAL, BARE_INITIAL)
                } else if glide {
                    (HALANT_GLIDE, BARE_GLIDE)
                } else {
                    (HALANT_MID, BARE_MID)
                };
                out.push(Step { next: i + 2, text: format!("्{dev}"), cost: cost + halant, pending: true, last: Last::Consonant });
                out.push(Step { next: i + 2, text: dev.into(), cost: cost + bare, pending: true, last: Last::Consonant });
            } else {
                let last = if i == 0 { Last::First } else { Last::Consonant };
                out.push(Step { next: i + 2, text: dev.into(), cost, pending: true, last });
            }
        }
        if let Some((matra, independent)) = vowel(chunk).filter(|_| chunk != b"ye" || is_vowel_last(last)) {
            let final_letter = chunk[size - 1];
            let vowel_last = if b"iey".contains(&final_letter) {
                Last::VowelI
            } else if b"uo".contains(&final_letter) {
                Last::VowelU
            } else {
                Last::Vowel
            };
            for &(dev, base) in if pending { matra } else { independent } {
                let mut cost = base;
                if !pending && last != Last::Start && chunk != b"ye" {
                    cost += if last == Last::Inherent { HIATUS_AFTER_INHERENT } else { HIATUS };
                }
                if end {
                    // Word-final vowels are usually written long, and a final e is often silent.
                    match (chunk, dev) {
                        (b"a", "ा") => cost = 1,
                        (b"i", "ी") => cost = 0,
                        (b"i", "ि") => cost = 1,
                        (b"e", "") => cost = FINAL_SILENT_E,
                        _ => {}
                    }
                }
                let last = if dev.is_empty() && chunk == b"a" { Last::Inherent } else { vowel_last };
                out.push(Step { next: i + size, text: dev.into(), cost, pending: false, last });
            }
            // A vowel after a vowel may be joined by य or व, as in "tapia" → टापिया.
            if !pending
                && is_vowel_last(last)
                && matches!(chunk, b"a" | b"aa" | b"o" | b"u" | b"e" | b"oo")
            {
                let mut glides = vec![("य", if last == Last::VowelI { YA_AFTER_I } else { YA_AFTER_OTHER })];
                if last == Last::VowelU && matches!(chunk, b"a" | b"aa" | b"e") {
                    glides.push(("व", WA_AFTER_U));
                }
                for (glide, glide_cost) in glides {
                    for &(dev, base) in matra {
                        if dev.chars().count() <= 1 {
                            out.push(Step {
                                next: i + size,
                                text: format!("{glide}{dev}"),
                                cost: base + glide_cost,
                                pending: dev.is_empty(),
                                last: if dev.is_empty() { Last::Consonant } else { Last::Vowel },
                            });
                        }
                    }
                }
            }
        }
        // n (or m before a labial) written as a nasal mark instead of a letter.
        if size == 1
            && i > 0
            && (after_consonant || is_vowel_last(last))
            && !end
            && !b"aeiouynm".contains(&word[i + 1])
            && (chunk == b"n" || (chunk == b"m" && b"pbf".contains(&word[i + 1])))
        {
            out.push(Step { next: i + 1, text: "ं".into(), cost: ANUSVARA, pending: false, last: Last::Nasal });
            out.push(Step { next: i + 1, text: "ँ".into(), cost: CHANDRABINDU, pending: false, last: Last::Nasal });
        }
        if size == 1 && chunk == b"m" && i > 0 && is_vowel_last(last) && !end && b"yrlvwsh".contains(&word[i + 1]) {
            out.push(Step { next: i + 1, text: "ं".into(), cost: ANUSVARA_BEFORE_GLIDE, pending: false, last: Last::Nasal });
        }
    }
}

/// Readings of `word` that `member` accepts, cheapest first. `prefix` prunes readings
/// no accepted word can start with.
fn search(word: &str, want: usize, member: impl Fn(&str) -> bool, prefix: impl Fn(&str) -> bool) -> Vec<(u32, String)> {
    let letters = word.as_bytes();
    let mut heap = BinaryHeap::new();
    heap.push(Reverse((0u32, 0usize, String::new(), false, Last::Start)));
    let mut found: Vec<(u32, String)> = Vec::new();
    let mut best = None;
    let mut next = Vec::new();
    let mut visited = 0;
    while let Some(Reverse((cost, i, out, pending, last))) = heap.pop() {
        if visited >= SEARCH_LIMIT || best.is_some_and(|b| cost > b + MARGIN) {
            break;
        }
        visited += 1;
        if i == letters.len() {
            if found.iter().all(|(_, word)| word != &out) && member(&out) {
                found.push((cost, out));
                best.get_or_insert(cost);
                if found.len() >= want {
                    break;
                }
            }
            continue;
        }
        next.clear();
        steps(letters, i, pending, last, &mut next);
        for step in next.drain(..) {
            let text = format!("{out}{}", step.text);
            if !prefix(&text) {
                continue;
            }
            if step.next == letters.len() && step.pending {
                let closed = format!("{text}्");
                if member(&closed) {
                    heap.push(Reverse((cost + step.cost + FINAL_HALANT, step.next, closed, false, Last::Halant)));
                }
            }
            heap.push(Reverse((cost + step.cost, step.next, text, step.pending, step.last)));
        }
    }
    found
}

/// Inventory words that `word` can be read as, most likely first.
pub fn known(word: &str, want: usize) -> Vec<(u32, String)> {
    let d = Dictionaries::shared();
    search(word, want, |w| d.spelled(w), |p| d.spelling_starts(p))
}

/// Trusted-list words that `word` can be read as, cheapest reading first, with counts.
pub fn trusted(word: &str, want: usize) -> Vec<(u32, String, u32)> {
    let d = Dictionaries::shared();
    search(word, want, |w| d.frequency(w) > 0, |p| d.trusted_starts(p))
        .into_iter()
        .map(|(cost, w)| {
            let count = d.frequency(&w);
            (cost, w, count)
        })
        .collect()
}

/// How many Nepali word beginnings are read from unfinished letters, cheapest first.
const OPENINGS: usize = 16;
/// Extra cost of taking the last letter as the start of a two-letter one: dek for देख.
const UNFINISHED_LETTER: u32 = 4;
/// Extra cost of an h left out between a and i, as it is said: baini for बहिनी.
const DROPPED_H: u32 = 4;
/// Shortest English word whose Nepali spelling may begin a longer word; a shorter one is
/// mostly the start of some Nepali word instead.
const LOAN_LETTERS: usize = 4;
/// Extra cost of reading the first letters as an English word.
const LOAN: u32 = 2;
/// `text` with ङ् or ञ् for each ं before a letter of their class, as Wikipedia mostly
/// writes them: संचालन as सञ्चालन.
fn formal_nasals(text: &str) -> String {
    let mut out = String::new();
    let mut rest = text.chars().peekable();
    while let Some(c) = rest.next() {
        match (c, rest.peek()) {
            ('ं', Some('क'..='घ')) => out.push_str("ङ्"),
            ('ं', Some('च'..='झ')) => out.push_str("ञ्"),
            _ => out.push(c),
        }
    }
    out
}
/// The Nepali word beginnings that the unfinished Roman `word` can be read as, with costs.
pub fn openings(word: &str) -> Vec<(u32, String)> {
    if word.is_empty() || word.len() > MAX_LETTERS || !word.bytes().all(|b| b.is_ascii_lowercase()) {
        return vec![];
    }
    let d = Dictionaries::shared();
    let begins = |p: &str| d.trusted_starts(p) || d.everyday_starts(p);
    // The nasal is written before the letter that decides its class, so ं alone may go on.
    let starts = |p: &str| begins(p) || (p.contains('ं') && begins(&formal_nasals(p.trim_end_matches('ं'))));
    // A last c is nearly always the start of ch.
    let mut found = if word.ends_with('c') { vec![] } else { search(word, OPENINGS, starts, starts) };
    if word.ends_with(['k', 'g', 'c', 'j', 't', 'd', 'p', 'b', 's']) {
        let more = search(&format!("{word}h"), OPENINGS, starts, starts);
        found.extend(more.into_iter().map(|(cost, w)| (cost + UNFINISHED_LETTER, w)));
    }
    if let Some(at) = word.find("ai").filter(|_| word.len() < MAX_LETTERS) {
        let more = search(&format!("{}h{}", &word[..=at], &word[at + 1..]), OPENINGS, starts, starts);
        found.extend(more.into_iter().map(|(cost, w)| (cost + DROPPED_H, w)));
    }
    found.retain(|(cost, _)| *cost < UNUSUAL);
    // An English word that Nepali text uses starts with its Nepali spelling, also with more
    // letters after it: motor and motorsai are मोटर and मोटरसाइ, for मोटरसाइकल.
    for end in LOAN_LETTERS..=word.len() {
        let Some(loan) = crate::core::english_spelling(&word[..end]).filter(|w| d.frequency(w) >= MIN_STEM) else { continue };
        let joined = |p: &str| starts(&format!("{loan}{p}"));
        for (cost, w) in search(&word[end..], OPENINGS, joined, joined) {
            let opening = format!("{loan}{w}");
            if cost + LOAN < UNUSUAL && found.iter().all(|(_, seen)| *seen != opening) {
                found.push((cost + LOAN, opening));
            }
        }
    }
    for at in 0..found.len() {
        let formal = formal_nasals(&found[at].1);
        if found.iter().all(|(_, w)| *w != formal) && begins(&formal) {
            found.push((found[at].0, formal));
        }
    }
    found
}
/// `word` without the postposition or plural joined to its end, if it has one.
pub fn without_ending(word: &str) -> Option<&str> {
    ENDINGS.iter().chain(std::iter::once(&PLURAL)).find_map(|(ending, _)| word.strip_suffix(ending)).filter(|stem| !stem.is_empty())
}

/// Whether `target` is an ordinary reading of `word`, one that needs no unusual step.
pub fn natural_reading(word: &str, target: &str) -> bool {
    reading_cost(word, target).is_some_and(|cost| cost < UNUSUAL)
}

/// The cost of reading `word` as `target`, if the reading rules allow it at all.
pub fn reading_cost(word: &str, target: &str) -> Option<u32> {
    search(word, 1, |w| w == target, |p| target.starts_with(p)).first().map(|(cost, _)| *cost)
}

/// How a reading's cost trades against how common its word is.
#[derive(Clone, Copy, Debug)]
pub struct Weights {
    /// Cost units one step of natural-log frequency is worth.
    pub frequency: f64,
    /// Cost given to a generated dictionary entry the reading rules cannot reach.
    pub generated: u32,
    /// Fewest appearances for a word to count as trusted.
    pub min_count: u32,
    /// Fewest appearances for a trusted word to go before a generated entry, which
    /// already carries typing knowledge; Wikipedia has few chat verbs.
    pub min_count_over_generated: u32,
    /// How many times more common than the generated entry it must be. Wikipedia has few
    /// first-person verbs, so आएन (didn't come) must not replace आएँ (came) on a 20-to-6 count.
    pub ratio_over_generated: u32,
}
/// Calibrated on the reviewed dictionary entries (see evaluation/wordlist/), never on
/// the test sets.
pub const WEIGHTS: Weights = Weights { frequency: 4.0, generated: 12, min_count: 5, min_count_over_generated: 20, ratio_over_generated: 10 };

fn score(cost: u32, count: u32, weights: &Weights) -> f64 {
    let bonus = if count >= weights.min_count { weights.frequency * (count as f64).ln() } else { 0.0 };
    cost as f64 - bonus
}

/// Trusted words `word` can be read as, best score first, as (score, word, count).
pub fn trusted_ranked(word: &str, weights: &Weights) -> Vec<(f64, String, u32)> {
    if word.is_empty() || word.len() > MAX_LETTERS || !word.bytes().all(|b| b.is_ascii_lowercase()) {
        return vec![];
    }
    let mut out: Vec<(f64, String, u32)> = trusted(word, 10)
        .into_iter()
        .filter(|(_, _, count)| *count >= weights.min_count)
        .map(|(cost, w, count)| (score(cost, count, weights), w, count))
        .collect();
    out.sort_by(|a, b| a.0.partial_cmp(&b.0).unwrap());
    out
}

/// Nepali postpositions and endings typed joined to a word, with their Roman spellings.
/// हरू also stacks with the others (हरूलाई, हरूको).
const ENDINGS: &[(&str, &[&str])] = &[
    ("लाई", &["lai", "laai"]),
    ("को", &["ko"]),
    ("का", &["ka", "kaa"]),
    ("की", &["ki", "kee"]),
    ("ले", &["le"]),
    ("मा", &["ma", "maa"]),
    ("बाट", &["bata", "baata", "baat"]),
    ("सँग", &["sanga", "saga", "sang"]),
    ("सँगै", &["sangai", "sagai"]),
    ("सित", &["sita"]),
    ("देखि", &["dekhi"]),
    ("सम्म", &["samma"]),
    ("द्वारा", &["dwara", "dvara", "dwaara", "duwara"]),
    ("मध्ये", &["madhye"]),
    ("माथि", &["mathi", "maathi"]),
    ("मुनि", &["muni"]),
    ("बीच", &["bich", "beech"]),
    ("भित्र", &["bhitra"]),
    ("बाहिर", &["bahira", "baahira"]),
    ("तिर", &["tira"]),
    ("पछि", &["pachhi", "pachi"]),
    ("बारे", &["bare", "baare"]),
    ("जस्तो", &["jasto"]),
    ("भन्दा", &["bhanda"]),
];
const PLURAL: (&str, &[&str]) = ("हरू", &["haru", "haroo"]);
/// Fewest appearances for a trusted word to serve as the stem of a joined word.
const MIN_STEM: u32 = 20;

fn endings() -> &'static [(String, String)] {
    static ALL: OnceLock<Vec<(String, String)>> = OnceLock::new();
    ALL.get_or_init(|| {
        let mut all = Vec::new();
        for (dev, romans) in ENDINGS.iter().chain(std::iter::once(&PLURAL)) {
            for roman in *romans {
                all.push((roman.to_string(), dev.to_string()));
            }
        }
        for plural in PLURAL.1 {
            for (dev, romans) in ENDINGS {
                for roman in *romans {
                    all.push((format!("{plural}{roman}"), format!("{}{dev}", PLURAL.0)));
                }
            }
        }
        all
    })
}

/// The Nepali spelling of a joined ending typed on its own (lai is लाई, haruko is हरूको).
pub fn ending(roman: &str) -> Option<&'static str> {
    endings().iter().find(|(r, _)| r == roman).map(|(_, dev)| dev.as_str())
}

/// Whether `text` is a joined ending in Nepali letters (को, हरूको).
pub fn is_ending(text: &str) -> bool {
    endings().iter().any(|(_, dev)| dev == text)
}

/// The joined endings in Nepali letters.
pub fn ending_forms() -> impl Iterator<Item = &'static str> {
    endings().iter().map(|(_, dev)| dev.as_str())
}

/// How often the trusted list has `word` with one joined ending removed (घरहरूमा → घर),
/// or 0 when `word` does not end in one or the stem is not a trusted word.
pub fn stem_count(word: &str) -> u32 {
    let d = Dictionaries::shared();
    endings()
        .iter()
        .filter_map(|(_, dev)| word.strip_suffix(dev.as_str()))
        .filter(|stem| stem.chars().count() >= 2)
        .map(|stem| d.frequency(stem))
        .max()
        .unwrap_or(0)
}

/// A word the lists do not hold whole, read as a known word plus endings typed joined to
/// it: "sansthanharuko" as संस्थान + हरूको. The stem is a reviewed entry or a trusted word
/// seen at least 20 times; the endings come from a fixed table.
pub fn compound(word: &str) -> Option<String> {
    if word.len() < 5 || word.len() > MAX_LETTERS || !word.bytes().all(|b| b.is_ascii_lowercase()) {
        return None;
    }
    static CACHE: OnceLock<Mutex<HashMap<String, Option<String>>>> = OnceLock::new();
    let cache = CACHE.get_or_init(Default::default);
    if let Some(hit) = cache.lock().unwrap().get(word) {
        return hit.clone();
    }
    let d = Dictionaries::shared();
    let mut best: Option<(f64, usize, String)> = None;
    for (roman, dev) in endings() {
        let Some(stem) = word.strip_suffix(roman.as_str()) else { continue };
        if stem.len() < 3 {
            continue;
        }
        let reviewed = d.lexicon.get(stem).and_then(|v| v.iter().find(|s| crate::core::native(s))).cloned();
        // An English stem written the Nepali way: "officebata" is अफिस + बाट. A stem that
        // is not a common English word is read as a Nepali word first (mitra is मित्र).
        let loan = crate::core::english_spelling(stem);
        let common = loan.filter(|_| d.english_common(stem));
        let found = match reviewed.or(common.map(str::to_string)) {
            Some(spelling) => Some((-1000.0, spelling)),
            None => trusted_ranked(stem, &WEIGHTS)
                .into_iter()
                .find(|(_, w, count)| *count >= MIN_STEM && respects_typing(stem, w) && natural_reading(stem, w))
                .map(|(score, w, _)| (score, w))
                .or_else(|| loan.filter(|w| d.frequency(w) >= MIN_STEM).map(|w| (-1000.0, w.to_string()))),
        };
        if let Some((score, spelling)) = found {
            let better = best.as_ref().map_or(true, |(s, len, _)| score < *s || (score == *s && roman.len() > *len));
            if better {
                best = Some((score, roman.len(), format!("{spelling}{dev}")));
            }
        }
    }
    let result = best.map(|(_, _, w)| w);
    let mut cache = cache.lock().unwrap();
    if cache.len() >= 4096 {
        cache.clear();
    }
    cache.insert(word.to_string(), result.clone());
    result
}

/// Whether `nepali` keeps what the typist spelled out on purpose: every ii, ee, uu or oo
/// as a long vowel and every doubled consonant as a joined pair ("kk" as क्क).
pub(crate) fn respects_typing(roman: &str, nepali: &str) -> bool {
    let doubled = roman.as_bytes().windows(2).any(|w| w[0] == w[1] && !b"aeiouhy".contains(&w[0]));
    keeps_long_vowels(roman, nepali) && (!doubled || nepali.contains('्'))
}

/// Whether `nepali` keeps a final au that was typed, as anything but the single ो (batau is
/// बताउ, not बाटो).
fn keeps_final_au(roman: &str, nepali: &str) -> bool {
    !roman.ends_with("au") || !nepali.trim_end_matches(['ँ', 'ं', 'ः']).ends_with('ो')
}

/// Whether `nepali` has a long vowel for every ii, ee, uu or oo that was typed. The
/// spelling model is held to this alone: in the names it mostly decides, a doubled
/// consonant is English spelling (miller is मिलर), not a joined pair.
fn keeps_long_vowels(roman: &str, nepali: &str) -> bool {
    let r = roman.as_bytes();
    let pairs = |a: &[u8]| r.windows(2).filter(|w| w == &a).count();
    let has = |set: &str| nepali.chars().filter(|c| set.contains(*c)).count();
    has("ीई") >= pairs(b"ii") + pairs(b"ee") && has("ूऊ") >= pairs(b"uu") + pairs(b"oo")
}

/// The trusted word that should come before `current`, the spelling that would otherwise
/// be first (a generated entry or the plain reading), when it scores better.
pub fn promoted(word: &str, current: &str, generated: bool) -> Option<String> {
    static CACHE: OnceLock<Mutex<HashMap<(String, String), Option<String>>>> = OnceLock::new();
    let cache = CACHE.get_or_init(Default::default);
    let key = (word.to_string(), current.to_string());
    if let Some(hit) = cache.lock().unwrap().get(&key) {
        return hit.clone();
    }
    let weights = &WEIGHTS;
    // Letters and syllables keep the plain typing rules (ka is क, kaa is का).
    if word.len() <= SHORT_INPUT {
        return None;
    }
    let result = trusted_ranked(word, weights)
        .into_iter()
        .find(|(_, w, _)| respects_typing(word, w) && (keeps_final_au(word, w) || Dictionaries::shared().known(word)))
        .and_then(|(best, w, count)| {
            if w == current {
                return None;
            }
            let d = Dictionaries::shared();
            // A generated entry already carries typing knowledge, so a trusted word replaces it
            // only on strong evidence.
            let current_count = d.frequency(current);
            if generated && (count < weights.min_count_over_generated || count < weights.ratio_over_generated * current_count.max(1)) {
                return None;
            }
            let cost = reading_cost(word, current).unwrap_or(weights.generated);
            let cost = if generated { cost.min(weights.generated) } else { cost };
            (best < score(cost, d.frequency(current), weights)).then_some(w)
        });
    let mut cache = cache.lock().unwrap();
    if cache.len() >= 4096 {
        cache.clear();
    }
    cache.insert(key, result.clone());
    result
}

/// The most likely readings of `word`, whether or not they are known words.
pub fn raw(word: &str, want: usize) -> Vec<(u32, String)> {
    let letters = word.as_bytes();
    let mut beams: Vec<Vec<(u32, String, bool, Last)>> = vec![Vec::new(); letters.len() + 1];
    beams[0].push((0, String::new(), false, Last::Start));
    let mut next = Vec::new();
    for i in 0..letters.len() {
        let mut beam = std::mem::take(&mut beams[i]);
        beam.sort();
        beam.truncate(BEAM_WIDTH);
        for (cost, out, pending, last) in beam {
            next.clear();
            steps(letters, i, pending, last, &mut next);
            for step in next.drain(..) {
                beams[step.next].push((cost + step.cost, format!("{out}{}", step.text), step.pending, step.last));
            }
        }
    }
    let mut finished = std::mem::take(&mut beams[letters.len()]);
    finished.sort();
    let mut result: Vec<(u32, String)> = Vec::new();
    for (cost, out, _, _) in finished {
        if !out.is_empty() && result.iter().all(|(_, word)| word != &out) {
            result.push((cost, out));
            if result.len() >= want {
                break;
            }
        }
    }
    result
}

/// Suggestions for a lowercase Roman word. When the dictionary already covers
/// the word, only known words are added as extra alternatives.
pub fn suggestions(word: &str, covered: bool) -> Vec<String> {
    if word.is_empty() || word.len() > MAX_LETTERS || !word.bytes().all(|b| b.is_ascii_lowercase()) {
        return vec![];
    }
    static CACHE: OnceLock<Mutex<HashMap<(String, bool), Vec<String>>>> = OnceLock::new();
    let cache = CACHE.get_or_init(Default::default);
    let key = (word.to_string(), covered);
    if let Some(hit) = cache.lock().unwrap().get(&key) {
        return hit.clone();
    }
    let words = known(word, 4);
    let result: Vec<String>;
    if covered {
        // Only add alternatives that are ordinary readings of the letters.
        result = words.into_iter().filter(|(cost, _)| *cost < UNUSUAL).take(3).map(|(_, word)| word).collect();
    } else {
        // Known words come first unless a direct reading is far more likely,
        // which happens when the intended word is not in the inventory.
        let mut ranked: Vec<(u32, usize, String)> = words
            .into_iter()
            .enumerate()
            .map(|(order, (cost, word))| (cost, order, word))
            .collect();
        for (order, (cost, reading)) in raw(word, 3).into_iter().enumerate() {
            if ranked.iter().all(|(_, _, word)| word != &reading) {
                // English words are respelled by sound, so unusual readings are expected.
                let bonus = if Dictionaries::shared().known(word) { 1000 } else { KNOWN_BONUS };
                ranked.push((cost + bonus, 4 + order, reading));
            }
        }
        ranked.sort();
        result = ranked.into_iter().take(5).map(|(_, _, word)| word).collect();
    }
    let mut cache = cache.lock().unwrap();
    if cache.len() >= 4096 {
        cache.clear();
    }
    cache.insert(key, result.clone());
    result
}

/// How much one step of natural-log frequency in the trusted list adds to a modelled
/// spelling's score, and how much the frequency of its stem (the word without a joined
/// ending) adds. Fitted on the validation split of the source pairs with the benchmark's
/// words hidden from the dictionary (engine/examples/chooser_pool.rs), never on a test set.
const MODEL_FREQUENCY: f64 = 2.0;
const MODEL_STEM: f64 = 0.25;
/// Inputs shorter than this are letters and syllables and keep the plain typing rules.
const MODEL_MIN_LETTERS: usize = 3;

/// A spelling this much less likely than the model's best (in natural-log units) is a
/// loose reading of the letters and cannot win on being a common word (ark is not एक).
const MODEL_MARGIN: f64 = 8.0;
/// A spelling within this much of the model's best counts as the model's own choice.
const MODEL_OWN: f64 = 1.0;

/// When the model's best spelling is less likely than this per typed letter, the input is
/// not something it knows (chat spellings such as garxas, or random letters), and its
/// guess goes first only when the trusted list knows the word.
const MODEL_FLOOR: f64 = 4.0;

/// Whether `word` is a possible Nepali spelling: every vowel sign and halant follows a
/// consonant, and every nasal mark follows a consonant or vowel.
fn well_formed(word: &str) -> bool {
    #[derive(PartialEq, Clone, Copy)]
    enum Kind {
        Start,
        Consonant,
        Vowel,
        Sign,
        Halant,
        Mark,
    }
    let mut last = Kind::Start;
    for c in word.chars() {
        last = match c {
            'क'..='ह' | '\u{958}'..='\u{95f}' => Kind::Consonant,
            'अ'..='औ' | 'ॠ' => Kind::Vowel,
            '\u{93c}' if last == Kind::Consonant => Kind::Consonant,
            '\u{93e}'..='\u{94c}' | '\u{962}' | '\u{963}' if last == Kind::Consonant => Kind::Sign,
            '\u{94d}' if last == Kind::Consonant => Kind::Halant,
            'ँ' | 'ं' | 'ः' if matches!(last, Kind::Consonant | Kind::Vowel | Kind::Sign) => Kind::Mark,
            '\u{200c}' | '\u{200d}' if last == Kind::Halant => Kind::Halant,
            _ => return false,
        };
    }
    last != Kind::Start
}

/// The likeliest Nepali spellings of a word no list covers, best first, as (word, whether
/// the trusted list knows it or it is a trusted word with endings joined, whether the
/// model alone would have chosen it). The spelling model proposes them; the plain
/// reading, trusted words and joined-ending readings compete on the model's score plus
/// how common they are.
pub fn modelled(word: &str) -> Vec<(String, bool, bool)> {
    if word.len() < MODEL_MIN_LETTERS || word.len() > MAX_LETTERS || !word.bytes().all(|b| b.is_ascii_lowercase()) {
        return vec![];
    }
    let Some(model) = crate::translit::Model::shared() else { return vec![] };
    // A single syllable (kshtra is क्ष्त्र) is a spelled-out sound and keeps the typing rules.
    if unicode_segmentation::UnicodeSegmentation::graphemes(crate::core::phonetic(word).as_str(), true).count() < 2 {
        return vec![];
    }
    static CACHE: OnceLock<Mutex<HashMap<String, Vec<(String, bool, bool)>>>> = OnceLock::new();
    let cache = CACHE.get_or_init(Default::default);
    if let Some(hit) = cache.lock().unwrap().get(word) {
        return hit.clone();
    }
    let d = Dictionaries::shared();
    // The model never undoes what was typed on purpose (ii is ी) or writes an impossible
    // spelling.
    let mut pool: Vec<(Option<i32>, String, bool)> = model
        .decode(word, 16, 8)
        .into_iter()
        .filter(|(_, w)| keeps_long_vowels(word, w) && well_formed(w))
        .map(|(score, w)| (Some(score), w, false))
        .collect();
    let sure = !word.contains('x') && pool.first().is_some_and(|(score, _, _)| score.unwrap_or(0) as f64 / crate::translit::SCALE >= -MODEL_FLOOR * word.len() as f64);
    let joined = compound(word);
    let others = std::iter::once(crate::core::phonetic(word))
        .chain(trusted_ranked(word, &WEIGHTS).into_iter().take(3).map(|(_, w, _)| w))
        .chain(joined.clone());
    for (at, w) in others.enumerate() {
        // The typed reading (first here) always stands; a listed word must keep what was
        // typed on purpose, as the model's own spellings must.
        if (at == 0 || respects_typing(word, &w)) && pool.iter().all(|(_, seen, _)| seen != &w) {
            pool.push((model.score(word, &w), w, false));
        }
    }
    let top = pool.iter().filter_map(|(score, _, _)| *score).max().unwrap_or(0) as f64 / crate::translit::SCALE;
    let mut ranked: Vec<(f64, String, bool, bool)> = pool
        .into_iter()
        .filter_map(|(score, w, _)| {
            let likely = score? as f64 / crate::translit::SCALE;
            if top - likely > MODEL_MARGIN {
                return None;
            }
            let count = d.frequency(&w);
            let stem = stem_count(&w);
            let total = likely + MODEL_FREQUENCY * (count as f64).ln_1p() + MODEL_STEM * (stem as f64).ln_1p();
            let trusted = count >= WEIGHTS.min_count || (stem >= MIN_STEM && joined.as_ref() == Some(&w));
            Some((total, w, trusted, top - likely < MODEL_OWN))
        })
        .collect();
    ranked.sort_by(|a, b| b.0.partial_cmp(&a.0).unwrap().then_with(|| a.1.cmp(&b.1)));
    let mut result: Vec<(String, bool, bool)> = ranked.into_iter().take(5).map(|(_, w, trusted, own)| (w, trusted, own)).collect();
    if !sure && !result.first().is_some_and(|(_, trusted, _)| *trusted) {
        // Not sure: the typed reading stays first and the model's guesses follow it.
        let plain = crate::core::phonetic(word);
        result.retain(|(w, _, _)| w != &plain);
        result.insert(0, (plain, false, false));
    }
    let mut cache = cache.lock().unwrap();
    if cache.len() >= 4096 {
        cache.clear();
    }
    cache.insert(word.to_string(), result.clone());
    result
}

/// How much better than a generated entry a trusted word must score to replace it.
const MODEL_OVER_GENERATED: f64 = 2.0;

/// How many times more common than a generated entry a trusted word must be to replace it.
const MODEL_OVER_COUNT: u32 = 2;

/// Whether two spellings differ only in vowel length (ि and ी, ु and ू) or in how a nasal
/// before a consonant is written (ं, ङ्, ञ्, ण्, न्, म्): two ways to write one word.
fn same_word(a: &str, b: &str) -> bool {
    fn plain(word: &str) -> String {
        let chars: Vec<char> = word.chars().collect();
        let mut out = String::with_capacity(word.len());
        let mut i = 0;
        while i < chars.len() {
            match chars[i] {
                'ी' => out.push('ि'),
                'ू' => out.push('ु'),
                'ई' => out.push('इ'),
                'ऊ' => out.push('उ'),
                'ङ' | 'ञ' | 'ण' | 'न' | 'म' if chars.get(i + 1) == Some(&'्') && chars.get(i + 2).is_some_and(|c| ('क'..='ह').contains(c)) => {
                    out.push('ं');
                    i += 1;
                }
                c => out.push(c),
            }
            i += 1;
        }
        out
    }
    plain(a) == plain(b)
}

/// The trusted word that should replace `current`, a generated entry. An entry Nepali
/// text never uses gives way to a word the spelling model reads the letters as clearly
/// more readily; an entry it does use gives way only to another spelling of the same
/// word that is at least twice as common (najikko is नजिकको, not नजीकको).
pub fn overrules(word: &str, current: &str) -> Option<String> {
    if word.len() < MODEL_MIN_LETTERS || word.len() > MAX_LETTERS || !word.bytes().all(|b| b.is_ascii_lowercase()) {
        return None;
    }
    let d = Dictionaries::shared();
    let current_count = d.frequency(current);
    let model = crate::translit::Model::shared()?;
    let score = |likely: i32, w: &str| likely as f64 / crate::translit::SCALE + MODEL_FREQUENCY * (d.frequency(w) as f64).ln_1p() + MODEL_STEM * (stem_count(w) as f64).ln_1p();
    let bar = score(model.score(word, current)?, current) + MODEL_OVER_GENERATED;
    let mut pool: Vec<(i32, String)> = model.decode(word, 16, 8).into_iter().filter(|(_, w)| keeps_long_vowels(word, w) && well_formed(w)).collect();
    let top = pool.first()?.0;
    for w in trusted_ranked(word, &WEIGHTS).into_iter().take(3).map(|(_, w, _)| w).chain(compound(word)) {
        if respects_typing(word, &w) && pool.iter().all(|(_, seen)| seen != &w) {
            if let Some(likely) = model.score(word, &w) {
                pool.push((likely, w));
            }
        }
    }
    pool.into_iter()
        .filter(|(likely, w)| {
            w != current
                && (top - likely) as f64 / crate::translit::SCALE <= MODEL_MARGIN
                && d.frequency(w) >= WEIGHTS.min_count.max(MODEL_OVER_COUNT * current_count)
                // An entry Nepali text uses gives way only to another spelling of the same word.
                && (current_count == 0 || same_word(w, current))
        })
        .map(|(likely, w)| (score(likely, &w), w))
        .filter(|(total, _)| *total > bar)
        .max_by(|a, b| a.0.partial_cmp(&b.0).unwrap().then_with(|| b.1.cmp(&a.1)))
        .map(|(_, w)| w)
}

/// The spelling of `current` with one more chandrabindu, when Nepali text uses it more
/// often than `current` itself (thau is ठाउँ, hidna is हिँड्न): a nasal vowel is rarely
/// typed out.
pub fn nasalised(word: &str, current: &str) -> Option<String> {
    if word.len() < MODEL_MIN_LETTERS || word.len() > MAX_LETTERS || !word.bytes().all(|b| b.is_ascii_lowercase()) {
        return None;
    }
    let d = Dictionaries::shared();
    let chars: Vec<char> = current.chars().collect();
    let carries = |c: char| matches!(c, 'क'..='ह' | 'अ'..='औ' | '\u{93e}'..='\u{94c}');
    let follows = |c: Option<&char>| c.is_none_or(|c| !matches!(c, '\u{93c}'..='\u{94d}' | 'ँ' | 'ं' | 'ः'));
    let floor = d.frequency(current).max(WEIGHTS.min_count - 1);
    (0..chars.len())
        .filter(|i| carries(chars[*i]) && follows(chars.get(i + 1)))
        .map(|i| chars[..=i].iter().chain(std::iter::once(&'ँ')).chain(chars[i + 1..].iter()).collect::<String>())
        .map(|w| (d.frequency(&w), w))
        .filter(|(count, _)| *count > floor)
        .max_by(|a, b| a.0.cmp(&b.0).then_with(|| b.1.cmp(&a.1)))
        .map(|(_, w)| w)
}

/// `current` with ए in place of ये after a vowel, when that is a word the lists know and
/// `current` is not (sukayeka is सुकाएका): Nepali writes these verb forms with ए.
pub fn glide_dropped(current: &str) -> Option<String> {
    let d = Dictionaries::shared();
    if !current.contains("ये") || d.frequency(current) > 0 {
        return None;
    }
    let chars: Vec<char> = current.chars().collect();
    let mut out = String::with_capacity(current.len());
    let mut changed = false;
    let mut i = 0;
    while i < chars.len() {
        if chars[i] == 'य' && chars.get(i + 1) == Some(&'े') && i > 0 && matches!(chars[i - 1], 'ा' | 'ि' | 'ी' | 'ु' | 'ू' | 'ो' | 'आ' | 'इ' | 'उ' | 'ओ') {
            out.push('ए');
            changed = true;
            i += 2;
        } else {
            out.push(chars[i]);
            i += 1;
        }
    }
    (changed && (d.frequency(&out) > 0 || (d.spelled(&out) && !d.spelled(current)))).then_some(out)
}
