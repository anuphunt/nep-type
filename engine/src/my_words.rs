//! My words: the person's own list of Roman spellings and what NepType writes for them.
//!
//! A frontend stores the list as text on the device, hands it over for each change and passes
//! the words back with each request. A saved word never fades and is never dropped to make room.
use crate::core::native;
use crate::signals;
use crate::{fallback, learning};
use serde::{Deserialize, Serialize};
use serde_json::Value;
use std::collections::BTreeMap;

/// The stored format this engine reads and writes.
pub const VERSION: u64 = 1;
pub const MAX_WORDS: usize = 500;
/// The most letters in a spelling, and characters in a saved word.
pub const MAX_LENGTH: usize = 64;
/// Fewest letters of a saved spelling that a Nepali ending is read after, as for `compound`.
const MIN_STEM: usize = 3;
/// The largest list text read; a full list is far smaller.
const MAX_TEXT: usize = 524_288;

/// The list came from a newer NepType and must be left as it is.
#[derive(Debug, PartialEq, Eq)]
pub struct Newer;

/// Why a word was not saved.
#[derive(Debug, PartialEq, Eq)]
pub enum Problem {
    /// The spelling is not ASCII letters only.
    Spelling,
    /// The saved word is empty or has a line break or another control character.
    Word,
    /// The spelling or the saved word is longer than `MAX_LENGTH`.
    Long,
    /// The spelling has another saved word, given here.
    Exists(String),
    Full,
}
impl Problem {
    pub fn name(&self) -> &'static str {
        match self {
            Problem::Spelling => "spelling",
            Problem::Word => "word",
            Problem::Long => "long",
            Problem::Exists(_) => "exists",
            Problem::Full => "full",
        }
    }
}

/// The entry for the letters typed.
#[derive(Debug, PartialEq, Eq)]
pub struct Match {
    /// The spelling the entry is saved under.
    pub key: String,
    /// What is written, with the ending when one was typed.
    pub word: String,
    pub ending: Option<&'static str>,
}

/// Spelling in small letters to saved word. A word equal to its spelling means the letters
/// as they were typed.
#[derive(Clone, Debug, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct MyWords(BTreeMap<String, String>);

#[derive(Serialize)]
struct Stored<'a> {
    v: u64,
    words: &'a MyWords,
}

fn checked_entry(roman: &str, word: &str) -> Result<(String, String), Problem> {
    let (roman, word) = (roman.trim(), word.trim());
    if roman.is_empty() || !roman.bytes().all(|b| b.is_ascii_alphabetic()) {
        return Err(Problem::Spelling);
    }
    if word.is_empty() || word.chars().any(char::is_control) {
        return Err(Problem::Word);
    }
    if roman.len() > MAX_LENGTH || word.chars().count() > MAX_LENGTH {
        return Err(Problem::Long);
    }
    Ok((roman.to_ascii_lowercase(), word.into()))
}

impl MyWords {
    /// Reads stored text. Missing, empty or damaged text is an empty list, and single entries
    /// outside the limits are dropped. Only a newer version is refused.
    pub fn parse(text: &str) -> Result<MyWords, Newer> {
        if text.len() > MAX_TEXT {
            return Ok(MyWords::default());
        }
        let Ok(value) = serde_json::from_str::<Value>(text) else {
            return Ok(MyWords::default());
        };
        match value.get("v").and_then(Value::as_u64) {
            Some(VERSION) => Ok(MyWords::checked(&value["words"])),
            Some(version) if version > VERSION => Err(Newer),
            _ => Ok(MyWords::default()),
        }
    }
    /// A `spelling → word` map, keeping only entries within the limits.
    pub fn checked(values: &Value) -> MyWords {
        let entries = values.as_object().into_iter().flatten();
        MyWords(entries.filter_map(|(roman, word)| checked_entry(roman, word.as_str()?).ok()).take(MAX_WORDS).collect())
    }
    /// The text to store. Spellings are sorted, so equal lists give equal text.
    pub fn text(&self) -> String {
        serde_json::to_string(&Stored { v: VERSION, words: self }).unwrap_or_default()
    }
    pub fn is_empty(&self) -> bool {
        self.0.is_empty()
    }
    /// The entries, in alphabetical order of their spellings.
    pub fn entries(&self) -> impl Iterator<Item = (&str, &str)> {
        self.0.iter().map(|(roman, word)| (roman.as_str(), word.as_str()))
    }
    /// Removes the entry `remove` and saves `word` for `roman`, as one change: with a problem
    /// the list stays as it was. Another word saved for the spelling is only replaced with
    /// `replace`.
    pub fn change(&mut self, remove: Option<&str>, set: Option<(&str, &str)>, replace: bool) -> Result<(), Problem> {
        let mut words = self.0.clone();
        if let Some(roman) = remove {
            words.remove(&roman.to_ascii_lowercase());
        }
        if let Some((roman, word)) = set {
            let (key, word) = checked_entry(roman, word)?;
            match words.get(&key) {
                Some(present) if *present != word && !replace => return Err(Problem::Exists(present.clone())),
                None if words.len() >= MAX_WORDS => return Err(Problem::Full),
                _ => {}
            }
            words.insert(key, word);
        }
        self.0 = words;
        Ok(())
    }

    /// The saved word for `letters`, or the longest saved spelling in them that a Nepali
    /// ending follows, with that ending.
    pub fn find(&self, letters: &str) -> Option<Match> {
        if self.0.is_empty() || !letters.bytes().all(|b| b.is_ascii_alphabetic()) {
            return None;
        }
        let lower = letters.to_ascii_lowercase();
        let written = |key: &str, word: &String| if word == key { letters[..key.len()].to_string() } else { word.clone() };
        if let Some(word) = self.0.get(&lower) {
            return Some(Match { word: written(&lower, word), key: lower, ending: None });
        }
        (MIN_STEM..lower.len()).rev().find_map(|at| {
            let (key, rest) = lower.split_at(at);
            let word = self.0.get(key)?;
            let ending = fallback::ending(rest)?;
            Some(Match { key: key.into(), word: written(key, word) + ending, ending: Some(ending) })
        })
    }
    /// The saved word that comes first for `letters` in `mode`. A saved word with an ending
    /// does not when the letters are a word of their own (janma is जन्म, not jan + मा), unless it
    /// is the word `learned` for them.
    pub fn first(&self, letters: &str, mode: u8, learned: Option<&str>) -> Option<String> {
        self.find(letters).filter(|found| learned == Some(found.word.as_str()) || !own_word(letters, found, mode)).map(|found| found.word)
    }
    /// Puts the saved word for `letters` at its place among `values`: first, or second after
    /// a word of its own, unless it is the word `learned` for these letters, or, with `taken_up`,
    /// after the word that was already in the text. Says whether it comes first.
    pub(crate) fn place(&self, letters: &str, mode: u8, taken_up: bool, learned: Option<&str>, values: &mut Vec<String>) -> bool {
        let Some(found) = self.find(letters) else { return false };
        let at = usize::from(taken_up || learned != Some(found.word.as_str()) && own_word(letters, &found, mode));
        if at == 1 && values.first() == Some(&found.word) {
            return false;
        }
        values.retain(|value| *value != found.word);
        values.insert(at.min(values.len()), found.word);
        at == 0
    }
    /// The entry that `written`, a word in the text, came from: a saved word, one with a Nepali
    /// ending, or one part of a saved word with spaces. Words joined by marks are read one by one.
    pub fn entry_written(&self, written: &str) -> Option<(&str, &str)> {
        let joined = |c: char| !(c.is_alphanumeric() || native(c.encode_utf8(&mut [0; 4])) || ['\u{200c}', '\u{200d}'].contains(&c)) || c == '।';
        let whole = written.trim();
        let found = |written: &str| {
            self.entries().find(|(key, word)| {
                let same = |part: &str| {
                    let rest = if word == key {
                        written.get(..part.len()).filter(|start| start.eq_ignore_ascii_case(part)).map(|_| &written[part.len()..])
                    } else {
                        written.strip_prefix(part)
                    };
                    !part.is_empty() && rest.is_some_and(|rest| rest.is_empty() || key.len() >= MIN_STEM && fallback::is_ending(rest))
                };
                same(word) || word.split(joined).any(|part| part.len() < word.len() && same(part))
            })
        };
        std::iter::once(whole).chain(whole.split(joined)).filter(|part| !part.is_empty()).find_map(found)
    }
    /// The entry the word typed as `roman` comes from, with the marks and joined words a
    /// keyboard keeps around it.
    pub fn entry_typed(&self, roman: &str, mode: u8) -> Option<(&str, &str)> {
        let mut session = crate::core::Session { mode: if mode == 1 { 0 } else { mode }, my_words: self.clone(), ..Default::default() };
        session.append(roman);
        let last = session.word()?;
        // Words typed before the last one, joined to it by marks (neptype,ramro).
        let before = roman.split(|c: char| !c.is_ascii_alphabetic());
        let found = std::iter::once(last.as_str()).chain(before).find_map(|letters| self.find(letters))?;
        self.0.get_key_value(&found.key).map(|(key, word)| (key.as_str(), word.as_str()))
    }
}

/// Whether letters read as a saved spelling and an ending are a word without it: the engine's
/// own first word for them is a common Nepali or an English word that does not end in the ending.
fn own_word(letters: &str, found: &Match, mode: u8) -> bool {
    let Some(ending) = found.ending else { return false };
    let key = letters.to_ascii_lowercase();
    learning::own_first(letters, if mode == 1 { 0 } else { mode })
        .is_some_and(|first| !first.ends_with(ending) && if native(&first) { signals::common(&key, &first) } else { signals::english(&key) })
}
