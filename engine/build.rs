//! Records the size and SHA-256 of data/translit.model, so a build that maps the model
//! from a file (`external-model`) can tell that the file is the one it was built with.
use sha2::{Digest, Sha256};
fn main() {
    println!("cargo:rerun-if-changed=data/translit.model");
    if std::env::var_os("CARGO_FEATURE_EXTERNAL_MODEL").is_none() {
        return;
    }
    let model = std::fs::read("data/translit.model").expect("data/translit.model");
    let hash: String = Sha256::digest(&model).iter().map(|b| format!("{b:02x}")).collect();
    println!("cargo:rustc-env=NEPTYPE_MODEL_BYTES={}", model.len());
    println!("cargo:rustc-env=NEPTYPE_MODEL_SHA256={hash}");
}
