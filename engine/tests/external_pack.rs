//! Android build only (`--features external-pack`): the pack is mapped from a file, at an
//! offset that is not page-aligned, as it is inside an APK.
#![cfg(all(feature = "external-pack", unix))]
use std::{io::Write, os::fd::AsRawFd};
extern "C" {
    fn neptype_engine_load_pack(fd: i32, offset: i64, length: i64) -> i32;
}
fn load(fd: i32, offset: i64, length: i64) -> i32 {
    unsafe { neptype_engine_load_pack(fd, offset, length) }
}

#[test]
fn maps_the_pack_from_an_unaligned_offset() {
    let pack = std::fs::read(concat!(env!("CARGO_MANIFEST_DIR"), "/data/neptype.pack")).unwrap();
    let path = std::env::temp_dir().join(format!("neptype-pack-{}.bin", std::process::id()));
    let mut file = std::fs::File::create(&path).unwrap();
    let prefix = vec![7u8; 70_001];
    file.write_all(&prefix).unwrap();
    file.write_all(&pack).unwrap();
    drop(file);
    let file = std::fs::File::open(&path).unwrap();
    let fd = file.as_raw_fd();
    assert_eq!(load(fd, 70_000, pack.len() as i64), 0, "wrong offset");
    assert_eq!(load(fd, 70_001, pack.len() as i64 - 1), 0, "wrong length");
    assert_eq!(load(fd, 70_001, pack.len() as i64), 1);
    drop(file);
    std::fs::remove_file(&path).unwrap();
    // The mapping outlives the file descriptor.
    let id: String = pack[8..40].iter().map(|b| format!("{b:02x}")).collect();
    assert_eq!(neptype_engine::dictionary::Dictionaries::shared().id(), id);
    let reply = neptype_engine::query(r#"{"op":"dictionaryCandidates","source":"namaste"}"#).unwrap();
    assert!(reply.contains("नमस्ते"), "{reply}");
}
