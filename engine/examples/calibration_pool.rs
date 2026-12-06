//! Dump candidate pools for reviewed dictionary entries, to calibrate fallback::WEIGHTS
//! without the test sets. For every Nth reviewed Roman key it prints the reviewed first
//! spelling and each candidate the ranking would see if that entry did not exist.
//!     cargo run --release --example calibration_pool -- 10 > pools.jsonl
//! With "-" it reads "roman<TAB>nepali" lines from stdin instead (the synthetic dev set
//! from evaluation/wordlist/devset.py) and keeps reviewed entries in the output.
use neptype_engine::{core, dictionary::Dictionaries, fallback};
use serde_json::json;

fn main() {
    let arg = std::env::args().nth(1).unwrap_or_else(|| "10".into());
    let d = Dictionaries::shared();
    let pairs: Vec<(String, String)> = if arg == "-" {
        std::io::stdin()
            .lines()
            .map_while(Result::ok)
            .filter(|l| !l.starts_with('#'))
            .filter_map(|l| {
                let mut parts = l.split('\t');
                Some((parts.next()?.to_string(), parts.next()?.to_string()))
            })
            .collect()
    } else {
        let every: usize = arg.parse().unwrap_or(10);
        let mut keys: Vec<&String> = d.lexicon.keys().collect();
        keys.sort();
        keys.into_iter()
            .step_by(every)
            .filter_map(|k| Some((k.clone(), d.lexicon[k].first()?.clone())))
            .collect()
    };
    for (key, target) in &pairs {
        let key = &key.to_lowercase();
        if !core::native(target) || key.len() < 2 || !key.bytes().all(|b| b.is_ascii_lowercase()) {
            continue;
        }
        let generated = d.intentional(key);
        let mut pool: Vec<serde_json::Value> = Vec::new();
        let mut seen = std::collections::HashSet::new();
        for (cost, w, count) in fallback::trusted(key, 10) {
            seen.insert(w.clone());
            pool.push(json!({"w": w, "cost": cost, "count": count, "gen": generated.contains(&w)}));
        }
        if let Some((cost, w)) = fallback::raw(key, 1).into_iter().next() {
            if seen.insert(w.clone()) {
                pool.push(json!({"w": w, "cost": cost, "count": d.frequency(&w), "gen": generated.contains(&w), "raw": true}));
            }
        }
        for (rank, g) in generated.iter().enumerate() {
            if seen.insert(g.clone()) {
                pool.push(json!({"w": g, "cost": fallback::reading_cost(key, g), "count": d.frequency(g), "gen": true, "genRank": rank}));
            }
        }
        let old = core::candidates(key).into_iter().find(|c| core::native(c));
        let reviewed = d.lexicon.get(key).cloned().unwrap_or_default();
        println!("{}", json!({"key": key, "target": target, "targetCount": d.frequency(target),
            "reviewed": reviewed, "generated": generated, "old": old, "pool": pool}));
    }
}
