//! Correcting a letter inside a finished word: the whole word is converted again, not only
//! the new letter (issue 85).
use neptype_engine::{core::Session, resume::touched};

fn resume(before: &str, after: &str, typed: &str) -> Session {
    let mut s = Session::default();
    assert!(s.resume(before, after, typed), "{before}|{after}");
    s
}
fn caret(s: &Session) -> String {
    let at = s.roman.len() - s.tail;
    format!("{}|{}", &s.roman[..at], &s.roman[at..])
}

#[test]
fn a_letter_joins_the_roman_word_it_touches() {
    let mut s = resume("mail", "", "");
    assert!(s.append("e"));
    assert_eq!(s.roman, "maile");
    assert_eq!(s.marked(), "मैले");
    // In the middle, and one letter after another.
    let mut s = resume("m", "le", "");
    s.append("a");
    s.append("i");
    assert_eq!(caret(&s), "mai|le");
    assert_eq!(s.marked(), "मैले");
    assert!(s.backspace());
    assert_eq!(caret(&s), "ma|le");
    // At the start.
    let mut s = resume("", "aile", "");
    s.append("m");
    assert_eq!(s.marked(), "मैले");
    assert!(s.backspace());
    assert!(!s.backspace(), "nothing before the caret");
    assert_eq!(s.roman, "aile");
}

#[test]
fn nepali_words_continue_from_their_roman() {
    let mut s = resume("म", "ले", "");
    assert_eq!(caret(&s), "ma|le");
    s.append("i");
    assert_eq!(s.marked(), "मैले");
    // The Roman the person typed wins over the guess, with the caret in the same place.
    assert_eq!(caret(&resume("नम", "स्ते", "namastey")), "nama|stey");
    assert_eq!(caret(&resume("जान्छु", "", "janchu")), "janchu|");
    assert_eq!(caret(&resume("", "घर", "ghar")), "|ghar");
}

#[test]
fn the_nepali_word_stays_a_choice() {
    // कम is not the first reading of kam, and must not turn into काम by itself.
    let mut s = resume("कम", "", "");
    assert_eq!(s.marked(), "कम");
    s.append("m");
    assert!(s.candidates().iter().any(|v| v.starts_with("कम")));
    s.append("a");
    assert_eq!(s.marked(), "कममा");
    for (word, added, want) in [("घर", "ma", "घरमा"), ("विश्वविद्यालय", "haruko", "विश्वविद्यालयहरूको")] {
        let mut s = resume(word, "", "");
        s.append(added);
        assert_eq!(s.marked(), want);
        assert!(s.candidates().contains(&s.roman), "the Roman is always a choice");
    }
}

#[test]
fn other_text_is_not_taken_up() {
    for (before, after) in [("", ""), ("घरma", ""), ("ab1", ""), ("a.b", ""), ("१२", ""), ("छ।", "")] {
        assert!(!Session::default().resume(before, after, ""), "{before}|{after}");
    }
    let mut english = Session { mode: 1, ..Default::default() };
    assert!(!english.resume("mail", "", ""));
    // Nothing is left over for the next word.
    let mut s = resume("म", "ले", "");
    s.append("i");
    assert_eq!(s.commit(true, true).as_deref(), Some("मैले"));
    s.append("ma");
    assert_eq!((s.roman.as_str(), s.tail, s.original.is_none()), ("ma", 0, true));
}

#[test]
fn emails_links_and_code_stay_as_typed() {
    let word = |before: &str, after: &str| touched(before, after).map(|w| (w.before + "|" + &w.after, w.editable));
    let found = |text: &str, editable| Some((text.to_string(), editable));
    assert_eq!(word("ma m", "le gare"), found("m|le", true));
    assert_eq!(word("(म", "ले।"), found("म|ले", true));
    assert_eq!(word("आमा-बु", "वा"), found("बु|वा", true));
    assert_eq!(word("घर", ""), found("घर|", true));
    for (before, after) in [("me@gm", "ail.com"), ("neptype.co", ""), ("https://a", "b/c"), ("run `ca", "t`"), ("my_va", "r"), ("file-na", "me"), ("v2a", "b")] {
        assert!(!touched(before, after).unwrap().editable, "{before}|{after}");
    }
    for (before, after) in [("ma ", " ho"), ("घरma", ""), ("छ।", ""), ("१२", "")] {
        assert_eq!(touched(before, after), None);
    }
}

#[test]
fn keyboards_with_their_own_composition_get_the_same_choices() {
    for (word, spelled, roman, want) in [("मले", "male", "maile", "मैले"), ("कम", "kam", "kamma", "कममा"), ("mail", "mail", "maile", "मैले")] {
        let values = Session::continued(word, spelled, roman, 0, false);
        assert_eq!(values[0], want);
        assert!(values.iter().any(|v| v == roman));
    }
}
