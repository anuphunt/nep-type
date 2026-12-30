//! Swiping in Nepali + EN and All Nepali.
//!
//! Two stages: the path is matched to Roman spellings, and the winning spelling goes through the
//! same conversion as typed letters, so a swipe writes what typing those letters and Space would.
//! In Nepali + EN the English words of English mode compete with the Nepali ones for each swipe.
use super::{prior, Gesture, LexEntry, MAX_RESULTS};
use crate::core::{native, Session};
use crate::dictionary::Dictionaries;
use crate::english;
use serde::Serialize;
use serde_json::Value;
use std::collections::HashMap;
use std::sync::OnceLock;

/// Built by scripts/build-nepali-swipe.py: word, count, spellings with the most usual first.
/// The website has no swiping, so its build leaves the list out.
#[cfg(not(target_arch = "wasm32"))]
static WORDS: &str = include_str!("../../data/nepali-swipe.tsv");
#[cfg(target_arch = "wasm32")]
static WORDS: &str = "";

/// Wikipedia has few chat words, so an everyday word counts as if it appeared this many more
/// times, as in completions. This and MARGIN are tuned on evaluation/nepali-swipe/development.tsv.
const EVERYDAY_BONUS: f64 = 3000.0;
/// The count of a word the trusted list does not have.
const UNSEEN: f64 = 3.0;
/// How far the other language's best word may be behind and still be on the first page.
const MARGIN: f64 = 1.0;

#[derive(Debug, Clone, PartialEq, Serialize)]
pub struct Choice {
    pub text: String,
    /// The spelling the choice belongs to; for a choice in Roman letters, the text itself.
    pub roman: String,
}

/// Numbers only; the text of every row stays in `WORDS`.
struct Index {
    /// Where each word starts in `WORDS`.
    words: Vec<u32>,
    priors: Vec<f32>,
    /// Where a spelling starts in `WORDS` and the word it writes, grouped by first and last key.
    rows: Vec<(u32, u32)>,
    /// Where each group starts in `rows`.
    buckets: Vec<u32>,
}

/// The part of `WORDS` from `at` up to a tab, space or line end.
fn piece(at: u32) -> &'static str {
    let rest = &WORDS[at as usize..];
    &rest[..rest.bytes().position(|b| matches!(b, b'\t' | b' ' | b'\n')).unwrap_or(rest.len())]
}

fn index() -> &'static Index {
    #[cfg(test)]
    tests::NEPALI_LIST.with(|c| c.set(true));
    static INDEX: OnceLock<Index> = OnceLock::new();
    INDEX.get_or_init(|| {
        let everyday = Dictionaries::shared();
        let mut words = Vec::new();
        let mut counts = Vec::new();
        let mut rows: Vec<(u16, u32, u32)> = Vec::new();
        let mut at = 0;
        for line in WORDS.split_inclusive('\n') {
            let start = at;
            at += line.len();
            let mut parts = line.trim_end().split('\t');
            let (Some(word), Some(count), Some(spellings)) = (parts.next(), parts.next(), parts.next()) else { continue };
            if word.starts_with('#') {
                continue;
            }
            let id = words.len() as u32;
            words.push(start as u32);
            let count = count.parse::<f64>().unwrap_or(0.0);
            counts.push(count.max(UNSEEN) + if everyday.everyday(word) { EVERYDAY_BONUS } else { 0.0 });
            let mut from = start + word.len() + parts_len(line, word);
            for spelling in spellings.split(' ') {
                let bytes = spelling.as_bytes();
                let bucket = (bytes[0] - b'a') as u16 * 26 + (bytes[bytes.len() - 1] - b'a') as u16;
                rows.push((bucket, from as u32, id));
                from += spelling.len() + 1;
            }
        }
        rows.sort_unstable();
        let mut buckets = vec![0u32; 26 * 26 + 1];
        for (bucket, _, _) in &rows {
            buckets[*bucket as usize + 1] += 1;
        }
        for i in 1..buckets.len() {
            buckets[i] += buckets[i - 1];
        }
        // Both languages on one scale: a word's share of its own word list, as an English score.
        let total: f64 = counts.iter().sum();
        let priors = counts.iter().map(|c| prior(10.0 * (c / total * english_total()).log10()) as f32).collect();
        Index { words, priors, rows: rows.into_iter().map(|(_, from, id)| (from, id)).collect(), buckets }
    })
}

/// The length of "<TAB>count<TAB>" in a line that starts with `word`.
fn parts_len(line: &str, word: &str) -> usize {
    2 + line[word.len() + 1..].find('\t').unwrap_or(0)
}

/// How many words the English counts add up to. All Nepali needs it only for the scale, so it is
/// read from the text without building the English list.
fn english_total() -> f64 {
    static TOTAL: OnceLock<f64> = OnceLock::new();
    *TOTAL.get_or_init(|| {
        let scores = english::WORDS.lines().filter(|l| !l.starts_with('#')).filter_map(|l| l.split('\t').nth(1)?.parse::<f64>().ok());
        scores.map(|s| 10f64.powf(s / 10.0)).sum()
    })
}

/// Builds the list; how many words it has and the memory its index takes.
pub(super) fn warm() -> (usize, usize) {
    let index = index();
    (index.words.len(), index.words.len() * 8 + index.rows.len() * 8 + index.buckets.len() * 4)
}

/// The keys a finger passes for a spelling: a repeated letter is one key.
fn folded(spelling: &str) -> String {
    let mut out = String::with_capacity(spelling.len());
    for c in spelling.chars() {
        if !out.ends_with(c) {
            out.push(c);
        }
    }
    out
}

/// A word that may have been swiped, with its best spelling.
struct Found {
    score: f64,
    /// Lower case letters.
    spelling: &'static str,
    path: String,
    word: Word,
}

#[derive(Clone, Copy)]
enum Word {
    Nepali(&'static str),
    English(&'static LexEntry),
}

impl Word {
    fn nepali(self) -> bool {
        matches!(self, Word::Nepali(_))
    }
}

/// The score of a word whose paths have these scores: the mean of their likelihoods, so paths
/// that fit support the word together and it does not win by having many.
fn together(scores: &[f64]) -> f64 {
    let best = scores.iter().copied().fold(f64::NEG_INFINITY, f64::max);
    best + (scores.iter().map(|s| (s - best).exp()).sum::<f64>() / scores.len() as f64).ln()
}

/// Every Nepali word near the gesture.
fn nepali_words(gesture: &Gesture) -> Vec<Found> {
    let index = index();
    let mut paths: HashMap<u32, Vec<(f64, &'static str, String)>> = HashMap::new();
    for bucket in gesture.buckets() {
        for &(from, id) in &index.rows[index.buckets[bucket] as usize..index.buckets[bucket + 1] as usize] {
            let spelling = piece(from);
            let double = spelling.as_bytes().windows(2).any(|w| w[0] == w[1]);
            let score = gesture.score(spelling, double, 0.0);
            if !score.is_finite() {
                continue;
            }
            let path = folded(spelling);
            let known = paths.entry(id).or_default();
            // Rows are in file order, so the first of two spellings of a path is the more usual.
            match known.iter_mut().find(|(_, _, p)| *p == path) {
                Some(same) => same.0 = same.0.max(score),
                None => known.push((score, spelling, path)),
            }
        }
    }
    let combine = |(id, known): (u32, Vec<(f64, &'static str, String)>)| {
        let scores: Vec<f64> = known.iter().map(|k| k.0).collect();
        let (_, spelling, path) = known.into_iter().reduce(|a, b| if b.0 > a.0 { b } else { a }).unwrap();
        let word = Word::Nepali(piece(index.words[id as usize]));
        Found { score: together(&scores) + index.priors[id as usize] as f64, spelling, path, word }
    };
    paths.into_iter().map(combine).collect()
}

/// The session a swipe is written in: the word still being typed counts as the word before.
/// None inside inline code, where a swipe writes nothing, and for a state that is not one.
fn session(request: &Value, mode: u8) -> Option<Session> {
    let mut session: Session = match request.get("state") {
        None => Session::default(),
        // A keyboard that has typed nothing yet sends an empty state.
        Some(state) if state.as_object().is_some_and(|s| s.is_empty()) => Session::default(),
        Some(state) => serde_json::from_value(state.clone()).ok()?,
    };
    session.mode = mode;
    if let Some(learned) = request.get("learned").and_then(|v| serde_json::from_value(v.clone()).ok()) {
        session.set_learned(learned);
    }
    session.my_words = crate::my_words(request);
    session.commit(true, true);
    (!session.inside_code()).then_some(session)
}

/// What typing `letters` here offers, the word Space would write first.
fn typed(session: &Session, letters: &str) -> Vec<String> {
    #[cfg(test)]
    tests::CONVERTED.with(|c| c.set(c.get() + 1));
    let mut session = session.clone();
    session.append(letters);
    session.candidates()
}

struct Writer {
    session: Session,
    case: english::Case,
    /// Spellings of the person's own words and learned ones, by the path they make.
    saved: Vec<(String, String)>,
    learned: Vec<(String, String)>,
}

impl Writer {
    /// The spelling a group of words with one path is written from: one in My words, one with a
    /// learned word, or else the best word's own.
    fn spelling(&self, best: &Found, ranked: &[Found]) -> String {
        let own = |list: &[(String, String)]| {
            let own: Vec<&str> = list.iter().filter(|(path, _)| *path == best.path).map(|(_, s)| s.as_str()).collect();
            let usual = ranked.iter().filter(|f| f.path == best.path).map(|f| f.spelling).find(|s| own.contains(s));
            usual.or(own.first().copied()).map(str::to_string)
        };
        own(&self.saved).or_else(|| own(&self.learned)).unwrap_or_else(|| best.spelling.to_string())
    }

    /// The choices that typing the letters of a group offers, first the one to write.
    fn readings(&self, best: &Found, ranked: &[Found]) -> Vec<Choice> {
        // A word such as don't is not plain letters and is written as it is.
        if let Word::English(entry) = best.word {
            let saved = self.saved.iter().any(|(path, _)| *path == best.path);
            if !saved && !entry.form.eq_ignore_ascii_case(&entry.key) && !ranked.iter().any(|f| f.word.nepali() && f.path == best.path) {
                return vec![self.roman(entry.form)];
            }
        }
        let spelling = self.spelling(best, ranked);
        let words = typed(&self.session, &spelling);
        let saved = self.saved_word(&spelling);
        let mut out: Vec<Choice> = Vec::new();
        for text in words {
            if native(&text) || self.session.mode == 0 && saved.as_ref() == Some(&text) && text != spelling {
                out.push(Choice { text, roman: spelling.clone() });
            } else if self.session.mode == 0 {
                // The English list knows the word's own capitals.
                let form = ranked.iter().find_map(|f| match f.word {
                    Word::English(e) if saved.is_none() && e.key == spelling && e.form.eq_ignore_ascii_case(&spelling) => Some(e.form),
                    _ => None,
                });
                out.push(self.roman(form.unwrap_or(&spelling)));
            }
        }
        out
    }

    /// What My words gives for a spelling.
    fn saved_word(&self, spelling: &str) -> Option<String> {
        self.session.my_words.find(spelling).map(|found| found.word)
    }

    fn roman(&self, form: &str) -> Choice {
        let text = english::written(form, self.case);
        Choice { roman: text.clone(), text }
    }

    /// A listed word as it is, without a conversion.
    fn listed(&self, found: &Found) -> Choice {
        match found.word {
            Word::Nepali(word) => Choice { text: word.to_string(), roman: found.spelling.to_string() },
            Word::English(entry) => self.roman(entry.form),
        }
    }
}

fn push(out: &mut Vec<Choice>, choice: Choice) {
    if !out.iter().any(|c| c.text == choice.text) {
        out.push(choice);
    }
}

/// The choices for a swipe, in the order the bar shows them; the first is the one to write.
pub(super) fn decode(request: &Value, mode: u8) -> Vec<Choice> {
    if WORDS.is_empty() {
        return vec![];
    }
    let Some(gesture) = Gesture::parse(request) else { return vec![] };
    let Some(session) = session(request, mode) else { return vec![] };
    let mut ranked = nepali_words(&gesture);
    if mode == 0 {
        ranked.extend(gesture.english().into_iter().map(|(score, entry)| Found {
            score,
            spelling: &entry.key,
            path: folded(&entry.key),
            word: Word::English(entry),
        }));
    }
    let text = |f: &Found| match f.word {
        Word::Nepali(word) => word,
        Word::English(entry) => entry.form,
    };
    ranked.sort_by(|a, b| b.score.total_cmp(&a.score).then_with(|| text(a).cmp(text(b))));
    // Later words cannot reach the ten choices.
    ranked.truncate(200);
    choices(session, super::parse_case(request), &ranked)
}

fn choices(session: Session, case: english::Case, ranked: &[Found]) -> Vec<Choice> {
    let Some(best) = ranked.first() else { return vec![] };
    let mode = session.mode;
    let mut learned: Vec<(String, String)> = session.learned.keys().map(|k| (folded(&k.to_ascii_lowercase()), k.clone())).collect();
    learned.sort();
    let saved = session.my_words.entries().map(|(k, _)| (folded(k), k.to_string())).collect();
    let writer = Writer { session, case, saved, learned };
    let readings = writer.readings(best, ranked);
    // In All Nepali a learned Roman word, or a unit after a number, still gives Nepali.
    let written = readings.first().cloned().unwrap_or_else(|| writer.listed(best));
    let nepali = native(&written.text);
    let spelling = written.roman.clone();
    // A saved word may be Roman with other letters than its spelling.
    let converted = !written.text.eq_ignore_ascii_case(&spelling);
    let mut out = vec![written];

    // The other language's best word, when it is close.
    if mode == 0 {
        if let Some(other) = ranked.iter().find(|f| f.word.nepali() != nepali).filter(|f| best.score - f.score <= MARGIN) {
            let same = readings.iter().find(|r| other.path == best.path && native(&r.text) != nepali);
            push(&mut out, same.cloned().unwrap_or_else(|| writer.listed(other)));
        }
    }
    // Another common reading of the same letters.
    let listed = |r: &&Choice| {
        let known = |w: &str| ranked.iter().any(|f| matches!(f.word, Word::Nepali(word) if word == w));
        !out.contains(r) && native(&r.text) && (known(&r.text) || writer.session.learned.values().any(|w| *w == r.text) || writer.saved_word(&r.roman).as_ref() == Some(&r.text))
    };
    if let Some(second) = readings.iter().skip(1).find(listed).cloned() {
        push(&mut out, second);
    }
    // The next best words, as listed: converting a spelling not seen before can take many
    // milliseconds, so only the winning one is.
    for found in ranked {
        if out.len() >= MAX_RESULTS {
            break;
        }
        push(&mut out, writer.listed(found));
    }
    out.truncate(MAX_RESULTS);
    if nepali || converted {
        let roman = writer.roman(&spelling);
        // The English word London is the spelling london too, so it is not offered again.
        if !out.iter().any(|c| c.text.eq_ignore_ascii_case(&roman.text)) {
            out.truncate(MAX_RESULTS - 1);
            out.push(roman);
        }
    }
    out
}

#[cfg(test)]
pub(super) mod tests;
