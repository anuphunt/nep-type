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
pub fn tokens(source: &str) -> Vec<Token> {
    static RE: OnceLock<Regex> = OnceLock::new();
    let re=RE.get_or_init(||Regex::new(r#"(?s:```(?:.*?```|.*\z))|(?i:https?://[^\s]+|www\.[^\s]+|[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,})|(?m:`[^`\n]*(?:`|$))|(?:[A-Za-z0-9._~\-]+/)+[A-Za-z0-9._~\-]+|[A-Za-z_][A-Za-z0-9_]*(?:\.[A-Za-z_][A-Za-z0-9_]*)+|(?:[A-Za-z_][A-Za-z0-9_]*[0-9_][A-Za-z0-9_]*|[0-9]+[A-Za-z_][A-Za-z0-9_]*)|[a-z]+[A-Z][A-Za-z]*|[A-Za-z]+(?:['’_-][A-Za-z]+)+|[A-Za-z]+"#).unwrap());
    let mut byte = 0;
    let mut offset = 0;
    re.find_iter(source)
        .map(|m| {
            offset += units(&source[byte..m.start()]);
            let start = offset;
            let text = m.as_str();
            offset += units(text);
            byte = m.end();
            let mixed = text.chars().next().is_some_and(|c| c.is_lowercase())
                && text.chars().skip(1).any(|c| c.is_uppercase());
            Token {
                text: text.into(),
                start,
                end: offset,
                literal: mixed
                    || text.contains("://")
                    || text.to_lowercase().starts_with("www.")
                    || text
                        .chars()
                        .any(|c| "@`'’-_./".contains(c) || c.is_numeric()),
            }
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
const VOWEL_STEM_ENDINGS: [&str; 12] = ["नु", "ने", "न", "एको", "एका", "एर", "ए", "यो", "इन्छ", "उँछ", "उँदै", "उने"];
const CONSONANT_STEM_ENDINGS: [&str; 10] = ["्नु", "्ने", "्न", "ेको", "ेका", "ेर", "े", "्यो", "्छ", "्दै"];
/// How often the verb behind a stem appears, counting its common forms.
const VERB_EVIDENCE: u32 = 10;

/// The verb whose dictionary form is typed `stem` + nu or `stem` + unu, if Nepali text uses
/// it: its Devanagari stem and whether that stem ends in a consonant (गर्नु → गर, true;
/// जानु → जा, false). The stem must look like one (it has a vowel: chuli and mula are not
/// verbs), and the verb must show up in the trusted list with at least two of its common
/// endings, so बिजुली and other look-alikes are left alone.
fn verb_stem(stem: &str) -> Option<(String, bool)> {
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
    let (verb, consonant) = verb_stem(stem)?;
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
            if let Some((verb, false)) = verb_stem(stem) {
                return Some(format!("{verb}{written}"));
            }
        }
    }
    // na + a consonant stem + a: nabola → न + बोल (बोल्नु).
    let stem = key.strip_prefix("na")?.strip_suffix('a')?;
    if stem.ends_with(['a', 'e', 'i', 'o', 'u']) {
        return None;
    }
    match verb_stem(stem)? {
        (verb, true) => Some(format!("न{verb}")),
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
    if input.is_empty() {
        return vec![];
    }
    let d = Dictionaries::shared();
    let key = input.to_lowercase();
    // Established common spellings and individually reviewed aliases precede
    // generated intentional spellings. Typo suggestions remain separate.
    let reviewed = d.lexicon.get(&key).cloned().unwrap_or_default();
    let generated = d.intentional(&key);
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
        // A future verb also stays first (paula is पाउँला, not the name Paula).
        let keep_nepali = !reviewed.is_empty()
            || promoted.as_ref().is_some_and(|p| future_form(&key).is_some_and(|f| &f == p))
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
    if let Some(form) = future_form(key) {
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
    let result = first.clone().and_then(|first| fallback::nasalised(key, &first).or_else(|| fallback::glide_dropped(&first))).or(chosen);
    // A verb form or an ae ending typed the chat way replaces a word Nepali text does not
    // use (khayena: खयेन → खाएन); a common word stays first (gayena is गएन).
    let current = result.clone().or(first);
    let rare = current.as_ref().is_none_or(|c| d.frequency(c) < fallback::WEIGHTS.min_count);
    let result = verb_form(key).filter(|_| rare).or_else(|| ae_form(key, current.as_deref())).or(result);
    let mut cache = cache.lock().unwrap();
    if cache.len() >= 4096 {
        cache.clear();
    }
    cache.insert(key.to_string(), result.clone());
    result
}
fn promoted_word(key: &str) -> Option<String> {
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
        return joined.or_else(|| if english_spelling(key).is_some() { None } else { fallback::overrules(key, &current) });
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
pub fn candidates(input: &str) -> Vec<String> {
    unique(listed(input).iter().map(|w| eyelash(w)))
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
    if c.contains(&choice.preferred) {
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
pub fn context(source: &str, mode: u8) -> Vec<Choice> {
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
            let curated = d.lexicon.get(&key);
            let common = d.common.contains(&key);
            let known = common || d.known(&key);
            let a = d.intentional(&key);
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
                n: if curated.is_some() {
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
            } else if d.common.contains(&key) {
                Choice {
                    token: w.clone(),
                    preferred: w.text.clone(),
                    uncertain: true,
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
            c
        })
        .collect();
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
        // "ma" is म (I) at the start of a clause and मा (in) after a noun.
        for i in 0..words.len() {
            if lower[i] == "ma" && !words[i].literal {
                let previous = before(i).map(|w| (w, choices[i - 1].preferred.as_str()));
                let value = if locative(previous) { "मा" } else { "म" };
                set(&mut choices[i], value);
            }
        }
        // "pani" is पनि (also) unless a neighbour says it means water.
        for i in 0..words.len() {
            if lower[i] == "pani" && !words[i].literal {
                let subject = before(i).is_some_and(|w| SUBJECTS.contains(&w))
                    && (lower[i - 1] != "ma" || choices[i - 1].preferred == "म");
                let source = i >= 2
                    && ["ko", "ma", "bata"].contains(&lower[i - 1].as_str())
                    && contiguous(i - 2, i - 1)
                    && contiguous(i - 1, i)
                    && WATER_SOURCES.contains(&lower[i - 2].as_str());
                let water = source
                    || before(i).is_some_and(|w| WATER_BEFORE.contains(&w))
                    || after(i).is_some_and(|w| WATER_AFTER.contains(&w) || w.starts_with("piu") || w.starts_with("piy"));
                set(&mut choices[i], if water && !subject { "पानी" } else { "पनि" });
            }
        }
        // "satta" after a word ending in को is सट्टा (instead of), not सत्ता (power).
        for i in 0..words.len() {
            if lower[i] == "satta" && !words[i].literal && i > 0 && contiguous(i - 1, i) && choices[i - 1].preferred.ends_with("को") {
                set(&mut choices[i], "सट्टा");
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
            Other,
        }
        let gap = |i: usize| if i + 1 < words.len() { &text[words[i].end..words[i + 1].start] } else { &text[words[i].end..] };
        let ends_sentence = |i: usize| gap(i).iter().any(|u| [46, 63, 33, 10, 0x964].contains(u));
        let ends_clause =
            |i: usize| i + 1 >= words.len() || gap(i).iter().any(|u| *u != 32 && *u != 9) || CLAUSE_JOINERS.contains(&lower[i + 1].as_str());
        // A form is known when a list has it, with its chandrabindu or the older anusvara.
        let known = |w: &str| {
            let older = w.strip_suffix('ँ').map(|stem| format!("{stem}ं"));
            d.spelled(w) || d.frequency(w) > 0 || older.is_some_and(|o| d.spelled(&o) || d.frequency(&o) > 0)
        };
        let mut subject = Subject::Unknown;
        for i in 0..words.len() {
            if i > 0 && ends_sentence(i - 1) {
                subject = Subject::Unknown;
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
                let with_another = after(i) == Some("ra") || (before(i) == Some("ra") && subject != Subject::I);
                if with_another {
                    subject = Subject::We;
                } else if !marked {
                    subject = if subject == Subject::We { Subject::We } else { Subject::I };
                }
                continue;
            }
            if ["hami", "haami", "hamile", "haamile", "hamiharu", "hamiharule"].contains(&roman) {
                if !marked {
                    subject = Subject::We;
                }
                continue;
            }
            if OTHER_SUBJECTS.contains(&roman) {
                if !marked {
                    subject = Subject::Other;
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
                if subject == Subject::Unknown && !marked {
                    subject = Subject::Other;
                }
                continue;
            }
            if roman.len() < 3 || written.chars().count() < 2 {
                continue;
            }
            let nasal = written.ends_with("एँ") || written.ends_with("ेँ");
            let participle = after(i).is_some_and(|w| AFTER_PARTICIPLE.contains(&w));
            let agreed = if nasal && (participle || matches!(subject, Subject::Other | Subject::We)) {
                Some(written.trim_end_matches('ँ').to_string())
            } else if subject == Subject::I
                && !participle
                && roman.ends_with('e')
                && !NOT_VERBS.contains(&roman)
                && (written.ends_with('ए') || written.ends_with('े'))
                && !written.ends_with("ने")
                && ends_clause(i)
            {
                Some(format!("{written}ँ"))
            } else if subject == Subject::I && roman.ends_with("en") && written.ends_with("ेन") && ends_clause(i) {
                // "maile garen" is गरेँ (I did); "didn't" is typed garina.
                Some(format!("{}ँ", written.trim_end_matches('न')))
            } else if subject == Subject::We && (written.ends_with("यौ") || written.ends_with("छौ")) {
                Some(format!("{written}ँ"))
            } else {
                None
            };
            // The new form must be a word a list has, a regular यौँ or छौँ ending, or the
            // first-person form of a past verb Nepali text uses (चढे gives चढेँ; गर्ने is no past).
            let past_verb = written.ends_with('े') && !written.ends_with("ने") && d.frequency(&written) >= fallback::WEIGHTS.min_count;
            if let Some(form) = agreed.filter(|form| known(form) || form.ends_with("यौँ") || form.ends_with("छौँ") || (past_verb && form.ends_with("ेँ"))) {
                choices[i].preferred = form;
                choices[i].uncertain = true;
            }
        }
    }
    for choice in choices.iter_mut().filter(|c| !c.token.literal && native(&c.preferred)) {
        choice.preferred = eyelash(&choice.preferred);
    }
    choices
}
/// Words that join two clauses: a verb before one ends its clause.
const CLAUSE_JOINERS: [&str; 10] = ["ra", "ani", "tara", "ki", "ta", "tyasaile", "kinaki", "kinabhane", "tesaile", "tyaspachhi"];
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
/// After a past form these make it a participle, which has no chandrabindu (गए पनि, खाए पछि).
const AFTER_PARTICIPLE: [&str; 9] = ["pachhi", "pachi", "pani", "bhane", "samma", "dekhi", "jasto", "jhai", "pachhiko"];
/// Words ending in e that are not past verbs.
const NOT_VERBS: [&str; 9] = ["bhane", "pahile", "ahile", "aile", "kahile", "jahile", "tyahile", "sabaile", "kasaile"];
/// Words after which "ma" starts a clause, so it is म rather than मा.
const CLAUSE_OPENERS: [&str; 25] = [
    "ra", "ani", "tara", "ki", "ta", "ni", "la", "hai", "ke", "kina", "aba", "ahile", "aile",
    "aaja", "aja", "bholi", "hijo", "pheri", "feri", "sadhai", "jaba", "yadi", "bhane", "ho",
    "hoina",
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
/// Where water comes from: "khola ko pani", "dhara ma pani" mean its water.
const WATER_SOURCES: [&str; 8] = ["dhara", "khola", "nadi", "kuwa", "inar", "pokhari", "tanki", "akash"];
/// Words that come after पानी: rain falling, drinking, boiling, postpositions.
const WATER_AFTER: [&str; 41] = [
    "paryo", "parcha", "parchha", "pardai", "parne", "pareko", "parera", "parda", "parena",
    "pardaina", "khanu", "khanchu", "khanus", "khau", "khayo", "piu", "piunu", "piune", "piyo",
    "piunus", "chahiyo", "chaiyo", "chahincha", "ma", "ko", "le", "umalnu", "umaleko", "umalera",
    "sukyo", "bharnu", "parnu", "parla", "halne", "halnu", "haleko", "chuhincha", "chuhinchha", "aayena", "dhamilo",
    "bagcha",
];
pub fn active(source: &str, caret: usize) -> Option<Token> {
    tokens(source)
        .into_iter()
        .find(|w| !w.literal && caret >= w.start && caret <= w.end)
}
const ABBREVIATIONS: [&str; 10] = [
    "mr", "mrs", "ms", "dr", "prof", "sr", "jr", "st", "vs", "etc",
];
pub fn render(source: &str, mode: u8, overrides: &HashMap<usize, String>) -> Rendered {
    render_with_spellings(source, mode, overrides, &HashMap::new())
}
fn render_with_spellings(
    source: &str,
    mode: u8,
    overrides: &HashMap<usize, String>,
    spellings: &HashMap<usize, String>,
) -> Rendered {
    let mut choices = context(source, mode);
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
                                || ABBREVIATIONS.contains(&w.text.to_lowercase().as_str()))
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
    for at in stops {
        text[at] = 0x964;
    }
    let mut out = Vec::new();
    let mut words = Vec::new();
    let mut at = 0;
    for c in choices {
        let w = c.token;
        out.extend_from_slice(&text[at..w.start]);
        let value = if mode == 1 || w.literal {
            w.text.clone()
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
    out.extend_from_slice(&text[at..]);
    Rendered {
        text: String::from_utf16(&out).unwrap(),
        words,
    }
}

#[derive(Clone, Debug, Serialize, Deserialize, PartialEq, Eq, Default)]
pub struct Snapshot {
    pub source: String,
    pub mode: u8,
    pub overrides: HashMap<usize, String>,
    #[serde(default, skip_serializing_if = "HashMap::is_empty")]
    applied_spellings: HashMap<usize, String>,
}
fn saved_spelling<'a>(spellings: &'a HashMap<String, String>, roman: &'a str) -> Option<&'a str> {
    let key = roman.to_ascii_lowercase();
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
}
impl Composer {
    pub fn set_preferences(&mut self, values: HashMap<String, String>) {
        self.preferred_spellings = values
            .into_iter()
            .filter(|(roman, value)| {
                !roman.is_empty()
                    && roman.len() <= 64
                    && roman.bytes().all(|c| c.is_ascii_alphabetic())
                    && value.len() <= 1024
                    && (roman.eq_ignore_ascii_case(value) || candidates(roman).contains(value))
            })
            .take(256)
            .map(|(roman, value)| {
                let key = roman.to_ascii_lowercase();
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
        render_with_spellings(
            &self.current.source,
            self.current.mode,
            &self.current.overrides,
            &self.current.applied_spellings,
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
    fn checkpoint(&mut self) {
        self.past.push(self.current.clone());
        if self.past.len() > 200 {
            self.past.remove(0);
        }
        self.future.clear();
    }
    pub fn set_source(&mut self, value: String) {
        if self.current.source == value {
            return;
        }
        self.checkpoint();
        self.current.applied_spellings = self.spellings_after_edit(&value);
        self.current.overrides =
            retain_choices(&self.current.source, &value, &self.current.overrides);
        self.current.source = value;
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
    pub fn set_mode(&mut self, mode: u8) {
        if self.current.mode != mode {
            self.checkpoint();
            self.current.mode = mode;
        }
    }
    pub fn choose(&mut self, token: &Token, value: String) {
        if self.current.mode == 1
            || token.literal
            || !tokens(&self.current.source).contains(token)
            || !candidates(&token.text).contains(&value)
            || self.current.overrides.get(&token.start) == Some(&value)
        {
            return;
        }
        self.checkpoint();
        self.current.overrides.insert(token.start, value);
    }
    pub fn undo(&mut self) {
        if let Some(state) = self.past.pop() {
            self.future.push(self.current.clone());
            self.current = state;
        }
    }
    pub fn redo(&mut self) {
        if let Some(state) = self.future.pop() {
            self.past.push(self.current.clone());
            self.current = state;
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
    let aw = tokens(old);
    let bw = tokens(new);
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
}
impl Session {
    fn parts(&self) -> Option<(String, String, String)> {
        if self.code_before_token || self.roman.contains(':') {
            return None;
        }
        static RE: OnceLock<Regex> = OnceLock::new();
        let re =
            RE.get_or_init(|| Regex::new(r#"^([("'\[]*)([A-Za-z]+)([.,!?;:)'\]]*)$"#).unwrap());
        let c = re.captures(&self.roman)?;
        let word = &c[2];
        if word.chars().next().is_some_and(|c| c.is_lowercase())
            && word.chars().skip(1).any(|c| c.is_uppercase())
        {
            return None;
        }
        Some((c[1].into(), word.into(), c[3].into()))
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
        let Some((prefix, word, suffix)) = self.parts() else {
            return vec![self.roman.clone()];
        };
        let mut preceding = if prefix.is_empty() {
            self.context.clone()
        } else {
            vec![]
        };
        preceding.push(word.clone());
        let Some(choice) = context(&preceding.join(" "), self.mode).pop() else {
            return vec![self.roman.clone()];
        };
        let alternatives = contextual_candidates(&choice, self.mode);
        let mut out = Vec::new();
        for (i, value) in alternatives.iter().enumerate() {
            let mut ending = suffix.clone();
            if !(value == &word && i != 0) && (self.sentence_has_nepali || native(value)) {
                if let Some(at) = Self::terminal(&ending, &word) {
                    ending.replace_range(at..at + 1, "।");
                }
            }
            out.push(prefix.clone() + value + &ending);
        }
        out.push(self.roman.clone());
        unique(out)
    }
    pub fn marked(&self) -> String {
        let options = self.candidates();
        options
            .get(self.selection.min(options.len().saturating_sub(1)))
            .cloned()
            .unwrap_or_default()
    }
    pub fn append(&mut self, text: &str) -> bool {
        if self.mode == 1 || text.is_empty() || !text.chars().all(|c| ('!'..='~').contains(&c)) {
            return false;
        }
        self.roman.push_str(text);
        self.selection = 0;
        true
    }
    pub fn backspace(&mut self) -> bool {
        if self.roman.is_empty() {
            return false;
        }
        let last = self.roman.grapheme_indices(true).next_back().unwrap().0;
        self.roman.truncate(last);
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
    pub fn reset(&mut self) {
        self.roman.clear();
        self.context.clear();
        self.selection = 0;
        self.code_before_token = false;
        self.sentence_has_nepali = false;
    }
    pub fn commit(&mut self, keep_context: bool, keep_literal_state: bool) -> Option<String> {
        if self.roman.is_empty() {
            return None;
        }
        let result = self.marked();
        let code = self.roman.chars().fold(self.code_before_token, |state, c| {
            if c == '`' {
                !state
            } else {
                state
            }
        });
        if let Some((prefix, word, suffix)) = self.parts().filter(|_| keep_context) {
            if !prefix.is_empty() {
                self.context.clear();
            }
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
                || Self::terminal(&suffix, &word).is_some();
            self.sentence_has_nepali = !terminal && (self.sentence_has_nepali || native(&result));
        } else {
            self.context.clear();
            self.sentence_has_nepali = false;
        }
        self.roman.clear();
        self.selection = 0;
        self.code_before_token = keep_literal_state && code;
        Some(result)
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
