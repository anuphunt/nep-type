//! Most engine tests, built as one program. Cargo links every file directly under tests/ as a
//! program of its own, and linking the engine that many times took most of the CI run.
//! Add a new test file here and list it below. Only tests that need a process to themselves stay
//! directly under tests/: the ones that load the dictionary, and fallback.rs, which has a time limit.
mod accept_completion;
mod aun_sentences;
mod common_words;
mod completions;
mod composer_space;
mod context_words;
mod dictionary;
mod digit_keys;
mod english_suggestions;
mod full_stop;
mod future_verbs;
mod gayera;
mod inner_capitals;
mod learned_choices;
mod mixed_choice;
mod mixed_english;
mod mixed_names;
mod my_words;
mod nepali_only;
mod parity;
mod polite_past;
mod present_verbs;
mod purnabiram_space;
mod reported_words;
mod resume;
mod spelling_model;
mod trusted_words;
mod typed_signals;
mod vehicle_spelling;
mod verb_agreement;
mod verb_choices;
mod verb_or_english;
mod voice_text;
mod voice_words;
mod vowel_glides;
mod we_you_verbs;
mod went_and_earnings;

#[test]
fn every_test_file_is_listed() {
    let folder = concat!(env!("CARGO_MANIFEST_DIR"), "/tests/suite");
    for entry in std::fs::read_dir(folder).unwrap() {
        let name = entry.unwrap().file_name().into_string().unwrap();
        if let Some(module) = name.strip_suffix(".rs").filter(|module| *module != "main") {
            let line = format!("mod {module};");
            assert!(include_str!("main.rs").lines().any(|listed| listed == line), "add `{line}` to tests/suite/main.rs");
        }
    }
}
