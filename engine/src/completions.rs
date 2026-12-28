//! Whole words for a word that is not fully typed yet: नमस्ते after `namas`.
//!
//! Completions are kept apart from the choices in `core::candidates`. Those are spellings
//! of what was typed and the first one is what Space writes; a completion is a guess at
//! what comes next, so a keyboard inserts one only when the person taps it.
use crate::{core, dictionary::Dictionaries, fallback, signals};
use std::collections::HashMap;

/// Shorter inputs start too many words for a guess to be worth showing.
const MIN_LETTERS: usize = 3;
/// A completion weaker than this is an unusual reading or a rare word (comp: सोमपाल).
const MIN_WEIGHT: f64 = 20.0;
/// Fewest appearances in the trusted list, which has misspellings among its rarest words.
const MIN_COUNT: u32 = 5;
/// Wikipedia has few chat words (नमस्ते 48, परिवर्तन 2020), so a word from the reviewed
/// everyday list counts as if it appeared this many more times.
const EVERYDAY_BONUS: u32 = 1000;
/// Smallest share of everything the typed letters could become for the best word to be worth
/// showing, and for a second word beside it.
const MIN_SHARE: f64 = 0.08;
const SECOND_SHARE: f64 = 0.03;
/// How much a reading's cost counts against how common the word is; higher counts it less.
/// The letters are only a beginning here, so a common word may need a less usual reading
/// than it would as a choice: kanch is कान्छा before कंचनपुर.
const READING: f64 = 7.0;
const MOST: usize = 2;
/// A word used this many times more with को, का or की than alone is really the को word:
/// people write गरिरहेको, hardly ever गरिरहे.
const FORM_LEADS: f64 = 3.0;

/// Chat words are shorter than Wikipedia's official words and place names (प्रश्न and प्रशासनिक,
/// कान्छा and कञ्चनजङ्घा), so a word counts this much less for each letter or sign still to come.
const LONGER: f64 = 0.94;
/// A last ं on a word written this many times more without it is a slip: किनभनें for किनभने.
const STRAY_NASAL: u32 = 10;

/// The spelling `word` is counted for: its stem without a joined ending (नेपालको), or the
/// noun of an official adjective (प्रशासनिक).
fn stem(word: &str) -> Option<&str> {
    fallback::without_ending(word).or_else(|| word.strip_suffix("िक").filter(|noun| !noun.is_empty()))
}

/// Words spelled alike but for marks people and Wikipedia mix up: काठमाडौँ and काठमाडौं,
/// तपाईं and तपाई. Other last nasals stay apart: सकिन and सकिनँ are two words.
fn alike(word: &str) -> String {
    let word = core::everyday(word);
    let bare = word.trim_end_matches(['ँ', 'ं']);
    let word = if bare.ends_with('ई') { bare } else { &word };
    word.chars()
        .map(|c| match c {
            'ँ' => 'ं',
            'ी' => 'ि',
            'ू' => 'ु',
            'आ' => 'ा',
            'इ' | 'ई' => 'ि',
            'उ' | 'ऊ' => 'ु',
            'श' | 'ष' => 'स',
            'व' => 'ब',
            c => c,
        })
        .collect()
}

/// `word` as the engine writes it when it is typed whole: ं for ङ and ञ before a letter
/// (संघ, संचालन), त्व for त्त्व, and the everyday ठूलो, रुप and सहर.
fn respelled(word: &str) -> String {
    let mut out = String::new();
    let mut rest = word.chars().peekable();
    while let Some(c) = rest.next() {
        let nasal = matches!(c, 'ङ' | 'ञ') && {
            let mut next = rest.clone();
            next.next() == Some('्') && next.next().is_some_and(|n| if c == 'ङ' { ('क'..='घ').contains(&n) } else { ('च'..='झ').contains(&n) })
        };
        if nasal {
            rest.next();
            out.push('ं');
        } else {
            out.push(c);
        }
    }
    let out = out.replace("त्त्व", "त्व");
    for stem in core::EVERYDAY_STEMS {
        let start: String = out.chars().take(stem.chars().count()).collect();
        if alike(&start) == alike(stem) {
            return core::eyelash(&format!("{stem}{}", &out[start.len()..]));
        }
    }
    core::eyelash(&out)
}

/// Likely whole words that start with the Roman letters in `input`, best first, or none
/// when nothing is likely enough. Never a word the choices for `input` already hold.
/// `mode` is the typing mode: 0 Nepali + EN, 1 English (no completions), 2 All Nepali.
pub fn completions(input: &str, mode: u8) -> Vec<String> {
    if mode == 1 || input.len() < MIN_LETTERS || !input.bytes().all(|b| b.is_ascii_alphabetic()) || input == input.to_uppercase() {
        return vec![];
    }
    // Names and code with a capital inside (iPhone, getData) stay as typed.
    if signals::capitals(input) != signals::Capitals::Unfinished && core::tokens(input).first().is_none_or(|t| t.literal) {
        return vec![];
    }
    let key = input.to_lowercase();
    let d = Dictionaries::shared();
    if mode == 0 && d.stays_english(&key) {
        return vec![];
    }
    // What each word weighs: how common it is, less for a reading that is a stretch.
    let mut weights: HashMap<&str, f64> = HashMap::new();
    let mut whole = 0.0;
    for (cost, opening) in fallback::openings(&key) {
        // A typed "a" is the vowel inside the last consonant (nama: नम), so a word with
        // another vowel there (नमि) does not start this way; ai and au may still follow.
        let inherent = key.ends_with('a') && opening.ends_with(|c| ('क'..='ह').contains(&c));
        for (word, count) in d.starting_with(&opening) {
            let next = word[opening.len()..].chars().next();
            if inherent && next.is_some_and(|c| ('ा'..='्').contains(&c) && !"ैौ".contains(c)) {
                continue;
            }
            let everyday = d.everyday(word);
            if (count < MIN_COUNT && !everyday) || crate::dictionary::non_nepali(word) || crate::dictionary::held_out(word) {
                continue;
            }
            if !everyday && word.strip_suffix('ं').is_some_and(|bare| d.frequency(bare) >= STRAY_NASAL * count) {
                continue;
            }
            let common = count + if everyday { EVERYDAY_BONUS } else { 0 };
            let left = word[opening.len()..].chars().count();
            let weight = common as f64 * (-(cost as f64) / READING).exp() * LONGER.powi(left as i32);
            if word.len() == opening.len() {
                whole += weight;
            } else {
                let best = weights.entry(word).or_default();
                *best = best.max(weight);
            }
        }
    }
    let total = whole + weights.values().sum::<f64>();
    // नेपालको and नेपालमा are also typed through नेपाल, so they count for it.
    let mut stems = weights.clone();
    for (word, weight) in &weights {
        let mut form = *word;
        while let Some(stem) = stem(form) {
            if let Some(all) = stems.get_mut(stem) {
                *all += weight;
            }
            form = stem;
        }
    }
    // कान्छा, कान्छी and कान्छो are one word for a man, a woman or a thing: the most common
    // of them counts for all three. Names of places have no such forms.
    for (word, own) in &weights {
        let Some(bare) = word.strip_suffix(['ा', 'ी', 'ो']) else { continue };
        let forms = ["ा", "ी", "ो"].map(|e| weights.get(format!("{bare}{e}").as_str()).copied().unwrap_or(0.0));
        if forms.iter().all(|n| *n > 0.0 && n <= own) {
            *stems.get_mut(word).unwrap() += forms.iter().sum::<f64>() - own;
        }
    }
    // Where को is part of the word itself, the को form takes the stem's place.
    for (word, own) in &weights {
        let form = |ending| weights.get_key_value(format!("{word}{ending}").as_str()).map(|(w, n)| (*w, *n));
        let Some((lead, count)) = form("को") else { continue };
        if count + form("का").map_or(0.0, |f| f.1) + form("की").map_or(0.0, |f| f.1) > FORM_LEADS * own {
            let all = stems.remove(word).unwrap_or_default();
            stems.insert(lead, all);
        }
    }
    let mut ranked: Vec<(&str, f64)> = stems.into_iter().filter(|(_, w)| *w >= MIN_WEIGHT && *w >= SECOND_SHARE * total).collect();
    ranked.sort_by(|a, b| b.1.total_cmp(&a.1).then(a.0.cmp(b.0)));
    if ranked.first().is_none_or(|(_, w)| *w < MIN_SHARE * total) {
        return vec![];
    }
    let mut seen: Vec<String> = core::candidates(input).iter().map(|c| alike(c)).collect();
    let mut out: Vec<String> = Vec::new();
    let ranked = signals::fitting(input, ranked.into_iter().map(|(w, _)| w.to_string()).collect());
    for word in &ranked {
        let same = alike(word);
        let shown = stem(word).is_some_and(|stem| out.iter().any(|w| w == stem));
        if shown || seen.contains(&same) {
            continue;
        }
        seen.push(same);
        out.push(respelled(word));
        if out.len() == MOST {
            break;
        }
    }
    out
}
