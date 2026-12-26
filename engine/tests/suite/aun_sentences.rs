//! Which form a word in -aun takes in a sentence: गरौँ (let us), गराउन (to have done) or हौँ
//! (issue 368). Words typed alone are covered in verb_choices.rs.
use neptype_engine::core;

fn text(source: &str, mode: u8) -> String {
    core::render(source, mode, &Default::default()).text
}

/// Each sentence in both Nepali modes.
fn check(cases: &[(&str, &str)]) {
    for (source, expected) in cases {
        for mode in [0, 2] {
            assert_eq!(text(source, mode), *expected, "{source} in mode {mode}");
        }
    }
}

/// The first choices of a keyboard that has committed `before` and is typing `roman`.
fn keyboard(before: &[&str], roman: &str, mode: u8) -> Vec<String> {
    let session = core::Session { context: before.iter().map(|w| w.to_string()).collect(), roman: roman.into(), mode, ..Default::default() };
    session.candidates()
}

#[test]
fn haun_after_hami() {
    check(&[
        ("hami haun", "हामी हौँ"),
        ("hami nepali haun", "हामी नेपाली हौँ"),
        ("hami sabai nepali haun", "हामी सबै नेपाली हौँ"),
        ("hami ra timi sathi haun", "हामी र तिमी साथी हौँ"),
        ("hami ko haun", "हामी को हौँ"),
        // As before without हामी.
        ("haun", "हान"),
        ("timi haun", "तिमी हान"),
        ("ma haun", "म हान"),
        ("hami gayau. haun", "हामी गयौँ। हान"),
    ]);
}

#[test]
fn haun_after_hami_on_a_keyboard() {
    for mode in [0, 2] {
        assert_eq!(keyboard(&["hami", "nepali"], "haun", mode)[0], "हौँ");
    }
}

#[test]
fn a_finished_sentence_takes_let_us() {
    check(&[
        ("hami garaun", "हामी गरौँ"),
        ("hami milera kaam garaun", "हामी मिलेर काम गरौँ"),
        ("hami sunaun", "हामी सुनौँ"),
        ("aba garaun", "अब गरौँ"),
        ("aba kaam garaun", "अब काम गरौँ"),
        ("hami garaun.", "हामी गरौँ।"),
        ("hami garaun?", "हामी गरौँ?"),
        ("hami garaun\nma", "हामी गरौँ\nम"),
        ("hami garaun na", "हामी गरौँ न"),
        ("hami garaun hai", "हामी गरौँ है"),
        // Words that only look like a verb, and one that starts a new clause.
        ("hami yo kaam garaun", "हामी यो काम गरौँ"),
        ("aba tyo geet sunaun", "अब त्यो गीत सुनौँ"),
        ("hami bhare bhetaun", "हामी भरे भेटौँ"),
        ("hami 5 baje bhetaun", "हामी 5 बजे भेटौँ"),
        ("aba chha baje bhetaun", "अब छ बजे भेटौँ"),
        ("hami chha jana bhetaun", "हामी छ जना भेटौँ"),
        ("aba bida chha bhane garaun", "अब बिदा छ भने गरौँ"),
        ("hami aayau aba kaam garaun", "हामी आयौँ अब काम गरौँ"),
        ("hami aayau ra kaam garaun", "हामी आयौँ र काम गरौँ"),
        // An emoji is not text, and Windows ends a line with two characters.
        ("hami garaun 🙏", "हामी गरौँ 🙏"),
        ("hami garaun\r\nma", "हामी गरौँ\r\nम"),
        ("hami garaun, ma", "हामी गराउन, म"),
        ("hami garaun 5", "हामी गराउन 5"),
    ]);
}

#[test]
fn a_sentence_that_goes_on_or_has_its_verb_keeps_to_do() {
    check(&[
        ("hami garaun parchha", "हामी गराउन पर्छ"),
        ("hami sunaun chahanchhau", "हामी सुनाउन चाहन्छौँ"),
        ("hami padhaun ra sikaun chahanchhau", "हामी पढाउन र सिकाउन चाहन्छौँ"),
        ("hami garaun... parchha", "हामी गराउन... पर्छ"),
        ("hami garaun...", "हामी गराउन..."),
        ("aba ma garaun", "अब म गराउन"),
        ("hamilai padhaun", "हामीलाई पढाउन"),
        ("hami aayau kaam garaun", "हामी आयौँ काम गराउन"),
        ("hami gayau kapal milaun", "हामी गयौँ कपाल मिलाउन"),
        ("hami aayeka hau kaam garaun", "हामी आएका हौँ काम गराउन"),
        ("hami jaula kapal milaun", "हामी जाउँला कपाल मिलाउन"),
        ("hami gayenau kaam garaun", "हामी गएनौँ काम गराउन"),
        ("aba samaya bhayo kaam garaun", "अब समय भयो काम गराउन"),
        ("aba garo paryo kaam garaun", "अब गाह्रो पर्\u{200d}यो काम गराउन"),
        ("aba sajilo hola kaam garaun", "अब सजिलो होला काम गराउन"),
        ("aba aama aaunubhayo kaam garaun", "अब आमा आउनुभयो काम गराउन"),
        ("aba baaki rahena kaam garaun", "अब बाँकी रहेन काम गराउन"),
        // Here ra joins two nouns, not two clauses.
        ("hami gayau kapal ra daari milaun", "हामी गयौँ कपाल र दारी मिलाउन"),
        // Two joined verbs keep the same form.
        ("hami padhaun ra sikaun", "हामी पढाउन र सिकाउन"),
        // What the Devanagari already in the text says is not known.
        ("aba मैले kaam garaun", "अब मैले काम गराउन"),
        ("hami गयौँ kaam garaun", "हामी गयौँ काम गराउन"),
        ("हामी गयौँ। aba kaam garaun", "हामी गयौँ। अब काम गरौँ"),
    ]);
    assert!(text("aba time milena kaam garaun", 0).ends_with("मिलेन काम गराउन"));
}

#[test]
fn a_verb_in_aunu_takes_its_own_let_us() {
    check(&[
        ("hami ghar banaun", "हामी घर बनाऔँ"),
        ("aba lagaun", "अब लगाऔँ"),
        ("aba dashain manaun", "अब दसैँ मनाऔँ"),
        ("hami chadhaun", "हामी चढाऔँ"),
        ("hami bhagaun", "हामी भगाऔँ"),
        ("hami lukaun", "हामी लुकाऔँ"),
        ("hami dekhaun", "हामी देखाऔँ"),
        ("hami bujhaun", "हामी बुझाऔँ"),
        ("aba pathaun", "अब पठाऔँ"),
        // The short verbs are about things: घटौँ is "let us shrink".
        ("hami kharcha ghataun", "हामी खर्च घटाऔँ"),
        // चरौँ is "let us graze", and चराऔँ is not a choice of the word.
        ("hami gai charaun", "हामी गाई चराउन"),
        ("aba changa udaun", "अब चङ्गा उडाऔँ"),
        ("hami khana pachaun", "हामी खाना पचाउन"),
        ("aba chhat dhalaun", "अब छत ढलाउन"),
        // चपाउनु (to chew), not छाप्नु (to print).
        ("hami khana chapaun", "हामी खाना चपाऔँ"),
        // An earlier "let us" is no finished verb.
        ("hami jaun kapal milaun", "हामी जाऔँ कपाल मिलाऔँ"),
        ("hami jaun kaam garaun", "हामी जाऔँ काम गरौँ"),
        ("hami ghar banaun parchha", "हामी घर बनाउन पर्छ"),
        // Either verb can be meant, so these stay.
        ("aba badhaun", "अब बढाउन"),
        ("aba chalaun", "अब चलाउन"),
        ("aba uthaun", "अब उठाउन"),
        ("aba pugaun", "अब पुगाउन"),
    ]);
}

#[test]
fn a_word_that_is_let_us_already_stays() {
    check(&[("hami chunaun", "हामी चुनौँ"), ("aba saraun", "अब सारौँ")]);
}

#[test]
fn someone_is_the_object() {
    check(&[
        ("hami bachchalai padhaun", "हामी बच्चालाई पढाउन"),
        ("hami sathilai bolaun", "हामी साथीलाई बोलाउन"),
        ("hami uslai bhetaun", "हामी उसलाई भेटौँ"),
        ("hami uslai maddat garaun", "हामी उसलाई मद्दत गरौँ"),
        ("aba malai kaam garaun", "अब मलाई काम गराउन"),
        ("aba hamilai kaam garaun", "अब हामीलाई काम गराउन"),
        ("aba hami lai kaam garaun", "अब हामी लाई काम गराउन"),
    ]);
}

#[test]
fn other_words_in_aun_are_left_alone() {
    check(&[
        ("hami gaun", "हामी गाउँ"),
        ("hami tyo thaun", "हामी त्यो ठाउँ"),
        ("aba khaun", "अब खाउँ"),
        ("aba paun", "अब पाउन"),
        ("aba hami garaaun", "अब हामी गराउन"),
        ("gaun parchha", "गाउँ पर्छ"),
        ("thaun parchha", "ठाउँ पर्छ"),
        ("sataun parchha", "सातौँ पर्छ"),
    ]);
}

#[test]
fn to_do_comes_before_a_verb_that_needs_it() {
    check(&[
        ("basaun parchha", "बसाउन पर्छ"),
        ("basaun sakchha", "बसाउन सक्छ"),
        ("basaun lagyo", "बसाउन लाग्यो"),
        ("basaun thalyo", "बसाउन थाल्यो"),
        ("basaun khojyo", "बसाउन खोज्यो"),
        ("basaun chahanchha", "बसाउन चाहन्छ"),
        ("hami basaun khojchhau", "हामी बसाउन खोज्छौँ"),
        ("bachchalai khelaun man lagyo", "बच्चालाई खेलाउन मन लाग्यो"),
        ("bachchalai khelaun man parchha", "बच्चालाई खेलाउन मन पर्छ"),
        ("bachchalai khelaun man chha", "बच्चालाई खेलाउन मन छ"),
        // Other forms of the six verbs, but not पर्दा the curtain.
        ("basaun saknuhunchha", "बसाउन सक्नुहुन्छ"),
        ("tapai basaun chahanuhunchha", "तपाईं बसाउन चाहनुहुन्छ"),
        ("basaun khojda", "बसाउन खोज्दा"),
        ("basaun parnechha", "बसाउन पर्नेछ"),
        ("basaun lagiraheko", "बसाउन लागिरहेको"),
        ("basaun parda ma", "बसौँ पर्दा मा"),
        ("basaun parbat", "बसौँ पर्वत"),
        // The form is one of the word's choices.
        ("kapal kataun parchha", "कपाल कटाउन पर्छ"),
        ("falaun parchha", "फलाउन पर्छ"),
        ("dashain namanaun parchha", "दसैँ नमानौँ पर्छ"),
        // "Felt like playing" repeats the verb, and परिवार is no form of पर्नु.
        ("khelaun khelaun lagyo", "खेलौँ खेलौँ लाग्यो"),
        ("basaun basaun lagne", "बसौँ बसौँ लाग्ने"),
        ("aba basaun pariwar sanga", "अब बसौँ परिवार सँग"),
    ]);
}

#[test]
fn a_keyboard_waits_for_the_sentence_mark() {
    for mode in [0, 2] {
        for (typed, first, second) in [("garaun", "गराउन", "गरौँ"), ("sunaun", "सुनाउन", "सुनौँ"), ("padhaun", "पढाउन", "पढौँ")] {
            assert_eq!(keyboard(&["hami"], typed, mode)[..2], [first, second], "{typed} in mode {mode}");
        }
        assert_eq!(keyboard(&["hami"], "garaun?", mode)[0], "गरौँ?");
        assert_eq!(keyboard(&["hami"], "garaun...", mode)[0], "गराउन...");
    }
}

#[test]
fn every_form_stays_and_a_picked_word_wins() {
    for mode in [0, 2] {
        let choice = core::context("hami garaun", mode).remove(1);
        let list = core::contextual_candidates(&choice, mode);
        assert_eq!(list[..2], ["गरौँ", "गराउन"]);
        assert!(list.contains(&"garaun".to_string()));
        let picked = [(choice.token.start, "गराउन".to_string())].into();
        assert_eq!(core::render("hami garaun", mode, &picked).text, "हामी गराउन");
    }
}

#[test]
fn a_learned_word_wins() {
    for mode in [0, 2] {
        let mut session = core::Session { context: vec!["hami".into()], roman: "garaun?".into(), mode, ..Default::default() };
        assert_eq!(session.candidates()[0], "गरौँ?");
        session.set_learned([("garaun".to_string(), "गराउन".to_string())].into());
        assert_eq!(session.candidates()[0], "गराउन?");
    }
}

#[test]
fn english_and_literals_are_unchanged() {
    assert_eq!(text("hami garaun", 1), "hami garaun");
    check(&[("hami `garaun`", "हामी `garaun`")]);
}
