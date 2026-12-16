//! Verbs that agree with their subject, the chandrabindu typists leave out, and ञ before palatals.
//! Examples here are illustrations of the rules, not taken from evaluation/realtext or Nepalipi.
use neptype_engine::core;

fn word(source: &str, index: usize) -> String {
    core::context(source, 0)[index].preferred.clone()
}

#[test]
fn first_person_singular_past_takes_chandrabindu() {
    assert_eq!(word("maile bhat pakaye", 2), "पकाएँ");
    assert_eq!(word("maile chitthi lekhe", 2), "लेखेँ");
    assert_eq!(word("ma ghar gaye", 2), "गएँ");
    // ले is the ergative ending, not a verb.
    assert_eq!(word("maile", 0), "मैले");
}

#[test]
fn first_person_plural_takes_chandrabindu() {
    assert_eq!(word("hami ghar jaanchhau", 2), "जान्छौँ");
    assert_eq!(word("hamile kaam sakyau", 2), "सक्यौँ");
    assert_eq!(word("hami sathi hau", 2), "हौँ");
    // नौ (nine) is a number, not a verb.
    assert_eq!(word("hami nau jana", 1), "नौ");
}

#[test]
fn second_and_third_person_do_not() {
    assert_eq!(word("timi kaha gayau", 2), "गयौ");
    assert_eq!(word("uniharu ghar gaye", 2), "गए");
}

#[test]
fn a_subject_does_not_reach_past_a_clause_word() {
    assert_eq!(word("uniharu bajar gaye ra ma pani gaye", 2), "गए");
    assert_eq!(word("uniharu bajar gaye ra ma pani gaye", 6), "गएँ");
    // "bhane" also means "if": it never changes for the subject.
    assert_eq!(word("maile pathaeko chithi aayena bhane", 4), "भने");
    // After a finished clause, someone else with ले is the subject.
    assert_eq!(word("ma ghar aaye ani aama le khana pakaye", 7), "पकाए");
    assert_eq!(word("uniharu kaam gare ra ma pani gare", 6), "गरेँ");
    // A noun with ले that is not the subject ("with the help of") leaves हामी in place.
    assert_eq!(word("hami ghar ma basyau ra chitrako madatle prashna samadhan garyau", 9), "गर्\u{200d}यौँ");
    // A name before ra is not a verb: "Sen and I" is हामी.
    assert_eq!(word("ramesh sen ra ma ghar gayau", 5), "गयौँ");
    assert_eq!(word("hami ghar gayau tara timi ko hau", 6), "हौ");
    // मा after a noun is not the subject म.
    assert_eq!(word("hami ghar ma basyau", 3), "बस्यौँ");
}

#[test]
fn untyped_chandrabindu_where_nepali_writes_it() {
    // A vowel stem before -दै and -दा.
    assert_eq!(core::candidates("banaudai")[0], "बनाउँदै");
    assert_eq!(core::candidates("aaudaina")[0], "आउँदैन");
    // A spelling that differs only by ँ and is far more common.
    assert_eq!(core::candidates("thau")[1], "ठाउँ");
    assert_eq!(word("yo thau", 1), "ठाउँ");
    // The spelling without ँ stays available.
    assert!(core::candidates("banaudai").contains(&"बनाउदै".to_string()));
    // English words are not respelled into other Nepali words.
    assert!(!core::candidates("bother").contains(&"बाँदर".to_string()));
    assert!(!core::candidates("macro").iter().any(|c| c.ends_with('ँ')));
}

#[test]
fn n_before_a_palatal_can_be_the_palatal_nasal() {
    // ञ goes first where Nepali text mostly writes it, and the ं spelling stays available.
    for (roman, want, other) in [("kanchanpur", "कञ्चनपुर", "कंचनपुर"), ("sanchar", "सञ्चार", "संचार"), ("ranjan", "रञ्जन", "रंजन")] {
        let c = core::candidates(roman);
        assert_eq!(c[0], want, "{roman}");
        assert!(c.contains(&other.to_string()), "{roman}");
    }
}
