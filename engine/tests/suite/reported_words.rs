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

#[test]
fn words_reported_from_the_website_and_iphone() {
    // Issues 302 to 305, 307 and 309.
    first(&[
        ("anar", "अनार"),
        ("anarko", "अनारको"),
        ("anarma", "अनारमा"),
        ("majhidai", "माझिदै"),
        ("majhidaai", "माझीदाई"),
        ("chlaayako", "चलायको"),
        ("chlayako", "चलायको"),
        ("chlayo", "चलायो"),
        ("chlaayo", "चलायो"),
        ("chlaunu", "चलाउनु"),
        ("hasilo", "हसिलो"),
        ("hasila", "हसिला"),
        ("parkhi", "पर्खि"),
        ("baaseko", "बासेको"),
        ("baaseka", "बासेका"),
    ]);
    for (typed, kept) in [("majhidai", "माझीदाई"), ("parkhi", "पारखी"), ("hasilo", "हासिल")] {
        let all = core::candidates(typed);
        assert!(all.iter().any(|c| c == kept), "{typed} keeps {kept}: {all:?}");
    }
    // The same letters with a different meaning keep their own word.
    first(&[("hasil", "हासिल"), ("baseko", "बसेको")]);
}

#[test]
fn her_in_all_nepali() {
    // Issue 308: हेर in All Nepali, with हर a choice. A sentence decides in Nepali + EN.
    let her = |mode| core::Session { roman: "her".into(), mode, ..Default::default() }.candidates();
    assert_eq!(her(2)[0], "हेर", "{:?}", her(2));
    assert!(her(2).iter().any(|c| c == "हर"), "{:?}", her(2));
    assert_eq!(her(0)[0], "her");
    let text = |s: &str, mode| core::render(s, mode, &Default::default()).text;
    assert_eq!(text("her na", 2), "हेर न");
    assert_eq!(text("malai her", 0), "मलाई हेर");
    assert_eq!(text("tell her to wait", 0), "tell her to wait");
    // Other everyday Nepali words spelled like an English one, in All Nepali.
    for (typed, wanted) in [("base", "बसे"), ("chute", "छुटे"), ("gala", "गला"), ("harsh", "हर्ष"), ("pale", "पाले"), ("sake", "सके"), ("pap", "पाप")] {
        let all = core::Session { roman: typed.into(), mode: 2, ..Default::default() }.candidates();
        assert_eq!(all[0], wanted, "{typed}: {all:?}");
    }
}

#[test]
fn short_a_spellings_stay_near_the_top() {
    // Issue 299: काम and वाल stay first, with कम and वल among the first three choices.
    for (typed, wanted, short) in [("kam", "काम", "कम"), ("wal", "वाल", "वल")] {
        let all = core::candidates(typed);
        assert_eq!(all[0], wanted, "{typed}: {all:?}");
        assert!(all[..3].iter().any(|c| c == short), "{typed}: {all:?}");
    }
    first(&[("waala", "वाला"), ("kaam", "काम")]);
}

#[test]
fn hu_with_chandrabindu() {
    // Issue 310.
    first(&[("hu", "हुँ"), ("hun", "हुन्")]);
    assert!(core::candidates("hun")[..3].iter().any(|c| c == "हुँ"), "{:?}", core::candidates("hun"));
    for mode in [0, 2] {
        let text = |s: &str| core::render(s, mode, &Default::default()).text;
        assert_eq!(text("ma nepali hu"), "म नेपाली हुँ");
        assert_eq!(text("ma bidyarthi hu"), "म विद्यार्थी हुँ");
        assert_eq!(text("uniharu nepali hun"), "उनीहरू नेपाली हुन्");
    }
}

#[test]
fn an_offers_chandrabindu() {
    // Issue 311: अँ is a choice, and English an stays first in Nepali + EN.
    let an = |mode| core::Session { roman: "an".into(), mode, ..Default::default() }.candidates();
    assert_eq!(an(0)[0], "an");
    for mode in [0, 2] {
        assert!(an(mode)[..4].iter().any(|c| c == "अँ"), "{:?}", an(mode));
    }
}

#[test]
fn nasal_interjections_come_early() {
    let typed = |roman: &str, mode| core::Session { roman: roman.into(), mode, ..Default::default() }.candidates();
    for mode in [0, 2] {
        assert_eq!(typed("aan", mode)[..3], ["अँ", "आँ", "आन"], "{mode}");
    }
    assert_eq!(typed("an", 2)[0], "अँ");
    assert_eq!(typed("an", 0)[..2], ["an", "अँ"]);
    // हँ is the choice after हान (from हान्नु), which stays the first Nepali word.
    for word in ["han", "haan"] {
        assert_eq!(typed(word, 2)[..2], ["हान", "हँ"], "{word}");
        assert!(typed(word, 0)[..3].iter().any(|c| c == "हँ"), "{word}: {:?}", typed(word, 0));
        assert!(typed(word, 2).iter().any(|c| c == "हाँ"), "{word}");
    }
    let text = |s: &str| core::render(s, 0, &Default::default()).text;
    assert_eq!(text("this is an apple"), "this is an apple");
}

#[test]
fn final_ey_offers_the_e_reading() {
    // Issue 312.
    first(&[("daley", "दले"), ("dale", "दले"), ("tyasley", "त्यसले"), ("usley", "उसले"), ("hamiley", "हामीले")]);
    for (typed, at, wanted) in [("gharey", 1, "घरे"), ("kaley", 1, "काले"), ("maley", 0, "माले"), ("garey", 0, "गरे")] {
        let nepali: Vec<String> = core::candidates(typed).into_iter().filter(|c| core::native(c)).collect();
        assert_eq!(nepali[at], wanted, "{typed}: {nepali:?}");
    }
    let mixed = |s: &str| core::render(s, 0, &Default::default()).text;
    assert_eq!(mixed("daley haru"), "दले हरू");
    assert_eq!(mixed("dale haru"), "दले हरू");
}

#[test]
fn hainan_and_short_haru() {
    // Issue 313.
    first(&[
        ("hainan", "हैनन्"),
        ("hunnan", "हुन्नन्"),
        ("chhainan", "छैनन्"),
        ("yinaru", "यिनीहरू"),
        ("yinarle", "यिनीहरूले"),
        ("yinaruko", "यिनीहरूको"),
        ("unaru", "उनीहरू"),
        ("unarle", "उनीहरूले"),
        ("tinaru", "तिनीहरू"),
        ("tinarle", "तिनीहरूले"),
    ]);
    assert!(core::candidates("hainan").iter().any(|c| c == "हाइनान"));
}

#[test]
fn loose_chat_spellings() {
    // Issue 314: moon is मन before पर्छ and stays English elsewhere.
    first(&[("tme", "तिमी")]);
    let text = |s: &str, mode| core::render(s, mode, &Default::default()).text;
    for mode in [0, 2] {
        assert_eq!(text("molai tme moon porx", mode), "मलाई तिमी मन पर्छ");
        assert_eq!(text("malai moon paryo", mode), "मलाई मन पर्\u{200d}यो");
    }
    assert_eq!(text("the moon is bright", 0), "the moon is bright");
    assert_eq!(text("moon herna", 0), "moon हेर्न");
    let moon = core::Session { roman: "moon".into(), mode: 0, ..Default::default() }.candidates();
    assert_eq!(moon[0], "moon");
    assert!(moon.iter().any(|c| c == "मन"), "{moon:?}");
}

#[test]
fn chat_che_is_still_chha() {
    // Keeping the typed e of chhe (issue 298) must not reach the chat ending -che, or other
    // words whose last vowel is typed as e.
    first(&[
        ("parche", "पर्छ"),
        ("janche", "जान्छ"),
        ("hunche", "हुन्छ"),
        ("aunche", "आउँछ"),
        ("dinche", "दिन्छ"),
        ("sakche", "सक्छ"),
        ("pache", "पछि"),
        ("pachhe", "पछि"),
        ("chaine", "छैन"),
        ("chhaine", "छैन"),
    ]);
    // With the second h the e is kept.
    first(&[("janchhe", "जान्छे"), ("parchhe", "पर्छे"), ("hunchhe", "हुन्छे")]);
    for mode in [0, 2] {
        let text = |s: &str| core::render(s, mode, &Default::default()).text;
        assert_eq!(text("malai parche"), "मलाई पर्छ");
        assert_eq!(text("ma janche"), "म जान्छ");
        assert_eq!(text("khana pache"), "खाना पछि");
        assert_eq!(text("paisa chaine"), "पैसा छैन");
    }
}

#[test]
fn udhyog_uses_the_unaspirated_conjunct() {
    // Issue 328: the everyday noun is उद्योग, not उध्योग.
    first(&[("Udhyog", "उद्योग"), ("udhyog", "उद्योग"), ("udhyoga", "उद्योग"), ("udyog", "उद्योग"), ("udhyogko", "उद्योगको"), ("udhyogma", "उद्योगमा")]);
    for mode in [0, 2] {
        let session = core::Session { roman: "Udhyog".into(), mode, ..Default::default() };
        let candidates = session.candidates();
        assert_eq!(candidates[0], "उद्योग", "{mode}: {candidates:?}");
        assert!(candidates.iter().any(|c| c == "Udhyog"));
    }
}

#[test]
fn bidambana_prefers_the_trusted_spelling() {
    // Issue 344: prefer the established spelling for this reported Roman input.
    first(&[("bidambana", "विडम्बना"), ("vidambana", "विडम्बना"), ("bidambanako", "विडम्बनाको"), ("bidambanama", "विडम्बनामा")]);
    for mode in [0, 2] {
        let session = core::Session { roman: "bidambana".into(), mode, ..Default::default() };
        let candidates = session.candidates();
        assert_eq!(candidates[0], "विडम्बना", "{mode}: {candidates:?}");
        assert!(candidates.iter().any(|c| c == "bidambana"));
    }
}

#[test]
fn the_nasal_mark_follows_nepali_spelling() {
    first(&[
        // A native word's nasal vowel takes चन्द्रविन्दु, also above a vowel sign.
        ("egharaun", "एघारौँ"),
        ("sataun", "सातौँ"),
        ("aathaun", "आठौँ"),
        ("lakhaun", "लाखौँ"),
        ("pahenlo", "पहेँलो"),
        ("bhainsi", "भैँसी"),
        ("bagaincha", "बगैँचा"),
        ("dasainko", "दसैँको"),
        // शिरविन्दु in words from Sanskrit.
        ("sanskritik", "सांस्कृतिक"),
        ("sansar", "संसार"),
        ("sanrakshan", "संरक्षण"),
        ("singh", "सिंह"),
        ("swayam", "स्वयं"),
        ("ewam", "एवं"),
        // Written with the dot by choice.
        ("tapai", "तपाईं"),
        ("tapaiko", "तपाईंको"),
        ("kathmandu", "काठमाडौं"),
    ]);
}

#[test]
fn a_nasal_word_is_not_hidden_by_a_rare_one() {
    first(&[
        ("jahan", "जहाँ"),
        ("uhan", "उहाँ"),
        ("nayan", "नयाँ"),
        ("akha", "आँखा"),
        ("ankhama", "आँखामा"),
        ("akada", "आँकडा"),
        ("dant", "दाँत"),
        ("bandar", "बाँदर"),
        ("chandi", "चाँदी"),
        ("bhando", "भाँडो"),
        ("saap", "साँप"),
        ("dasain", "दसैँ"),
        ("andhyaro", "अँध्यारो"),
        ("aphusangai", "आफूसँगै"),
        ("bhui", "भुइँ"),
        ("ladai", "लडाइँ"),
    ]);
    for (typed, kept) in [("jahan", "जहान"), ("nayan", "नयन"), ("chandi", "चण्डी"), ("ladai", "लडाई"), ("saap", "साप")] {
        let all = core::candidates(typed);
        assert!(all[..4].iter().any(|c| c == kept), "{typed} keeps {kept}: {all:?}");
    }
    // Words with न or without a mark keep it.
    first(&[("bayan", "बयान"), ("khaye", "खाएँ"), ("bhanda", "भन्दा"), ("sathi", "साथी")]);
}

#[test]
fn a_nasal_left_out_is_restored_from_the_stem() {
    first(&[
        // Verbs in -आउनु, the passive, and stems in a plain consonant.
        ("pathauchhin", "पठाउँछिन्"),
        ("pauthyo", "पाउँथ्यो"),
        ("kamaucha", "कमाउँछ"),
        ("bhanida", "भनिँदा"),
        ("chahada", "चाहँदा"),
        // Verbs with a nasal of their own.
        ("hasnu", "हाँस्नु"),
        ("hasaunu", "हँसाउनु"),
        ("tasnu", "टाँस्नु"),
        ("hidnu", "हिँड्नु"),
        // The word before an ending.
        ("thaudekhi", "ठाउँदेखि"),
        ("gaubhari", "गाउँभरि"),
        // First person, with x for छ too.
        ("herau", "हेरौँ"),
        ("garxaun", "गर्छौँ"),
        ("hunchaun", "हुन्छौँ"),
    ]);
    // Other words that begin or end like these are left alone.
    first(&[("hospital", "हस्पिटल"), ("hastalekhan", "हस्तलेखन"), ("hasilo", "हसिलो"), ("garchhau", "गर्छौ"), ("thie", "थिए"), ("bhanda", "भन्दा")]);
    first(&[("sidaa", "सिदा"), ("asuka", "असुका"), ("bensima", "बेँसीमा"), ("chandikaa", "चण्डिका"), ("paanchaundekhi", "पाँचौँदेखि"), ("adkauchhaun", "अड्काउँछौँ")]);
    // After -इ, दिन is the verb दिनु and takes no nasal.
    first(&[("pathaidina", "पठाइदिन"), ("dekhaidina", "देखाइदिन"), ("lyaidina", "ल्याइदिन"), ("bandina", "बन्दिन")]);
}

#[test]
fn dya_typed_with_an_h() {
    // The pattern behind issue 328: द्य is often typed dhy, in far more words than उद्योग.
    first(&[
        ("vidhyalay", "विद्यालय"),
        ("bidhyalay", "विद्यालय"),
        ("mahavidhyalay", "महाविद्यालय"),
        ("vishwavidhyalay", "विश्वविद्यालय"),
        ("vidhyarthi", "विद्यार्थी"),
        ("bidhyarthi", "विद्यार्थी"),
        ("vidhyarthiharu", "विद्यार्थीहरू"),
        ("vidhya", "विद्या"),
        ("khadhya", "खाद्य"),
        ("yadhyapi", "यद्यपि"),
        ("udhyam", "उद्यम"),
        ("udhyami", "उद्यमी"),
        ("udhyan", "उद्यान"),
        ("audhyogik", "औद्योगिक"),
        ("gadhya", "गद्य"),
        // Words that really have ध्य keep it.
        ("madhya", "मध्य"),
        ("dhyan", "ध्यान"),
        ("adhyaksha", "अध्यक्ष"),
        ("adhyayan", "अध्ययन"),
        ("sandhya", "सन्ध्या"),
        ("badhya", "बाध्य"),
        ("sadhya", "साध्य"),
        ("andhyaro", "अँध्यारो"),
    ]);
}

#[test]
fn a_known_word_goes_before_a_spelling_nepali_never_uses() {
    // Issue 344: bidambana gave बिदम्बना, which is no word. A word the trusted list has goes
    // first when it differs only in letters Roman typing cannot tell apart (ब/व, द/ड, स/ष).
    first(&[
        ("bidambana", "विडम्बना"),
        ("vidambana", "विडम्बना"),
        ("abasarbat", "अवसरबाट"),
        ("adhikaridwara", "अधिकारीद्वारा"),
        ("apabah", "अपवाह"),
        ("atiyatharthabad", "अतियथार्थवाद"),
        ("anustup", "अनुष्टुप"),
        // Vowel length alone does not overrule a reading.
        ("aimaiko", "आइमाईको"),
        // A word that differs in more than that still needs to be far more common.
        ("hasideu", "हसिदेऊ"),
        ("slakka", "स्लक्क"),
    ]);
}

#[test]
fn everyday_exclamations() {
    // Issues 342 and 345, with other exclamations Nepali Wikipedia rarely writes.
    first(&[
        ("hait", "हैट"),
        ("chya", "छ्या"),
        ("chhya", "छ्या"),
        ("xya", "छ्या"),
        ("dhat", "धत्"),
        ("abui", "आबुई"),
        ("aabui", "आबुई"),
        ("ammai", "आम्मै"),
        ("aiya", "ऐया"),
        ("achha", "अच्छा"),
        ("acha", "अच्छा"),
        ("chhi", "छि"),
        ("wah", "वाह"),
        ("syabas", "स्याबास"),
        ("shyabash", "स्याबास"),
        ("hya", "ह्या"),
    ]);
    // हाइट (height) stays a choice.
    assert!(core::candidates("hait").iter().any(|c| c == "हाइट"));
    // Typed with a capital T for ट, in both modes (issue 345 came from All Nepali).
    for mode in [0, 2] {
        let session = core::Session { roman: "HaiT".into(), mode, ..Default::default() };
        let candidates = session.candidates();
        assert_eq!(candidates[0], "हैट", "{mode}: {candidates:?}");
        assert!(candidates.iter().any(|c| c == "HaiT"));
    }
    // launa is first the verb form (लुगा लाउन); लौन comes right after it.
    let launa = core::candidates("launa");
    assert_eq!(&launa[..2], ["लाउन", "लौन"], "{launa:?}");
}

#[test]
fn sthiti_typed_with_its_h_moved() {
    // Issue 352: stithi is a common way to type sthiti. स्तिथि is not a word; स्थिति is.
    let words = [("stithi", "स्थिति"), ("paristithi", "परिस्थिति"), ("stithima", "स्थितिमा"), ("paristithima", "परिस्थितिमा"), ("stithiko", "स्थितिको"), ("paristithile", "परिस्थितिले")];
    first(&words);
    // The spelling as typed stays a choice.
    assert_eq!(core::candidates("stithi")[1], "स्तिथि");
    assert_eq!(core::candidates("paristithi")[1], "परिस्तिथि");
    for mode in [0, 2] {
        for (typed, wanted) in words {
            let session = core::Session { roman: typed.into(), mode, ..Default::default() };
            let candidates = session.candidates();
            assert_eq!(candidates[0], wanted, "{mode} {typed}: {candidates:?}");
            assert!(candidates.iter().any(|c| c == typed), "{mode} {typed}: {candidates:?}");
        }
        assert_eq!(core::render("deshko stithi kasto cha", mode, &Default::default()).text, "देशको स्थिति कस्तो छ");
        assert_eq!(core::render("ahileko paristithi kasto cha", mode, &Default::default()).text, "अहिलेको परिस्थिति कस्तो छ");
    }
    // The usual spelling is as before.
    first(&[("sthiti", "स्थिति"), ("paristhiti", "परिस्थिति"), ("sthitima", "स्थितिमा"), ("paristhitima", "परिस्थितिमा"), ("sthitiko", "स्थितिको")]);
    // तिथि and थिति are words of their own, one moved h apart.
    first(&[("tithi", "तिथि"), ("thiti", "थिति")]);
}

#[test]
fn aushadhi_typed_without_the_h() {
    // Both औषधि and औषधी occur in Nepali text. Do not confuse either with औषदी.
    let words = [
        ("aushadi", "औषधि"), ("ausadi", "औषधि"),
        ("aushadiko", "औषधिको"), ("ausadiko", "औषधिको"),
        ("aushadile", "औषधिले"), ("ausadile", "औषधिले"),
        ("aushadima", "औषधिमा"), ("aushadilai", "औषधिलाई"),
        ("aushadiharu", "औषधिहरू"),
    ];
    first(&words);
    for mode in [0, 2] {
        for (typed, wanted) in words {
            let session = core::Session { roman: typed.into(), mode, ..Default::default() };
            let candidates = session.candidates();
            assert_eq!(candidates[0], wanted, "{mode} {typed}: {candidates:?}");
            assert!(candidates.iter().any(|c| c == typed), "{mode} {typed}: {candidates:?}");
        }
        for typed in ["aushadi", "ausadi"] {
            let candidates = core::Session { roman: typed.into(), mode, ..Default::default() }.candidates();
            assert!(candidates.iter().any(|c| c == "औषधी"), "{mode} {typed}: {candidates:?}");
        }
        assert_eq!(core::render("aushadi khaye", mode, &Default::default()).text, "औषधि खाएँ");
        assert_eq!(core::render("aushadiko naam ke ho", mode, &Default::default()).text, "औषधिको नाम के हो");
        assert_eq!(core::render("aushadile kam garyo", mode, &Default::default()).text, "औषधिले काम गर्\u{200d}यो");
    }
    // Keep the usual aspirated spellings and the explicitly long vowel unchanged.
    first(&[
        ("aushadhi", "औषधि"), ("ausadhi", "औषधि"),
        ("aushadhiko", "औषधिको"), ("aushadhima", "औषधिमा"),
        ("aushadhiharu", "औषधिहरू"), ("aushadhee", "औषधी"),
        ("ausadhee", "औषधी"), ("aushadhiile", "औषधीले"),
        ("vidya", "विद्या"), ("madya", "मद्य"), ("jodnu", "जोड्नु"),
    ]);
}

#[test]
fn pani_is_water_beside_chat_spellings_of_the_same_neighbours() {
    // "pani" is पानी when a neighbour already means water, including chat spellings
    // of those neighbours (khanxu, parxa, swacha, maa). A subject before pani still
    // keeps पनि, and the Roman letters stay a choice.
    let mixed = |s: &str| core::render(s, 0, &Default::default()).text;
    assert_eq!(mixed("Ma pani pani khanxu"), "म पनि पानी खान्छु");
    assert_eq!(mixed("ma pani pani khanchhu"), "म पनि पानी खान्छु");
    assert_eq!(mixed("pani khanxu"), "पानी खान्छु");
    assert_eq!(mixed("pani khanchhu"), "पानी खान्छु");
    assert_eq!(mixed("pani parxa"), "पानी पर्छ");
    assert_eq!(mixed("pani chahinxa"), "पानी चाहिन्छ");
    assert_eq!(mixed("pani chahinchha"), "पानी चाहिन्छ");
    assert_eq!(mixed("pani bagxa"), "पानी बग्छ");
    assert_eq!(mixed("pani bagchha"), "पानी बग्छ");
    assert_eq!(mixed("pani chuhinxa"), "पानी चुहिन्छ");
    assert_eq!(mixed("pani maa"), "पानी मा");
    assert_eq!(mixed("swacha pani"), "स्वच्छ पानी");
    assert_eq!(mixed("khola maa pani"), "खोला मा पानी");
    assert_eq!(mixed("akasha ko pani"), "आकाश को पानी");
    assert_eq!(mixed("ma pani khanxu"), "म पनि खान्छु");
    assert_eq!(mixed("ma pani jaanchu"), "म पनि जान्छु");
    assert_eq!(mixed("timi pani piu"), "तिमी पनि पिउ");
    assert!(core::candidates("pani").iter().any(|c| c == "pani"));
    assert!(core::candidates("khanxu").iter().any(|c| c == "khanxu"));
    for mode in [0, 2] {
        assert_eq!(core::render("Ma pani pani khanxu", mode, &Default::default()).text, "म पनि पानी खान्छु");
        assert_eq!(core::render("pani khanchu", mode, &Default::default()).text, "पानी खान्छु");
    }
}

#[test]
fn nepalimai_is_only_in_nepali() {
    // As every other word with -mai (gharmai, bhashamai): नेपालीमै, not नेपालीमाई.
    first(&[("nepalimai", "नेपालीमै"), ("nepalima", "नेपालीमा"), ("nepalilai", "नेपालीलाई")]);
    assert!(core::candidates("nepalimai").contains(&"नेपालीमाई".to_string()));
    assert_eq!(core::render("nepalimai message pathauchhu hai", 0, &Default::default()).text, "नेपालीमै message पठाउँछु है");
}

#[test]
fn raichha_also_offers_the_full_spelling() {
    // रैछ is how रहेछ is said: typed that way it stays first, with रहेछ the next choice.
    first(&[("raichha", "रैछ"), ("raicha", "रैछ"), ("rahechha", "रहेछ")]);
    for typed in ["raichha", "raicha"] {
        assert_eq!(core::candidates(typed)[1], "रहेछ", "{typed}");
    }
}

#[test]
fn reduplicated_kinship_keeps_the_final_aa() {
    // dada is दादा, not दाद, and nana is नाना, as mama, kaka, baba and papa already keep आ.
    first(&[
        ("dada", "दादा"),
        ("daada", "दादा"),
        ("Dada", "दादा"),
        ("dadako", "दादाको"),
        ("dadama", "दादामा"),
        ("dadamaa", "दादामा"),
        ("dadakai", "दादाकै"),
        ("dadalai", "दादालाई"),
        ("dadale", "दादाले"),
        ("dadaharu", "दादाहरू"),
        ("daadako", "दादाको"),
        ("daadama", "दादामा"),
        ("daadamaa", "दादामा"),
        ("daadakai", "दादाकै"),
        ("dadaji", "दादाजी"),
        ("daadaji", "दादाजी"),
        ("nana", "नाना"),
        ("nanako", "नानाको"),
        ("nanama", "नानामा"),
        ("nanalai", "नानालाई"),
        ("nanakai", "नानाकै"),
        ("mama", "मामा"),
        ("kaka", "काका"),
        ("papa", "पापा"),
        ("didi", "दिदी"),
    ]);
    let baba = core::candidates("baba");
    assert_eq!(baba.iter().find(|c| c.chars().any(|ch| ('\u{0900}'..='\u{097f}').contains(&ch))).map(String::as_str), Some("बाबा"), "baba: {baba:?}");
    assert!(baba.iter().any(|c| c == "baba"), "baba keeps its Roman letters: {baba:?}");
    assert!(core::candidates("dada").iter().any(|c| c == "दाद"), "dada keeps दाद");
    assert!(core::candidates("dada").iter().any(|c| c == "डाडा"), "dada keeps डाडा");
    assert!(core::candidates("dadako").iter().any(|c| c == "डाँडाको"), "dadako keeps डाँडाको");
    assert!(core::candidates("nana").iter().any(|c| c == "नन"), "nana keeps नन");
    assert!(core::candidates("nana").iter().any(|c| c == "नान"), "nana keeps नान");
    // Ringworm, hill names and other words that drop a final आ stay as they were.
    first(&[
        ("daad", "दाद"),
        ("dadaa", "डाँडा"),
        ("daanda", "डाँडा"),
        ("dadagau", "डाँडागाउँ"),
        ("dadabazar", "डाँडाबजार"),
        ("nanaka", "नानक"),
        ("nama", "नाम"),
        ("rama", "राम"),
        ("jata", "जता"),
    ]);
    assert_eq!(core::render("mero dada", 0, &Default::default()).text, "मेरो दादा");
    assert_eq!(core::render("mero nana", 2, &Default::default()).text, "मेरो नाना");
    assert_eq!(core::render("my dada is here", 0, &Default::default()).text, "my dada is here");
}

#[test]
fn number_words_take_the_long_i() {
    // Found with a Nepali spelling guide: बाईस beside बीस and चालीस, not बाइस.
    first(&[
        ("unnais", "उन्नाईस"),
        ("bis", "बीस"),
        ("ekkais", "एक्काईस"),
        ("bais", "बाईस"),
        ("teis", "तेईस"),
        ("chaubis", "चौबीस"),
        ("pachis", "पच्चीस"),
        ("pachchis", "पच्चीस"),
        ("chhabbis", "छब्बीस"),
        ("sattais", "सत्ताईस"),
        ("atthais", "अट्ठाईस"),
        ("unantis", "उनन्तीस"),
        ("tis", "तीस"),
        ("ektis", "एकतीस"),
        ("chautis", "चौँतीस"),
        ("paitis", "पैँतीस"),
        ("saitis", "सैँतीस"),
        ("athtis", "अठतीस"),
        ("unanchalis", "उनन्चालीस"),
        ("chalis", "चालीस"),
        ("bayalis", "बयालीस"),
        ("chawalis", "चवालीस"),
        ("paitalis", "पैँतालीस"),
        ("paintalis", "पैँतालीस"),
        ("chhayalis", "छयालीस"),
        ("satchalis", "सतचालीस"),
        ("athchalis", "अठचालीस"),
        ("chhapanna", "छपन्न"),
        ("asi", "असी"),
    ]);
    // The short spelling, the dot and other words for the same letters stay choices.
    for (typed, kept) in [("bais", "बाइस"), ("bais", "बैँस"), ("unnais", "उन्नाइस"), ("paitalis", "पैंतालीस")] {
        assert!(core::candidates(typed).iter().any(|c| c == kept), "{typed} keeps {kept}");
    }
    first(&[("sathi", "साथी")]);
    assert_eq!(core::render("tis jana manchhe", 2, &Default::default()).text, "तीस जना मान्छे");
}

#[test]
fn past_with_thyo_follows_the_participle() {
    // gaethyo is गएथ्यो, as gaeko is गएको; गाएथ्यो (sang) is typed gaaethyo.
    first(&[
        ("gaethyo", "गएथ्यो"),
        ("gayethyo", "गएथ्यो"),
        ("gaethe", "गएथे"),
        ("gaethin", "गएथिन्"),
        ("gaethen", "गएथेँ"),
        ("bhayethyo", "भएथ्यो"),
        ("aayethyo", "आएथ्यो"),
        ("khaethyo", "खाएथ्यो"),
        ("garethyo", "गरेथ्यो"),
    ]);
}

#[test]
fn shraddha_words_typed_with_letters_left_out() {
    // Close spellings of the reported shrddanjali (issue 447): s for sh, or one d for द्ध.
    first(&[
        ("shrdhanjali", "श्रद्धाञ्जली"),
        ("shradanjali", "श्रद्धाञ्जली"),
        ("sradhanjali", "श्रद्धाञ्जली"),
        ("Sradhanjali", "श्रद्धाञ्जली"),
        ("sradhanjaliko", "श्रद्धाञ्जलीको"),
        ("sradha", "श्रद्धा"),
        ("shrdha", "श्रद्धा"),
        ("sradhako", "श्रद्धाको"),
        ("sradhalu", "श्रद्धालु"),
        ("sradheya", "श्रद्धेय"),
    ]);
    // Other words spelled with the same letters stay.
    first(&[("shradha", "श्राद्ध"), ("shrada", "शरद"), ("shradaa", "शारदा"), ("shraddha", "श्रद्धा")]);
    assert!(core::candidates("sradhanjali").iter().any(|c| c == "sradhanjali"), "the Roman letters stay a choice");
    assert_eq!(core::render("hardik shrdhanjali", 0, &Default::default()).text, "हार्दिक श्रद्धाञ्जली");
}

#[test]
fn feminine_habitual_past_ends_in_long_i() {
    first(&[
        ("garthi", "गर्थी"),
        ("gardathi", "गर्दथी"),
        ("bastathi", "बस्तथी"),
        ("basthi", "बस्थी"),
        ("janthi", "जान्थी"),
        ("khanthi", "खान्थी"),
        ("hunthi", "हुन्थी"),
        ("bhanthi", "भन्थी"),
        ("aauthi", "आउँथी"),
        ("aaundathi", "आउँदथी"),
        ("hundathi", "हुँदथी"),
        ("bolthi", "बोल्थी"),
        ("lagauthi", "लगाउँथी"),
    ]);
    // Words that are not verbs keep their spelling.
    first(&[("mathi", "माथि"), ("atithi", "अतिथि"), ("tithi", "तिथि"), ("pothi", "पोथी"), ("hauthi", "हाउथी"), ("bidyarthi", "विद्यार्थी")]);
}

#[test]
fn words_from_the_spelling_guide() {
    first(&[
        ("tini", "तिनी"),
        ("tinilai", "तिनीलाई"),
        ("tiniharu", "तिनीहरू"),
        ("dota", "दोटा"),
        ("gori", "गोरी"),
        ("gorilai", "गोरीलाई"),
        ("saane", "साने"),
        ("sete", "सेते"),
        ("samdhi", "सम्धी"),
        ("samdhiko", "सम्धीको"),
        ("samdhini", "सम्धिनी"),
        ("achami", "अछामी"),
        ("hoos", "होओस्"),
        ("ghatibadhi", "घटीबढी"),
        ("haluwaai", "हलुवाई"),
        ("tyalle", "त्यल्ले"),
        ("tyallai", "त्यल्लाई"),
        ("jalle", "जल्ले"),
        ("jallai", "जल्लाई"),
        ("kallai", "कल्लाई"),
    ]);
    // A word built on a root keeps the root's letters: पूर्व, विश्वास, विदेश, वर्ष.
    first(&[
        ("purbeli", "पूर्वेली"),
        ("purbeliharu", "पूर्वेलीहरू"),
        ("biswasilo", "विश्वासिलो"),
        ("bishwasilo", "विश्वासिलो"),
        ("bideshinu", "विदेशिनु"),
        ("bidesieko", "विदेशिएको"),
        ("ekbarse", "एकवर्षे"),
        ("duibarse", "दुईवर्षे"),
    ]);
    for (typed, kept) in [("gori", "गरी"), ("sete", "सेट"), ("samdhi", "समाधि"), ("chhi", "छिः")] {
        assert!(core::candidates(typed).iter().any(|c| c == kept), "{typed} keeps {kept}");
    }
    // The longer spellings of the words that used to come first still reach them.
    first(&[("samadhi", "समाधि"), ("achamma", "अचम्म"), ("jaane", "जाने")]);
    let text = |s: &str| core::render(s, 2, &Default::default()).text;
    assert_eq!(text("tini ghar gayo"), "तिनी घर गयो");
    assert_eq!(text("gori keti"), "गोरी केटी");
    assert_eq!(text("gari"), "गरी");
    assert_eq!(text("set"), "सेट");
    assert_eq!(text("samdhi samdhini"), "सम्धी सम्धिनी");
}

#[test]
fn conjuncts_typed_with_dd_and_nj() {
    // श्रद्धाञ्जली typed with a dropped a after shr-, dd for द्ध and nj for ञ्ज.
    first(&[
        ("shrddanjali", "श्रद्धाञ्जली"),
        ("shraddanjali", "श्रद्धाञ्जली"),
        ("shrddhanjali", "श्रद्धाञ्जली"),
        ("shraddhanjali", "श्रद्धाञ्जली"),
        ("shradhanjali", "श्रद्धाञ्जली"),
        ("shrddanjaliko", "श्रद्धाञ्जलीको"),
        ("shradda", "श्रद्धा"),
        ("shrddha", "श्रद्धा"),
        ("shraddalu", "श्रद्धालु"),
        ("shrddhalu", "श्रद्धालु"),
        ("shraddako", "श्रद्धाको"),
        ("yudda", "युद्ध"),
        ("yuddha", "युद्ध"),
        ("yudha", "युद्ध"),
        ("sidda", "सिद्ध"),
        ("siddha", "सिद्ध"),
        ("siddanta", "सिद्धान्त"),
        ("siddama", "सिद्धमा"),
        ("shudda", "शुद्ध"),
        ("shuddha", "शुद्ध"),
        ("shudha", "शुद्ध"),
        ("budda", "बुद्ध"),
        ("vridda", "वृद्ध"),
        ("vriddha", "वृद्ध"),
        ("virudda", "विरुद्ध"),
        ("paddati", "पद्धति"),
        ("uddar", "उद्धार"),
        ("yodda", "योद्धा"),
        ("sanjal", "सञ्जाल"),
        ("sanjaya", "सञ्जय"),
        ("vyanjan", "व्यञ्जन"),
        ("byanjan", "व्यञ्जन"),
        ("anjali", "अञ्जली"),
        ("manoranjan", "मनोरञ्जन"),
        ("nikunja", "निकुञ्ज"),
    ]);
    // Literal द्द, न्ज and ध words keep their own first choice.
    first(&[
        ("mudda", "मुद्दा"),
        ("gadda", "गद्दा"),
        ("gaddi", "गद्दी"),
        ("maddat", "मद्दत"),
        ("uddeshya", "उद्देश्य"),
        ("radda", "रद्द"),
        ("injin", "इन्जिन"),
        ("budha", "बुढा"),
        ("sidha", "सिधा"),
        ("shradha", "श्राद्ध"),
        ("raiganj", "रायगञ्ज"),
        ("manjula", "मञ्जुला"),
        ("niranjana", "निरञ्जना"),
    ]);
    assert!(core::candidates("vyanjan").iter().any(|c| c == "व्यंजन"));
    assert!(core::candidates("shraddako").iter().any(|c| c == "श्राद्धको"));
    // buddha is also an English word, so it stays first in Nepali + EN; All Nepali writes बुद्ध.
    assert!(core::candidates("buddha").iter().any(|c| c == "बुद्ध"));
    let all = |typed: &str| core::Session { roman: typed.into(), mode: 2, ..Default::default() }.candidates();
    assert_eq!(all("buddha")[0], "बुद्ध");
    assert_eq!(all("shrddanjali")[0], "श्रद्धाञ्जली");
    // English names keep their usual Nepali spelling in All Nepali.
    assert_eq!(all("budd")[0], "बड");
    assert_eq!(all("judd")[0], "जड");
}

#[test]
fn bacha_and_bachha_are_bachcha() {
    // बच्चा typed without the doubled ch: bacha had given वाचा, bachha had given बछ,
    // and बच्चा was not offered. bachcha and baccha already gave बच्चा.
    first(&[
        ("bacha", "बच्चा"),
        ("Bacha", "बच्चा"),
        ("bachaa", "बच्चा"),
        ("bachha", "बच्चा"),
        ("bachako", "बच्चाको"),
        ("bachhako", "बच्चाको"),
        ("bachalai", "बच्चालाई"),
        ("bachhalai", "बच्चालाई"),
        ("bachama", "बच्चामा"),
        ("bachhama", "बच्चामा"),
        ("bachale", "बच्चाले"),
        ("bachhale", "बच्चाले"),
        ("bachaharu", "बच्चाहरू"),
        ("bachhaharu", "बच्चाहरू"),
        ("bachaharulai", "बच्चाहरूलाई"),
        ("balbacha", "बालबच्चा"),
        ("balbachha", "बालबच्चा"),
        ("bachcha", "बच्चा"),
        ("baccha", "बच्चा"),
        ("bachchalai", "बच्चालाई"),
    ]);
    for (typed, kept) in [
        ("bacha", "बचा"),
        ("bacha", "वाचा"),
        ("bachha", "बाछा"),
        ("bachako", "वाचाको"),
        ("bachako", "बचाको"),
        ("vacha", "वाचा"),
        ("bachaka", "वाचक"),
        ("bachau", "बचाउ"),
        ("bachan", "वचन"),
        ("baacha", "वाचा"),
    ] {
        assert!(core::candidates(typed).iter().any(|c| c == kept), "{typed} keeps {kept}");
    }
    let mixed = |roman: &str| core::Session { roman: roman.into(), mode: 0, ..Default::default() }.candidates();
    assert_eq!(mixed("bacha")[0], "बच्चा");
    assert_eq!(mixed("Bacha")[0], "बच्चा");
    assert_eq!(mixed("vacha")[0], "वाचा");
    assert_eq!(core::candidates("bachaka")[0], "वाचक");
    assert_eq!(core::render("mero bacha", 0, &Default::default()).text, "मेरो बच्चा");
    assert_eq!(core::render("bachha ladyo", 0, &Default::default()).text, "बच्चा लड्यो");
}

#[test]
fn a_doubled_consonant_typed_once() {
    // Chat writes a doubled consonant once: ulekh is उल्लेख, khuta is खुट्टा.
    // The same word stays first when the short reading is itself common.
    first(&[
        ("ulekh", "उल्लेख"),
        ("khuta", "खुट्टा"),
        ("pachhilo", "पछिल्लो"),
        ("mathilo", "माथिल्लो"),
        ("madat", "मद्दत"),
        ("kacha", "कच्चा"),
        ("kachha", "कच्चा"),
        ("salah", "सल्लाह"),
        ("dili", "दिल्ली"),
    ]);
    let sacha = core::Session { roman: "sacha".into(), mode: 0, ..Default::default() }.candidates();
    assert!(sacha.iter().any(|c| c == "सच्चा"), "sacha offers सच्चा: {sacha:?}");
    assert!(sacha.iter().any(|c| c == "sacha"), "sacha keeps its Roman letters: {sacha:?}");
    assert_eq!(core::Session { roman: "sacha".into(), mode: 2, ..Default::default() }.candidates()[0], "सच्चा");
    for (typed, kept) in [
        ("kacha", "काँच"),
        ("sacha", "सच"),
        ("salah", "सलह"),
        ("madat", "मदत"),
        ("paka", "पाक"),
        ("pata", "पात"),
        ("kaka", "काका"),
        ("utar", "उतार"),
        ("jila", "जिला"),
        ("bhan", "भन"),
        ("chine", "चिने"),
        ("tane", "ताने"),
        ("utari", "उतरी"),
        ("malako", "मलको"),
        ("satako", "सातको"),
        ("pakka", "पक्का"),
        ("patta", "पत्ता"),
        ("gadda", "गद्दा"),
        ("mitho", "मिठो"),
        ("chhata", "छाता"),
    ] {
        assert!(core::candidates(typed).iter().any(|c| c == kept), "{typed} keeps {kept}");
    }
    assert_eq!(core::candidates("paka")[0], "पाक");
    assert_eq!(core::candidates("pata")[0], "पात");
    assert_eq!(core::candidates("kaka")[0], "काका");
    assert_eq!(core::candidates("utar")[0], "उतार");
    assert_eq!(core::candidates("pakka")[0], "पक्का");
    assert_eq!(core::candidates("bhan")[0], "भन");
    assert_eq!(core::candidates("chine")[0], "चिने");
    assert_eq!(core::candidates("tane")[0], "ताने");
    assert_eq!(core::candidates("malako")[0], "मलको");
}

#[test]
fn chat_rahechha_and_run_together_kati() {
    // Chat writes रहेछ as rachha, often joined to the word before it: katirachha is कति रहेछ.
    // The chat spelling राछ stays first, as गरिराछ does, and रहेछ is offered next.
    first(&[
        ("katirachha", "कतिराछ"),
        ("rachha", "राछ"),
        ("rachhan", "राछन्"),
        ("rachhau", "राछौ"),
        ("kastorachha", "कस्तोराछ"),
        ("ramrorachha", "राम्रोराछ"),
        ("thikrachha", "ठीकराछ"),
        ("horachha", "होराछ"),
        ("bhayekorachha", "भएकोराछ"),
        ("testorachha", "त्यस्तोराछ"),
        ("yestorachha", "यस्तोराछ"),
        ("katiraichha", "कतिरैछ"),
        ("katiraicha", "कतिरैछ"),
        ("katirahecha", "कतिरहेछ"),
        ("katirahechha", "कतिरहेछ"),
        ("katirahechhan", "कतिरहेछन्"),
        ("garirachha", "गरिराछ"),
        ("bhairachha", "भइराछ"),
        ("aairachha", "आइराछ"),
        ("padhirachha", "पढिराछ"),
        ("sutirachha", "सुतिराछ"),
        ("raichha", "रैछ"),
        ("rahechha", "रहेछ"),
        ("racha", "रचा"),
    ]);
    for (typed, offered) in [
        ("katirachha", "कतिरहेछ"),
        ("rachha", "रहेछ"),
        ("kastorachha", "कस्तोरहेछ"),
        ("ramrorachha", "राम्रोरहेछ"),
        ("thikrachha", "ठीकरहेछ"),
        ("garirachha", "गरिरहेछ"),
        ("bhairachha", "भइरहेछ"),
        ("katiraichha", "कतिरहेछ"),
        ("raichha", "रहेछ"),
        ("racha", "रहेछ"),
    ] {
        assert!(core::candidates(typed).iter().any(|c| c == offered), "{typed} offers {offered}");
    }
    assert!(core::candidates("rachha").iter().any(|c| c == "रक्षा"));
    assert!(core::candidates("katirachha").iter().any(|c| c == "katirachha"));
    // कति stays first, and the काटि / कटी readings of the same letters stay reachable.
    for (typed, offered) in [
        ("kati", "काटि"),
        ("kati", "कटी"),
        ("kati", "काटी"),
        ("katirachha", "काटिराछ"),
        ("katirachha", "काटिरहेछ"),
        ("katirachha", "कटीराछ"),
        ("katirachha", "कटिरहेछ"),
        ("katirahechha", "काटिरहेछ"),
        ("katirahechha", "कटीरहेछ"),
        ("katiraichha", "काटिरैछ"),
        ("katima", "काटिमा"),
        ("katima", "काटीमा"),
        ("katiyo", "काटियो"),
        ("katidiyo", "काटिदियो"),
        ("matirachha", "माटीराछ"),
        ("patirachha", "पाटीराछ"),
    ] {
        let all = core::candidates(typed);
        assert!(all.iter().any(|c| c == offered), "{typed} offers {offered}: {all:?}");
    }
    assert_eq!(core::candidates("kati")[0], "कति");
    assert_eq!(core::candidates("katiyo")[0], "काटियो");
    assert_eq!(core::candidates("katima")[0], "कतिमा");
    let mixed = |s: &str| core::render(s, 0, &Default::default()).text;
    assert_eq!(mixed("kati rachha"), "कति राछ");
    assert_eq!(mixed("kasto rachha"), "कस्तो राछ");
    assert_eq!(mixed("ramro rachha"), "राम्रो राछ");
    assert_eq!(mixed("thik rachha"), "ठीक राछ");
    assert_eq!(mixed("yo kati rachha"), "यो कति राछ");
    assert_eq!(mixed("kati rahechha"), "कति रहेछ");
    assert_eq!(mixed("kati raichha"), "कति रैछ");
    // Spellings that only share letters stay as they were.
    first(&[
        ("raksha", "रक्षा"),
        ("rakchha", "रक्षा"),
        ("raxa", "रक्षा"),
        ("rachana", "रचना"),
        ("parcha", "पर्छ"),
        ("garchha", "गर्छ"),
        ("pracha", "प्रचा"),
        ("katira", "कातिर"),
        ("katir", "कतिर"),
        ("suti", "सुती"),
        ("garaxa", "गरछ"),
        ("baraxa", "बरछ"),
        ("garxa", "गर्छ"),
        ("mancheraxa", "मान्छेराछ"),
    ]);
}

#[test]
fn english_loanwords_offer_the_usual_nepali_spelling() {
    // Public X report: ideology typed straight through should offer आइडियोलोजी.
    // CMUdict had written -ology as आलजी (आइडिआलजी, बाइआलजी). Nepali writes ओलोजी.
    let mixed = |w: &str| core::Session { roman: w.into(), mode: 0, ..Default::default() }.candidates();
    let all = |w: &str| core::Session { roman: w.into(), mode: 2, ..Default::default() }.candidates();
    for (typed, nepali) in [
        ("ideology", "आइडियोलोजी"),
        ("technology", "टेक्नोलोजी"),
        ("biology", "बायोलोजी"),
        ("psychology", "साइकोलोजी"),
        ("sociology", "सोसियोलोजी"),
        ("geology", "जियोलोजी"),
        ("ecology", "इकोलोजी"),
        ("ideological", "आइडियोलोजिकल"),
        ("biological", "बायोलोजिकल"),
        ("university", "युनिभर्सिटी"),
        ("government", "गभर्नमेन्ट"),
        ("education", "एजुकेशन"),
        ("information", "इन्फर्मेसन"),
        ("application", "एप्लिकेसन"),
        ("situation", "सिचुएशन"),
        ("election", "इलेक्शन"),
        ("democracy", "डेमोक्रेसी"),
        ("computer", "कम्प्युटर"),
        ("mobile", "मोबाइल"),
        ("internet", "इन्टरनेट"),
        ("office", "अफिस"),
        ("doctor", "डाक्टर"),
        ("hospital", "हस्पिटल"),
        ("facebook", "फेसबुक"),
        ("youtube", "युट्युब"),
        ("president", "प्रेसिडेन्ट"),
        ("minister", "मिनिस्टर"),
        ("company", "कम्पनी"),
        ("system", "सिस्टम"),
        ("program", "प्रोग्राम"),
    ] {
        let mixed_choices = mixed(typed);
        assert_eq!(mixed_choices[0], typed, "{typed} stays English in Nepali + EN: {mixed_choices:?}");
        assert!(mixed_choices.iter().any(|c| c == nepali), "{typed} offers {nepali} in Nepali + EN: {mixed_choices:?}");
        let all_choices = all(typed);
        assert_eq!(all_choices[0], nepali, "{typed} in All Nepali: {all_choices:?}");
        assert!(all_choices.iter().any(|c| c == typed), "{typed} keeps its Roman letters: {all_choices:?}");
    }
    // Station already offered both स्टेशन and स्टेसन; leave that ranking as it was.
    assert_eq!(mixed("station")[0], "station");
    assert!(all("station").iter().any(|c| c == "स्टेसन"));
    assert!(all("station").iter().any(|c| c == "स्टेशन"));
    // Native Nepali words typed in Roman keep their current first choice.
    first(&[
        ("ma", "म"),
        ("namaste", "नमस्ते"),
        ("sarkar", "सरकार"),
        ("aspatal", "अस्पताल"),
        ("vidyalaya", "विद्यालय"),
        ("karyalaya", "कार्यालय"),
        ("chhu", "छु"),
        ("garchu", "गर्छु"),
        ("nepal", "नेपाल"),
        ("kathmandu", "काठमाडौं"),
        ("bhai", "भाइ"),
        ("dai", "दाइ"),
        ("lai", "लाई"),
        ("malai", "मलाई"),
        ("tapai", "तपाईं"),
        ("hospital", "हस्पिटल"),
    ]);
    assert_eq!(mixed("mail")[0], "mail");
    assert_eq!(core::render("ma office janchu", 0, &Default::default()).text, "म office जान्छु");
    assert_eq!(core::render("ma office janchu", 2, &Default::default()).text, "म अफिस जान्छु");
}

#[test]
fn eak_as_ek_with_an_extra_a() {
    // Reported: eak gave इक, wanted एक. Chat writes ए as ea, as eauta already does for एउटा.
    // इक stays a choice. English ea and एअर are left alone.
    first(&[
        ("eak", "एक"),
        ("eakko", "एकको"),
        ("eakka", "एकका"),
        ("eakki", "एक्की"),
        ("eakma", "एकमा"),
        ("eaklai", "एक्लै"),
        ("eakbata", "एकबाट"),
        ("eaksanga", "एकसँग"),
        ("eakdam", "एकदम"),
        ("eakdamai", "एकदमै"),
        ("eakai", "एकै"),
        ("eaklo", "एक्लो"),
        ("eakta", "एकता"),
        ("eakdin", "एकदिन"),
        ("eakjana", "एकजना"),
        ("eakpatak", "एकपटक"),
        ("eakchhin", "एकछिन"),
        ("eakharu", "एकहरू"),
        ("eaksanga", "एकसँग"),
        ("eauti", "एउटी"),
        ("eautai", "एउटै"),
        ("eauta", "एउटा"),
        ("ek", "एक"),
        ("euta", "एउटा"),
    ]);
    let eak = core::candidates("eak");
    assert!(eak.iter().any(|c| c == "इक"), "eak keeps इक: {eak:?}");
    assert!(core::candidates("eaklai").iter().any(|c| c == "एकलाई"), "eaklai offers एकलाई");
    // eakle is in the English list, so the letters stay first; एकले is the Nepali choice.
    assert!(core::candidates("eakle").iter().any(|c| c == "एकले"));
    // Spellings that only share ea stay as they were.
    first(&[
        ("eai", "एआई"),
        ("ik", "इक"),
        ("gaera", "गएर"),
        ("khaera", "खाएर"),
        ("bhaeko", "भएको"),
    ]);
    assert_eq!(core::candidates("eke")[0], "eke");
    assert_eq!(core::candidates("eake")[0], "एअके");
    let session = |roman: &str, mode| core::Session { roman: roman.into(), mode, ..Default::default() }.candidates();
    assert_eq!(session("eak", 2)[0], "एक");
    assert_eq!(session("eak", 0)[0], "एक");
    assert_eq!(session("eakka", 2)[0], "एकका");
    assert_eq!(session("eakka", 0)[0], "एकका");
    assert_eq!(session("eakle", 2)[0], "एकले");
    assert_eq!(session("eakle", 0)[0], "eakle");
    assert_eq!(session("each", 2)[0], "इच");
    assert_eq!(session("easy", 2)[0], "इजी");
    assert_eq!(session("east", 2)[0], "इस्ट");
    assert_eq!(session("eagle", 2)[0], "इगल");
    assert_eq!(session("ear", 2)[0], "एअर");
    assert_eq!(session("kea", 2)[0], "की");
    assert_eq!(session("tea", 2)[0], "टी");
    assert_eq!(session("each", 0)[0], "each");
    assert_eq!(session("easy", 0)[0], "easy");
    assert_eq!(core::render("eak din", 2, &Default::default()).text, "एक दिन");
}

#[test]
fn chat_x_between_vowels_is_chha() {
    // Chat writes छ as x even between vowels: raixa is रैछ, as raichha already is.
    // The same letters with chh already give the छ form; x should follow that reading.
    first(&[
        ("raixa", "रैछ"),
        ("raixan", "रैछन्"),
        ("raixau", "रैछौ"),
        ("raixu", "रैछु"),
        ("raixaina", "रैछैन"),
        ("garexa", "गरेछ"),
        ("garexu", "गरेछु"),
        ("garexan", "गरेछन्"),
        ("garexau", "गरेछौ"),
        ("bhayexa", "भएछ"),
        ("bhayexan", "भयेछन्"),
        ("aaixa", "आइछ"),
        ("khaixa", "खाइछ"),
        ("khaixan", "खाइछन्"),
        ("bhanexa", "भनेछ"),
        ("sunexa", "सुनेछ"),
        ("liexa", "लिएछ"),
        ("piexa", "पिएछ"),
        ("lekhexa", "लेखेछ"),
        ("padhexa", "पढेछ"),
        ("sutexa", "सुतेछ"),
        ("jaaixa", "जाइछ"),
        ("kataixa", "कतैछ"),
        ("katiraixa", "कतिरैछ"),
        ("bhairaixa", "भाइरैछ"),
        ("gayexa", "गयेछ"),
        ("aayexa", "आएछ"),
    ]);
    assert_eq!(core::candidates("raixa")[1], "रहेछ");
    assert!(core::candidates("raixa").iter().any(|c| c == "रेक्सा"));
    let mixed = |s: &str| core::render(s, 0, &Default::default()).text;
    assert_eq!(mixed("hijo raixa"), "हिजो रैछ");
    assert_eq!(mixed("tyo garexa"), "त्यो गरेछ");
    assert_eq!(mixed("maile khaixa"), "मैले खाइछ");
    assert_eq!(mixed("kati raixa"), "कति रैछ");
    // क्ष, क्स loanwords and English stay as they were.
    first(&[
        ("raxa", "रक्षा"),
        ("diexa", "दीक्षा"),
        ("ixa", "इच्छा"),
        ("nexa", "नक्सा"),
        ("rexa", "रेक्सा"),
        ("vixa", "भिक्षा"),
        ("moxa", "मोक्ष"),
        ("garxa", "गर्छ"),
        ("jadaixa", "जाँदैछ"),
        ("aauxa", "आउँछ"),
        ("lenexa", "lenexa"),
    ]);
    let mixed_first = |w: &str| core::Session { roman: w.into(), mode: 0, ..Default::default() }.candidates()[0].clone();
    assert_eq!(mixed_first("taxi"), "taxi");
    assert_eq!(mixed_first("extra"), "extra");
    assert_eq!(mixed_first("alexa"), "alexa");
    assert_eq!(mixed_first("lenexa"), "lenexa");
    assert_eq!(mixed("taxi aayo"), "taxi आयो");
}

#[test]
fn jatha_keeps_the_typed_a() {
    // जथा, the stem of जथाभावी. जेठ had gone first from a typed a read as ए.
    first(&[
        ("jatha", "जथा"),
        ("Jatha", "जथा"),
        ("jathako", "जथाको"),
        ("jathama", "जथामा"),
        ("jathale", "जथाले"),
        ("jathalai", "जथालाई"),
        ("jathaharu", "जथाहरू"),
        ("jathabhabi", "जथाभावी"),
        ("jathabhawi", "जथाभावी"),
        ("jathatatha", "जथातथा"),
    ]);
    let all = core::candidates("jatha");
    assert!(all.iter().any(|c| c == "जेठ"), "jatha keeps जेठ: {all:?}");
    assert!(all.iter().any(|c| c == "जेठा"), "jatha keeps जेठा: {all:?}");
    let mixed = |roman: &str| core::Session { roman: roman.into(), mode: 0, ..Default::default() }.candidates();
    assert_eq!(mixed("Jatha")[0], "जथा");
    assert_eq!(core::render("Jatha", 0, &Default::default()).text, "जथा");
    // Spellings that type e still give the जेठ family, and jattha stays जत्था.
    first(&[
        ("jetha", "जेठ"),
        ("jeth", "जेठ"),
        ("jetho", "जेठो"),
        ("jethi", "जेठी"),
        ("jattha", "जत्था"),
        ("gardatha", "गर्दथे"),
        ("gatha", "गाथा"),
        ("latha", "लथा"),
        ("hatha", "हथा"),
    ]);
    // katha is an English word in the letter-only list; Nepali + EN still writes कथा.
    assert!(core::candidates("katha").iter().any(|c| c == "कथा"));
    assert_eq!(mixed("katha")[0], "कथा");
}

#[test]
fn khai_and_other_final_ai_as_ai_vowel() {
    // Public X report: khai is खै, not खाई. The same final ai is the ै vowel on other
    // everyday words that had gone to ाई or ाइ. The old first choice stays a later one.
    first(&[
        ("khai", "खै"),
        ("Khai", "खै"),
        ("sarai", "साह्रै"),
        ("saarai", "साह्रै"),
        ("thaila", "थैला"),
        ("thailaa", "थैला"),
        ("chutai", "छुट्टै"),
        ("chhutai", "छुट्टै"),
        ("xutai", "छुट्टै"),
        ("barsai", "वर्षै"),
        ("barshai", "वर्षै"),
        ("kahilai", "कहिल्यै"),
        ("kailai", "कहिल्यै"),
        ("ahilai", "अहिल्यै"),
        ("jahilai", "जहिल्यै"),
        ("pahilai", "पहिल्यै"),
        ("tannai", "टन्नै"),
        ("thadai", "ठाडै"),
        ("dubaima", "दुबईमा"),
        ("nepalai", "नेपालै"),
        ("tyatibelai", "त्यतिबेलै"),
        ("akalamai", "अकालमै"),
        ("baklai", "बाक्लै"),
        ("satabtai", "सातवटै"),
        ("charabtai", "चारवटै"),
        ("panchabtai", "पाँचवटै"),
        ("duibtai", "दुईवटै"),
    ]);
    assert!(core::candidates("khai").iter().any(|c| c == "खाई"));
    assert!(core::candidates("khai").iter().any(|c| c == "खाइ"));
    assert!(core::candidates("sarai").iter().any(|c| c == "सराई"));
    for (typed, later) in [
        ("sarai", "सारै"),
        ("chutai", "छुटै"),
        ("chutai", "चुटाइ"),
        ("chhutai", "छुटै"),
        ("kahilai", "कहिलै"),
        ("kahilai", "कहिले"),
        ("ahilai", "अहिले"),
        ("pahilai", "पहिलै"),
        ("garnai", "गर्ने"),
    ] {
        assert!(core::candidates(typed).iter().any(|c| c == later), "{typed} keeps {later}");
    }
    // Declined खाई and सराई stay first: khaiko is खाईको, saraiko is सराईको.
    first(&[
        ("khaiko", "खाईको"),
        ("khaima", "खाईमा"),
        ("khaile", "खाईले"),
        ("khailai", "खाईलाई"),
        ("saraiko", "सराईको"),
        ("saraima", "सराईमा"),
        ("sarailai", "सराईलाई"),
    ]);
    // Words that already used ाई or ाइ, or already used ै, stay as they were.
    first(&[
        ("bhai", "भाइ"),
        ("dai", "दाइ"),
        ("lai", "लाई"),
        ("malai", "मलाई"),
        ("tapai", "तपाईं"),
        ("gai", "गाई"),
        ("aai", "आइ"),
        ("khaai", "खाई"),
        ("khayi", "खाई"),
        ("nakhai", "नखाई"),
        ("khaina", "खाइनँ"),
        ("kamai", "कमाइ"),
        ("banai", "बनाई"),
        ("padhai", "पढाइ"),
        ("garai", "गराई"),
        ("pakai", "पकाई"),
        ("nai", "नै"),
        ("hai", "है"),
        ("chai", "चाहिँ"),
        ("chahi", "चाहिँ"),
        ("sabai", "सबै"),
        ("kaile", "कहिले"),
        ("pailo", "पहिलो"),
        ("baisakh", "बैशाख"),
        ("paisa", "पैसा"),
        ("gaina", "गइनँ"),
        ("khairo", "खैरो"),
        ("kasai", "कसै"),
        ("katai", "कतै"),
        ("dherai", "धेरै"),
        ("jaidai", "जैदै"),
    ]);
    assert!(core::candidates("aai").iter().any(|c| c == "आई"));
    // kai, mai and pai are also English, so the letters stay first in the bare candidate
    // list; All Nepali still gives the Nepali word.
    let mixed = |w: &str| core::Session { roman: w.into(), mode: 0, ..Default::default() }.candidates()[0].clone();
    let all = |w: &str| core::Session { roman: w.into(), mode: 2, ..Default::default() }.candidates()[0].clone();
    assert_eq!(all("kai"), "कै");
    assert_eq!(all("mai"), "मै");
    assert_eq!(all("pai"), "पाई");
    assert_eq!(all("dubai"), "दुबै");
    assert_eq!(mixed("dubai"), "दुबै");
    assert_eq!(mixed("khai"), "खै");
    assert_eq!(mixed("mail"), "mail");
    assert_eq!(all("khai"), "खै");
    assert_eq!(all("mail"), "मेल");
}

#[test]
fn khai_before_a_finished_meal_is_khaai() {
    // khai sakyo and khana khai halyo are खाई (having eaten); खै is the question or "who knows".
    for mode in [0, 2] {
        let text = |s: &str| core::render(s, mode, &Default::default()).text;
        for (typed, written) in [
            ("khana khai sakyo", "खाना खाई सक्यो"),
            ("khai sakyo", "खाई सक्यो"),
            ("khai halyo", "खाई हाल्यो"),
            ("khai sakeko", "खाई सकेको"),
            ("khai sakepachhi", "खाई सकेपछि"),
            ("khai sakiyo", "खाई सकियो"),
            ("khai haleko", "खाई हालेको"),
            ("khai raheko", "खाई रहेको"),
            ("bhat khai sakchu", "भात खाई सक्छु"),
            ("maile khana khai sake", "मैले खाना खाई सकेँ"),
            ("khai", "खै"),
            ("khai kaha", "खै कहाँ"),
            ("khai ta", "खै त"),
            ("khai sakchu", "खै सक्छु"),
            ("khai malai thaha chaina", "खै मलाई थाहा छैन"),
            ("mero kalam khai", "मेरो कलम खै"),
        ] {
            assert_eq!(text(typed), written, "{typed} in mode {mode}");
        }
        // A keyboard has only the words before: a meal decides it, and खाई stays a choice.
        let typed = |context: &[&str]| {
            core::Session { roman: "khai".into(), context: context.iter().map(|w| w.to_string()).collect(), mode, ..Default::default() }.candidates()
        };
        assert_eq!(typed(&["khana"])[0], "खाई");
        assert_eq!(typed(&["bhat"])[0], "खाई");
        assert_eq!(typed(&["kalam"])[0], "खै");
        assert!(typed(&[]).iter().any(|c| c == "खाई"));
    }
}

#[test]
fn final_ai_across_everyday_words() {
    // Found by typing every Nepali Wikipedia word in ै, ाइ, ाई or ्यै in its usual spellings.
    first(&[
        // -belai words and the वटै numbers, with b, v or w.
        ("yatibelai", "यतिबेलै"),
        ("katibelai", "कतिबेलै"),
        ("jatibelai", "जतिबेलै"),
        ("tinbtai", "तीनवटै"),
        ("charvatai", "चारवटै"),
        ("charawatai", "चारवटै"),
        ("satabatai", "सातवटै"),
        ("chhawatai", "छवटै"),
        ("aathwatai", "आठवटै"),
        ("athwatai", "आठवटै"),
        ("daswatai", "दसवटै"),
        ("tinwatai", "तीनवटै"),
        // Emphatic words.
        ("sangei", "सँगै"),
        ("testei", "त्यस्तै"),
        ("kehai", "केही"),
        ("tyahai", "त्यही"),
        ("adhurai", "अधुरै"),
        ("barabarai", "बराबरै"),
        ("gahrai", "गाह्रै"),
        ("hindai", "हिँड्दै"),
        ("spastai", "स्पष्टै"),
        ("paidalai", "पैदलै"),
        ("chhetramai", "क्षेत्रमै"),
        ("jillamai", "जिल्लामै"),
        ("ekchinmai", "एकछिनमै"),
        ("ekdamai", "एकदमै"),
        ("tyattikai", "त्यत्तिकै"),
        ("kehi", "केही"),
        ("tyahi", "त्यही"),
        ("sabaiko", "सबैको"),
        ("kasaile", "कसैले"),
        // Nouns and verbs in ाइ or ाई.
        ("sinchai", "सिँचाइ"),
        ("dhilai", "ढिलाइ"),
        ("sarasafai", "सरसफाइ"),
        ("aguwai", "अगुवाइ"),
        ("sathibhai", "साथीभाइ"),
        ("khelai", "खेलाई"),
        ("khuwai", "खुवाई"),
        ("chorai", "चोराई"),
        ("lekhai", "लेखाइ"),
        ("lekhaiko", "लेखाइको"),
        ("timilai", "तिमीलाई"),
        ("bhaiko", "भाइको"),
        ("jai", "जय"),
        // A typed nai is the emphatic नै; ne is still ने.
        ("garnai", "गर्नै"),
        ("hunai", "हुनै"),
        ("parnai", "पर्नै"),
        ("garne", "गर्ने"),
        ("hune", "हुने"),
        ("kinabhanai", "किनभने"),
    ]);
}

#[test]
fn lado_and_other_retroflex_do_words() {
    // lado is लाडो, not the dental reading लादो. The same typed d for ड on other
    // everyday -do words whose first choice had been a dental form or not a word.
    first(&[
        ("lado", "लाडो"),
        ("Lado", "लाडो"),
        ("ladoko", "लाडोको"),
        ("ladoka", "लाडोका"),
        ("ladoki", "लाडोकी"),
        ("ladoma", "लाडोमा"),
        ("ladole", "लाडोले"),
        ("ladolai", "लाडोलाई"),
        ("ladobata", "लाडोबाट"),
        ("ladosanga", "लाडोसँग"),
        ("ladoharu", "लाडोहरू"),
        ("ladoharuko", "लाडोहरूको"),
        ("ladoharule", "लाडोहरूले"),
        ("phando", "फाँडो"),
        ("phaando", "फाँडो"),
        ("phado", "फाँडो"),
        ("phandoko", "फाँडोको"),
        ("phandoma", "फाँडोमा"),
        ("khado", "खाँडो"),
        ("khaado", "खाँडो"),
        ("khadoko", "खाँडोको"),
        ("khadoma", "खाँडोमा"),
        ("khadole", "खाँडोले"),
        ("ghaado", "घाँडो"),
        ("ghaadoma", "घाँडोमा"),
        ("paado", "पाडो"),
        ("paadoko", "पाडोको"),
        ("ladoo", "लड्डु"),
    ]);
    let lado = core::candidates("lado");
    assert!(lado.iter().any(|c| c == "लादो"), "lado keeps लादो: {lado:?}");
    let laado = core::candidates("laado");
    assert_eq!(laado[0], "लेदो", "laado stays लेदो: {laado:?}");
    assert!(laado.iter().any(|c| c == "लाडो"), "laado offers लाडो: {laado:?}");
    // Words that already had the right retroflex or dental spelling stay first.
    first(&[
        ("jado", "जाडो"),
        ("chado", "चाँडो"),
        ("bado", "बडो"),
        ("thado", "ठाडो"),
        ("khando", "खाँडो"),
        ("ghando", "घाँडो"),
        ("pado", "पद"),
        ("nadi", "नदी"),
        ("laddu", "लड्डु"),
        ("bhando", "भाँडो"),
        ("gadi", "गाडी"),
    ]);
    // kodo and ledo can stay in Roman letters when typed alone; Nepali + EN still
    // writes कोदो and लेदो.
    let mixed = |w: &str| core::Session { roman: w.into(), mode: 0, ..Default::default() }.candidates()[0].clone();
    assert_eq!(mixed("kodo"), "कोदो");
    assert_eq!(mixed("ledo"), "लेदो");
    assert_eq!(mixed("lado"), "लाडो");
    assert_eq!(core::Session { roman: "lado".into(), mode: 2, ..Default::default() }.candidates()[0], "लाडो");
}
