//! Shortcuts: texts and dates a person saves to type with one tap.
//!
//! A frontend stores the list as text on the device and hands it over for each change, as for
//! `my_words`. The order of the list is the order of the buttons.
use crate::bikram_sambat::{Day, Format};
use crate::my_words::Newer;
use serde::{Deserialize, Serialize};
use serde_json::Value;

/// The stored format this engine reads and writes.
pub const VERSION: u64 = 1;
pub const MAX_ITEMS: usize = 20;
/// The most characters in a label, and in a text.
pub const MAX_LABEL: usize = 16;
pub const MAX_TEXT: usize = 500;
/// The largest list text read; a full list is far smaller.
const MAX_STORED: usize = 262_144;

/// Why the list was not changed.
#[derive(Debug, PartialEq, Eq)]
pub enum Problem {
    /// The label is empty.
    Label,
    /// There is no text, or no known date format.
    Text,
    /// The label or the text has a line break or another control character.
    Line,
    Long,
    Full,
    /// No item is at the place given.
    Place,
}
impl Problem {
    pub fn name(&self) -> &'static str {
        match self {
            Problem::Label => "label",
            Problem::Text => "text",
            Problem::Line => "line",
            Problem::Long => "long",
            Problem::Full => "full",
            Problem::Place => "place",
        }
    }
}

/// What a shortcut types: `{"text":…}` or `{"date":…}`.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum Content {
    Text(String),
    Date(Format),
}
#[derive(Clone, Debug, PartialEq, Eq, Serialize)]
pub struct Shortcut {
    pub label: String,
    #[serde(flatten)]
    pub content: Content,
}
impl Shortcut {
    /// What a tap types on `today`; none for a Nepali date the calendar table does not have.
    pub fn now(&self, today: Day) -> Option<String> {
        match &self.content {
            Content::Text(text) => Some(text.clone()),
            Content::Date(format) => format.text(today),
        }
    }
}

/// One change to the list. Places count from 0.
#[derive(Debug)]
pub enum Change<'a> {
    Add(&'a Value),
    Replace(usize, &'a Value),
    Remove(usize),
    Move(usize, usize),
}

#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct Shortcuts(Vec<Shortcut>);

#[derive(Serialize)]
struct Stored<'a> {
    v: u64,
    items: &'a [Shortcut],
}

/// A control character, or one of the two Unicode line ends that are not control characters.
fn breaks(text: &str) -> bool {
    text.chars().any(|c| c.is_control() || ['\u{2028}', '\u{2029}'].contains(&c))
}

fn checked(item: &Value) -> Result<Shortcut, Problem> {
    let label = item["label"].as_str().unwrap_or_default().trim();
    if label.is_empty() {
        return Err(Problem::Label);
    }
    if breaks(label) {
        return Err(Problem::Line);
    }
    let content = if let Some(text) = item["text"].as_str() {
        if text.trim().is_empty() {
            return Err(Problem::Text);
        }
        if breaks(text) {
            return Err(Problem::Line);
        }
        if text.chars().count() > MAX_TEXT {
            return Err(Problem::Long);
        }
        Content::Text(text.into())
    } else {
        Content::Date(serde_json::from_value(item["date"].clone()).map_err(|_| Problem::Text)?)
    };
    if label.chars().count() > MAX_LABEL {
        return Err(Problem::Long);
    }
    Ok(Shortcut { label: label.into(), content })
}

impl Shortcuts {
    /// Reads stored text. Missing, empty or damaged text is an empty list, and single items
    /// outside the limits are dropped. Only a newer version is refused.
    pub fn parse(text: &str) -> Result<Shortcuts, Newer> {
        let value = if text.len() > MAX_STORED { Value::Null } else { serde_json::from_str::<Value>(text).unwrap_or_default() };
        match value["v"].as_u64() {
            Some(version) if version > VERSION => Err(Newer),
            Some(VERSION) => {
                let items = value["items"].as_array().into_iter().flatten();
                Ok(Shortcuts(items.filter_map(|item| checked(item).ok()).take(MAX_ITEMS).collect()))
            }
            _ => Ok(Shortcuts::default()),
        }
    }
    /// The text to store.
    pub fn text(&self) -> String {
        serde_json::to_string(&Stored { v: VERSION, items: &self.0 }).unwrap_or_default()
    }
    pub fn items(&self) -> &[Shortcut] {
        &self.0
    }
    /// With a problem the list stays as it was.
    pub fn change(&mut self, change: Change) -> Result<(), Problem> {
        let place = |at: usize| if at < self.0.len() { Ok(at) } else { Err(Problem::Place) };
        match change {
            Change::Add(item) => {
                let item = checked(item)?;
                if self.0.len() >= MAX_ITEMS {
                    return Err(Problem::Full);
                }
                self.0.push(item);
            }
            Change::Replace(at, item) => {
                let at = place(at)?;
                self.0[at] = checked(item)?;
            }
            Change::Remove(at) => {
                let at = place(at)?;
                self.0.remove(at);
            }
            Change::Move(from, to) => {
                let (from, to) = (place(from)?, place(to)?);
                let item = self.0.remove(from);
                self.0.insert(to, item);
            }
        }
        Ok(())
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::dispatch;
    use serde_json::json;

    fn list(items: &[(&str, &str)]) -> Shortcuts {
        let mut list = Shortcuts::default();
        for (label, text) in items {
            list.change(Change::Add(&json!({"label":label,"text":text}))).unwrap();
        }
        list
    }
    fn labels(list: &Shortcuts) -> Vec<&str> {
        list.items().iter().map(|item| item.label.as_str()).collect()
    }
    fn problem(item: Value) -> Problem {
        Shortcuts::default().change(Change::Add(&item)).unwrap_err()
    }

    #[test]
    fn changes_keep_the_order() {
        let mut list = list(&[("a", "1"), ("b", "2"), ("c", "3")]);
        list.change(Change::Move(2, 0)).unwrap();
        assert_eq!(labels(&list), ["c", "a", "b"]);
        list.change(Change::Move(0, 1)).unwrap();
        assert_eq!(labels(&list), ["a", "c", "b"]);
        list.change(Change::Replace(1, &json!({"label":"मिति","date":"bs-words"}))).unwrap();
        list.change(Change::Remove(0)).unwrap();
        assert_eq!(labels(&list), ["मिति", "b"]);
        for change in [Change::Remove(2), Change::Move(0, 2), Change::Move(2, 0), Change::Replace(2, &json!({"label":"x","text":"y"}))] {
            assert_eq!(list.change(change), Err(Problem::Place));
        }
        assert_eq!(labels(&list), ["मिति", "b"]);
        assert_eq!(Shortcuts::parse(&list.text()), Ok(list));
    }

    #[test]
    fn text_is_kept_exactly() {
        let list = list(&[(" Name ", " guNa eSewa 123 ")]);
        assert_eq!(list.text(), r#"{"v":1,"items":[{"label":"Name","text":" guNa eSewa 123 "}]}"#);
    }

    #[test]
    fn limits() {
        assert_eq!(problem(json!({"label":" ","text":"a"})), Problem::Label);
        assert_eq!(problem(json!({"label":"a","text":"  "})), Problem::Text);
        assert_eq!(problem(json!({"label":"a"})), Problem::Text);
        assert_eq!(problem(json!({"label":"a","date":"bs-moon"})), Problem::Text);
        for text in ["a\nb", "a\r\nb", "a\tb", "a\u{2028}b", "a\u{2029}b"] {
            assert_eq!(problem(json!({"label":"a","text":text})), Problem::Line);
            assert_eq!(problem(json!({"label":text,"text":"a"})), Problem::Line);
        }
        assert_eq!(problem(json!({"label":"क".repeat(17),"text":"a"})), Problem::Long);
        assert_eq!(problem(json!({"label":"a","text":"क".repeat(501)})), Problem::Long);
        let mut list = Shortcuts::default();
        for _ in 0..MAX_ITEMS {
            list.change(Change::Add(&json!({"label":"क".repeat(16),"text":"क".repeat(500)}))).unwrap();
        }
        assert_eq!(list.change(Change::Add(&json!({"label":"a","text":"b"}))), Err(Problem::Full));
        assert_eq!(Shortcuts::parse(&list.text()).unwrap().items().len(), MAX_ITEMS);
    }

    #[test]
    fn stored_text() {
        for text in ["", "{", "[]", r#"{"v":0,"items":[{"label":"a","text":"b"}]}"#] {
            assert_eq!(Shortcuts::parse(text), Ok(Shortcuts::default()));
        }
        assert_eq!(Shortcuts::parse(r#"{"v":2,"items":[]}"#), Err(Newer));
        let mixed = r#"{"v":1,"items":[{"label":"a","date":"moon"},{"label":"b","text":"c"},{"text":"d"},7]}"#;
        assert_eq!(labels(&Shortcuts::parse(mixed).unwrap()), ["b"]);
    }

    #[test]
    fn requests() {
        let table = r#"{"v":1,"items":[{"label":"Name","text":"Ram"},{"label":"मिति","date":"bs-words"},{"label":"Date","date":"ad-numbers"}]}"#;
        let now = |year: u32, month: u32, day: u32| {
            let reply = dispatch(&json!({"op":"shortcuts","table":table,"today":{"year":year,"month":month,"day":day}})).unwrap();
            reply["items"].as_array().unwrap().iter().map(|item| item["now"].clone()).collect::<Vec<_>>()
        };
        assert_eq!(now(2026, 12, 26), [json!("Ram"), json!("२०८३ पुस ११"), json!("2026-12-26")]);
        assert_eq!(now(2027, 4, 14), [json!("Ram"), Value::Null, json!("2027-04-14")]);

        let reply = dispatch(&json!({"op":"shortcuts","table":table,"move":{"from":2,"to":0}})).unwrap();
        assert_eq!(reply["error"], Value::Null);
        assert_eq!(reply["items"][0]["date"], "ad-numbers");
        let again = dispatch(&json!({"op":"shortcuts","table":reply["table"],"replace":{"at":1,"item":{"label":"x","text":"a\nb"}}})).unwrap();
        assert_eq!((&again["error"], &again["table"]), (&json!("line"), &reply["table"]));
        assert_eq!(dispatch(&json!({"op":"shortcuts","table":r#"{"v":9}"#,"remove":0})).unwrap(), Value::Null);
        assert_eq!(dispatch(&json!({"op":"shortcuts","table":table,"remove":-1})).unwrap()["error"], "place");

        let dates = dispatch(&json!({"op":"shortcutDates","today":{"year":2026,"month":12,"day":26}})).unwrap();
        assert_eq!(dates.as_array().unwrap().len(), 7);
        assert_eq!(dates[0], json!({"date":"bs-words","calendar":"nepali","text":"२०८३ पुस ११"}));
        assert_eq!(dates[4], json!({"date":"ad-words","calendar":"english","text":"26 December 2026"}));
    }
}
