//! The full stop after Nepali words: the purnabiram by default, the full stop one choice
//! away, and Nepali short forms (डा., प्रा., वि.सं.) written with a full stop (issue 66).
use neptype_engine::core::{self, Session};
use std::collections::HashMap;

fn render(source: &str, mode: u8) -> String {
    core::render(source, mode, &HashMap::new()).text
}

fn session(roman: &str) -> Vec<String> {
    Session { roman: roman.into(), ..Default::default() }.candidates()
}

#[test]
fn a_sentence_still_ends_with_the_purnabiram() {
    assert_eq!(render("ghar.", 0), "घर।");
    assert_eq!(render("ma ghar janchu. timi?", 0), "म घर जान्छु। तिमी?");
    assert_eq!(render("dr. ram", 0), "dr. राम");
}

#[test]
fn nepali_short_forms_keep_the_full_stop() {
    assert_eq!(render("pra. shyam", 0), "प्रा. श्याम");
    assert_eq!(render("da. ram", 2), "डा. राम");
    assert_eq!(render("bi.sam. 2082", 0), "वि.सं. 2082");
    assert_eq!(render("i.sam. 2025", 2), "ई.सं. 2025");
    // Without the full stop they are ordinary words.
    assert_eq!(render("mero nam ram ho.", 2), "मेरो नाम राम हो।");
    // English mode is untouched.
    assert_eq!(render("da. ram", 1), "da. ram");
}

#[test]
fn ordinary_words_end_a_sentence() {
    for mode in [0, 2] {
        assert_eq!(render("mero nam.", mode), "मेरो नाम।");
        assert_eq!(render("timro nam. mero ghar.", mode), "तिम्रो नाम। मेरो घर।");
        assert_eq!(render("mero nam.\n5", mode), "मेरो नाम।\n5");
        assert_eq!(render("malai deu da.", mode), "मलाई देउ द।");
        // Before a number or a name they are short forms.
        assert_eq!(render("nam. 5", mode), "नं. 5");
        assert_eq!(render("nam. ५", mode), "नं. ५");
        assert!(render("da. ram", mode).starts_with("डा. "));
    }
    // A short form the person chose keeps its full stop wherever it is.
    assert_eq!(core::render("nam.", 0, &HashMap::from([(0, "नं".to_string())])).text, "नं.");
}

#[test]
fn the_keyboard_offers_the_full_stop_after_the_purnabiram() {
    let ghar = session("ghar.");
    assert_eq!(ghar[0], "घर।");
    assert_eq!(ghar[1], "घर.");
    assert_eq!(ghar.last().unwrap(), "ghar.");
    assert_eq!(session("nam.")[..2], ["नाम।", "नं."]);
    assert_eq!(session("da.")[0], "डा.");
    assert_eq!(session("pra.")[0], "प्रा.");
    assert_eq!(session("bi.sam."), vec!["वि.सं.".to_string(), "bi.sam.".to_string()]);
}

#[test]
fn a_short_form_does_not_end_the_sentence() {
    let mut s = Session { roman: "da.".into(), ..Default::default() };
    assert_eq!(s.commit(true, false).as_deref(), Some("डा."));
    assert!(s.sentence_has_nepali);
}

#[test]
fn a_full_stop_after_a_finished_word() {
    let stop = |before: &str, mode| core::full_stop(before, mode, false).map(|s| (s.mark, s.replaces_space));
    for mode in [0, 2] {
        assert_eq!(stop("म घर", mode), Some(("।", false)));
        assert_eq!(stop("घर ", mode), Some(("।", true)));
        // Short forms, whole and half typed, with text or a bracket before them.
        for before in ["डा", "मेरो डा", "(प्रा", "नं", "पृ", "वि", "वि.सं", "सन् ई.सं"] {
            assert_eq!(stop(before, mode), Some((".", false)), "{before}");
        }
        assert_eq!(stop("डा ", mode), Some((".", true)));
        // A word that only ends in the letters of one is an ordinary word.
        for before in ["झण्डा", "कवि", "मेरो नाम", "सं"] {
            assert_eq!(stop(before, mode), Some(("।", false)), "{before}");
        }
        // Numbers, English, a second space and an empty field keep the typed full stop.
        for before in ["३", "ok", "ok ", "घर  ", "घर।", ""] {
            assert_eq!(stop(before, mode), None, "{before}");
        }
    }
    assert_eq!(stop("घर", 1), None);
}

#[test]
fn a_no_break_space_counts_as_the_space_after_a_word() {
    let stop = |before: &str| core::full_stop(before, 0, false).map(|s| (s.mark, s.replaces_space));
    assert_eq!(stop("घर\u{a0}"), Some(("।", true)));
    assert_eq!(stop("डा\u{a0}"), Some((".", true)));
    assert_eq!(stop("म office\u{a0}"), Some(("।", true)));
    for before in ["घर\u{a0}\u{a0}", "घर \u{a0}", "घर\u{a0} ", "म office  "] {
        assert_eq!(stop(before), None, "{before:?}");
    }
}

#[test]
fn an_english_word_ends_a_nepali_sentence() {
    for mode in [0, 2] {
        for before in ["म office ", "वि.सं. office ", "म dr. ram ", "म घर गएँ। म office ", "म \"office ", "घर.com office "] {
            assert_eq!(core::full_stop(before, mode, false).map(|s| s.mark), Some("।"), "{before}");
        }
    }
    assert_eq!(core::full_stop("म office ", 1, false), None);
}

#[test]
fn a_full_stop_after_other_english_stays() {
    for before in [
        "I like coffee ", "म घर गएँ। I like coffee ", "घर? ok ", "घर! ok ", "घर\nok ", "घर. ok ", "घर.\u{a0}I like coffee ",
        "म google", "म google.com ", "म me@gmail ", "म 5 ", "५ ok ", "म Dr ", "म etc ", "म iPhone ", "म `office ",
    ] {
        assert_eq!(core::full_stop(before, 0, false), None, "{before:?}");
    }
    // A closed code span is not code at the caret.
    assert!(core::full_stop("म `x` office ", 0, false).is_some());
}

#[test]
fn both_marks_are_offered_after_english_in_a_nepali_sentence() {
    assert_eq!(core::full_stop_choices("म office।", 0, false), ["।", "."]);
    assert_eq!(core::full_stop_choices("म office.", 0, false), [".", "।"]);
    for before in ["I like coffee.", "म google.com.", "म Dr."] {
        assert!(core::full_stop_choices(before, 0, false).is_empty(), "{before}");
    }
}

#[test]
fn both_marks_are_offered_after_a_nepali_word() {
    assert_eq!(core::full_stop_choices("म घर।", 0, false), ["।", "."]);
    assert_eq!(core::full_stop_choices("डा.", 2, false), [".", "।"]);
    for before in ["घर", "घर। ", "घर..", "ok.", "३.", "।", "."] {
        assert!(core::full_stop_choices(before, 0, false).is_empty(), "{before}");
    }
    assert!(core::full_stop_choices("घर।", 1, false).is_empty());
}

#[test]
fn the_written_mark_comes_first() {
    assert_eq!(core::full_stop("घर ", 0, false).unwrap().choices(), ["।", "."]);
    assert_eq!(core::full_stop("डा", 0, false).unwrap().choices(), [".", "।"]);
}

#[test]
fn a_full_stop_on_its_own_offers_the_purnabiram_first() {
    for mode in [0, 2] {
        let mut s = Session { mode, ..Default::default() };
        assert!(s.append("."));
        assert_eq!(s.candidates(), ["।", "."]);
        assert_eq!(s.marked(), "।");
        assert!(s.select("."));
        assert_eq!(s.commit(true, false).as_deref(), Some("."));
        s.append(".");
        assert_eq!(s.commit(true, false).as_deref(), Some("।"));
        // More typed after it puts the full stop back.
        for rest in ["..", "5", "com", "/a"] {
            let mut s = Session { mode, ..Default::default() };
            s.append(".");
            s.append(rest);
            assert_eq!(s.marked(), format!(".{rest}"));
        }
        // Backspace to the full stop alone offers both again.
        let mut s = Session { mode, roman: "..".into(), ..Default::default() };
        s.backspace();
        assert_eq!(s.candidates(), ["।", "."]);
    }
    // English mode does not compose, and inline code keeps what was typed.
    assert!(!Session { mode: 1, ..Default::default() }.append("."));
    let mut code = Session::default();
    code.reseed_line("`a ", false);
    code.append(".");
    assert_eq!(code.candidates(), ["."]);
}
