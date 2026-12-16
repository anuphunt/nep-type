//! Choosing English or Nepali for each word in mixed mode.
//! Examples here are illustrations of the rules, not taken from evaluation/realtext or Nepalipi.
use neptype_engine::core;

fn words(source: &str) -> Vec<String> {
    core::context(source, 0).into_iter().map(|c| c.preferred).collect()
}

#[test]
fn a_postposition_between_english_words_is_nepali() {
    assert_eq!(words("zoom ma class cha")[1], "मा");
    assert_eq!(words("whatsapp ma photo pathau")[1], "मा");
}

#[test]
fn bare_in_ko_bare_ma_means_about() {
    assert_eq!(words("tyo kura ko bare ma")[3], "बारे");
    assert_eq!(words("yo bare ma bhana")[1], "बारे");
    assert_eq!(words("the bare minimum")[1], "bare");
    assert_eq!(words("yo kaam ko bare minimum effort ho")[3], "bare");
}

#[test]
fn common_english_words_stay_english_in_a_nepali_sentence() {
    // Their generated entries are letter-by-letter spellings (ट्राइन), not Nepali evidence.
    assert_eq!(words("ma train ma chu")[1], "train");
    assert_eq!(words("bholi hospital jaanchhu")[1], "hospital");
    // A Nepali word that is also an English word, and common in Nepali text, stays Nepali.
    assert_eq!(words("tin jana aaye")[0], "तीन");
}
