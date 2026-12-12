//! "yi" and "wu" after a vowel are usually the vowels इ/ई and उ/ऊ with the glide typed out
//! (bhayisakeko is भइसकेको); words Nepali spells with यि, यी or वु keep them.
use neptype_engine::{core, dispatch};
use serde_json::json;

fn render(source: &str, mode: u8) -> String {
    dispatch(&json!({"op":"render","source":source,"mode":mode})).unwrap()["text"].as_str().unwrap().to_string()
}

fn check(words: &[(&str, &str)]) {
    for (roman, nepali) in words {
        for mode in [0, 2] {
            assert_eq!(render(roman, mode), *nepali, "{roman} in mode {mode}");
        }
        assert_eq!(core::candidates(roman)[0], *nepali, "{roman}");
    }
}

#[test]
fn yi_after_a_vowel_is_the_vowel_i() {
    check(&[
        ("bhayisakeko", "भइसकेको"),
        ("bhaayisakeko", "भइसकेको"),
        ("bhayisakyo", "भइसक्यो"),
        ("aayisakeko", "आइसकेको"),
        ("khayisakeko", "खाइसकेको"),
        ("diyisakeko", "दिइसकेको"),
        ("liyisakeko", "लिइसकेको"),
        ("bhayiraheko", "भइरहेको"),
        ("gayiraheko", "गइरहेको"),
        ("khayiraheko", "खाइरहेको"),
        ("bhayidiyo", "भइदियो"),
        ("garayidinu", "गराइदिनु"),
        ("pathayidinu", "पठाइदिनु"),
        ("hoyina", "होइन"),
        ("bhayin", "भइन्"),
        ("aayin", "आइन्"),
        ("malayi", "मलाई"),
        ("uslayi", "उसलाई"),
        ("tapayi", "तपाईं"),
        ("padhayi", "पढाइ"),
        ("dayi", "दाइ"),
        ("gayi", "गई"),
        ("aayi", "आई"),
    ]);
}

#[test]
fn wu_after_a_vowel_is_the_vowel_u() {
    check(&[("aawunu", "आउनु"), ("aawunchha", "आउँछ"), ("pathawunu", "पठाउनु"), ("gawun", "गाउँ")]);
}

#[test]
fn a_joined_verb_no_list_holds_is_built_from_its_parts() {
    check(&[("khayihalyo", "खाइहाल्यो")]);
}

#[test]
fn words_written_with_the_glide_keep_it() {
    check(&[
        ("sthayi", "स्थायी"),
        ("nyayik", "न्यायिक"),
        ("anuyayi", "अनुयायी"),
        ("samayik", "सामयिक"),
        ("sahayika", "सहायिका"),
        ("uttardayi", "उत्तरदायी"),
        ("dayitwa", "दायित्व"),
        ("trayi", "त्रयी"),
        ("widyalayi", "विद्यालयी"),
        // One real glide and one typed out.
        ("dayitwalayi", "दायित्वलाई"),
        ("anuyayiharulayi", "अनुयायीहरूलाई"),
    ]);
}

#[test]
fn went_comes_before_sang() {
    check(&[("gaisakeko", "गइसकेको"), ("gayisakeko", "गइसकेको"), ("gaairaheko", "गाइरहेको")]);
}

#[test]
fn the_typed_reading_and_english_words_stay() {
    for (roman, literal) in [("bhayisakeko", "भयिसकेको"), ("aawunu", "आवुनु"), ("dayi", "दायी"), ("malayi", "मलयी")] {
        let options = core::candidates(roman);
        assert!(options.iter().take(3).any(|c| c == literal), "{roman}: {options:?}");
        assert!(options.iter().any(|c| c == roman), "{roman}: {options:?}");
    }
    for word in ["playing", "saying", "buying"] {
        assert_eq!(render(word, 0), word);
    }
    assert_eq!(render("bhayisakeko", 1), "bhayisakeko");
    assert_eq!(render("kaam bhayisakeko chha", 0), "काम भइसकेको छ");
    assert_eq!(render("timro office bhayisakeko chha", 0), "तिम्रो office भइसकेको छ");
}
