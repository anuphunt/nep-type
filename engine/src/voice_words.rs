//! The word rules of a voice transcript: spoken numbers as digits, and English words that the
//! speech model wrote in Devanagari back in English. When a rule is unsure the words stay;
//! openspec/specs/voice-text-normalization gives the reason for each case.
use crate::dictionary::Dictionaries;
use std::collections::HashMap;
use std::ops::Range;
use std::sync::OnceLock;

/// Flags of `voice::text`.
pub const LOANWORDS: u32 = 1;
pub const DIGITS: u32 = 2;

static NUMBER_WORDS: &str = include_str!("../data/nepali-number-words.tsv");
static ENGLISH_WORDS: &str = include_str!("../data/voice-loanwords.tsv");

/// Six, and far more often the verb "is".
const SIX: &str = "छ";
const LAKH: u64 = 100_000;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum Kind {
    Number(u64),
    Multiplier(u64),
    Decimal,
    Blocking,
    /// Money or a percentage: a unit that is not itself priced "for one".
    Amount,
    Unit,
    /// बजे and गते.
    Clock,
    /// A unit that with "one" means a short while.
    Moment,
    Label,
    Counter,
    Span,
    Joining,
    /// A word that follows the verb छ, never the number six.
    AfterVerb,
    /// Another word that looks like a number word with an ending.
    Lookalike,
}
use Kind::*;

struct Table {
    kinds: HashMap<&'static str, Kind>,
    endings: Vec<&'static str>,
}

fn rows(data: &'static str) -> impl Iterator<Item = Vec<&'static str>> {
    data.lines().filter(|line| !line.starts_with('#')).map(|line| line.split('\t').collect())
}

fn table() -> &'static Table {
    static TABLE: OnceLock<Table> = OnceLock::new();
    TABLE.get_or_init(|| {
        let mut table = Table { kinds: HashMap::new(), endings: Vec::new() };
        for row in rows(NUMBER_WORDS) {
            let words = row[2].split(' ');
            let value = || row[1].parse().unwrap();
            let kind = match row[0] {
                "number" => Number(value()),
                "multiplier" => Multiplier(value()),
                "decimal" => Decimal,
                "blocking" => Blocking,
                "amount" => Amount,
                "unit" => Unit,
                "clock" => Clock,
                "moment" => Moment,
                "label" => Label,
                "counter" => Counter,
                "span" => Span,
                "joining" => Joining,
                "after-verb" => AfterVerb,
                "lookalike" => Lookalike,
                "ending" => {
                    table.endings = words.collect();
                    continue;
                }
                other => unreachable!("{other} in nepali-number-words.tsv"),
            };
            table.kinds.extend(words.map(|word| (word, kind)));
        }
        table
    })
}

/// The parts of a Nepali ending in their order, each at most once: a plural, a postposition, a
/// case ending, a particle. Common misspellings are in too. क is not: बैङ्कक is Bangkok.
const ENDING: [&[&str]; 4] = [
    &["हरू", "हरु"],
    &[
        "सँग", "संग", "सँगै", "सित", "देखि", "सम्म", "द्वारा", "मध्ये", "माथि", "मुनि", "बीच", "बिच", "भित्र", "भित्रै", "बाहिर",
        "तिर", "तिरै", "पछि", "पछी", "अघि", "बारे", "भन्दा", "जस्तो", "जस्ता", "जस्ती", "जस्तै", "अनुसार", "प्रति", "सम्बन्धी", "तर्फ",
        "सहित", "भरि", "भरी", "भर", "समेत", "मार्फत", "विरुद्ध", "अन्तर्गत", "लगायत", "बाहेक", "बिना", "झैँ",
    ],
    &["को", "का", "की", "ले", "लाई", "लाइ", "मा", "बाट", "बाटै", "मै", "कै"],
    &["नै", "पनि", "मात्र", "चाहिँ", "कि"],
];

/// Nepali words and names that look like a listed word with an ending (मेनु + का).
const NOT_ENGLISH: [&str; 1] = ["मेनुका"];

/// Whether `text` is empty or made of `parts` in their order.
fn is_ending(text: &str, parts: &[&[&str]]) -> bool {
    let fits = |at: usize| parts[at].iter().any(|part| text.strip_prefix(part).is_some_and(|rest| is_ending(rest, &parts[at + 1..])));
    text.is_empty() || (0..parts.len()).any(fits)
}

/// The word in English when it is listed, whole or before an ending: फोनको is phone को.
fn in_english(word: &str) -> Option<String> {
    if let Some(whole) = english(word) {
        return Some(whole.to_owned());
    }
    if NOT_ENGLISH.iter().any(|name| word.strip_prefix(name).is_some_and(|rest| is_ending(rest, &ENDING))) {
        return None;
    }
    word.char_indices().skip(1).find_map(|(at, _)| {
        let (stem, ending) = word.split_at(at);
        // The ending first: it fails at once, and a stem of a very long word is slow to look up.
        is_ending(ending, &ENDING).then(|| english(stem)).flatten().map(|stem| format!("{stem} {ending}"))
    })
}

fn english(word: &str) -> Option<&'static str> {
    static WORDS: OnceLock<HashMap<&'static str, &'static str>> = OnceLock::new();
    WORDS.get_or_init(|| rows(ENGLISH_WORDS).map(|row| (row[0], row[1])).collect()).get(word).copied()
}

/// The transcript, its words one space apart, after the rules that `flags` switches on.
pub(crate) fn rewrite(said: &str, mode: u8, flags: u32) -> String {
    let words: Vec<&str> = said.split(' ').collect();
    // Numbers first: their units and labels are often English words too.
    let numbers = if mode != 1 && flags & DIGITS != 0 { numbers(&words) } else { Vec::new() };
    let mut numbers = numbers.into_iter().peekable();
    let mut out: Vec<String> = Vec::with_capacity(words.len());
    let mut at = 0;
    while at < words.len() {
        if let Some((range, digits)) = numbers.next_if(|(range, _)| range.start == at) {
            out.push(digits);
            at = range.end;
            continue;
        }
        let word = if mode == 0 && flags & LOANWORDS != 0 { in_english(words[at]) } else { None };
        out.push(word.unwrap_or_else(|| words[at].to_owned()));
        at += 1;
    }
    out.join(" ")
}

/// A word as the number rule sees it.
struct Word<'a> {
    text: &'a str,
    kind: Option<Kind>,
    ending: &'a str,
}

impl<'a> Word<'a> {
    fn new(text: &'a str) -> Self {
        let word = |kind, ending| Word { text, kind, ending };
        if text.chars().any(char::is_numeric) {
            return word(Some(Blocking), "");
        }
        let table = table();
        if let Some(kind) = table.kinds.get(text.to_ascii_lowercase().as_str()) {
            return word(Some(*kind), "");
        }
        for ending in &table.endings {
            let kind = text.strip_suffix(ending).and_then(|stem| table.kinds.get(stem));
            if let Some(kind @ (Number(_) | Multiplier(_) | Amount | Unit | Clock | Moment | Counter | Span)) = kind {
                return word(Some(*kind), &text[text.len() - ending.len()..]);
            }
        }
        word(None, "")
    }
    fn is_unit(&self) -> bool {
        matches!(self.kind, Some(Amount | Unit | Clock | Moment))
    }
    fn is_counted(&self) -> bool {
        matches!(self.kind, Some(Counter | Span))
    }
    fn is_digit(&self) -> bool {
        matches!(self.kind, Some(Number(0..=9)))
    }
    /// The word, and what is left of it without an ending.
    fn forms(&self) -> impl Iterator<Item = &'a str> {
        let text = self.text;
        std::iter::once(text).chain(table().endings.iter().filter_map(move |ending| text.strip_suffix(ending)))
    }
    /// A Devanagari word that neither the table nor the engine's Nepali word counts hold: often
    /// a number word that was not heard well. The counts hold a few misspelled number words too.
    fn is_unknown(&self) -> bool {
        let known = |word: &str| match Dictionaries::shared().frequency(word) {
            0 => false,
            uses => uses >= 50 || !is_near_number(word),
        };
        self.kind.is_none() && self.text.starts_with(|c| ('\u{900}'..='\u{97f}').contains(&c)) && !self.forms().any(known)
    }
    /// Starts with a number word (सातजना), or looks like one with an ending (तिनको).
    fn is_part_of_number(&self) -> bool {
        let starts = |(word, kind): (&&str, &Kind)| *word != SIX && matches!(kind, Number(_) | Multiplier(_)) && self.text.starts_with(word);
        self.kind == Some(Lookalike) || self.kind.is_none() && table().kinds.iter().any(starts)
    }
    /// The start of a number word: पन्चान of पन्चानब्बे.
    fn is_start_of_number(&self) -> bool {
        self.text.chars().count() >= 3
            && table().kinds.iter().any(|(word, kind)| matches!(kind, Number(_)) && word.starts_with(self.text))
            && self.is_unknown()
    }
}

/// One letter added, left out or changed away from a number word: सए, हाजार.
fn is_near_number(word: &str) -> bool {
    let word: Vec<char> = word.chars().collect();
    let near = |other: &str| {
        let other: Vec<char> = other.chars().collect();
        let start = word.iter().zip(&other).take_while(|(a, b)| a == b).count();
        let end = word[start..].iter().rev().zip(other[start..].iter().rev()).take_while(|(a, b)| a == b).count();
        word.len().max(other.len()) - start - end <= 1
    };
    table().kinds.iter().any(|(other, kind)| *other != SIX && matches!(kind, Number(_) | Multiplier(_)) && near(other))
}

#[derive(Clone, Copy, PartialEq, Eq)]
enum Shape {
    Single(u64),
    Compound,
    Digits,
    Fraction,
}

/// The numbers to write as digits: their words and the digits, in order.
fn numbers(texts: &[&str]) -> Vec<(Range<usize>, String)> {
    let words: Vec<Word> = texts.iter().map(|text| Word::new(text)).collect();
    let six = sixes(&words);
    let in_run = |at: usize| match words[at].kind {
        _ if words[at].text == SIX => six[at],
        kind => matches!(kind, Some(Number(_) | Multiplier(_) | Decimal | Blocking)),
    };
    let mut runs: Vec<Range<usize>> = Vec::new();
    for at in (0..words.len()).filter(|at| in_run(*at)) {
        match runs.last_mut() {
            Some(run) if run.end == at && words[at - 1].ending.is_empty() => run.end += 1,
            _ => runs.push(at..at + 1),
        }
    }
    let joins = |at: usize| words.get(at).is_some_and(|word| word.kind == Some(Joining));
    let mut found: Vec<(Range<usize>, String)> = Vec::new();
    for (index, run) in runs.iter().enumerate() {
        let Some((shape, digits)) = read(&words[run.clone()]) else { continue };
        let before = index.checked_sub(1).map(|index| &runs[index]);
        let joined_before = before.filter(|before| before.end + 1 == run.start && joins(before.end));
        let from = before.filter(|before| before.end == run.start && words[before.end - 1].ending == "देखि");
        // Six or seven hundred: छ सात सय, छ वा सात सय.
        let after_six = |at: usize| words[at].text == SIX && !six[at] && !(at > 0 && takes_verb(&words[at - 1]));
        let from_six = run.start > 0 && after_six(run.start - 1) || run.start > 1 && joins(run.start - 1) && after_six(run.start - 2);
        let split = before.filter(|before| before.end + 1 == run.start && words[before.end].is_unknown());
        let half = from_six || joined_before.or(from).or(split).is_some_and(|before| found.last().is_none_or(|(range, _)| range != before));
        if half || partly_heard(&words, run, shape) {
            continue;
        }
        let (last, next) = (&words[run.end - 1], words.get(run.end));
        let fits = match shape {
            Shape::Single(value) => {
                let joined = joined_before.is_some() || joins(run.end) && runs.get(index + 1).is_some_and(|after| after.start == run.end + 1);
                let unit = last.ending.is_empty() && next.is_some_and(|next| next.is_unit() && !(value == 1 && next.kind == Some(Moment)));
                let label = run.start > 0 && words[run.start - 1].kind == Some(Label) && value != 1 && !next.is_some_and(Word::is_counted);
                !joined && (unit || label)
            }
            // The price of one (पाँच सय एक किलोको), to one side (पचास हजार एकतिर), the verb छ.
            Shape::Compound => {
                let one = last.kind == Some(Number(1)) && matches!(words[run.end - 2].kind, Some(Multiplier(_)));
                let person = ["ले", "लाई", "बाट", "तिर", "पछि", "अघि"].contains(&last.ending);
                let priced = last.ending.is_empty() && next.is_some_and(|next| next.kind != Some(Amount));
                !(one && (person || priced) || last.text == SIX)
            }
            Shape::Digits => !next.is_some_and(|next| next.is_unit() || next.is_counted()),
            Shape::Fraction => true,
        };
        if fits {
            found.push((run.clone(), digits + last.ending));
        }
    }
    found
}

/// Whether छ after this word is the verb: after a participle, बाँकी and कति.
fn takes_verb(before: &Word) -> bool {
    ["बाँकी", "कति"].contains(&before.text) || ["एको", "ेको", "एका", "ेका", "एकी", "ेकी", "दै", "ने"].iter().any(|ending| before.text.ends_with(ending))
}

/// Which words are छ as the number six.
fn sixes(words: &[Word]) -> Vec<bool> {
    let bare = |at: usize| words[at].text == SIX;
    let mut six = vec![false; words.len()];
    for at in (0..words.len()).filter(|at| bare(*at)) {
        six[at] = matches!(words.get(at + 1).and_then(|next| next.kind), Some(Multiplier(_) | Decimal | Clock | Moment));
    }
    // Inside a digit run or a fraction, and not its last word.
    let mut start = 0;
    while start < words.len() {
        let mut end = start;
        while end < words.len() && words[end].is_digit() && (end == start || words[end - 1].ending.is_empty()) {
            end += 1;
        }
        let fraction = start > 0 && words[start - 1].kind == Some(Decimal);
        if fraction || end - start >= 4 {
            let first = if fraction { start } else { start + 1 };
            (first..end.saturating_sub(1)).filter(|at| bare(*at)).for_each(|at| six[at] = true);
        }
        start = end.max(start + 1);
    }
    for at in 1..words.len() {
        if bare(at) && takes_verb(&words[at - 1]) {
            six[at] = false;
        }
    }
    six
}

/// What a whole run says, or None when it is no plain figure.
fn read(run: &[Word]) -> Option<(Shape, String)> {
    let kinds: Vec<Kind> = run.iter().filter_map(|word| word.kind).collect();
    let digits = |kinds: &[Kind]| -> Option<Vec<u64>> {
        kinds.iter().map(|kind| if let Number(value @ 0..=9) = kind { Some(*value) } else { None }).collect()
    };
    let joined = |digits: Vec<u64>| digits.iter().map(u64::to_string).collect::<String>();
    if let Some(point) = kinds.iter().position(|kind| *kind == Decimal) {
        let whole = match kinds[..point] {
            [Number(value)] => value,
            ref whole => compound(whole)?,
        };
        let fraction = match kinds[point + 1..] {
            [] => return None,
            [Number(value @ 10..)] => value.to_string(),
            ref fraction => joined(digits(fraction)?),
        };
        return Some((Shape::Fraction, format!("{whole}.{fraction}")));
    }
    if let [Number(value)] = kinds[..] {
        return Some((Shape::Single(value), value.to_string()));
    }
    if let Some(digits) = digits(&kinds).filter(|digits| digits.len() >= 4 && !is_counting(digits)) {
        return Some((Shape::Digits, joined(digits)));
    }
    compound(&kinds).map(|value| (Shape::Compound, value.to_string()))
}

/// One two three four, four three two one, or two three two three.
fn is_counting(digits: &[u64]) -> bool {
    let steps = |by: i64| digits.windows(2).all(|pair| pair[1] as i64 - pair[0] as i64 == by);
    let loops = |group: usize| digits.len() % group == 0 && digits.iter().zip(&digits[group..]).all(|(a, b)| a == b);
    steps(1) || steps(-1) || loops(2) || loops(3)
}

/// The value of a number of two or more words in Nepali grouping.
fn compound(kinds: &[Kind]) -> Option<u64> {
    let (mut total, mut above, mut rest) = (0, u64::MAX, kinds);
    if kinds.len() < 2 {
        return None;
    }
    while let [Number(first @ 1..), after @ ..] = rest {
        let (mut group, mut hundreds) = (*first, false);
        rest = after;
        if let [Multiplier(100), after @ ..] = rest {
            (group, hundreds, rest) = (first * 100, true, after);
            if let [Number(more @ 1..), after @ ..] = rest {
                (group, rest) = (group + more, after);
            }
        }
        let scale = match rest {
            [] => 1,
            [Multiplier(scale), after @ ..] if *scale < above => {
                rest = after;
                *scale
            }
            _ => return None,
        };
        let whole = scale == 1 && above == u64::MAX;
        if hundreds && (*first > 9 && !whole || scale > 1 && scale <= LAKH) {
            return None;
        }
        total += group * scale;
        above = scale;
        if rest.is_empty() {
            return Some(total);
        }
    }
    None
}

/// Whether a word beside a run may belong to its number, so that writing the run alone could
/// give a wrong figure.
fn partly_heard(words: &[Word], run: &Range<usize>, shape: Shape) -> bool {
    let (last, next) = (&words[run.end - 1], words.get(run.end));
    let before = run.start.checked_sub(1).map(|at| &words[at]);
    let open = last.ending.is_empty();
    if before.is_some_and(Word::is_start_of_number) || next.is_some_and(Word::is_start_of_number) {
        return true;
    }
    if shape == Shape::Digits {
        let six = |word: Option<&Word>| word.is_some_and(|word| word.text == SIX);
        if six(before) || six(next) || before.is_some_and(Word::is_unknown) {
            return true;
        }
    }
    let Some(next) = next else { return false };
    if next.text == SIX {
        return words.get(run.end + 1).is_some_and(|word| word.kind != Some(AfterVerb));
    }
    if !open {
        return false;
    }
    let hundreds = matches!((&words[run.start].kind, run.len(), last.kind), (Some(Number(10..)), 2, Some(Multiplier(100))));
    next.is_part_of_number()
        || !matches!(shape, Shape::Single(_)) && next.is_unknown()
        || hundreds && !next.is_unit() && next.kind != Some(Counter)
}
