//! Word suggestions for English mode: the rest of the word being typed (`hel`: hello), a fix
//! for a likely slip (`teh`: the) and the usual way to write it (`dont`: don't, `i`: I).
//!
//! English mode writes each letter as it is typed, so suggestions are for the word right
//! before the caret. Nothing here changes text: a keyboard replaces the word only when the
//! person taps a suggestion, and the typed word stays one tap away.
use serde::Serialize;
use std::{borrow::Cow, sync::OnceLock};

/// The words English mode suggests and how common each is; built by
/// scripts/build-english-suggestions.py, sorted by [`key`].
pub static WORDS: &str = include_str!("../data/english-suggestions.tsv");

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
enum Case {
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
fn written(form: &str, case: Case) -> String {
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

/// The word right before the caret and what English mode suggests for it.
#[derive(Debug, Serialize, PartialEq)]
pub struct Suggestions {
    /// The word as it is in the text; a tap on a suggestion replaces exactly this.
    pub word: String,
    /// Best first, never the word itself. Empty when nothing is likely enough.
    pub suggestions: Vec<String>,
}

/// The word that ends at the caret: letters with apostrophes inside, after a space or an
/// opening bracket or quote. None inside a word, a link, an email address, a number or code.
fn word_at_caret<'a>(before: &'a str, after: &str) -> Option<&'a str> {
    if after.chars().next().is_some_and(|c| c.is_alphanumeric() || "'’_@".contains(c)) {
        return None;
    }
    // Inline code: an odd number of backticks before the caret on this line.
    let line = before.rsplit('\n').next().unwrap_or(before);
    if line.matches('`').count() % 2 == 1 {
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

/// What English mode suggests for the word that ends at the caret, with `before` and `after`
/// the text on either side of it. None when there is no word to suggest for.
pub fn suggestions(before: &str, after: &str) -> Option<Suggestions> {
    let word = word_at_caret(before, after)?;
    let case = case_of(word)?;
    let typed = key(word);
    let plain = word.replace('’', "'");
    // The typed word as a real word, if it is one; its own spelling is never suggested back.
    let known = exactly(&typed).iter().find(|e| !e.short && e.form.eq_ignore_ascii_case(&plain)).map(|e| e.score);
    let mut ranked: Vec<(f64, &str)> = Vec::new();
    // Other ways to write the same letters: dont is don't, i is I, u is you.
    for e in exactly(&typed) {
        ranked.push((e.score + SAME_LETTERS + if e.short { SHORTHAND } else { 0.0 }, e.form));
    }
    // The rest of the word.
    let longer = starting_with(&typed);
    for e in longer {
        if e.key.len() > typed.len() && !e.short {
            ranked.push((e.score - PER_LETTER * (e.key.len() - typed.len()) as f64, e.form));
        }
    }
    if typed.len() >= SLIP_LETTERS {
        // Letters that start real words, or that are shorthand themselves (thx), are less
        // likely to be a slip.
        let means = longer.iter().any(|e| !e.short && e.key.len() > typed.len()) || exactly(&typed).iter().any(|e| e.short);
        let starts = if means { STARTS_WORDS } else { 0.0 };
        // A real word is kept unless the other word is far more common.
        let floor = known.map_or(f64::MIN, |score| score + OVER_REAL_WORD);
        let mut slipped = false;
        for (slip, penalty) in one_slip(&typed) {
            for e in exactly(&slip).iter().filter(|e| !e.short && e.score >= floor) {
                ranked.push((e.score - penalty - starts, e.form));
                slipped = true;
            }
        }
        if !slipped && known.is_none() && typed.len() >= TWO_SLIP_LETTERS {
            // Two slips: only words that start with the same letter, so the search stays small.
            for e in starting_with(&typed[..1]).iter().filter(|e| !e.short) {
                if distance(typed.as_bytes(), e.key.as_bytes(), 2) == Some(2) {
                    ranked.push((e.score - TWO_SLIPS - starts, e.form));
                }
            }
        }
    }
    ranked.sort_by(|a, b| b.0.total_cmp(&a.0).then(a.1.cmp(b.1)));
    let mut out: Vec<String> = Vec::new();
    for (_, form) in ranked {
        let value = written(form, case);
        if value == word || value == plain || out.contains(&value) {
            continue;
        }
        out.push(value);
        if out.len() == MOST {
            break;
        }
    }
    Some(Suggestions { word: word.into(), suggestions: out })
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
}
