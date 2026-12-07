//! Mixed mode writes a name or other uncommon English word in Nepali when Nepali text
//! uses its Nepali spelling, unless English words around it say the sentence is English.
//! Examples here illustrate the rule; none is taken from evaluation/realtext or Nepalipi.
use neptype_engine::core;

fn mixed(source: &str) -> Vec<String> {
    core::context(source, 0).into_iter().map(|c| c.preferred).collect()
}

#[test]
fn a_name_in_a_nepali_sentence_is_written_in_nepali() {
    assert_eq!(mixed("paris ramro sahar ho")[0], "पेरिस");
}

#[test]
fn a_name_in_an_english_sentence_stays_in_english() {
    assert_eq!(mixed("i love paris")[2], "paris");
    assert_eq!(mixed("we drove to chicago")[3], "chicago");
    // A few English words in a Nepali sentence do not make it English.
    assert_eq!(mixed("paris ko visa aayo")[0], "पेरिस");
}

#[test]
fn common_english_words_keep_roman_letters() {
    assert_eq!(mixed("table ma rakha")[0], "table");
}
