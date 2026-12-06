//! The trusted word list (Nepali Wikipedia word counts) and how it orders suggestions.
//! Examples are not taken from evaluation/realtext.
use neptype_engine::{core, dictionary::Dictionaries, fallback};

#[test]
fn trusted_list_lookups() {
    let d = Dictionaries::shared();
    assert!(d.frequency("नगरपालिका") > 100);
    assert_eq!(d.frequency("ङ्र्पालिक"), 0);
    assert!(d.trusted_starts("नगरपा"));
    assert!(!d.trusted_starts("ङ्र्पा"));
    let header = neptype_engine::dictionary::TRUSTED.lines().next().unwrap();
    assert!(header.starts_with("# ") && header.contains("CC BY-SA 4.0"));
}

#[test]
fn common_words_go_before_generated_misspellings() {
    assert_eq!(core::candidates("pranaam")[0], "प्रणाम");
    assert_eq!(core::candidates("ngrpaalika")[0], "नगरपालिका");
    // A generated entry that is itself a more frequent common word keeps first place.
    assert_eq!(core::candidates("bhaisakeko")[0], "भइसकेको");
}

#[test]
fn reviewed_entries_still_win() {
    let d = Dictionaries::shared();
    for key in ["ma", "pani", "ko", "chha"] {
        let reviewed = d.lexicon.get(key).unwrap();
        assert_eq!(core::candidates(key)[0], reviewed[0], "{key}");
        assert_eq!(core::promoted(key), None);
    }
}

#[test]
fn unknown_words_keep_the_plain_reading() {
    // Nothing common to promote: the letter-by-letter reading stays first.
    assert_eq!(fallback::trusted_ranked("xqzv", &fallback::WEIGHTS).len(), 0);
    assert_eq!(core::candidates("xqzv")[0], core::phonetic("xqzv"));
}

#[test]
fn letters_and_spelled_out_sounds_keep_the_typing_rules() {
    // Short inputs are letters or syllables: a is अ, aa is आ.
    for (roman, nepali) in [("ka", "क"), ("ya", "य"), ("ha", "ह"), ("am", "अम"), ("ghi", "घि")] {
        let first = core::candidates(roman).into_iter().find(|c| core::native(c)).unwrap();
        assert_eq!(first, nepali, "{roman}");
    }
    // A typed ii, uu or doubled consonant is never undone to reach a common word.
    assert!(core::candidates("ghuu")[0].contains('ू'));
    assert!(core::candidates("kk")[0].contains('्'));
}

#[test]
fn generated_entries_need_strong_evidence_to_move() {
    // आएँ (I came) is rare in Wikipedia and आएन (did not come) is not much more common;
    // the meaning must not flip on weak evidence.
    assert_eq!(core::candidates("aaen")[0], "आएँ");
}

#[test]
fn audited_entries_put_the_correct_spelling_first() {
    // Corrections from evaluation/wordlist/audit_corrections.py (stray visarga,
    // abbreviation sign, spellings absent from the word list); the old spelling stays.
    for (roman, right, old) in [("anchal", "अञ्चल", "अञ्चलः"), ("ji", "जी", "जी॰"), ("adhikaar", "अधिकार", "अंधिकार"), ("sambhaw", "सम्भव", "शम्भव")] {
        let values = core::candidates(roman);
        assert_eq!(values.iter().find(|c| core::native(c)).unwrap(), right, "{roman}");
        assert!(values.contains(&old.to_string()), "{roman}: {values:?}");
    }
    // First-person verbs, which Wikipedia rarely has, were left alone.
    assert_eq!(core::candidates("pade").iter().find(|c| core::native(c)).unwrap(), "पढेँ");
}

#[test]
fn endings_typed_joined_to_a_known_word() {
    // Our own examples; none is in the test sets or the Nepalipi benchmark.
    for (roman, nepali) in [("nadiharuma", "नदीहरूमा"), ("pahadmathi", "पहाडमाथि"), ("gaunharubata", "गाउँहरूबाट")] {
        let first = core::candidates(roman).into_iter().find(|c| core::native(c)).unwrap();
        assert_eq!(first, nepali, "{roman}");
    }
    // The stem must be an ordinary reading: "maguma" is not read as माग (u dropped) + मा.
    assert_ne!(fallback::compound("maguma").as_deref(), Some("मागमा"));
    // A reviewed spelling of the whole word still wins.
    assert_eq!(core::candidates("hajurama")[0], "हजुरआमा");
}
