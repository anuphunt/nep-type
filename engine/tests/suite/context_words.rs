//! "ma" (म or मा), "pani" (पनि or पानी) and "ta" (त or तँ) chosen from neighbouring words.
//! Examples here are illustrations of the rule, not taken from evaluation/realtext.
use neptype_engine::core;

fn word(source: &str, index: usize) -> String {
    core::context(source, 0)[index].preferred.clone()
}

#[test]
fn ma_is_i_at_clause_start_and_in_after_a_noun() {
    assert_eq!(word("ma pasal ma chu", 0), "म");
    assert_eq!(word("ma pasal ma chu", 2), "मा");
    assert_eq!(word("u ra ma", 2), "म");
    assert_eq!(word("hijo ma aaye", 1), "म");
    assert_eq!(word("uslai ma bhanchu", 1), "म");
    assert_eq!(word("kitab padhchu ma", 2), "म");
    assert_eq!(word("pa pha ba bha ma", 4), "म");
    assert_eq!(word("kotha. ma", 1), "म");
    // In the keyboard only earlier words are known; they still decide.
    let mut session = core::Session { context: vec!["pasal".into()], roman: "ma".into(), ..Default::default() };
    assert_eq!(session.candidates()[0], "मा");
    session.context.clear();
    assert_eq!(session.candidates()[0], "म");
    // The other spelling stays available.
    assert!(core::candidates("ma").contains(&"मा".to_string()));
}

#[test]
fn ma_after_dekhi_is_i() {
    // देखि is a postposition, so मा cannot follow it.
    assert_eq!(word("maya aba dekhi ma timilai message garchhu", 3), "म");
    assert_eq!(word("hijo dekhi ma birami chhu", 2), "म");
    for mode in [0, 2] {
        let session = core::Session { context: vec!["aba".into(), "dekhi".into()], roman: "ma".into(), mode, ..Default::default() };
        let choices = session.candidates();
        assert_eq!(choices[..2], ["म".to_string(), "मा".to_string()], "{mode}");
        assert!(choices.contains(&"ma".to_string()), "{mode}: {choices:?}");
    }
    // After a noun it is still मा, whatever follows.
    assert_eq!(word("ghar ma timilai bhetchhu", 1), "मा");
}

#[test]
fn pani_is_water_only_when_a_neighbour_says_so() {
    assert_eq!(word("ma pani jaanchu", 1), "पनि");
    assert_eq!(word("chiso pani", 1), "पानी");
    assert_eq!(word("pani parchha", 0), "पानी");
    assert_eq!(word("timi pani piu", 1), "पनि");
    assert_eq!(word("ma pani pani piunchu", 2), "पानी");
    assert_eq!(word("ma pani pani", 2), "पनि");
    // Chat spellings of the same water verbs and neighbours still mean पानी.
    assert_eq!(word("pani khanxu", 0), "पानी");
    assert_eq!(word("pani khanchhu", 0), "पानी");
    assert_eq!(word("pani parxa", 0), "पानी");
    assert_eq!(word("pani chahinxa", 0), "पानी");
    assert_eq!(word("swacha pani", 1), "पानी");
    assert_eq!(word("khola maa pani", 2), "पानी");
    assert_eq!(word("ma pani pani khanxu", 2), "पानी");
    assert_eq!(word("ma pani khanxu", 1), "पनि");
}

#[test]
fn ta_is_the_low_respect_you_only_when_the_sentence_says_so() {
    // It opens the clause and a verb ending in स् follows.
    assert_eq!(word("ta kaha xas?", 0), "तँ");
    for mode in [0, 2] {
        assert_eq!(core::render("ta kaha xas?", mode, &Default::default()).text, "तँ कहाँ छस्?", "{mode}");
    }
    assert_eq!(word("ta k gardai xas", 0), "तँ");
    assert_eq!(word("ta khana khais?", 0), "तँ");
    assert_eq!(word("ta ko hos", 0), "तँ");
    assert_eq!(word("oi ta kaha xas", 1), "तँ");
    assert_eq!(word("ma aaye. ta kaha xas?", 2), "तँ");
    // Or a postposition follows it.
    assert_eq!(word("ta sanga", 0), "तँ");
    assert_eq!(word("ta bhanda thulo", 0), "तँ");
    // After another word it is the particle, whatever the verb.
    for (source, index) in [("ma ta jadina", 1), ("u ta gayo", 1), ("k xa ta", 2), ("ho ta", 1), ("kina ta", 1), ("timi ta aaunu", 1), ("tyo ta ho ni", 1), ("maile ta bhaneko thiye", 1), ("aaja ta kaha xas", 1), ("ma ta sangai jaanchu", 1)] {
        assert_eq!(word(source, index), "त", "{source}");
    }
    assert_eq!(word("ta ta kaha xas", 0), "तँ");
    assert_eq!(word("ta ta kaha xas", 1), "त");
    // Opening a clause with nothing to confirm the pronoun, it stays the particle.
    assert_eq!(word("ta k garne", 0), "त");
    assert_eq!(word("ta garnus", 0), "त");
    assert_eq!(word("ta k garne. kaha xas", 0), "त");
    // In the keyboard the verb is not typed yet: त first, तँ the next choice.
    let session = core::Session { roman: "ta".into(), ..Default::default() };
    assert_eq!(session.candidates()[..2], ["त".to_string(), "तँ".to_string()]);
}
