#!/bin/bash
# Regenerate shared/fixtures/standalone-baseline.jsonl from the current engine and list
# the cases whose "output" differs from main. Read that list before accepting a change.
set -euo pipefail
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
export PATH="$HOME/.cargo/bin:$PATH"
test_file="$root/engine/tests/zz_regenerate_baseline.rs"
trap 'rm -f "$test_file"' EXIT
cat > "$test_file" <<'RS'
use serde_json::Value;
#[test]
fn regenerate() {
    let path = concat!(env!("CARGO_MANIFEST_DIR"), "/../shared/fixtures/standalone-baseline.jsonl");
    let corpus = std::fs::read_to_string(path).unwrap();
    let mut out = String::new();
    for line in corpus.lines() {
        let mut case: Value = serde_json::from_str(line).unwrap();
        let mut actual = neptype_engine::dispatch(&case["request"]).unwrap();
        if case["request"]["op"] == "session" {
            actual = serde_json::json!({"trace": actual["trace"]});
        }
        case["expected"] = actual;
        out.push_str(&serde_json::to_string(&case).unwrap());
        out.push('\n');
    }
    std::fs::write(path, out).unwrap();
}
RS
cargo test --manifest-path "$root/engine/Cargo.toml" --locked --release --test zz_regenerate_baseline -q 2>&1 | tail -2
python3 - "$root" <<'PY'
import json, subprocess, sys
root = sys.argv[1]
old = subprocess.run(["git", "-C", root, "show", "main:shared/fixtures/standalone-baseline.jsonl"], capture_output=True, text=True, check=True).stdout.splitlines()
new = open(f"{root}/shared/fixtures/standalone-baseline.jsonl", encoding="utf8").read().splitlines()
changed = 0
for a, b in zip(old, new):
    a, b = json.loads(a), json.loads(b)
    if a["expected"].get("output") != b["expected"].get("output"):
        changed += 1
        print(f'{a["request"].get("mode")} {a["request"].get("source")!r}: {a["expected"].get("output")!r} -> {b["expected"].get("output")!r}')
print(f"{changed} of {len(new)} outputs differ from main")
PY
