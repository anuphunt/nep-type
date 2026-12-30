//! Word suggestions for English mode: the rest of the word being typed (`hel`: hello), a fix
//! for a likely slip (`teh`: the) and the usual way to write it (`dont`: don't, `i`: I).
//!
//! English mode writes each letter as it is typed, so suggestions are for the word right
//! before the caret. Nothing here changes text by itself: a keyboard replaces the word only
//! when the person taps a suggestion or applies the conservative automatic `correction` at a
//! word boundary, with the typed word one tap away.
use crate::core::{self, native, LineState};
use crate::dictionary::Dictionaries;
use crate::my_words::MyWords;
use serde::Serialize;
use std::{
    borrow::Cow,
    cell::Cell,
    collections::HashMap,
    sync::{Mutex, OnceLock},
};

/// The words English mode suggests and how common each is; built by
/// scripts/build-english-suggestions.py, sorted by [`key`].
pub static WORDS: &str = include_str!("../data/english-suggestions.tsv");
/// Project-authored Nepali keep words; built by scripts/build-nepali-keep-words.py.
pub static NEPALI_KEEP_WORDS: &str = include_str!("../data/nepali-keep-words.txt");

/// Most suggestions returned; a keyboard bar shows the typed word and the first two.
pub const MOST: usize = 3;
/// Longest word looked up. Anything longer is a link, code or a joke, not a word to finish.
const LONGEST: usize = 32;
/// How much less likely a finished word is for each letter still to come.
const PER_LETTER: f64 = 1.5;
/// Another way to write exactly the typed letters (i: I, dont: don't, u: you) comes before
/// words that only start with them.
const SAME_LETTERS: f64 = 6.0;
/// Shorthand is typed on purpose, so the word it stands for also comes before slips (thx is
/// thanks, not the).
const SHORTHAND: f64 = 8.0;
/// How much less likely a word one slip away is than one that matches what was typed. A
/// letter left out or two letters swapped are the usual slips; a letter typed for another is
/// less usual, and an extra letter less still.
const LEFT_OUT: f64 = 12.0;
const SWAPPED: f64 = 12.0;
const CHANGED: f64 = 15.0;
const EXTRA: f64 = 20.0;
/// Letters that start real words are less likely to be a slip (hel is help or hello, not he).
const STARTS_WORDS: f64 = 7.0;
/// Two slips away; looked for only in words of five letters or more, and only when nothing
/// is one slip away.
const TWO_SLIPS: f64 = 32.0;
const TWO_SLIP_LETTERS: usize = 5;
/// A slip in a word that is itself a real word is suggested only when the other word is this
/// much more common (form stays form, but a typed rare word may be a common one).
const OVER_REAL_WORD: f64 = 25.0;
/// A slip is looked for only in words of at least this many letters: shorter ones are too
/// close to too many words (ot: to, of, on, or).
const SLIP_LETTERS: usize = 3;
/// Automatic correction floor and margin over the next eligible candidate, applied to final
/// adjusted scores after bonuses and penalties.
pub const AUTOCORRECT_FLOOR: f64 = 40.0;
pub const AUTOCORRECT_MARGIN: f64 = 10.0;
/// A SameLetters candidate needs this raw suggestion-list score as English evidence in
/// Nepali + EN mode (`dont` → `don't`, `i` → `I`).
pub const ENGLISH_EVIDENCE_SCORE: f64 = 80.0;
/// A Slip candidate is suppressed when its first preferred Devanagari reading is this common.
pub const NEPALI_GUARD_FREQUENCY: u32 = 20;
/// In a fresh Nepali + EN field, a one-slip English correction needs this English word score;
/// anything weaker stays as typed so common Roman Nepali names and words are not rewritten.
pub const FRESH_NEPALI_EN_SLIP_SCORE: f64 = 90.0;
/// Bounded context-independent Nepali guard evidence cache (same order as core::base).
const NEPALI_GUARD_CACHE_LIMIT: usize = 2048;

struct Entry {
    /// Borrowed from the list when the word is already its own key, as almost every word is,
    /// so the keyboard keeps no second copy of 40,000 words in memory.
    key: Cow<'static, str>,
    form: &'static str,
    score: f64,
    /// Chat shorthand (u for you, pls for please): only the exact letters find it.
    short: bool,
}

/// The letters of `word` in lower case without apostrophes or hyphens: don't and Wi-Fi are
/// found by dont and wifi.
pub fn key(word: &str) -> String {
    word.chars().filter(|c| c.is_ascii_alphabetic()).map(|c| c.to_ascii_lowercase()).collect()
}

fn entries() -> &'static [Entry] {
    static ENTRIES: OnceLock<Vec<Entry>> = OnceLock::new();
    ENTRIES.get_or_init(|| {
        WORDS
            .lines()
            .filter(|l| !l.starts_with('#'))
            .filter_map(|l| {
                let mut parts = l.split('\t');
                let (form, score, short) = (parts.next()?, parts.next()?, parts.next());
                let own = form.bytes().all(|b| b.is_ascii_lowercase());
                let key = match short {
                    Some(short) => Cow::Borrowed(short),
                    None if own => Cow::Borrowed(form),
                    None => Cow::Owned(key(form)),
                };
                Some(Entry { key, form, score: score.parse().ok()?, short: short.is_some() })
            })
            .collect()
    })
}

/// The entries whose key starts with `prefix`.
fn starting_with(prefix: &str) -> &'static [Entry] {
    let all = entries();
    let from = all.partition_point(|e| e.key.as_ref() < prefix);
    let to = from + all[from..].partition_point(|e| e.key.starts_with(prefix));
    &all[from..to]
}

/// The entries whose key is `key`.
fn exactly(key: &str) -> &'static [Entry] {
    let all = entries();
    let from = all.partition_point(|e| e.key.as_ref() < key);
    let to = from + all[from..].partition_point(|e| e.key.as_ref() == key);
    &all[from..to]
}

/// Every key one slip from `key`, with how unlikely that slip is: a letter left out of the
/// typed word, two letters swapped, one letter typed for another, or an extra letter.
fn one_slip(key: &str) -> Vec<(String, f64)> {
    let b = key.as_bytes();
    let mut out = Vec::new();
    for i in 0..b.len() {
        out.push((format!("{}{}", &key[..i], &key[i + 1..]), EXTRA));
        if i + 1 < b.len() && b[i] != b[i + 1] {
            let mut swapped = b.to_vec();
            swapped.swap(i, i + 1);
            out.push((String::from_utf8(swapped).unwrap(), SWAPPED));
        }
        for c in b'a'..=b'z' {
            if c != b[i] {
                let mut changed = b.to_vec();
                changed[i] = c;
                out.push((String::from_utf8(changed).unwrap(), CHANGED));
            }
        }
    }
    for i in 0..=b.len() {
        for c in b'a'..=b'z' {
            out.push((format!("{}{}{}", &key[..i], c as char, &key[i..]), LEFT_OUT));
        }
    }
    // One key reached by two slips keeps the likelier one.
    out.sort_by(|a, b| a.0.cmp(&b.0).then(a.1.total_cmp(&b.1)));
    out.dedup_by(|a, b| a.0 == b.0);
    out
}

/// The optimal string alignment distance between `a` and `b`, or None when it is over `most`.
fn distance(a: &[u8], b: &[u8], most: usize) -> Option<usize> {
    if a.len().abs_diff(b.len()) > most {
        return None;
    }
    let mut rows = vec![vec![0usize; b.len() + 1]; a.len() + 1];
    for (i, row) in rows.iter_mut().enumerate() {
        row[0] = i;
    }
    for j in 0..=b.len() {
        rows[0][j] = j;
    }
    for i in 1..=a.len() {
        let mut least = usize::MAX;
        for j in 1..=b.len() {
            let cost = usize::from(a[i - 1] != b[j - 1]);
            let mut d = (rows[i - 1][j] + 1).min(rows[i][j - 1] + 1).min(rows[i - 1][j - 1] + cost);
            if i > 1 && j > 1 && a[i - 1] == b[j - 2] && a[i - 2] == b[j - 1] {
                d = d.min(rows[i - 2][j - 2] + 1);
            }
            rows[i][j] = d;
            least = least.min(d);
        }
        if least > most {
            return None;
        }
    }
    Some(rows[a.len()][b.len()]).filter(|d| *d <= most)
}

/// How the typed word is written, so a suggestion is written the same way.
#[derive(Clone, Copy, PartialEq)]
pub(crate) enum Case {
    Lower,
    Title,
    Upper,
}

fn case_of(word: &str) -> Option<Case> {
    let letters: Vec<char> = word.chars().filter(char::is_ascii_alphabetic).collect();
    let upper = letters.iter().filter(|c| c.is_ascii_uppercase()).count();
    match (letters.first(), upper) {
        (_, 0) => Some(Case::Lower),
        (Some(first), 1) if first.is_ascii_uppercase() => Some(Case::Title),
        _ if upper == letters.len() && letters.len() > 1 => Some(Case::Upper),
        // iPhone, getData and other words with a capital inside are names and code.
        _ => None,
    }
}

/// `form` written the way the typed word is: Hello after Hel, HELLO after HEL. Words that
/// have their own capitals (I, iPhone) keep them unless everything is in capitals.
pub(crate) fn written(form: &str, case: Case) -> String {
    let own = form.chars().any(|c| c.is_ascii_uppercase());
    match case {
        Case::Upper => form.to_uppercase(),
        Case::Title if !own => {
            let mut chars = form.chars();
            chars.next().map(|c| c.to_uppercase().chain(chars).collect()).unwrap_or_default()
        }
        _ => form.into(),
    }
}

#[derive(Clone, Copy, PartialEq, Eq)]
enum Kind {
    SameLetters,
    Slip,
    Completion,
}

struct Ranked {
    score: f64,
    form: &'static str,
    kind: Kind,
    /// The raw suggestion-list score, before bonuses/penalties.
    raw: f64,
}

struct Candidate {
    value: String,
    kind: Kind,
    raw: f64,
}

/// The word right before the caret and what English mode suggests for it.
#[derive(Debug, Serialize, PartialEq)]
pub struct Suggestions {
    /// The word as it is in the text; a tap on a suggestion replaces exactly this.
    pub word: String,
    /// Best first, never the word itself. Empty when nothing is likely enough.
    pub suggestions: Vec<String>,
    /// The single replacement safe to apply automatically at a word boundary, if any.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub correction: Option<String>,
    /// Nepali + EN (mode 0) only: the suggestions that belong in that mode's bar, best first.
    /// They are other ways to write the typed letters (its is it's), given only for a word
    /// with no correction that Nepali + EN itself keeps in English letters.
    #[serde(rename = "nepaliEnglish", skip_serializing_if = "Vec::is_empty")]
    pub nepali_english: Vec<String>,
}

/// How many words `stays_english` reads on the current line: the typed one and the four
/// before it that a `Session` keeps as context.
const STAYS_ENGLISH_WORDS: usize = 5;

/// Whether Nepali + EN's own choice for `word`, the last word of `before`, is the typed
/// letters themselves rather than a Devanagari word. `written` is that choice when the caller
/// has it (a keyboard's `Session` knows its own context); without it the line is read.
fn stays_english(before: &str, word: &str, session_choice: Option<&str>) -> bool {
    if let Some(choice) = session_choice {
        return choice.eq_ignore_ascii_case(word);
    }
    let line = before.rsplit(['\n', '\r']).next().unwrap_or(before);
    let start = line
        .char_indices()
        .rev()
        .filter(|(_, c)| c.is_whitespace())
        .nth(STAYS_ENGLISH_WORDS - 1)
        .map_or(0, |(index, c)| index + c.len_utf8());
    let recent = &line[start..];
    let end = recent.encode_utf16().count();
    core::context(recent, 0)
        .iter()
        .rfind(|choice| choice.token.end == end)
        .is_some_and(|choice| !choice.token.literal && choice.token.text == word && choice.preferred.eq_ignore_ascii_case(word))
}

/// The word that ends at the caret: letters with apostrophes inside, after a space or an
/// opening bracket or quote. None inside a word, a link, an email address, a number or code.
fn word_at_caret<'a>(before: &'a str, after: &str) -> Option<&'a str> {
    if after.chars().next().is_some_and(|c| c.is_alphanumeric() || "'’_@".contains(c)) {
        return None;
    }
    let token = before.rsplit(char::is_whitespace).next()?;
    let word = token.trim_start_matches(['(', '[', '{', '"', '\'', '“', '‘', '«']);
    let first = word.chars().next()?;
    if !first.is_ascii_alphabetic() || word.chars().count() > LONGEST {
        return None;
    }
    // Only letters with apostrophes inside: no link, email, number, hashtag or path.
    if !word.chars().all(|c| c.is_ascii_alphabetic() || c == '\'' || c == '’') || word.ends_with(['\'', '’']) {
        return None;
    }
    Some(word)
}

/// Rated candidates in suggestion order, retaining kind and raw/final scores.
fn ranked(typed: &str, plain: &str, word: &str) -> Vec<Ranked> {
    // The typed word as a real word, if it is one; its own spelling is never suggested back.
    let known = exactly(typed).iter().find(|e| !e.short && e.form.eq_ignore_ascii_case(plain)).map(|e| e.score);
    let mut ranked: Vec<Ranked> = Vec::new();
    // Other ways to write the same letters: dont is don't, i is I, u is you.
    for e in exactly(typed) {
        ranked.push(Ranked {
            score: e.score + SAME_LETTERS + if e.short { SHORTHAND } else { 0.0 },
            form: e.form,
            kind: Kind::SameLetters,
            raw: e.score,
        });
    }
    // The rest of the word.
    let longer = starting_with(typed);
    for e in longer {
        if e.key.len() > typed.len() && !e.short {
            ranked.push(Ranked {
                score: e.score - PER_LETTER * (e.key.len() - typed.len()) as f64,
                form: e.form,
                kind: Kind::Completion,
                raw: e.score,
            });
        }
    }
    if typed.len() >= SLIP_LETTERS {
        // Letters that start real words, or that are shorthand themselves (thx), are less
        // likely to be a slip.
        let means = longer.iter().any(|e| !e.short && e.key.len() > typed.len()) || exactly(typed).iter().any(|e| e.short);
        let starts = if means { STARTS_WORDS } else { 0.0 };
        // A real word is kept unless the other word is far more common.
        let floor = known.map_or(f64::MIN, |score| score + OVER_REAL_WORD);
        let mut slipped = false;
        for (slip, penalty) in one_slip(typed) {
            for e in exactly(&slip).iter().filter(|e| !e.short && e.score >= floor) {
                ranked.push(Ranked {
                    score: e.score - penalty - starts,
                    form: e.form,
                    kind: Kind::Slip,
                    raw: e.score,
                });
                slipped = true;
            }
        }
        if !slipped && known.is_none() && typed.len() >= TWO_SLIP_LETTERS {
            // Two slips: only words that start with the same letter, so the search stays small.
            for e in starting_with(&typed[..1]).iter().filter(|e| !e.short) {
                if distance(typed.as_bytes(), e.key.as_bytes(), 2) == Some(2) {
                    ranked.push(Ranked {
                        score: e.score - TWO_SLIPS - starts,
                        form: e.form,
                        kind: Kind::Slip,
                        raw: e.score,
                    });
                }
            }
        }
    }
    ranked.sort_by(|a, b| b.score.total_cmp(&a.score).then(a.form.cmp(b.form)));
    let _ = word;
    ranked
}

/// Whether `form` is a safe automatic correction for the typed word, given its case, kind and
/// final adjusted score/margin. None when no candidate clears the conservative gate.
fn choose_correction(word: &str, plain: &str, typed: &str, case: Case, ranked: &[Ranked]) -> Option<Candidate> {
    if case == Case::Upper {
        return None;
    }
    let exact_entries = exactly(typed);
    // Typed words that are themselves a known English form or shorthand stay as typed.
    if typed != "i" && exact_entries.iter().any(|e| e.short || e.form.eq_ignore_ascii_case(word) || e.form.eq_ignore_ascii_case(plain)) {
        return None;
    }
    // A prefix of a longer word waits for completion unless the exact letters also form a word.
    let has_longer = starting_with(typed).iter().any(|e| !e.short && e.key.len() > typed.len());
    if has_longer && exact_entries.is_empty() {
        return None;
    }
    let d = Dictionaries::shared();
    let mut eligible: Vec<(&Ranked, String)> = Vec::new();
    for candidate in ranked {
        if !matches!(candidate.kind, Kind::SameLetters | Kind::Slip) {
            continue;
        }
        let value = written(candidate.form, case);
        if value == word || value == plain || eligible.iter().any(|(_, seen)| seen == &value) {
            continue;
        }
        // Lowercase known/common/everyday English words are never auto-capitalized, except i → I.
        if candidate.kind == Kind::SameLetters
            && case == Case::Lower
            && candidate.form.eq_ignore_ascii_case(word)
            && typed != "i"
            && (d.known(typed) || d.english_common(typed) || d.stays_english(typed))
        {
            continue;
        }
        eligible.push((candidate, value));
    }
    let (best, value) = eligible.first()?;
    if best.score < AUTOCORRECT_FLOOR {
        return None;
    }
    if let Some((next, _)) = eligible.get(1) {
        if best.score - next.score < AUTOCORRECT_MARGIN {
            return None;
        }
    }
    Some(Candidate { value: value.clone(), kind: best.kind, raw: best.raw })
}

/// Sorted project-authored Nepali keep list membership.
pub fn is_nepali_keep_word(word: &str) -> bool {
    static WORDS: OnceLock<Vec<&'static str>> = OnceLock::new();
    let words = WORDS.get_or_init(|| {
        NEPALI_KEEP_WORDS
            .lines()
            .filter(|l| !l.is_empty() && !l.starts_with('#'))
            .collect()
    });
    words.binary_search(&word).is_ok()
}

/// Counters for tests to observe the guard path without timing assertions. They are
/// thread-local so parallel tests do not interfere with each other.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct GuardStats {
    pub guard_calls: u64,
    pub candidate_path_calls: u64,
    pub cache_hits: u64,
    pub cache_misses: u64,
}

thread_local! {
    static GUARD_STATS: Cell<GuardStats> = Cell::new(GuardStats {
        guard_calls: 0,
        candidate_path_calls: 0,
        cache_hits: 0,
        cache_misses: 0,
    });
}

fn bump_stats(change: impl FnOnce(&mut GuardStats)) {
    GUARD_STATS.with(|stats| {
        let mut value = stats.get();
        change(&mut value);
        stats.set(value);
    });
}

/// Reset this thread's guard counters for a focused test.
pub fn reset_guard_stats() {
    GUARD_STATS.with(|stats| stats.set(GuardStats::default()));
}

/// Read this thread's guard counters.
pub fn guard_stats() -> GuardStats {
    GUARD_STATS.with(Cell::get)
}

#[derive(Clone, Copy, Default)]
struct NepaliEvidence {
    curated: bool,
    keep: bool,
    /// Frequency of the first preferred Devanagari candidate, computed only for Slip candidates.
    slip_frequency: Option<u32>,
}

fn first_nepali_frequency(key: &str) -> u32 {
    bump_stats(|stats| stats.candidate_path_calls += 1);
    let d = Dictionaries::shared();
    core::base(key).into_iter().find(|word| native(word)).map_or(0, |word| d.frequency(&word))
}

/// Context-independent Nepali evidence keyed by lowercase typed word in a small bounded cache.
fn nepali_evidence(key: &str, need_slip_frequency: bool) -> NepaliEvidence {
    let existing = {
        let cache = GUARD_CACHE.get_or_init(|| Mutex::new(HashMap::new())).lock().unwrap();
        cache.get(key).copied()
    };
    if let Some(mut evidence) = existing {
        if evidence.curated
            || evidence.keep
            || !need_slip_frequency
            || evidence.slip_frequency.is_some()
        {
            bump_stats(|stats| stats.cache_hits += 1);
            return evidence;
        }
        bump_stats(|stats| stats.cache_misses += 1);
        evidence.slip_frequency = Some(first_nepali_frequency(key));
        let mut cache = GUARD_CACHE.get_or_init(|| Mutex::new(HashMap::new())).lock().unwrap();
        if cache.len() >= NEPALI_GUARD_CACHE_LIMIT {
            cache.clear();
        }
        cache.insert(key.to_string(), evidence);
        return evidence;
    }
    bump_stats(|stats| stats.cache_misses += 1);
    let d = Dictionaries::shared();
    let mut evidence = NepaliEvidence {
        curated: d.lexicon.contains_key(key),
        keep: is_nepali_keep_word(key),
        slip_frequency: None,
    };
    if need_slip_frequency && !evidence.curated && !evidence.keep {
        evidence.slip_frequency = Some(first_nepali_frequency(key));
    }
    let mut cache = GUARD_CACHE.get_or_init(|| Mutex::new(HashMap::new())).lock().unwrap();
    if cache.len() >= NEPALI_GUARD_CACHE_LIMIT {
        cache.clear();
    }
    cache.insert(key.to_string(), evidence);
    evidence
}

static GUARD_CACHE: OnceLock<Mutex<HashMap<String, NepaliEvidence>>> = OnceLock::new();

#[derive(Default)]
struct ContextEvidence {
    nepali: bool,
    english: bool,
}

/// Adjacent non-literal tokens on the current sentence, classified through `core::context`.
fn context_evidence(before: &str) -> ContextEvidence {
    let tokens = core::tokens(before);
    if tokens.is_empty() {
        return ContextEvidence::default();
    }
    let text: Vec<u16> = before.encode_utf16().collect();
    let Some(target) = tokens.iter().rposition(|token| !token.literal && token.end == text.len()) else {
        return ContextEvidence::default();
    };
    let choices = core::context(before, 0);
    let contiguous = |a: usize, b: usize| {
        !tokens[a].literal
            && !tokens[b].literal
            && tokens[b].start > tokens[a].end
            && text[tokens[a].end..tokens[b].start].iter().all(|unit| *unit == 32 || *unit == 9)
    };
    let mut out = ContextEvidence::default();
    let d = Dictionaries::shared();
    for other in [target.checked_sub(1), (target + 1 < tokens.len()).then_some(target + 1)].into_iter().flatten() {
        if !contiguous(target.min(other), target.max(other)) {
            continue;
        }
        let Some(choice) = choices.get(other) else { continue };
        if native(&choice.preferred) {
            out.nepali = true;
        } else {
            let lower = tokens[other].text.to_lowercase();
            if d.stays_english(&lower) || d.english_common(&lower) || d.known(&lower) {
                out.english = true;
            }
        }
    }
    // Existing Devanagari text is not tokenized by `core::tokens`; a single adjacent
    // non-literal Devanagari word on the same line (spaces/tabs only between) is Nepali context.
    if !out.nepali {
        let mut cursor = tokens[target].start;
        while cursor > 0 && matches!(text[cursor - 1], 32 | 9) {
            cursor -= 1;
        }
        let end = cursor;
        while cursor > 0 && is_devanagari_unit(text[cursor - 1]) {
            cursor -= 1;
        }
        let boundary_ok = cursor == 0 || matches!(text[cursor - 1], 32 | 9);
        if cursor < end && boundary_ok {
            out.nepali = true;
        }
    }
    out
}

fn is_devanagari_unit(unit: u16) -> bool {
    // Letters and combining marks only: exclude danda/double danda and Devanagari digits.
    (0x0900..=0x0963).contains(&unit) || (0x0971..=0x097F).contains(&unit) || matches!(unit, 0x200C | 0x200D)
}

/// Apply the Nepali guard in English (1) and Nepali + EN (0) modes. All Nepali (2) never
/// returns an English correction.
fn guard_allows(before: &str, mode: u8, word: &str, candidate: &Candidate) -> bool {
    if mode == 2 {
        return false;
    }
    bump_stats(|stats| stats.guard_calls += 1);
    let typed_key = word.replace('’', "'").to_ascii_lowercase();
    let need_slip_frequency = candidate.kind == Kind::Slip;
    let evidence = nepali_evidence(&typed_key, need_slip_frequency);
    if evidence.curated || evidence.keep {
        return false;
    }
    if need_slip_frequency && evidence.slip_frequency.unwrap_or(0) >= NEPALI_GUARD_FREQUENCY {
        return false;
    }
    if mode == 0 {
        let context = context_evidence(before);
        if context.nepali {
            return false;
        }
        let candidate_key = key(&candidate.value);
        let d = Dictionaries::shared();
        let english = d.english_common(&candidate_key)
            || d.stays_english(&candidate_key)
            || (candidate.kind == Kind::SameLetters && candidate.raw >= ENGLISH_EVIDENCE_SCORE)
            || context.english;
        if !english {
            return false;
        }
        // In a fresh Nepali + EN field, a slip is only safe when it is a very common
        // English word reached by one slip; likely Roman Nepali words/names stay put.
        if candidate.kind == Kind::Slip && !context.english {
            let one_slip = distance(typed_key.as_bytes(), candidate_key.as_bytes(), 1) == Some(1);
            if candidate.raw < FRESH_NEPALI_EN_SLIP_SCORE || !one_slip {
                return false;
            }
        }
    }
    true
}

/// What English mode suggests for the word that ends at the caret, with `before` and `after`
/// the text on either side of it. Legacy callers use English mode (1).
pub fn suggestions(before: &str, after: &str) -> Option<Suggestions> {
    suggestions_with(before, after, 1, false, None)
}

/// English suggestions and optional automatic correction for `mode` (0 Nepali + EN,
/// 1 English, 2 All Nepali), with clipping information and tracked line parity.
pub fn suggestions_with(
    before: &str,
    after: &str,
    mode: u8,
    clipped_before: bool,
    line_state: Option<LineState>,
) -> Option<Suggestions> {
    suggestions_for(before, after, mode, clipped_before, line_state, None)
}

/// The word at the caret, or None inside code.
fn word_outside_code<'a>(before: &'a str, after: &str, clipped_before: bool, line_state: Option<LineState>) -> Option<&'a str> {
    // A state without a known line start (for example after deleting a newline) must be
    // re-seeded from the visible line instead of trusting its stale parity.
    let inside_code = match line_state {
        Some(state) if state.start_known => state.inside,
        _ => LineState::seed(before, clipped_before).inside,
    };
    if inside_code {
        return None;
    }
    word_at_caret(before, after)
}

/// `suggestions_for` with the person's own words. A saved spelling or word is never corrected,
/// and in English mode a saved word in English letters is the first suggestion for its spelling.
#[allow(clippy::too_many_arguments)]
pub fn suggestions_beside(
    before: &str,
    after: &str,
    mode: u8,
    clipped_before: bool,
    line_state: Option<LineState>,
    session_choice: Option<&str>,
    my_words: &MyWords,
) -> Option<Suggestions> {
    let found = suggestions_for(before, after, mode, clipped_before, line_state, session_choice);
    if my_words.is_empty() {
        return found;
    }
    let Some(word) = word_outside_code(before, after, clipped_before, line_state) else { return found };
    // Endings belong to the Nepali modes: in English mode only the whole word is a spelling.
    let saved = my_words.find(word).filter(|saved| mode != 1 || saved.ending.is_none());
    if saved.is_none() && !my_words.entries().any(|(_, value)| value == word) {
        return found;
    }
    let mut out = found.unwrap_or_else(|| Suggestions { word: word.into(), suggestions: vec![], correction: None, nepali_english: vec![] });
    out.correction = None;
    out.nepali_english.clear();
    if let Some(value) = saved.map(|saved| saved.word).filter(|value| mode == 1 && value != word && !value.chars().any(|c| ('\u{900}'..='\u{97f}').contains(&c))) {
        out.suggestions.retain(|other| *other != value);
        out.suggestions.insert(0, value);
        out.suggestions.truncate(MOST);
    }
    Some(out)
}

/// `suggestions_with`, told what Nepali + EN writes for the word: `written` is the first
/// choice of the caller's `Session` for the letters being typed, which decides `nepaliEnglish`.
pub fn suggestions_for(
    before: &str,
    after: &str,
    mode: u8,
    clipped_before: bool,
    line_state: Option<LineState>,
    session_choice: Option<&str>,
) -> Option<Suggestions> {
    let word = word_outside_code(before, after, clipped_before, line_state)?;
    let case = case_of(word)?;
    let typed = key(word);
    let plain = word.replace('’', "'");
    let ranked = ranked(&typed, &plain, word);
    let mut out: Vec<String> = Vec::new();
    for candidate in &ranked {
        let value = written(candidate.form, case);
        if value == word || value == plain || out.contains(&value) {
            continue;
        }
        out.push(value);
        if out.len() == MOST {
            break;
        }
    }
    let correction = choose_correction(word, &plain, &typed, case, &ranked)
        .filter(|candidate| guard_allows(before, mode.min(2), word, candidate))
        .map(|candidate| candidate.value);
    let mut nepali_english: Vec<String> = Vec::new();
    if mode == 0 && correction.is_none() {
        for candidate in ranked.iter().filter(|candidate| candidate.kind == Kind::SameLetters) {
            let value = written(candidate.form, case);
            if value != word && value != plain && out.contains(&value) && !nepali_english.contains(&value) {
                nepali_english.push(value);
            }
        }
        if !nepali_english.is_empty() && !stays_english(before, word, session_choice) {
            nepali_english.clear();
        }
    }
    Some(Suggestions { word: word.into(), suggestions: out, correction, nepali_english })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn list_is_sorted_by_key() {
        let all = entries();
        assert!(all.len() > 40_000);
        assert!(all.windows(2).all(|w| w[0].key <= w[1].key));
    }

    #[test]
    fn distance_counts_slips() {
        assert_eq!(distance(b"teh", b"the", 2), Some(1));
        assert_eq!(distance(b"recieve", b"receive", 2), Some(1));
        assert_eq!(distance(b"definately", b"definitely", 2), Some(1));
        assert_eq!(distance(b"abc", b"xyz", 2), None);
    }

    #[test]
    fn keep_list_is_sorted_and_documented() {
        use sha2::{Digest, Sha256};
        use std::collections::HashSet;
        assert!(NEPALI_KEEP_WORDS.contains("Project-authored"));
        assert!(NEPALI_KEEP_WORDS.contains("project MIT licence"));
        assert!(NEPALI_KEEP_WORDS.contains("No third-party dataset"));
        let root = std::path::Path::new(env!("CARGO_MANIFEST_DIR"));
        let source = std::fs::read(root.join("../data/sources/nepali-keep-words.tsv")).unwrap();
        let mut entries = Vec::new();
        let mut seen = HashSet::new();
        for line in String::from_utf8(source.clone()).unwrap().lines() {
            if line.trim().is_empty() || line.starts_with('#') {
                continue;
            }
            let key = line.split('\t').next().unwrap().trim().to_ascii_lowercase();
            assert!(key.chars().all(|c| c.is_ascii_lowercase()), "{key}");
            assert!(seen.insert(key.clone()), "duplicate source key {key}");
            entries.push(key);
        }
        entries.sort();
        let digest: String = Sha256::digest(&source).iter().map(|b| format!("{b:02x}")).collect();
        assert!(NEPALI_KEEP_WORDS.contains(&format!("sha256 {digest}, {} entries", entries.len())));
        let words: Vec<&str> = NEPALI_KEEP_WORDS
            .lines()
            .filter(|l| !l.is_empty() && !l.starts_with('#'))
            .collect();
        assert_eq!(words, entries);
        assert!(words.windows(2).all(|w| w[0] < w[1]));
        for word in ["sita", "binod", "didi", "jasto", "dipesh", "bikash", "ramesh", "suresh"] {
            assert!(is_nepali_keep_word(word), "missing {word}");
        }
    }

    #[test]
    fn generator_script_produces_the_same_checked_in_file() {
        // The script's --check mode validates columns, duplicates, sorting and sync. Skip only
        // when Python is unavailable; CI and developer machines have it.
        let root = std::path::Path::new(env!("CARGO_MANIFEST_DIR")).parent().unwrap();
        let script = root.join("scripts/build-nepali-keep-words.py");
        for python in ["python3", "python"] {
            if let Ok(output) = std::process::Command::new(python).arg(&script).arg("--check").output() {
                assert!(output.status.success(), "{}", String::from_utf8_lossy(&output.stderr));
                let again = std::process::Command::new(python).arg(&script).arg("--check").output().unwrap();
                assert_eq!(output.stdout, again.stdout);
                return;
            }
        }
    }

    #[test]
    fn corrections_are_case_preserving_and_conservative() {
        let correction = |before: &str| suggestions(before, "").and_then(|s| s.correction);
        assert_eq!(correction("teh").as_deref(), Some("the"));
        assert_eq!(correction("Teh").as_deref(), Some("The"));
        assert_eq!(correction("dont").as_deref(), Some("don't"));
        assert_eq!(correction("Dont").as_deref(), Some("Don't"));
        assert_eq!(correction("i").as_deref(), Some("I"));
        assert_eq!(correction("thier").as_deref(), Some("their"));
        for word in [
            "form", "from", "u", "thx", "API", "iPhone", "NepType", "hel", "wich", "awng",
            "monday", "tuesday", "december", "sita", "binod", "didi", "jasto", "ramesh",
            "suresh", "kathmandu", "nepal", "nepali", "pokhara", "dipesh", "pani", "hunxa",
        ] {
            assert_eq!(correction(word), None, "{word}");
        }
        let wich = suggestions("wich", "").unwrap();
        assert_eq!(wich.suggestions, ["which", "with", "rich"]);
        assert_eq!(wich.correction, None);
        let awng = suggestions("awng", "").unwrap();
        assert_eq!(awng.suggestions[0], "awing");
        assert_eq!(awng.correction, None);
    }

    #[test]
    fn sentence_start_real_words_are_not_rewritten() {
        for (typed, wrong) in [("Well", "We'll"), ("Its", "It's"), ("Actions", "Action")] {
            let result = suggestions_with(typed, "", 1, false, None).unwrap();
            assert_eq!(result.word, typed);
            assert_eq!(result.correction, None, "{typed} must stay as typed, not become {wrong}");
        }
        for typed in ["well", "its", "actions"] {
            assert_eq!(suggestions_with(typed, "", 1, false, None).unwrap().correction, None, "{typed}");
            assert_eq!(suggestions_with(typed, "", 0, false, None).unwrap().correction, None, "{typed}");
        }
        // Required corrections still work with their capitals.
        assert_eq!(suggestions_with("Teh", "", 1, false, None).unwrap().correction.as_deref(), Some("The"));
        assert_eq!(suggestions_with("Dont", "", 1, false, None).unwrap().correction.as_deref(), Some("Don't"));
    }

    #[test]
    fn nepali_en_offers_other_ways_to_write_a_word_that_stays_english() {
        let offered = |before: &str, mode: u8| suggestions_with(before, "", mode, false, None).unwrap().nepali_english;
        for (before, word) in [
            ("its", "it's"), ("well", "we'll"), ("were", "we're"), ("Its", "It's"), ("cant", "can't"),
            ("monday", "Monday"), ("ma its", "it's"), ("timi were", "we're"), ("one two three four five its", "it's"),
            ("पानी खानु\nits", "it's"),
        ] {
            assert_eq!(offered(before, 0), [word], "{before}");
            assert!(offered(before, 1).is_empty() && offered(before, 2).is_empty(), "{before}");
        }
        // Words Nepali + EN writes in Devanagari keep their bar, whatever English guesses exist.
        for before in ["pani", "sita", "khaen", "ghamle", "hel", "wrold", "timi", "ma ghar", "thats"] {
            assert!(offered(before, 0).is_empty(), "{before}");
        }
        // These have another way to write them (Nepal, that's, are); only Nepali + EN writing
        // them in Devanagari keeps it out of the bar.
        for before in ["nepal", "kathmandu", "thats", "ram r"] {
            assert!(offered(before, 0).is_empty(), "{before}");
        }
        for (before, word) in [("nepal", "Nepal"), ("thats", "that's")] {
            assert!(suggestions(before, "").unwrap().suggestions.iter().any(|s| s == word), "{before}");
        }
        assert_eq!(offered("r", 0), ["are"]);
        // The fourth word back still counts, as it does for a Session.
        assert!(offered("sita where aama call christmas", 0).is_empty());
        // A keyboard says what its Session writes; that alone decides, whatever the host text is.
        let told = |before: &str, written: &str| suggestions_for(before, "", 0, false, None, Some(written)).unwrap().nepali_english;
        assert_eq!(told("hello, london", "london"), ["London"]);
        assert!(told("hello, london", "लन्डन").is_empty());
        assert!(told("its", "इट्स").is_empty());
        assert_eq!(told("ram r", "r"), ["are"]);
        assert_eq!(told("Its", "its"), ["It's"]);
        // The rest of a word and near words are not other ways to write the same letters.
        for before in ["the", "sun", "ka", "me", "to", "par", "time", "line", "her", "we", "office", "hello"] {
            let result = suggestions_with(before, "", 0, false, None).unwrap();
            assert!(!result.suggestions.is_empty() && result.nepali_english.is_empty(), "{before}: {result:?}");
        }
        // A correction has its own bar, and nothing here is ever applied automatically.
        for before in ["teh", "im", "dont"] {
            let result = suggestions_with(before, "", 0, false, None).unwrap();
            assert!(result.correction.is_some() && result.nepali_english.is_empty(), "{before}");
        }
        for before in ["its", "well", "were"] {
            assert_eq!(suggestions_with(before, "", 0, false, None).unwrap().correction, None);
        }
        // A bracket before the word is not part of it.
        assert_eq!(suggestions_with("(its", "", 0, false, None).unwrap().word, "its");
    }

    #[test]
    fn modes_default_and_guard() {
        assert_eq!(suggestions("teh", "").unwrap().correction.as_deref(), Some("the"));
        assert_eq!(suggestions_with("teh", "", 0, false, None).unwrap().correction.as_deref(), Some("the"));
        assert_eq!(suggestions_with("dont", "", 0, false, None).unwrap().correction.as_deref(), Some("don't"));
        assert_eq!(suggestions_with("i", "", 0, false, None).unwrap().correction.as_deref(), Some("I"));
        assert_eq!(suggestions_with("teh", "", 2, false, None).unwrap().correction, None);
    }

    #[test]
    fn guard_cache_is_context_and_mode_independent() {
        reset_guard_stats();
        // First lookup caches only the Nepali evidence; a second mode/context reuses it.
        assert_eq!(suggestions("hhe", "").unwrap().correction.as_deref(), Some("the"));
        let after_first = guard_stats();
        assert_eq!(after_first.candidate_path_calls, 1);
        assert_eq!(suggestions_with("hhe", "", 0, false, None).unwrap().correction.as_deref(), Some("the"));
        assert_eq!(suggestions("hhe", "").unwrap().correction.as_deref(), Some("the"));
        let after_reuse = guard_stats();
        assert_eq!(after_reuse.candidate_path_calls, 1);
        assert!(after_reuse.cache_hits >= after_first.cache_hits + 2);
        // SameLetters skips the Nepali candidate path entirely.
        reset_guard_stats();
        for word in ["dont", "i"] {
            assert!(suggestions(word, "").unwrap().correction.is_some(), "{word}");
        }
        let same = guard_stats();
        assert_eq!(same.candidate_path_calls, 0);
        assert_eq!(same.guard_calls, 2);
        // No candidate means no guard work; known/prefix words too.
        reset_guard_stats();
        for word in ["form", "hel", "wich", "awng"] {
            let _ = suggestions(word, "");
        }
        let skipped = guard_stats();
        assert_eq!(skipped.guard_calls, 0);
        assert_eq!(skipped.candidate_path_calls, 0);
    }

    #[test]
    fn guard_data_matches_design_examples() {
        let d = Dictionaries::shared();
        let first = |key: &str| {
            core::base(key)
                .into_iter()
                .find(|word| native(word))
                .map(|word| d.frequency(&word))
                .unwrap_or(0)
        };
        assert_eq!(first("teh"), 0);
        assert_eq!(first("dont"), 8);
        assert_eq!(first("thier"), 5);
        assert_eq!(first("binod"), 23);
        assert_eq!(first("sita"), 244);
        assert_eq!(first("didi"), 222);
        assert_eq!(first("jasto"), 1468);
        assert_eq!(first("ramesh"), 179);
        assert_eq!(first("suresh"), 52);
        assert_eq!(first("dipesh"), 4);
        // thier is a draft-only intentional key: all its trusted readings are below 20.
        let readings = d.intentional("thier");
        assert!(!readings.is_empty());
        assert!(readings.iter().all(|word| d.frequency(word) < NEPALI_GUARD_FREQUENCY));
        assert_eq!(suggestions_with("thier", "", 0, false, None).unwrap().correction.as_deref(), Some("their"));
    }

    #[test]
    fn guard_cache_is_reused_across_modes_and_adjacent_contexts_without_leaking() {
        reset_guard_stats();
        assert_eq!(suggestions("wrold", "").unwrap().correction.as_deref(), Some("world"));
        let after_first = guard_stats();
        assert_eq!(after_first.candidate_path_calls, 1);
        assert_eq!(suggestions_with("wrold", "", 0, false, None).unwrap().correction, None);
        assert_eq!(suggestions_with("ma ghar wrold", "", 0, false, None).unwrap().correction, None);
        assert_eq!(suggestions_with("ma ghar wrold", "", 1, false, None).unwrap().correction.as_deref(), Some("world"));
        assert_eq!(suggestions_with("wrold", "", 0, true, None).unwrap().correction, None);
        assert_eq!(suggestions_with("the wrold", "", 0, false, None).unwrap().correction.as_deref(), Some("world"));
        let after_reuse = guard_stats();
        assert_eq!(after_reuse.candidate_path_calls, 1);
        assert!(after_reuse.cache_hits >= after_first.cache_hits + 4);
    }

    #[test]
    fn line_state_seeds_and_tracks_parity() {
        let mut fresh = LineState::seed("", false);
        assert!(fresh.start_known);
        assert!(!fresh.inside);
        fresh.append("`code");
        assert!(fresh.inside);
        fresh.append("`");
        assert!(!fresh.inside);
        fresh.append("new\n`open");
        assert!(fresh.inside);
        fresh.append("\n");
        assert!(!fresh.inside);
        fresh.append("`open");
        fresh.backspace(Some('`'));
        assert!(!fresh.inside);

        let clipped = LineState::seed("clipped text ", true);
        assert!(!clipped.start_known);
        assert!(!clipped.inside);
        let unmatched = LineState::seed("clipped `code teh", true);
        assert!(unmatched.inside);
        let closed = LineState::seed("`code` teh", false);
        assert!(!closed.inside);
        let mut long = LineState::seed("", false);
        long.append("`");
        long.append(&"a".repeat(60));
        assert!(long.inside);

        // Deleting a newline from an open code line loses the known start; the visible line
        // must be re-seeded so the unmatched opening backtick still protects the word.
        let mut unknown = LineState::seed("", false);
        unknown.append("`code\n");
        unknown.backspace(Some('\n'));
        assert!(!unknown.start_known);
        assert!(suggestions_with("`code teh", "", 1, false, Some(unknown)).is_none());

        // A client-seeded clipped state (known parity) stays trusted even when the caller
        // substitutes Roman-only context before the word.
        let trusted = LineState { start_known: true, inside: true };
        assert!(suggestions_with("ma ghar teh", "", 0, false, Some(trusted)).is_none());
        // Existing Devanagari context suppresses English autocorrection in Nepali + EN.
        assert_eq!(suggestions_with("म घर wrold", "", 0, false, None).unwrap().correction, None);
        // Adjacency is only spaces/tabs between non-literal words on the same line.
        assert_eq!(suggestions_with("the wrold", "", 0, false, None).unwrap().correction.as_deref(), Some("world"));
        assert_eq!(suggestions_with("घर\nwrold", "", 0, false, None).unwrap().correction, None);
        assert_eq!(suggestions_with("घर. wrold", "", 0, false, None).unwrap().correction, None);
        assert_eq!(suggestions_with("घर। wrold", "", 0, false, None).unwrap().correction, None);
        assert_eq!(suggestions_with("घर । wrold", "", 0, false, None).unwrap().correction, None);
        assert_eq!(suggestions_with("१२३ wrold", "", 0, false, None).unwrap().correction, None);
        assert_eq!(suggestions_with("`घर` wrold", "", 0, false, None).unwrap().correction, None);
        assert!(suggestions_with("`घर wrold", "", 0, false, None).is_none());
        // Common Nepali words/names stay as typed in a fresh field; English context still corrects.
        for word in ["khaen", "ghamle", "kaki", "suri", "sodhen"] {
            assert_eq!(suggestions_with(word, "", 0, false, None).unwrap().correction, None, "{word}");
        }
        assert_eq!(suggestions_with("the khaen", "", 0, false, None).unwrap().correction.as_deref(), Some("keen"));
    }
}
