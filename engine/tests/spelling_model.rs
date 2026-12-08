use neptype_engine::core::*;
use std::collections::HashMap;

fn first(roman: &str) -> String {
    candidates(roman).into_iter().find(|s| native(s)).unwrap()
}
fn typed(roman: &str, mode: u8) -> Vec<String> {
    Session { roman: roman.into(), mode, ..Default::default() }.candidates()
}

#[test]
fn words_no_list_covers_use_the_spelling_model() {
    // Letter by letter these are जग्दल्पुर and सर्वसधरन्सम्मले.
    assert_eq!(first("jagdalpur"), "जगदलपुर");
    assert_eq!(first("sarwasadharansammale"), "सर्वसाधारणसम्मले");
    // The letter-by-letter reading stays within the first few choices.
    assert!(candidates("jagdalpur").iter().take(4).any(|c| c == &phonetic("jagdalpur")));
}

#[test]
fn the_model_never_undoes_what_was_typed() {
    // A typed ii or uu is a long vowel, whatever the model or a word list prefers.
    assert_eq!(first("bhii"), "भी");
    assert!(first("ghuu").contains('ू'));
    // Chat spellings (x for छ) and letters that are no word keep the typing rules.
    assert_eq!(first("garxas"), "गर्छस");
    assert_eq!(first("gaphai"), "गफै");
    assert_eq!(first("xqzv"), phonetic("xqzv"));
    // A single spelled-out syllable is not a word to respell.
    assert_eq!(first("kshtra"), "क्ष्त्र");
    // No suggestion is an impossible spelling (a vowel sign after a halant).
    for roman in ["gaphai", "zxcvb", "qwrtp"] {
        for c in candidates(roman) {
            assert!(!c.contains("्ै") && !c.contains("््"), "{roman}: {c}");
        }
    }
}

#[test]
fn a_common_word_is_not_a_loose_reading_of_other_letters() {
    // ark is not एक and nurses is not नर्स, however common those words are.
    assert_ne!(typed("ark", 2)[0], "एक");
    assert_ne!(typed("nurses", 2)[0], "नर्स");
    assert_ne!(typed("juices", 2)[0], "जुस");
    assert_ne!(typed("uses", 2)[0], "उस");
    // An English name keeps its usual Nepali spelling; a short word stays unambiguous.
    assert_eq!(typed("michael", 2)[0], "माइकल");
    assert_eq!(typed("bag", 2)[0], "ब्याग");
    // A plain reading that is itself a common word stays first.
    assert_eq!(first("feri"), "फेरि");
}

#[test]
fn all_nepali_mode_lists_nepali_spellings_before_the_roman_letters() {
    for roman in ["jagdalpur", "sarwasadharansammale", "ghar"] {
        let choices = typed(roman, 2);
        assert_eq!(choices.last().map(String::as_str), Some(roman), "{roman}: {choices:?}");
        assert!(choices[..choices.len() - 1].iter().all(|c| native(c)), "{roman}: {choices:?}");
    }
}

#[test]
fn an_english_word_in_a_nepali_sentence_is_written_as_it_is_alone() {
    for (roman, nepali) in [("ma bus ma chu", "म बस मा छु"), ("ma train ma chu", "म ट्रेन मा छु")] {
        assert_eq!(render(roman, 2, &HashMap::new()).text, nepali, "{roman}");
    }
}

#[test]
fn the_common_spelling_of_a_word_goes_first() {
    // A nasal vowel is rarely typed out; Nepali text spells these with a chandrabindu.
    assert_eq!(first("thau"), "ठाउँ");
    assert_eq!(first("hidna"), "हिँड्न");
    assert_eq!(first("sunauda"), "सुनाउँदा");
    // Two spellings of one word: the one Nepali text uses far more.
    assert_eq!(first("najikko"), "नजिकको");
    assert_eq!(first("samuhik"), "सामूहिक");
    // Another word is never taken for a spelling of this one.
    assert_eq!(first("phooleko"), "फूलेको");
    assert_eq!(first("mitraharumadhye"), "मित्रहरूमध्ये");
    // Verb forms no list holds are written with ए after a vowel.
    assert_eq!(first("sukayeka"), "सुकाएका");
    // Everyday words before their formal look-alikes.
    assert_eq!(first("saman"), "सामान");
    assert_eq!(first("dhan"), "धान");
}

#[test]
fn past_verbs_of_r_stems_use_the_half_ra() {
    assert_eq!(first("garyo"), "गर्\u{200d}यो");
    assert_eq!(first("paryo"), "पर्\u{200d}यो");
    // Sanskrit words keep the र above the letter.
    assert_eq!(first("karya"), "कार्य");
    assert_eq!(render("usle kaam garyo", 2, &HashMap::new()).text, "उसले काम गर्\u{200d}यो");
}

#[test]
fn a_past_verb_agrees_with_its_subject() {
    let all = |s: &str| render(s, 2, &HashMap::new()).text;
    assert_eq!(all("maile patra lekhe."), "मैले पत्र लेखेँ।");
    assert_eq!(all("ma train ma chadhe"), "म ट्रेन मा चढेँ");
    assert_eq!(all("uniharu hijo aaye"), "उनीहरू हिजो आए");
    assert_eq!(all("hamile dherai thau ghumyau"), "हामीले धेरै ठाउँ घुम्यौँ");
    assert_eq!(all("timi ra ma sangai jaanchhau"), "तिमी र म सँगै जान्छौँ");
    // Before पछि or पनि the form is a participle and has no chandrabindu.
    assert!(all("khana khaye pachhi sutchu").starts_with("खाना खाए पछि"));
    // A pronoun before a postposition is not the subject.
    assert!(all("maile timi sanga kura gare.").ends_with("गरेँ।"));
    // "satta" after a word ending in को means "instead of".
    assert!(all("hatar garnuko satta parkhau").contains("सट्टा"));
}

#[test]
fn english_words_are_written_the_way_nepali_writes_them() {
    for (english, nepali) in [("team", "टिम"), ("email", "इमेल"), ("deadline", "डेडलाइन"), ("homework", "होमवर्क"), ("mobile", "मोबाइल"), ("website", "वेबसाइट")] {
        assert_eq!(english_spelling(english), Some(nepali), "{english}");
    }
}
