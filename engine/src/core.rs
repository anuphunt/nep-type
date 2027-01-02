use crate::{dictionary::Dictionaries, fallback};
use regex::Regex;
use serde::{Deserialize, Serialize};
use std::{
    collections::{HashMap, HashSet},
    sync::OnceLock,
};
use unicode_segmentation::UnicodeSegmentation;

pub fn native(s: &str) -> bool {
    s.chars().any(|c| ('\u{0900}'..='\u{097f}').contains(&c))
}
pub fn unique(values: impl IntoIterator<Item = String>) -> Vec<String> {
    let mut seen = HashSet::new();
    values
        .into_iter()
        .filter(|s| !s.is_empty() && seen.insert(s.clone()))
        .collect()
}
pub fn units(s: &str) -> usize {
    s.encode_utf16().count()
}
#[derive(Clone, Debug, Serialize, Deserialize, PartialEq, Eq)]
pub struct Token {
    pub text: String,
    pub start: usize,
    pub end: usize,
    pub literal: bool,
}
#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct Choice {
    pub token: Token,
    pub preferred: String,
    pub uncertain: bool,
}
#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct Word {
    #[serde(flatten)]
    pub token: Token,
    pub value: String,
    #[serde(rename = "outputStart")]
    pub output_start: usize,
    #[serde(rename = "outputEnd")]
    pub output_end: usize,
}
#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct Rendered {
    pub text: String,
    pub words: Vec<Word>,
}
use crate::my_words::MyWords;
use crate::signals::{self, keeps_inner_capital};
pub fn tokens(source: &str) -> Vec<Token> {
    static RE: OnceLock<Regex> = OnceLock::new();
    let re=RE.get_or_init(||Regex::new(r#"(?s:```(?:.*?```|.*\z))|(?i:https?://[^\s]+|www\.[^\s]+|[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,})|(?m:`[^`\n]*(?:`|$))|(?:[A-Za-z0-9._~\-]+/)+[A-Za-z0-9._~\-]+|[A-Za-z_][A-Za-z0-9_]*(?:\.[A-Za-z_][A-Za-z0-9_]*)+|(?:[A-Za-z_][A-Za-z0-9_]*[0-9_][A-Za-z0-9_]*|[0-9]+[A-Za-z_][A-Za-z0-9_]*)|[a-z]+[A-Z][A-Za-z]*|[A-Za-z]+(?:['’_-][A-Za-z]+)+|[A-Za-z]+"#).unwrap());
    let mut byte = 0;
    let mut offset = 0;
    re.find_iter(source)
        .flat_map(|m| {
            offset += units(&source[byte..m.start()]);
            let start = offset;
            let text = m.as_str();
            offset += units(text);
            byte = m.end();
            if let Some(words) = signals::joined_words(source, m.start(), text) {
                return words
                    .into_iter()
                    .map(|(at, word)| Token { text: word.into(), start: start + at, end: start + at + word.len(), literal: false })
                    .collect::<Vec<_>>();
            }
            let mixed = keeps_inner_capital(text) || source[..m.start()].ends_with('@');
            vec![Token {
                text: text.into(),
                start,
                end: offset,
                literal: mixed
                    || text.contains("://")
                    || text.to_lowercase().starts_with("www.")
                    || text
                        .chars()
                        .any(|c| "@`'’-_./".contains(c) || c.is_numeric()),
            }]
        })
        .collect()
}
pub fn phonetic(input: &str) -> String {
    let consonants = [
        ("ksh", "क्ष"),
        ("chh", "छ"),
        ("gy", "ज्ञ"),
        ("jn", "ज्ञ"),
        ("kh", "ख"),
        ("gh", "घ"),
        ("ch", "च"),
        ("jh", "झ"),
        ("th", "थ"),
        ("dh", "ध"),
        ("ph", "फ"),
        ("bh", "भ"),
        ("sh", "श"),
        ("ng", "ङ"),
        ("ny", "ञ"),
        ("k", "क"),
        ("g", "ग"),
        ("c", "च"),
        ("j", "ज"),
        ("t", "त"),
        ("d", "द"),
        ("n", "न"),
        ("p", "प"),
        ("b", "ब"),
        ("m", "म"),
        ("y", "य"),
        ("r", "र"),
        ("l", "ल"),
        ("w", "व"),
        ("v", "व"),
        ("s", "स"),
        ("h", "ह"),
        ("f", "फ"),
        ("q", "क"),
        ("x", "क्स"),
        ("z", "ज"),
    ];
    let vowels = [
        ("aa", "आ", "ा"),
        ("ai", "ऐ", "ै"),
        ("au", "औ", "ौ"),
        ("ee", "ई", "ी"),
        ("ii", "ई", "ी"),
        ("oo", "ऊ", "ू"),
        ("uu", "ऊ", "ू"),
        ("a", "अ", ""),
        ("i", "इ", "ि"),
        ("u", "उ", "ु"),
        ("e", "ए", "े"),
        ("o", "ओ", "ो"),
    ];
    let text = input.to_lowercase();
    let mut s = text.as_str();
    let mut out = String::new();
    let starts = |s: &str, key: &str| {
        s.starts_with(key)
            && (s.len() == key.len() || s.grapheme_indices(true).any(|(i, _)| i == key.len()))
    };
    while !s.is_empty() {
        if let Some((key, value)) = consonants.iter().find(|(key, _)| starts(s, key)) {
            // Nepali chat writes छ as x before a vowel at the start of a word or after a
            // consonant: xa, xoro, garxas. Between vowels it is English क्स: taxi, dixon.
            let after_vowel = text[..text.len() - s.len()]
                .chars()
                .last()
                .is_some_and(|c| "aeiouy".contains(c));
            let chha = *key == "x" && !after_vowel && vowels.iter().any(|(v, _, _)| starts(&s[1..], v));
            out.push_str(if chha { "छ" } else { value });
            s = &s[key.len()..];
            if let Some((key, _, value)) = vowels.iter().find(|(key, _, _)| starts(s, key)) {
                out.push_str(value);
                s = &s[key.len()..];
            } else if consonants.iter().any(|(key, _)| starts(s, key)) {
                out.push('्');
            }
        } else if let Some((key, value, _)) = vowels.iter().find(|(key, _, _)| starts(s, key)) {
            out.push_str(value);
            s = &s[key.len()..];
        } else {
            let ch = s.graphemes(true).next().unwrap();
            out.push_str(ch);
            s = &s[ch.len()..];
        }
    }
    out
}
/// Endings that show a Devanagari stem is a verb: the trusted list must hold the stem with
/// some of them (जा: जाने, जाएको; गर: गर्ने, गरेको) before a future form is built from it.
pub(crate) const VOWEL_STEM_ENDINGS: [&str; 12] = ["नु", "ने", "न", "एको", "एका", "एर", "ए", "यो", "इन्छ", "उँछ", "उँदै", "उने"];
pub(crate) const CONSONANT_STEM_ENDINGS: [&str; 10] = ["्नु", "्ने", "्न", "ेको", "ेका", "ेर", "े", "्यो", "्छ", "्दै"];
/// How often the verb behind a stem appears, counting its common forms.
pub(crate) const VERB_EVIDENCE: u32 = 10;

/// The verb whose dictionary form is typed `stem` + nu or `stem` + unu, if Nepali text uses
/// it: its Devanagari stem and whether that stem ends in a consonant (गर्नु → गर, true;
/// जानु → जा, false). The stem must look like one (it has a vowel: chuli and mula are not
/// verbs), and the verb must show up in the trusted list with at least two of its common
/// endings, so बिजुली and other look-alikes are left alone.
fn typed_verb_stem(stem: &str) -> Option<(String, bool)> {
    if stem.len() < 2 || !stem.contains(['a', 'e', 'i', 'o', 'u']) || !stem.is_ascii() {
        return None;
    }
    let d = Dictionaries::shared();
    let mut best: Option<(u32, String, bool)> = None;
    // A long aa may be typed for the short one in the dictionary form (aamla, aunu → आउनु).
    let stems = [stem.to_string(), stem.replace("aa", "a")];
    for infinitive in stems.iter().flat_map(|s| [format!("{s}nu"), format!("{s}unu")]) {
        let spellings = d.lexicon.get(&infinitive).cloned().unwrap_or_default().into_iter().chain(d.intentional(&infinitive));
        for spelling in spellings {
            // उनु and a vowel sign before नु leave a vowel stem (सुनाउनु → सुना, जानु → जा);
            // ्नु leaves a consonant stem (गर्नु → गर).
            let (verb, consonant) = if let Some(v) = spelling.strip_suffix("उनु") {
                (v.to_string(), false)
            } else if let Some(v) = spelling.strip_suffix("्नु") {
                (v.to_string(), true)
            } else if let Some(v) = spelling.strip_suffix("नु").filter(|v| v.chars().last().is_some_and(|c| ('\u{093e}'..='\u{094c}').contains(&c))) {
                (v.to_string(), false)
            } else {
                continue;
            };
            let endings: &[&str] = if consonant { &CONSONANT_STEM_ENDINGS } else { &VOWEL_STEM_ENDINGS };
            let counts: Vec<u32> = endings.iter().map(|e| d.frequency(&format!("{verb}{e}"))).collect();
            let evidence: u32 = counts.iter().sum();
            // Two different verb endings, so one look-alike word (बेन, a name) is not enough.
            let forms = counts.iter().filter(|n| **n > 0).count();
            if forms >= 2 && evidence >= VERB_EVIDENCE && best.as_ref().is_none_or(|(n, _, _)| evidence > *n) {
                best = Some((evidence, verb, consonant));
            }
        }
    }
    best.map(|(_, verb, consonant)| (verb, consonant))
}

/// A first-person future verb typed the chat way, built from the verb's dictionary form:
/// jaula → जाउँला, jauli → जाउँली, garula → गरुँला, and the slang jamla → जाम्ला.
pub fn future_form(key: &str) -> Option<String> {
    let (stem, ending) = ["ula", "uli", "mla"].iter().find_map(|e| key.strip_suffix(e).map(|s| (s, *e)))?;
    let (verb, consonant) = typed_verb_stem(stem)?;
    let form = match (ending, consonant) {
        ("ula", false) => format!("{verb}उँला"),
        ("uli", false) => format!("{verb}उँली"),
        ("ula", true) => format!("{verb}ुँला"),
        ("uli", true) => format!("{verb}ुँली"),
        // The slang form is known for verbs whose stem ends in आ (आम्ला, जाम्ला, बोलाम्ला).
        ("mla", false) if verb.ends_with(['ा', 'आ']) => format!("{verb}म्ला"),
        _ => return None,
    };
    Some(form)
}

/// The polite past typed the way it is said: lekhnubhako is लेख्नुभएको, garnubhaka is
/// गर्नुभएका (issue 128). It is built from the verb before it, so the whole word need not be
/// common; that part must read as a verb Nepali text uses in two forms.
fn polite_past(key: &str) -> Option<String> {
    let (rest, ending) = [("ko", "को"), ("ka", "का"), ("ki", "की")].iter().find_map(|(r, e)| key.strip_suffix(r).map(|s| (s, e)))?;
    let infinitive = ["bhaae", "bhaye", "bhae", "bhaa", "bha"].iter().find_map(|e| rest.strip_suffix(e))?;
    if infinitive.len() < 4 || !infinitive.ends_with("nu") || !infinitive.bytes().all(|b| b.is_ascii_lowercase()) {
        return None;
    }
    let d = Dictionaries::shared();
    let used = |word: &String| {
        let (verb, endings): (&str, &[&str]) = if let Some(v) = word.strip_suffix("उनु") {
            (v, &VOWEL_STEM_ENDINGS)
        } else if let Some(v) = word.strip_suffix("्नु") {
            (v, &CONSONANT_STEM_ENDINGS)
        } else if let Some(v) = word.strip_suffix("नु") {
            (v, &VOWEL_STEM_ENDINGS)
        } else {
            return false;
        };
        let counts: Vec<u32> = endings.iter().map(|e| d.frequency(&format!("{verb}{e}"))).collect();
        counts.iter().sum::<u32>() >= VERB_EVIDENCE && counts.iter().filter(|n| **n > 0).count() >= 2
    };
    let verb = candidates(infinitive).into_iter().take(5).find(used)?;
    Some(format!("{verb}भए{ending}"))
}

/// Endings of the present forms that people type without the nasal (jadaina is जाँदैन), as
/// typed after the verb stem. Nepali chat writes छ as x here too (jadaixa is जाँदैछ).
const PRESENT_ENDINGS: [(&str, &str); 39] = [
    ("daina", "दैन"),
    ("dain", "दैन"),
    ("dainan", "दैनन्"),
    ("dainau", "दैनौ"),
    ("dainas", "दैनस्"),
    ("dainathyo", "दैनथ्यो"),
    ("dainathe", "दैनथे"),
    ("dainathyau", "दैनथ्यौ"),
    ("dina", "दिन"),
    ("dinan", "दिनन्"),
    ("dinau", "दिनौ"),
    ("dinas", "दिनस्"),
    ("dinathe", "दिनथे"),
    ("dai", "दै"),
    ("da", "दा"),
    ("dakheri", "दाखेरि"),
    ("daichha", "दैछ"),
    ("daicha", "दैछ"),
    ("daixa", "दैछ"),
    ("daichhu", "दैछु"),
    ("daichu", "दैछु"),
    ("daixu", "दैछु"),
    ("daichhan", "दैछन्"),
    ("daichan", "दैछन्"),
    ("daixan", "दैछन्"),
    ("daichhau", "दैछौ"),
    ("daichau", "दैछौ"),
    ("daixau", "दैछौ"),
    ("daichhas", "दैछस्"),
    ("daichas", "दैछस्"),
    ("daixas", "दैछस्"),
    ("daichhe", "दैछे"),
    ("daiche", "दैछे"),
    ("daixe", "दैछे"),
    ("daichhin", "दैछिन्"),
    ("daichin", "दैछिन्"),
    ("daixin", "दैछिन्"),
    ("daichhaina", "दैछैन"),
    ("daixaina", "दैछैन"),
];

/// A present or negative verb form built from the verb's dictionary form, with the nasal
/// that is rarely typed: jadaina → जाँदैन, pathaudina → पठाउँदिन, gardaixa → गर्दैछ. Like
/// `future_form`, it needs a verb that is common in the trusted list.
pub fn present_form(key: &str) -> Option<String> {
    if !key.bytes().all(|b| b.is_ascii_lowercase()) {
        return None;
    }
    let (stem, typed, ending) = PRESENT_ENDINGS
        .iter()
        .filter_map(|(roman, dev)| key.strip_suffix(roman).map(|s| (s, *roman, *dev)))
        .max_by_key(|(_, roman, _)| roman.len())?;
    if stem.len() < 2 || !stem.contains(['a', 'e', 'i', 'o', 'u']) {
        return None;
    }
    let d = Dictionaries::shared();
    if d.english_common(key) {
        return None;
    }
    // The nasal may be typed as n (khandina), and one d may stand for two (hidaina is
    // हिँड्दैन); the second only before the long endings, where it is not another word.
    let mut stems = vec![(stem.to_string(), false)];
    let short = matches!(typed, "da" | "dai");
    if let Some(open) = stem.strip_suffix('n').filter(|s| !short && s.len() >= 2 && s.ends_with(['a', 'e', 'i', 'o', 'u'])) {
        stems.push((open.to_string(), true));
    }
    let one_d = typed.starts_with("dai") && !short;
    if one_d && stem.ends_with(['a', 'e', 'i', 'o', 'u']) {
        stems.push((format!("{stem}d"), false));
        stems.push((format!("{stem}dh"), false));
    }
    let mut best: Option<(u32, String)> = None;
    for (stem, vowel_only) in stems {
        for stem in unique([stem.clone(), stem.replace("aa", "a")]) {
            let infinitive = format!("{stem}nu");
            let spellings = d.lexicon.get(&infinitive).cloned().unwrap_or_default().into_iter().chain(d.intentional(&infinitive));
            for spelling in spellings {
                // आउनु, जानु and गर्नु give आउँदैन, जाँदैन and गर्दैन.
                let (verb, joint, endings): (&str, &str, &[&str]) = if let Some(v) = spelling.strip_suffix("उनु") {
                    (v, "उँ", &VOWEL_STEM_ENDINGS)
                } else if let Some(v) = spelling.strip_suffix("्नु") {
                    (v, "्", &CONSONANT_STEM_ENDINGS)
                } else if let Some(v) = spelling.strip_suffix("नु").filter(|v| v.ends_with(|c| ('\u{093e}'..='\u{094c}').contains(&c))) {
                    (v, "ँ", &VOWEL_STEM_ENDINGS)
                } else {
                    continue;
                };
                // A consonant stem has no nasal to leave out (गर्दैन), and the rules for other
                // words read it well. It is built only for what they miss: x as छ, -दिन (dekhdina
                // is देख्दिन, not देख्दिना) and the dropped d or nasal of हिँड्नु and पढ्नु.
                let missed = typed.contains('x') || typed.starts_with("di") || (one_d && verb.ends_with(['ड', 'ढ']));
                if joint == "्" && (vowel_only || !missed) {
                    continue;
                }
                let counts: Vec<u32> = endings.iter().map(|e| d.frequency(&format!("{verb}{e}"))).collect();
                let evidence: u32 = counts.iter().sum();
                // जाने shows a verb जा; पाएको alone belongs to पाउनु, not to a verb पानु.
                let own = joint != "ँ" || counts[..3].iter().any(|n| *n > 0);
                // The verb's own nasal may be left out too: हिँड्दै is more common than हिड्दै.
                let nasal = if joint == "्" { fallback::nasalised(key, &format!("{verb}्दै")) } else { None };
                let verb = nasal.as_deref().and_then(|w| w.strip_suffix("्दै")).unwrap_or(verb);
                let form = format!("{verb}{joint}{ending}");
                // The shortest endings also end many other words (खडा, लडाई), so a form
                // other than -उँदा and -उँदै must itself be known.
                let safe = joint == "उँ" || !short || d.frequency(&form) >= fallback::WEIGHTS.min_count;
                if own
                    && safe
                    && counts.iter().filter(|n| **n > 0).count() >= 2
                    && evidence >= VERB_EVIDENCE
                    && best.as_ref().is_none_or(|(n, _)| evidence > *n)
                {
                    best = Some((evidence, form));
                }
            }
        }
    }
    best.map(|(_, form)| form)
}

type PastVerbs = (String, Option<(String, u32)>, bool);
/// The past verbs a chat spelling can be, as the verb before the ending, a second verb with
/// how many times rarer it is, and whether the ending is the negative one: gareu, garyeu and
/// garyau are गर् + यौ, garenau is गर् + एनौ. The letters before the ending must read as a verb Nepali text uses in the past (थियो, गर्‍यो), so छेउ,
/// स्याउ and the imperative -देऊ are left alone. One typed a may be short or long, which can
/// give two verbs: mareu is मर् and मार्.
fn past_verbs(key: &str) -> Option<PastVerbs> {
    if !["eu", "yau", "enau"].iter().any(|e| key.ends_with(e)) || !key.bytes().all(|b| b.is_ascii_lowercase()) {
        return None;
    }
    static CACHE: OnceLock<std::sync::Mutex<HashMap<String, Option<PastVerbs>>>> = OnceLock::new();
    let cache = CACHE.get_or_init(Default::default);
    if let Some(hit) = cache.lock().unwrap().get(key) {
        return hit.clone();
    }
    let result = read_past_verbs(key);
    let mut cache = cache.lock().unwrap();
    if cache.len() >= 4096 {
        cache.clear();
    }
    cache.insert(key.to_string(), result.clone());
    result
}
fn read_past_verbs(key: &str) -> Option<PastVerbs> {
    let (stem, negative) = ["yeu", "eu", "yau", "yenau", "enau"].iter().find_map(|e| key.strip_suffix(e).map(|s| (s, e.ends_with("nau"))))?;
    // "theu" is the habitual ending typed alone (थ्यौ); any other stem needs a vowel.
    if key != "theu" && (stem.len() < 2 || !stem.contains(['a', 'e', 'i', 'o', 'u'])) {
        return None;
    }
    // hasideu, pathaideu, gardeu: the imperative of दिनु after another verb. hideu is हिँड्यौँ.
    if let Some(verb) = key.strip_suffix("deu") {
        let joined = verb.ends_with(|c| !matches!(c, 'a' | 'e' | 'i' | 'o' | 'u')) && past_verbs(&format!("{verb}yau")).is_some();
        if joined || (verb.ends_with('i') && verb.len() >= 3) {
            return None;
        }
    }
    let d = Dictionaries::shared();
    // An English word (milieu, adieu) is not read as a verb.
    if d.common.contains(key) || d.known(key) {
        return None;
    }
    // A long aa may be typed short (khayeu is खायौ).
    let mut keys = vec![format!("{stem}yau")];
    if stem.ends_with('a') && !stem.ends_with("aa") {
        keys.push(format!("{stem}ayau"));
    }
    if negative {
        keys.insert(0, key.to_string());
    }
    // A form Nepali text uses, or at least one the spelling list has.
    let count = |w: &str| d.frequency(w).max(d.spelled(w) as u32);
    let alone = |verb: &str| {
        // The habitual is as sure as its verb (बोल्थ्यौ → बोल्यौ).
        let verb = verb.strip_suffix("थ्").filter(|v| v.ends_with('्') && !v.ends_with("उन्")).unwrap_or(verb);
        let sum = |endings: &[&str], stem: &str| endings.iter().map(|e| count(&format!("{stem}{e}"))).sum::<u32>();
        let past = sum(&["यो"], verb);
        let (total, verb_like) = match verb.strip_suffix('्') {
            // पुग्यो, or two other forms only a verb has (not पहिले); गर्छे and मान्छे end in छे.
            Some(root) => {
                let own = ["्यो", "्नु", "्ने", "्न", "्छ", "्दै", "नु", "ने"].iter().filter(|e| sum(&[**e], root) > 0).count();
                (past + sum(&CONSONANT_STEM_ENDINGS, root), !root.ends_with("्छ") && (d.frequency(&format!("{verb}यो")) > 0 || own >= 2))
            }
            // गयो with गएको, पायो with पाउने: मियो and सयौँ are not forms of a verb.
            None => {
                let vowel = verb.ends_with(|c| !('क'..='ह').contains(&c)) || ["ग", "भ"].contains(&verb);
                let forms: u32 = ["एको", "एर", "इन्छ", "उँछ", "उँदै", "उने"].iter().map(|e| d.frequency(&format!("{verb}{e}"))).sum();
                (past + forms + sum(&["ए"], verb), vowel && past > 0 && (forms > 0 || past >= 100))
            }
        };
        (verb_like && total >= fallback::WEIGHTS.min_count).then_some(total)
    };
    // A verb joined to another one is as sure as the second (गरिसक्यौ → सक्यौ).
    let evidence = |verb: &str| {
        let joined = |(first, rest): &(&str, &str)| {
            count(first) > 0 && (rest.chars().count() > 3 || JOINED_VERBS.iter().any(|v| rest.starts_with(v)))
        };
        let mut parts = verb.match_indices(['ि', 'इ', 'ई']).map(|(at, i)| verb.split_at(at + i.len())).filter(joined);
        alone(verb).or_else(|| parts.find_map(|(_, rest)| alone(rest)))
    };
    let mut best: Option<(u32, String)> = None;
    for k in &keys {
        // A looser reading must keep the typed vowels (bhulayau is not भलायौ).
        let sound = |w: &str| shape(w).replace('E', "'i");
        let typed = sound(&phonetic(k));
        let modelled = fallback::modelled(k).into_iter().take(2).map(|(w, _, _)| w);
        let looser = modelled.chain(fallback::trusted_ranked(k, &fallback::WEIGHTS).into_iter().take(5).map(|(_, w, _)| w)).filter(|w| {
            let you = w.trim_end_matches(['ँ', 'ं']);
            sound(&you.strip_suffix("यो").map_or(you.to_string(), |v| format!("{v}यौ"))) == typed
        });
        let listed = d.lexicon.get(k).cloned().unwrap_or_default().into_iter().chain(d.intentional(k));
        for spelling in promoted_word(k).into_iter().chain(listed).chain(looser).chain(std::iter::once(phonetic(k))) {
            let spelling = spelling.replace('\u{200d}', "");
            // The list may hold only the other persons of the verb (हुन्थ्यो, गर्‍यौँ).
            let past = ["यौ", "यो", "यौँ", "यौं", "एनौ"].iter().find_map(|e| spelling.strip_suffix(e).map(str::to_string));
            let Some(verb) = past.or_else(|| spelling.strip_suffix("ेनौ").map(|root| format!("{root}्"))) else { continue };
            let verb = verb.as_str();
            // न is not joined to a past form (गरेनौ, not नगर्‍यौ), and a later reading must be
            // far more common than the usual one (maryau is मर्‍यौ before मार्‍यौ).
            let refused = verb.strip_prefix('न').is_some_and(|v| v.starts_with(|c| ('क'..='ह').contains(&c)) && evidence(v).is_some());
            if let Some(n) = evidence(verb).filter(|n| !refused && best.as_ref().is_none_or(|(b, _)| *n >= 5 * b)) {
                best = Some((n, verb.to_string()));
            }
        }
    }
    let (_, verb) = best?;
    // The same verb with one typed a read as the other length, when Nepali text uses two forms
    // only a verb has. खाने is a form of खा, so a verb खान् needs खान्ने.
    let used = |v: &str| {
        let (stem, own) = match v.strip_suffix('्') {
            Some(root) if root.ends_with('न') => (root, &["्नु", "्ने"][..]),
            Some(root) => (root, &["्यो", "्नु", "्ने", "्न", "्छ", "्दै"][..]),
            None => (v, &["यो", "एको", "इन्छ", "उँछ", "उने"][..]),
        };
        own.iter().filter(|e| d.frequency(&format!("{stem}{e}")) > 0).count() >= if v.ends_with("न्") { 1 } else { 2 }
    };
    let mut verbs = vec![verb];
    if !key.contains("aa") && alone(&verbs[0]).is_some() {
        verbs.extend(other_lengths(&verbs[0]).into_iter().filter(|v| alone(v).is_some() && used(v)));
    }
    // The verb whose past form is more common goes first (मर्‍यो, मार्‍यो), or the one used more
    // when the past forms are rare (हार्नु before हर्नु).
    let total = |v: &String| alone(v).unwrap_or(0);
    let past = |v: &String| d.frequency(&format!("{v}यो"));
    let common = verbs.iter().any(|v| past(v) >= 10);
    if verbs.len() > 1 {
        verbs.sort_by_key(|v| std::cmp::Reverse((if common { past(v) } else { 0 }, total(v))));
    }
    // A verb twenty times rarer is mostly a look-alike (जान्यौ, not जन्यौ).
    let second = verbs.get(1).map(|v| (v.clone(), total(&verbs[0]) / total(v).max(1))).filter(|(_, rarer)| *rarer < 20);
    // The verb's own nasal is rarely typed (hideu is हिँड्यौँ), as in `present_form`.
    let with_nasal = |verb: String| {
        let nasal = |ending: &str| fallback::nasalised(key, &format!("{verb}{ending}"))?.strip_suffix(ending).map(str::to_string);
        nasal("यो").or_else(|| nasal("दै").filter(|_| verb.ends_with('्'))).unwrap_or(verb.clone())
    };
    Some((with_nasal(verbs.swap_remove(0)), second.map(|(v, rarer)| (with_nasal(v), rarer)), negative))
}
/// `verb` with one ा left out or added after a letter that has no vowel sign: मर् and मार्.
fn other_lengths(verb: &str) -> Vec<String> {
    let chars: Vec<char> = verb.chars().collect();
    let joined = |parts: [&[char]; 3]| parts.concat().into_iter().collect::<String>();
    (0..chars.len())
        .filter_map(|i| match (chars[i], chars.get(i + 1)) {
            ('ा', _) => Some(joined([&chars[..i], &[], &chars[i + 1..]])),
            ('क'..='ह', next) if next.is_none_or(|c| ('क'..='ह').contains(c)) => Some(joined([&chars[..=i], &['ा'], &chars[i + 1..]])),
            _ => None,
        })
        .collect()
}
/// The तिमी form of a past verb: गर् → गर्यौ, or गरेनौ when negative; भ → भएनौ.
fn you_past(verb: &str, negative: bool) -> String {
    match verb.strip_suffix('्') {
        _ if !negative => format!("{verb}यौ"),
        Some(root) => format!("{root}ेनौ"),
        None => format!("{verb}एनौ"),
    }
}
/// The तिमी form of the past verb `key` spells: gareu → गर्यौ, bhayenau → भएनौ.
fn past_form(key: &str) -> Option<String> {
    past_verbs(key).map(|(verb, _, negative)| you_past(&verb, negative))
}
/// The first choice for a past verb typed with -eu, -yau or -enau: the हामी form for -eu, as
/// the owner asked, and the तिमी form for the others. theu stays थेउ (issue 61).
fn past_first(key: &str) -> Option<String> {
    past_form(key).filter(|_| key != "theu").map(|you| if key.ends_with("eu") { format!("{you}ँ") } else { you })
}
/// The तिमी form of `word` when it is a हामी or तिमी verb form, which differ only in the
/// chandrabindu: गर्छौ, गर्थ्यौ, गर्दैनौ, छैनौ, गर्‍यौ, गरेनौ. स्यौ and बेनौ are too short to be one.
fn you_form(word: &str) -> Option<String> {
    let you = word.trim_end_matches(['ँ', 'ं']);
    let plain = you.replace('\u{200d}', "");
    let before = |ending: &str, test: fn(&str) -> bool| plain.strip_suffix(ending).is_some_and(test);
    let verb = ["थ्यौ", "दैनौ", "छैनौ", "गयौ", "भयौ"].iter().any(|e| plain.ends_with(e))
        // -छौ follows a half letter, a nasal or the first part of the verb (आउँछौ, गर्नेछौ).
        || before("छौ", |v| v.is_empty() || v.ends_with(['्', 'ँ', 'ं', 'ै', 'े', 'उ']))
        || before("यौ", |v| v.ends_with(['ा', 'आ', 'ि', 'इ', 'ो']) || (v.ends_with('्') && v.chars().count() > 2))
        || before("एनौ", |_| true)
        || before("ेनौ", |v| v.chars().count() > 1);
    verb.then(|| you.to_string())
}
/// Puts the other verb forms the same letters spell next to the first choice: the हामी form
/// beside the तिमी form (garchhau is गर्छौ and गर्छौँ), and the three futures of a verb like
/// गर्नु (garaula is गरौला, गरौँला and गराउँला).
fn offer_persons(key: &str, list: &mut Vec<String>) {
    let Some(first) = list.iter().position(|c| native(c)) else { return };
    let mut forms = Vec::new();
    // A lower choice counts only for a sure ending (chainau also lists छैनौ), not for a past one.
    let mut at = first;
    if let Some(root) = key.strip_suffix("aula").and_then(|stem| future_form(&format!("{stem}ula"))).as_deref().and_then(|f| f.strip_suffix("ुँला")) {
        forms.extend([format!("{root}ौला"), format!("{root}ौँला"), format!("{root}ाउँला")]);
    } else if !["au", "eu", "ou"].iter().any(|e| key.ends_with(e)) {
        return;
    } else if let Some((i, you)) = list.iter().enumerate().skip(first).take(3).find_map(|(i, w)| you_form(w).filter(|you| i == first || !you.ends_with("यौ")).map(|you| (i, you))) {
        at = i;
        forms.extend([format!("{you}ँ"), you]);
    } else if let Some(you) = past_form(key) {
        forms.extend([format!("{you}ँ"), you]);
    }
    let kept = list[at].clone();
    let forms: Vec<String> = forms.iter().map(|f| eyelash(f)).filter(|f| f != &kept).collect();
    list.retain(|w| !forms.contains(w));
    let at = list.iter().position(|w| w == &kept).map_or(0, |i| i + 1);
    list.splice(at..at, forms);
    // The second verb the same letters spell: mareu is मर्‍यौँ and मार्‍यौँ, then मर्‍यौ and
    // मार्‍यौ. A much rarer one waits until the first verb's forms and the next word (gayau).
    let Some((verb, Some((second, rarer)), negative)) = past_verbs(key) else { return };
    let lead = |verb: &str| eyelash(&if key.ends_with("eu") { you_past(verb, negative) + "ँ" } else { you_past(verb, negative) });
    if kept != lead(&verb) {
        return;
    }
    let (first, partner) = (lead(&second), eyelash(&if key.ends_with("eu") { you_past(&second, negative) } else { you_past(&second, negative) + "ँ" }));
    list.retain(|w| w != &first && w != &partner);
    let at = list.iter().position(|w| w == &kept).map_or(0, |i| i + 1);
    let (a, b) = if rarer < 5 { (at, at + 2) } else { (at + 2, at + 3) };
    // Both stay ahead of the Roman letters.
    let end = list.iter().rposition(|w| native(w)).map_or(at, |i| i + 1);
    list.insert(a.min(end), first);
    list.insert(b.min(end + 1), partner);
}

/// Suggestions for a word on its own. One keystroke asks for the same word several times,
/// and a document asks for every word again, so recent answers are kept.
/// Other verb forms typed the chat way, built from the verb: the present after a vowel
/// stem with x or chh for छ (gauxa → गाउँछ, khauchhu → खाउँछु), the negative past of a
/// vowel stem (khayena → खाएन, payina → पाइनँ) and a familiar negative command of a
/// consonant stem (nabola → नबोल). Used only when the word would otherwise come out as
/// something Nepali text does not use.
pub fn verb_form(key: &str) -> Option<String> {
    const VOWEL_STEM: [(&str, &str); 10] = [
        ("uxa", "उँछ"),
        ("uchha", "उँछ"),
        ("uxu", "उँछु"),
        ("uchhu", "उँछु"),
        ("uxau", "उँछौ"),
        ("uchhau", "उँछौ"),
        ("uxan", "उँछन्"),
        ("uchhan", "उँछन्"),
        ("yena", "एन"),
        ("yina", "इनँ"),
    ];
    for (typed, written) in VOWEL_STEM {
        if let Some(stem) = key.strip_suffix(typed) {
            if let Some((verb, false)) = typed_verb_stem(stem) {
                return Some(format!("{verb}{written}"));
            }
        }
    }
    if let Some(form) = remote_past(key) {
        return Some(form);
    }
    // na + a consonant stem + a: nabola → न + बोल (बोल्नु).
    let stem = key.strip_prefix("na")?.strip_suffix('a')?;
    if stem.ends_with(['a', 'e', 'i', 'o', 'u']) {
        return None;
    }
    // nakhana and najana are na + khana, jana (खानु, जानु), not commands of खन्नु or जान्नु.
    if stem.strip_suffix('n').is_some_and(|v| matches!(typed_verb_stem(v), Some((_, false)))) {
        return None;
    }
    match typed_verb_stem(stem)? {
        (verb, true) => Some(format!("न{verb}")),
        _ => None,
    }
}

/// The past with -थ्यो joined to the participle (gaethyo → गएथ्यो, gayethe → गएथे), built from
/// the word the same letters with -eko give (gaeko → गएको), so it follows the same verb.
fn remote_past(key: &str) -> Option<String> {
    const ENDINGS: [(&str, &str); 5] = [("ethyo", "थ्यो"), ("ethe", "थे"), ("ethi", "थी"), ("ethin", "थिन्"), ("ethen", "थेँ")];
    let (stem, ending) = ENDINGS.iter().find_map(|(typed, written)| Some((key.strip_suffix(typed)?, written)))?;
    if stem.len() < 2 {
        return None;
    }
    let participle = base(&format!("{stem}eko")).into_iter().next()?;
    let known = Dictionaries::shared().frequency(&participle) >= fallback::WEIGHTS.min_count;
    let verb = participle.strip_suffix("को").filter(|v| known && v.ends_with(['ए', 'े']))?;
    Some(format!("{verb}{ending}"))
}
/// The habitual past of a woman or girl, whose -थी is long: janthi → जान्थी, aauthi → आउँथी,
/// gardathi → गर्दथी, bastathi → बस्तथी.
fn feminine_habitual(key: &str) -> Option<String> {
    let stem = key.strip_suffix("thi")?;
    // The older form has द or त before -थी.
    let (stem, joint) = match (stem.strip_suffix("da"), stem.strip_suffix("ta")) {
        (Some(stem), _) => (stem, "द"),
        (_, Some(stem)) => (stem, "त"),
        _ => (stem, ""),
    };
    let ends_in_vowel = |s: &str| s.ends_with(['a', 'e', 'i', 'o', 'u']);
    let consonant = typed_verb_stem(stem).filter(|(_, consonant)| *consonant && !ends_in_vowel(stem));
    // A vowel stem has a nasal there, typed as n or, after au, often left out.
    let open = stem.strip_suffix('n').filter(|s| ends_in_vowel(s)).or_else(|| stem.ends_with("au").then_some(stem));
    let vowel = open.and_then(typed_verb_stem).filter(|(_, consonant)| !consonant && joint != "त");
    // khanthi is खान्थी from खानु, not खन्थी; bhanthi is भन्थी from भन्नु, not from the name भानु.
    // जान्छ and हुन्छ are forms of जानु and हुनु, so -्छ does not count for a stem in -न.
    let used = |verb: &str, endings: &[&str]| endings.iter().filter(|e| **e != "्छ").map(|e| Dictionaries::shared().frequency(&format!("{verb}{e}"))).sum::<u32>();
    match (vowel, consonant) {
        (Some((verb, _)), other) if other.as_ref().is_none_or(|(o, _)| used(&verb, &VOWEL_STEM_ENDINGS) >= used(o, &CONSONANT_STEM_ENDINGS)) => {
            let nasal = match joint {
                _ if open.is_some_and(|s| s.ends_with("au")) => "उँ",
                "" => "न्",
                _ => "ँ",
            };
            Some(format!("{verb}{nasal}{joint}थी"))
        }
        (_, Some((verb, _))) if joint.is_empty() => Some(format!("{verb}्थी")),
        (_, Some((verb, _))) => Some(format!("{verb}्{joint}थी")),
        _ => None,
    }
}

/// ae typed at the end of a word for ै or ई (gardae → गर्दै, malae → मलाई), as chat
/// spelling does: used when the ai spelling reads as a common word and the word would
/// otherwise drop the e (गर्दा) or come out as something Nepali text does not use (मलाए).
fn ae_form(key: &str, current: Option<&str>) -> Option<String> {
    // The part before it has a vowel of its own (brae is an English name, not ब्रै).
    let stem = key.strip_suffix("ae").filter(|s| s.len() >= 2 && !s.ends_with('a') && s.contains(['a', 'e', 'i', 'o', 'u']))?;
    let d = Dictionaries::shared();
    let word = base(&format!("{stem}ai")).into_iter().next()?;
    let usable = word.ends_with(['ै', 'ई']) && d.frequency(&word) >= fallback::WEIGHTS.min_count_over_generated;
    let replace = current.is_none_or(|c| c.ends_with('ा') || d.frequency(c) < fallback::WEIGHTS.min_count);
    (usable && replace).then_some(word)
}

pub fn base(input: &str) -> Vec<String> {
    static CACHE: OnceLock<std::sync::Mutex<HashMap<String, Vec<String>>>> = OnceLock::new();
    let cache = CACHE.get_or_init(Default::default);
    if let Some(hit) = cache.lock().unwrap().get(input) {
        return hit.clone();
    }
    let result = base_uncached(input);
    let mut cache = cache.lock().unwrap();
    if cache.len() >= 2048 {
        cache.clear();
    }
    cache.insert(input.to_string(), result.clone());
    result
}
/// Generated spellings for `key`, with a -छे spelling typed as -che put before an unseen
/// -चे one (garche is गर्छे, not गर्चे).
fn generated_choices(d: &Dictionaries, key: &str, unreviewed: bool) -> Vec<String> {
    let mut generated = d.intentional(key);
    if unreviewed && key.ends_with("che") && generated.first().is_some_and(|w| w.ends_with("चे") && d.frequency(w) == 0) {
        if let Some(at) = generated.iter().position(|w| w.ends_with("छे") && d.frequency(w) >= fallback::WEIGHTS.min_count) {
            let word = generated.remove(at);
            generated.insert(0, word);
        }
    }
    generated
}
fn base_uncached(input: &str) -> Vec<String> {
    if input.is_empty() {
        return vec![];
    }
    let d = Dictionaries::shared();
    let key = input.to_lowercase();
    // Established common spellings and individually reviewed aliases precede
    // generated intentional spellings. Typo suggestions remain separate.
    let reviewed = d.lexicon.get(&key).cloned().unwrap_or_default();
    let generated = generated_choices(d, &key, reviewed.is_empty());
    let mut choices = reviewed.clone();
    choices.extend(generated.iter().cloned());
    let covered = !choices.is_empty();
    let suggested = fallback::suggestions(&key, covered);
    // Without a reviewed entry, a common word from the trusted list goes first when it
    // beats the generated entry or the plain reading on reading cost and frequency.
    let promoted = promoted(&key);
    let trusted: Vec<String> = fallback::trusted_ranked(&key, &fallback::WEIGHTS)
        .into_iter()
        .take(3)
        .map(|(_, w, _)| w)
        .collect();
    if let Some(word) = &promoted {
        choices.insert(0, word.clone());
    }
    // An English word gets its usual Nepali spelling (school → स्कुल) first among the
    // Nepali suggestions, unless a Nepali reading of the same letters is far more common.
    if let Some(loan) = english_spelling(&key) {
        let at = choices.iter().position(|c| native(c)).unwrap_or(choices.len());
        let nepali_first = choices.get(at).cloned().or_else(|| Some(phonetic(&key)));
        // For a word that is not a common English word (dar, jan: names in the English
        // list), a Nepali reading that is itself a known word stays first.
        // A built verb form also stays first (paula is पाउँला, not the name Paula).
        // So does an everyday Nepali word that is also an English one (her is हेर, not हर),
        // unless the loan spelling is that Nepali word (pap is पाप).
        let keep_nepali = !reviewed.is_empty()
            || (d.either_language(&key) && !fallback::natural_reading(&key, loan))
            || promoted.as_ref().is_some_and(|p| future_form(&key).or_else(|| past_first(&key)).or_else(|| present_form(&key)).is_some_and(|f| &f == p))
            || nepali_first.as_ref().is_some_and(|n| {
                n != loan
                    && (d.frequency(n) >= 5 * d.frequency(loan).max(fallback::WEIGHTS.min_count)
                        || (!d.english_common(&key) && d.frequency(n) >= fallback::WEIGHTS.min_count))
            });
        if keep_nepali && at == choices.len() {
            choices.push(nepali_first.clone().unwrap_or_default());
        }
        choices.insert(if keep_nepali { (at + 1).min(choices.len()) } else { at }, loan.to_string());
    }
    if d.common.contains(&key)
        || (input.graphemes(true).count() > 1 && input == input.to_uppercase())
        || (!covered && d.known(&key))
    {
        choices.insert(0, input.into());
    }
    // The old word list holds misspellings and lacks many common words, so its
    // words never go before the letter-by-letter reading; trusted words may.
    // "sh" may be श or ष; for a word no list knows, offer the ष spelling right after
    // the plain one (सन्थोश, then सन्थोष) so ष can always be reached.
    let plain = phonetic(&key);
    let mut retroflex = Vec::new();
    if key.contains("sh") && plain.contains('श') {
        if let Some(at) = plain.rfind('श') {
            retroflex.push(format!("{}ष{}", &plain[..at], &plain[at + 'श'.len_utf8()..]));
        }
        retroflex.push(plain.replace('श', "ष"));
    }
    if covered {
        choices.extend(trusted);
        choices.extend(suggested);
        choices.push(plain);
        choices.extend(retroflex);
    } else {
        // No list covers the word: the spelling model's best guesses come first, and the
        // letter-by-letter reading stays within the first few choices.
        let modelled: Vec<String> = fallback::modelled(&key).into_iter().take(2).map(|(w, _, _)| w).collect();
        let has_model = !modelled.is_empty();
        // A plain reading that is itself a common word stays ahead of the model (feri is फेरि).
        if d.frequency(&plain) >= fallback::WEIGHTS.min_count {
            choices.push(plain.clone());
        }
        choices.extend(modelled);
        choices.push(plain);
        choices.extend(retroflex);
        choices.extend(trusted);
        // The model's guesses replace the other letter-by-letter readings; those are
        // offered later as spare choices (see `spare`).
        choices.extend(suggested.into_iter().filter(|w| !has_model || d.spelled(w)));
    }
    choices.push(input.into());
    choices.retain(|c| !crate::dictionary::non_nepali(c));
    unique(choices)
}
/// The Nepali past verb an English word's letters spell when read letter by letter
/// (base is बसे, sake is सके), if Nepali text uses that verb often and more often than the
/// English word's Nepali spelling.
pub fn past_verb_reading(key: &str) -> Option<String> {
    let d = Dictionaries::shared();
    let loan = english_spelling(key)?;
    if !key.ends_with('e') || d.lexicon.contains_key(key) {
        return None;
    }
    let reading = phonetic(key);
    let stem = reading.strip_suffix('े').filter(|_| !reading.ends_with("ने"))?;
    let verb = ["्नु", "्यो", "्छ"].iter().any(|ending| d.frequency(&format!("{stem}{ending}")) > 0);
    let count = d.frequency(&reading);
    (verb && count >= 100 && count > d.frequency(loan)).then_some(reading)
}
/// The Nepali spelling of an English word: for a common English word always, for any
/// other word in the English list only when Nepali Wikipedia uses that spelling.
pub fn english_spelling(key: &str) -> Option<&'static str> {
    let d = Dictionaries::shared();
    // One- and two-letter inputs are letters and syllables (pa, ha, am), never loanwords.
    if key.len() <= 2 {
        return None;
    }
    let loan = crate::dictionary::english_nepali(key)?;
    (d.english_common(key) || d.frequency(loan) >= fallback::WEIGHTS.min_count).then_some(loan)
}
/// The trusted-list word that goes first for `key`, if any. Reviewed entries always win.
pub fn promoted(key: &str) -> Option<String> {
    let d = Dictionaries::shared();
    if d.lexicon.contains_key(key) {
        return None;
    }
    static CACHE: OnceLock<std::sync::Mutex<HashMap<String, Option<String>>>> = OnceLock::new();
    let cache = CACHE.get_or_init(Default::default);
    if let Some(hit) = cache.lock().unwrap().get(key) {
        return hit.clone();
    }
    // A first-person future verb (jaula → जाउँला, jamla → जाम्ला) is built from the verb
    // itself and goes first. A rare word typed the same way gives way (gamla is also गमला,
    // a flower pot, which stays a suggestion).
    // A past verb (gareu → गर्‍यौँ, bhayau → भयौ) is built the same way.
    // chainau is छैनौ: चैनौ and छेनौ are not words.
    let not_are = ["chainau", "chenau", "chhenau"].contains(&key).then(|| "छैनौ".to_string());
    if let Some(form) = not_are.or_else(|| future_form(key)).or_else(|| past_first(key)).or_else(|| polite_past(key)) {
        cache.lock().unwrap().insert(key.to_string(), Some(form.clone()));
        return Some(form);
    }
    if let Some(form) = went_form(key) {
        cache.lock().unwrap().insert(key.to_string(), Some(form.clone()));
        return Some(form);
    }
    let chosen = promoted_word(key);
    // The word that would be first: a nasal vowel that was not typed out is still written
    // when Nepali text spells the word with it more often (thau is ठाउँ).
    let first = chosen.clone().or_else(|| d.intentional(key).into_iter().next()).or_else(|| {
        let plain = phonetic(key);
        if d.frequency(&plain) >= fallback::WEIGHTS.min_count {
            Some(plain)
        } else {
            fallback::modelled(key).into_iter().next().map(|(w, _, _)| w)
        }
    });
    let result = first
        .clone()
        .and_then(|first| glide_unwritten(key, &first).or_else(|| fallback::nasalised(key, &first)).or_else(|| fallback::glide_dropped(&first)))
        .or(chosen);
    // A present verb built with its nasal (jadaina → जाँदैन) goes before a spelling Nepali
    // text uses less, and before the same word without the nasal.
    let result = match present_form(key) {
        Some(form) => {
            let current = result.clone().or(first.clone()).unwrap_or_else(|| phonetic(key));
            let count = d.frequency(&current);
            let same = current.replace('ँ', "") == form.replace('ँ', "");
            // देखिंदैन is देखिँदैन written with the dot alone, so it is kept.
            if current != form && current.replace('ं', "ँ") == form {
                result
            } else if same || count < fallback::WEIGHTS.min_count || count <= d.frequency(&form) { Some(form) } else { result }
        }
        None => result,
    };
    // A verb form or an ae ending typed the chat way replaces a word Nepali text does not
    // use (khayena: खयेन → खाएन); a common word stays first (gayena is गएन).
    let current = result.clone().or(first);
    let rare = current.as_ref().is_none_or(|c| d.frequency(c) < fallback::WEIGHTS.min_count);
    // A -थी form is only for letters no Nepali word uses (hauthi stays हाउथी).
    let unused = current.as_ref().is_none_or(|c| d.frequency(c) == 0);
    let result = verb_form(key).filter(|_| rare).or_else(|| feminine_habitual(key).filter(|_| unused)).or_else(|| ae_form(key, current.as_deref())).or(result);
    let mut cache = cache.lock().unwrap();
    if cache.len() >= 4096 {
        cache.clear();
    }
    cache.insert(key.to_string(), result.clone());
    result
}
/// A past or joined form of जानु (to go) typed with one a: gain and gayin are गइन्, gaisakyo is
/// गइसक्यो. The readings with a long आ belong to गाउनु (to sing), which is far rarer and can
/// be typed with aa (gaaisakyo is गाइसक्यो).
fn went_form(key: &str) -> Option<String> {
    let rest = key.strip_prefix("ga")?;
    let rest = rest.strip_prefix('y').unwrap_or(rest).strip_prefix('i')?;
    let ending = match rest {
        "n" => "न्".to_string(),
        "na" => "नँ".to_string(),
        "nan" => "नन्".to_string(),
        "nas" => "नस्".to_string(),
        _ => {
            if !["sak", "rah", "hal", "rakh"].iter().any(|verb| rest.starts_with(verb)) {
                return None;
            }
            let options = candidates(rest);
            // It keeps every typed vowel: rahanchhu is रहन्छु here, not the commoner रहन्छ.
            let typed = shape(&phonetic(rest));
            let word = options.iter().find(|c| native(c) && shape(c) == typed)?;
            if !JOINED_VERBS.iter().any(|verb| word.starts_with(verb)) {
                return None;
            }
            // sakin is सकिन् (she could) after गइ, not सकिन.
            let closed = format!("{word}्");
            if rest.ends_with("in") && options.contains(&closed) { closed } else { word.clone() }
        }
    };
    Some(format!("गइ{ending}"))
}
/// `key` without a y typed between a vowel and i, or a w between a vowel and u
/// (bhayisakeko → bhaisakeko, aawunu → aaunu): all of them dropped, then each one alone,
/// for a word that has a real one too (dayitwalayi is दायित्वलाई). Empty when it has neither.
fn without_glides(key: &str) -> Vec<String> {
    let letters = key.as_bytes();
    if !key.is_ascii() {
        return vec![];
    }
    let glides: Vec<usize> = (1..letters.len())
        .filter(|&i| b"aeiou".contains(&letters[i - 1]) && matches!((letters[i], letters.get(i + 1)), (b'y', Some(b'i')) | (b'w', Some(b'u'))))
        .collect();
    let drop = |at: &[usize]| key.char_indices().filter(|(i, _)| !at.contains(i)).map(|(_, c)| c).collect::<String>();
    let mut keys = vec![drop(&glides)];
    if glides.len() > 1 {
        keys.extend(glides.iter().map(|&i| drop(&[i])));
    }
    keys.retain(|k| k != key);
    keys
}
/// Verbs that join another verb's इ form: भइसकेको, गइरहेको, गराइदिनु, खाइहाल्यो.
const JOINED_VERBS: [&str; 5] = ["सक", "रह", "दि", "हाल", "राख"];
/// Whether `word` is a verb's इ form joined to one of those verbs, both known (खाइ + सकेको).
fn joined_verb(word: &str) -> bool {
    let d = Dictionaries::shared();
    word.match_indices('इ').any(|(at, i)| {
        let (stem, rest) = (&word[..at], &word[at + i.len()..]);
        !stem.is_empty()
            && JOINED_VERBS.iter().any(|verb| rest.starts_with(verb))
            && d.frequency(rest) >= fallback::WEIGHTS.min_count
            && d.frequency(&format!("{stem}इ")).max(d.frequency(&format!("{stem}ई"))) >= fallback::WEIGHTS.min_count
    })
}
/// Whether `word` is a negative past form (खाइनँ, भइनन्) of a verb whose -इन् form is known.
fn negative_past(word: &str) -> bool {
    ["इनँ", "इनन्"]
        .iter()
        .filter_map(|e| word.strip_suffix(e))
        .any(|stem| Dictionaries::shared().frequency(&format!("{stem}इन्")) >= fallback::WEIGHTS.min_count)
}
/// The word `key` spells when its "yi" or "wu" after a vowel is the vowel इ/ई or उ/ऊ, as "ye"
/// is ए: bhayisakeko is भइसकेको, aawunu is आउनु. `current` is the reading that writes the
/// glide; a word Nepali really spells with यि, यी or वु (स्थायी, दायित्व) keeps it.
fn glide_unwritten(key: &str, current: &str) -> Option<String> {
    let d = Dictionaries::shared();
    let keys = without_glides(key);
    if keys.is_empty() || english_spelling(key).is_some() || d.english_common(key) {
        return None;
    }
    let count = |w: &str| d.frequency(w).max(fallback::stem_count(w));
    let literal = count(current);
    let reading = |plain_key: &String| {
        let options = candidates(plain_key);
        let mut first = options.iter().find(|c| native(c))?.replace('\u{200d}', "");
        // Two typed i's may read as one long ई (liin as लीन); the literal reading with its य
        // left out is then the word, when Nepali text uses it (लियिन → लिइन्).
        if !first.contains(['इ', 'ई', 'उ', 'ऊ']) {
            let plain = current.replace("यि", "इ").replace("यी", "ई");
            first = [format!("{plain}्"), plain].into_iter().find(|w| options.contains(w) && d.frequency(w) >= fallback::WEIGHTS.min_count)?;
        }
        if !first.contains(['इ', 'ई', 'उ', 'ऊ']) {
            return None;
        }
        // The typed a may be the short one, and a final i either length: gayi is गई (went)
        // more often than गाई (cow), and aayi is आई. A reviewed entry keeps its vowel length.
        let reviewed = d.lexicon.contains_key(plain_key);
        // So does a noun `noun_in_ai` chose over a known ै word (kamayi is कमाइ, as kamai is).
        let settled = first.strip_suffix("ाइ").is_some_and(|stem| {
            let count = d.frequency(&format!("{stem}ै"));
            count >= fallback::WEIGHTS.min_count && noun_in_ai(stem, count).as_ref() == Some(&first)
        });
        let word = options
            .iter()
            .filter(|o| d.frequency(o) > d.frequency(&first))
            .filter(|o| short_before_i(&first, o) || (!reviewed && !settled && one_i(&first) == one_i(o)))
            .max_by_key(|o| d.frequency(o))
            .cloned()
            .unwrap_or(first);
        if word == current {
            return None;
        }
        let accepted = if literal == 0 {
            count(&word) >= fallback::WEIGHTS.min_count
                || (!d.spelled(current) && (d.spelled(&word) || d.frequency(&word) > 0))
                || joined_verb(&word)
                || negative_past(&word)
        } else {
            // A literal reading Nepali text uses gives way only to a far more common whole
            // word, and a common one only to the same letters (trayi is त्रयी, not तराई).
            d.frequency(&word).max(if d.frequency(current) == 0 { count(&word) } else { 0 }) >= 10 * literal.max(1)
                && (literal < fallback::WEIGHTS.min_count || inner_viramas(&word) == inner_viramas(current))
        };
        accepted.then_some(word)
    };
    let best = |keys: Vec<String>| keys.iter().filter_map(&reading).max_by_key(|w| count(w));
    // A long aa may be typed for the short vowel (bhaayisakeko is भइसकेको too).
    let short: Vec<String> = keys.iter().filter(|k| k.contains("aai")).map(|k| k.replace("aai", "ai")).collect();
    best(keys).or_else(|| best(short))
}
/// `word` with every ई written इ, to compare spellings that differ only in its length.
fn one_i(word: &str) -> String {
    word.replace('ई', "इ")
}
/// Whether `other` is `word` with a short अ for its ा before इ or ई (गाइसकेको, गइसकेको);
/// इ and ई count as the same letter.
fn short_before_i(word: &str, other: &str) -> bool {
    let other = one_i(other);
    one_i(word).match_indices("ाइ").any(|(at, _)| {
        let mut short = one_i(word);
        short.replace_range(at..at + 'ा'.len_utf8(), "");
        short == other
    })
}
/// The trusted word for `key`, with the े of a typed -chhe kept: garchhe is गर्छे and chhe
/// छे, though गर्छ and छ are far more common. Without the second h (parche, janche, hunche)
/// the ending is the usual chat spelling of छ, except where `generated_choices` corrects an
/// unseen -चे to -छे (garche).
fn promoted_word(key: &str) -> Option<String> {
    // A typed nai is the emphatic नै (garnai parcha is गर्नै पर्छ), not the far more common गर्ने.
    let emphatic = |w: &String| key.ends_with("nai") && w.ends_with("ने") && phonetic(key).ends_with("नै");
    let word = trusted_word(key).filter(|w| !emphatic(w));
    if !word.as_ref().is_some_and(|w| w.ends_with('छ')) {
        return word;
    }
    if key.ends_with("chhe") {
        return word.map(|w| w + "े");
    }
    let d = Dictionaries::shared();
    let corrected = generated_choices(d, key, true);
    let kept = key.ends_with("che") && corrected.first() != d.intentional(key).first();
    word.filter(|_| !kept)
}
fn trusted_word(key: &str) -> Option<String> {
    let d = Dictionaries::shared();
    let generated = d.intentional(key);
    let current = generated.first().cloned().unwrap_or_else(|| phonetic(key));
    let promoted = fallback::promoted(key, &current, !generated.is_empty());
    if promoted.is_some() {
        return promoted;
    }
    if d.frequency(&current) >= fallback::WEIGHTS.min_count {
        // A generated entry gives way to a clearly more common word the spelling model
        // reads the letters as; an English word keeps its usual Nepali spelling.
        return if generated.is_empty() || english_spelling(key).is_some() { None } else { fallback::overrules(key, &current) };
    }
    // A word with endings typed joined to it: build it from its stem and endings.
    let joined = fallback::compound(key).filter(|w| w != &current);
    if joined.is_some() || !generated.is_empty() {
        // A generated entry for a word Nepali text never uses gives way to a trusted word
        // the spelling model reads the letters as.
        // An English word keeps its usual Nepali spelling (uses is not उस).
        let chosen = joined.or_else(|| if english_spelling(key).is_some() { None } else { fallback::overrules(key, &current) });
        if chosen.is_some() {
            return chosen;
        }
        // "th" is थ in Roman Nepali far more often than ठ. A generated ठ entry that Nepali
        // text never uses, and that no rule above replaced with a known word (thaun is ठाउँ),
        // gives way to the थ reading when the spelling model also reads the letters that
        // way (theu is थेउ, not ठेउ; thoknai stays ठोक्नै, from ठोक्नु).
        if !generated.is_empty() && key.contains("th") && current.contains('ठ') && d.frequency(&current) == 0 {
            let aspirated = current.replace('ठ', "थ");
            if let Some(model) = crate::translit::Model::shared() {
                if model.score(key, &aspirated) > model.score(key, &current) {
                    return Some(aspirated);
                }
            }
        }
        return None;
    }
    // A word no list covers and no rule above settles: the spelling model's first choice
    // counts as a known Nepali word when the trusted list backs it. Against an English
    // word's usual Nepali spelling it must also be the model's own choice, not a looser
    // reading that is merely common (nurses is not नर्स), of a word long enough to be
    // unambiguous (bag stays ब्याग), and more common than that spelling (michael stays माइकल).
    let (word, trusted, own) = fallback::modelled(key).into_iter().next()?;
    // It must also keep every consonant sound of that spelling (juices is not जुस).
    let consonants = |w: &str| w.chars().filter(|c| ('क'..='ह').contains(c)).count();
    let beats_loan = english_spelling(key)
        .is_none_or(|loan| own && key.len() >= 4 && d.frequency(&word) > d.frequency(loan) && consonants(&word) >= consonants(loan));
    (trusted && beats_loan).then_some(word)
}
pub fn experimental(input: &str) -> Vec<String> {
    let b = base(input);
    Dictionaries::shared()
        .typos(&input.to_lowercase())
        .into_iter()
        .filter(|s| !b.contains(s))
        .collect()
}
pub fn aksharantar(input: &str) -> Vec<String> {
    let b = base(input);
    Dictionaries::shared()
        .intentional(&input.to_lowercase())
        .into_iter()
        .filter(|s| !b.contains(s))
        .collect()
}
pub fn uses_aksh(input: &str) -> bool {
    let key = input.to_lowercase();
    let d = Dictionaries::shared();
    let a = d.intentional(&key);
    key.graphemes(true).count() >= 3
        && !d.lexicon.contains_key(&key)
        && a.len() == 1
        && base(input).first() == a.first()
}
/// Further guesses for a word no list covers: the model's lower-ranked spellings, then
/// other letter-by-letter readings. They fill a short suggestion list and never push a
/// dictionary suggestion or the Roman letters down.
pub fn spare(input: &str) -> Vec<String> {
    let key = input.to_lowercase();
    let d = Dictionaries::shared();
    if d.lexicon.contains_key(&key) || !d.intentional(&key).is_empty() {
        return vec![];
    }
    let modelled = fallback::modelled(&key);
    if modelled.is_empty() {
        return vec![];
    }
    let mut out: Vec<String> = modelled.into_iter().skip(2).map(|(w, _, _)| w).collect();
    out.extend(fallback::raw(&key, 3).into_iter().map(|(_, w)| w));
    out.retain(|c| !crate::dictionary::non_nepali(c));
    unique(out)
}
/// How many Nepali suggestions the spare guesses may fill a list up to.
const SPARE_FILL: usize = 4;
/// A past form of a verb whose stem ends in र is written with the half र before य
/// (गर्‍यो, पर्‍यौँ), the way Nepali is printed, not with the र as a mark above (गर्यो).
pub fn eyelash(word: &str) -> String {
    for ending in ["र्यो", "र्यौ", "र्यौँ", "र्यौं"] {
        if let Some(stem) = word.strip_suffix(ending) {
            if !stem.is_empty() {
                return format!("{stem}र्\u{200d}{}", &ending["र्".len()..]);
            }
        }
    }
    word.to_string()
}
/// Suggestions for a word typed alone, best first.
pub fn candidates(input: &str) -> Vec<String> {
    if signals::capitals(input) == signals::Capitals::Nepali && signals::short_form(input).is_none() {
        return signals::capital_choices(input);
    }
    signals::applied(input, plain_candidates(input))
}
/// `candidates` by the letters alone, before what `signals` adds.
pub(crate) fn plain_candidates(input: &str) -> Vec<String> {
    plain_candidates_with_chat(input, true)
}
fn plain_candidates_with_chat(input: &str, chat_rahechha: bool) -> Vec<String> {
    let mut list = listed(input);
    // A far more common spelling of the same word goes before a rare first reading. A
    // letter or syllable typed alone (ka, bhu) keeps its reading; a sentence decides
    // short words (see `context`).
    if let Some(at) = list.iter().position(|c| native(c)).filter(|_| input.len() > 2 && !syllable(input)) {
        if let Some(better) = better_first(&input.to_lowercase(), &list[at], &list) {
            list.retain(|c| c != &better);
            list.insert(at, better);
        }
    }
    // Chat x for छ between vowels (raixa, garexa): keep the other readings of the chh spelling.
    let key = input.to_lowercase();
    if x_between_vowels(&key) {
        if let Some(at) = list.iter().position(|c| native(c)) {
            let rewritten = key.replace('x', "chh");
            let chha = plain_candidates_with_chat(&rewritten, true);
            if chha.first().is_some_and(|w| w == &list[at]) && chat_chha_ending(&list[at]) {
                let extras: Vec<String> = chha.into_iter().filter(|w| native(w) && !list.contains(w)).take(4).collect();
                if !extras.is_empty() {
                    list.splice(at + 1..at + 1, extras);
                }
            }
        }
    }
    // A k, j or d typed without its h before another consonant (lekna, bujnu) also offers the
    // spelling with it, right after the first Nepali choice (see `aspiration`).
    if let Some(at) = list.iter().position(|c| native(c)) {
        let offers: Vec<String> = aspiration(&input.to_lowercase()).0.into_iter().filter(|w| !list[..=at].contains(w)).collect();
        list.retain(|c| !offers.contains(c));
        list.splice(at + 1..at + 1, offers);
    }
    crate::verb_forms::offer(&input.to_lowercase(), &mut list);
    let mut list = unique(list.iter().map(|w| eyelash(w)));
    offer_persons(&input.to_lowercase(), &mut list);
    // Further choices go right after the first Nepali one and never decide the word.
    if let Some(at) = list.iter().position(|c| native(c)) {
        // For a name an English list has (lindsey) a choice only moves up from the first few,
        // so it pushes none of them out.
        let key = input.to_lowercase();
        let name = key.ends_with("ey") && Dictionaries::shared().known(&key);
        let extra = extra_choice(&key).filter(|w| !list[..=at].contains(w) && (!name || list.iter().take(at + 3).any(|c| c == w)));
        if let Some(word) = extra {
            list.retain(|c| c != &word);
            // अँ is a word of its own and अन is not, so an gives अँ before any other Nepali.
            list.insert(if key == "an" { at } else { at + 1 }, word);
        }
    }
    // A final n may be written as anusvara or chandrabindu (kan → कं, naun → नौँ). They
    // go after the first five Nepali choices, before the lower spare guesses.
    let nasals: Vec<String> = final_nasals(&input.to_lowercase()).into_iter().filter(|w| !list.contains(w)).collect();
    if !nasals.is_empty() {
        let sixth = list.iter().enumerate().filter(|(_, w)| native(w)).nth(5).map(|(i, _)| i);
        let at = sixth.unwrap_or_else(|| list.iter().rposition(|w| native(w)).map_or(0, |i| i + 1));
        list.splice(at..at, nasals);
    }
    if chat_rahechha {
        apply_chat_rahechha(&input.to_lowercase(), &mut list);
        offer_stem_variants(&input.to_lowercase(), &mut list);
    }
    unique(list)
}
/// Other readings of the same letters: त/ट and short or long vowels. `kati` is कति first,
/// and काटि, कटी and काटी stay reachable; katirachha keeps कतिराछ first and also offers
/// काटिराछ and काटिरहेछ.
fn loose_stem_readings(stem: &str) -> Vec<String> {
    if stem.len() < 3 || !stem.bytes().all(|b| b.is_ascii_lowercase()) {
        return vec![];
    }
    let mut keys = vec![stem.to_string()];
    if let Some(at) = stem.find('a').filter(|&i| !stem[i..].starts_with("aa") && (i == 0 || !matches!(stem.as_bytes()[i - 1], b'a' | b'e' | b'i' | b'o' | b'u'))) {
        keys.push(format!("{}aa{}", &stem[..at], &stem[at + 1..]));
    }
    let want = variant_key(&phonetic(stem));
    let d = Dictionaries::shared();
    let mut words = Vec::new();
    for key in &keys {
        words.extend(fallback::trusted(key, 8).into_iter().map(|(_, w, _)| w));
        words.extend(fallback::known(key, 8).into_iter().map(|(_, w)| w));
        words.extend(fallback::raw(key, 12).into_iter().map(|(_, w)| w));
        if let Some(reviewed) = d.lexicon.get(key) {
            words.extend(reviewed.iter().cloned());
        }
    }
    let ordinary = |w: &str| !w.chars().skip(1).any(|c| matches!(c, 'अ' | 'आ' | 'इ' | 'ई' | 'उ' | 'ऊ' | 'ए' | 'ऐ' | 'ओ' | 'औ' | 'ँ' | 'ं'));
    words.retain(|w| {
        native(w)
            && variant_key(w) == want
            && ordinary(w)
            && !w.contains(['ऋ', 'ृ'])
            && !crate::dictionary::non_nepali(w)
            && (d.frequency(w) > 0 || d.spelled(w) || keys.iter().any(|key| fallback::natural_reading(key, w)))
    });
    let mut words = unique(words);
    words.sort_by(|a, b| d.frequency(b).cmp(&d.frequency(a)).then_with(|| a.cmp(b)));
    words
}
/// Letters Roman typing cannot tell apart for this choice: त/ट and short or long vowels.
fn variant_key(word: &str) -> String {
    word.chars()
        .map(|c| match c {
            'ट' => 'त',
            'ठ' => 'थ',
            'ड' => 'द',
            'ढ' => 'ध',
            'ी' => 'ि',
            'ू' => 'ु',
            'ई' => 'इ',
            'ऊ' => 'उ',
            'आ' => 'अ',
            'ा' => '\0',
            other => other,
        })
        .filter(|c| *c != '\0')
        .collect()
}
fn split_stem_ending(key: &str) -> Option<(String, Vec<String>)> {
    if let Some((stem, _, chat, formal)) = parse_chat_rahechha(key).filter(|(stem, ending, _, _)| !stem.is_empty() && !ending.ends_with("aina")) {
        let mut ends = vec![chat.to_string()];
        if formal != chat {
            ends.push(formal.to_string());
        }
        return Some((stem.to_string(), ends));
    }
    for (roman, dev) in fallback_endings() {
        if let Some(stem) = key.strip_suffix(roman.as_str()).filter(|s| s.len() >= 3) {
            return Some((stem.to_string(), vec![dev]));
        }
    }
    let mut best: Option<(u32, String, String)> = None;
    for (roman, dev) in [("diyo", "दियो"), ("iyo", "ियो"), ("eko", "ेको"), ("era", "ेर"), ("yo", "यो")] {
        let Some(stem) = key.strip_suffix(roman).filter(|s| s.len() >= 3) else { continue };
        let score = loose_stem_readings(stem).iter().map(|w| Dictionaries::shared().frequency(w)).max().unwrap_or(0);
        if best.as_ref().is_none_or(|(best_score, best_stem, _)| score > *best_score || (score == *best_score && stem.len() > best_stem.len())) {
            best = Some((score, stem.to_string(), dev.to_string()));
        }
    }
    if let Some((_, stem, dev)) = best {
        return Some((stem, vec![dev]));
    }
    (key.len() >= 3).then(|| (key.to_string(), vec![String::new()]))
}
fn fallback_endings() -> Vec<(String, String)> {
    let mut all: Vec<(String, String)> = Vec::new();
    for roman in ["lai", "laai", "ko", "ka", "maa", "ma", "le", "bata", "sanga", "dekhi", "samma", "haru"] {
        if let Some(dev) = fallback::ending(roman) {
            all.push((roman.to_string(), dev.to_string()));
        }
    }
    all.sort_by(|a, b| b.0.len().cmp(&a.0.len()));
    all
}
fn offer_stem_variants(key: &str, list: &mut Vec<String>) {
    let d = Dictionaries::shared();
    if key.len() < 3 || d.english_common(key) || d.stays_english(key) {
        return;
    }
    let Some((stem, endings)) = split_stem_ending(key) else { return };
    // त/ट and the vowel length that goes with them: kati also काटि and कटी. Other stems stay.
    if !stem.ends_with('i') || !stem.contains('t') {
        return;
    }
    let stems = loose_stem_readings(&stem);
    if stems.len() < 2 {
        return;
    }
    let mut extras = Vec::new();
    for stem_np in &stems {
        for ending in &endings {
            let word = format!("{stem_np}{ending}");
            if !list.iter().any(|c| c == &word) && !extras.iter().any(|c| c == &word) {
                extras.push(word);
            }
        }
    }
    if extras.is_empty() {
        return;
    }
    // Keep the first five choices. The other stem readings follow them, before the Roman letters.
    let native_end = list.iter().rposition(|c| native(c)).map(|i| i + 1).unwrap_or(list.len());
    let insert_at = list.iter().position(|c| native(c)).map(|first| (first + 5).min(native_end)).unwrap_or(native_end);
    list.splice(insert_at..insert_at, extras);
}
/// Chat contractions of रहेछ, longest first. The chat spelling stays first, as गरिराछ does
/// for garirachha, and the full रहेछ form is the next choice.
const CHAT_RAHECHHA: &[(&str, &str, &str)] = &[
    ("rachhaina", "राछैन", "रहेनछ"),
    ("rachaina", "राछैन", "रहेनछ"),
    ("rahechhan", "रहेछन्", "रहेछन्"),
    ("rahechan", "रहेछन्", "रहेछन्"),
    ("rahechhau", "रहेछौ", "रहेछौ"),
    ("rahechau", "रहेछौ", "रहेछौ"),
    ("rahechhu", "रहेछु", "रहेछु"),
    ("rahechu", "रहेछु", "रहेछु"),
    ("rahechha", "रहेछ", "रहेछ"),
    ("rahecha", "रहेछ", "रहेछ"),
    ("raichhan", "रैछन्", "रहेछन्"),
    ("raichan", "रैछन्", "रहेछन्"),
    ("raichhau", "रैछौ", "रहेछौ"),
    ("raichau", "रैछौ", "रहेछौ"),
    ("raichhu", "रैछु", "रहेछु"),
    ("raichu", "रैछु", "रहेछु"),
    ("raichha", "रैछ", "रहेछ"),
    ("raicha", "रैछ", "रहेछ"),
    ("raixaina", "रैछैन", "रहेनछ"),
    ("raixan", "रैछन्", "रहेछन्"),
    ("raixau", "रैछौ", "रहेछौ"),
    ("raixas", "रैछस्", "रहेछस्"),
    ("raixin", "रैछिन्", "रहेछिन्"),
    ("raixu", "रैछु", "रहेछु"),
    ("raixa", "रैछ", "रहेछ"),
    ("rachhan", "राछन्", "रहेछन्"),
    ("rachan", "राछन्", "रहेछन्"),
    ("rachhau", "राछौ", "रहेछौ"),
    ("rachau", "राछौ", "रहेछौ"),
    ("rachhu", "राछु", "रहेछु"),
    ("rachu", "राछु", "रहेछु"),
    ("rachha", "राछ", "रहेछ"),
    ("racha", "राछ", "रहेछ"),
];
const RAHECHHA_TAILS: &[&str] = &[
    "रहेछन्", "रहेछौ", "रहेछु", "रहेछ", "रहेनछ", "राछैन", "राछन्", "राछौ", "राछु", "राछ", "रैछन्", "रैछौ", "रैछु", "रैछ", "रछन्", "रछौ",
    "रछु", "रछ", "रचा", "रक्षा",
];
fn parse_chat_rahechha(key: &str) -> Option<(&str, &'static str, &'static str, &'static str)> {
    if key.len() < 4 || key.len() > 40 || !key.bytes().all(|b| b.is_ascii_lowercase()) {
        return None;
    }
    CHAT_RAHECHHA.iter().find(|(ending, _, _)| key.ends_with(ending)).map(|(ending, chat, formal)| {
        let stem = &key[..key.len() - ending.len()];
        (stem, *ending, *chat, *formal)
    })
}
fn strip_rahechha_tail(word: &str) -> Option<&str> {
    RAHECHHA_TAILS.iter().find_map(|tail| word.strip_suffix(tail))
}
fn known_stem(stem: &str) -> Option<String> {
    Dictionaries::shared().lexicon.get(stem).and_then(|v| v.iter().find(|s| native(s)).cloned())
}
fn progressive_prefix(stem: &str, prefix: &str, known: Option<&str>) -> bool {
    if !stem.ends_with('i') || prefix.is_empty() {
        return false;
    }
    let d = Dictionaries::shared();
    // भइ, गइ, आइ keep their progressive reading. A known word of its own (कति, उनी) does not.
    // काटिरहेको is not रहेछ, so only a रहेछ form counts.
    prefix.ends_with('इ')
        || d.frequency(&format!("{prefix}रहेछ")) > 0
        || d.frequency(&format!("{prefix}रहेछन्")) > 0
        || (known.is_none() && prefix.ends_with('ि'))
}
fn chat_rahechha_prefix(stem: &str, current: Option<&str>) -> Option<String> {
    if stem.is_empty() {
        return Some(String::new());
    }
    if stem.len() < 2 {
        return None;
    }
    let known = known_stem(stem);
    let current_prefix = current.and_then(strip_rahechha_tail).filter(|p| !p.is_empty());
    if let Some(prefix) = current_prefix {
        if progressive_prefix(stem, prefix, known.as_deref()) {
            return Some(prefix.to_string());
        }
        if let Some(word) = &known {
            if word != prefix && Dictionaries::shared().frequency(word) > Dictionaries::shared().frequency(prefix) {
                return Some(word.clone());
            }
        }
        return Some(prefix.to_string());
    }
    known.or_else(|| base(stem).into_iter().find(|c| native(c)))
}
/// First choice and the full रहेछ form for a chat spelling of रहेछ.
fn chat_rahechha_forms(key: &str, current: Option<&str>) -> Option<(String, String)> {
    let (stem, ending, chat, formal) = parse_chat_rahechha(key)?;
    let dropped_h = !ending.contains("chh") && !ending.contains("hech");
    // रहेनछ is the negative, and राछैन already comes first. Leave those as they are.
    if ending.ends_with("aina") {
        return None;
    }
    if stem.is_empty() {
        // raicha and rahechha already give रैछ and रहेछ. racha is रचा, not रक्षा.
        if matches!(key, "raicha" | "raichha" | "rahecha" | "rahechha" | "raichhan" | "raichhau" | "raichhu" | "rahechhan" | "rahechhau") {
            return None;
        }
        if key == "racha" {
            return Some(("रचा".into(), "रहेछ".into()));
        }
        if dropped_h {
            return None;
        }
        return Some((chat.into(), formal.into()));
    }
    // A dropped h is ambiguous on its own (parcha is पर्छ). Joined to a known word it is रहेछ.
    if dropped_h && known_stem(stem).is_none() && current.and_then(strip_rahechha_tail).is_none() {
        return None;
    }
    let prefix = chat_rahechha_prefix(stem, current)?;
    let d = Dictionaries::shared();
    let first = d.lexicon.get(key).and_then(|v| v.first().cloned()).unwrap_or_else(|| format!("{prefix}{chat}"));
    Some((first, format!("{prefix}{formal}")))
}
fn chat_rahechha_first(key: &str, current: Option<&str>) -> Option<String> {
    chat_rahechha_forms(key, current).map(|(first, _)| first)
}
fn apply_chat_rahechha(key: &str, list: &mut Vec<String>) {
    let current = list.iter().find(|c| native(c)).cloned();
    let Some((first, formal)) = chat_rahechha_forms(key, current.as_deref()) else { return };
    let reviewed = Dictionaries::shared().lexicon.contains_key(key);
    if !reviewed {
        list.retain(|w| w != &first && w != &formal);
        let at = list.iter().position(|c| native(c)).unwrap_or(0);
        if formal != first {
            list.insert(at, formal.clone());
        }
        list.insert(at, first.clone());
    } else if formal != first && !list.iter().any(|w| w == &formal) {
        let at = list.iter().position(|c| native(c)).map(|i| i + 1).unwrap_or(0);
        list.insert(at.min(list.len()), formal.clone());
    }
    if matches!(key, "rachha" | "racha") {
        for extra in ["रहेछ", "राछ", "रक्षा"] {
            if extra != first && extra != formal && !list.iter().any(|w| w == extra) {
                let at = list.iter().position(|c| c == &first).map(|i| i + 1).unwrap_or(list.len());
                list.insert(at.min(list.len()), extra.into());
            }
        }
    }
    *list = unique(list.drain(..));
}
/// A Nepali word people write with an English one's letters (an is also अँ, han and haan are
/// also हँ, moon is मन in loose chat spelling), the full spelling of a word typed the short spoken
/// way (raichha is रैछ, for रहेछ), or the े reading of a final -ey (gharey is घरे, as maley is माले).
fn extra_choice(key: &str) -> Option<String> {
    match key {
        "an" => return Some("अँ".into()),
        "han" | "haan" => return Some("हँ".into()),
        "moon" => return Some("मन".into()),
        "raichha" | "raicha" => return Some("रहेछ".into()),
        _ => {}
    }
    let d = Dictionaries::shared();
    let stem = key.strip_suffix("ey").filter(|s| s.len() >= 2 && !s.ends_with(['a', 'e', 'i', 'o', 'u']) && !s.contains('y'))?;
    if d.lexicon.contains_key(key) || d.english_common(key) {
        return None;
    }
    candidates(&format!("{stem}e")).into_iter().find(|w| native(w) && w.ends_with('े'))
}
/// Spellings of a word typed with a final n that write it with anusvara or chandrabindu
/// instead, when Nepali text uses them: kan also offers कं and काँ, naun offers नौँ and
/// नौं. The spelling model's list is short and a dictionary entry can hide these, so they
/// are added as choices even when a list already covers the word.
fn final_nasals(key: &str) -> Vec<String> {
    if key.len() < 3 || !key.ends_with('n') || !key.bytes().all(|b| b.is_ascii_lowercase()) {
        return vec![];
    }
    let d = Dictionaries::shared();
    if d.lexicon.contains_key(key) || d.stays_english(key) {
        return vec![];
    }
    let mut out: Vec<String> = fallback::modelled(key)
        .into_iter()
        .map(|(w, _, _)| w)
        .filter(|w| w.ends_with(['ं', 'ँ']) && d.frequency(w) > 0)
        .collect();
    if let Some(stem) = phonetic(key).strip_suffix('न') {
        for mark in ['ं', 'ँ'] {
            let word = format!("{stem}{mark}");
            if d.frequency(&word) > 0 {
                out.push(word);
            }
        }
    }
    out.retain(|w| !crate::dictionary::non_nepali(w));
    unique(out)
}
/// The consonants and typed vowels of a word, ignoring what Roman typing does not show
/// reliably: अ/आ, vowel length, aspiration, ट/त and ड/द, the three sibilants, ब/व,
/// nasal letters versus ं, ँ, ः and the virama. हल and हाल have the same shape;
/// भएकी and भएको, नाम and नाममा do not.
pub(crate) fn shape(word: &str) -> String {
    let mut out = String::new();
    for ch in word.chars() {
        let part = match ch {
            'क' | 'ख' => "k",
            'ग' | 'घ' => "g",
            'च' | 'छ' => "c",
            'ज' | 'झ' => "j",
            'ट' | 'ठ' | 'त' | 'थ' => "t",
            'ड' | 'ढ' | 'द' | 'ध' => "d",
            'प' | 'फ' => "p",
            'ब' | 'भ' | 'व' => "b",
            'श' | 'ष' | 'स' => "s",
            'ङ' | 'ञ' | 'ण' | 'न' | 'म' | 'ं' => "N",
            'य' => "y",
            'र' => "r",
            'ल' => "l",
            'ह' => "h",
            'ि' | 'ी' => "i",
            // A separate इ after a letter is a sound of its own: भाइ is not भि.
            'इ' | 'ई' if !out.is_empty() => "'i",
            'इ' | 'ई' => "i",
            'ु' | 'ू' | 'उ' | 'ऊ' => "u",
            'े' | 'ए' => "e",
            'ै' | 'ऐ' => "E",
            'ो' | 'ओ' => "o",
            'ौ' | 'औ' => "O",
            'ृ' | 'ऋ' => "ri",
            _ => "",
        };
        // A repeated vowel is one sound (थिइन्, थिईन).
        if part.len() == 1 && "iueoEO".contains(part) && out.ends_with(part) {
            continue;
        }
        out.push_str(part);
    }
    out
}
/// The everyday spelling NepType writes for a formal one: ं for a nasal letter before a
/// consonant of its class (सञ्चालन → संचालन), त्व for त्त्व.
pub(crate) fn everyday(word: &str) -> String {
    let chars: Vec<char> = word.chars().collect();
    let mut out = String::new();
    let mut i = 0;
    while i < chars.len() {
        let nasal_of = |c: char| match c {
            'क'..='घ' => Some('ङ'),
            'च'..='झ' => Some('ञ'),
            'ट'..='ढ' => Some('ण'),
            'त'..='ध' => Some('न'),
            'प'..='भ' => Some('म'),
            _ => None,
        };
        if i + 2 < chars.len() && chars[i + 1] == '्' && nasal_of(chars[i + 2]) == Some(chars[i]) {
            out.push('ं');
            i += 2;
            continue;
        }
        out.push(chars[i]);
        i += 1;
    }
    out.replace("त्त्व", "त्व")
}
/// One typed syllable: a consonant or cluster with its vowel (ka, kha, bhaa, nga, i).
fn syllable(text: &str) -> bool {
    let typed = text.to_lowercase();
    let vowel = typed.trim_start_matches(|c: char| !"aeiou".contains(c));
    let reading = phonetic(&typed);
    ["a", "aa", "i", "ii", "u", "uu", "e", "o"].contains(&vowel)
        && reading.chars().filter(|c| ('क'..='ह').contains(c)).count() <= 1
}
/// Everyday spellings NepType keeps first, with any ending after them: ठूलो, रुप, सहर.
pub(crate) const EVERYDAY_STEMS: [&str; 3] = ["ठूल", "रुप", "सहर"];
/// Chat endings that write छ as x, longest first.
const CHAT_X_ENDINGS: [&str; 12] = ["xainan", "xainas", "xainau", "xaina", "xaun", "xau", "xan", "xas", "xin", "xa", "xu", "xe"];
fn chat_chha_ending(word: &str) -> bool {
    ["छैनस्", "छैनन्", "छैनौ", "छैन", "छिन्", "छौँ", "छस्", "छन्", "छौ", "छु", "छे", "छ"].iter().any(|e| word.ends_with(e))
}
fn x_between_vowels(key: &str) -> bool {
    let b = key.as_bytes();
    b.windows(3).any(|w| b"aeiou".contains(&w[0]) && w[1] == b'x' && b"aeiou".contains(&w[2]))
}
/// Whether a छ form from a chat x spelling is a real Nepali word: Nepali text uses it,
/// its stem is a known verb, or a generated क्स reading hid a common word plus छ (कतैछ).
fn chat_chha_known(key: &str, current: &str, word: &str) -> bool {
    let d = Dictionaries::shared();
    if d.frequency(word) > 0 {
        return true;
    }
    // रैछन् is known when रैछ is: drop the person ending and keep छ.
    for (long, short) in [("छैनन्", "छैन"), ("छैनस्", "छैन"), ("छैनौ", "छैन"), ("छैन", "छ"), ("छिन्", "छ"), ("छन्", "छ"), ("छौँ", "छ"), ("छौ", "छ"), ("छस्", "छ"), ("छु", "छ"), ("छे", "छ")] {
        if let Some(stem) = word.strip_suffix(long) {
            if d.frequency(&format!("{stem}{short}")) > 0 {
                return true;
            }
        }
    }
    const ENDS: [&str; 12] = ["छैनस्", "छैनन्", "छैनौ", "छैन", "छिन्", "छौँ", "छस्", "छन्", "छौ", "छु", "छे", "छ"];
    let Some(stem) = ENDS.iter().find_map(|e| word.strip_suffix(e)).filter(|s| !s.is_empty()) else {
        return false;
    };
    // Strip only the participle vowel (गरे → गर, खाइ → खा), not the stem vowel.
    let verb = stem
        .strip_suffix(['े', 'ै', 'ि', 'ी', 'ु', 'ू', 'ो', 'ौ', 'ए', 'ऐ', 'इ', 'ई', 'उ', 'ऊ', 'ओ', 'औ'])
        .unwrap_or(stem);
    if verb.chars().count() >= 2 {
        let evidence = |endings: &[&str]| {
            let counts: Vec<u32> = endings.iter().map(|e| d.frequency(&format!("{verb}{e}"))).collect();
            counts.iter().filter(|n| **n > 0).count() >= 2 && counts.iter().sum::<u32>() >= VERB_EVIDENCE
        };
        if evidence(&CONSONANT_STEM_ENDINGS) || evidence(&VOWEL_STEM_ENDINGS) {
            return true;
        }
    }
    // कतैछ is कतै plus छ. रेछ is not a word, even though रे is common, so the stem has to
    // be long and the क्स reading unused.
    if d.frequency(current) > 0 || !current.contains("क्स") || stem.chars().count() < 3 || d.frequency(stem) < fallback::WEIGHTS.min_count {
        return false;
    }
    let prefix = CHAT_X_ENDINGS.iter().find_map(|e| key.strip_suffix(e)).unwrap_or("");
    if prefix.len() < 3 {
        return false;
    }
    candidates(prefix).into_iter().find(|c| native(c)).is_some_and(|first| first == stem)
}
/// Chat writes छ as x, including between vowels: raixa is रैछ, garexa is गरेछ. x between
/// vowels stays क्स in English and loanwords (taxi, रेक्सा), and क्ष stays क्ष (रक्षा, दीक्षा).
fn chat_x_as_chha(key: &str, current: &str) -> Option<String> {
    if key.len() < 3 || !key.bytes().all(|b| b.is_ascii_lowercase()) || !key.contains('x') || current.contains('छ') {
        return None;
    }
    if !CHAT_X_ENDINGS.iter().any(|e| key.ends_with(e)) {
        return None;
    }
    let d = Dictionaries::shared();
    if d.english_common(key) || d.stays_english(key) || english_spelling(key).is_some() || current.contains('ष') {
        return None;
    }
    // A common क्स word keeps its reading (नक्सा, अलेक्सा, डिलक्स).
    if d.frequency(current) >= 20 {
        return None;
    }
    let rewritten = key.replace('x', "chh");
    let word = signals::applied(&rewritten, plain_candidates_with_chat(&rewritten, false)).into_iter().find(|c| native(c))?;
    (chat_chha_ending(&word) && word != current && chat_chha_known(key, current, &word)).then_some(word)
}
/// A better first word than `current` for the typed `key`, from the suggestions `options`
/// or a fuller spelling of the key; None keeps `current`.
fn better_first(key: &str, current: &str, options: &[String]) -> Option<String> {
    let better = more_usual(key, current, options);
    let first = better.as_deref().unwrap_or(current);
    // A spelling set in common-spelling-preferences.json is not put to the vote.
    let settled = Dictionaries::shared().settled(key) && Dictionaries::shared().lexicon.get(key).is_some_and(|v| v[0] == first);
    let marked = if settled { None } else { nasal_mark(key, first, options) };
    let now = marked.as_deref().unwrap_or(first);
    chat_x_as_chha(key, now).or_else(|| missing_nasal(key, now)).or(marked).or(better)
}
/// Verb stems with a nasal vowel of their own, as read without it and as written.
const NASAL_STEMS: [(&str, &str); 21] = [
    ("हस", "हाँस"),
    ("गस", "गाँस"),
    ("कप", "काँप"),
    ("फ्यक", "फ्याँक"),
    ("अगाल", "अँगाल"),
    ("हास", "हाँस"),
    ("फ्याक", "फ्याँक"),
    ("भाच", "भाँच"),
    ("टास", "टाँस"),
    ("जाच", "जाँच"),
    ("काप", "काँप"),
    ("गास", "गाँस"),
    ("चुड", "चुँड"),
    ("ढाट", "ढाँट"),
    ("साच", "साँच"),
    ("छाट", "छाँट"),
    ("बाध", "बाँध"),
    ("बाड", "बाँड"),
    ("हिड", "हिँड"),
    ("सुघ", "सुँघ"),
    ("बिउझ", "बिउँझ"),
];
/// What follows a verb stem in its forms, so हस्तलेखन is not read as one of हाँस्नु.
const VERB_RESTS: [&str; 20] = [
    "्नु", "्ने", "्न", "्यो", "्यौँ", "्छ", "्थ", "्दै", "्दा", "्दिन", "ेको", "ेका", "ेकी", "ेर", "िने", "िन्छ", "िए", "ियो", "िरह", "िसक",
];
/// Second parts, besides the usual endings, that keep a nasal word as it is (गाउँभरि, नयाँपन).
const NASAL_JOINS: [&str; 9] = ["भरि", "प्रति", "कै", "मै", "पट्टि", "पन", "तर्फ", "अनुसार", "जसो"];
/// The nasal vowel left out of a form Nepali text seldom has, restored from the stem: the word
/// before an ending (thaudekhi is ठाउँदेखि), a verb in -उँछ, -उँथ्यो or -ँदा (pathauchhin is
/// पठाउँछिन्, bhanida भनिँदा, chahada चाहँदा) and a verb with its own nasal (hasnu is हाँस्नु).
/// A form Nepali text does use is left alone.
fn missing_nasal(key: &str, current: &str) -> Option<String> {
    let d = Dictionaries::shared();
    let least = fallback::WEIGHTS.min_count;
    let reviewed = d.lexicon.get(key).and_then(|v| v.first()).is_some_and(|w| w == current);
    if reviewed || english_spelling(key).is_some() || !native(current) || current.contains('ं') || d.frequency(current) >= least {
        return None;
    }
    // Chat spelling writes छ as x (garxaun is गर्छौँ), which the word lists seldom have.
    if ["xa", "xu", "xau", "xaun", "xan", "xin", "xe", "xas"].iter().any(|v| key.ends_with(v)) && !current.contains('छ') {
        let verb = |c: &String| ["छ", "छु", "छौ", "छौँ", "छन्", "छिन्", "छे", "छस्"].iter().any(|e| c.ends_with(e));
        // Lenexa and Omaxe are not verbs: the form or its stem has to be known.
        let known = |c: &String| {
            let stem = c.split_once('छ').map_or("", |v| v.0).trim_end_matches(['्', 'न', 'ँ', 'उ', 'ं']);
            d.frequency(c) > 0 || [&CONSONANT_STEM_ENDINGS[..], &VOWEL_STEM_ENDINGS[..]].iter().any(|e| {
                let counts: Vec<u32> = e.iter().map(|e| d.frequency(&format!("{stem}{e}"))).collect();
                counts.iter().filter(|n| **n > 0).count() >= 2 && counts.iter().sum::<u32>() >= VERB_EVIDENCE
            })
        };
        // x is छ. The rewritten chh spelling must not pick up the chat रहेछ rule (garaxa is गरछ).
        let rewritten = key.replace('x', "chh");
        let options = signals::applied(&rewritten, plain_candidates_with_chat(&rewritten, false));
        return options.into_iter().find(|c| native(c)).filter(verb).filter(known);
    }
    // garxaun read letter by letter ends in -छौन, which no word does.
    if let Some(stem) = current.strip_suffix("छौन") {
        let form = format!("{stem}छौँ");
        return missing_nasal(key, &form).or(Some(form));
    }
    let shown = |stem: &str, endings: &[&str]| {
        let counts: Vec<u32> = endings.iter().map(|e| d.frequency(&format!("{stem}{e}"))).collect();
        counts.iter().filter(|n| **n > 0).count() >= 2 && counts.iter().sum::<u32>() >= VERB_EVIDENCE
    };
    // -उँछ and the like after a stem in a vowel; a final n is न् here (पठाउँछिन्).
    const AFTER_U: [(&str, &str); 19] = [
        ("छौँ", "छौँ"),
        ("थ्यौँ", "थ्यौँ"),
        ("थेँ", "थेँ"),
        ("छ", "छ"),
        ("च", "छ"),
        ("चा", "छ"),
        ("छु", "छु"),
        ("छौ", "छौ"),
        ("छे", "छे"),
        ("छस्", "छस्"),
        ("छन्", "छन्"),
        ("छन", "छन्"),
        ("छिन्", "छिन्"),
        ("छिन", "छिन्"),
        ("थ्यो", "थ्यो"),
        ("थे", "थे"),
        ("थ्यौ", "थ्यौ"),
        ("थिन्", "थिन्"),
        ("थिन", "थिन्"),
    ];
    for (read, written) in AFTER_U {
        if let Some(stem) = current.strip_suffix(read).and_then(|v| v.strip_suffix('उ')) {
            // -ाउछौँ is a verb whatever the stem; काउच may be another word.
            if shown(stem, &VOWEL_STEM_ENDINGS) || (stem.ends_with('ा') && read != "छ" && !read.starts_with('च')) {
                return Some(format!("{stem}उँ{written}"));
            }
        }
    }
    // "Let us" is -औँ (herau is हेरौँ); a consonant stem has no form in -औ.
    if let Some(stem) = current.strip_suffix('ौ').filter(|v| v.ends_with(|c| ('क'..='ह').contains(&c)) && !v.ends_with(['य', 'छ'])) {
        if shown(stem, &CONSONANT_STEM_ENDINGS) {
            return Some(format!("{stem}ौँ"));
        }
    }
    // The rest is a guess from the stem, so any use of the word as read rules it out (सिदा).
    if d.frequency(current) > 0 {
        return None;
    }
    // -ँदा, -ँदै and what follows them.
    for tail in ["दा", "दो", "दी", "दै"].into_iter().chain(PRESENT_ENDINGS.iter().map(|(_, dev)| *dev)) {
        let Some(stem) = current.strip_suffix(tail) else { continue };
        let known = match stem.chars().last() {
            Some('उ') => shown(stem.strip_suffix('उ').unwrap_or(stem), &VOWEL_STEM_ENDINGS),
            // भनिन्छ, गराइने; and चाहन्छ, बिर्सनु, whose stem ends in a plain consonant. After
            // -इ, दिन is the verb दिनु (pathaidina is पठाइदिन), which takes no nasal.
            Some('ि' | 'इ') => !tail.starts_with("दि") && shown(stem, &["न्छ", "ने", "एको", "एका", "यो", "न्थ्यो", "नु"]),
            Some('ु') => stem.ends_with("नुहु"),
            Some('क'..='ह') => shown(stem, &["न्छ", "न्छन्", "ने", "नु", "न", "न्थ्यो"]),
            _ => false,
        };
        if known {
            return Some(format!("{stem}ँ{tail}"));
        }
    }
    // The causative has a short vowel (हसायो is हँसायो).
    if let Some(rest) = current.strip_prefix("हसा").filter(|r| !r.is_empty()) {
        return Some(format!("हँसा{rest}"));
    }
    for (read, written) in NASAL_STEMS {
        let verb = |rest: &&str| VERB_RESTS.iter().any(|r| rest.starts_with(r)) || ["े", "ी"].contains(rest);
        if let Some(rest) = current.strip_prefix(read).filter(verb).filter(|r| read != "हस" || !r.starts_with('ि')) {
            return Some(format!("{written}{rest}"));
        }
    }
    let plain = current.replace('ँ', "");
    fallback::ending_forms().chain(NASAL_JOINS).find_map(|ending| {
        let stem = plain.strip_suffix(ending).filter(|s| s.chars().count() >= 3)?;
        let word = fallback::nasalised(key, stem)?;
        let whole = format!("{word}{ending}");
        // Never at the cost of a nasal that is already there (पाँचौँमा).
        let marks = |w: &str| w.matches('ँ').count();
        (marks(&whole) > marks(current) && d.frequency(&word) >= 20 && d.frequency(&word) >= 5 * d.frequency(stem)).then_some(whole)
    })
}
/// Words NepType writes with the dot, as most people do, where the formal rule has ँ.
const EVERYDAY_DOTS: [&str; 3] = ["तपाईं", "काठमाडौं", "काठमाण्डौं"];
/// `current` with the nasal mark Nepali writes, when it has the wrong one or has it in the
/// wrong place. A native word's nasal vowel takes चन्द्रविन्दु, also above a vowel sign (एघारौँ,
/// सधैँ, पहेँलो), where Hindi changes to the dot; शिरविन्दु belongs to words from Sanskrit,
/// mostly before य र ल व श ष स ह (सांस्कृतिक, संसार). The old word lists mix the two, so the
/// count of each spelling in Nepali text decides, leaning to ँ where the rule asks for it.
fn nasal_mark(key: &str, current: &str, options: &[String]) -> Option<String> {
    let d = Dictionaries::shared();
    let least = fallback::WEIGHTS.min_count;
    let count = |w: &str| d.frequency(w).max(fallback::stem_count(w));
    if EVERYDAY_DOTS.iter().any(|w| current.starts_with(w)) {
        return None;
    }
    // A final n typed for a nasal ाँ: jahan is जहाँ and nayan नयाँ, not जहान and नयन.
    if let Some(stem) = current.strip_suffix('न').filter(|_| key.ends_with("an")) {
        let word = format!("{}ाँ", stem.trim_end_matches('ा'));
        return (d.frequency(&word) >= 20 * d.frequency(current).max(least)).then_some(word);
    }
    // स्वयं and एवं are written with the dot far more than with म्.
    if let Some(stem) = current.strip_suffix("म्").filter(|_| key.ends_with('m')) {
        let word = [format!("{stem}ँ"), format!("{stem}ं")].into_iter().max_by_key(|w| d.frequency(w))?;
        return (d.frequency(&word) >= 2 * d.frequency(current).max(least)).then_some(word);
    }
    let (dot, moon) = (current.contains('ं'), current.contains('ँ'));
    if dot == moon {
        return None;
    }
    let seen = count(current);
    let chars: Vec<char> = current.chars().collect();
    let at = chars.iter().position(|c| matches!(c, 'ं' | 'ँ'))?;
    let vowel = at.checked_sub(1).map(|i| chars[i]).filter(|c| ('ा'..='ौ').contains(c) || ('आ'..='औ').contains(c));
    let rest: String = chars[at + 1..].iter().collect();
    let last = vowel.is_some() && (rest.is_empty() || fallback::is_ending(&rest));
    let above = matches!(vowel, Some('े' | 'ै' | 'ो' | 'ौ' | 'ए' | 'ऐ' | 'ओ' | 'औ'));
    let swapped = if dot { current.replace('ं', "ँ") } else { current.replace('ँ', "ं") };
    let other = count(&swapped);
    let enough = match (dot, last, above) {
        (true, true, _) => 5 * other >= seen,
        (true, false, true) => 2 * other >= seen,
        // ँ above a vowel sign is native (बेँसीमा), so only a word far more common with ं loses it.
        (false, false, true) => other >= 20 * seen.max(1),
        (false, true, _) => false,
        _ => other >= 2 * seen,
    };
    // A rare first-person form (सुनें) follows the rule without a count of its own, and no
    // native word ends in ौं.
    if (other >= least && enough) || (dot && last && above && (seen < least || current.ends_with("ौं"))) {
        return Some(swapped);
    }
    // A generated spelling Nepali text never uses (अँफुसँगै, अँध्याँरो) gives way to the known word
    // with the same letters (आफूसँगै, अँध्यारो). A mark at the end is a verb's person (खाएँ,
    // गइनँ), so it stays.
    if seen > 0 || last || rest.is_empty() {
        return None;
    }
    let letters = shape(&current.replace('ं', ""));
    options
        .iter()
        .take(5)
        .filter(|o| o.contains(['ँ', 'ं']) && shape(&o.replace('ं', "")) == letters && count(o) >= least)
        .max_by_key(|o| count(o))
        .cloned()
}
/// The more common word `better_first` prefers, before its nasal mark is checked.
fn more_usual(key: &str, current: &str, options: &[String]) -> Option<String> {
    let d = Dictionaries::shared();
    // A reviewed entry's first spelling always stays first, and two letters without a vowel
    // are an abbreviation or initials (Dr), not a word.
    let initials = key.len() <= 2 && !key.contains(['a', 'e', 'i', 'o', 'u']);
    // NepType writes these everyday spellings even where formal text uses another (रुप, not रूप).
    let everyday_spelling = EVERYDAY_STEMS.iter().any(|stem| current.starts_with(stem)) || current.contains("महत्व");
    if initials || everyday_spelling || went_form(key).is_some_and(|w| w == current) || d.lexicon.get(key).and_then(|v| v.first()).is_some_and(|w| w == current) {
        return None;
    }
    let top: Vec<&String> = options.iter().take(5).filter(|o| native(o) && o.as_str() != current).collect();
    // A word ending in म keeps the मा ending typed after it (paschimma is पश्चिममा).
    if key.ends_with("mma") && current.ends_with('म') {
        let with_ending = format!("{current}मा");
        if top.iter().any(|o| **o == with_ending) {
            return Some(with_ending);
        }
    }
    // In a Nepali sentence a common Nepali word beats a rare English loan spelling of the
    // same letters (pat is पात; car stays कार, as कर is not ten times as common). The word
    // keeps the typed vowels: bot is not बाट.
    if english_spelling(key) == Some(current) && !d.lexicon.contains_key(key) {
        let floor = 10 * d.frequency(current).max(20);
        let typed = shape(&phonetic(key));
        if let Some(word) = top.iter().filter(|o| d.frequency(o) >= floor && shape(o) == typed).max_by_key(|o| d.frequency(o)) {
            return Some((*word).clone());
        }
    }
    // An English word keeps its usual Nepali spelling (call is कल, not काल), and a long
    // final vowel typed out stays long (bhii is भी).
    if english_spelling(key) == Some(current) || (["ii", "ee", "uu", "oo"].iter().any(|v| key.ends_with(v)) && current.ends_with(['ी', 'ू'])) {
        return None;
    }
    // A generated ा before इ that Nepali text never uses (gaisakeko as गाइसकेको) gives way to
    // the same word without it (गइसकेको).
    if d.frequency(current) == 0 && !key.contains("aa") {
        if let Some(word) = top.iter().find(|o| d.frequency(o) >= fallback::WEIGHTS.min_count && short_before_i(current, o)) {
            return Some((*word).clone());
        }
    }
    if let Some(noun) = current.strip_suffix('ै').filter(|_| key.ends_with("ai")).and_then(|stem| noun_in_ai(stem, d.frequency(current))) {
        return Some(noun);
    }
    dya_typed_dhya(key, current)
        .or_else(|| more_common(key, current, options))
        .or_else(|| shraddha_family(key, current))
        .or_else(|| misplaced_nasal(key, current))
        .or_else(|| respelled(key, current))
        .or_else(|| dropped_geminate(key, current))
        .or_else(|| vocalic_r(key, current))
        .or_else(|| aspirated_first(key, current))
        .or_else(|| crate::verb_forms::instead_of(key, current))
        .or_else(|| verb_stem_first(current, options))
}
/// Chat often writes a doubled consonant once: ulekh for उल्लेख, halasam for हालसम्म.
/// The doubled word goes first only when it is the same word as the plain reading
/// with that consonant written twice, Nepali text never uses the plain reading, and
/// the doubled word is common. A real shorter word stays first (utar is उतार,
/// bhan is भन, pata is पात). The plain reading stays among the suggestions.
fn dropped_geminate(key: &str, current: &str) -> Option<String> {
    let d = Dictionaries::shared();
    let seen = d.frequency(current);
    // A reading Nepali text already uses may be a different word (bhan is भन, chine is चिने,
    // utari is उतरी), so only an unused reading is replaced.
    if key.len() < 4 || seen > 0 || d.english_common(key) || !key.bytes().all(|b| b.is_ascii_lowercase()) {
        return None;
    }
    // A joined ending on a known stem (malako is मलको, satako is सातको) is not a dropped geminate.
    if fallback::stem_count(current) >= fallback::WEIGHTS.min_count {
        return None;
    }
    let floor = 50;
    doubled_keys(key)
        .into_iter()
        .filter_map(|doubled| base(&doubled).into_iter().find(|c| native(c)))
        .filter(|word| word != current && has_geminate(word) && undoubled(word) == current && d.frequency(word) >= floor)
        .max_by_key(|word| d.frequency(word))
}
fn has_geminate(word: &str) -> bool {
    let chars: Vec<char> = word.chars().collect();
    chars.windows(3).any(|w| ('क'..='ह').contains(&w[0]) && w[1] == '्' && w[2] == w[0])
}
/// The same word with each doubled consonant written once: उल्लेख → उलेख.
fn undoubled(word: &str) -> String {
    let chars: Vec<char> = word.chars().collect();
    let mut out = String::new();
    let mut i = 0;
    while i < chars.len() {
        if i + 2 < chars.len() && ('क'..='ह').contains(&chars[i]) && chars[i + 1] == '्' && chars[i + 2] == chars[i] {
            out.push(chars[i]);
            i += 3;
        } else {
            out.push(chars[i]);
            i += 1;
        }
    }
    out
}
fn doubled_keys(key: &str) -> Vec<String> {
    let digraphs = ["chh", "kh", "gh", "ch", "jh", "th", "dh", "ph", "bh", "sh"];
    let mut units: Vec<&str> = Vec::new();
    let mut i = 0;
    while i < key.len() {
        if let Some(d) = digraphs.iter().copied().find(|d| key[i..].starts_with(d)) {
            units.push(d);
            i += d.len();
        } else {
            units.push(&key[i..i + 1]);
            i += 1;
        }
    }
    let mut out = Vec::new();
    for (at, unit) in units.iter().enumerate() {
        if matches!(*unit, "a" | "e" | "i" | "o" | "u" | "y") {
            continue;
        }
        if units.get(at + 1) == Some(unit) || (at > 0 && units[at - 1] == *unit) {
            continue;
        }
        let mut doubled = units.clone();
        doubled.insert(at + 1, unit);
        out.push(doubled.concat());
        let alt = match *unit {
            "ch" => Some("cch"),
            "kh" => Some("kkh"),
            "gh" => Some("ggh"),
            "th" => Some("tth"),
            "dh" => Some("ddh"),
            "ph" => Some("pph"),
            "bh" => Some("bbh"),
            _ => None,
        };
        if let Some(alt) = alt {
            let mut replaced = units.clone();
            replaced[at] = alt;
            out.push(replaced.concat());
        }
    }
    out.sort();
    out.dedup();
    out
}
/// The word in -ाइ or -ाई for a final "ai" first read as ै: kamai is कमाइ (earnings), not कमै.
/// Nepali text splits such a word between its two spellings, so they are counted together
/// against the ै word, seen `count` times. The spelling with इ, the one a noun made from a
/// verb takes, gives way only when the other is clearly more common (बनाई).
fn noun_in_ai(stem: &str, count: u32) -> Option<String> {
    let d = Dictionaries::shared();
    let (short, long) = (format!("{stem}ाइ"), format!("{stem}ाई"));
    let (shorts, longs) = (d.frequency(&short), d.frequency(&long));
    if shorts + longs < 5 * count.max(fallback::WEIGHTS.min_count) {
        return None;
    }
    Some(if longs > 2 * shorts { long } else { short })
}
/// A nasal vowel the reading put on the wrong syllable: gahu read as गँहु, when Nepali
/// writes गहुँ far more often.
fn misplaced_nasal(key: &str, current: &str) -> Option<String> {
    let d = Dictionaries::shared();
    if !current.contains('ँ') || current.ends_with('ँ') || !key.ends_with(['a', 'i', 'u', 'o']) {
        return None;
    }
    let word = base(&format!("{key}n")).into_iter().find(|c| native(c))?;
    (word.ends_with('ँ')
        && word.replace('ँ', "") == current.replace('ँ', "")
        && d.frequency(&word) >= 10 * d.frequency(current).max(fallback::WEIGHTS.min_count))
    .then_some(word)
}
/// Every copy of `key` with one `from` replaced by `to`.
/// द्य typed with an h, as it is often said: vidhyalay is विद्यालय and vidhyarthi is विद्यार्थी,
/// as udhyog is उद्योग (issue 328). Only when Nepali text never uses the ध्य reading, or uses
/// the द्य word far more: madhya, dhyan and adhyaksha keep their ध्य.
fn dya_typed_dhya(key: &str, current: &str) -> Option<String> {
    if !key.contains("dhy") || !key.bytes().all(|b| b.is_ascii_lowercase()) {
        return None;
    }
    let d = Dictionaries::shared();
    let floor = fallback::WEIGHTS.min_count.max(10 * d.frequency(current));
    let mut keys = each_replaced(key, "dhy", "dy");
    keys.push(key.replace("dhy", "dy"));
    keys.into_iter()
        .filter_map(|k| candidates(&k).into_iter().find(|c| native(c)))
        .filter(|w| w != current && w.contains("द्य") && d.frequency(w) >= floor)
        .max_by_key(|w| d.frequency(w))
}
/// A word with the letters Roman typing cannot tell apart made the same: ब and व, त and ट,
/// द and ड, न and ण, and the three sibilants. Vowel length is left alone: Nepali text is not
/// consistent enough about it to overrule a reading (आइमाईको, not आइमाइको).
fn same_typed_letters(a: &str, b: &str) -> bool {
    let plain = |w: &str| -> String {
        w.chars()
            .map(|c| match c {
                'व' => 'ब',
                'ट' => 'त',
                'ठ' => 'थ',
                'ड' => 'द',
                'ढ' => 'ध',
                'ण' => 'न',
                'श' | 'ष' => 'स',
                other => other,
            })
            .collect()
    };
    plain(a) == plain(b)
}
fn each_replaced(key: &str, from: &str, to: &str) -> Vec<String> {
    key.match_indices(from).map(|(i, _)| format!("{}{to}{}", &key[..i], &key[i + from.len()..])).collect()
}
/// श्रद्धा and the words built on it, typed with s for sh or with one d: sradha is श्रद्धा,
/// shrdhanjali and shradanjali are श्रद्धाञ्जली (issue 447). Only for a reading Nepali text
/// never uses, or the rarer श्रद्धांजलि, so श्राद्ध (shradha) and शरद (shrada) stay.
fn shraddha_family(key: &str, current: &str) -> Option<String> {
    let rest = key.strip_prefix("shr").or_else(|| key.strip_prefix("sr"))?;
    let rest = rest.strip_prefix('a').unwrap_or(rest);
    // One plain d spells other words too (shradaa is शारदा), so it needs the whole श्रद्धाञ्जली.
    let one_d = |r: &&str| r.starts_with("anjali") || r.starts_with("aanjali");
    let rest = ["ddh", "dh", "dd"].iter().find_map(|d| rest.strip_prefix(d)).or_else(|| rest.strip_prefix('d').filter(one_d))?;
    let d = Dictionaries::shared();
    let count = |w: &str| d.frequency(w).max(fallback::stem_count(w));
    if !rest.starts_with(['a', 'e']) || !(count(current) == 0 || current.starts_with("श्रद्धां")) {
        return None;
    }
    let word = base(&format!("shraddh{rest}")).into_iter().find(|c| native(c))?;
    (word != current && word.starts_with("श्रद्ध") && count(&word) >= fallback::WEIGHTS.min_count).then_some(word)
}
/// A word with ऋ or ृ typed with its letters moved or its vowel left out: rhiday, hirdaya and
/// hrdaya are हृदय, rhitu is ऋतु (issue 103). Only for letters that spell no word otherwise;
/// the word, or the word before its ending (हृदयको), must be one Nepali text uses.
fn vocalic_r(key: &str, current: &str) -> Option<String> {
    let d = Dictionaries::shared();
    let count = |w: &str| d.frequency(w).max(fallback::stem_count(w));
    if key.len() < 4 || !key.bytes().all(|b| b.is_ascii_lowercase()) || count(current) > 0 {
        return None;
    }
    let mut keys = each_replaced(key, "rhi", "hri");
    keys.extend(each_replaced(key, "rhi", "ri"));
    let letters = key.as_bytes();
    let consonant = |at: usize| letters.get(at).is_some_and(|b| !b"aeiouy".contains(b));
    // kirti is कीर्ति, also inside a longer word (dushkirti).
    for (at, _) in key.match_indices("ir").filter(|(at, _)| *at > 0 && !key[*at - 1..].starts_with("kirti") && consonant(at - 1) && consonant(at + 2)) {
        keys.push(format!("{}ri{}", &key[..at], &key[at + 2..]));
    }
    for (at, _) in key.match_indices("hr").filter(|(at, _)| consonant(at + 2)) {
        keys.push(format!("{}hri{}", &key[..at], &key[at + 2..]));
    }
    keys.into_iter()
        .filter_map(|k| base(&k).into_iter().find(|c| native(c)))
        .filter(|w| w.contains(['ऋ', 'ृ']) && count(w) >= fallback::WEIGHTS.min_count)
        .max_by_key(|w| count(w))
}
/// Chat spellings of a word whose usual reading is rare: क्ष typed as chh, ch or kshy
/// (chhetra, sikshya), x for छ (pardaxa), a final e for ै (dhere), and spoken short
/// forms (thyo for थियो, bhako for भएको, rahko for रहेको, baini for बहिनी). The word read from the fuller
/// spelling goes first when it is at least ten times as common; a participle
/// without its े that is itself seen now and then (रहको, गरका) needs a hundred times. The rare
/// reading stays among the suggestions.
fn respelled(key: &str, current: &str) -> Option<String> {
    let d = Dictionaries::shared();
    let seen = d.frequency(current);
    if seen >= 100 || key.len() < 2 || !key.bytes().all(|b| b.is_ascii_lowercase()) {
        return None;
    }
    let consonant_before = |at: usize| at > 0 && !"aeiou".contains(&key[at - 1..at]);
    // Each rule gives the respelled keys and a check on the word they read as.
    type Check = fn(&str, &str) -> bool;
    let any: Check = |_, _| true;
    let mut tries: Vec<(Vec<String>, Check)> = Vec::new();
    let mut ksh = each_replaced(key, "kshy", "ksh");
    ksh.extend(each_replaced(key, "chhy", "ksh"));
    ksh.extend(each_replaced(key, "chh", "ksh"));
    if !key.contains("chh") {
        ksh.extend(each_replaced(key, "ch", "ksh"));
    }
    // क्ष keeps the typed vowels: chhetra is क्षेत्र, but chatraharuko stays छात्रहरूको.
    tries.push((ksh, |current, word| {
        let plain = |w: &str| shape(w).replace("kc", "c").replace('c', "ks").replace("iy", "").replace('y', "");
        plain(current) == plain(word)
    }));
    tries.push((each_replaced(key, "x", "chh"), any));
    if key.ends_with('e') && !key.ends_with("ae") {
        tries.push((vec![format!("{key}i")], |current, word| current.ends_with('े') && word.ends_with('ै')));
    }
    for (short, full) in [("yo", "iyo"), ("ye", "iye")] {
        if key.ends_with(short) && consonant_before(key.len() - 2) {
            tries.push((vec![format!("{}{full}", &key[..key.len() - 2])], any));
        }
    }
    let mut spoken = each_replaced(key, "ako", "aeko");
    spoken.extend(each_replaced(key, "aka", "aeka"));
    tries.push((spoken, any));
    // A dropped e before the participle ending (rahko, garka).
    if let Some(at) = ["ko", "ka", "ki", "ke"].iter().filter_map(|e| key.find(e)).filter(|&i| consonant_before(i) && &key[i - 1..i] != "y").min() {
        tries.push((vec![format!("{}e{}", &key[..at], &key[at..])], |current, word| word.contains("ेक") && !current.contains("ेक")));
    }
    // An h between a and i is often left out, as it is said (baini, pailo).
    tries.push((each_replaced(key, "ai", "ahi"), |_, word| word.contains("हि") || word.contains("ही")));
    // singh is सिंह: the h belongs to the ह after the nasal.
    tries.push((each_replaced(key, "ngh", "nh"), any));
    // A vowel a dropped between two consonants (nepli, nagarplikama), in a word long
    // enough not to be an abbreviation (dr stays as typed).
    let letters: Vec<char> = if key.len() >= 4 { key.chars().collect() } else { Vec::new() };
    let digraph = |a: char, b: char| b == 'h' || (a == 'n' && b == 'g') || (a == 's' && b == 'h');
    let dropped: Vec<String> = (1..letters.len())
        .filter(|&i| {
            let (a, b) = (letters[i - 1], letters[i]);
            !"aeiouy".contains(a) && !"aeiouy".contains(b) && !digraph(a, b) && a != b
        })
        .map(|i| format!("{}a{}", &key[..i], &key[i..]))
        .collect();
    tries.push((dropped, |current, word| shape(word) == shape(current)));
    let floor = 10 * d.frequency(current).max(fallback::WEIGHTS.min_count);
    tries
        .into_iter()
        .flat_map(|(keys, check)| keys.into_iter().map(move |k| (k, check)))
        .filter_map(|(k, check)| {
            let word = base(&k).into_iter().find(|c| native(c))?;
            let sure = seen < 20 || (word.contains("ेक") && !current.contains("ेक") && d.frequency(&word) >= 100 * seen);
            (word != current && sure && d.frequency(&word) >= floor && check(current, &word)).then_some(word)
        })
        .max_by_key(|w| d.frequency(w))
}
/// A letter people often type without its h before another consonant, the letter it is read
/// as, the letter written with the h back, and the letters after which the h is not left out:
/// lekna is लेख्न, but kshetra (क्ष) stays.
struct Unaspirated {
    roman: u8,
    plain: char,
    aspirated: char,
    never_before: &'static [u8],
    /// The only verbs the letter is read this way in; empty for any word.
    verbs: &'static [&'static str],
}
/// k (issue 127); ख्न, ख्छ, ख्य and ख्र are common, and the evidence below keeps रोक्नु, सक्छ
/// and वाक्य as they are. j and d only in बुझ्नु, सोध्नु and पढ्नु: माज्ने (to scrub), ओड्ने and
/// वाद्य are words of their own. padya stays पद्य (a poem).
static UNASPIRATED: [Unaspirated; 4] = [
    Unaspirated { roman: b'k', plain: 'क', aspirated: 'ख', never_before: b"hks", verbs: &[] },
    Unaspirated { roman: b'j', plain: 'ज', aspirated: 'झ', never_before: b"hj", verbs: &["बुझ"] },
    Unaspirated { roman: b'd', plain: 'द', aspirated: 'ध', never_before: b"hd", verbs: &["सोध"] },
    Unaspirated { roman: b'd', plain: 'ड', aspirated: 'ढ', never_before: b"hdy", verbs: &["पढ"] },
];
/// Letters after a half consonant that start a verb ending: लेख्न, लेख्छ, लेख्दै, लेख्यो,
/// लेख्थ्यो, लेख्ला.
const VERB_JOINS: [char; 6] = ['न', 'छ', 'द', 'य', 'थ', 'ल'];
/// The half-ख verbs whose forms are bundled but have no trusted count (issue 127):
/// चाख्नु and जोख्नु. पोख्नु is covered by its verb-stem evidence. Limiting the third tier
/// to these stops names such as kyambraaiko from acquiring invented ख spellings.
const REVIEWED_HALF_KHA_STEMS: [&str; 3] = ["पोख", "चाख", "जोख"];
/// The spellings to offer for a key with an h left out, best first, and whether the first
/// may go before the plain reading.
type Aspirated = (Vec<String>, bool);
/// The spellings a chat word with an h left out after k stands for: lekna is लेख्न, kyal is
/// ख्याल, mukya is मुख्य. Each k before another consonant gets its h back, one at a time;
/// a spelling of that key counts when it reads the k as a half ख and has the typed shape,
/// and when Nepali text backs it: the word itself is common, it is a form of a common verb
/// (लेख्छ, from लेख्नु), or the bundled lists have it and no plain reading of the letters is
/// used at all (चाख्नु). The spelling lists also hold h-less misspellings (लेक्न, सख्न),
/// so being listed is never evidence on its own. It may go first only when no plain reading
/// is common (sakcha stays सक्छ, thakyo थाक्यो).
fn aspiration(key: &str) -> Aspirated {
    if key.len() <= fallback::SHORT_INPUT || key.len() > fallback::MAX_LETTERS || !key.bytes().all(|b| b.is_ascii_lowercase()) {
        return Default::default();
    }
    static CACHE: OnceLock<std::sync::Mutex<HashMap<String, Aspirated>>> = OnceLock::new();
    let cache = CACHE.get_or_init(Default::default);
    if let Some(hit) = cache.lock().unwrap().get(key) {
        return hit.clone();
    }
    let result = read_aspiration(key);
    let mut cache = cache.lock().unwrap();
    if cache.len() >= 4096 {
        cache.clear();
    }
    cache.insert(key.to_string(), result.clone());
    result
}
/// The place in `word` of its `n`th letter of the same class as `letter` (क and ख).
fn nth_of_class(word: &[char], letter: char, n: usize) -> Option<usize> {
    let class = shape(&letter.to_string());
    word.iter().enumerate().filter(|(_, c)| shape(&c.to_string()) == class).nth(n).map(|(i, _)| i)
}
/// How often the verb whose stem ends at `at` in `word` is used, and in how many forms, when
/// `word` is a form of it: लेख्यो and लेख्नुपर्छ are forms of लेख्नु; मुख्य and सख्त are not.
fn verb_at(word: &[char], at: usize) -> (u32, usize) {
    let joined = word.get(at + 1) == Some(&'्') && word.get(at + 2).is_some_and(|c| VERB_JOINS.contains(c));
    if !joined {
        return (0, 0);
    }
    let d = Dictionaries::shared();
    let stem: String = word[..=at].iter().collect();
    // A one-letter stem is a consonant, not a verb: खेर and खे must not pass for forms of ख.
    if stem.chars().count() < 2 {
        return (0, 0);
    }
    let counts: Vec<u32> = CONSONANT_STEM_ENDINGS.iter().map(|e| d.frequency(&format!("{stem}{e}"))).collect();
    (counts.iter().sum(), counts.iter().filter(|n| **n > 0).count())
}
/// Whether the half-ख at `at` belongs to a verb whose bundled forms have no trusted count.
fn reviewed_half_kha_stem(word: &[char], at: usize) -> bool {
    let stem: String = word[..=at].iter().collect();
    REVIEWED_HALF_KHA_STEMS.contains(&stem.as_str())
}
/// The verb-stem evidence at the first क/ख whose root is used: how often the stem's own
/// forms are used, in how many forms, whether it is a reviewed root, and whether the word
/// keeps the stem's half form (राख्नु) rather than a vowel (राखिदिनु) or a wrong च (राख्च).
fn verb_stem(word: &str) -> Option<(u32, usize, bool, bool)> {
    let chars: Vec<char> = word.chars().collect();
    let d = Dictionaries::shared();
    for at in 0..chars.len() {
        if !matches!(chars[at], 'क' | 'ख') {
            continue;
        }
        let stem: String = chars[..=at].iter().collect();
        if stem.chars().count() < 2 {
            continue;
        }
        let counts: Vec<u32> = CONSONANT_STEM_ENDINGS.iter().map(|e| d.frequency(&format!("{stem}{e}"))).collect();
        let evidence = counts.iter().sum();
        let reviewed = REVIEWED_HALF_KHA_STEMS.contains(&stem.as_str());
        if evidence == 0 && !reviewed {
            continue;
        }
        let joined = chars.get(at + 1) == Some(&'्') && chars.get(at + 2).is_some_and(|c| VERB_JOINS.contains(c));
        return Some((evidence, counts.iter().filter(|n| **n > 0).count(), reviewed, joined));
    }
    None
}
/// The spelling with the part-2 differences folded: the sign ा and च/छ. This keeps the
/// rule from touching unrelated shape-equal words (सुख्यो vs सुक्यो, बनाऊ vs बनाउ).
fn verb_spelling(word: &str) -> String {
    word.replace('ा', "").replace('च', "छ")
}
/// A rare full-kh verb form that a short-अ or च reading currently beats: prefer the reading
/// with the verb stem's evidence (issue 127, part 2). It only acts when the current first
/// spelling is rare and the two readings differ only in the part-2 vowel or ending.
fn verb_stem_first(current: &str, options: &[String]) -> Option<String> {
    let d = Dictionaries::shared();
    if d.frequency(current) >= fallback::WEIGHTS.min_count {
        return None;
    }
    let (current_evidence, _, _, current_joined) = verb_stem(current).unwrap_or((0, 0, false, false));
    let target = verb_spelling(current);
    let mut best: Option<(u32, String)> = None;
    for option in options {
        if option == current || !native(option) || verb_spelling(option) != target {
            continue;
        }
        let Some((evidence, forms, reviewed, joined)) = verb_stem(option) else { continue };
        let better = (joined && !current_joined)
            || (reviewed && current_evidence == 0)
            || (evidence >= VERB_EVIDENCE && forms >= 2 && evidence > current_evidence);
        if better && best.as_ref().is_none_or(|(e, _)| evidence > *e) {
            best = Some((evidence, option.clone()));
        }
    }
    best.map(|(_, word)| word)
}
fn read_aspiration(key: &str) -> Aspirated {
    let d = Dictionaries::shared();
    if d.common.contains(key) || d.english_common(key) {
        return Default::default();
    }
    let letters = key.as_bytes();
    let slots: Vec<(usize, &Unaspirated)> = (0..letters.len() - 1)
        .flat_map(|i| UNASPIRATED.iter().filter(move |p| p.roman == letters[i]).map(move |p| (i, p)))
        .filter(|&(i, pair)| {
            let next = letters[i + 1];
            // ck is one k (jackpot).
            !b"aeiou".contains(&next) && !pair.never_before.contains(&next) && (i == 0 || letters[i - 1] != b'c')
        })
        .take(4)
        .collect();
    if slots.is_empty() {
        return Default::default();
    }
    let min = fallback::WEIGHTS.min_count;
    let typed = shape(&phonetic(key));
    // The plain readings of the letters: the first suggestions and the trusted words.
    let rivals: Vec<Vec<char>> = base(key)
        .into_iter()
        .filter(|w| native(w))
        .take(6)
        .chain(fallback::trusted(key, 10).into_iter().map(|(_, w, _)| w))
        .filter(|w| shape(w) == typed)
        .map(|w| w.chars().collect())
        .collect();
    let mut found: Vec<(u8, u32, String)> = Vec::new();
    let mut strong = false;
    for (i, pair) in slots {
        // The k is the `n`th letter of its class in every spelling of this shape.
        let n = phonetic(&key[..i]).chars().filter(|c| shape(&c.to_string()) == shape(&pair.plain.to_string())).count();
        let verb = |word: &[char]| nth_of_class(word, pair.plain, n).map_or((0, 0), |at| verb_at(word, at));
        let plain_here: Vec<&Vec<char>> = rivals.iter().filter(|r| nth_of_class(r, pair.plain, n).is_none_or(|at| r[at] != pair.aspirated)).collect();
        let quiet = plain_here.iter().all(|r| d.frequency(&r.iter().collect::<String>()) == 0 && verb(r.as_slice()).0 == 0);
        strong |= plain_here.iter().any(|r| d.frequency(&r.iter().collect::<String>()) >= min || verb(r.as_slice()).0 >= VERB_EVIDENCE);
        let respelled = format!("{}h{}", &key[..=i], &key[i + 1..]);
        let listed_here = d.intentional(&respelled);
        for spelling in listed(&respelled).into_iter().filter(|w| native(w)) {
            // NepType writes the everyday spelling (जनसंख्या, not जनसङ्ख्या).
            let plain = everyday(&spelling);
            let word = if plain != spelling && (d.frequency(&plain) >= min || d.spelled(&plain)) { plain } else { spelling };
            let chars: Vec<char> = word.chars().collect();
            let Some(at) = nth_of_class(&chars, pair.plain, n) else { continue };
            let stem: String = chars[..=at].iter().collect();
            if !pair.verbs.is_empty() && !pair.verbs.contains(&stem.strip_prefix('न').unwrap_or(&stem)) {
                continue;
            }
            if chars[at] != pair.aspirated
                || chars.get(at + 1) != Some(&'्')
                || shape(&word) != typed
                || !fallback::respects_typing(&respelled, &word)
                || crate::dictionary::non_nepali(&word)
            {
                continue;
            }
            let count = d.frequency(&word).max(fallback::stem_count(&word));
            let (evidence, forms) = verb_at(&chars, at);
            let tier = if count >= min {
                Some((0, count))
            } else if evidence >= VERB_EVIDENCE && forms >= 2 {
                Some((1, evidence))
            } else if quiet && reviewed_half_kha_stem(&chars, at) && (d.spelled(&word) || listed_here.contains(&word)) {
                Some((2, 0))
            } else {
                None
            };
            if let Some((tier, weight)) = tier.filter(|_| found.iter().all(|(_, _, w)| *w != word)) {
                found.push((tier, weight, word));
            }
        }
    }
    // A listed spelling with no use of its own is only for letters nothing else explains.
    if found.iter().any(|(tier, _, _)| *tier < 2) {
        found.retain(|(tier, _, _)| *tier < 2);
    }
    found.sort_by(|a, b| a.0.cmp(&b.0).then(b.1.cmp(&a.1)));
    let offers: Vec<String> = found.into_iter().take(3).map(|(_, _, w)| w).collect();
    let first = !offers.is_empty() && !strong && !d.lexicon.contains_key(key) && english_spelling(key).is_none();
    (offers, first)
}
/// The half ख spelling that goes first in place of `current` for a k typed without its h
/// (lekna is लेख्न), when `current` is no word Nepali text uses (see `aspiration`).
fn aspirated_first(key: &str, current: &str) -> Option<String> {
    if Dictionaries::shared().frequency(current) >= fallback::WEIGHTS.min_count {
        return None;
    }
    let (offers, first) = aspiration(key);
    offers.into_iter().next().filter(|w| first && w != current)
}
/// A suggestion at least five times as common as `current` that spells the same word
/// (see `shape`), from the first five suggestions: हाल for हल, वा for व, थिइन् for थिईन.
/// The everyday spelling is never replaced by its formal form.
/// Half letters inside a word; a final one (थिइन्) does not count.
fn inner_viramas(word: &str) -> usize {
    word.trim_end_matches('्').chars().filter(|&c| c == '्').count()
}
fn more_common(key: &str, current: &str, options: &[String]) -> Option<String> {
    let d = Dictionaries::shared();
    // A first reading Nepali text never uses gives way to any trusted word that differs only
    // in letters Roman typing cannot tell apart (bidambana is विडम्बना, issue 344). Any other
    // word must be five times as common.
    let seen = d.frequency(current);
    let floor = 5 * seen.max(fallback::WEIGHTS.min_count);
    let enough = |o: &str| d.frequency(o) >= floor || (seen == 0 && d.frequency(o) >= fallback::WEIGHTS.min_count && same_typed_letters(o, current));
    let target = shape(current);
    let typed_long = ["ii", "ee", "uu", "oo"].iter().any(|v| key.contains(v));
    let doubled = key.as_bytes().windows(2).any(|p| p[0] == p[1] && !b"aeiou".contains(&p[0]));
    let long_signs = |w: &str| w.chars().filter(|c| matches!(c, 'ी' | 'ू')).count();
    // liiyo keeps the इ it typed out (लिइयो, not लियो).
    let vowels = |w: &str| w.chars().filter(|c| ('ऄ'..='औ').contains(c) || ('ा'..='ौ').contains(c)).count();
    options
        .iter()
        .take(5)
        .filter(|o| native(o) && o.as_str() != current && enough(o))
        .filter(|o| shape(o) == target && everyday(o) != current)
        // A final a typed out keeps its ा (jata is जता, not जात), and a typed cluster keeps
        // its half letter (bajna is बज्न, not वजन).
        .filter(|o| !current.ends_with('ा') || o.ends_with('ा'))
        .filter(|o| inner_viramas(o) >= inner_viramas(current) || doubled)
        // A long vowel typed out (phooleko, bhii) is not shortened.
        .filter(|o| !typed_long || (long_signs(o) >= long_signs(current) && vowels(o) >= vowels(current)))
        .max_by_key(|o| d.frequency(o))
        .cloned()
}
fn listed(input: &str) -> Vec<String> {
    let mut b = base(input);
    if b.is_empty() {
        return b;
    }
    if b.last().is_some_and(|s| s == input) {
        b.pop();
    }
    b.extend(aksharantar(input).into_iter().filter(|s| s != input));
    b.extend(experimental(input).into_iter().filter(|s| s != input));
    let mut b = unique(b);
    for word in spare(input) {
        if b.iter().filter(|s| native(s)).count() >= SPARE_FILL {
            break;
        }
        if !b.contains(&word) {
            b.push(word);
        }
    }
    b.push(input.into());
    unique(b)
}
/// Suggestions for a word in its sentence, the sentence's choice first. In All Nepali
/// mode (2) a word written in Nepali lists every Nepali spelling before the Roman
/// letters, which stay available as the last choice.
pub fn contextual_candidates(choice: &Choice, mode: u8) -> Vec<String> {
    let mut c = candidates(&choice.token.text);
    let counted = signals::counted(&choice.token.text) == Some(choice.preferred.as_str());
    if counted || c.contains(&choice.preferred) {
        c.retain(|s| s != &choice.preferred);
        c.insert(0, choice.preferred.clone());
    }
    if mode == 2 && c.first().is_some_and(|s| native(s)) {
        let (mut nepali, roman): (Vec<String>, Vec<String>) = c.into_iter().partition(|s| native(s));
        // Every choice is Nepali here, so there is room for one more spare guess.
        if let Some(word) = spare(&choice.token.text).into_iter().find(|w| !nepali.contains(w)) {
            if nepali.len() <= SPARE_FILL {
                nepali.push(word);
            }
        }
        c = nepali;
        c.extend(roman);
    }
    c
}
/// Forms of पर्नु that follow मन in "to like".
const LIKED: [&str; 8] = ["पर्छ", "पर्यो", "पर्दैन", "परेन", "पर्ने", "परेको", "पराउँछु", "पर्थ्यो"];
/// English grammar words people do not mix into a Nepali sentence, sorted.
const ENGLISH_GRAMMAR: [&str; 29] = [
    "a", "an", "and", "are", "at", "for", "from", "he", "his", "i", "in", "is", "it", "my", "of", "on", "our", "she", "that", "the", "their", "they",
    "this", "to", "was", "we", "with", "you", "your",
];
pub fn context(source: &str, mode: u8) -> Vec<Choice> {
    context_until(source, mode, true)
}
/// `finished`: whether the end of `source` ends its sentence. A keyboard hands over each word
/// before the next one is typed, so for it the end is only where typing has got to.
fn context_until(source: &str, mode: u8, finished: bool) -> Vec<Choice> {
    context_after(source, mode, finished, false)
}
/// `context_until`, reading Nepali typed with Caps Lock in Nepali + EN as its small letters.
/// `capitals` says that the word before the last one was typed that way (`Session::capitals`).
fn context_after(source: &str, mode: u8, finished: bool, capitals: bool) -> Vec<Choice> {
    if mode != 0 || !source.bytes().any(|b| b.is_ascii_uppercase()) {
        return context_of(source, mode, finished);
    }
    let text: Vec<u16> = source.encode_utf16().collect();
    let words = tokens(source);
    let (nepali, _) = signals::caps_lock(&words, &text, capitals);
    if !nepali.contains(&true) {
        return context_of(source, mode, finished);
    }
    let mut small = text;
    for (word, _) in words.iter().zip(&nepali).filter(|(_, nepali)| **nepali) {
        for unit in &mut small[word.start..word.end] {
            *unit += 32;
        }
    }
    let mut choices = context_of(&String::from_utf16_lossy(&small), mode, finished);
    for choice in &mut choices {
        if let Some((word, _)) = words.iter().zip(&nepali).find(|(w, nepali)| **nepali && w.start == choice.token.start && w.end == choice.token.end) {
            if choice.preferred == choice.token.text {
                choice.preferred.clone_from(&word.text);
            }
            choice.token = word.clone();
        }
    }
    choices
}
fn context_of(source: &str, mode: u8, finished: bool) -> Vec<Choice> {
    struct Evidence {
        e: i32,
        n: i32,
        ea: bool,
        na: bool,
        preferred: Option<String>,
        // A name or uncommon English word that would be written in Nepali (rare_loan).
        loan: bool,
        // A word that says the sentence is English (love, met) or Nepali (ko, cha).
        english: bool,
        nepali: bool,
    }
    let words = tokens(source);
    let text: Vec<u16> = source.encode_utf16().collect();
    let d = Dictionaries::shared();
    let evidence: Vec<Evidence> = words
        .iter()
        .map(|w| {
            let key = w.text.to_lowercase();
            // In Nepali + EN an English word that is no Nepali word stays in Roman letters
            // whatever is around it, and is no sign that its neighbours are Nepali.
            if mode == 0 && !w.literal && d.stays_english(&key) {
                return Evidence { e: 5, n: 0, ea: false, loan: false, english: true, nepali: false, na: false, preferred: None };
            }
            let curated = d.lexicon.get(&key);
            let common = d.common.contains(&key);
            let known = common || d.known(&key);
            let a = generated_choices(d, &key, curated.is_none());
            let promoted = if w.literal || curated.is_some() { None } else { promoted(&key) };
            // A word in the large English list that is not a common English word is often
            // a name or a Nepali word (dar, jan, mahila); a common Nepali reading decides it.
            let rare_english = known && !common && !d.english_common(&key);
            let nepali = promoted.clone().or_else(|| a.first().cloned()).unwrap_or_else(|| phonetic(&key));
            let rare_but_nepali = rare_english
                && curated.is_none()
                && key.len() > 3
                && d.frequency(&nepali) >= fallback::WEIGHTS.min_count_over_generated
                && fallback::natural_reading(&key, &nepali);
            // A name or other uncommon English word whose Nepali spelling Nepali text uses
            // (toronto → टोरन्टो) is written in Nepali too, unless English words around it
            // say the sentence is English. Common English words keep their Roman letters.
            let rare_loan = rare_english
                && !rare_but_nepali
                && curated.is_none()
                && key.len() > 2
                && key.bytes().all(|b| b.is_ascii_lowercase())
                // Not part of a longer word the tokenizer split at a non-ASCII letter (Café).
                && !text.get(w.end).is_some_and(|u| *u > 127)
                && !w.start.checked_sub(1).and_then(|s| text.get(s)).is_some_and(|u| *u > 127)
                && english_spelling(&key).is_some();
            let nepali = if rare_loan {
                base(&key).into_iter().find(|c| native(c)).unwrap_or(nepali)
            } else {
                nepali
            };
            let rare_but_nepali = rare_but_nepali || rare_loan;
            // A common Nepali reading of a common English word ("had" as हाड) is not
            // evidence that the word is Nepali; the English check below decides those.
            let trusted_nepali = (promoted.is_some() && !known) || rare_but_nepali;
            let promoted = if rare_but_nepali { Some(nepali) } else { promoted };
            if w.literal {
                return Evidence {
                    e: 0,
                    n: 0,
                    ea: false,
                    loan: false,
                    english: false,
                    nepali: false,
                    na: false,
                    preferred: None,
                };
            }
            Evidence {
                e: if common {
                    5
                } else if known {
                    if curated.is_none() && !rare_but_nepali {
                        3
                    } else {
                        1
                    }
                } else {
                    0
                },
                // A built verb form (jadaina → जाँदैन) is as sure as a reviewed word, so it is
                // written in Nepali next to an English word too (office jadaina).
                n: if curated.is_some() || (!known && promoted.is_some() && (promoted == present_form(&key) || promoted == past_first(&key))) {
                    5
                } else if trusted_nepali || (a.len() == 1 && key.len() >= 3) {
                    4
                } else if !a.is_empty() && key.len() >= 3 {
                    3
                } else {
                    0
                },
                ea: common && curated.is_none(),
                loan: rare_loan,
                english: d.english_common(&key) && curated.is_none(),
                nepali: curated.is_some() && !common,
                // Only firm evidence spreads to neighbours; a rare English word read as
                // Nepali is a guess ("the baba was sleeping" must keep "was").
                na: (curated.is_some() || (trusted_nepali && !rare_but_nepali)) && !common,
                preferred: curated.and_then(|v| v.first().cloned()).or(promoted.filter(|_| trusted_nepali)).or_else(|| {
                    if !a.is_empty() && key.len() >= 3 {
                        a.first().cloned()
                    } else {
                        None
                    }
                }),
            }
        })
        .collect();
    // A name is written in Nepali only in a sentence that is not mostly English.
    let english_sentence = evidence.iter().filter(|v| v.english).count() > evidence.iter().filter(|v| v.nepali).count();
    // A word of both languages stays in Roman letters in a sentence that is clearly English: it
    // has an English grammar word, two or more English words and fewer Nepali ones (my mama said).
    let grammar: Vec<bool> = words.iter().map(|w| ENGLISH_GRAMMAR.binary_search(&w.text.to_lowercase().as_str()).is_ok()).collect();
    let among_english = |i: usize| {
        let others = || (0..words.len()).filter(move |&j| j != i);
        let english = others().filter(|&j| evidence[j].english || grammar[j]).count();
        let nepali = others().filter(|&j| evidence[j].nepali && !grammar[j]).count();
        others().any(|j| grammar[j]) && english >= 2 && english > nepali
    };
    let contiguous = |a: usize, b: usize| {
        !words[a].literal
            && !words[b].literal
            && words[b].start > words[a].end
            && text[words[a].end..words[b].start]
                .iter()
                .all(|v| *v == 32 || *v == 9)
    };
    let mut choices: Vec<Choice> = words
        .iter()
        .enumerate()
        .map(|(i, w)| {
            let item = &evidence[i];
            let key = w.text.to_lowercase();
            let mut c = if w.literal
                || (w.text.graphemes(true).count() > 1 && w.text == w.text.to_uppercase())
            {
                Choice {
                    token: w.clone(),
                    preferred: w.text.clone(),
                    uncertain: false,
                }
            } else if d.common.contains(&key) || (mode == 0 && (d.stays_english(&key) || (d.either_language(&key) && among_english(i)))) {
                Choice {
                    token: w.clone(),
                    preferred: w.text.clone(),
                    uncertain: d.common.contains(&key),
                }
            } else {
                let (mut e, mut n) = (item.e, item.n);
                for j in [
                    i.checked_sub(1),
                    if i + 1 < words.len() {
                        Some(i + 1)
                    } else {
                        None
                    },
                ]
                .into_iter()
                .flatten()
                {
                    if contiguous(i.min(j), i.max(j)) {
                        if evidence[j].ea {
                            e += 3
                        }
                        if evidence[j].na {
                            n += 3
                        }
                    }
                }
                if i > 0
                    && contiguous(i - 1, i)
                    && ["the", "a", "an"].contains(&words[i - 1].text.to_lowercase().as_str())
                    && item.e > 0
                {
                    e += 4;
                }
                if item.loan && english_sentence {
                    Choice {
                        token: w.clone(),
                        preferred: w.text.clone(),
                        uncertain: true,
                    }
                } else if item.e == 0 && item.n == 0 {
                    Choice {
                        token: w.clone(),
                        // Nothing is known about the word: the typed reading, or the spelling
                        // model's choice for a lowercase word whose typed reading is no
                        // common word.
                        preferred: {
                            let plain = phonetic(&w.text);
                            if w.text != key || d.frequency(&plain) >= fallback::WEIGHTS.min_count {
                                plain
                            } else {
                                fallback::modelled(&key).into_iter().next().map_or(plain, |(word, _, _)| word)
                            }
                        },
                        uncertain: true,
                    }
                } else if e >= n + 2 && item.e > 0 {
                    Choice {
                        token: w.clone(),
                        preferred: w.text.clone(),
                        uncertain: false,
                    }
                } else if (n >= e + 2 || (d.lexicon.contains_key(&key) && n > e))
                    && item.preferred.is_some()
                {
                    Choice {
                        token: w.clone(),
                        preferred: item.preferred.clone().unwrap(),
                        uncertain: d
                            .lexicon
                            .get(&key)
                            .is_some_and(|v| v.iter().collect::<HashSet<_>>().len() > 1),
                    }
                } else if mode == 0 && item.e == 0 && item.preferred.is_some() {
                    // A Nepali word no English list has stays Nepali next to an English word
                    // (mero wifi chaldaina is मेरो wifi चल्दैन).
                    Choice {
                        token: w.clone(),
                        preferred: item.preferred.clone().unwrap(),
                        uncertain: true,
                    }
                } else {
                    Choice {
                        token: w.clone(),
                        preferred: w.text.clone(),
                        uncertain: true,
                    }
                }
            };
            // NepType works only with Nepali: a Hindi word is never the sentence choice,
            // even when the plain reading spells one ("aur" as और).
            if !w.literal && crate::dictionary::non_nepali(&c.preferred) {
                c.preferred = candidates(&w.text).into_iter().next().unwrap_or_else(|| w.text.clone());
                c.uncertain = true;
            }
            // In All Nepali mode an English word inside a Nepali sentence is written the way
            // it is written alone (bus is बस, not a rarer reading of the same letters).
            if mode == 2 && !w.literal && item.e > 0 && native(&c.preferred) && !d.lexicon.contains_key(&key) && english_spelling(&key).is_some() {
                if let Some(alone) = base(&key).into_iter().find(|s| native(s)).filter(|s| d.frequency(s) > d.frequency(&c.preferred)) {
                    c.preferred = alone;
                }
            }
            if mode == 2 && !w.literal && !native(&c.preferred) {
                c.preferred = candidates(&w.text)
                    .into_iter()
                    .find(|s| native(s))
                    .unwrap_or_else(|| phonetic(&w.text));
                c.uncertain = true;
            }
            // Letters typed one after another (ka kha ga, bha bhaa bhi) stay letters.
            // A short word typed alone is a letter or syllable too (am is अम).
            let short = |j: usize| words[j].text.chars().count() <= 2 || syllable(&words[j].text);
            let before = i > 0 && contiguous(i - 1, i);
            let after = i + 1 < words.len() && contiguous(i, i + 1);
            // So is one that starts a line (ka bata kalam is क बाट कलम in an alphabet chart).
            let letter_run = short(i) && (!before || syllable(&words[i - 1].text) || (after && syllable(&words[i + 1].text)));
            if !w.literal && !letter_run && native(&c.preferred) {
                if let Some(better) = better_first(&key, &c.preferred, &base(&key)) {
                    c.preferred = better;
                }
            }
            c
        })
        .collect();
    // In Nepali + EN, a word kept in Roman letters only because it is a chat or English
    // spelling (wa, r, jo, ka, tar) is written in Nepali between Nepali words, when its
    // Nepali reading is a common word. A common English word needs a very common Nepali
    // reading (tar is तर), and a word with a usual Nepali loan spelling (online) stays.
    // A common English word that also spells a common Nepali past verb is that verb
    // between Nepali words, in both modes (kehi chhin base theu is बसे, not base or बेस).
    // Alone or next to an English word it keeps its English reading.
    if mode != 1 {
        let nepali_word: Vec<bool> =
            words.iter().zip(&choices).map(|(w, c)| native(&c.preferred) && !d.english_common(&w.text.to_lowercase())).collect();
        for i in 0..choices.len() {
            let key = words[i].text.to_lowercase();
            if words[i].literal || words[i].text != key {
                continue;
            }
            let Some(verb) = past_verb_reading(&key) else { continue };
            let neighbours: Vec<usize> = [i.checked_sub(1).filter(|&j| contiguous(j, i)), Some(i + 1).filter(|&j| j < words.len() && contiguous(i, j))]
                .into_iter()
                .flatten()
                .collect();
            if !neighbours.is_empty() && neighbours.iter().all(|&j| nepali_word[j]) {
                choices[i].preferred = verb;
                choices[i].uncertain = true;
            }
        }
    }
    if mode == 0 {
        let roman_kept: Vec<Option<String>> = words
            .iter()
            .zip(&choices)
            .map(|(w, c)| {
                let key = w.text.to_lowercase();
                if w.literal || native(&c.preferred) || w.text != key || english_spelling(&key).is_some() || d.stays_english(&key) {
                    return None;
                }
                let options = base(&key);
                let reading = options.iter().find(|o| native(o))?.clone();
                let reading = better_first(&key, &reading, &options).unwrap_or(reading);
                let floor = if d.english_common(&key) { 5000 } else { 500 };
                (d.frequency(&reading) >= floor).then_some(reading)
            })
            .collect();
        for i in 0..choices.len() {
            let Some(reading) = &roman_kept[i] else { continue };
            let neighbours: Vec<usize> = [i.checked_sub(1).filter(|&j| contiguous(j, i)), Some(i + 1).filter(|&j| j < words.len() && contiguous(i, j))]
                .into_iter()
                .flatten()
                .collect();
            let letters = (words[i].text.chars().count() <= 2 || syllable(&words[i].text))
                && (i == 0 || !contiguous(i - 1, i) || neighbours.iter().any(|&j| syllable(&words[j].text)));
            if !letters && !neighbours.is_empty() && neighbours.iter().all(|&j| native(&choices[j].preferred)) {
                choices[i].preferred = reading.clone();
                choices[i].uncertain = true;
            }
        }
    }
    // What the typing itself decides comes before the sentence rules, which also read it.
    let decided: Vec<Option<String>> = words
        .iter()
        .zip(&choices)
        .map(|(w, c)| if mode == 1 || w.literal { None } else { signals::decided(&w.text, w.start, &text, mode, &c.preferred) })
        .collect();
    for (choice, decided) in choices.iter_mut().zip(&decided).filter(|(c, _)| mode != 1 && !c.token.literal) {
        let better = || signals::better(&choice.token.text.to_lowercase()).filter(|_| native(&choice.preferred));
        if let Some(word) = decided.clone().or_else(better) {
            choice.preferred = word;
        }
    }
    if mode != 1 {
        let lower: Vec<String> = words.iter().map(|w| w.text.to_lowercase()).collect();
        let before = |i: usize| (i > 0 && contiguous(i - 1, i)).then(|| lower[i - 1].as_str());
        let after = |i: usize| (i + 1 < words.len() && contiguous(i, i + 1)).then(|| lower[i + 1].as_str());
        let set = |choice: &mut Choice, value: &str| {
            if native(&choice.preferred) && choice.preferred != value && candidates(&choice.token.text).iter().any(|c| c == value) {
                choice.preferred = value.into();
                choice.uncertain = true;
            }
        };
        // "bare" in "ko bare ma" is बारे (about), not the English word.
        for i in 0..words.len() {
            if matches!(lower[i].as_str(), "bare" | "baare") && !words[i].literal && !english_sentence {
                // "ko bare minimum" keeps the English word: after ko it is बारे only when no English word follows.
                let next_english = after(i).is_some() && !native(&choices[i + 1].preferred);
                let about = (before(i).is_some_and(|w| matches!(w, "ko" | "ka" | "ki")) && !next_english) || after(i).is_some_and(|w| matches!(w, "ma" | "maa"));
                if about {
                    choices[i].preferred = "बारे".into();
                    choices[i].uncertain = true;
                }
            }
        }
        // "ma" is म (I) at the start of a clause and मा (in) after a noun.
        for i in 0..words.len() {
            if lower[i] == "ma" && !words[i].literal {
                let previous = before(i).map(|w| (w, choices[i - 1].preferred.as_str()));
                let value = if locative(previous) { "मा" } else { "म" };
                set(&mut choices[i], value);
            }
        }
        // "ta" is तँ (the low-respect you) when it opens a clause and the sentence confirms it:
        // a verb ending in स् (ta kaha xas is तँ कहाँ छस्) or a postposition right after it
        // (ta sanga). After another word it is the particle त (ma ta jadina), and it stays त
        // when nothing confirms the pronoun (ta k garne).
        for i in 0..words.len() {
            if lower[i] != "ta" || words[i].literal {
                continue;
            }
            let breaks = |j: usize, marks: &[u16]| text[words[j].end..words[j + 1].start].iter().any(|u| marks.contains(u));
            let opens = i == 0 || breaks(i - 1, &[46, 63, 33, 10, 44, 0x964]) || before(i).is_some_and(|w| YOU_OPENERS.contains(&w));
            let marked = after(i).is_some_and(|w| YOU_POSTPOSITIONS.contains(&w));
            let verb = || {
                (i + 1..words.len()).take_while(|j| !breaks(j - 1, &[46, 63, 33, 10, 0x964])).any(|j| {
                    let w = choices[j].preferred.as_str();
                    // गर्नुस् is said to तपाईं, and आओस् of someone else; होस् is also तँ होस्.
                    !words[j].literal && w.chars().count() >= 2 && w.ends_with("स्") && !w.ends_with("नुस्") && (w == "होस्" || !(w.ends_with("ोस्") || w.ends_with("ओस्")))
                })
            };
            if opens && (marked || verb()) {
                set(&mut choices[i], "तँ");
            }
        }
        // "pani" is पनि (also) unless a neighbour says it means water.
        for i in 0..words.len() {
            if lower[i] == "pani" && !words[i].literal {
                let subject = before(i).is_some_and(|w| SUBJECTS.contains(&w))
                    && (lower[i - 1] != "ma" || choices[i - 1].preferred == "म");
                let source = i >= 2
                    && contiguous(i - 2, i - 1)
                    && contiguous(i - 1, i)
                    && water_connector(&lower[i - 1], &choices[i - 1].preferred)
                    && (WATER_SOURCES.contains(&lower[i - 2].as_str())
                        || nepali_in(&choices[i - 2].preferred, &WATER_SOURCES_NEPALI));
                let water = source
                    || before(i).is_some_and(|w| {
                        WATER_BEFORE.contains(&w) || nepali_in(&choices[i - 1].preferred, &WATER_BEFORE_NEPALI)
                    })
                    || after(i).is_some_and(|w| {
                        WATER_AFTER.contains(&w)
                            || w.starts_with("piu")
                            || w.starts_with("piy")
                            || nepali_in(&choices[i + 1].preferred, &WATER_AFTER_NEPALI)
                    });
                set(&mut choices[i], if water && !subject { "पानी" } else { "पनि" });
            }
        }
        // "satta" after a word ending in को is सट्टा (instead of), not सत्ता (power).
        for i in 0..words.len() {
            if lower[i] == "satta" && !words[i].literal && i > 0 && contiguous(i - 1, i) && choices[i - 1].preferred.ends_with("को") {
                set(&mut choices[i], "सट्टा");
            }
        }
        // "chori" before a verb for theft is चोरी, unless it is someone's or one is counted;
        // elsewhere it is छोरी.
        for i in 0..words.len() {
            if lower[i] == "chori" && !words[i].literal {
                let theft = i + 1 < words.len() && contiguous(i, i + 1) && signals::theft_verb(&choices[i + 1].preferred);
                let owned = before(i).is_some_and(|w| signals::daughters(w, &choices[i - 1].preferred));
                set(&mut choices[i], if theft && !owned { "चोरी" } else { "छोरी" });
            }
        }
        // "chin" is a moment after a count (ek chin), before bhar and when doubled, and the verb
        // छिन when it ends a clause after a feminine word (gayeki chin); elsewhere it is चीन.
        for i in 0..words.len() {
            if lower[i] == "chin" && !words[i].literal {
                let written = if before(i).is_some() { choices[i - 1].preferred.as_str() } else { "" };
                let ends = after(i).is_none_or(|w| {
                    matches!(w, "ra" | "ani" | "tara" | "re" | "bhane" | "bhanera" | "hola" | "ni" | "ki" | "hai" | "ta" | "bhanchan" | "bhanchhan")
                });
                let moment = before(i).is_some_and(|w| signals::counts_moments(w, written)) || after(i).is_some_and(|w| matches!(w, "chin" | "bhar" | "bharma"));
                if moment || (ends && (written.ends_with('ी') || written.ends_with("दै"))) {
                    set(&mut choices[i], "छिन");
                }
            }
        }
        // "moon" before a form of पर्नु is मन (moon porx is मन पर्छ); elsewhere it stays English.
        for i in 0..words.len().saturating_sub(1) {
            if lower[i] == "moon" && !words[i].literal && contiguous(i, i + 1) && LIKED.contains(&choices[i + 1].preferred.replace('\u{200d}', "").as_str()) {
                choices[i].preferred = "मन".into();
                choices[i].uncertain = true;
            }
        }
        // A past verb agrees with the subject of its sentence. After म or मैले it takes its
        // chandrabindu at the end of a clause (maile gare is गरेँ); after हामी so do यौ and
        // छौ (hamile garyau is गर्‍यौँ); with another subject, or before पछि or पनि, it has
        // none (uniharu aaye is आए, khaye pachhi is खाए पछि).
        #[derive(PartialEq, Clone, Copy)]
        enum Subject {
            Unknown,
            I,
            We,
            You,
            /// ऊ, उनी, उनीहरू, or a noun with ले or हरू.
            Third,
            /// तपाईं, which takes neither -यौ nor -यो in careful writing.
            Other,
        }
        let gap = |i: usize| if i + 1 < words.len() { &text[words[i].end..words[i + 1].start] } else { &text[words[i].end..] };
        let ends_sentence = |i: usize| gap(i).iter().any(|u| SENTENCE_MARKS.contains(u));
        let ends_clause =
            |i: usize| i + 1 >= words.len() || gap(i).iter().any(|u| *u != 32 && *u != 9) || CLAUSE_JOINERS.contains(&lower[i + 1].as_str());
        // A form is known when a list has it, with its chandrabindu or the older anusvara.
        let known = |w: &str| {
            let older = w.strip_suffix('ँ').map(|stem| format!("{stem}ं"));
            d.spelled(w) || d.frequency(w) > 0 || older.is_some_and(|o| d.spelled(&o) || d.frequency(&o) > 0)
        };
        // Whether the word ends its sentence, alone or with a closing particle (garaun na).
        let at_end = |i: usize| sentence_mark(gap(i)).unwrap_or(finished && i + 1 == words.len());
        let closes = |i: usize| at_end(i) || (after(i).is_some_and(|w| CLOSING_PARTICLES.contains(&w)) && at_end(i + 1));
        let mut start = 0;
        let mut subject = Subject::Unknown;
        // Whether a verb has ended a clause since the subject was named: a noun with ले that
        // opens the next clause is a new subject ("ma ghar aaye ani aama le khana pakaye" is
        // आमा ले ... पकाए).
        let mut verb_seen = false;
        for i in 0..words.len() {
            if i > 0 && ends_sentence(i - 1) {
                subject = Subject::Unknown;
                verb_seen = false;
                start = i;
            }
            if words[i].literal || !native(&choices[i].preferred) {
                continue;
            }
            let roman = lower[i].as_str();
            let written = choices[i].preferred.clone();
            // A pronoun or plural before a postposition is not the subject (timi sanga).
            let marked = after(i).is_some_and(|w| POSTPOSITIONS.contains(&w));
            if (roman == "ma" && written == "म") || roman == "maile" {
                // "bahini ra ma", "ma ra sathi": म with someone else is हामी.
                // After a verb, ra starts a new clause: "uniharu gaye ra ma pani gaye" is म गएँ.
                let after_verb = i >= 2 && contiguous(i - 2, i - 1) && ends_like_verb(&choices[i - 2].preferred);
                let with_another = after(i) == Some("ra") || (before(i) == Some("ra") && subject != Subject::I && !after_verb);
                if after_verb && before(i) == Some("ra") {
                    subject = Subject::Unknown;
                }
                if !marked {
                    verb_seen = false;
                }
                if with_another {
                    subject = Subject::We;
                } else if !marked {
                    subject = if subject == Subject::We { Subject::We } else { Subject::I };
                }
                continue;
            }
            if WE.contains(&roman) {
                if !marked {
                    subject = Subject::We;
                    verb_seen = false;
                }
                continue;
            }
            if OTHER_SUBJECTS.contains(&roman) {
                // "timi ra u" is still तिमी, and "hami ra uni" हामी.
                let joined = before(i) == Some("ra") && matches!(subject, Subject::We | Subject::You);
                if !marked && !joined {
                    verb_seen = false;
                    subject = match roman {
                        _ if roman.starts_with("timi") => Subject::You,
                        _ if roman.starts_with("tapai") => Subject::Other,
                        _ => Subject::Third,
                    };
                }
                continue;
            }
            // A verb ending in छु has म as its subject even when it is not written.
            if written.ends_with("छु") && written.chars().count() >= 3 {
                if subject != Subject::We {
                    subject = Subject::I;
                }
                continue;
            }
            // A noun with ले or हरू is the subject only when no pronoun has named one.
            if roman == "le"
                || roman == "haru"
                || (written.chars().count() >= 3 && !NOT_SUBJECTS.contains(&written.as_str()) && (written.ends_with("ले") || written.ends_with("हरू")))
            {
                // After a finished clause, only a noun that opens the next one ("ani aama le") is
                // its subject; chitrako sahayatale ("with the picture's help") is not.
                let noun = if roman == "le" || roman == "haru" { i.checked_sub(1) } else { Some(i) };
                let opens = noun.is_some_and(|n| n > 0 && contiguous(n - 1, n) && CLAUSE_JOINERS.contains(&lower[n - 1].as_str()));
                if (subject == Subject::Unknown || (verb_seen && opens)) && !marked {
                    subject = Subject::Third;
                    verb_seen = false;
                }
                continue;
            }
            // haun is हौँ after हामी, also in "hami ko haun" (who are we), where ko looks like
            // the postposition.
            if roman == "haun" {
                let who = before(i) == Some("ko") && before(i - 1).is_some_and(|w| WE.contains(&w));
                if subject == Subject::We || who {
                    set(&mut choices[i], "हौँ");
                }
            } else if roman.ends_with("aun") {
                let next = |j: usize| after(j).map(|_| choices[j + 1].preferred.as_str());
                let mut form = None;
                if next(i).is_some_and(|w| takes_to_do(w, next(i + 1))) {
                    // "basaun parchha" is बसाउन पर्छ; "basaun basaun lagyo" (felt like sitting) is बसौँ.
                    if before(i) != Some(roman) {
                        form = crate::verb_forms::to_do_for(roman, &written, &candidates(roman));
                    }
                } else if closes(i) && (subject == Subject::We || (subject == Subject::Unknown && lower[start..i].iter().any(|w| w == "aba"))) {
                    // "hami garaun" is गरौँ and "hami ghar banaun" बनाऔँ, unless the sentence has its verb
                    // already (hami aayau kaam garaun is गराउन) or an earlier -aun verb stayed
                    // -आउन (hami padhaun ra sikaun).
                    let has_verb = |j: usize| finished_verb(&choices[j].preferred, after(j), next(j));
                    // A joiner opens a clause only after a verb, not in "gayau kapal ra daari milaun".
                    let opens = |j: usize| {
                        let word = lower[j].as_str();
                        WE.contains(&word) || word == "aba" || (j > start && CLAUSE_JOINERS.contains(&word) && has_verb(j - 1))
                    };
                    let from = (start..i).rev().find(|&j| opens(j)).map_or(start, |j| j + 1);
                    let kept = |j: usize| has_verb(j) || (lower[j].ends_with("aun") && choices[j].preferred.ends_with("ाउन"));
                    // Devanagari already in the text is not among the words, so what it says is unknown.
                    let begin = if start > 0 { words[start - 1].end } else { 0 };
                    let sentence = text[begin..words[i].start].rsplit(|u| SENTENCE_MARKS.contains(u)).next().unwrap_or_default();
                    let unread = sentence.iter().any(|u| matches!(u, 0x900..=0x963 | 0x971..=0x97f));
                    if !unread && !(from..i).any(kept) {
                        // With someone as the object only गर्नु and भेट्नु are "let us", and not
                        // when that is us (malai kaam garaun).
                        let object = |j: usize| choices[j].preferred.ends_with("लाई");
                        let us = |j: usize| {
                            let word = if lower[j] == "lai" && j > start { &lower[j - 1] } else { &lower[j] };
                            ["ma", "malai"].contains(&word.as_str()) || word.starts_with("hami") || word.starts_with("haami")
                        };
                        let takes = |f: &String| {
                            !(start..i).any(object) || (["गरौँ", "भेटौँ"].contains(&f.as_str()) && !(start..i).any(|j| object(j) && us(j)))
                        };
                        form = crate::verb_forms::let_us_for(roman, &written, &candidates(roman)).filter(takes);
                    }
                }
                if let Some(form) = form {
                    set(&mut choices[i], &form);
                }
            }
            let ends_verb = ends_like_verb(&written) || written.ends_with("दा");
            if roman.len() < 3 || written.chars().count() < 2 {
                verb_seen |= ends_verb;
                continue;
            }
            let nasal = written.ends_with("एँ") || written.ends_with("ेँ");
            let participle = after(i).is_some_and(|w| AFTER_PARTICIPLE.contains(&w));
            let mut person = None;
            let agreed = if nasal && (participle || matches!(subject, Subject::Third | Subject::Other | Subject::We | Subject::You)) {
                Some(written.trim_end_matches('ँ').to_string())
            } else if subject == Subject::I
                && !participle
                && roman.ends_with('e')
                && !NOT_VERBS.contains(&roman)
                && (written.ends_with('ए') || written.ends_with('े'))
                && !written.ends_with("ने")
                && !written.ends_with("छे")
                && ends_clause(i)
            {
                Some(format!("{written}ँ"))
            } else if subject == Subject::I && roman.ends_with("en") && written.ends_with("ेन") && ends_clause(i) {
                // "maile garen" is गरेँ (I did); "didn't" is typed garina.
                Some(format!("{}ँ", written.trim_end_matches('न')))
            } else if roman == "hau" && before(i).is_some() && matches!(subject, Subject::We | Subject::You) {
                // "hami sathi hau" is हौँ, "timi sathi hau" हौ (हाउ is not a verb). The nearest
                // हामी or तिमी decides, even one before a postposition (timi ko hau is हौ).
                let start = (0..i).rev().find(|j| ends_sentence(*j)).map_or(0, |j| j + 1);
                let nearest = (start..i).rev().find_map(|j| match lower[j].as_str() {
                    w if w.starts_with("hami") || w.starts_with("haami") => Some(Subject::We),
                    w if w.starts_with("timi") => Some(Subject::You),
                    _ => None,
                });
                person = Some(if nearest.unwrap_or(subject) == Subject::We { "हौँ" } else { "हौ" }.to_string());
                person.clone()
            } else if subject == Subject::We && (written.ends_with("यौ") || written.ends_with("छौ")) {
                Some(format!("{written}ँ"))
            } else if matches!(subject, Subject::We | Subject::You) {
                // The other -औ verb forms (गरेनौ, छैनौ) and those typed -eu (timi gareu is गर्‍यौ).
                person = you_form(&written).filter(|_| roman.ends_with('u')).or_else(|| past_form(roman)).map(|you| if subject == Subject::We { format!("{you}ँ") } else { you });
                person.clone()
            } else if roman.ends_with("yau") && written.ends_with("यौ") {
                // A third person takes -यो (u bhayau is ऊ भयो). Right after त्यो or यो only a verb
                // that has no object does: tyo garyau is "you did that".
                let third = format!("{}ो", written.trim_end_matches('ौ'));
                let that = subject == Subject::Unknown && matches!(before(i), Some("tyo" | "yo")) && NO_OBJECT.contains(&third.as_str());
                person = Some(third).filter(|w| that || (subject == Subject::Third && (known(w) || past_verbs(roman).is_some())));
                person.clone()
            } else {
                None
            };
            // The new form must be a word a list has, a regular यौँ or छौँ ending, or the
            // first-person form of a past verb Nepali text uses (चढे gives चढेँ; गर्ने is no past).
            // A vowel stem with ए is a past verb too (पकाए gives पकाएँ, which lists rarely have).
            let past_verb = ((written.ends_with('े') && !written.ends_with("ने")) || written.ends_with('ए')) && d.frequency(&written) >= fallback::WEIGHTS.min_count;
            if let Some(form) = agreed.filter(|form| {
                person.is_some() || known(form) || form.ends_with("यौँ") || form.ends_with("छौँ") || (past_verb && (form.ends_with("ेँ") || form.ends_with("एँ")))
            }) {
                choices[i].preferred = form;
                choices[i].uncertain = true;
            }
            verb_seen |= ends_verb;
        }
    }
    for choice in choices.iter_mut().filter(|c| !c.token.literal && native(&c.preferred)) {
        choice.preferred = eyelash(&choice.preferred);
    }
    // Chat रहेछ is decided here so a later common word (रक्षा for rachha) cannot take it back.
    for choice in choices.iter_mut().filter(|c| !c.token.literal) {
        let key = choice.token.text.to_lowercase();
        if let Some(first) = chat_rahechha_first(&key, Some(choice.preferred.as_str())) {
            if choice.preferred != first {
                choice.preferred = first;
                choice.uncertain = true;
            }
        }
    }
    // The person already said which word these are, so no sentence rule changes them.
    for (choice, decided) in choices.iter_mut().zip(decided) {
        if let Some(word) = decided {
            choice.preferred = word;
        }
    }
    // A Nepali short form typed with its full stop (da. ram, bi.sam. 2082) is written as
    // the short form, and its full stop stays a full stop (see `render`).
    if mode != 1 {
        for choice in choices.iter_mut() {
            if let Some(short) = short_form_at(&text, &choice.token) {
                choice.token.literal = false;
                choice.preferred = short.to_string();
                choice.uncertain = true;
            }
        }
    }
    choices
}
/// Whether `written` ends like a finite verb (गए, गर्‍यो, जान्छ, आएन), so a ra after it starts a new clause.
fn ends_like_verb(written: &str) -> bool {
    native(written)
        && written.chars().count() >= 2
        && (["ए", "एँ", "ेँ", "यो", "यौ", "यौँ", "छ", "छु", "छौ", "छौँ", "छन्", "एन", "थ्यो", "थे"].iter().any(|e| written.ends_with(e))
            // गरे, लेखे, गरेन; not a name such as सेन or काफ्ले, or गर्ने.
            || (written.chars().count() >= 3 && written.ends_with('े') && !written.ends_with("ले") && !written.ends_with("ने"))
            || (written.chars().count() >= 4 && written.ends_with("ेन")))
}
/// . ? ! a new line and ।
const SENTENCE_MARKS: [u16; 5] = [46, 63, 33, 10, 0x964];
/// Whether what follows a word ends its sentence; None when nothing but spaces, closing
/// quotes and emoji follows. Two or more dots are a pause.
fn sentence_mark(after: &[u16]) -> Option<bool> {
    // Emoji are surrogate pairs or symbols, with their joiner and variation selector.
    let emoji = |u: u16| matches!(u, 0xd800..=0xdfff | 0x2300..=0x23ff | 0x2600..=0x27bf | 0x2b00..=0x2bff | 0x200d | 0xfe0f);
    let at = after.iter().position(|u| ![32, 9, 34, 39, 41, 93, 0x2019, 0x201d].contains(u) && !emoji(*u))?;
    // 13 starts the line break of Windows text.
    Some(after[at] == 13 || (SENTENCE_MARKS.contains(&after[at]) && (after[at] != 46 || after.get(at + 1) != Some(&46))))
}
/// Whether `written` is a verb that finishes a clause with हामी or अब, given the word after it as
/// typed and as written. Narrower than `ends_like_verb`, which also takes यो, त्यो and भरे.
fn finished_verb(written: &str, typed_after: Option<&str>, after: Option<&str>) -> bool {
    const ENDINGS: [&str; 17] =
        ["छ", "छु", "छौ", "छन्", "छैन", "दैन", "थ्यो", "यौ", "एनौ", "ेनौ", "ैनौ", "उँला", "ुँला", "औँला", "ौँला", "नुभयो", "नुभएन"];
    const VERBS: [&str; 25] = [
        "हो", "हौ", "हुन्", "थिए", "आए", "गए", "पर्यो", "लाग्यो", "सकियो", "सिद्धियो", "मिल्यो", "रह्यो", "चल्यो", "पाइयो", "चाहियो", "होला",
        "होइन", "भएन", "थिएन", "परेन", "लागेन", "मिलेन", "पुगेन", "सकिएन", "रहेन",
    ];
    // What छ counts when it is the number six, and the endings such a word takes.
    const COUNTED: [&str; 13] = ["बजे", "जना", "वटा", "ओटा", "घण्टा", "मिनेट", "दिन", "हप्ता", "महिना", "वर्ष", "गते", "पटक", "चोटि"];
    const COUNTED_ENDINGS: [&str; 10] = ["", "मा", "को", "का", "ले", "लाई", "देखि", "सम्म", "पछि", "भित्र"];
    let word = written.replace('\u{200d}', "");
    let word = word.trim_end_matches(['ँ', 'ं']);
    if typed_after.is_some_and(|w| AFTER_PARTICIPLE.contains(&w)) || ["सयौ", "कयौ", "कैयौ", "औँला"].contains(&word) || word.ends_with("च्छ") {
        return false;
    }
    if word == "छ" && after.is_some_and(|w| COUNTED.iter().any(|c| w.strip_prefix(c).is_some_and(|e| COUNTED_ENDINGS.contains(&e)))) {
        return false;
    }
    VERBS.contains(&word) || NO_OBJECT.contains(&word) || ENDINGS.iter().any(|e| word.ends_with(e))
}
/// Whether `next` is a verb that needs "to do" before it (गराउन पर्छ), or मन with one (गराउन मन
/// लाग्यो).
fn takes_to_do(next: &str, after: Option<&str>) -> bool {
    // Whole endings, then the first letters of longer ones (पर्नेछन्, सक्नुहुन्छ, लागिरहेको).
    // पर्याप्त and पर्यटन are why -्यो is a whole one.
    const WHOLE: [&str; 16] = ["्यो", "्यौ", "्ला", "्लान्", "्न", "्दा", "े", "ेन", "ेनन्", "ेनौ", "ेर", "ेपछि", "ियो", "िन्", "िन्न", "न्न"];
    const STARTS: [&str; 20] = [
        "्छ", "्थ", "्दै", "्दिन", "्दछ", "्ने", "्नु", "ेक", "ेछ", "िन्छ", "िन्थ", "िने", "िए", "िँद", "िरह", "न्छ", "न्थ", "ँद", "ने", "नु",
    ];
    let form = |word: &str, stems: &[&str]| {
        let word = word.replace('\u{200d}', "");
        let word = word.trim_end_matches(['ँ', 'ं']);
        stems.iter().any(|s| word.strip_prefix(s).is_some_and(|e| WHOLE.contains(&e) || STARTS.iter().any(|start| e.starts_with(start))))
    };
    // पर्दा with a postposition is the curtain.
    let curtain = next == "पर्दा" && after.is_some_and(|w| ["मा", "को", "का", "की"].contains(&w));
    (form(next, &["पर", "सक", "लाग", "थाल", "खोज", "चाह"]) && !curtain)
        || (next == "मन" && after.is_some_and(|w| ["छ", "छैन", "थियो", "थिएन"].contains(&w) || form(w, &["लाग", "पर"])))
}
/// हामी as the subject.
const WE: [&str; 6] = ["hami", "haami", "hamile", "haamile", "hamiharu", "hamiharule"];
/// Particles that can close a sentence after its verb.
const CLOSING_PARTICLES: [&str; 3] = ["na", "hai", "la"];
/// Words that join two clauses: a verb before one ends its clause.
const CLAUSE_JOINERS: [&str; 10] = ["ra", "ani", "tara", "ki", "ta", "tyasaile", "kinaki", "kinabhane", "tesaile", "tyaspachhi"];
/// Words "ta" can follow and still open a clause as तँ: calls and joiners.
const YOU_OPENERS: [&str; 9] = ["oi", "oe", "oye", "ae", "e", "ra", "ani", "tara", "ki"];
/// Postpositions that follow तँ but never the particle त.
const YOU_POSTPOSITIONS: [&str; 6] = ["lai", "sanga", "sang", "sita", "bhanda", "jasto"];
/// Postpositions typed as separate words.
const POSTPOSITIONS: [&str; 16] =
    ["lai", "sanga", "sang", "sangai", "sita", "ko", "ka", "ki", "bata", "tira", "dekhi", "bare", "barema", "samma", "bhanda", "jasto"];
/// Words ending in ले that do not name who did something.
const NOT_SUBJECTS: [&str; 8] = ["पहिले", "अहिले", "कहिले", "जहिले", "त्यसैले", "यसैले", "किनकि", "तैले"];
/// Second- and third-person pronouns that name the subject of a sentence.
const OTHER_SUBJECTS: [&str; 18] = [
    "u", "uni", "unle", "unile", "usle", "uniharu", "uniharule", "tiniharu", "tiniharule", "timi", "timile", "timiharu",
    "tapai", "tapain", "tapaile", "tapainle", "tapaiharu", "yiniharu",
];
/// Common past forms of verbs that take no object.
const NO_OBJECT: [&str; 8] = ["भयो", "थियो", "गयो", "आयो", "पुग्यो", "बस्यो", "हुन्थ्यो", "जान्थ्यो"];
/// After a past form these make it a participle, which has no chandrabindu (गए पनि, खाए पछि).
const AFTER_PARTICIPLE: [&str; 9] = ["pachhi", "pachi", "pani", "bhane", "samma", "dekhi", "jasto", "jhai", "pachhiko"];
/// Words ending in e that are not past verbs.
const NOT_VERBS: [&str; 9] = ["bhane", "pahile", "ahile", "aile", "kahile", "jahile", "tyahile", "sabaile", "kasaile"];
/// Words after which "ma" starts a clause, so it is म rather than मा.
/// देखि (since, from) is one too: aba dekhi ma is अब देखि म, as मा never follows it.
const CLAUSE_OPENERS: [&str; 26] = [
    "ra", "ani", "tara", "ki", "ta", "ni", "la", "hai", "ke", "kina", "aba", "ahile", "aile",
    "aaja", "aja", "bholi", "hijo", "pheri", "feri", "sadhai", "jaba", "yadi", "bhane", "ho",
    "hoina", "dekhi",
];
/// Endings of finite verbs as written in Nepali: after a finished clause "ma" starts a new one.
const VERB_ENDINGS: [&str; 22] = [
    "छु", "छ", "छौ", "छौँ", "छौं", "छन्", "छिन्", "छस्", "थियो", "थिए", "थिएँ", "थिइन्", "छैन",
    "होला", "भयो", "गयो", "होस्", "नुस्", "पछि", "अघि", "एकाले", "एकोले",
];
fn locative(previous: Option<(&str, &str)>) -> bool {
    let Some((roman, written)) = previous else { return false };
    // A single letter before it is a list of letters, not a noun: "pa pha ba bha ma".
    if CLAUSE_OPENERS.contains(&roman) || roman.ends_with("lai") || written.graphemes(true).count() < 2 {
        return false;
    }
    let past = written.ends_with("यो") && written.chars().count() >= 3 && written != "त्यो";
    !(past || VERB_ENDINGS.iter().any(|e| written.ends_with(e)))
}
/// Pronouns and possessives: "pani" after them means "also".
const SUBJECTS: [&str; 24] = [
    "ma", "malai", "timi", "timilai", "tapai", "tapain", "tapailai", "hami", "hamilai", "u",
    "uni", "unlai", "unilai", "uslai", "usle", "yo", "tyo", "mero", "timro", "hamro",
    "tapaiko", "usko", "uniko", "uniharu",
];
/// Words that come before पानी (water): temperature, cleanness, amounts, containers.
const WATER_BEFORE: [&str; 30] = [
    "chiso", "tato", "taato", "sapha", "safa", "fohor", "fohori", "swachha", "swachchha", "ek",
    "dui", "gilas", "glass", "botal", "bottle", "jug", "litre", "liter", "khane", "piune",
    "umaleko", "dhara", "dharako", "khola", "kholako", "nadi", "nadiko", "kuwa", "inar", "niyamit",
];
/// The same water-before words after conversion, so chat spellings such as swacha still count.
const WATER_BEFORE_NEPALI: [&str; 26] = [
    "चिसो", "तातो", "सफा", "फोहोर", "फोहोरी", "स्वच्छ", "एक", "दुई", "गिलास", "ग्लास",
    "बोतल", "बाटल", "जग", "लिटर", "खाने", "पिउने", "उमालेको", "धारा", "धाराको", "खोला",
    "खोलाको", "नदी", "नदीको", "कुवा", "इनार", "नियमित",
];
/// Where water comes from: "khola ko pani", "dhara ma pani" mean its water.
const WATER_SOURCES: [&str; 8] = ["dhara", "khola", "nadi", "kuwa", "inar", "pokhari", "tanki", "akash"];
const WATER_SOURCES_NEPALI: [&str; 8] = ["धारा", "खोला", "नदी", "कुवा", "इनार", "पोखरी", "तनकी", "आकाश"];
/// Words that come after पानी: rain falling, drinking, boiling, postpositions.
const WATER_AFTER: [&str; 41] = [
    "paryo", "parcha", "parchha", "pardai", "parne", "pareko", "parera", "parda", "parena",
    "pardaina", "khanu", "khanchu", "khanus", "khau", "khayo", "piu", "piunu", "piune", "piyo",
    "piunus", "chahiyo", "chaiyo", "chahincha", "ma", "ko", "le", "umalnu", "umaleko", "umalera",
    "sukyo", "bharnu", "parnu", "parla", "halne", "halnu", "haleko", "chuhincha", "chuhinchha", "aayena", "dhamilo",
    "bagcha",
];
/// The same water-after words after conversion, so khanxu and parxa still mean water.
const WATER_AFTER_NEPALI: [&str; 39] = [
    "पर्‍यो", "पर्छ", "पर्दै", "पर्ने", "परेको", "परेर", "पर्दा", "परेन", "पर्दैन",
    "खानु", "खान्छु", "खानुस्", "खाउ", "खायो", "पिउ", "पिउनु", "पिउने", "पियो",
    "पिउनुस", "चाहियो", "चाइयो", "चाहिन्छ", "मा", "को", "ले", "उमाल्नु", "उमालेको", "उमालेर",
    "सुक्यो", "भर्नु", "पर्नु", "पर्ल", "हाल्ने", "हाल्नु", "हालेको", "चुहिन्छ", "आएन", "धमिलो",
    "बग्छ",
];
/// Compare Nepali ignoring the joiners used in printed conjuncts (पर्‍यो).
fn same_nepali(written: &str, listed: &str) -> bool {
    written
        .chars()
        .filter(|c| *c != '\u{200c}' && *c != '\u{200d}')
        .eq(listed.chars().filter(|c| *c != '\u{200c}' && *c != '\u{200d}'))
}
fn nepali_in(written: &str, listed: &[&str]) -> bool {
    listed.iter().any(|word| same_nepali(written, word))
}
/// "khola ko pani" / "khola maa pani": को, मा or बाट between the source and pani.
fn water_connector(roman: &str, written: &str) -> bool {
    matches!(roman, "ko" | "ma" | "maa" | "bata") || nepali_in(written, &["को", "मा", "बाट"])
}
pub fn active(source: &str, caret: usize) -> Option<Token> {
    tokens(source)
        .into_iter()
        .find(|w| !w.literal && caret >= w.start && caret <= w.end)
}
const ABBREVIATIONS: [&str; 11] = [
    "mr", "mrs", "ms", "dr", "prof", "sr", "jr", "st", "vs", "etc", "rs",
];
/// Nepali short forms written with a full stop, not the purnabiram: डा. राम (doctor),
/// प्रा. (professor), नं. (number), पृ. (page), वि.सं. and ई.सं. (the calendar eras).
const NEPALI_ABBREVIATIONS: [(&str, &str); 9] = [
    ("da", "डा"),
    ("pra", "प्रा"),
    ("nam", "नं"),
    ("pri", "पृ"),
    ("bi.sam", "वि.सं"),
    ("vi.sam", "वि.सं"),
    ("bi.san", "वि.सं"),
    ("i.sam", "ई.सं"),
    ("ee.sam", "ई.सं"),
];
/// The Nepali short form `roman` stands for when a full stop follows it (da. is डा.).
pub fn nepali_abbreviation(roman: &str) -> Option<&'static str> {
    let key = roman.to_lowercase();
    NEPALI_ABBREVIATIONS.iter().find(|(r, _)| *r == key).map(|(_, n)| *n)
}
/// The purnabiram as it is written with "Space before ।" on. The no-break space keeps the
/// mark on the line of its word.
pub const SPACED_PURNABIRAM: &str = "\u{a0}।";
fn purnabiram_mark(space: bool) -> &'static str {
    if space { SPACED_PURNABIRAM } else { "।" }
}
/// What a typed full stop becomes after text a keyboard has already written.
#[derive(Debug, PartialEq, Serialize)]
pub struct FullStop {
    /// The purnabiram, with its space when the person wants one, or a full stop after a Nepali short form.
    pub mark: &'static str,
    /// The text ends with the space a keyboard adds after a word; the mark replaces it.
    #[serde(rename = "replacesSpace")]
    pub replaces_space: bool,
    /// Whether "Space before ।" is on.
    #[serde(skip)]
    space: bool,
}
impl FullStop {
    /// Both marks, the written one first.
    pub fn choices(&self) -> [&'static str; 2] {
        if self.mark == "." { [".", purnabiram_mark(self.space)] } else { [self.mark, "."] }
    }
}
/// A Devanagari letter or sign. A digit does not count (३.५ is a number), nor do । and ॥.
fn nepali_letter(c: char) -> bool {
    matches!(c, '\u{0900}'..='\u{0963}' | '\u{0970}'..='\u{097f}')
}
fn ends_nepali_word(text: &str) -> bool {
    text.chars().next_back().is_some_and(nepali_letter)
}
/// The last token of `text`, without the quotes or brackets that open it.
fn last_token(text: &str) -> &str {
    text.rsplit(char::is_whitespace).next().unwrap_or("").trim_start_matches(['(', '"', '\'', '['])
}
/// The sentence `text` is in the middle of. A short form's full stop does not end one.
fn open_sentence(text: &str) -> &str {
    let mut start = 0;
    for (at, c) in text.char_indices() {
        let after = at + c.len_utf8();
        let ends = match c {
            '।' | '॥' | '?' | '!' | '\n' | '\r' => true,
            '.' if text[after..].starts_with(char::is_whitespace) => {
                let word = last_token(&text[..at]);
                !NEPALI_ABBREVIATIONS.iter().any(|(_, n)| *n == word) && !ABBREVIATIONS.contains(&word.to_lowercase().as_str())
            }
            _ => false,
        };
        if ends {
            start = after;
        }
    }
    &text[start..]
}
/// Whether `text` ends with an English word that closes a Nepali sentence (म office), by the
/// rules `Session::candidates` uses for a word still being typed.
fn ends_nepali_sentence_in_english(text: &str) -> bool {
    let word = last_token(text);
    let in_code = text.rsplit(['\n', '\r']).next().is_some_and(|line| line.matches('`').count() % 2 == 1);
    !word.is_empty()
        && word.bytes().all(|b| b.is_ascii_alphabetic())
        && !in_code
        && !ABBREVIATIONS.contains(&word.to_lowercase().as_str())
        && open_sentence(text).chars().any(nepali_letter)
        && !keeps_inner_capital(word)
}
/// What a full stop typed after `before` is written as; None when it stays an ordinary full
/// stop. An English word needs its space: without one, म google may become google.com.
/// `space` is the person's "Space before ।" setting.
pub fn full_stop(before: &str, mode: u8, space: bool) -> Option<FullStop> {
    // Web editors write the space after a word as a no-break space.
    let word = before.strip_suffix([' ', '\u{a0}']).unwrap_or(before);
    let replaces_space = word.len() < before.len();
    if mode == 1 {
        return None;
    }
    if !ends_nepali_word(word) {
        return (replaces_space && ends_nepali_sentence_in_english(word)).then_some(FullStop { mark: purnabiram_mark(space), replaces_space, space });
    }
    // The last word with the full stops inside it: वि.सं, or वि on the way to it.
    let start = word.char_indices().rev().take_while(|(_, c)| *c == '.' || nepali_letter(*c)).last().map_or(word.len(), |(i, _)| i);
    let last = word[start..].trim_start_matches('.');
    let short = NEPALI_ABBREVIATIONS.iter().any(|(_, n)| *n == last || n.strip_prefix(last).is_some_and(|rest| rest.starts_with('.')));
    Some(FullStop { mark: if short { "." } else { purnabiram_mark(space) }, replaces_space, space })
}
/// The marks to offer when `before` ends with a purnabiram or full stop right after a Nepali
/// word or an English word closing a Nepali sentence: the one written, then the other. With
/// `space` on, the space before a written purnabiram is part of it.
pub fn full_stop_choices(before: &str, mode: u8, space: bool) -> Vec<&'static str> {
    let marks = if !before.ends_with('।') {
        [".", purnabiram_mark(space)]
    } else {
        [[SPACED_PURNABIRAM, " ।"].into_iter().find(|mark| space && before.ends_with(mark)).unwrap_or("।"), "."]
    };
    match before.strip_suffix(marks[0]) {
        Some(word) if mode != 1 && (ends_nepali_word(word) || ends_nepali_sentence_in_english(word)) => marks.to_vec(),
        _ => vec![],
    }
}
/// What a `।` key, or a double Space, writes after `before` with "Space before ।" on. None when
/// only `।` goes in, as with the setting off.
pub fn purnabiram(before: &str, mode: u8, space: bool) -> Option<FullStop> {
    let word = before.strip_suffix([' ', '\u{a0}']).unwrap_or(before);
    let follows = word.chars().next_back().is_some_and(|c| !c.is_whitespace() && c != '।' && c != '॥');
    (space && mode != 1 && follows).then_some(FullStop { mark: SPACED_PURNABIRAM, replaces_space: word.len() < before.len(), space })
}
/// `text` with one no-break space before each `।` that follows a word directly or after one space.
pub(crate) fn space_purnabirams(text: &str) -> String {
    let mut out = String::with_capacity(text.len());
    for c in text.chars() {
        match purnabiram(&out, 0, c == '।') {
            Some(stop) => {
                if stop.replaces_space {
                    out.pop();
                }
                out.push_str(stop.mark);
            }
            None => out.push(c),
        }
    }
    out
}
/// The short form `token` is written as in `text`: its full stop must follow, and what comes
/// after must fit. nam. is नं. only before a number (nam. 5) and da. is डा. only before a
/// word (da. ram); otherwise they are the words नाम and द ending a sentence (mero nam.).
fn short_form_at(text: &[u16], token: &Token) -> Option<&'static str> {
    if text.get(token.end) != Some(&46) || text.get(token.end + 1) == Some(&46) {
        return None;
    }
    let short = nepali_abbreviation(&token.text)?;
    let next = text[token.end + 1..]
        .iter()
        .find(|u| ![32, 9, 0xa0, 0x200b].contains(*u))
        .and_then(|u| char::from_u32(*u as u32));
    let fits = match short {
        "नं" => next.is_some_and(|c| c.is_numeric()),
        "डा" => next.is_some_and(|c| c.is_alphabetic()),
        _ => true,
    };
    fits.then_some(short)
}
pub fn render(source: &str, mode: u8, overrides: &HashMap<usize, String>) -> Rendered {
    render_with_spellings(source, mode, overrides, &HashMap::new(), context(source, mode), false, false)
}
/// `render` with the person's settings: Nepali digits, and a space before the purnabiram.
pub fn render_with_settings(source: &str, mode: u8, overrides: &HashMap<usize, String>, digits: bool, space: bool) -> Rendered {
    render_with_spellings(source, mode, overrides, &HashMap::new(), context(source, mode), digits, space)
}
/// UTF-16 positions of the 0–9 to write as ०–९ when Nepali digits are on. The same rule as
/// `Session::composing_text`: a space-separated piece without letters, `@`, `_` or backtick,
/// outside code, is a number such as 3.5, 10:30, 2083/08/29 or 50%. Inside 5kg, covid19 or
/// an email every digit stays as typed.
fn nepali_digit_positions(source: &str, tokens: &[Token]) -> HashSet<usize> {
    let code: Vec<(usize, usize)> = tokens.iter().filter(|t| t.text.starts_with('`')).map(|t| (t.start, t.end)).collect();
    let units: Vec<u16> = source.encode_utf16().collect();
    let mut out = HashSet::new();
    let mut start = 0;
    let mut piece: Vec<(usize, char)> = vec![];
    let mut flush = |piece: &mut Vec<(usize, char)>| {
        // The letters of a counting word or ending (5jana, 2081ko) do not keep the digits.
        let counted = |at: usize| tokens.iter().any(|t| !t.literal && t.start <= at && at < t.end && units.get(t.start.wrapping_sub(1)).is_some_and(|u| (48..58).contains(u)));
        let keeps = piece.iter().any(|&(at, c)| (c.is_ascii_alphabetic() && !counted(at)) || "`@_".contains(c));
        let in_code = piece.first().zip(piece.last()).is_some_and(|(&(a, _), &(b, _))| code.iter().any(|&(s, e)| a < e && b >= s));
        if !keeps && !in_code {
            out.extend(piece.iter().filter(|(_, c)| c.is_ascii_digit()).map(|&(at, _)| at));
        }
        piece.clear();
    };
    for c in source.chars() {
        if c.is_whitespace() {
            flush(&mut piece);
        } else {
            piece.push((start, c));
        }
        start += c.len_utf16();
    }
    flush(&mut piece);
    out
}
/// `text` with its 0–9 as ०–९ wherever they form a number.
pub(crate) fn nepali_digits(text: &str) -> String {
    let at = nepali_digit_positions(text, &tokens(text));
    let mut out: Vec<u16> = text.encode_utf16().collect();
    at.into_iter().for_each(|at| out[at] += 0x966 - 0x30);
    String::from_utf16(&out).unwrap()
}
fn render_with_spellings(
    source: &str,
    mode: u8,
    overrides: &HashMap<usize, String>,
    spellings: &HashMap<usize, String>,
    mut choices: Vec<Choice>,
    digits: bool,
    space: bool,
) -> Rendered {
    let digit_positions = if digits && mode != 1 {
        nepali_digit_positions(source, &tokens(source))
    } else {
        HashSet::new()
    };
    if mode != 1 && !spellings.is_empty() {
        for choice in choices.iter_mut().filter(|choice| !choice.token.literal) {
            if let Some(value) = spellings.get(&choice.token.start) {
                choice.preferred.clone_from(value);
            }
        }
    }
    let mut text: Vec<u16> = source.encode_utf16().collect();
    let mut stops = HashSet::new();
    if mode != 1 {
        let (mut index, mut choice_index, mut has_nepali) = (0, 0, false);
        let mut previous: Option<&Token> = None;
        while index < text.len() {
            if let Some(c) = choices.get(choice_index).filter(|c| c.token.start == index) {
                if !c.token.literal {
                    has_nepali |= native(overrides.get(&index).unwrap_or(&c.preferred));
                }
                previous = Some(&c.token);
                index = c.token.end;
                choice_index += 1;
                continue;
            }
            let ch = text[index];
            has_nepali |= (0x900..=0x97f).contains(&ch);
            if ch == 46 {
                let left = if index > 0 { text[index - 1] } else { 0 };
                let right = text.get(index + 1).copied().unwrap_or(0);
                if left != 46 && right != 46 {
                    let mut end = index + 1;
                    while end < text.len()
                        && [34, 39, 41, 93, 125, 0x2019, 0x201d].contains(&text[end])
                    {
                        end += 1;
                    }
                    let boundary = end == text.len()
                        || char::from_u32(text[end] as u32)
                            .is_some_and(|c| c.is_whitespace() || c == '\u{200b}');
                    let abbreviation = previous.is_some_and(|w| {
                        w.end == index
                            && (w.literal
                                || ABBREVIATIONS.contains(&w.text.to_lowercase().as_str())
                                || match overrides.get(&w.start) {
                                    Some(chosen) => nepali_abbreviation(&w.text) == Some(chosen.as_str()),
                                    None => short_form_at(&text, w).is_some(),
                                })
                    });
                    if boundary && !abbreviation {
                        if has_nepali {
                            stops.insert(index);
                        }
                        has_nepali = false;
                    }
                }
            } else if [33, 63, 10, 0x964].contains(&ch) {
                has_nepali = false;
            }
            index += 1;
        }
    }
    for &at in &stops {
        text[at] = 0x964;
    }
    for &at in &digit_positions {
        text[at] = 0x966 + (text[at] - 0x30);
    }
    // Copies text between words. With the setting on, each full stop that became a purnabiram
    // brings its space, in place of one typed there.
    let copy = |out: &mut Vec<u16>, from: usize, to: usize| {
        for at in from..to {
            if space && stops.contains(&at) {
                let word = text[..at].strip_suffix(&[0x20]).or(text[..at].strip_suffix(&[0xa0])).unwrap_or(&text[..at]);
                let follows = word.last().is_some_and(|unit| {
                    ![0x964, 0x965].contains(unit) && !char::from_u32(*unit as u32).is_some_and(char::is_whitespace)
                });
                if follows {
                    if word.len() < at {
                        out.pop();
                    }
                    out.push(0xa0);
                }
            }
            out.push(text[at]);
        }
    };
    let mut out = Vec::new();
    let mut words = Vec::new();
    let mut at = 0;
    for c in choices {
        let w = c.token;
        copy(&mut out, at, w.start);
        let value = if mode == 1 || w.literal {
            // A number written as a path (2083/08/29) is one literal token; it takes the digits too.
            String::from_utf16(&text[w.start..w.end]).unwrap()
        } else {
            overrides.get(&w.start).cloned().unwrap_or(c.preferred)
        };
        let start = out.len();
        out.extend(value.encode_utf16());
        if !w.literal && !value.is_empty() {
            words.push(Word {
                token: w.clone(),
                value,
                output_start: start,
                output_end: out.len(),
            });
        }
        at = w.end;
    }
    copy(&mut out, at, text.len());
    Rendered {
        text: String::from_utf16(&out).unwrap(),
        words,
    }
}

#[derive(Clone, Debug, Serialize, Deserialize, PartialEq, Eq, Default)]
pub struct Snapshot {
    #[serde(skip)]
    pub(crate) undo_clear_caret: Option<usize>,
    pub source: String,
    pub mode: u8,
    pub overrides: HashMap<usize, String>,
    #[serde(default, skip_serializing_if = "HashMap::is_empty")]
    pub(crate) applied_spellings: HashMap<usize, String>,
    /// Words written from My words, by position. A word keeps the one it got when the list changes.
    #[serde(default, skip_serializing_if = "HashMap::is_empty")]
    pub(crate) applied_words: HashMap<usize, String>,
    /// Latin words that were dictated, by position. They stay as they are in every mode, before
    /// any choice, until the person edits the word or picks another spelling for it.
    #[serde(default, skip_serializing_if = "HashMap::is_empty")]
    pub(crate) voice_words: HashMap<usize, String>,
}
fn saved_spelling<'a>(spellings: &'a HashMap<String, String>, roman: &'a str) -> Option<&'a str> {
    let key = signals::learned_key(roman);
    spellings
        .get(&key)
        .map(|value| if value == &key { roman } else { value.as_str() })
}
#[derive(Clone, Default, Serialize, Deserialize)]
pub struct Composer {
    pub current: Snapshot,
    pub past: Vec<Snapshot>,
    pub future: Vec<Snapshot>,
    #[serde(default, skip_serializing_if = "HashMap::is_empty")]
    pub preferred_spellings: HashMap<String, String>,
    /// The person's own words, which come before learned ones.
    #[serde(default, skip_serializing_if = "MyWords::is_empty")]
    pub my_words: MyWords,
    /// The UTF-16 index of the space a choice added, until the next edit.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub automatic_space: Option<usize>,
    /// The last voice insertion that can be put back in the words said, until the next edit.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub(crate) voice_insertion: Option<crate::voice::Insertion>,
    /// Write 0–9 as ०–९ in the rendered text. A view setting, so undo leaves it alone.
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    pub nepali_digits: bool,
    /// Write a no-break space before the purnabiram. A view setting too.
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    pub purnabiram_space: bool,
}
impl Composer {
    /// The person's own words, for words typed from now on. A word learned from an entry goes with it.
    pub fn set_my_words(&mut self, words: MyWords) {
        let old = std::mem::replace(&mut self.my_words, words);
        let gives = |words: &MyWords, roman: &str, value: &str| words.find(roman).is_some_and(|found| found.word == value);
        self.preferred_spellings.retain(|roman, value| {
            !gives(&old, roman, value) || gives(&self.my_words, roman, value) || candidates(roman).contains(value)
        });
    }
    /// Learned words, after `set_my_words`: one that nothing offers is left out.
    pub fn set_preferences(&mut self, values: HashMap<String, String>) {
        let words = &self.my_words;
        self.preferred_spellings = values
            .into_iter()
            .filter(|(roman, value)| {
                !roman.is_empty()
                    && roman.len() <= 64
                    && roman.bytes().all(|c| c.is_ascii_alphabetic())
                    && value.len() <= 1024
                    && (roman.eq_ignore_ascii_case(value)
                        || candidates(roman).contains(value)
                        || words.find(roman).is_some_and(|found| found.word == *value))
            })
            .take(256)
            .map(|(roman, value)| {
                let key = signals::learned_key(&roman);
                let value = if roman.eq_ignore_ascii_case(&value) {
                    key.clone()
                } else {
                    value
                };
                (key, value)
            })
            .collect();
    }
    pub fn rendered(&self) -> Rendered {
        self.rendered_from(self.context())
    }
    /// The sentence choices for the current text, for a caller that also needs `rendered_from`.
    pub fn context(&self) -> Vec<Choice> {
        let mut choices = context(&self.current.source, self.current.mode);
        self.open_names(choices.iter_mut().map(|choice| &mut choice.token));
        choices
    }
    /// The words of the current text, as `context` has them.
    pub fn words(&self) -> Vec<Token> {
        let mut words = tokens(&self.current.source);
        self.open_names(words.iter_mut());
        words
    }
    /// A name with a capital inside (eSewa) stays as typed, unless My words has it or the
    /// person already has a word there.
    fn open_names<'a>(&self, tokens: impl Iterator<Item = &'a mut Token>) {
        let current = &self.current;
        if self.my_words.is_empty() && current.applied_words.is_empty() && current.overrides.is_empty() {
            return;
        }
        let text: Vec<u16> = current.source.encode_utf16().collect();
        for token in tokens.filter(|token| token.literal && takes_saved(&text, token)) {
            token.literal = !(current.applied_words.contains_key(&token.start)
                || current.overrides.contains_key(&token.start)
                || self.my_words.find(&token.text).is_some());
        }
    }
    /// The suggestions for a word of the text, in the order to show them.
    pub fn choices(&self, token: &Token) -> Vec<String> {
        self.choices_in(&self.context(), token)
    }
    pub(crate) fn choices_in(&self, context: &[Choice], token: &Token) -> Vec<String> {
        let Some(choice) = context.iter().find(|choice| choice.token == *token) else { return vec![] };
        let mut values = contextual_candidates(choice, self.current.mode);
        if self.current.mode != 1 {
            self.order_preferences(&token.text, &mut values);
            if takes_saved(&self.current.source.encode_utf16().collect::<Vec<_>>(), token) {
                let learned = saved_spelling(&self.preferred_spellings, &token.text);
                self.my_words.place(&token.text, self.current.mode, false, learned, &mut values);
            }
        }
        values
    }
    /// `rendered`, from the choices `context` gave for the same text and mode.
    pub fn rendered_from(&self, choices: Vec<Choice>) -> Rendered {
        let mut overrides = std::borrow::Cow::Borrowed(&self.current.overrides);
        for (start, word) in &self.current.applied_words {
            if !self.current.overrides.contains_key(start) {
                overrides.to_mut().insert(*start, word.clone());
            }
        }
        for Choice { token, .. } in &choices {
            if self.current.voice_words.get(&token.start) == Some(&token.text) {
                overrides.to_mut().insert(token.start, token.text.clone());
            }
        }
        render_with_spellings(
            &self.current.source,
            self.current.mode,
            &overrides,
            &self.current.applied_spellings,
            choices,
            self.nepali_digits,
            self.purnabiram_space,
        )
    }
    pub fn order_preferences(&self, roman: &str, values: &mut Vec<String>) {
        if let Some(preferred) = saved_spelling(&self.preferred_spellings, roman) {
            if let Some(index) = values.iter().position(|value| value == preferred) {
                let saved = values.remove(index);
                values.insert(0, saved);
            }
        }
    }
    pub(crate) fn checkpoint(&mut self) {
        self.past.push(self.current.clone());
        self.current.undo_clear_caret = None;
        if self.past.len() > 200 {
            self.past.remove(0);
        }
        self.future.clear();
    }
    /// The text after a key. A mark typed right after the space a choice added
    /// takes that space's place, and a space typed there is the one it already
    /// wrote. Returns the index of the space the key removed.
    pub fn set_source(&mut self, value: String) -> Option<usize> {
        self.set_source_at(value, None)
    }
    /// `set_source` with the caret after the edit, which says where the edit was.
    pub fn set_source_at(&mut self, value: String, caret: Option<usize>) -> Option<usize> {
        if self.current.source == value {
            return None;
        }
        let automatic = self.automatic_space.take();
        if let Some(space) = automatic {
            if let Some(text) = self.mark_after_space(&value, space) {
                self.checkpoint();
                self.replace_source(text, caret.map(|caret| caret.saturating_sub(1)));
                return Some(space);
            }
            if self.space_after_space(&value, space) {
                return Some(space);
            }
        }
        self.checkpoint();
        self.replace_source(value, caret);
        None
    }
    /// The text with the space at `space` replaced by the mark typed after it,
    /// when the key only added that one char right after the space.
    fn mark_after_space(&self, value: &str, space: usize) -> Option<String> {
        let current = &self.current.source;
        let at = byte_at(current, space);
        if current[at..].chars().next() != Some(' ') {
            return None;
        }
        let after = at + 1;
        let tail = value.strip_prefix(&current[..after])?;
        let mark = tail.chars().next().filter(|mark| replaces_space(*mark))?;
        if tail[mark.len_utf8()..] != current[after..] {
            return None;
        }
        Some(format!("{}{mark}{}", &current[..at], &current[after..]))
    }
    /// Whether the key only added one space right after the space at `space`.
    fn space_after_space(&self, value: &str, space: usize) -> bool {
        let current = &self.current.source;
        let at = byte_at(current, space);
        if current[at..].chars().next() != Some(' ') {
            return false;
        }
        let after = at + 1;
        value
            .strip_prefix(&current[..after])
            .is_some_and(|rest| rest == format!(" {}", &current[after..]))
    }
    /// The text after a change, with choices and spellings moved with their words.
    fn replace_source(&mut self, value: String, caret: Option<usize>) {
        self.voice_insertion = None;
        self.current.voice_words =
            crate::voice::words_after_edit(&self.current.source, &value, &self.current.voice_words, caret);
        self.current.applied_spellings = self.spellings_after_edit(&value);
        self.current.applied_words = self.words_after_edit(&value);
        self.current.overrides =
            retain_choices(&self.current.source, &value, &self.current.overrides);
        self.current.source = value;
    }
    /// The words written from My words after an edit: a new or changed word asks the list, and
    /// a word already there keeps what it had.
    fn words_after_edit(&self, source: &str) -> HashMap<usize, String> {
        let current = &self.current;
        if self.my_words.is_empty() && current.applied_words.is_empty() {
            return HashMap::new();
        }
        let place = place_before(&current.source, source);
        let old = saved_places(&current.source);
        saved_places(source)
            .into_iter()
            .filter_map(|(start, (end, text))| {
                let before = place(start, end).filter(|before| old.get(before).is_some_and(|(_, old)| *old == text));
                let value = match before {
                    // Keep a saved word if adding a duplicate invalidates the pick of it.
                    Some(before) => current.applied_words.get(&before).cloned().or_else(|| {
                        let picked = current.overrides.get(&before)?;
                        self.my_words.find(&text).map(|found| found.word).filter(|word| word == picked)
                    }),
                    None => self.my_words.first(&text, current.mode, saved_spelling(&self.preferred_spellings, &text)),
                };
                Some((start, value?))
            })
            .collect()
    }
    fn spellings_after_edit(&self, source: &str) -> HashMap<usize, String> {
        if self.preferred_spellings.is_empty() && self.current.applied_spellings.is_empty() {
            return HashMap::new();
        }
        let old = &self.current.source;
        let (prefix, old_suffix, new_suffix) = edit_boundaries(old, source);
        let previous: HashMap<_, _> = tokens(old)
            .into_iter()
            .filter(|token| !token.literal)
            .map(|token| (token.start, token.text))
            .collect();
        tokens(source)
            .into_iter()
            .filter(|token| !token.literal)
            .filter_map(|token| {
                let old_start = if token.end <= prefix {
                    Some(token.start)
                } else if token.start >= new_suffix {
                    Some(old_suffix + (token.start - new_suffix))
                } else {
                    None
                };
                let learned = saved_spelling(&self.preferred_spellings, &token.text);
                let value = match old_start.filter(|start| previous.get(start) == Some(&token.text))
                {
                    // Keep a learned correction if adding a duplicate invalidates its override.
                    Some(start) => learned
                        .filter(|value| {
                            self.current
                                .overrides
                                .get(&start)
                                .is_some_and(|old| old == value)
                        })
                        .or_else(|| {
                            self.current
                                .applied_spellings
                                .get(&start)
                                .map(String::as_str)
                        }),
                    None => learned,
                };
                value.map(|value| (token.start, value.into()))
            })
            .collect()
    }
    /// The word My words has for a word of the text, or gave it before the list changed.
    fn saved_at(&self, token: &Token) -> Option<String> {
        let applied = self.current.applied_words.get(&token.start).cloned();
        applied.or_else(|| self.my_words.find(&token.text).map(|found| found.word))
    }
    pub fn set_mode(&mut self, mode: u8) {
        if self.current.mode != mode {
            self.checkpoint();
            self.current.mode = mode;
        }
    }
    pub fn choose(&mut self, token: &Token, value: String) {
        self.choose_at(token, value, None);
    }
    /// Picks `value` for `token`. With the caret at the end of the word and the
    /// word ending the text or a line, the word's space arrives in the same undo
    /// step. Returns the caret after that space.
    pub fn choose_at(&mut self, token: &Token, value: String, caret: Option<usize>) -> Option<usize> {
        self.automatic_space = None;
        if self.current.mode == 1
            || token.literal
            || !self.words().contains(token)
            || !(candidates(&token.text).contains(&value) || self.saved_at(token).is_some_and(|word| word == value))
            || self.current.overrides.get(&token.start) == Some(&value)
            || value == token.text && self.current.voice_words.get(&token.start) == Some(&value)
        {
            return None;
        }
        let space = caret
            .filter(|caret| *caret == token.end && ends_word(&self.current.source, token.end))
            .map(|_| token.end);
        self.checkpoint();
        if let Some(at) = space {
            let at = byte_at(&self.current.source, at);
            let mut text = self.current.source.clone();
            text.insert(at, ' ');
            self.replace_source(text, space.map(|at| at + 1));
        }
        self.voice_insertion = None;
        self.current.voice_words.remove(&token.start);
        self.current.overrides.insert(token.start, value);
        self.automatic_space = space;
        space.map(|at| at + 1)
    }
    /// Puts back a word the person chose in a saved draft for `token`, one of [`Self::words`].
    /// Other words may be loaded now, so the word need not be offered any more, and a name with
    /// a capital inside may have gone back to staying as typed.
    pub(crate) fn restore_choice(&mut self, token: &Token, value: &str) {
        let usable = !value.trim().is_empty() && value.len() <= MOST_RESTORED && !value.chars().any(char::is_control);
        let open = || !token.literal || takes_saved(&self.current.source.encode_utf16().collect::<Vec<_>>(), token);
        if self.current.mode == 1
            || !usable
            || !open()
            || self.current.overrides.get(&token.start).is_some_and(|word| word == value)
            || value == token.text && self.current.voice_words.get(&token.start).is_some_and(|word| word == value)
        {
            return;
        }
        self.checkpoint();
        self.automatic_space = None;
        self.voice_insertion = None;
        self.current.voice_words.remove(&token.start);
        self.current.overrides.insert(token.start, value.into());
    }
    pub fn undo(&mut self) {
        self.automatic_space = None;
        self.voice_insertion = None;
        if let Some(state) = self.past.pop() {
            self.future.push(self.current.clone());
            self.current = state;
        }
    }
    pub fn redo(&mut self) {
        self.automatic_space = None;
        self.voice_insertion = None;
        if let Some(state) = self.future.pop() {
            self.past.push(self.current.clone());
            self.current = state;
        }
    }
}
/// The byte offset of a UTF-16 index, clamped to the end of the text.
pub fn byte_at(text: &str, index: usize) -> usize {
    let mut units = 0;
    for (byte, ch) in text.char_indices() {
        if units >= index {
            return byte;
        }
        units += ch.len_utf16();
    }
    text.len()
}
/// A finished word takes a space only at the end of the text or before a new line.
pub(crate) fn ends_word(source: &str, index: usize) -> bool {
    matches!(
        source[byte_at(source, index)..].chars().next(),
        None | Some('\n' | '\r')
    )
}
/// A mark typed after a finished word takes the place of its space.
fn replaces_space(mark: char) -> bool {
    matches!(mark, '.' | ',' | '?' | '!' | ';' | ':' | ')' | '।')
}
/// Longest chosen word put back from a saved draft, in bytes.
const MOST_RESTORED: usize = 1024;
/// Whether My words can write a word of a text: letters only, and not a mention or a hashtag.
fn takes_saved(text: &[u16], token: &Token) -> bool {
    token.text.bytes().all(|b| b.is_ascii_alphabetic())
        && (!token.literal || keeps_inner_capital(&token.text))
        && !token.start.checked_sub(1).and_then(|at| text.get(at)).is_some_and(|unit| [35, 64].contains(unit))
}
/// The words of `source` that My words can write: where each starts, where it ends, its letters.
fn saved_places(source: &str) -> HashMap<usize, (usize, String)> {
    let text: Vec<u16> = source.encode_utf16().collect();
    tokens(source).into_iter().filter(|token| takes_saved(&text, token)).map(|token| (token.start, (token.end, token.text))).collect()
}
/// Where a word of `new` started in `old`, or None when the edit touched it.
fn place_before(old: &str, new: &str) -> impl Fn(usize, usize) -> Option<usize> {
    let (prefix, old_suffix, new_suffix) = edit_boundaries(old, new);
    move |start, end| {
        if end <= prefix {
            Some(start)
        } else if start >= new_suffix {
            Some(old_suffix + (start - new_suffix))
        } else {
            None
        }
    }
}
fn edit_boundaries(old: &str, new: &str) -> (usize, usize, usize) {
    let a: Vec<u16> = old.encode_utf16().collect();
    let b: Vec<u16> = new.encode_utf16().collect();
    let prefix = a.iter().zip(&b).take_while(|(a, b)| a == b).count();
    let mut suffix = 0;
    while suffix < a.len() - prefix
        && suffix < b.len() - prefix
        && a[a.len() - 1 - suffix] == b[b.len() - 1 - suffix]
    {
        suffix += 1;
    }
    (prefix, a.len() - suffix, b.len() - suffix)
}
pub fn retain_choices(
    old: &str,
    new: &str,
    choices: &HashMap<usize, String>,
) -> HashMap<usize, String> {
    if choices.is_empty() {
        return HashMap::new();
    }
    let (prefix, old_suffix, new_suffix) = edit_boundaries(old, new);
    let (mut aw, mut bw) = (tokens(old), tokens(new));
    // A name that stays as typed (eSewa) has a choice only when My words had it.
    let names: HashSet<String> = aw.iter().filter(|w| w.literal && choices.contains_key(&w.start)).map(|w| w.text.clone()).collect();
    if !names.is_empty() {
        for (text, words) in [(old, &mut aw), (new, &mut bw)] {
            let text: Vec<u16> = text.encode_utf16().collect();
            words.iter_mut().filter(|w| names.contains(&w.text) && takes_saved(&text, w)).for_each(|w| w.literal = false);
        }
    }
    let counts = |words: &[Token]| {
        let mut c: HashMap<String, usize> = HashMap::new();
        for w in words.iter().filter(|w| !w.literal) {
            *c.entry(w.text.to_lowercase()).or_default() += 1;
        }
        c
    };
    let ac = counts(&aw);
    let bc = counts(&bw);
    let mut kept = HashMap::new();
    for (pos, selected) in choices {
        if let Some(w) = aw.iter().find(|w| w.start == *pos && !w.literal) {
            if ac.get(&w.text.to_lowercase()) != bc.get(&w.text.to_lowercase()) {
                continue;
            }
            let new_pos = if w.end <= prefix {
                Some(*pos)
            } else if w.start >= old_suffix {
                Some(new_suffix + (w.start - old_suffix))
            } else {
                None
            };
            if let Some(p) = new_pos {
                if bw.iter().any(|v| {
                    v.start == p
                        && !v.literal
                        && v.text == w.text
                        && v.end - v.start == w.end - w.start
                }) {
                    kept.insert(p, selected.clone());
                }
            }
        }
    }
    kept
}

/// Backtick parity for the current line, shared by composition sessions and English
/// autocorrection. A known line/field start gives exact parity; a clipped context seeds
/// parity from the visible backticks (odd = inside inline code, even = outside).
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct LineState {
    /// True when the parity is anchored at a known line/field start.
    #[serde(default)]
    pub start_known: bool,
    /// True while the caret is inside inline code (odd backticks on this line).
    #[serde(default)]
    pub inside: bool,
}

impl LineState {
    /// Seed parity from the available context. When the line start is clipped or absent,
    /// this intentionally seeds from the visible backticks instead of failing closed.
    pub fn seed(context: &str, clipped_before: bool) -> Self {
        let has_break = context.contains(['\n', '\r']);
        let line = context.rsplit(['\n', '\r']).next().unwrap_or(context);
        let inside = line.bytes().filter(|&b| b == b'`').count() % 2 == 1;
        Self { start_known: !clipped_before || has_break, inside }
    }

    /// Update parity as characters are committed to the field.
    pub fn append(&mut self, text: &str) {
        for c in text.chars() {
            match c {
                '\n' | '\r' => {
                    self.inside = false;
                    self.start_known = true;
                }
                '`' => self.inside = !self.inside,
                _ => {}
            }
        }
    }

    /// Update parity when a character is removed by Backspace. Removing a backtick toggles
    /// parity; removing a line break loses the visible line start until re-seeded.
    pub fn backspace(&mut self, removed: Option<char>) {
        match removed {
            Some('`') => self.inside = !self.inside,
            Some('\n' | '\r') => {
                // Parity of the previous line cannot be trusted until the visible line is seeded again.
                self.start_known = false;
                self.inside = false;
            }
            _ => {}
        }
    }
}

/// Parse the optional `lineState` request value: an object `{startKnown, inside}` (with
/// aliases accepted), a boolean, or `"inside"`/`"outside"`.
pub fn parse_line_state(value: Option<&serde_json::Value>) -> Option<LineState> {
    use serde_json::Value;
    let value = value?;
    if value.is_null() {
        return None;
    }
    if let Some(inside) = value.as_bool() {
        return Some(LineState { start_known: true, inside });
    }
    if let Some(text) = value.as_str() {
        return match text.to_ascii_lowercase().as_str() {
            "inside" | "code" | "true" => Some(LineState { start_known: true, inside: true }),
            "outside" | "prose" | "false" => Some(LineState { start_known: true, inside: false }),
            _ => None,
        };
    }
    let object = value.as_object()?;
    let inside = object
        .get("inside")
        .or_else(|| object.get("insideCode"))
        .or_else(|| object.get("code"))
        .and_then(Value::as_bool)
        .or_else(|| {
            object
                .get("parity")
                .and_then(Value::as_str)
                .map(|p| matches!(p.to_ascii_lowercase().as_str(), "inside" | "code" | "true"))
        })?;
    let start_known = object
        .get("startKnown")
        .or_else(|| object.get("knownStart"))
        .or_else(|| object.get("known"))
        .and_then(Value::as_bool)
        .unwrap_or(true);
    Some(LineState { start_known, inside })
}

#[derive(Clone, Default, Serialize, Deserialize)]
pub struct Session {
    pub roman: String,
    pub context: Vec<String>,
    pub selection: usize,
    pub mode: u8,
    #[serde(default)]
    pub code_before_token: bool,
    #[serde(default)]
    pub sentence_has_nepali: bool,
    /// A localized digit key was used in this keyboard-owned composition.
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    pub localized_digits: bool,
    /// Roman letters after the caret, when a finished word was taken up again.
    #[serde(default)]
    pub tail: usize,
    /// The Nepali word that was taken up again, and the Roman it continued from.
    #[serde(default)]
    pub original: Option<(String, String)>,
    /// The learned word that comes first for a Roman spelling (`learning::Table::preferences`).
    /// Not part of the stored state: the `session` query brings it with every call, so a copy
    /// of an older session never brings older words back.
    #[serde(skip)]
    pub learned: HashMap<String, String>,
    /// The person's own words, which come before learned ones. They come with every call, like
    /// `learned`.
    #[serde(skip)]
    pub my_words: MyWords,
    /// "Space before ।": a no-break space before the purnabiram. It comes with every call, like
    /// `learned`.
    #[serde(skip)]
    pub purnabiram_space: bool,
    /// The last word committed was a number, so a unit after it (10 km) stays as typed.
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    pub after_number: bool,
    /// The words just committed are a Nepali sentence typed with Caps Lock (MERO GHAR), so the
    /// next word in capitals is read as Nepali too.
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    pub capitals: bool,
    /// The word chosen before typing went on, as its Roman and what was picked.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub picked: Option<(String, String)>,
    /// For words typed joined (ramro,timi), the text up to each mark that letters followed, and
    /// how it was shown when they began.
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub joined: Vec<(String, String)>,
}
/// Whether 0–9 keys type Nepali digits before the person picks a setting: on in All Nepali,
/// off in Nepali + EN. English always types 0–9, whatever the setting.
pub fn nepali_digits_default(mode: u8) -> bool {
    mode == 2
}

impl Session {
    /// Labels and output for the physical 0–9 keys. Keep ASCII inside Roman
    /// tokens and literal code without treating numeric punctuation as a word.
    pub fn digit_keys(&self, before: &str, enabled: bool, literal_field: bool, clipped_before: bool) -> &'static str {
        let roman_token = self.roman.bytes().any(|b| b.is_ascii_alphabetic())
            || before.bytes().rev().take_while(u8::is_ascii_graphic).any(|b| b.is_ascii_alphabetic());
        // If the left side was clipped on this line, a visible backtick might
        // be the closer of a pair. In that case use only tracked composition.
        let line = before.rsplit(['\n', '\r']).next().unwrap_or("");
        let in_code = if !clipped_before || line.len() != before.len() {
            line.bytes().filter(|&b| b == b'`').count() % 2 == 1
        } else {
            self.inside_code()
        };
        if enabled && self.mode != 1 && !literal_field && !roman_token && !in_code {
            "०१२३४५६७८९"
        } else {
            "0123456789"
        }
    }

    /// Localize only the current composition, not text already in the editor.
    /// The ASCII spelling stays in the buffer so a later letter can make the
    /// whole token literal without editing any text outside the marked span.
    pub fn composing_text(&self) -> std::borrow::Cow<'_, str> {
        if self.localized_digits && self.roman.bytes().any(|b| b.is_ascii_digit())
            && !self.roman.bytes().any(|b| b.is_ascii_alphabetic() || b"`@_".contains(&b))
        {
            self.roman.bytes().map(|b| {
                if b.is_ascii_digit() {
                    char::from_u32('०' as u32 + u32::from(b - b'0')).unwrap()
                } else {
                    char::from(b)
                }
            }).collect::<String>().into()
        } else {
            self.roman.as_str().into()
        }
    }

    fn line_state(&self) -> LineState {
        let mut state = LineState { start_known: true, inside: self.code_before_token };
        state.append(&self.roman);
        state
    }

    pub(crate) fn inside_code(&self) -> bool {
        self.line_state().inside
    }

    /// Re-seed the line literal state from host context after a document/field/caret change.
    pub fn reseed_line(&mut self, before: &str, clipped_before: bool) {
        self.code_before_token = LineState::seed(before, clipped_before).inside;
    }

    /// Continues a word already in the text, with the caret between `before` and `after`.
    pub fn resume(&mut self, before: &str, after: &str, typed: &str) -> bool {
        if self.mode == 1 || !self.roman.is_empty() {
            return false;
        }
        let Some((roman, tail)) = crate::resume::spelling(before, after, typed) else {
            return false;
        };
        self.reset();
        let word = format!("{before}{after}");
        self.original = native(&word).then(|| (word, roman.clone()));
        self.roman = roman;
        self.tail = tail;
        true
    }
    /// The choices for `roman`, typed into `word` whose Roman spelling was `spelled`.
    /// For keyboards that keep their own composition instead of a session.
    pub fn continued(word: &str, spelled: &str, roman: &str, mode: u8, purnabiram_space: bool) -> Vec<String> {
        let mut session = Self { mode, purnabiram_space, ..Self::default() };
        if !session.append(roman) {
            return vec![roman.into()];
        }
        session.original = native(word).then(|| (word.into(), spelled.into()));
        session.candidates()
    }
    /// Keeps the Nepali word that was there as a choice: first while its Roman is unchanged
    /// or only a joined ending was added (घर + ma is घरमा), last when more was added.
    fn keep_original(&self, word: &str, alternatives: &mut Vec<String>) {
        let Some((original, roman)) = &self.original else { return };
        let Some(added) = word.strip_prefix(roman.as_str()) else { return };
        let ending = crate::fallback::ending(&added.to_lowercase());
        let (value, first) = if added.is_empty() {
            (original.clone(), true)
        } else if let Some(ending) = ending {
            (format!("{original}{ending}"), true)
        } else {
            let Some(rest) = candidates(added).into_iter().find(|v| native(v)) else { return };
            (format!("{original}{rest}"), false)
        };
        if first {
            alternatives.retain(|v| *v != value);
            alternatives.insert(0, value);
        } else if !alternatives.contains(&value) {
            alternatives.push(value);
        }
    }
    /// The marks before the word being typed, the word, and the marks after it.
    fn parts(&self) -> Option<(String, String, String)> {
        if self.code_before_token {
            return None;
        }
        self.word_in(&self.roman)
    }
    /// The word being typed, without what is around it.
    pub(crate) fn word(&self) -> Option<String> {
        self.joined_parts().map(|(_, parts)| parts).or_else(|| self.parts()).map(|(_, word, _)| word)
    }
    fn word_in(&self, text: &str) -> Option<(String, String, String)> {
        let inner = text.trim_start_matches(|c| signals::BEFORE.contains(c));
        let word = inner.trim_end_matches(|c| signals::AFTER.contains(c));
        let suffix = &inner[word.len()..];
        if word.is_empty() || !word.bytes().all(|b| b.is_ascii_alphabetic()) || (keeps_inner_capital(word) && self.my_words.find(word).is_none()) {
            return None;
        }
        // https:// and a word before a hyphen or slash that is not surely Nepali (well-, src/).
        if suffix.contains(":/") || (suffix.contains(['-', '/']) && !signals::sure(word)) {
            return None;
        }
        Some((text[..text.len() - inner.len()].into(), word.into(), suffix.into()))
    }
    /// `parts` for the last of several words typed joined, after the text shown before it.
    fn joined_parts(&self) -> Option<(String, (String, String, String))> {
        let (head, shown) = self.joined.last()?;
        let rest = self.roman.strip_prefix(head.as_str()).filter(|rest| rest.starts_with(|c: char| c.is_ascii_alphabetic()))?;
        let address = |c: char| "@#\\`=+$^&<>{}_".contains(c);
        let colon = self.roman.char_indices().any(|(i, c)| c == ':' && self.roman[i..].contains(|c: char| c.is_ascii_alphanumeric()));
        let saved = |t: &Token| keeps_inner_capital(&t.text) && self.my_words.find(&t.text).is_some();
        if self.code_before_token || colon || self.roman.contains(address) || tokens(self.roman.trim_end_matches(['-', '/'])).iter().any(|t| t.literal && t.end > head.len() && !saved(t)) {
            return None;
        }
        Some((shown.clone(), self.word_in(rest)?))
    }
    /// Text joined at a comma or the like whose last word stays as typed (ramro,iPhone): the
    /// earlier part as it was shown, then what was typed.
    fn joined_literal(&self) -> Option<String> {
        let (head, shown) = self.joined.iter().rfind(|(head, _)| head.ends_with([',', ';', '!', '?']))?;
        let rest = self.roman.strip_prefix(head.as_str()).filter(|rest| rest.starts_with(|c: char| c.is_ascii_alphanumeric()))?;
        let code = self.code_before_token || self.roman.contains(|c: char| ":@#\\`=+$^&<>{}_".contains(c));
        let across = tokens(&self.roman).iter().any(|t| t.literal && t.start < head.len() && t.end > head.len());
        // A number after a counted one takes Nepali digits with it, as in a document (5jana,10).
        let rest = if self.localized_digits && !rest.contains(|c: char| c.is_ascii_alphabetic()) {
            nepali_digits(&self.roman).chars().skip(head.len()).collect()
        } else {
            rest.to_string()
        };
        (!code && !across && shown != head).then(|| shown.clone() + &rest)
    }
    /// Notes the text so far before a letter starts another word in it, or a digit after a comma.
    fn join(&mut self, next: char) {
        let clause = self.roman.ends_with([',', ';', '!', '?']);
        let digit = next.is_ascii_digit() && clause && self.roman.contains(|c: char| c.is_ascii_alphabetic());
        if !(next.is_ascii_alphabetic() || digit) || self.tail != 0 || self.code_before_token {
            return;
        }
        let rest = &self.roman[self.joined.last().map_or(0, |(head, _)| head.len())..];
        let numeric = rest.bytes().all(|b| b.is_ascii_digit() || b".,-/".contains(&b)) && rest.ends_with(|c: char| c.is_ascii_digit());
        if !numeric {
            if !self.roman.ends_with([',', ';', '!', '?', '-', '/']) || !self.roman.contains(|c: char| c.is_ascii_alphanumeric()) {
                return;
            }
            // An address can go on after a question mark (neptype.co/ghar?timi).
            let before = self.roman.trim_end_matches(['!', '?']);
            if before.len() < self.roman.len() && tokens(before).last().is_some_and(|t| t.literal && t.end == before.len() && before[t.start..].contains(['.', '/'])) {
                return;
            }
            // Text a keyboard cannot read but a document can (ram(dai),) stays as typed to its end.
            let from = self.joined.iter().rfind(|(head, _)| head.ends_with([',', ';', '!', '?'])).map_or(0, |(head, _)| head.len());
            if self.joined_parts().is_none() && self.parts().is_none() && render(&self.roman[from..], self.mode, &HashMap::new()).text != self.roman[from..] {
                return;
            }
        }
        let shown = self.marked();
        self.joined.push((self.roman.clone(), shown));
        self.picked = None;
    }
    /// Puts the word picked before typing went on first, with the ending typed after it.
    fn keep_picked(&self, word: &str, alternatives: &mut Vec<String>) {
        let Some((roman, value)) = &self.picked else { return };
        let Some(added) = word.strip_prefix(roman.as_str()) else { return };
        let value = if added.is_empty() {
            value.clone()
        } else {
            let Some(ending) = crate::fallback::ending(&added.to_lowercase()).filter(|_| native(value)) else { return };
            format!("{value}{ending}")
        };
        alternatives.retain(|v| *v != value);
        alternatives.insert(0, value);
    }
    fn terminal(suffix: &str, word: &str) -> Option<usize> {
        if ABBREVIATIONS.contains(&word.to_lowercase().as_str()) {
            return None;
        }
        let chars: Vec<(usize, char)> = suffix.char_indices().collect();
        chars
            .iter()
            .enumerate()
            .find(|(i, (_, c))| {
                *c == '.'
                    && (*i == 0 || chars[*i - 1].1 != '.')
                    && chars[*i + 1..].iter().all(|(_, c)| ")]}'\"".contains(*c))
            })
            .map(|(_, v)| v.0)
    }
    pub fn candidates(&self) -> Vec<String> {
        if self.roman.is_empty() {
            return vec![];
        }
        if let std::borrow::Cow::Owned(localized) = self.composing_text() {
            return vec![localized, self.roman.clone()];
        }
        // A dotted short form typed whole (bi.sam.) is that short form.
        if !self.code_before_token {
            if let Some(short) = self.roman.strip_suffix('.').filter(|r| r.contains('.')).and_then(nepali_abbreviation) {
                return vec![format!("{short}."), self.roman.clone()];
            }
        }
        // A full stop typed on its own is the purnabiram, with the full stop next. Anything typed
        // after it (.., .5, .com) makes it part of a longer token, which stays as typed.
        if self.roman == "." && self.mode != 1 && !self.code_before_token {
            return vec!["।".into(), ".".into()];
        }
        let (shown, (prefix, word, suffix)) = match (self.joined_parts(), self.parts()) {
            (Some((shown, parts)), _) => (shown, parts),
            (None, Some(parts)) => (String::new(), parts),
            _ => return self.joined_literal().into_iter().chain([self.roman.clone()]).collect(),
        };
        let mut prefix = shown + &prefix;
        // A number before letters that do not count keeps 0-9: 5kg, not ५kg.
        if self.localized_digits && prefix.ends_with(|c: char| c.is_numeric()) && signals::counted(&word).is_none() {
            let digits = prefix.trim_end_matches(|c: char| c.is_numeric() || ".,-/".contains(c)).len();
            let number = prefix.split_off(digits);
            prefix.extend(number.chars().map(|c| if ('०'..='९').contains(&c) { char::from(b'0' + (c as u32 - 0x966) as u8) } else { c }));
        }
        let mut preceding = if prefix.is_empty() {
            self.context.clone()
        } else {
            vec![]
        };
        preceding.push(word.clone());
        let finished = sentence_mark(&suffix.encode_utf16().collect::<Vec<_>>()) == Some(true);
        // A number just before the word decides units (10 km) and counting words (5jana).
        let number = if self.after_number && prefix.is_empty() && signals::unit(&word) {
            "1 "
        } else if prefix.ends_with(|c: char| c.is_numeric()) {
            "1"
        } else {
            ""
        };
        let Some(choice) = context_after(&(number.to_string() + &preceding.join(" ")), self.mode, finished, self.capitals && prefix.is_empty()).pop() else {
            return vec![self.roman.clone()];
        };
        let mut alternatives = contextual_candidates(&choice, self.mode);
        self.keep_original(&word, &mut alternatives);
        self.order_learned(&word, &mut alternatives);
        let saved_first = self.my_words.place(&word, self.mode, self.original.is_some(), saved_spelling(&self.learned, &word), &mut alternatives);
        self.keep_picked(&word, &mut alternatives);
        let mut out = Vec::new();
        // A Nepali short form keeps its full stop and comes first (da. is डा.). What follows is
        // not typed yet, so nam. stays the everyday word नाम। with नं. as the next choice.
        let mut second = None;
        if self.mode != 1 && suffix.starts_with('.') && !suffix.starts_with("..") {
            if let Some(short) = nepali_abbreviation(&word) {
                let value = prefix.clone() + short + &suffix;
                let picked = self.picked.as_ref().is_some_and(|(roman, _)| *roman == word);
                if short == "नं" || picked || saved_first { second = Some(value) } else { out.push(value) }
            }
        }
        let mut full_stop = None;
        for (i, value) in alternatives.iter().enumerate() {
            let mut ending = suffix.clone();
            if !(value == &word && i != 0) && (self.sentence_has_nepali || native(value)) {
                if let Some(at) = Self::terminal(&ending, &word) {
                    ending.replace_range(at..at + 1, purnabiram_mark(self.purnabiram_space));
                    if i == 0 {
                        full_stop = Some(prefix.clone() + value + &suffix);
                    }
                }
            }
            out.push(prefix.clone() + value + &ending);
        }
        // Nepali also uses the full stop (in short forms such as डा.), so the word with its
        // full stop is the next choice after the word with the purnabiram.
        if let Some(choice) = full_stop {
            let at = (out.len().min(1 + out.iter().position(|o| o.ends_with('।')).unwrap_or(0))).min(out.len());
            out.insert(at, choice);
        }
        if let Some(choice) = second {
            out.insert(out.len().min(1), choice);
        }
        out.push(self.roman.clone());
        unique(out)
    }
    /// Replaces the learned words. Entries outside the limits are dropped.
    pub fn set_learned(&mut self, values: HashMap<String, String>) {
        self.learned = crate::learning::checked(values);
    }
    /// Puts the learned word for `word`, the letters being typed, first among its
    /// alternatives. A word taken up again from the text keeps its own spelling first.
    fn order_learned(&self, word: &str, values: &mut Vec<String>) {
        if self.original.is_some() {
            return;
        }
        if let Some(learned) = saved_spelling(&self.learned, word) {
            if let Some(index) = values.iter().position(|value| value == learned) {
                let value = values.remove(index);
                values.insert(0, value);
            }
        }
    }
    pub fn marked(&self) -> String {
        self.marked_from(&self.candidates())
    }
    pub(crate) fn suggestions(&self) -> (Vec<String>, String) {
        let candidates = self.candidates();
        let marked = self.marked_from(&candidates);
        (candidates, marked)
    }
    fn marked_from(&self, options: &[String]) -> String {
        options
            .get(self.selection.min(options.len().saturating_sub(1)))
            .cloned()
            .unwrap_or_default()
    }
    pub fn append(&mut self, text: &str) -> bool {
        if self.mode == 1 || text.is_empty() || !text.chars().all(|c| ('!'..='~').contains(&c)) {
            return false;
        }
        if self.selection != 0 && self.tail == 0 {
            if !self.joined.is_empty() && self.marked() == self.roman {
                // The letters as typed were chosen for all of it (ramro,timi; ramro,iPhone).
                self.picked = self.joined_parts().map(|(_, (_, word, _))| (word.clone(), word));
                self.joined.iter_mut().for_each(|(head, shown)| shown.clone_from(head));
            } else {
                self.picked = self.picked_word();
            }
        }
        for c in text.chars() {
            self.join(c);
            self.roman.insert(self.roman.len() - self.tail, c);
            self.selection = 0;
        }
        true
    }
    /// The word selected now, without the marks around it.
    fn picked_word(&self) -> Option<(String, String)> {
        let (head, (_, word, _)) = match self.joined_parts() {
            Some((shown, parts)) => (shown, parts),
            None => (String::new(), self.parts()?),
        };
        let marked = self.marked();
        let value = marked.strip_prefix(head.as_str())?.trim_start_matches(|c| signals::BEFORE.contains(c));
        let value = value.trim_end_matches(|c| c == '।' || c == '\u{a0}' || signals::AFTER.contains(c));
        (!value.is_empty()).then(|| (word, value.to_string()))
    }
    pub fn append_key(&mut self, text: &str, localize_digit: bool) -> bool {
        if !self.append(text) {
            return false;
        }
        if localize_digit && self.mode != 1 && text.len() == 1 && text.as_bytes()[0].is_ascii_digit() {
            self.localized_digits = true;
        }
        true
    }

    pub fn backspace(&mut self) -> bool {
        if self.roman.is_empty() {
            return false;
        }
        let caret = self.roman.len() - self.tail;
        let Some((last, _)) = self.roman[..caret].grapheme_indices(true).next_back() else {
            return false;
        };
        self.roman.replace_range(last..caret, "");
        if !self.roman.bytes().any(|b| b.is_ascii_digit()) {
            self.localized_digits = false;
        }
        let length = self.roman.len();
        self.joined.retain(|(head, _)| head.len() < length);
        if self.picked.as_ref().is_some_and(|(roman, _)| !self.roman.contains(roman.as_str())) {
            self.picked = None;
        }
        self.selection = 0;
        true
    }
    pub fn cycle(&mut self, delta: i64) {
        let n = self.candidates().len();
        if n > 0 {
            self.selection =
                (self.selection as i64 + delta.rem_euclid(n as i64)).rem_euclid(n as i64) as usize;
        }
    }
    pub fn select(&mut self, value: &str) -> bool {
        if let Some(i) = self.candidates().iter().position(|s| s == value) {
            self.selection = i;
            true
        } else {
            false
        }
    }
    /// Accepts a whole word offered by `completions` for the letters typed so far, and leaves
    /// the sentence as `commit` does after a chosen word. Anything else changes nothing.
    pub fn complete(&mut self, value: &str) -> bool {
        if self.tail != 0
            || self.original.is_some()
            || self.code_before_token
            || !crate::completions::completions(&self.roman, self.mode).iter().any(|w| w == value)
        {
            return false;
        }
        // The context holds Roman words, and unfinished letters can read as another word or
        // as English, so the whole word goes in as people would type it (namas: namaste).
        let roman = crate::resume::spelling(value, "", "").map_or_else(|| self.roman.clone(), |(roman, _)| roman);
        self.capitals = false;
        self.context.push(roman);
        if self.context.len() > 4 {
            self.context.remove(0);
        }
        self.sentence_has_nepali = true;
        self.localized_digits = false;
        self.after_number = false;
        self.picked = None;
        self.joined.clear();
        self.roman.clear();
        self.selection = 0;
        true
    }
    pub fn reset(&mut self) {
        self.roman.clear();
        self.tail = 0;
        self.original = None;
        self.context.clear();
        self.capitals = false;
        self.selection = 0;
        self.code_before_token = false;
        self.sentence_has_nepali = false;
        self.localized_digits = false;
        self.after_number = false;
        self.picked = None;
        self.joined.clear();
    }
    /// Whether `word`, written as `text`, leaves a Nepali sentence typed with Caps Lock. Nepali
    /// picked for a word in capitals makes it one, so the rest of a name follows (अनुप ढकाल).
    fn in_capitals(&self, word: &str, text: &str) -> bool {
        if signals::all_capitals(word) && native(text) {
            return true;
        }
        let text = self.context.iter().map(String::as_str).chain([word]).collect::<Vec<_>>().join(" ");
        signals::caps_lock(&tokens(&text), &text.encode_utf16().collect::<Vec<_>>(), self.capitals).1
    }
    pub fn commit(&mut self, keep_context: bool, keep_literal_state: bool) -> Option<String> {
        if self.roman.is_empty() {
            return None;
        }
        let result = self.marked();
        let code = self.inside_code();
        let number = self.roman.ends_with(|c: char| c.is_ascii_digit()) && self.roman.bytes().all(|b| b.is_ascii_digit() || b".,".contains(&b));
        let parts = match self.joined_parts() {
            Some((shown, (prefix, word, suffix))) => Some((shown + &prefix, word, suffix)),
            None => self.parts(),
        };
        if let Some((prefix, word, suffix)) = parts.filter(|_| keep_context) {
            if !prefix.is_empty() {
                self.context.clear();
                self.capitals = false;
            }
            self.capitals = suffix.is_empty() && self.in_capitals(&word, &result);
            if suffix.is_empty() {
                self.context.push(word.clone());
                if self.context.len() > 4 {
                    self.context.remove(0);
                }
            } else {
                self.context.clear();
            }
            let terminal = suffix.contains('!')
                || suffix.contains('?')
                || (Self::terminal(&suffix, &word).is_some() && !result.ends_with('.'));
            self.sentence_has_nepali = !terminal && (self.sentence_has_nepali || native(&result));
        } else {
            self.context.clear();
            self.capitals = false;
            self.sentence_has_nepali = false;
        }
        self.roman.clear();
        self.tail = 0;
        self.original = None;
        self.selection = 0;
        self.code_before_token = keep_literal_state && code;
        self.localized_digits = false;
        self.after_number = keep_context && number;
        self.picked = None;
        self.joined.clear();
        Some(result)
    }
    /// Keeps the context after a swipe wrote `text` for the letters `roman`, as `commit` does for
    /// a typed word. Nothing is converted. False, with nothing changed, while a word is typed.
    pub fn swiped(&mut self, text: &str, roman: &str) -> bool {
        if !self.roman.is_empty() || text.is_empty() {
            return false;
        }
        if !self.code_before_token && self.word_in(roman).is_some_and(|(_, word, _)| word == roman) {
            self.capitals = self.in_capitals(roman, text);
            self.context.push(roman.to_string());
            if self.context.len() > 4 {
                self.context.remove(0);
            }
            self.sentence_has_nepali |= native(text);
        } else {
            self.context.clear();
            self.capitals = false;
            self.sentence_has_nepali = false;
        }
        self.after_number = false;
        true
    }
    pub fn cancel(&mut self) -> Option<String> {
        if self.roman.is_empty() {
            return None;
        }
        let result = self.roman.clone();
        self.reset();
        Some(result)
    }
}
