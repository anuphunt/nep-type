//! The emoji a typed word names: a country's flag or an animal.
//!
//! Words come from engine/data/emoji-words.tsv (scripts/build-emoji-words.py).
//! A Roman word is looked up as typed (`dog`, `nepal`) and through its first
//! Nepali spellings, so `kukur` finds 🐶 through कुकुर.
use std::collections::HashMap;
use std::sync::OnceLock;

static WORDS: &str = include_str!("../data/emoji-words.tsv");

/// How many of the word's spellings are looked at, best first. Spellings further
/// down are guesses, and an emoji for one of them would not be what was typed.
const SPELLINGS: usize = 3;

fn table() -> &'static HashMap<&'static str, &'static str> {
    static TABLE: OnceLock<HashMap<&'static str, &'static str>> = OnceLock::new();
    TABLE.get_or_init(|| {
        WORDS
            .lines()
            .filter(|line| !line.is_empty() && !line.starts_with('#'))
            .filter_map(|line| line.split_once('\t'))
            .collect()
    })
}

/// The emoji for `typed` or one of its first `spellings`, if it names one.
pub fn emoji(typed: &str, spellings: &[String]) -> Option<&'static str> {
    let words = table();
    let typed = typed.trim().to_lowercase();
    if typed.is_empty() {
        return None;
    }
    std::iter::once(typed.as_str())
        .chain(spellings.iter().take(SPELLINGS).map(|s| s.trim()))
        .find_map(|word| words.get(word).copied())
}

#[cfg(test)]
mod tests {
    use super::*;

    fn s(values: &[&str]) -> Vec<String> {
        values.iter().map(|v| v.to_string()).collect()
    }

    #[test]
    fn english_and_roman_words() {
        assert_eq!(emoji("nepal", &[]), Some("🇳🇵"));
        assert_eq!(emoji("Dog", &[]), Some("🐶"));
        assert_eq!(emoji("kukur", &s(&["कुकुर"])), Some("🐶"));
        assert_eq!(emoji("bharat", &s(&["भरत", "भारत"])), Some("🇮🇳"));
    }

    #[test]
    fn nothing_for_other_words() {
        assert_eq!(emoji("ma", &s(&["म"])), None);
        assert_eq!(emoji("", &s(&["कुकुर"])), None);
        // Everyday words that are also names in the source.
        assert_eq!(emoji("chad", &s(&["चाड"])), None);
        assert_eq!(emoji("rat", &s(&["रात"])), None);
    }

    #[test]
    fn only_the_first_spellings() {
        assert_eq!(emoji("x", &s(&["क", "ख", "ग", "कुकुर"])), None);
    }

    #[test]
    fn every_line_is_a_word_and_one_emoji() {
        for line in WORDS.lines().filter(|l| !l.starts_with('#')) {
            let (word, emoji) = line.split_once('\t').expect(line);
            assert!(!word.is_empty() && !word.contains(' '), "{line}");
            assert!(!emoji.is_empty() && !emoji.contains('\t'), "{line}");
            assert!(!emoji.is_ascii(), "{line}");
        }
        assert!(table().len() > 400);
    }
}
