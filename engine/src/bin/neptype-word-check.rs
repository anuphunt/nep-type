//! Checks word files the way the engine does when an app saves one, for CI and
//! scripts/word-update.py. Not shipped. A normal `cargo build` accepts only the keys in
//! data/word-update-keys.txt; tests and examples also accept the test key, so this is neither.
//!
//! Prints one JSON line for each file and fails when any is refused.

#[cfg(not(target_arch = "wasm32"))]
fn main() -> std::process::ExitCode {
    use neptype_engine::words::{compatibility, inspect, signed_by};
    let mut failed = false;
    for path in std::env::args().skip(1) {
        let checked = std::fs::read(&path)
            .map_err(|e| e.to_string())
            .and_then(|data| Ok((inspect(&data).map_err(|e| e.to_string())?, signed_by(&data))));
        failed |= checked.is_err();
        println!("{}", match checked {
            Ok((revision, key)) => serde_json::json!({"file": path, "compatibility": compatibility(), "revision": revision, "key": key}),
            Err(refused) => serde_json::json!({"file": path, "refused": refused}),
        });
    }
    std::process::ExitCode::from(failed as u8)
}
#[cfg(target_arch = "wasm32")]
fn main() {}
