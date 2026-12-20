//! Words people reported, one group per issue. The wanted word goes first and the Roman
//! letters stay a choice.
use neptype_engine::core;

fn first(words: &[(&str, &str)]) {
    for (typed, wanted) in words {
        let all = core::candidates(typed);
        assert_eq!(all[0], *wanted, "{typed}: {all:?}");
        assert!(all.iter().any(|c| c == typed), "{typed} keeps its Roman letters: {all:?}");
    }
}

#[test]
fn hridaya_with_its_letters_moved() {
    // Issue 103.
    first(&[
        ("hriday", "हृदय"),
        ("hridaya", "हृदय"),
        ("rhiday", "हृदय"),
        ("rhidaya", "हृदय"),
        ("hirday", "हृदय"),
        ("hirdaya", "हृदय"),
        ("hrdaya", "हृदय"),
        ("rhidayama", "हृदयमा"),
        ("hirdayako", "हृदयको"),
    ]);
}

#[test]
fn other_words_with_vocalic_r() {
    first(&[("rhitu", "ऋतु"), ("rhishi", "ऋषि"), ("kirpa", "कृपा"), ("girha", "गृह"), ("mirga", "मृग")]);
    // Words that really have इर्.
    first(&[("birsa", "बिर्सा"), ("birse", "बिर्से"), ("kirti", "कीर्ति"), ("dushkirti", "दुष्कीर्ति"), ("nirnaya", "निर्णय"), ("sirjana", "सिर्जना")]);
}

#[test]
fn a_dropped_e_in_a_participle() {
    // Issue 53: रहको and गरका are seen now and then, but रहेको and गरेका are meant.
    first(&[("rahko", "रहेको"), ("garka", "गरेका")]);
}

#[test]
fn single_words() {
    // Issues 45, 51 and 146.
    first(&[("singh", "सिंह"), ("singhko", "सिंहको"), ("badh", "बाँध"), ("jharna", "झरना")]);
    assert!(core::candidates("jharna").iter().any(|c| c == "झर्न"));
    // An English name stays in English in Nepali + EN.
    let korea = |mode| core::Session { roman: "korea".into(), mode, ..Default::default() }.candidates();
    assert_eq!(korea(0)[0], "korea");
    assert_eq!(korea(2)[0], "कोरिया");
}

#[test]
fn half_jha_and_dha_typed_without_the_h() {
    // Named in issue 127 as the same pattern as लेख्न typed lekna.
    first(&[
        ("bujnu", "बुझ्नु"),
        ("bujna", "बुझ्न"),
        ("bujyo", "बुझ्यो"),
        ("bujcha", "बुझ्छ"),
        ("sodnu", "सोध्नु"),
        ("sodna", "सोध्न"),
        ("sodyo", "सोध्यो"),
        ("padnu", "पढ्नु"),
        ("padna", "पढ्न"),
        ("padyo", "पढ्यो"),
        ("padcha", "पढ्छ"),
        ("nabujnu", "नबुझ्नु"),
    ]);
    // Real ज, द and ड words stay first.
    first(&[("bajna", "बज्न"), ("bajyo", "बज्यो"), ("vidya", "विद्या"), ("madya", "मद्य"), ("vadyako", "वाद्यको"), ("maajne", "माज्ने"), ("odne", "ओड्ने"), ("padyaka", "पद्यका"), ("aandraharu", "आन्द्राहरू"), ("khojnu", "खोज्नु"), ("jodnu", "जोड्नु"), ("chhodnu", "छोड्नु")]);
}

#[test]
fn momo_with_visarga() {
    // Issue 177: the food is usually written मःमः. मोमो stays a choice.
    first(&[("momo", "मःमः"), ("momoharu", "मःमःहरू"), ("momoma", "मःमःमा")]);
    let all = core::candidates("momo");
    assert!(all.iter().any(|c| c == "मोमो"), "momo keeps मोमो: {all:?}");
}

#[test]
fn sadhain_with_chandrabindu() {
    // Issue 206: सधैँ, as sadhai gives. सधैं stays a choice.
    first(&[("sadhain", "सधैँ"), ("Sadhain", "सधैँ")]);
    assert!(core::candidates("sadhain").iter().any(|c| c == "सधैं"));
}

#[test]
fn chat_in_all_nepali() {
    // Issue 207: चट in All Nepali, with च्याट a choice. English chat stays first in Nepali + EN.
    let chat = |roman: &str, mode| core::Session { roman: roman.into(), mode, ..Default::default() }.candidates();
    for roman in ["chat", "Chat"] {
        let nepali = chat(roman, 2);
        assert_eq!(nepali[0], "चट", "{roman}: {nepali:?}");
        assert!(nepali.iter().any(|c| c == "च्याट"), "{roman}: {nepali:?}");
        assert!(nepali.iter().any(|c| c == roman), "{roman}: {nepali:?}");
        let mixed = chat(roman, 0);
        assert_eq!(mixed[0], roman, "{roman}: {mixed:?}");
        assert!(mixed.iter().any(|c| c == "चट"), "{roman}: {mixed:?}");
    }
}

#[test]
fn asadhyai_typed_without_the_y() {
    // Issue 269: asadhai is असाध्यै (असधै is not a word). The same dropped y in other ध्य words.
    first(&[
        ("asadhai", "असाध्यै"),
        ("asaddhai", "असाध्यै"),
        ("asadyai", "असाध्यै"),
        ("asadhyai", "असाध्यै"),
        ("bidharthi", "विद्यार्थी"),
        ("vidharthi", "विद्यार्थी"),
        ("adhayan", "अध्ययन"),
        ("adhyan", "अध्ययन"),
    ]);
}

#[test]
fn tya_typed_as_te() {
    // Issue 270: testai is त्यस्तै, as testo is त्यस्तो. Chat writes त्य as te or tye.
    first(&[
        ("testai", "त्यस्तै"),
        ("testa", "त्यस्ता"),
        ("tesle", "त्यसले"),
        ("teslai", "त्यसलाई"),
        ("tesma", "त्यसमा"),
        ("tesari", "त्यसरी"),
        ("tesai", "त्यसै"),
        ("tesaile", "त्यसैले"),
        ("tesaiko", "त्यसैको"),
        ("tesbela", "त्यसबेला"),
        ("tehi", "त्यही"),
        ("tei", "त्यही"),
        ("tehin", "त्यहीँ"),
        ("teta", "त्यता"),
        ("tetai", "त्यतै"),
        ("teti", "त्यति"),
        ("tetti", "त्यति"),
        ("tetikai", "त्यतिकै"),
        ("tettikai", "त्यत्तिकै"),
        ("teso", "त्यसो"),
        ("tyesle", "त्यसले"),
        ("tyeslai", "त्यसलाई"),
        ("tyesma", "त्यसमा"),
        ("tyesari", "त्यसरी"),
        ("tyetikai", "त्यतिकै"),
        ("testo", "त्यस्तो"),
        ("tesko", "त्यसको"),
    ]);
    // The same e for अ in यस- and कस- words, as yesto and kesto already give.
    first(&[
        ("yei", "यही"),
        ("yeti", "यति"),
        ("yetikai", "यतिकै"),
        ("kesle", "कसले"),
        ("kesko", "कसको"),
        ("kesma", "कसमा"),
        ("keso", "कसो"),
        ("kesari", "कसरी"),
    ]);
    assert!(core::candidates("kesari").iter().any(|c| c == "केसरी"), "kesari keeps केसरी");
    // English yeti stays English only in an English sentence.
    let mixed = |s: &str| core::render(s, 0, &Default::default()).text;
    assert_eq!(mixed("malai yeti thaha cha"), "मलाई यति थाहा छ");
    assert_eq!(mixed("the yeti is big"), "the yeti is big");
    assert_eq!(mixed("malai testai lagyo"), "मलाई त्यस्तै लाग्यो");
}

#[test]
fn chhe_keeps_the_typed_final_e() {
    // Issue 298: छ is far more common than छे, but a typed chhe is छे, not छ.
    first(&[("chhe", "छे"), ("garchhe", "गर्छे")]);
    assert!(core::candidates("chhe").iter().any(|c| c == "छ"), "chhe keeps छ as a choice");
    assert!(core::candidates("garchhe").iter().any(|c| c == "गर्छ"), "garchhe keeps गर्छ as a choice");
    // The same -छे ending typed without its h (garche) is गर्छे, not गर्छ or गर्चे.
    let garche = core::candidates("garche");
    assert_eq!(garche[0], "गर्छे", "garche gives गर्छे first: {garche:?}");
    assert_ne!(garche[0], "गर्छ", "garche is not गर्छ: {garche:?}");
    for mode in [0, 2] {
        let session = core::Session { roman: "garche".into(), mode, ..Default::default() }.candidates();
        assert_eq!(session[0], "गर्छे", "garche in mode {mode}: {session:?}");
    }
    // A sentence's first-person -e agreement never turns -छे into a non-word.
    let all = |s: &str| core::render(s, 0, &Default::default()).text;
    assert_eq!(all("ma chhe"), "म छे");
    assert_eq!(all("ma garchhe"), "म गर्छे");
    assert_eq!(all("ma gare"), "म गरेँ");
}

#[test]
fn final_ee_and_english_e_keep_their_spelling() {
    // Final ee is the long vowel ी/ई, not the single final e of chhe.
    first(&[("gaadee", "गाडी"), ("bajee", "बाजी"), ("kaalee", "काली")]);
    // An English word keeps its usual Nepali spelling (name → नाम, not नेम).
    let name = |mode| core::Session { roman: "name".into(), mode, ..Default::default() }.candidates();
    assert_eq!(name(2)[0], "नाम");
    assert!(name(0).iter().any(|c| c == "नाम"), "name offers नाम: {:?}", name(0));
}

#[test]
fn final_n_offers_nasal_marks() {
    // Issue 298: a final n typed in Roman can be ं or ँ in Nepali.
    for (typed, wanted) in [("kan", "कं"), ("kan", "काँ"), ("han", "हं"), ("naun", "नौँ"), ("naun", "नौं"), ("aan", "आँ")] {
        let all = core::candidates(typed);
        assert!(all.iter().any(|c| c == wanted), "{typed} should offer {wanted}: {all:?}");
    }
    // The ordinary readings stay first.
    let top_nepali = |typed: &str| core::candidates(typed).into_iter().find(|c| core::native(c)).unwrap();
    assert_eq!(top_nepali("kan"), "कान");
    assert_eq!(top_nepali("han"), "हान");
    assert_eq!(top_nepali("naun"), "नाउँ");
    // Two-letter words and English words do not gain unrelated nasal spellings.
    assert!(core::candidates("on").iter().all(|c| !c.starts_with("ओं") && !c.starts_with("ओँ")));
    for typed in ["pan", "dragon", "ban", "win", "men"] {
        assert!(core::candidates(typed).iter().all(|c| !c.ends_with('ं') && !c.ends_with('ँ')), "{typed}: {:?}", core::candidates(typed));
    }
}

#[test]
fn batau_keeps_the_typed_u() {
    // Issue 265: बाटो is common, but a typed batau is बताउ.
    first(&[("batau", "बताउ")]);
    assert!(core::candidates("batau").iter().any(|c| c == "बाटो"), "batau keeps बाटो as a choice");
    assert_eq!(core::candidates("banau")[0], "बनाउ");
}
