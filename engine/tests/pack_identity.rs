//! The dictionary pack check used when Android maps the pack from its asset pack.
#![cfg(not(feature = "external-pack"))]
use neptype_engine::dictionary::{pack_matches_manifest, PACK};

#[test]
fn only_the_manifest_pack_is_accepted() {
    assert!(pack_matches_manifest(PACK));
    assert!(!pack_matches_manifest(&PACK[..PACK.len() - 1]));
    assert!(!pack_matches_manifest(&[]));
    let mut other = PACK[..64].to_vec();
    other[8] ^= 1;
    assert!(!pack_matches_manifest(&other));
}
