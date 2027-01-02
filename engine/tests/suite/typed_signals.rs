//! What a person types on purpose is used: capitals inside a word, marks, pairs, short forms,
//! units, numbers joined to words, and spellings that name a sound exactly.
use neptype_engine::{completions::completions, core, core::Session, learning, dispatch};
use serde_json::json;
use std::collections::HashMap;

const BOTH: [u8; 2] = [0, 2];

fn render(source: &str, mode: u8) -> String {
    core::render(source, mode, &HashMap::new()).text
}
fn session(mode: u8) -> Session {
    Session { mode, ..Session::default() }
}
fn typed(word: &str, mode: u8) -> Vec<String> {
    let mut session = session(mode);
    // One key at a time, as on a keyboard.
    for key in word.chars() {
        assert!(session.append(&key.to_string()));
    }
    session.candidates()
}
/// Checks the text of a document and the first choice on a keyboard.
#[track_caller]
fn first(cases: &[(&str, &str)], modes: &[u8]) {
    let mut wrong = vec![];
    for (roman, nepali) in cases {
        for &mode in modes {
            let (text, choices) = (render(roman, mode), typed(roman, mode));
            if text != *nepali || choices[0] != *nepali {
                wrong.push(format!("{roman} in mode {mode}: text {text}, choices {choices:?}, not {nepali}"));
            } else if !choices.iter().any(|c| c == roman) {
                wrong.push(format!("{roman} in mode {mode} is not a choice: {choices:?}"));
            }
        }
    }
    assert!(wrong.is_empty(), "\n{}", wrong.join("\n"));
}
#[track_caller]
fn text(cases: &[(&str, &str)], modes: &[u8]) {
    let wrong: Vec<String> = cases
        .iter()
        .flat_map(|(roman, nepali)| modes.iter().map(move |&mode| (roman, nepali, mode, render(roman, mode))))
        .filter(|(_, nepali, _, text)| text != *nepali)
        .map(|(roman, nepali, mode, text)| format!("{roman} in mode {mode}: {text}, not {nepali}"))
        .collect();
    assert!(wrong.is_empty(), "\n{}", wrong.join("\n"));
}

#[test]
fn a_capital_inside_a_word_names_its_letter() {
    first(
        &[
            ("gaNe", "गणे"), ("puraNa", "पुराण"), ("guNa", "गुण"), ("paTi", "पाटी"), ("saTTa", "सट्टा"), ("gaDa", "गाडा"), ("paTan", "पाटन"),
            ("khaNDa", "खण्ड"), ("miTho", "मिठो"), ("kaThmanDu", "काठमाडौं"), ("guN", "गुण"), ("noT", "नोट"), ("roD", "रोड"), ("laDain", "लडाइँ"),
            ("koTe", "कोटे"), ("gaNeko", "गणेको"), ("nepAl", "नेपाल"), ("lAgi", "लागि"), ("bhaSha", "भाषा"), ("raShtra", "राष्ट्र"), ("gAaDi", "गाडी"),
            ("kRishna", "कृष्ण"), ("saMsAr", "संसार"),
        ],
        &BOTH,
    );
    for mode in BOTH {
        assert!(typed("gaNe", mode).contains(&"गने".to_string()));
        assert!(["इँटा", "इटा"].contains(&typed("iTa", mode)[0].as_str()), "{:?}", typed("iTa", mode));
        assert_eq!(render("yo guNa ho", mode), "यो गुण हो");
    }
}

#[test]
fn the_same_letters_without_capitals_do_not_change() {
    first(&[("gane", "गने"), ("guna", "गुना"), ("pati", "पति"), ("gada", "गदा")], &[2]);
}

#[test]
fn a_capital_first_letter_decides_only_with_another() {
    for mode in BOTH {
        for word in ["Dar", "Mero", "Timi"] {
            let small = typed(&word.to_lowercase(), mode);
            let native = |list: Vec<String>| list.into_iter().filter(|c| core::native(c)).collect::<Vec<_>>();
            assert_eq!(native(typed(word, mode)), native(small), "{word}");
        }
        let nepali = |word| typed(word, mode).into_iter().find(|c| core::native(c)).unwrap();
        assert_eq!(nepali("GaNe"), "गणे");
        assert!(["डाडा", "डाँडा"].contains(&nepali("DaDa").as_str()), "{:?}", typed("DaDa", mode));
    }
    text(&[("YouTube", "युट्युब"), ("LinkedIn", "लिंक्डइन")], &[2]);
    text(&[("TikTok", "TikTok"), ("McDonald", "McDonald"), ("YouTube", "YouTube")], &[0]);
}

#[test]
fn names_code_and_units_with_capitals_stay() {
    for word in [
        "iPhone", "iPad", "iTunes", "eSewa", "eTicket", "macOS", "getData", "userName", "onTap", "toDo", "myTeam", "openAI", "sitaRam", "anupDhakal",
        "mAh", "pH", "mRNA", "tRNA", "getFile", "openFile", "pageTitle", "dataTable", "isVisible", "getModule", "findSchema", "userProfile", "sqlTable",
        "iMobile", "myVariable", "dbName", "txDate", "jsData", "dbTable", "wpTheme", "fnName", "xNode",
    ] {
        for mode in BOTH {
            assert_eq!(render(word, mode), word);
            assert_eq!(typed(word, mode), [word]);
        }
    }
}

#[test]
fn an_unfinished_word_with_capitals_has_suggestions() {
    assert!(core::native(&typed("kaThm", 2)[0]));
    assert!(completions("kaThm", 2).iter().any(|w| w.starts_with("काठमाडौ")), "{:?}", completions("kaThm", 2));
    assert_eq!(typed("nepA", 2)[0], "nepA");
    assert!(completions("nepA", 2).contains(&"नेपाल".to_string()), "{:?}", completions("nepA", 2));
    for word in ["sitaRam", "mAh"] {
        assert!(completions(word, 2).is_empty(), "{word}");
    }
}

#[test]
fn a_learned_word_keeps_the_capitals_of_its_spelling() {
    let now = 1_800_000_000;
    let mut table = learning::Table::default();
    for _ in 0..2 {
        table.pick_in("guNa", "गुना", 2, true, now);
    }
    let learned = learning::Table::parse(&table.text()).unwrap().preferences();
    assert_eq!(learned.get("guNa").map(String::as_str), Some("गुना"));
    assert!(!learned.contains_key("guna"));
    let first = |word: &str| {
        let mut session = session(2);
        session.set_learned(learned.clone().into_iter().collect());
        session.append(word);
        session.candidates().remove(0)
    };
    assert_eq!(first("guNa"), "गुना");
    assert_eq!(first("GuNa"), "गुना");
    assert_eq!(first("guna"), typed("guna", 2)[0]);
    // It can be undone.
    for _ in 0..4 {
        table.pick_in("guNa", "गुण", 2, true, now);
    }
    assert_ne!(table.preferences().get("guNa").map(String::as_str), Some("गुना"));
}

#[test]
fn marks_around_a_word_keep_it_nepali() {
    let first = |word: &str| typed(word, 2).remove(0);
    for (roman, nepali) in [
        ("\"ramro\"", "\"राम्रो\""), ("ramro\"", "राम्रो\""), ("bhanyo:", "भन्यो:"), ("*ramro*", "*राम्रो*"), ("~ramro~", "~राम्रो~"),
        ("ramro|", "राम्रो|"), ("ramro%", "राम्रो%"), ("ghar-", "घर-"), ("ghar/", "घर/"), ("ramro,timi", "राम्रो,तिमी"), ("ramro,timi!", "राम्रो,तिमी!"),
    ] {
        assert_eq!(first(roman), nepali, "{:?}", typed(roman, 2));
        assert!(typed(roman, 2).contains(&roman.to_string()));
    }
    for roman in ["well-", "src/"] {
        assert_eq!(first(roman), roman);
    }
}

#[test]
fn what_was_shown_before_a_mark_is_kept() {
    let mut picked = session(2);
    picked.append("kam");
    assert!(picked.select("कम"));
    picked.append(",ramro");
    assert_eq!(picked.candidates()[0], "कम,राम्रो");
    let mut learned = session(2);
    learned.set_learned(HashMap::from([("pani".into(), "पानी".into())]));
    learned.append("pani,ramro");
    assert_eq!(learned.candidates()[0], "पानी,राम्रो");
    // Deleting back into the first word lets it change again.
    for _ in 0..7 {
        learned.backspace();
    }
    assert_eq!(learned.roman, "pan");
    assert!(!learned.candidates()[0].contains('ी'));
}

#[test]
fn an_english_word_inside_a_nepali_one_does_not_keep_it_in_roman() {
    first(&[("keTakeTiharu", "केटाकेटीहरू"), ("miTing", "मिटिङ"), ("anauTha", "अनौठा"), ("anushThanika", "अनुष्ठानिक"), ("karaNaharuko", "कारणहरूको"), ("adhikaraNama", "अधिकरणमा"), ("auTaleT", "आउटलेट")], &BOTH);
}

#[test]
fn joined_text_on_a_keyboard_is_what_a_document_has() {
    first(&[("5kg,ramro", "5kg,राम्रो"), ("iPhone,ramro", "iPhone,राम्रो"), ("10,ramro", "10,राम्रो"), ("ramro,timi,ghar", "राम्रो,तिमी,घर")], &BOTH);
    let mut resumed = session(2);
    assert!(resumed.resume("राम्रो", "", ""));
    for key in [",", "t", "i", "m", "i"] {
        resumed.append(key);
    }
    assert_eq!(resumed.candidates()[0], "राम्रो,तिमी");
}

#[test]
fn three_joined_words_and_a_last_word_that_stays_as_typed() {
    let same = [
        ("dai-bhai-didi", "दाइ-भाइ-दिदी"), ("haat-khutta-taauko", "हात-खुट्टा-टाउको"), ("ghar/gaun/sahar", "घर/गाउँ/सहर"),
        ("ramro,dai-bhai-didi", "राम्रो,दाइ-भाइ-दिदी"), ("ramro,iPhone", "राम्रो,iPhone"), ("ramro,getData", "राम्रो,getData"),
        ("ramro,office-ma", "राम्रो,office-ma"), ("ramro,well-known", "राम्रो,well-known"), ("ramro,dai-getData", "राम्रो,dai-getData"),
        ("ramro,10,ghar", "राम्रो,10,घर"), ("ramro,5kg,ghar", "राम्रो,5kg,घर"), ("ramro,5jana", "राम्रो,5जना"), ("ramro,10", "राम्रो,10"), ("10,000", "10,000"),
        ("kam-xyz", "kam-xyz"), ("www.kam.com/ghar,ghar", "www.kam.com/ghar,ghar"),
    ];
    for (roman, wanted) in same {
        for mode in BOTH {
            assert_eq!(render(roman, mode), wanted, "document {roman}");
            assert_eq!(typed(roman, mode)[0], wanted, "keyboard {roman}");
            assert!(typed(roman, mode).contains(&roman.to_string()), "{roman} stays a choice");
        }
    }
    // An address, and text only a document reads, stay as typed on a keyboard to their end.
    for roman in ["neptype.co/ghar?timi", "neptype.co?ram", "kam.com/list!ghar", "ram(dai),hari", "ramro(ghar),dai,ghar"] {
        for mode in BOTH {
            assert_eq!(typed(roman, mode)[0], roman);
        }
    }
    let picks = [("ramro,iPhone", ",dai", "ramro,iPhone,दाइ"), ("ramro,timi", ",", "ramro,timi,"), ("ramro,kam", "!", "ramro,kam!"), ("dai-bhai", ",", "dai-bhai,"), ("ghar/gaun", ",", "ghar/gaun,")];
    for (text, more, wanted) in picks {
        for mode in BOTH {
            let mut roman = session(mode);
            for key in text.chars() {
                roman.append(&key.to_string());
            }
            assert!(roman.select(text));
            for key in more.chars() {
                roman.append(&key.to_string());
            }
            assert_eq!(roman.candidates()[0], wanted, "{text} in mode {mode}");
        }
    }
    let digits = [("5jana,10jana", "५जना,१०जना"), ("5jana,10", "५जना,१०"), ("5jana,5kg", "५जना,5kg"), ("5kg", "5kg"), ("1,000", "१,०००"), ("1,000jana", "१,०००जना"), ("ramro,10", "राम्रो,10")];
    for (text, wanted) in digits {
        let mut numbers = session(2);
        for key in text.chars() {
            numbers.append_key(&key.to_string(), true);
        }
        assert_eq!(numbers.candidates()[0], wanted);
    }
    for (text, back, again, wanted) in [("dai-bhai-didi", 5, "-didi", "दाइ-भाइ-दिदी"), ("ramro,dai-bhai", 4, "bhai", "राम्रो,दाइ-भाइ"), ("ramro,dai-bhai", 4, "getData", "राम्रो,dai-getData")] {
        let mut edited = session(2);
        for key in text.chars() {
            edited.append(&key.to_string());
        }
        for _ in 0..back {
            edited.backspace();
        }
        for key in again.chars() {
            edited.append(&key.to_string());
        }
        assert_eq!(edited.candidates()[0], wanted, "{text} edited");
    }
    for (rest, wanted) in [("-ghar-didi", "कम-घर-दिदी"), (",10,ghar", "कम,10,घर"), (",iPhone", "कम,iPhone")] {
        let mut picked = session(2);
        for key in "kam".chars() {
            picked.append(&key.to_string());
        }
        assert!(picked.select("कम"));
        for key in rest.chars() {
            picked.append(&key.to_string());
        }
        assert_eq!(picked.candidates()[0], wanted);
    }
}

#[test]
fn a_pick_between_marks_is_learned_for_the_word() {
    for (roman, word) in [("\"pani\"", "\"पानी\""), ("*pani*", "*पानी*")] {
        let mut table = learning::Table::default();
        for _ in 0..2 {
            table.pick_in(roman, word, 2, true, 1_800_000_000);
        }
        assert_eq!(table.preferences().get("pani").map(String::as_str), Some("पानी"), "{roman}");
    }
}

#[test]
fn pairs_of_nepali_words_are_nepali() {
    first(&[("dai-bhai", "दाइ-भाइ"), ("ghar-ghar", "घर-घर"), ("sukha-dukha", "सुख-दुख"), ("chha/chhaina", "छ/छैन")], &BOTH);
    text(&[("dai-bhai.", "दाइ-भाइ।"), ("chha/chhaina.", "छ/छैन।")], &BOTH);
    for text in ["-dai-bhai", "--ghar-ghar", "dai-bhai2"] {
        assert_eq!((render(text, 2), typed(text, 2).remove(0)), (text.to_string(), text.to_string()));
    }
    let same = ["git-ghar", "well-known", "file-name", "e-mail", "src/main", "and/or", "/usr/lib", "/ghar/gaun", "~/ghar/gaun", "ghar/gaun.txt"];
    text(&same.map(|w| (w, w)), &BOTH);
}

#[test]
fn addresses_tags_and_code_stay() {
    for word in [
        "https://neptype.com", "https:", "mailto:ram", "ram@example.com", "my_var", "neptype.co", "C:\\Users", "key:value", "#ramro", "a=b", "<ramro>",
    ] {
        for mode in BOTH {
            assert_eq!(typed(word, mode)[0], word, "{:?}", typed(word, mode));
        }
    }
    text(&[("@anup le", "@anup ले")], &BOTH);
}

#[test]
fn short_forms_and_names_keep_their_letters_before_an_ending() {
    first(
        &[
            ("USAma", "USAमा"), ("TVma", "TVमा"), ("IDko", "IDको"), ("USko", "USको"), ("UNko", "UNको"), ("PDFharu", "PDFहरू"),
            ("iPhoneko", "iPhoneको"), ("eSewabata", "eSewaबाट"), ("WhatsAppma", "WhatsAppमा"), ("AAma", "आमा"),
        ],
        &[0],
    );
    text(&[("ATMma paisa chaina", "ATMमा पैसा छैन")], &[0]);
    first(&[("ATMma", "एटिएममा"), ("AAma", "आमा")], &[2]);
}

#[test]
fn units_and_letters_that_spell_nothing_stay() {
    text(
        &[
            ("5 kg chamal", "5 kg चामल"), ("10 km tadha", "10 km टाढा"), ("१० km", "१० km"), ("5000 mA", "5000 mA"), ("10km", "10km"), ("Rs 500", "Rs 500"), ("hajur Rs. 500 ho", "हजुर Rs. 500 हो"), ("10, km", "10, काम"),
            ("hjr", "hjr"), ("mero km", "मेरो काम"),
        ],
        &BOTH,
    );
    let after = |number: &str, then: &[&str], keep: bool| {
        let mut session = session(2);
        for key in number.chars() {
            session.append_key(&key.to_string(), true);
        }
        session.commit(keep, keep);
        for word in then {
            session.append(word);
            session.commit(true, true);
        }
        session.append("km");
        session.candidates().remove(0)
    };
    assert_eq!(after("10", &[], true), "km");
    assert_eq!(after("10", &["ghar"], true), "काम");
    assert_eq!(after("10,", &[], true), "काम");
    assert_eq!(after("10", &[], false), "काम");
    let mut reset = session(2);
    reset.append("10");
    reset.commit(true, true);
    reset.reset();
    reset.append("km");
    assert_eq!(reset.candidates()[0], "काम");
}

#[test]
fn a_counting_word_joined_to_a_number_is_nepali() {
    first(&[("5jana", "5जना"), ("10baje", "10बजे"), ("2081ko", "2081को"), ("2ta", "2टा")], &BOTH);
    text(&[("2ta kitab", "2टा किताब")], &BOTH);
    text(&["1st", "mp3", "4G", "v2", "abc123", "5kg"].map(|w| (w, w)), &BOTH);
    let digits = |text: &str| core::render_with_settings(text, 2, &HashMap::new(), true, false).text;
    assert_eq!(digits("5jana 5kg 2081ko"), "५जना 5kg २०८१को");
    for (keys, shown) in [("5jana", "५जना"), ("5kg", "5kg")] {
        let mut session = session(2);
        for key in keys.chars() {
            session.append_key(&key.to_string(), true);
        }
        assert_eq!(session.candidates()[0], shown);
    }
}

#[test]
fn respellings_reach_the_word() {
    first(
        &[
            ("gnyan", "ज्ञान"), ("wignyan", "विज्ञान"), ("agnyat", "अज्ञात"), ("krshna", "कृष्ण"), ("mrtyu", "मृत्यु"), ("prakrti", "प्रकृति"),
            ("manch", "मञ्च"), ("panch", "पाँच"), ("ramrooo", "राम्रो"), ("dheraiii", "धेरै"),
        ],
        &[2],
    );
}

#[test]
fn an_exact_reading_goes_before_a_rarer_changed_one() {
    first(&[("rok", "रोक"), ("kar", "कर"), ("ekai", "एकै"), ("kam", "काम"), ("dal", "दाल"), ("pani", "पनि"), ("ghar", "घर"), ("bus", "बस")], &[2]);
    text(&[("chin ko rajdhani", "चीन को राजधानी"), ("uni gayeki chin", "उनी गएकी छिन"), ("ek chin parkha", "एक छिन पर्ख"), ("uni gayeki chin re", "उनी गएकी छिन रे"),
            ("uni gayeki chin bhane", "उनी गएकी छिन भने"), ("dui chin parkha", "दुई छिन पर्ख"), ("aadha chin", "आधा छिन"), ("chin bhar ma aaucha", "छिन भर मा आउँछ"),
            ("chin chin ma", "छिन छिन मा"), ("dal bhat", "दाल भात"), ("dal ma nun", "दाल मा नुन")], &BOTH);
    for mode in BOTH {
        assert!(typed("chin", mode).contains(&"छिन".to_string()));
    }
}

#[test]
fn chori_is_theft_only_before_a_verb_for_it() {
    text(
        &[
            ("paisa chori bhayo", "पैसा चोरी भयो"), ("usle paisa chori garyo", "उसले पैसा चोरी गर्\u{200d}यो"), ("yo mero chori ho", "यो मेरो छोरी हो"),
            ("mero euta chori cha", "मेरो एउटा छोरी छ"), ("mero chori bhayo", "मेरो छोरी भयो"), ("mero chori ramro cha", "मेरो छोरी राम्रो छ"),
            ("meri chori bhayo", "मेरी छोरी भयो"), ("timri chori bhayo", "तिम्री छोरी भयो"), ("unki chori bhayo", "उनकी छोरी भयो"),
            ("kanchhi chori bhayo", "कान्छी छोरी भयो"), ("chori garbhawati", "छोरी गर्भवती"), ("chori garmi ma suti", "छोरी गर्मी मा सुती"),
            ("gadi chori bhayo", "गाडी चोरी भयो"),
        ],
        &BOTH,
    );
}

#[test]
fn a_pick_is_kept_when_an_ending_or_mark_is_added() {
    let after = |added: &str| {
        let mut session = session(2);
        session.append("kam");
        assert!(session.select("कम"));
        for key in added.chars() {
            session.append(&key.to_string());
        }
        session.candidates()
    };
    assert_eq!(after("ko")[0], "कमको");
    assert_eq!(after("\"")[0], "कम\"");
    assert_eq!(after("al"), typed("kamal", 2));
    let mut short = session(0);
    short.append("da");
    assert!(short.select("द"));
    short.append(".");
    assert!(short.candidates()[0].starts_with('द'), "{:?}", short.candidates());
    let mut digit = session(2);
    digit.append_key("5", true);
    assert!(digit.select("5"));
    digit.append("jana");
    assert_eq!(digit.candidates()[0], "5जना");
}

#[test]
fn om_offers_its_sign() {
    for word in ["om", "aum"] {
        for mode in BOTH {
            let choices = typed(word, mode);
            assert!(choices.contains(&"ॐ".to_string()), "{choices:?}");
            assert_ne!(choices[0], "ॐ");
        }
    }
}

#[test]
fn a_stored_session_from_before_still_loads() {
    let state = json!({"roman": "gha", "context": [], "selection": 0, "mode": 2});
    let reply = dispatch(&json!({"op": "session", "state": state, "mode": 2, "actions": [{"op": "append", "text": "r"}]})).unwrap();
    assert_eq!(reply["candidates"][0], "घर");
}

/// What a keyboard writes for words typed one after another, with the first choice each time.
fn typed_words(text: &str, mode: u8) -> String {
    let mut session = session(mode);
    let words: Vec<String> = text
        .split(' ')
        .map(|word| {
            for key in word.chars() {
                session.append(&key.to_string());
            }
            session.commit(true, false).unwrap()
        })
        .collect();
    words.join(" ")
}

#[test]
fn capitals_for_breathy_letters_marks_and_clusters() {
    first(
        &[
            ("suKa", "सुख"), ("muKh", "मुख"), ("baGh", "बाघ"), ("saPha", "सफा"), ("maJi", "माझी"), ("maCha", "माछा"), ("maCHa", "माछा"), ("paCHi", "पछि"),
            ("kRpA", "कृपा"), ("pRthvI", "पृथ्वी"), ("aMgrejI", "अंग्रेजी"), ("priyaMka", "प्रियंका"), ("siMha", "सिंह"), ("duHkha", "दुःख"),
            ("viGYAn", "विज्ञान"), ("viGyan", "विज्ञान"), ("tapAI", "तपाईं"), ("timIlAI", "तिमीलाई"), ("gharmA", "घरमा"),
        ],
        &BOTH,
    );
    let offered = |word: &str| [typed(word, 2), completions(word, 2)].concat();
    assert!(offered("tapA").contains(&"तपाईं".to_string()), "{:?}", offered("tapA"));
}

#[test]
fn a_slip_of_shift_or_caps_lock_is_the_word_in_small_letters() {
    first(&[("saBai", "सबै"), ("ramRO", "राम्रो"), ("ramrO", "राम्रो"), ("mERO", "मेरो"), ("gHAR", "घर"), ("nEPAL", "नेपाल")], &BOTH);
}

#[test]
fn names_with_the_new_capitals_stay() {
    for word in [
        "getKey", "userCount", "myBook", "webPage", "gitHub", "toJson", "onClick", "payPal", "userID", "chatAI", "minY", "endY", "maxY", "mailE", "gaId", "eSIM", "iOS",
        "isNepali", "onNepaliDigits", "getDrawable", "kPa", "pKa", "naCl",
    ] {
        for mode in BOTH {
            assert_eq!(render(word, mode), word);
            assert_eq!(typed(word, mode)[0], word);
        }
    }
}

#[test]
fn a_last_t_d_or_n_still_names_its_letter() {
    first(&[("boarD", "बोर्ड"), ("boaT", "बोट"), ("paN", "पण")], &BOTH);
}

#[test]
fn a_capital_t_or_d_at_the_start_moves_its_word_to_second_place() {
    for mode in BOTH {
        let nepali = |word: &str| typed(word, mode).into_iter().filter(|c| core::native(c)).take(2).collect::<Vec<_>>();
        assert_eq!(nepali("Tal"), ["तल", "टल"]);
        assert_eq!(nepali("Dar"), ["दर", "डर"]);
        for word in ["Mero", "Timi", "Nepal", "Dipak", "Dhanyabad"] {
            assert_eq!(nepali(word)[0], nepali(&word.to_lowercase())[0]);
        }
    }
}

#[test]
fn nepali_typed_with_caps_lock_is_nepali() {
    let cases = [
        ("MERO GHAR RAMRO CHHA", "मेरो घर राम्रो छ"), ("MERO NAAM ANUP HO", "मेरो नाम अनुप हो"), ("MERO OFFICE MA CHHA", "मेरो OFFICE मा छ"), ("MERO KTM", "मेरो KTM"),
        ("MERO ATM HARAYO", "मेरो ATM हरायो"), ("MERO", "मेरो"), ("NEPALMA", "नेपालमा"), ("CHHAINA", "छैन"), ("THIK CHHA", "ठीक छ"), ("HAMRO PATRO", "हाम्रो पात्रो"),
        ("MERO NAAM ANUP DHAKAL HO", "मेरो नाम अनुप ढकाल हो"), ("MERO NAAM SITA SHRESTHA HO", "मेरो नाम सीता श्रेष्ठ हो"), ("MERO NAAM KIRAN GURUNG HO", "मेरो नाम किरण गुरुङ हो"),
        ("MERO NAAM MAYA RAI HO", "मेरो नाम माया राई हो"), ("MERO NAAM SURESH ACHARYA HO", "मेरो नाम सुरेश आचार्य हो"), ("AAJA PAISA CHHAINA", "आज पैसा छैन"), ("mERO GHAR", "मेरो घर"),
    ];
    for (roman, wanted) in cases {
        assert_eq!(render(roman, 0), wanted, "document {roman}");
        assert_eq!(typed_words(roman, 0), wanted, "keyboard {roman}");
    }
    for word in ["MERO", "NEPALMA", "CHHAINA"] {
        assert!(typed(word, 0).contains(&word.to_string()));
    }
}

#[test]
fn names_and_headlines_in_capitals_are_never_half_converted() {
    for text in [
        "ANUP DHAKAL", "SITA SHRESTHA", "KIRAN GURUNG", "MAYA RAI", "ANUP KUMAR DHAKAL", "NEPAL RASTRA BANK", "BREAKING NEWS FROM NEPAL", "NEPAL IVF CENTER", "POKHARA PET SHOP",
        "NEPAL SEE", "NEPAL NPL", "NEPAL CEE RESULT", "NEPAL JEE", "NEPAL MAN", "POKHARA KM", "KATHMANDU UNI", "VISIT NEPAL", "NEPALI CONGRESS", "DASHAIN OFFER", "MAYA DEVI TEMPLE",
        "GHAR JAGGA REAL ESTATE", "RATO BANGALA SCHOOL", "MA GHAR", "I AM GOING HOME", "SALE OPEN NOW", "ONCOLOGY DEPARTMENT", "TEACHER ACCREDITATION COUNCIL", "AQUA PARK",
        "UNDERSECRETARY AUTOPILOT", "DALE CARNEGIE",
    ] {
        assert_eq!(render(text, 0), text);
        assert_eq!(typed_words(text, 0), text);
    }
    for word in [
        "NEPAL", "ANUP", "KATHMANDU", "SHARMA", "KARKI", "GARIMA", "JANAKI", "NATO", "FIFA", "NASA", "NEPSE", "SEBON", "SAARC", "UNESCO", "KTM", "NEA", "UML", "PM", "TV", "OK", "MA",
    ] {
        assert_eq!(render(word, 0), word);
        assert_eq!(typed(word, 0)[0], word);
    }
    for (word, nepali) in [("NEPAL", "नेपाल"), ("ANUP", "अनुप"), ("KATHMANDU", "काठमाडौं")] {
        assert_eq!(typed(word, 0)[1], nepali);
    }
}

/// A keyboard has written the first words before a later one shows that the sentence is Nepali,
/// so it leaves them as typed. A document is read whole.
#[test]
fn capitals_before_the_first_plain_word_differ_on_a_keyboard() {
    for (roman, document, keyboard) in [
        ("ANUP GHAR GAYO", "अनुप घर गयो", "ANUP GHAR गयो"),
        ("NEPAL MERO DESH HO", "नेपाल मेरो देश हो", "NEPAL मेरो देश हो"),
        ("SITA LE BHAT KHAYO", "सीता ले भात खायो", "SITA ले भात खायो"),
        ("MA GHAR JANCHHU", "म घर जान्छु", "MA GHAR जान्छु"),
    ] {
        assert_eq!(render(roman, 0), document);
        assert_eq!(typed_words(roman, 0), keyboard);
    }
}

#[test]
fn nepali_picked_for_a_name_in_capitals_takes_the_rest_with_it() {
    for before in ["", "yo"] {
        let mut session = session(0);
        if !before.is_empty() {
            session.append(before);
            session.commit(true, false);
        }
        session.append("ANUP");
        assert!(session.select("अनुप"));
        session.commit(true, false);
        session.append("DHAKAL");
        assert_eq!(session.candidates()[0], "ढकाल");
    }
}

#[test]
fn a_mark_ends_a_sentence_in_capitals() {
    for before in ["MERO,", "MERO!", "mero"] {
        let mut session = session(0);
        session.append(before);
        session.commit(true, false);
        session.append("GHAR");
        assert_eq!(session.candidates()[0], "GHAR", "after {before}");
        assert_eq!(render(&format!("{before} GHAR"), 0).split(' ').next_back(), Some("GHAR"), "after {before}");
    }
    // The sentence goes on past the four words a keyboard remembers.
    let run = "MERO GHAR MA KO CHA RA HO";
    assert_eq!(render(run, 0), typed_words(run, 0));
    assert!(core::native(typed_words(run, 0).split(' ').next_back().unwrap()));
}

#[test]
fn a_short_form_keeps_its_letters_before_an_ending_in_capitals() {
    text(&[("TUKI", "टुकी"), ("TULE", "तुले"), ("CSKO", "कसको")], &[2]);
    text(&[("TVMA", "TVमा"), ("USAMA", "USAमा"), ("ATMBATA", "ATMबाट"), ("IDLE", "IDLE"), ("USMA", "USMA"), ("UNKI", "UNKI")], &[0]);
}

#[test]
fn picks_for_a_word_in_capitals_say_little_about_its_small_letters() {
    let mut table = learning::Table::default();
    for (word, picked) in [("NEPAL", "NEPAL"), ("NEPAL", "नेपाल"), ("MERO", "MERO")] {
        for _ in 0..3 {
            table.pick_in(word, picked, 0, true, 1_800_000_000);
        }
    }
    assert!(table.preferences().is_empty());
    for _ in 0..2 {
        table.pick_in("KAM", "कम", 0, true, 1_800_000_000);
    }
    assert_eq!(table.preferences().get("kam").map(String::as_str), Some("कम"));
    // Keeping the capitals undoes a learned word, and teaches nothing for the small letters.
    for picks in 1..=3 {
        let mut table = learning::Table::default();
        for _ in 0..picks {
            table.pick_in("KAM", "कम", 0, true, 1_800_000_000);
        }
        // Two picks undo two; a word picked more often takes more.
        for _ in 0..2 * (picks - 1).max(1) {
            table.pick_in("KAM", "KAM", 0, true, 1_800_000_000);
        }
        assert!(table.preferences().is_empty());
        for _ in 0..8 {
            table.pick_in("KAM", "KAM", 0, true, 1_800_000_000);
        }
        assert_eq!(table, learning::Table::default());
    }
    // Small letters that were taught to stay Roman stay so.
    for _ in 0..2 {
        table.pick_in("mero", "mero", 0, true, 1_800_000_000);
    }
    let taught = table.clone();
    table.pick_in("MERO", "MERO", 0, true, 1_800_000_000);
    assert_eq!(table, taught);
}

#[test]
fn they_and_split_words_in_capitals_are_not_half_converted() {
    for (typed, written) in [("UNIHARU", "उनीहरू"), ("UNIHARU CHHAN", "उनीहरू छन्"), ("UNIHARU KO GHAR", "उनीहरू को घर")] {
        assert_eq!(render(typed, 0), written);
        assert_eq!(typed_words(typed, 0), written);
    }
    for word in ["ÉMERO", "MEROÉ"] {
        assert_eq!(render(word, 0), word);
    }
    for (typed, written) in [("NATOKO", "नाटोको"), ("NASAKO", "नासाको"), ("NATOma", "नाटोमा")] {
        assert_eq!(render(typed, 2), written);
    }
}
