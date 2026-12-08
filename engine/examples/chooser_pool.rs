//! Dump every candidate the engine can produce for a Roman word, with the facts the
//! first-choice ranking can use (reading cost, word-list counts, where it came from).
//! Reads "roman<TAB>nepali[|nepali...]" lines from stdin and prints one JSON object per
//! line, to fit and check the ranking away from the engine.
//!     cargo run --release --example chooser_pool < pairs.tsv > pools.jsonl
use neptype_engine::{core, dictionary::Dictionaries, fallback};
use serde_json::json;
use std::collections::HashMap;

fn main() {
    let d = Dictionaries::shared();
    for line in std::io::stdin().lines().map_while(Result::ok) {
        if line.starts_with('#') {
            continue;
        }
        let mut parts = line.split('\t');
        let Some(key) = parts.next().map(str::to_lowercase) else { continue };
        let targets: Vec<&str> = parts.next().unwrap_or("").split('|').filter(|t| !t.is_empty()).collect();
        if key.len() < 2 || key.len() > 40 || !key.bytes().all(|b| b.is_ascii_lowercase()) {
            continue;
        }
        let mut pool: Vec<(String, HashMap<&str, serde_json::Value>)> = Vec::new();
        let mut add = |w: String, tag: &'static str, value: serde_json::Value| {
            if let Some((_, facts)) = pool.iter_mut().find(|(word, _)| word == &w) {
                facts.entry(tag).or_insert(value);
            } else {
                pool.push((w, HashMap::from([(tag, value)])));
            }
        };
        add(core::phonetic(&key), "plain", json!(true));
        for (rank, (cost, w)) in fallback::raw(&key, 5).into_iter().enumerate() {
            add(w.clone(), "raw", json!(rank));
            add(w, "cost", json!(cost));
        }
        for (rank, (cost, w)) in fallback::known(&key, 8).into_iter().enumerate() {
            add(w.clone(), "known", json!(rank));
            add(w, "cost", json!(cost));
        }
        for (rank, (cost, w, _)) in fallback::trusted(&key, 10).into_iter().enumerate() {
            add(w.clone(), "trusted", json!(rank));
            add(w, "cost", json!(cost));
        }
        if let Some(w) = fallback::compound(&key) {
            add(w, "compound", json!(true));
        }
        for (rank, w) in d.intentional(&key).into_iter().enumerate() {
            add(w, "generated", json!(rank));
        }
        for (rank, w) in d.typos(&key).into_iter().take(5).enumerate() {
            add(w, "typo", json!(rank));
        }
        if let Some(w) = neptype_engine::dictionary::english_nepali(&key) {
            add(w.to_string(), "loan", json!(true));
        }
        let model = neptype_engine::translit::Model::shared();
        let best = model.map(|m| m.decode(&key, 16, 8)).unwrap_or_default();
        for (rank, (_, w)) in best.iter().enumerate() {
            add(w.clone(), "model", json!(rank));
        }
        for t in &targets {
            add(t.to_string(), "target", json!(true));
        }
        let pool: Vec<serde_json::Value> = pool
            .into_iter()
            .map(|(w, mut facts)| {
                if !facts.contains_key("cost") {
                    if let Some(cost) = fallback::reading_cost(&key, &w) {
                        facts.insert("cost", json!(cost));
                    }
                }
                let m = best.iter().find(|(_, word)| word == &w).map(|(score, _)| *score).or_else(|| model.and_then(|m| m.score(&key, &w)));
                if let Some(m) = m {
                    facts.insert("m", json!(m as f64 / neptype_engine::translit::SCALE));
                }
                facts.insert("stem", json!(fallback::stem_count(&w)));
                facts.insert("count", json!(d.frequency(&w)));
                facts.insert("spelled", json!(d.spelled(&w)));
                facts.insert("w", json!(w));
                json!(facts)
            })
            .collect();
        println!(
            "{}",
            json!({
                "key": key,
                "targets": targets,
                "reviewed": d.lexicon.get(&key).cloned().unwrap_or_default(),
                "english": d.known(&key),
                "englishCommon": d.english_common(&key),
                "base": core::base(&key),
                "candidates": core::candidates(&key),
                "pool": pool,
            })
        );
    }
}
