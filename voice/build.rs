//! Reads vendor/manifest.json: compiles in the model's identity and picks how this target
//! gets the speech runtime. "static" links the pinned archive, "shared" opens the pinned
//! library when the model is loaded, and a target the manifest does not name is a stub.
//! NEPTYPE_VOICE_STUB=1 makes the stub for any target, for a build without voice typing.
use serde_json::Value;
use sha2::{Digest, Sha256};
use std::{env, fs, path::PathBuf};

fn text(value: &Value) -> &str {
    value.as_str().expect("voice/vendor/manifest.json: a text field is missing")
}

fn main() {
    println!("cargo:rustc-check-cfg=cfg(runtime, values(\"static\", \"shared\", \"stub\"))");
    println!("cargo:rerun-if-changed=vendor/manifest.json");
    println!("cargo:rerun-if-env-changed=NEPTYPE_VOICE_STUB");
    let root = PathBuf::from(env::var("CARGO_MANIFEST_DIR").unwrap());
    let manifest: Value =
        serde_json::from_str(&fs::read_to_string(root.join("vendor/manifest.json")).expect("voice/vendor/manifest.json"))
            .expect("voice/vendor/manifest.json is not JSON");
    let model = &manifest["model"];
    // One runtime is implemented. A model for another one needs code, not only a new pin.
    assert_eq!(text(&model["runtime"]), text(&manifest["runtime"]["name"]), "the model needs a different runtime");
    assert_eq!(model["sample_rate"], 16000, "the audio preparation gives 16 kHz");
    println!("cargo:rustc-env=VOICE_MODEL_ID={}@{}", text(&model["id"]), text(&model["revision"]));
    println!("cargo:rustc-env=VOICE_MODEL_BYTES={}", model["file"]["size"]);
    println!("cargo:rustc-env=VOICE_MODEL_SHA256={}", text(&model["file"]["sha256"]));
    println!("cargo:rustc-env=VOICE_LANGUAGE={}", text(&model["language"]));

    let target = env::var("TARGET").unwrap();
    println!("cargo:rustc-env=VOICE_TARGET={target}");
    let entry = &manifest["runtime"]["targets"][&target];
    let mut library_hash = "";
    let stub = env::var("NEPTYPE_VOICE_STUB").is_ok_and(|value| value == "1");
    let kind = match entry["link"].as_str().filter(|_| !stub) {
        Some("static") => {
            let folder = root.join("../build/voice-runtime").join(&target);
            let archive = folder.join("libcactus.a");
            println!("cargo:rerun-if-changed={}", archive.display());
            let bytes = fs::read(&archive).unwrap_or_else(|_| {
                panic!("the speech runtime is not staged: run python3 scripts/fetch-voice-runtime.py --target {target}")
            });
            let hash: String = Sha256::digest(&bytes).iter().map(|b| format!("{b:02x}")).collect();
            assert_eq!(hash, text(&entry["archive"]["sha256"]), "{} is not the pinned file", archive.display());
            println!("cargo:rustc-link-search=native={}", folder.display());
            println!("cargo:rustc-link-lib=static=cactus");
            if target.contains("android") {
                println!("cargo:rustc-link-lib=static=c++_static");
                println!("cargo:rustc-link-lib=static=c++abi");
            } else {
                println!("cargo:rustc-link-lib=c++");
            }
            "static"
        }
        Some("shared") => {
            library_hash = text(&entry["library"]["sha256"]);
            "shared"
        }
        _ => "stub",
    };
    println!("cargo:rustc-env=VOICE_LIBRARY_SHA256={library_hash}");
    println!("cargo:rustc-cfg=runtime=\"{kind}\"");
}
