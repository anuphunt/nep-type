//! Signs word file content from standard input with the key only test builds accept, for tests
//! outside Rust: cargo run --example sign_test_words < content.json > words.txt
use std::io::{Read, Write};

fn main() -> std::io::Result<()> {
    let mut content = Vec::new();
    std::io::stdin().read_to_end(&mut content)?;
    std::io::stdout().write_all(&neptype_engine::words::sign_for_tests(&content))
}
