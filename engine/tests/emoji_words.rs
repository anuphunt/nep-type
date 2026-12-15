//! Typing a country, an animal or नमस्ते suggests its emoji (issue 105). The
//! emoji comes from the word Space would write, the first spelling, in both
//! Nepali modes, never from the Roman letters.
use neptype_engine::{core, dispatch};
use serde_json::json;

fn spellings(roman: &str, mode: u8) -> Vec<String> {
    core::Session { roman: roman.into(), mode, ..Default::default() }.candidates()
}

fn written(roman: &str, mode: u8) -> String {
    spellings(roman, mode).into_iter().next().unwrap_or_else(|| roman.into())
}

fn emoji(roman: &str, mode: u8) -> Option<String> {
    let found = dispatch(&json!({"op": "emoji", "source": written(roman, mode)})).unwrap();
    found.as_str().map(String::from)
}

#[test]
fn countries_animals_and_greeting() {
    let words = [
        ("nepal", "🇳🇵"), ("japan", "🇯🇵"), ("malaysia", "🇲🇾"), ("kukur", "🐶"),
        ("biralo", "🐱"), ("hatti", "🐘"), ("bagh", "🐯"), ("gai", "🐮"), ("machha", "🐟"),
        ("kukhura", "🐔"), ("bhalu", "🐻"), ("namaste", "🙏"),
    ];
    let mut missed = vec![];
    for (typed, wanted) in words {
        for mode in [0, 2] {
            let found = emoji(typed, mode);
            if found.as_deref() != Some(wanted) {
                missed.push(format!("{typed} (mode {mode}): {found:?}, written {}", written(typed, mode)));
            }
        }
    }
    assert!(missed.is_empty(), "{missed:#?}");
}

#[test]
fn english_words_kept_in_nepali_and_english() {
    for (word, wanted) in [("dog", "🐶"), ("elephant", "🐘")] {
        let found = dispatch(&json!({"op": "emoji", "source": word})).unwrap();
        assert_eq!(found.as_str(), Some(wanted), "{word}");
    }
}

#[test]
fn everyday_words_suggest_none() {
    // chin, bheda and ghana are first written छिन, भेद and घना, which name nothing.
    for typed in ["ma", "ghar", "khana", "janchu", "rat", "chad", "mali", "ramro", "office", "chin", "bheda", "ghana"] {
        for mode in [0, 2] {
            assert_eq!(emoji(typed, mode), None, "{typed} mode {mode}: {}", written(typed, mode));
        }
    }
}

#[test]
fn spellings_keep_their_order() {
    // The emoji comes from a separate request, so the word suggestions never change.
    for typed in ["kukur", "nepal", "dog"] {
        let before = spellings(typed, 0);
        let _ = emoji(typed, 0);
        assert_eq!(spellings(typed, 0), before);
    }
}
