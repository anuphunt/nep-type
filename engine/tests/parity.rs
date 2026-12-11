use serde_json::Value;
#[test]
fn standalone_dictionary_behavior() {
    let corpus = include_str!("../../shared/fixtures/standalone-baseline.jsonl");
    let mut count = 0;
    for line in corpus.lines() {
        let case: Value = serde_json::from_str(line).unwrap();
        let mut actual = neptype_engine::dispatch(&case["request"]).unwrap();
        if case["request"]["op"] == "session" {
            actual = serde_json::json!({"trace":actual["trace"]});
        }
        assert_eq!(
            actual, case["expected"],
            "Case {}: {}",
            count, case["request"]
        );
        count += 1;
    }
    assert!(count > 2000);
    eprintln!("Verified {count} standalone dictionary behavior cases");
}
#[test]
fn dictionary_integrity() {
    use sha2::{Digest, Sha256};
    // The shipped container must carry the identity of the canonical pack and
    // expose the same uncompressed length.
    let source = std::fs::read(concat!(env!("CARGO_MANIFEST_DIR"), "/data/neptype.source.pack")).unwrap();
    assert_eq!(&Sha256::digest(&source[40..])[..], &source[8..40]);
    let data = neptype_engine::dictionary::PACK;
    assert_eq!(&data[8..40], &source[8..40]);
    let header = neptype_engine::packed::header(data).expect("valid container");
    assert_eq!(header.raw_len, source.len());
}
