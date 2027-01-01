//! NepType works only with Nepali: Hindi words are never suggested, and ष can always be
//! reached. Examples are our own, not taken from evaluation/realtext.
use neptype_engine::{core, dictionary};

fn first_nepali(roman: &str, mode: u8) -> String {
    let session = core::Session { roman: roman.into(), mode, ..Default::default() };
    session.candidates().into_iter().find(|c| core::native(c)).unwrap_or_default()
}

#[test]
fn hindi_words_are_never_suggested() {
    for roman in ["mein", "nahin", "nahi", "aur", "hain", "liye", "kya", "kuch", "koi", "lekin", "gaya", "yah"] {
        for mode in [0, 2] {
            let all: Vec<String> = core::Session { roman: roman.into(), mode, ..Default::default() }.candidates();
            assert!(all.iter().all(|c| !dictionary::non_nepali(c)), "{roman}: {all:?}");
        }
        assert!(core::render(roman, 2, &Default::default()).text.chars().any(|c| c.is_alphabetic()));
        assert!(!dictionary::non_nepali(&core::render(roman, 2, &Default::default()).text), "{roman}");
    }
    // Hindi-only words are not in the trusted word list at all.
    let d = dictionary::Dictionaries::shared();
    for word in ["कोई", "नहीं", "में", "और", "हैं", "था", "मैं", "क्या"] {
        assert_eq!(d.frequency(word), 0, "{word}");
    }
    for word in ["कोई", "नहीं", "और", "लेकिन", "क्योंकि", "कुछ"] {
        assert!(dictionary::non_nepali(word), "{word}");
    }
    // Single syllables stay typable for letter practice: bhii is भी, thaa is था.
    assert!(!dictionary::non_nepali("भी") && !dictionary::non_nepali("था"));
    assert_eq!(first_nepali("bhii", 2), "भी");
    // Words Nepali shares with Hindi stay: the tag particle है, लिए (took), का, को.
    for word in ["है", "लिए", "का", "को", "से", "एक"] {
        assert!(!dictionary::non_nepali(word), "{word}");
    }
    assert_eq!(first_nepali("liye", 2), "लिए");
}

#[test]
fn hindi_grammar_words_are_left_out_and_nepali_look_alikes_stay() {
    for (roman, hindi) in [("mujhe", "मुझे"), ("sabse", "सबसे"), ("pahle", "पहले"), ("hote", "होते"), ("karte", "करते"),
                           ("kabhi", "कभी"), ("kisi", "किसी"), ("hamara", "हमारा"), ("apna", "अपना"), ("laker", "लेकर"), ("kaun", "कौन")] {
        for mode in [0, 2] {
            let all = core::Session { roman: roman.into(), mode, ..Default::default() }.candidates();
            assert!(!all.contains(&hindi.to_string()), "{roman}: {all:?}");
            assert!(all.contains(&roman.to_string()), "{roman}: {all:?}");
        }
    }
    for (roman, nepali) in [("tera", "तेरा"), ("teri", "तेरी"), ("uska", "उसका"), ("uski", "उसकी"), ("sirfa", "सिर्फ"),
                            ("chahie", "चाहिए"), ("phir", "फिर"), ("bahut", "बहुत"), ("lete", "लेते")] {
        let all = core::Session { roman: roman.into(), mode: 2, ..Default::default() }.candidates();
        assert!(all.contains(&nepali.to_string()), "{roman}: {all:?}");
    }
    // Where the Hindi word came first, the Nepali word meant by the spelling does now.
    for (roman, nepali) in [("unke", "उनकै"), ("pahle", "पहिले"), ("hamara", "हाम्रा")] {
        for mode in [0, 2] {
            assert_eq!(first_nepali(roman, mode), nepali, "{roman} in mode {mode}");
        }
    }
}

#[test]
fn common_sha_words_use_the_retroflex_letter() {
    for (roman, nepali) in [("santosh", "सन्तोष"), ("dosh", "दोष"), ("manushya", "मनुष्य"), ("vishesh", "विशेष"), ("pushpa", "पुष्प")] {
        for mode in [0, 2] {
            assert_eq!(first_nepali(roman, mode), nepali, "{roman} in mode {mode}");
        }
    }
}

#[test]
fn sha_can_always_be_reached() {
    // A word no list knows offers the ष spelling right after the plain one.
    for mode in [0, 2] {
        let values = core::Session { roman: "santhosh".into(), mode, ..Default::default() }.candidates();
        assert!(values.iter().take(3).any(|c| c.contains('ष')), "{values:?}");
    }
    // Every plain "sh" spelling is followed by its ष spelling among the suggestions.
    for roman in ["kashat", "bisheri"] {
        let values = core::candidates(roman);
        assert!(values.iter().take(4).any(|c| c.contains('ष')), "{roman}: {values:?}");
    }
    // "shh" is not forced to ष: it also occurs in compounds such as desh + haru.
    assert_eq!(first_nepali("deshharuko", 0), "देशहरूको");
}

#[test]
fn english_words_get_their_nepali_spelling_in_all_nepali_mode() {
    // Our own examples, not from the test sets or the Nepalipi benchmark.
    for (roman, nepali) in [("doctor", "डाक्टर"), ("ticket", "टिकट"), ("station", "स्टेशन")] {
        let values = core::candidates(roman);
        assert_eq!(values.iter().find(|c| core::native(c)).unwrap(), nepali, "{roman}: {values:?}");
    }
    // Mixed mode still keeps the English word.
    assert_eq!(core::render("ma doctor sanga gaye", 0, &Default::default()).text, "म doctor सँग गएँ");
    // A Nepali word that is also a name in the English list keeps its Nepali reading.
    assert_eq!(first_nepali("jan", 2), "जन");
}

#[test]
fn wala_is_a_nepali_word_on_its_own() {
    // Reported by a user: सरोकारवाला could be typed but वाला alone could not.
    for (roman, nepali) in [("wala", "वाला"), ("vala", "वाला"), ("waala", "वाला"), ("wali", "वाली"), ("vali", "वाली")] {
        for mode in [0, 2] {
            assert_eq!(first_nepali(roman, mode), nepali, "{roman} in mode {mode}");
            assert_eq!(core::render(roman, mode, &Default::default()).text, nepali, "{roman} in mode {mode}");
        }
    }
    assert!(core::candidates("wale").contains(&"वाले".to_string()));
    assert_eq!(core::render("chiya wala aayo", 0, &Default::default()).text, "चिया वाला आयो");
    assert_eq!(first_nepali("sarokarwala", 0), "सरोकारवाला");
    // The Roman letters stay a choice.
    assert!(core::candidates("wala").contains(&"wala".to_string()));
}
