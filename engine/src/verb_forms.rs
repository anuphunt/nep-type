//! The other verb forms one Roman spelling can stand for. People rarely type a nasal vowel or
//! a final half न, so jaula is जाउँला (I will go), जाऔँला (we) or जाऔला (you), and garina is
//! गरिनँ (I did not) or गरिन् (she did). Each form is built from the verb itself.
use crate::{core, dictionary::Dictionaries, fallback};

/// How a verb's dictionary form is written: गर्नु, जानु, or आउनु with its extra उ.
#[derive(Clone, Copy, PartialEq)]
enum Kind {
    Consonant,
    Vowel,
    VowelU,
}
use Kind::*;

/// Typed endings that stand for several forms, with what each kind of verb writes for them.
/// `open` endings need a stem in आ: the typed a belongs to it (jau is जा + ऊ).
struct Ending {
    typed: &'static str,
    open: bool,
    past: bool,
    kinds: &'static [Kind],
    forms: &'static [&'static str],
}
const fn ending(typed: &'static str, open: bool, past: bool, kinds: &'static [Kind], forms: &'static [&'static str]) -> Ending {
    Ending { typed, open, past, kinds, forms }
}
const ANY_VOWEL: &[Kind] = &[Vowel, VowelU];
const ENDINGS: &[Ending] = &[
    // I will, we will, you will.
    ending("ula", true, false, ANY_VOWEL, &["उँला", "औँला", "औला"]),
    ending("unla", true, false, ANY_VOWEL, &["उँला", "औँला"]),
    // Do it, let us, let me.
    ending("au", false, false, &[Consonant], &["ौँ", "ौ"]),
    ending("aun", false, false, &[Consonant], &["ौँ"]),
    ending("u", true, false, ANY_VOWEL, &["ऊ", "औँ", "उँ"]),
    // To do (आउन), let us, let me, let them.
    ending("un", true, false, &[VowelU], &["उन", "ऊन्", "औँ", "उँ"]),
    ending("un", true, false, &[Vowel], &["औँ", "उँ", "ऊन्"]),
    // They or you did, I did.
    ending("e", false, true, &[Consonant], &["े", "ेँ"]),
    ending("e", false, true, ANY_VOWEL, &["ए", "एँ"]),
    ending("ye", false, true, ANY_VOWEL, &["ए", "एँ"]),
    // I did not, she did.
    ending("ina", false, true, &[Consonant], &["िनँ", "िन्"]),
    ending("ina", false, true, ANY_VOWEL, &["इनँ", "इन्"]),
    ending("yina", false, true, ANY_VOWEL, &["इनँ", "इन्"]),
    // I do not.
    ending("dina", false, false, &[Consonant], &["्दिन", "्दिनँ"]),
    ending("dina", false, false, &[Vowel], &["ँदिन", "ँदिनँ"]),
    ending("ndina", false, false, &[Vowel], &["ँदिन", "ँदिनँ"]),
    ending("udina", false, false, &[VowelU], &["उँदिन", "उँदिनँ"]),
    ending("undina", false, false, &[VowelU], &["उँदिन", "उँदिनँ"]),
];
/// At most this many forms go to the front, so other words stay within reach.
const MOST: usize = 4;
/// A word used this often keeps its place before readings Nepali text does not use.
const COMMON: u32 = 20;

/// The verbs whose stem is typed `typed`, the most common first. A verb needs the same
/// evidence as in `core::future_form`: several of its forms are in the trusted list.
fn verbs(typed: &str, past: bool) -> Vec<(u32, String, Kind)> {
    let d = Dictionaries::shared();
    let mut found: Vec<(u32, String, Kind)> = Vec::new();
    // `irregular`: a past stem, which has none of the forms that show the verb's own stem.
    let mut add = |stem: &str, kind: Kind, irregular: bool| {
        let count = |endings: &[&str]| endings.iter().map(|e| d.frequency(&format!("{stem}{e}"))).collect::<Vec<u32>>();
        let counts = count(if kind == Consonant { &core::CONSONANT_STEM_ENDINGS } else { &core::VOWEL_STEM_ENDINGS });
        let evidence = counts.iter().sum();
        // The forms two such verbs would share (पाएको) belong to the one whose own forms are
        // common: जाने shows a verb जानु, not जाउनु, and पाउने shows पाउनु, not पानु.
        let (plain, with_u): (u32, u32) = (counts[..3].iter().sum(), count(&["उनु", "उने", "उन"]).iter().sum());
        let own = match kind {
            Consonant => true,
            Vowel => irregular || plain > with_u,
            VowelU => with_u > plain,
        };
        // जानु and हुनु take another stem in the past (गयो, भयो), so no जायो is seen.
        let has_past = !past || d.frequency(&format!("{stem}{}", if kind == Consonant { "्यो" } else { "यो" })) > 0;
        // The passive गरिनु (to be done) has no form for I or let us.
        let passive = kind == Vowel && stem.ends_with('ि') && stem.chars().count() > 2;
        if own && has_past && !passive && counts.iter().filter(|n| **n > 0).count() >= 2 && evidence >= core::VERB_EVIDENCE && !found.iter().any(|f| f.1 == stem) {
            found.push((evidence, stem.to_string(), kind));
        }
    };
    // The past forms of जानु and हुनु (गए, भए, थिए) have stems of their own.
    if let Some((_, stem)) = [("ga", "ग"), ("bha", "भ"), ("thi", "थि")].iter().find(|(t, _)| past && *t == typed) {
        add(stem, Vowel, true);
    }
    for stem in core::unique([typed.to_string(), typed.replace("aa", "a")]) {
        // आउनु is typed with a u of its own after the stem; गर्नु and जानु are not.
        for with_u in [false, true] {
            let infinitive = format!("{stem}{}", if with_u { "unu" } else { "nu" });
            let spellings = d.lexicon.get(&infinitive).cloned().unwrap_or_default().into_iter().chain(d.intentional(&infinitive));
            // A long aa that was typed is not a short one (khaandina is not खन्दिन).
            for spelling in spellings.filter(|s| stem == typed || s.contains(['ा', 'आ'])) {
                if with_u {
                    if let Some(verb) = spelling.strip_suffix("उनु") {
                        add(verb, VowelU, false);
                    }
                } else if let Some(verb) = spelling.strip_suffix("्नु") {
                    add(verb, Consonant, false);
                } else if let Some(verb) = spelling.strip_suffix("नु").filter(|v| v.ends_with(|c| ('\u{093e}'..='\u{094c}').contains(&c))) {
                    add(verb, Vowel, false);
                }
            }
        }
    }
    found.sort_by(|a, b| b.0.cmp(&a.0));
    found
}

/// Every form `key` can stand for, the verb whose forms are in use and the most common one
/// first; empty when the key is no such verb.
pub fn forms(key: &str) -> Vec<String> {
    if key.len() < 3 || !key.bytes().all(|b| b.is_ascii_lowercase()) {
        return vec![];
    }
    let d = Dictionaries::shared();
    let mut out: Vec<((bool, u32), Vec<String>)> = Vec::new();
    for e in ENDINGS {
        let Some(stem) = key.strip_suffix(e.typed).filter(|s| s.contains(['a', 'e', 'i', 'o', 'u'])) else { continue };
        // gaina is गइनँ (did not go) far more often than गाइनँ (did not sing), and chhau, chhaun
        // and chhaina are छौ, छौँ and छैन, not forms of छाउनु (to thatch).
        let to_be = ["cha", "chha"].contains(&stem) && !e.typed.ends_with('e');
        if (e.open && !stem.ends_with('a')) || (e.typed.ends_with("ina") && e.past && stem == "ga") || to_be {
            continue;
        }
        for (evidence, verb, kind) in verbs(stem, e.past) {
            if e.kinds.contains(&kind) && (!e.open || verb.ends_with(['ा', 'आ'])) {
                let built: Vec<String> = e.forms.iter().map(|form| format!("{verb}{form}")).collect();
                // banau is बनाऊ (make), which Nepali text uses, before बनौँ (let us become).
                let used = built.iter().any(|w| d.frequency(w) >= fallback::WEIGHTS.min_count);
                out.push(((used, evidence), built));
            }
        }
    }
    out.sort_by(|a, b| b.0.cmp(&a.0));
    // garau is गरौँ and गरौ; of the second verb, गराउनु, only the request गराऊ is likely.
    let requests = key.ends_with("au");
    let forms = out.into_iter().enumerate().flat_map(|(i, (_, built))| {
        let most = if requests && i > 0 { 1 } else { built.len() };
        built.into_iter().take(most)
    });
    let mut forms = core::unique(forms.filter(|w| !crate::dictionary::non_nepali(w)));
    // sunaun is सुनाउन and सुनौँ, two verbs: the second one is not left behind every rare
    // form of the first, where `offer` would cut it off. With it, सुनाऔँ is the least likely.
    if let Some(at) = let_us(key, &forms) {
        if at > 1 {
            let form = forms.remove(at);
            forms.insert(1, form);
        }
        let (last, mut kept): (Vec<String>, Vec<String>) = forms.into_iter().partition(|f| f.ends_with("ाऔँ"));
        kept.extend(last);
        forms = kept;
    }
    forms
}

/// Where `forms` holds the "let us" form of a verb like बस्नु that -aun is short for (basaun
/// is बसौँ). A long aa typed out belongs to the other verb (garaaun is गराउन).
fn let_us(key: &str, forms: &[String]) -> Option<usize> {
    if !key.ends_with("aun") || key.ends_with("aaun") {
        return None;
    }
    forms.iter().position(|f| f.ends_with("ौँ"))
}

/// How many times as common as the verb in -ाउनु the verb of "let us" must be.
const LET_US_RATIO: u32 = 2;
/// Verbs of what happens to a thing or an animal, so -aun is the verb in -ाउनु: "hami kharcha ghataun" is
/// घटाऔँ (let us cut), not घटौँ (let us shrink).
const OF_THINGS: [&str; 15] =
    ["मिल", "घट", "डुब", "फुट", "टुट", "खस", "ढल", "दुख", "चर", "उड", "पच", "पाक", "घुल", "चुक", "पर"];
/// Verbs whose -aun is as often one as the other: "aba aghi badhaun" is बढौँ and "aba talab
/// badhaun" बढाऔँ. The sentence does not decide these.
const BOTH_WAYS: [&str; 4] = ["बढ", "चल", "उठ", "पुग"];

fn consonants(word: &str) -> String {
    word.replace('ा', "")
}

/// How common the verb is whose "let us" form `written`, typed `key`, is (बसौँ). None for other
/// words of that shape (सातौँ, काठमाडौँ).
fn let_us_verb(key: &str, written: &str) -> Option<u32> {
    let stem = written.strip_suffix("ौँ")?;
    verbs(key.strip_suffix("aun")?, false).into_iter().find(|v| v.1 == stem && v.2 == Consonant).map(|v| v.0)
}

/// The "let us" form among `options` for a key in -aun now written `written`: गरौँ for गराउन
/// when that verb is clearly the more common one, otherwise बनाऔँ for बनाउन. The same
/// consonants go first: charaun is चराउन, a form of चर्नु or चराउनु before छर्नु.
pub fn let_us_for(key: &str, written: &str, options: &[String]) -> Option<String> {
    // आउन, पाउन and a long aa typed out (garaaun) are left alone.
    if !key.strip_suffix("aun")?.contains(['e', 'i', 'o', 'u', 'a']) || key.ends_with("aaun") {
        return None;
    }
    let verb = consonants(["ाउन", "ाउँ", "ाऊन्"].iter().find_map(|e| written.strip_suffix(e))?);
    if BOTH_WAYS.contains(&verb.as_str()) {
        return None;
    }
    let same = |stem: &str| consonants(stem) == verb;
    let long: Vec<_> = verbs(key.strip_suffix("un")?, false).into_iter().filter(|v| v.2 == VowelU).collect();
    let common = long.iter().find(|v| same(&v.1)).or(long.first()).map_or(0, |v| v.0);
    let found: Vec<(&str, u32)> = options.iter().filter_map(|w| Some((w.strip_suffix("ौँ")?, let_us_verb(key, w)?))).collect();
    // Other consonants only where `written` is no verb typed so: sutaun is सुतौँ, not a form of
    // जुटाउनु, but chapaun is चपाउनु (to chew), not छापौँ.
    let other = || found.first().filter(|_| !long.iter().any(|v| same(&v.1)));
    if let Some((stem, count)) = found.iter().find(|f| same(f.0)).or_else(other) {
        // नपाक (not) is पाक too.
        if !OF_THINGS.contains(&stem.strip_prefix('न').unwrap_or(stem)) && *count >= common.saturating_mul(LET_US_RATIO) {
            return Some(format!("{stem}ौँ"));
        }
    }
    let form = format!("{}औँ", written.strip_suffix("उन")?);
    options.contains(&form).then_some(form)
}

/// The "to do" form among `options` for a key written as "let us" (काटौँ gives कटाउन).
pub fn to_do_for(key: &str, written: &str, options: &[String]) -> Option<String> {
    let short = written.strip_suffix("ौँ").filter(|_| let_us_verb(key, written).is_some())?;
    // The stem only loses an ा (काट, कटाउन): नमान is not नामनाउन.
    let shortened = |stem: &str| {
        let mut rest = short.chars();
        consonants(stem) == consonants(short) && stem.chars().all(|c| rest.any(|r| r == c))
    };
    options.iter().find(|w| w.strip_suffix("ाउन").is_some_and(shortened)).cloned()
}

/// The "let us" form that goes before `current`, a rare "let me" of a verb in -ाउनु: basaun
/// is बसौँ before बसाउँ, and kataun is काटौँ before कटाउँ.
fn let_us_first(key: &str, current: &str, forms: &[String]) -> Option<String> {
    let_us(key, forms).filter(|_| current.ends_with("ाउँ"))?;
    // The same consonants: chunaun is चुनौँ, not छुनौँ.
    let form = forms.iter().find(|f| f.strip_suffix("ौँ").is_some_and(|stem| consonants(current).starts_with(&consonants(stem))))?;
    // napaun is न + पाउँ, "not" and a common verb, rather than नापौँ.
    let verb = current.strip_prefix('न').and_then(|w| w.strip_suffix('ँ')).filter(|_| form.starts_with("ना"));
    let negative = verb.is_some_and(|w| Dictionaries::shared().frequency(&format!("{w}न")) >= fallback::WEIGHTS.min_count);
    (!negative).then(|| form.clone())
}

/// Put the forms `key` can stand for right after the first Nepali suggestion, and drop a
/// spelling Nepali text never uses that only puts the nasal of one of them elsewhere (देँखे).
pub fn offer(key: &str, list: &mut Vec<String>) {
    let d = Dictionaries::shared();
    let Some(at) = list.iter().position(|c| core::native(c)) else { return };
    let forms = forms(key);
    // A common English word (base) gets them only when its letters already read as the verb.
    if forms.is_empty() || (d.english_common(key) && !list.iter().take(5).any(|c| forms.contains(c) && d.frequency(c) >= fallback::WEIGHTS.min_count)) {
        return;
    }
    let bare = |w: &str| w.replace('ँ', "");
    let misplaced = |w: &String| w.contains('ँ') && !forms.contains(w) && d.frequency(w) == 0 && forms.iter().any(|f| bare(f) == bare(w));
    let first = list[at].clone();
    // One fewer where the Roman word comes first (pare), which takes a place itself.
    let mut ordered: Vec<String> = forms.iter().filter(|f| **f != first).cloned().collect();
    // Where "let us" took the first place (see `let_us_first`), the word it replaced is next.
    let both = let_us(key, &forms).is_some();
    if let Some(next) = list.get(at + 1).filter(|w| let_us_first(key, w, &forms).as_ref() == Some(&first)).cloned() {
        ordered.retain(|f| *f != next);
        ordered.insert(0, next);
    }
    let beyond = ordered.split_off(ordered.len().min(MOST.saturating_sub(at + usize::from(forms.contains(&first)))));
    let front = ordered;
    list.retain(|c| *c == first || !misplaced(c));
    let in_reach: Vec<String> = list.iter().take(5).cloned().collect();
    if front.iter().all(|f| in_reach.contains(f)) {
        return;
    }
    // The words that were in reach stay so where they can: a form without its nasal (खाउला) or
    // with a short उ (गराउ), a word Nepali text uses (खोला for khaula) and an English word's
    // usual spelling (पेर for pare) go before other readings.
    let variant = |c: &str| forms.iter().chain([&first]).any(|f| bare(f) == c || *f == c.replace('उ', "ऊ"));
    let kept = |c: &String| in_reach.contains(c) && (variant(c) || d.frequency(c) >= COMMON || core::english_spelling(key) == Some(c));
    let (known, rest): (Vec<String>, Vec<String>) = list.drain(at + 1..).filter(|c| !front.contains(c)).partition(kept);
    list.extend(front.into_iter().chain(known).chain(rest));
    // A form that "let us" pushed out of the front is still a choice, after the first five.
    if both {
        for form in beyond.into_iter().rev() {
            if !list.contains(&form) {
                let end = list.iter().rposition(|w| core::native(w)).map_or(0, |i| i + 1);
                list.insert(end.min(5), form);
            }
        }
    }
}

/// The verb form that goes first in place of `current`, a reading Nepali text hardly uses and
/// that is no spelling of any of the forms (khaina as खैन), or one that writes another vowel
/// for a typed au (jaun as जोन). One of the verb's forms must itself be in use. A rare "let
/// me" also gives way to "let us" (basaun is बसौँ, not बसाउँ).
pub fn instead_of(key: &str, current: &str) -> Option<String> {
    let d = Dictionaries::shared();
    if d.lexicon.contains_key(key) || d.english_common(key) || core::english_spelling(key).is_some() {
        return None;
    }
    // भागौं is भागौँ written with the dot alone.
    let sound = |w: &str| core::shape(&w.replace('ं', "ँ"));
    let current_sound = sound(current);
    let misread = key.contains("au") && !current_sound.contains(['O', 'u']);
    if d.frequency(current) >= fallback::WEIGHTS.min_count && !misread {
        return None;
    }
    let forms = forms(key);
    if let Some(form) = let_us_first(key, current, &forms) {
        return Some(form);
    }
    let used = forms.iter().any(|f| d.frequency(f) >= fallback::WEIGHTS.min_count);
    (used && !forms.iter().any(|f| sound(f) == current_sound)).then(|| forms[0].clone())
}
