//! Bikram Sambat dates, from published calendars only, and the date texts of the shortcuts.
//!
//! Month lengths follow no formula: a committee publishes each year's calendar. A day outside
//! the table in engine/data/bikram-sambat.csv has no date here, because an estimate could be a
//! day off without anyone noticing.
use serde::{Deserialize, Serialize};
use std::sync::OnceLock;

static TABLE: &str = include_str!("../data/bikram-sambat.csv");

/// A day in the English (Gregorian) calendar. The caller passes its own local day.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Deserialize)]
pub struct Day {
    pub year: u32,
    pub month: u32,
    pub day: u32,
}
/// A day in Bikram Sambat.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct NepaliDay {
    pub year: u32,
    pub month: u32,
    pub day: u32,
}

struct Year {
    year: u32,
    baisakh_1: Day,
    months: [u32; 12],
}

fn table() -> &'static [Year] {
    static YEARS: OnceLock<Vec<Year>> = OnceLock::new();
    YEARS.get_or_init(|| {
        TABLE
            .lines()
            .filter(|line| line.starts_with(|c: char| c.is_ascii_digit()))
            .map(|line| {
                let mut cells = line.split(',');
                let year = cells.next().unwrap().parse().unwrap();
                let mut start = cells.next().unwrap().split('-').map(|part| part.parse().unwrap());
                let baisakh_1 = Day { year: start.next().unwrap(), month: start.next().unwrap(), day: start.next().unwrap() };
                let months: Vec<u32> = cells.map(|cell| cell.parse().unwrap()).collect();
                Year { year, baisakh_1, months: months.try_into().unwrap() }
            })
            .collect()
    })
}

impl Day {
    fn leap(year: u32) -> bool {
        year % 4 == 0 && (year % 100 != 0 || year % 400 == 0)
    }
    /// Whether the day exists, in years with four digits.
    pub fn exists(self) -> bool {
        let last = match self.month {
            1 | 3 | 5 | 7 | 8 | 10 | 12 => 31,
            4 | 6 | 9 | 11 => 30,
            2 => 28 + u32::from(Day::leap(self.year)),
            _ => return false,
        };
        (1000..=9999).contains(&self.year) && (1..=last).contains(&self.day)
    }
    /// Days since the start of year 1.
    fn number(self) -> u32 {
        let before = self.year - 1;
        let months: u32 = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30][..self.month as usize - 1].iter().sum();
        before * 365 + before / 4 - before / 100 + before / 400 + months + u32::from(self.month > 2 && Day::leap(self.year)) + self.day
    }
    /// The same day in Bikram Sambat; none when its year is not in the table.
    pub fn nepali(self) -> Option<NepaliDay> {
        if !self.exists() {
            return None;
        }
        let year = table().iter().rev().find(|year| year.baisakh_1.number() <= self.number())?;
        let mut left = self.number() - year.baisakh_1.number();
        for (month, length) in (1..).zip(year.months) {
            if left < length {
                return Some(NepaliDay { year: year.year, month, day: left + 1 });
            }
            left -= length;
        }
        None
    }
}

const NEPALI_MONTHS: [&str; 12] = ["वैशाख", "जेठ", "असार", "साउन", "भदौ", "असोज", "कात्तिक", "मंसिर", "पुस", "माघ", "फागुन", "चैत"];
const NEPALI_MONTHS_LATIN: [&str; 12] =
    ["Baisakh", "Jestha", "Asar", "Shrawan", "Bhadra", "Ashwin", "Kartik", "Mangsir", "Poush", "Magh", "Falgun", "Chaitra"];
const ENGLISH_MONTHS: [&str; 12] =
    ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"];
const ENGLISH_MONTHS_NEPALI: [&str; 12] =
    ["जनवरी", "फेब्रुअरी", "मार्च", "अप्रिल", "मे", "जुन", "जुलाई", "अगस्ट", "सेप्टेम्बर", "अक्टोबर", "नोभेम्बर", "डिसेम्बर"];

fn nepali_digits(text: &str) -> String {
    text.chars().map(|c| c.to_digit(10).and_then(|digit| char::from_u32('०' as u32 + digit)).unwrap_or(c)).collect()
}

/// How a date shortcut writes the day. The names are part of the stored list.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "kebab-case")]
pub enum Format {
    BsWords,
    BsNumbers,
    BsLatinNumbers,
    BsLatinWords,
    AdWords,
    AdNumbers,
    AdNepaliWords,
}
impl Format {
    /// In the order the form shows them.
    pub const ALL: [Format; 7] = [
        Format::BsWords,
        Format::BsNumbers,
        Format::BsLatinNumbers,
        Format::BsLatinWords,
        Format::AdWords,
        Format::AdNumbers,
        Format::AdNepaliWords,
    ];
    pub fn nepali_calendar(self) -> bool {
        matches!(self, Format::BsWords | Format::BsNumbers | Format::BsLatinNumbers | Format::BsLatinWords)
    }
    /// `today` as this format writes it; none when the calendar table does not have it.
    pub fn text(self, today: Day) -> Option<String> {
        if !today.exists() {
            return None;
        }
        let (year, month, day) = if self.nepali_calendar() {
            let NepaliDay { year, month, day } = today.nepali()?;
            (year, month, day)
        } else {
            (today.year, today.month, today.day)
        };
        let name = |names: [&'static str; 12]| names[month as usize - 1];
        Some(match self {
            Format::BsWords => nepali_digits(&format!("{year} {} {day}", name(NEPALI_MONTHS))),
            Format::BsNumbers => nepali_digits(&format!("{year}/{month:02}/{day:02}")),
            Format::BsLatinNumbers => format!("{year}/{month:02}/{day:02}"),
            Format::BsLatinWords => format!("{day} {} {year}", name(NEPALI_MONTHS_LATIN)),
            Format::AdWords => format!("{day} {} {year}", name(ENGLISH_MONTHS)),
            Format::AdNumbers => format!("{year}-{month:02}-{day:02}"),
            Format::AdNepaliWords => nepali_digits(&format!("{day} {} {year}", name(ENGLISH_MONTHS_NEPALI))),
        })
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn day(year: u32, month: u32, day: u32) -> Day {
        Day { year, month, day }
    }
    fn nepali(year: u32, month: u32, date: u32) -> Option<(u32, u32, u32)> {
        day(year, month, date).nepali().map(|d| (d.year, d.month, d.day))
    }

    #[test]
    fn the_table_is_whole() {
        let years = table();
        assert_eq!((years[0].year, years.last().unwrap().year), (2070, 2083));
        for year in years {
            assert!(year.baisakh_1.exists());
            assert!(year.months.iter().all(|length| (29..=32).contains(length)), "{}", year.year);
            assert!([365, 366].contains(&year.months.iter().sum::<u32>()), "{}", year.year);
        }
        for pair in years.windows(2) {
            assert_eq!(pair[1].year, pair[0].year + 1);
            assert_eq!(pair[1].baisakh_1.number(), pair[0].baisakh_1.number() + pair[0].months.iter().sum::<u32>(), "{}", pair[1].year);
        }
    }

    #[test]
    fn both_sides_of_the_new_year() {
        assert_eq!(nepali(2024, 4, 12), Some((2080, 12, 30)));
        assert_eq!(nepali(2024, 4, 13), Some((2081, 1, 1)));
        assert_eq!(nepali(2025, 4, 13), Some((2081, 12, 31)));
        assert_eq!(nepali(2025, 4, 14), Some((2082, 1, 1)));
        assert_eq!(nepali(2026, 4, 13), Some((2082, 12, 30)));
        assert_eq!(nepali(2026, 4, 14), Some((2083, 1, 1)));
    }

    #[test]
    fn inside_a_year() {
        assert_eq!(nepali(2026, 12, 15), Some((2083, 8, 29)));
        assert_eq!(nepali(2026, 12, 16), Some((2083, 9, 1)));
        assert_eq!(nepali(2026, 12, 31), Some((2083, 9, 16)));
        assert_eq!(nepali(2027, 1, 1), Some((2083, 9, 17)));
        // A leap day: 29 February 2024 and the day after it.
        assert_eq!(nepali(2024, 2, 29), Some((2080, 11, 17)));
        assert_eq!(nepali(2024, 3, 1), Some((2080, 11, 18)));
    }

    #[test]
    fn no_date_outside_the_table() {
        assert_eq!(nepali(2013, 4, 13), None);
        assert_eq!(nepali(2013, 4, 14), Some((2070, 1, 1)));
        assert_eq!(nepali(2027, 4, 13), Some((2083, 12, 30)));
        assert_eq!(nepali(2027, 4, 14), None);
        assert_eq!(Format::BsWords.text(day(2027, 4, 14)), None);
        assert_eq!(Format::AdNumbers.text(day(2027, 4, 14)).as_deref(), Some("2027-04-14"));
    }

    #[test]
    fn impossible_days() {
        for value in [day(2026, 2, 30), day(2025, 2, 29), day(2026, 13, 1), day(2026, 0, 1), day(2026, 4, 31), day(2026, 1, 0), day(0, 1, 1)] {
            assert!(Format::ALL.iter().all(|format| format.text(value).is_none()), "{value:?}");
        }
    }

    #[test]
    fn every_format() {
        let texts = |value: Day| Format::ALL.map(|format| format.text(value).unwrap());
        assert_eq!(
            texts(day(2026, 12, 26)),
            ["२०८३ पुस ११", "२०८३/०९/११", "2083/09/11", "11 Poush 2083", "26 December 2026", "2026-12-26", "२६ डिसेम्बर २०२६"]
        );
        assert_eq!(
            texts(day(2026, 4, 18)),
            ["२०८३ वैशाख ५", "२०८३/०१/०५", "2083/01/05", "5 Baisakh 2083", "18 April 2026", "2026-04-18", "१८ अप्रिल २०२६"]
        );
    }
}
