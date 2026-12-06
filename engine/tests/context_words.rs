//! "ma" (म or मा) and "pani" (पनि or पानी) chosen from neighbouring words.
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
fn pani_is_water_only_when_a_neighbour_says_so() {
    assert_eq!(word("ma pani jaanchu", 1), "पनि");
    assert_eq!(word("chiso pani", 1), "पानी");
    assert_eq!(word("pani parchha", 0), "पानी");
    assert_eq!(word("timi pani piu", 1), "पनि");
    assert_eq!(word("ma pani pani piunchu", 2), "पानी");
    assert_eq!(word("ma pani pani", 2), "पनि");
}
