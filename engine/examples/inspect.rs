//! Show where each suggestion for a Roman word comes from.
//!     cargo run --release --example inspect -- samaj nagarik
use neptype_engine::{core, dictionary::Dictionaries, fallback};

fn main() {
    let d = Dictionaries::shared();
    for word in std::env::args().skip(1) {
        let key = word.to_lowercase();
        println!("{word}");
        println!("  reviewed:    {:?}", d.lexicon.get(&key));
        println!("  intentional: {:?}", d.intentional(&key));
        println!("  english:     common {} known {} english_common {}", d.common.contains(&key), d.known(&key), d.english_common(&key));
        println!("  inventory:   {:?}", fallback::known(&key, 5));
        println!("  readings:    {:?}", fallback::raw(&key, 5));
        println!("  candidates:  {:?}", core::candidates(&word));
    }
}
