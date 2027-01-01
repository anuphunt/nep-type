//! Offline swipe/glide decoding.
//!
//! The decoder is a small layout-agnostic SHARK2-style template matcher. Native keyboards pass
//! the touch path and their actual letter-key frames; this module returns ranked words and makes
//! every language decision. English mode ranks the English suggestion vocabulary here; the two
//! Nepali modes are in `nepali`.
use crate::english;
use serde_json::{json, Value};
use std::collections::HashMap;
use std::sync::OnceLock;

mod nepali;

const SAMPLES: usize = 32;
const MAX_RESULTS: usize = 10;
const MAX_POINTS: usize = 4096;
const NEAR_KEYS: usize = 3;
const LN_10: f64 = std::f64::consts::LN_10;

#[derive(Debug)]
struct LexEntry {
    key: String,
    form: &'static str,
    score: f64,
}

/// The English word list, with multi-word phrases and shorthand entries removed.
/// Every distinct spelling is kept, including forms sharing a normalized key
/// (`it's` alongside `its`, `we'll` alongside `well`). Repeated identical forms
/// keep the highest score.
fn lexicon() -> &'static [LexEntry] {
    static LEXICON: OnceLock<Vec<LexEntry>> = OnceLock::new();
    LEXICON.get_or_init(|| collect_lexicon(english::WORDS))
}

fn collect_lexicon(text: &'static str) -> Vec<LexEntry> {
    let mut entries: Vec<LexEntry> = Vec::new();
    let mut seen_forms: HashMap<&'static str, usize> = HashMap::new();
    for line in text.lines() {
        if line.starts_with('#') || line.is_empty() {
            continue;
        }
        let mut parts = line.split('\t');
        let (Some(form), Some(score)) = (parts.next(), parts.next()) else { continue };
        // A third column marks shorthand, reached only by typing its exact letters.
        if parts.next().is_some() {
            continue;
        }
        if form.chars().any(char::is_whitespace)
            || !form.chars().all(|c| c.is_ascii_alphabetic() || c == '\'' || c == '-')
        {
            continue;
        }
        let key = english::key(form);
        if key.len() < 2 || key.len() > 32 {
            continue;
        }
        let Ok(score) = score.parse::<f64>() else { continue };
        if let Some(&index) = seen_forms.get(form) {
            if score > entries[index].score {
                entries[index].score = score;
            }
            continue;
        }
        seen_forms.insert(form, entries.len());
        entries.push(LexEntry { key, form, score });
    }
    entries
}

#[derive(Clone, Copy)]
struct KeyGeom {
    center: [f64; 2],
}

struct IndexEntry {
    lex: u32,
    double: bool,
}

struct LayoutIndex {
    entries: Vec<IndexEntry>,
    /// Words grouped by first key and last key (`first * 26 + last`).
    buckets: Vec<Vec<u32>>,
}

/// One shared, layout-independent word index built once per process.
fn layout_index() -> &'static LayoutIndex {
    #[cfg(test)]
    nepali::tests::ENGLISH_LIST.with(|c| c.set(true));
    static INDEX: OnceLock<LayoutIndex> = OnceLock::new();
    INDEX.get_or_init(build_layout)
}

fn build_layout() -> LayoutIndex {
    let lex = lexicon();
    let mut entries = Vec::with_capacity(lex.len());
    let mut buckets = vec![Vec::new(); 26 * 26];
    for (index, entry) in lex.iter().enumerate() {
        let bytes = entry.key.as_bytes();
        let first = bytes[0] - b'a';
        let last = *bytes.last().unwrap() - b'a';
        // Entries with letters absent from the layout cannot be swiped on it.
        if bytes.iter().any(|b| !(b'a'..=b'z').contains(b)) {
            continue;
        }
        let mut collapsed = 0usize;
        let mut previous = u8::MAX;
        let mut double = false;
        for &b in bytes {
            let letter = b - b'a';
            if letter == previous {
                double = true;
            } else {
                collapsed += 1;
                previous = letter;
            }
        }
        if collapsed < 2 {
            continue;
        }
        let i = entries.len() as u32;
        entries.push(IndexEntry { lex: index as u32, double });
        buckets[first as usize * 26 + last as usize].push(i);
    }
    LayoutIndex { entries, buckets }
}

fn parse_float(value: &Value) -> Option<f64> {
    value.as_f64().filter(|v| v.is_finite())
}

fn parse_layout(request: &Value) -> Option<([KeyGeom; 26], f64)> {
    let values = request.get("keys")?.as_array()?;
    let mut keys: [Option<KeyGeom>; 26] = [None; 26];
    let mut width_sum = 0.0;
    let mut count = 0.0;
    for value in values {
        let letter = value.get("letter")?.as_str()?;
        let bytes = letter.as_bytes();
        if bytes.len() != 1 || !bytes[0].is_ascii_alphabetic() {
            continue;
        }
        let x = parse_float(&value["x"])?;
        let y = parse_float(&value["y"])?;
        let width = parse_float(&value["width"])?;
        let height = parse_float(&value["height"])?;
        if width <= 0.0 || height <= 0.0 {
            return None;
        }
        let index = (bytes[0].to_ascii_lowercase() - b'a') as usize;
        keys[index] = Some(KeyGeom { center: [x + width / 2.0, y + height / 2.0] });
        width_sum += width;
        count += 1.0;
    }
    if count == 0.0 {
        return None;
    }
    let mut result = [KeyGeom { center: [0.0, 0.0] }; 26];
    for (i, key) in keys.into_iter().enumerate() {
        result[i] = key?;
    }
    Some((result, width_sum / count))
}

fn parse_points(request: &Value) -> Vec<[f64; 2]> {
    let Some(values) = request.get("points").and_then(|v| v.as_array()) else { return vec![] };
    let mut points: Vec<[f64; 2]> = Vec::with_capacity(values.len().min(512));
    for value in values.iter().take(MAX_POINTS) {
        let (x, y) = if let Some(pair) = value.as_array() {
            if pair.len() < 2 {
                continue;
            }
            let Some(x) = parse_float(&pair[0]) else { continue };
            let Some(y) = parse_float(&pair[1]) else { continue };
            (x, y)
        } else {
            let Some(x) = parse_float(&value["x"]) else { continue };
            let Some(y) = parse_float(&value["y"]) else { continue };
            (x, y)
        };
        if points.last().is_some_and(|last| {
            let dx = last[0] - x;
            let dy = last[1] - y;
            dx * dx + dy * dy < 1e-4
        }) {
            continue;
        }
        points.push([x, y]);
    }
    points
}

fn path_length(points: &[[f64; 2]]) -> f64 {
    points
        .windows(2)
        .map(|pair| {
            let dx = pair[1][0] - pair[0][0];
            let dy = pair[1][1] - pair[0][1];
            (dx * dx + dy * dy).sqrt()
        })
        .sum()
}

/// Arc-length resampling to exactly `count` points.
fn resample(points: &[[f64; 2]], count: usize) -> Vec<[f64; 2]> {
    if points.is_empty() {
        return vec![[0.0, 0.0]; count];
    }
    if points.len() == 1 {
        return vec![points[0]; count];
    }
    let total = path_length(points);
    if total <= 1e-9 {
        return vec![points[0]; count];
    }
    let mut out = Vec::with_capacity(count);
    let step = total / (count.saturating_sub(1).max(1)) as f64;
    let mut segment = 0usize;
    let mut traveled = 0.0;
    let mut segment_len = distance(points[0], points[1]);
    for i in 0..count {
        let target = (i as f64 * step).min(total);
        while segment + 2 < points.len() && traveled + segment_len < target {
            traveled += segment_len;
            segment += 1;
            segment_len = distance(points[segment], points[segment + 1]);
        }
        let t = if segment_len > 1e-12 { ((target - traveled) / segment_len).clamp(0.0, 1.0) } else { 0.0 };
        let a = points[segment];
        let b = points[segment + 1];
        out.push([a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t]);
    }
    out
}

fn distance(a: [f64; 2], b: [f64; 2]) -> f64 {
    let dx = a[0] - b[0];
    let dy = a[1] - b[1];
    (dx * dx + dy * dy).sqrt()
}

fn nearest_keys(point: [f64; 2], centers: &[[f64; 2]; 26], count: usize) -> Vec<u8> {
    let mut ranked: Vec<(f64, u8)> = centers
        .iter()
        .enumerate()
        .map(|(i, center)| {
            let dx = point[0] - center[0];
            let dy = point[1] - center[1];
            (dx * dx + dy * dy, i as u8)
        })
        .collect();
    ranked.sort_by(|a, b| a.0.total_cmp(&b.0).then(a.1.cmp(&b.1)));
    ranked.into_iter().take(count).map(|(_, key)| key).collect()
}

/// A word template through the key centres in key-width units. Repeated keys can collapse
/// to one point (the short word) or trace a small loop (the doubled-letter word).
fn template_path(key: &str, centers: &[[f64; 2]; 26], duplicate_loop: bool) -> Vec<[f64; 2]> {
    let mut points = Vec::with_capacity(key.len() * 4);
    let mut previous = u8::MAX;
    for b in key.bytes() {
        let letter = b - b'a';
        let center = centers[letter as usize];
        if duplicate_loop && letter == previous {
            let r = 0.25;
            points.push([center[0] + r, center[1]]);
            points.push([center[0] + r, center[1] - r]);
            points.push([center[0] - r, center[1] - r]);
            points.push([center[0] - r, center[1] + r]);
            points.push([center[0] + r, center[1] + r]);
            points.push(center);
        } else {
            points.push(center);
        }
        previous = letter;
    }
    points
}

fn normalized_shape(points: &[[f64; 2]]) -> Vec<[f64; 2]> {
    let mut cx = 0.0;
    let mut cy = 0.0;
    for point in points {
        cx += point[0];
        cy += point[1];
    }
    let n = points.len().max(1) as f64;
    cx /= n;
    cy /= n;
    let mut min_x = f64::INFINITY;
    let mut max_x = f64::NEG_INFINITY;
    let mut min_y = f64::INFINITY;
    let mut max_y = f64::NEG_INFINITY;
    for point in points {
        min_x = min_x.min(point[0]);
        max_x = max_x.max(point[0]);
        min_y = min_y.min(point[1]);
        max_y = max_y.max(point[1]);
    }
    let scale = (max_x - min_x).max(max_y - min_y).max(0.5);
    points.iter().map(|point| [(point[0] - cx) / scale, (point[1] - cy) / scale]).collect()
}

fn shape_distance(a: &[[f64; 2]], b: &[[f64; 2]]) -> f64 {
    let pa = normalized_shape(a);
    let pb = normalized_shape(b);
    let mut sum = 0.0;
    for (x, y) in pa.iter().zip(pb.iter()) {
        sum += distance(*x, *y);
    }
    sum / pa.len() as f64
}

fn location_distance(gesture: &[[f64; 2]], template: &[[f64; 2]]) -> f64 {
    let n = gesture.len();
    let mid = (n.saturating_sub(1)) as f64 / 2.0;
    let mut weighted = 0.0;
    let mut total = 0.0;
    for (i, (a, b)) in gesture.iter().zip(template.iter()).enumerate() {
        let offset = ((i as f64 - mid) / mid.max(1.0)).abs();
        let weight = 1.0 + 3.0 * offset * offset;
        weighted += weight * distance(*a, *b);
        total += weight;
    }
    weighted / total.max(1.0)
}

/// What a frequency score, ten times a base ten logarithm, adds to a word.
fn prior(score: f64) -> f64 {
    0.16 * score * LN_10 / 10.0
}

/// How well the gesture follows the template, on top of `prior`.
fn score_path(gesture: &[[f64; 2]], gesture_len: f64, template: &[[f64; 2]], prior: f64) -> f64 {
    let template_len = path_length(template);
    if template_len <= 1e-6 {
        return f64::NEG_INFINITY;
    }
    let sampled = resample(template, SAMPLES);
    let shape = shape_distance(gesture, &sampled);
    let location = location_distance(gesture, &sampled);
    let sigma_shape = 0.30;
    let sigma_location = 0.50;
    let ratio = (gesture_len / template_len).max(1e-3).ln();
    prior
        - 0.5 * (shape / sigma_shape).powi(2)
        - 0.5 * (location / sigma_location).powi(2)
        - 0.25 * ratio * ratio
}

fn parse_case(request: &Value) -> english::Case {
    match request.get("case").and_then(Value::as_str) {
        Some("title") => english::Case::Title,
        Some("upper") => english::Case::Upper,
        _ => english::Case::Lower,
    }
}

/// The typing mode a swipe request is for: 0 Nepali + EN, 1 English, 2 All Nepali. A request
/// without one is English, as before the Nepali modes could swipe; any other value is None.
fn swipe_mode(request: &Value) -> Option<u8> {
    match request.get("mode") {
        None => Some(1),
        Some(mode) => mode.as_u64().filter(|m| *m <= 2).map(|m| m as u8),
    }
}

/// Build the word lists of the mode before the first swipe so the first decode stays quick.
pub fn warm(request: &Value) -> Value {
    let Some((_keys, kw)) = parse_layout(request) else { return json!({"ready": false}) };
    let Some(mode) = swipe_mode(request).filter(|_| kw > 0.0) else { return json!({"ready": false}) };
    if mode != 2 {
        layout_index();
    }
    if mode != 1 {
        let (words, bytes) = nepali::warm();
        return json!({"ready": true, "words": words, "indexBytes": bytes});
    }
    json!({"ready": true, "words": layout_index().entries.len()})
}

/// A touch path ready to be compared with words, in key-width units.
struct Gesture {
    sampled: Vec<[f64; 2]>,
    length: f64,
    centers: [[f64; 2]; 26],
    start_keys: Vec<u8>,
    end_keys: Vec<u8>,
}

impl Gesture {
    /// None for a malformed layout and for a path too short to be a glide.
    fn parse(request: &Value) -> Option<Gesture> {
        let (keys, kw) = parse_layout(request).filter(|(_, kw)| *kw > 0.0)?;
        let raw = parse_points(request);
        if raw.len() < 2 {
            return None;
        }
        let length = path_length(&raw) / kw;
        if length < 0.75 {
            return None;
        }
        // Convert the touch path to key-width units; the template centres use the same units.
        let points: Vec<[f64; 2]> = raw.iter().map(|p| [p[0] / kw, p[1] / kw]).collect();
        let mut centers = [[0.0; 2]; 26];
        for (i, key) in keys.iter().enumerate() {
            centers[i] = [key.center[0] / kw, key.center[1] / kw];
        }
        Some(Gesture {
            sampled: resample(&points, SAMPLES),
            length,
            start_keys: nearest_keys(points[0], &centers, NEAR_KEYS),
            end_keys: nearest_keys(*points.last().unwrap(), &centers, NEAR_KEYS),
            centers,
        })
    }
    /// The first and last key pairs a word may have, as places in a bucket list.
    fn buckets(&self) -> impl Iterator<Item = usize> + '_ {
        self.start_keys.iter().flat_map(|&start| self.end_keys.iter().map(move |&end| start as usize * 26 + end as usize))
    }
    /// The best score for a word written with `key`; `double` when a letter repeats in it.
    fn score(&self, key: &str, double: bool, prior: f64) -> f64 {
        let collapsed = template_path(key, &self.centers, false);
        let mut best = f64::NEG_INFINITY.max(score_path(&self.sampled, self.length, &collapsed, prior));
        if double {
            let looped = template_path(key, &self.centers, true);
            best = best.max(score_path(&self.sampled, self.length, &looped, prior));
        }
        best
    }
    /// Every English word that starts and ends near the gesture, best first.
    fn english(&self) -> Vec<(f64, &'static LexEntry)> {
        let layout = layout_index();
        let mut candidates: Vec<u32> = self.buckets().flat_map(|b| layout.buckets[b].iter().copied()).collect();
        candidates.sort_unstable();
        candidates.dedup();
        let lex = lexicon();
        let mut ranked: Vec<(f64, &'static LexEntry)> = Vec::with_capacity(candidates.len());
        for id in candidates {
            let meta = &layout.entries[id as usize];
            let entry = &lex[meta.lex as usize];
            let score = self.score(&entry.key, meta.double, prior(entry.score));
            if score.is_finite() {
                ranked.push((score, entry));
            }
        }
        ranked.sort_by(|a, b| b.0.total_cmp(&a.0).then(a.1.form.cmp(b.1.form)));
        ranked
    }
}

/// Decode a swipe path against the active layout: `candidates` in English mode, `choices` with
/// the Roman spelling of each in the Nepali modes. Anything unusable gives an empty list.
pub fn decode(request: &Value) -> Value {
    match swipe_mode(request) {
        Some(1) => {}
        Some(mode) => return json!({"choices": nepali::decode(request, mode)}),
        None => return json!({"candidates": [], "choices": []}),
    }
    let Some(gesture) = Gesture::parse(request) else { return json!({"candidates": []}) };
    let case = parse_case(request);
    let mut out: Vec<String> = Vec::new();
    for (_, entry) in gesture.english() {
        let value = english::written(entry.form, case);
        if !out.contains(&value) {
            out.push(value);
            if out.len() == MAX_RESULTS {
                break;
            }
        }
    }
    json!({"candidates": out})
}

#[cfg(test)]
mod tests {
    use super::*;

    fn qwerty() -> Value {
        // Three staggered rows on a 390-wide keyboard, in view pixels.
        let rows = ["qwertyuiop", "asdfghjkl", "zxcvbnm"];
        let offsets = [0.5, 5.5, 14.5];
        let mut keys = Vec::new();
        for (row, letters) in rows.iter().enumerate() {
            for (col, letter) in letters.chars().enumerate() {
                keys.push(json!({
                    "letter": letter.to_string(),
                    "x": offsets[row] * 36.0 + col as f64 * 36.0,
                    "y": 8.0 + row as f64 * 54.0,
                    "width": 32.0,
                    "height": 43.0,
                }));
            }
        }
        json!({"keys": keys, "case": "lower"})
    }

    pub(super) fn center(request: &Value, letter: char) -> [f64; 2] {
        for key in request["keys"].as_array().unwrap() {
            if key["letter"].as_str() == Some(&letter.to_string()) {
                let x = key["x"].as_f64().unwrap() + key["width"].as_f64().unwrap() / 2.0;
                let y = key["y"].as_f64().unwrap() + key["height"].as_f64().unwrap() / 2.0;
                return [x, y];
            }
        }
        panic!("missing key {letter}");
    }

    fn swipe(word: &str, case: &str) -> Vec<String> {
        let mut request = qwerty();
        request["case"] = json!(case);
        let mut points = Vec::new();
        let mut previous: Option<char> = None;
        for letter in word.chars() {
            let c = center(&request, letter);
            if previous == Some(letter) {
                let r = 8.0;
                points.push(json!([c[0] + r, c[1]]));
                points.push(json!([c[0] + r, c[1] - r]));
                points.push(json!([c[0] - r, c[1] - r]));
                points.push(json!([c[0] - r, c[1] + r]));
                points.push(json!([c[0] + r, c[1] + r]));
                points.push(json!([c[0], c[1]]));
            } else {
                points.push(json!([c[0], c[1]]));
            }
            previous = Some(letter);
        }
        request["points"] = json!(points);
        decode(&request)["candidates"].as_array().unwrap().iter().map(|v| v.as_str().unwrap().to_string()).collect()
    }

    /// tests/fixtures/english-swipe.json was recorded before the Nepali modes could swipe.
    #[test]
    fn english_mode_answers_as_before() {
        let recorded: Value = serde_json::from_str(include_str!("../tests/fixtures/english-swipe.json")).unwrap();
        for swipe in recorded["swipes"].as_array().unwrap() {
            let mut request = json!({"keys": recorded["keys"], "points": swipe["points"], "case": swipe["case"]});
            let expected = json!({"candidates": swipe["candidates"]});
            assert_eq!(decode(&request), expected);
            request["mode"] = json!(1);
            assert_eq!(decode(&request), expected);
        }
    }

    #[test]
    fn ideal_swipes_find_common_words() {
        for word in ["hello", "world", "computer", "keyboard", "about"] {
            let found = swipe(word, "lower");
            assert!(found.iter().take(3).any(|v| v == word), "{word}: {found:?}");
        }
        let nepal = swipe("nepal", "lower");
        assert!(nepal.iter().take(3).any(|v| v == "Nepal"), "{nepal:?}");
    }

    #[test]
    fn repeated_letters_and_contractions() {
        let too = swipe("too", "lower");
        assert!(too.iter().take(3).any(|v| v == "too"), "{too:?}");
        let dont = swipe("dont", "lower");
        assert!(dont.iter().take(3).any(|v| v == "don't"), "{dont:?}");
    }

    #[test]
    fn repeated_forms_keep_highest_score() {
        let entries = collect_lexicon("world\t20\nworld\t90\nworld\t55\n");
        assert_eq!(entries.len(), 1);
        assert_eq!(entries[0].form, "world");
        assert_eq!(entries[0].score, 90.0);
    }

    #[test]
    fn shared_key_forms_remain_candidates() {
        for (path, plain, contraction) in [
            ("its", "its", "it's"),
            ("well", "well", "we'll"),
            ("were", "were", "we're"),
            ("hell", "hell", "he'll"),
            ("shell", "shell", "she'll"),
        ] {
            let found = swipe(path, "lower");
            assert!(found.iter().take(10).any(|v| v == plain), "{path} plain: {found:?}");
            assert!(found.iter().take(10).any(|v| v == contraction), "{path} contraction: {found:?}");
        }
    }

    #[test]
    fn applies_keyboard_case() {
        assert!(swipe("hello", "title").iter().take(3).any(|v| v == "Hello"));
        assert!(swipe("hello", "upper").iter().take(3).any(|v| v == "HELLO"));
        assert!(swipe("iphone", "lower").iter().take(5).any(|v| v == "iPhone"));
        assert!(swipe("iphone", "title").iter().take(5).any(|v| v == "iPhone"));
        assert!(swipe("nepal", "upper").iter().take(5).any(|v| v == "NEPAL"));
    }

    #[test]
    fn warm_prepares_layout_for_same_geometry() {
        let request = qwerty();
        let warmed = warm(&request);
        assert_eq!(warmed["ready"], true);
        assert!(warmed["words"].as_u64().unwrap() > 40_000);
        assert!(!swipe("world", "lower").is_empty());
        assert_eq!(warm(&json!({"keys": []}))["ready"], false);
    }

    #[test]
    fn rejects_too_short_or_empty_path() {
        let mut request = qwerty();
        request["points"] = json!([[20.0, 20.0], [21.0, 21.0]]);
        assert!(decode(&request)["candidates"].as_array().unwrap().is_empty());
        request["points"] = json!([]);
        assert!(decode(&request)["candidates"].as_array().unwrap().is_empty());
        request["points"] = json!([[20.0, 20.0], [20.0, 20.0]]);
        assert!(decode(&request)["candidates"].as_array().unwrap().is_empty());
    }

    #[test]
    fn malformed_geometry_and_points_fail_safely() {
        assert_eq!(warm(&json!({"keys": []}))["ready"], false);
        assert_eq!(warm(&json!({"keys": [{"letter": "a", "x": 0.0, "y": 0.0, "width": 0.0, "height": 10.0}]}))["ready"], false);
        assert_eq!(warm(&json!({"keys": [{"letter": "a", "x": 0.0, "y": 0.0, "width": 10.0}]}))["ready"], false);
        let mut request = qwerty();
        request["keys"] = json!([{"letter": "a", "x": 0.0, "y": 0.0, "width": 30.0, "height": 40.0}]);
        request["points"] = json!([[10.0, 10.0], [40.0, 10.0]]);
        assert!(decode(&request)["candidates"].as_array().unwrap().is_empty());
        let mut request = qwerty();
        request["points"] = json!([[10.0, 10.0], ["bad", 10.0], [50.0, 50.0]]);
        let first = decode(&request);
        assert!(first["candidates"].is_array());
        request["points"] = json!([[10.0, 10.0], [50.0, 50.0]]);
        request["case"] = json!(42);
        assert!(decode(&request)["candidates"].is_array());
    }

    #[test]
    fn decoding_is_deterministic_across_repeated_and_parallel_calls() {
        let request = qwerty();
        let mut first = request.clone();
        let mut second = request.clone();
        let mut points = Vec::new();
        for letter in "world".chars() {
            let center = center(&request, letter);
            points.push(json!([center[0], center[1]]));
        }
        first["points"] = json!(points);
        second["points"] = json!(points);
        let expected = decode(&first);
        assert_eq!(expected, decode(&second));
        let handles: Vec<_> = (0..4).map(|_| {
            let request = first.clone();
            std::thread::spawn(move || decode(&request))
        }).collect();
        for handle in handles {
            assert_eq!(handle.join().unwrap(), expected);
        }
    }
}
