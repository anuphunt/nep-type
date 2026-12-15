//! The emoji a word names: a country's flag, an animal or a greeting.
//!
//! Words come from engine/data/emoji-words.tsv (scripts/build-emoji-words.py).
//! Only the word the keyboard will write is looked up: the chosen Nepali
//! spelling (`kukur` finds 🐶 through कुकुर), or the English word that
//! Nepali + EN keeps (`dog`). The Roman letters typed are never matched, so a
//! word that only spells like a name elsewhere (छिन for `chin`) suggests nothing.
use std::collections::HashMap;
use std::sync::OnceLock;

static WORDS: &str = include_str!("../data/emoji-words.tsv");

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

/// The emoji for `word`, the word that will be written, if it names one.
pub fn emoji(word: &str) -> Option<&'static str> {
    let word = word.trim();
    if word.is_empty() {
        return None;
    }
    // English keys are lowercase; Devanagari has no case.
    table().get(word.to_lowercase().as_str()).copied()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn written_words() {
        assert_eq!(emoji("नेपाल"), Some("🇳🇵"));
        assert_eq!(emoji("कुकुर"), Some("🐶"));
        assert_eq!(emoji("nepal"), Some("🇳🇵"));
        assert_eq!(emoji("Dog"), Some("🐶"));
        assert_eq!(emoji("नमस्ते"), Some("🙏"));
    }

    #[test]
    fn nothing_for_other_words() {
        assert_eq!(emoji("म"), None);
        assert_eq!(emoji(""), None);
        // Roman letters are never looked up through their spellings.
        assert_eq!(emoji("kukur"), None);
        // Everyday words that are also names in the source.
        assert_eq!(emoji("chad"), None);
        assert_eq!(emoji("चाड"), None);
        assert_eq!(emoji("rat"), None);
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
