use neptype_engine::{core::*, dictionary::Dictionaries, fallback};

fn first(roman: &str) -> String {
    candidates(roman).into_iter().find(|s| native(s)).unwrap()
}

#[test]
fn inventory_lookup_matches_exact_words_and_prefixes() {
    let d = Dictionaries::shared();
    for word in ["घर", "पानी", "नेपाल", "इतिहासलाई"] {
        assert!(d.spelled(word), "{word}");
        assert!(d.spelling_starts(word), "{word}");
    }
    assert!(d.spelling_starts("इतिहासला"));
    assert!(!d.spelled("इतिहासला"));
    assert!(!d.spelled("क्ष्क्ष्क्ष"));
    assert!(!d.spelling_starts("क्ष्क्ष्क्ष"));
}

#[test]
fn words_without_an_entry_offer_known_spellings_after_the_plain_reading() {
    for (roman, nepali) in [
        ("vibhagharulai", "विभागहरूलाई"),
        ("jawaharlal", "जवाहरलाल"),
        ("jagdalpur", "जगदलपुर"),
        ("wyapta", "व्याप्त"),
    ] {
        assert!(Dictionaries::shared().intentional(roman).iter().all(|s| s != nepali), "{roman} now has an entry");
        let values = candidates(roman);
        assert_eq!(first(roman), phonetic(roman), "{roman}");
        assert!(values.iter().take(6).any(|s| s == nepali), "{roman}: {values:?}");
    }
}

#[test]
fn plain_readings_are_not_displaced_by_misspellings_in_the_word_list() {
    for (roman, nepali) in [("vyakta", "व्यक्त"), ("kartavya", "कर्तव्य"), ("utpanna", "उत्पन्न"), ("yadyapi", "यद्यपि"), ("shiksha", "शिक्ष")] {
        assert_eq!(first(roman), nepali, "{roman}");
    }
}

#[test]
fn covered_words_gain_known_alternatives() {
    // The dictionary's own entry stays first; the standard spelling is added after it.
    let values = candidates("itihaslai");
    assert_eq!(values[0], Dictionaries::shared().intentional("itihaslai")[0]);
    assert!(values[..3].contains(&"इतिहासलाई".to_string()), "{values:?}");
}

#[test]
fn several_alternatives_are_offered() {
    for roman in ["itihaslai", "jawaharlal", "zzyzxq"] {
        let nepali = candidates(roman).into_iter().filter(|s| native(s)).count();
        assert!(nepali >= 3, "{roman}: {nepali}");
        assert_eq!(candidates(roman).last().unwrap(), roman);
    }
}

#[test]
fn clean_readings_win_when_the_inventory_lacks_the_word() {
    // None of these everyday words is in the bundled inventory.
    for (roman, nepali) in [("saat", "सात"), ("momo", "मोमो"), ("kukur", "कुकुर"), ("garne", "गर्ने"), ("bujhnu", "बुझ्नु")] {
        assert_eq!(first(roman), nepali, "{roman}");
    }
}

#[test]
fn unsupported_input_gets_no_suggestions() {
    assert!(fallback::suggestions("", false).is_empty());
    assert!(fallback::suggestions("Ghar", false).is_empty());
    assert!(fallback::suggestions("ghar2", false).is_empty());
    assert!(fallback::suggestions(&"a".repeat(41), false).is_empty());
}

#[test]
fn long_words_stay_fast() {
    let start = std::time::Instant::now();
    for roman in ["prashikshakharumadhyebata", "antarrashtriyakaranharulai", "qwrtypsdfghjklzxcvbnmqwrtypsdfghjklzxcvb"] {
        fallback::suggestions(roman, false);
    }
    assert!(start.elapsed().as_millis() < 500, "{:?}", start.elapsed());
}
