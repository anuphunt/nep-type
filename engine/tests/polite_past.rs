//! Respectful Nepali past participles typed with spoken endings (issue #128).
use neptype_engine::core::{self, Session};

#[test]
fn spoken_polite_past_endings_are_written_in_full() {
    for (stem, infinitive) in [
        ("bhann", "भन्नु"), ("aaun", "आउनु"), ("jaan", "जानु"), ("jan", "जानु"),
        ("basn", "बस्नु"), ("lekhn", "लेख्नु"), ("rakhn", "राख्नु"), ("dekhn", "देख्नु"),
        ("din", "दिनु"), ("lin", "लिनु"), ("khan", "खानु"), ("sunn", "सुन्नु"),
        ("padhn", "पढ्नु"),
    ] {
        for (typed, written) in [
            ("ubhako", "भएको"), ("ubhaako", "भएको"),
            ("ubhaka", "भएका"), ("ubhaki", "भएकी"),
        ] {
            let roman = format!("{stem}{typed}");
            let expected = format!("{infinitive}{written}");
            let choices = core::candidates(&roman);
            assert_eq!(choices.first(), Some(&expected), "{roman}: {choices:?}");
            assert!(choices.contains(&roman), "{roman}: literal choice missing");
        }
    }
}

#[test]
fn keyboard_marks_polite_past_in_both_nepali_modes() {
    for mode in [0, 2] {
        let session = Session {
            roman: "lekhnubhako".into(),
            mode,
            ..Default::default()
        };
        assert_eq!(session.marked(), "लेख्नुभएको");
    }
}

#[test]
fn keeps_full_spelling_and_does_not_invent_unknown_verbs() {
    assert_eq!(core::candidates("lekhnubhaeko")[0], "लेख्नुभएको");
    assert_eq!(core::candidates("garnubhako")[0], "गर्नुभएको");
    assert_eq!(core::candidates("bhako")[0], "भएको");
    assert!(!core::candidates("xqzwnubhako")
        .iter()
        .any(|word| word.ends_with("नुभएको")));
}
