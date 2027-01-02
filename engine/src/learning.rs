//! Learned word choices: what NepType learns from the words a person picks.
//!
//! A frontend stores the table as text on the device and passes it in with the
//! current time. Nothing here reads a clock, a file or the network.
use crate::my_words::MyWords;
use crate::signals::{all_capitals, learned_key, AFTER, BEFORE};
use serde::Serialize;
use serde_json::Value;
use std::collections::{BTreeMap, HashMap, HashSet};

/// The stored format this engine reads and writes.
pub const VERSION: u64 = 1;
/// Points for one pick, and the most a word can hold.
const PICK: u32 = 100;
const MAX_SCORE: u32 = 400;
/// Points a pick takes from every other word of the spelling.
const PENALTY: u32 = 50;
/// A word comes first with at least this many points and this many more than any other.
const LEAD_SCORE: u32 = 150;
const LEAD_MARGIN: u32 = 50;
/// A score halves in this many seconds (90 days).
const HALF_LIFE: f64 = 90.0 * 86_400.0;
/// A pick sooner than this after the last one fades nothing. Scores are whole points, so
/// rounding down would take a full point for one second.
const FADE_AFTER: i64 = 86_400;
/// 1 January 2026. An earlier time is an unset clock (a flat battery, no time sync yet):
/// nothing fades by it and it is never stored as the time of a pick.
const CLOCK_FLOOR: i64 = 1_767_225_600;
/// A word written without being picked counts once in this many seconds.
const USE_INTERVAL: i64 = 86_400;
const MAX_SPELLINGS: usize = 256;
const MAX_WORDS: usize = 4;
/// Points for a spelling saved by an earlier version, and for one waiting for its second pick.
const IMPORTED_SAVED: u32 = 300;
const IMPORTED_PENDING: u32 = 100;
/// The largest table text read; a full table is far smaller.
pub const MAX_TEXT: usize = 524_288;

/// The table came from a newer NepType and must be left as it is.
#[derive(Debug, PartialEq, Eq)]
pub struct Newer;

#[derive(Serialize, Clone, Debug, Default, PartialEq, Eq)]
struct Spelling {
    /// Unix seconds of the last counted pick.
    t: i64,
    /// Word to points. A word equal to the spelling means the Roman word as typed.
    words: BTreeMap<String, u32>,
}
impl Spelling {
    /// The word that comes first for this spelling, if one clearly leads.
    fn leading(&self) -> Option<&str> {
        let (word, top) = self.words.iter().max_by_key(|(_, score)| **score)?;
        let second = self.words.iter().filter(|(other, _)| *other != word).map(|(_, score)| *score).max().unwrap_or(0);
        (*top >= LEAD_SCORE && *top >= second + LEAD_MARGIN).then_some(word.as_str())
    }
    /// Fades every score to `now` and makes it the time of the last counted pick. Scores
    /// round down, so a pick 91 days old counts as 49. Less than a day, or an unset clock on
    /// either side, fades nothing.
    fn fade(&mut self, now: i64) {
        if now < CLOCK_FLOOR {
            return;
        }
        let elapsed = now.saturating_sub(self.t);
        if elapsed >= FADE_AFTER && self.t >= CLOCK_FLOOR {
            let factor = 0.5f64.powf(elapsed as f64 / HALF_LIFE);
            for score in self.words.values_mut() {
                *score = (f64::from(*score) * factor).floor() as u32;
            }
            self.words.retain(|_, score| *score > 0);
        }
        self.t = now;
    }
}

#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct Table {
    spellings: BTreeMap<String, Spelling>,
}

#[derive(Serialize)]
struct Stored<'a> {
    v: u64,
    spellings: &'a BTreeMap<String, Spelling>,
}

fn valid_roman(roman: &str) -> bool {
    (1..=64).contains(&roman.len()) && roman.bytes().all(|b| b.is_ascii_alphabetic())
}
fn valid_word(word: &str) -> bool {
    !word.is_empty() && word.len() <= 1024 && !word.chars().any(char::is_control)
}
/// The stored form of `word` for `roman`: the key itself when the Roman word was kept.
fn stored_word(roman: &str, word: &str) -> String {
    if word.eq_ignore_ascii_case(roman) {
        learned_key(roman)
    } else {
        word.into()
    }
}

impl Table {
    /// Reads stored text. Missing, empty or damaged text is an empty table, and single
    /// entries outside the limits are dropped. Only a newer version is refused.
    pub fn parse(text: &str) -> Result<Table, Newer> {
        let mut table = Table::default();
        if text.len() > MAX_TEXT {
            return Ok(table);
        }
        let Ok(value) = serde_json::from_str::<Value>(text) else {
            return Ok(table);
        };
        match value.get("v").and_then(Value::as_u64) {
            Some(VERSION) => {}
            Some(version) if version > VERSION => return Err(Newer),
            _ => return Ok(table),
        }
        let Some(spellings) = value.get("spellings").and_then(Value::as_object) else {
            return Ok(table);
        };
        for (key, entry) in spellings {
            let (Some(t), Some(words)) = (entry.get("t").and_then(Value::as_i64), entry.get("words").and_then(Value::as_object)) else {
                continue;
            };
            if !valid_roman(key) || learned_key(key) != *key {
                continue;
            }
            let mut kept: Vec<(&String, u32)> = words
                .iter()
                .filter_map(|(word, score)| Some((word, u32::try_from(score.as_u64()?).ok()?)))
                .filter(|(word, score)| valid_word(word) && (1..=MAX_SCORE).contains(score))
                .collect();
            kept.sort_by(|a, b| b.1.cmp(&a.1).then(a.0.cmp(b.0)));
            kept.truncate(MAX_WORDS);
            if !kept.is_empty() {
                let words = kept.into_iter().map(|(word, score)| (word.clone(), score)).collect();
                table.spellings.insert(key.clone(), Spelling { t, words });
            }
        }
        while table.spellings.len() > MAX_SPELLINGS {
            table.evict();
        }
        Ok(table)
    }
    /// The text to store. Keys are sorted, so equal tables give equal text.
    pub fn text(&self) -> String {
        serde_json::to_string(&Stored { v: VERSION, spellings: &self.spellings }).unwrap_or_default()
    }
    /// Removes the spelling used least recently; of two equally old, the alphabetically first.
    fn evict(&mut self) {
        if let Some(key) = self.spellings.iter().min_by_key(|(key, entry)| (entry.t, *key)).map(|(key, _)| key.clone()) {
            self.spellings.remove(&key);
        }
    }
    /// Counts `word` for `roman` at `now` (Unix seconds). `picked` is true when the person
    /// chose it from the suggestions, false when it was the first suggestion and was written
    /// without a pick. `first` gives the engine's own first word for a Roman spelling in the
    /// typing mode of the pick.
    pub fn pick(&mut self, roman: &str, word: &str, picked: bool, now: i64, first: &dyn Fn(&str) -> Option<String>) {
        if !valid_roman(roman) || !valid_word(word) {
            return;
        }
        let key = learned_key(roman);
        let word = stored_word(roman, word);
        let leads = self.spellings.get(&key).and_then(Spelling::leading) == Some(word.as_str());
        if !picked {
            // A use keeps the word that already comes first fresh, once a day.
            let Some(entry) = self.spellings.get_mut(&key).filter(|entry| leads && now >= CLOCK_FLOOR && now.saturating_sub(entry.t) >= USE_INTERVAL) else {
                return;
            };
            entry.fade(now);
            let score = entry.words.entry(word).or_insert(0);
            *score = (*score + PICK).clamp(LEAD_SCORE, MAX_SCORE);
            return;
        }
        let own = || first(roman).map(|value| stored_word(roman, &value));
        if !self.spellings.contains_key(&key) {
            if own().as_deref() == Some(word.as_str()) {
                return;
            }
            if self.spellings.len() >= MAX_SPELLINGS {
                self.evict();
            }
        }
        let entry = self.spellings.entry(key.clone()).or_default();
        entry.fade(now);
        for (other, score) in entry.words.iter_mut() {
            if *other != word {
                *score = score.saturating_sub(PENALTY);
            }
        }
        entry.words.retain(|other, score| *score > 0 || *other == word);
        let score = entry.words.entry(word.clone()).or_insert(0);
        // A pick of the word that already comes first never leaves it short of first place.
        *score = (*score + PICK).clamp(if leads { LEAD_SCORE } else { PICK }, MAX_SCORE);
        while entry.words.len() > MAX_WORDS {
            let weakest = entry.words.iter().filter(|(other, _)| **other != word).min_by_key(|(other, score)| (**score, *other)).map(|(other, _)| other.clone());
            match weakest {
                Some(other) => entry.words.remove(&other),
                None => break,
            };
        }
        if entry.words.len() == 1 && own().as_deref() == Some(word.as_str()) {
            self.spellings.remove(&key);
        }
    }
    /// Counts a pick of the letters as typed for `roman` in capitals. It lowers the words stored
    /// for its small letters, so they can be undone, and says nothing for the small letters.
    fn keep_capitals(&mut self, roman: &str, now: i64) {
        let key = learned_key(roman);
        let Some(entry) = self.spellings.get_mut(&key) else { return };
        entry.fade(now);
        for (_, score) in entry.words.iter_mut().filter(|(word, _)| **word != key) {
            *score = score.saturating_sub(PENALTY);
        }
        entry.words.retain(|_, score| *score > 0);
        if entry.words.is_empty() {
            self.spellings.remove(&key);
        }
    }
    /// Adds spellings saved by an earlier version. `saved` came first; `pending` waited for a
    /// second pick. A spelling already in the table is left as it is.
    pub fn import(&mut self, saved: &BTreeMap<String, String>, pending: &BTreeMap<String, String>, now: i64) {
        let mut added = HashSet::new();
        for (source, points) in [(saved, IMPORTED_SAVED), (pending, IMPORTED_PENDING)] {
            for (roman, word) in source {
                if !valid_roman(roman) || !valid_word(word) {
                    continue;
                }
                let key = learned_key(roman);
                let known = self.spellings.contains_key(&key);
                if (known && !added.contains(&key)) || (!known && self.spellings.len() >= MAX_SPELLINGS) {
                    continue;
                }
                let entry = self.spellings.entry(key.clone()).or_default();
                entry.t = now;
                if entry.words.len() < MAX_WORDS {
                    entry.words.entry(stored_word(roman, word)).or_insert(points);
                }
                added.insert(key);
            }
        }
    }
    /// The word that comes first for each spelling that has one: the map
    /// `Composer::set_preferences` and `Session::set_learned` take.
    pub fn preferences(&self) -> BTreeMap<String, String> {
        self.spellings
            .iter()
            .filter_map(|(key, entry)| Some((key.clone(), entry.leading()?.to_string())))
            .collect()
    }
}

/// The engine's own first word for a Roman spelling typed alone in `mode`, with nothing
/// learned. It follows the mode: `bus` stays `bus` in Nepali + EN and is बस in All Nepali.
pub fn own_first(roman: &str, mode: u8) -> Option<String> {
    let mut session = crate::core::Session { mode, ..Default::default() };
    session.append(roman).then(|| session.candidates().into_iter().next()).flatten()
}
impl Table {
    /// `pick` with the engine's own first word for `mode` (0 Nepali + EN, 2 All Nepali).
    /// English mode offers no words to pick, so nothing is counted there.
    ///
    /// A keyboard hands over what was typed and written as they are, so the marks a session
    /// keeps around a word (`(pani,` written `(पानी,`) are taken off both first.
    pub fn pick_in(&mut self, roman: &str, word: &str, mode: u8, picked: bool, now: i64) {
        self.pick_beside(roman, word, mode, picked, now, &MyWords::default());
    }
    /// `pick_in` with the person's own words. A spelling whose saved word comes first learns nothing.
    pub fn pick_beside(&mut self, roman: &str, word: &str, mode: u8, picked: bool, now: i64, my_words: &MyWords) {
        if mode != 1 {
            let (roman, word) = word_parts(roman, word);
            // A word in capitals shares the key of its small letters. Keeping the capitals says
            // nothing about those but that a word learned for them is not wanted, and picking
            // their own first word (NEPAL as नेपाल) says nothing either.
            let capitals = roman.len() >= 2 && all_capitals(roman);
            if my_words.first(roman, mode, None).is_some() {
                return;
            }
            if capitals && roman == word {
                if picked {
                    self.keep_capitals(roman, now);
                }
                return;
            }
            self.pick(roman, word, picked, now, &|roman| if capitals { own_first(&roman.to_ascii_lowercase(), mode) } else { own_first(roman, mode) });
        }
    }
}
/// The spelling and the word inside the marks typed around them. The marks are those
/// `Session::parts` allows around a word; a full stop may have been written as a purnabiram.
fn word_parts<'a>(roman: &'a str, word: &'a str) -> (&'a str, &'a str) {
    let (before, after) = (|c| BEFORE.contains(c), |c| AFTER.contains(c));
    let inner = roman.trim_start_matches(before).trim_end_matches(after);
    if inner.len() == roman.len() || inner.is_empty() {
        return (roman, word);
    }
    let written = word.trim_start_matches(before).trim_end_matches(after).trim_end_matches('।').trim_end_matches('\u{a0}');
    (inner, written.trim_end_matches(after))
}
/// `Table::pick_in` on stored text.
pub fn pick(table: &str, roman: &str, word: &str, mode: u8, picked: bool, now: i64) -> Result<String, Newer> {
    let mut table = Table::parse(table)?;
    table.pick_in(roman, word, mode, picked, now);
    Ok(table.text())
}
/// `Table::import` on stored text.
pub fn import(table: &str, saved: &BTreeMap<String, String>, pending: &BTreeMap<String, String>, now: i64) -> Result<String, Newer> {
    let mut table = Table::parse(table)?;
    table.import(saved, pending, now);
    Ok(table.text())
}
/// `Table::preferences` on stored text.
pub fn preferences(table: &str) -> Result<BTreeMap<String, String>, Newer> {
    Ok(Table::parse(table)?.preferences())
}
/// A `roman → word` map from a frontend, keeping only entries within the limits.
pub fn checked(values: HashMap<String, String>) -> HashMap<String, String> {
    values
        .into_iter()
        .filter(|(roman, word)| valid_roman(roman) && valid_word(word))
        .take(MAX_SPELLINGS)
        .map(|(roman, word)| (learned_key(&roman), stored_word(&roman, &word)))
        .collect()
}
