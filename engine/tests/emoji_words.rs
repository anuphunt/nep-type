//! Typing a country or an animal suggests its emoji (issue 105), through the
//! word as typed or its first Nepali spellings, in both Nepali modes.
use neptype_engine::{core, dispatch};
use serde_json::json;

fn spellings(roman: &str, mode: u8) -> Vec<String> {
    core::Session { roman: roman.into(), mode, ..Default::default() }.candidates()
}

fn emoji(roman: &str, mode: u8) -> Option<String> {
    let found = dispatch(&json!({"op": "emoji", "source": roman, "candidates": spellings(roman, mode)})).unwrap();
    found.as_str().map(String::from)
}

#[test]
fn countries_and_animals() {
    let words = [
        ("nepal", "🇳🇵"), ("bharat", "🇮🇳"), ("japan", "🇯🇵"), ("qatar", "🇶🇦"), ("malaysia", "🇲🇾"),
        ("amerika", "🇺🇸"), ("dog", "🐶"), ("kukur", "🐶"), ("biralo", "🐱"), ("hatti", "🐘"),
        ("bagh", "🐯"), ("gai", "🐮"), ("bandar", "🐵"), ("machha", "🐟"), ("kukhura", "🐔"),
        ("ghoda", "🐴"), ("bhalu", "🐻"), ("elephant", "🐘"),
    ];
    let mut missed = vec![];
    for (typed, wanted) in words {
        for mode in [0, 2] {
            let found = emoji(typed, mode);
            if found.as_deref() != Some(wanted) {
                missed.push(format!("{typed} (mode {mode}): {found:?}, spellings {:?}", spellings(typed, mode)));
            }
        }
    }
    assert!(missed.is_empty(), "{missed:#?}");
}

#[test]
fn everyday_words_suggest_none() {
    for typed in ["ma", "ghar", "khana", "janchu", "rat", "chad", "mali", "ramro", "office"] {
        for mode in [0, 2] {
            assert_eq!(emoji(typed, mode), None, "{typed} mode {mode}");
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
