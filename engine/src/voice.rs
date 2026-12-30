//! What a voice transcript becomes in a document. Latin words in a transcript are English the
//! person said, so nothing here reads them as Roman Nepali.
use crate::core::*;
use std::collections::HashMap;

/// Flag: write 0–9 as ०–९ in All Nepali mode. Bits 0 and 1 are those of `voice_words`.
pub const NEPALI_DIGITS: u32 = 4;
/// Flag: "Space before ।", in both Nepali modes.
pub const PURNABIRAM_SPACE: u32 = 8;
const LONGEST: usize = 65_536;

#[derive(Debug, PartialEq, Eq)]
pub struct Voiced {
    /// The text to insert, with its spaces.
    pub text: String,
    /// The same with the transcript's own words, when a word was changed.
    pub original: Option<String>,
}

/// `raw` as it goes between `before` and `after`. None when nothing was said or it is too long.
pub fn text(raw: &str, before: &str, after: &str, mode: u8, flags: u32) -> Option<Voiced> {
    if raw.len() > LONGEST {
        return None;
    }
    let said = raw.split_whitespace().collect::<Vec<_>>().join(" ");
    if said.is_empty() {
        return None;
    }
    let mut words = crate::voice_words::rewrite(&said, mode, flags);
    if mode == 2 {
        words = in_nepali_letters(&words);
    }
    let changed = words != said;
    if mode != 1 && flags & NEPALI_DIGITS != 0 {
        words = nepali_digits(&words);
    }
    let left = if space_before(before) { " " } else { "" };
    let right = if space_after(after) { " " } else { "" };
    let marked = |words: &str| if mode != 1 && flags & PURNABIRAM_SPACE != 0 { space_purnabirams(words) } else { words.into() };
    let spaced = |words: &str| format!("{left}{}{right}", marked(words));
    Some(Voiced { text: spaced(&words), original: changed.then(|| spaced(&said)) })
}

/// English words in the Nepali spelling typing gives them in All Nepali mode.
fn in_nepali_letters(said: &str) -> String {
    let mut out = said.to_owned();
    // Typing keeps iPhone as it is; said aloud it is a word like any other.
    let word = |token: &Token| !token.literal || token.text.chars().all(|c| c.is_ascii_alphabetic());
    for token in tokens(said).into_iter().rev().filter(word) {
        if let Some(word) = english_spelling(&token.text.to_lowercase()) {
            out.replace_range(byte_at(said, token.start)..byte_at(said, token.end), word);
        }
    }
    out
}

fn space_before(before: &str) -> bool {
    let mut back = before.chars().rev();
    match back.next() {
        None | Some('(' | '[' | '{' | '“' | '‘' | '«') => false,
        // A straight quote opens where a word could start.
        Some('"' | '\'') => back.next().is_some_and(|c| !c.is_whitespace() && !"([{".contains(c)),
        Some(c) => !c.is_whitespace(),
    }
}
fn space_after(after: &str) -> bool {
    after.chars().next().is_none_or(|c| !c.is_whitespace() && !")]}”’»।॥.,!?;:…\"'".contains(c))
}

/// The last `voice` insertion, while nothing else was edited.
#[derive(Clone, Debug, serde::Serialize, serde::Deserialize)]
pub struct Insertion {
    start: usize,
    end: usize,
    restore: String,
}

/// What a frontend needs to know after a voice action. The caret counts UTF-16 units.
pub struct Inserted {
    pub caret: usize,
    pub restore: Option<String>,
}

impl Composer {
    /// Puts a transcript in place of the text from `caret` to `selection_end`, as one undo step.
    pub fn voice(&mut self, raw: &str, flags: u32, caret: usize, selection_end: usize) -> Option<Inserted> {
        let source = &self.current.source;
        let (from, to) = (byte_at(source, caret), byte_at(source, selection_end.max(caret)));
        let (start, end) = (units(&source[..from]), units(&source[..to]));
        // The document keeps 0-9; the pad shows its digits by its own setting.
        let flags = flags & !(NEPALI_DIGITS | PURNABIRAM_SPACE) | if self.purnabiram_space { PURNABIRAM_SPACE } else { 0 };
        let voiced = text(raw, &source[..from], &source[to..], self.current.mode, flags)?;
        let caret = self.insert_voice(start, end, &voiced.text);
        self.voice_insertion = voiced.original.clone().map(|restore| Insertion { start, end: caret, restore });
        Some(Inserted { caret, restore: voiced.original })
    }

    /// Puts the transcript's own words back, as one undo step, if nothing was edited since.
    pub fn voice_restore(&mut self) -> Option<Inserted> {
        let Insertion { start, end, restore } = self.voice_insertion.take()?;
        Some(Inserted { caret: self.insert_voice(start, end, &restore), restore: None })
    }

    /// Replaces a range and keeps the new Latin words as they are. Returns its new end.
    fn insert_voice(&mut self, start: usize, end: usize, text: &str) -> usize {
        self.checkpoint();
        let new_end = start + units(text);
        let old = tokens(&self.current.source);
        let ends = |at: &usize| old.iter().find(|token| token.start == *at).map(|token| token.end);
        // By position alone: a word that is dictated too must not cost a typed one its choice.
        let shift = |map: &HashMap<usize, String>| -> HashMap<usize, String> {
            map.iter()
                .filter_map(|(at, value)| {
                    let kept = if *at >= end { Some(at - end + new_end) } else { ends(at).filter(|e| *e <= start).map(|_| *at) };
                    kept.map(|at| (at, value.clone()))
                })
                .collect()
        };
        self.current.overrides = shift(&self.current.overrides);
        self.current.applied_spellings = shift(&self.current.applied_spellings);
        self.current.applied_words = shift(&self.current.applied_words);
        self.current.voice_words = shift(&self.current.voice_words);
        let source = &self.current.source;
        self.current.source = format!("{}{text}{}", &source[..byte_at(source, start)], &source[byte_at(source, end)..]);
        let spoken = tokens(text).into_iter().filter(|token| !token.literal);
        self.current.voice_words.extend(spoken.map(|token| (start + token.start, token.text)));
        // A mark typed next takes this space's place, as after a chosen word. Before a word it is
        // the only space between the two and stays.
        self.automatic_space = (text.ends_with(' ') && ends_word(&self.current.source, new_end)).then(|| new_end - 1);
        new_end
    }
}

/// Dictated words after an edit: each moves with its letters and is dropped when one of them
/// was changed or removed. The text alone does not always say where the edit was (a second "ma"
/// before or after a first); `caret`, its place after the edit, does.
pub(crate) fn words_after_edit(old: &str, new: &str, words: &HashMap<usize, String>, caret: Option<usize>) -> HashMap<usize, String> {
    if words.is_empty() {
        return HashMap::new();
    }
    let a: Vec<u16> = old.encode_utf16().collect();
    let b: Vec<u16> = new.encode_utf16().collect();
    let shortest = a.len().min(b.len());
    let prefix = |most: usize| a.iter().zip(&b).take(most).take_while(|(a, b)| a == b).count();
    let suffix = |most: usize| a.iter().rev().zip(b.iter().rev()).take(most).take_while(|(a, b)| a == b).count();
    let moved = |before: usize, after: usize| -> HashMap<usize, String> {
        words
            .iter()
            .filter_map(|(at, word)| {
                let at = if at + units(word) <= before {
                    *at
                } else if *at >= a.len() - after {
                    at + b.len() - a.len()
                } else {
                    return None;
                };
                Some((at, word.clone()))
            })
            .collect()
    };
    if let Some(caret) = caret.filter(|caret| *caret <= b.len()) {
        let after = b.len() - caret;
        if after <= a.len() && suffix(after) == after {
            return moved(prefix(shortest - after.min(shortest)), after);
        }
    }
    let before = prefix(shortest);
    let first = moved(before, suffix(shortest - before));
    let after = suffix(shortest);
    let second = moved(prefix(shortest - after), after);
    if second.len() > first.len() { second } else { first }
}
