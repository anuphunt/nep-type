//! Windows build (`--features external-pack`): the 32-bit and 64-bit keyboards and the pad
//! map one copy of the pack, beside the engine DLL, by path. Runs on every platform.
#![cfg(all(feature = "external-pack", not(feature = "external-model")))]
use std::ffi::{c_char, CStr, CString};
extern "C" {
    fn neptype_engine_load_data(pack: *const c_char, model: *const c_char) -> *mut c_char;
    fn neptype_string_destroy(value: *mut c_char);
}
fn load(pack: Option<&str>) -> Result<(), String> {
    let pack = pack.map(|p| CString::new(p).unwrap());
    let raw = unsafe { neptype_engine_load_data(pack.as_ref().map_or(std::ptr::null(), |p| p.as_ptr()), std::ptr::null()) };
    if raw.is_null() {
        return Ok(());
    }
    let message = unsafe { CStr::from_ptr(raw) }.to_string_lossy().into_owned();
    unsafe { neptype_string_destroy(raw) };
    Err(message)
}

#[test]
fn maps_the_pack_by_path_and_rejects_wrong_files() {
    let pack = concat!(env!("CARGO_MANIFEST_DIR"), "/data/neptype.pack");
    let folder = std::env::temp_dir().join(format!("neptype-pack-file-{}", std::process::id()));
    std::fs::create_dir_all(&folder).unwrap();
    let bytes = std::fs::read(pack).unwrap();
    let truncated = folder.join("truncated.pack");
    std::fs::write(&truncated, &bytes[..bytes.len() - 1]).unwrap();
    let empty = folder.join("empty.pack");
    std::fs::write(&empty, b"").unwrap();
    // A copy in a folder named in Devanagari, as a Windows user name may be.
    let named = folder.join("नेपटाइप");
    std::fs::create_dir_all(&named).unwrap();
    let copy = named.join("neptype.pack");
    std::fs::copy(pack, &copy).unwrap();

    let error = load(None).unwrap_err();
    assert!(error.contains("no path was given"), "{error}");
    let error = load(Some(folder.join("missing.pack").to_str().unwrap())).unwrap_err();
    assert!(error.contains("Cannot open the dictionary pack"), "{error}");
    let error = load(Some(truncated.to_str().unwrap())).unwrap_err();
    assert!(error.contains("dictionary pack") && error.contains("damaged"), "{error}");
    let error = load(Some(empty.to_str().unwrap())).unwrap_err();
    assert!(error.contains("dictionary pack"), "{error}");

    load(Some(copy.to_str().unwrap())).unwrap();
    // Loading again is harmless.
    load(Some(pack)).unwrap();
    let id: String = bytes[8..40].iter().map(|b| format!("{b:02x}")).collect();
    assert_eq!(neptype_engine::dictionary::Dictionaries::shared().id(), id);
    let reply = neptype_engine::query(r#"{"op":"dictionaryCandidates","source":"namaste"}"#).unwrap();
    assert!(reply.contains("नमस्ते"), "{reply}");
    // The mapping outlives the file: Windows keeps the mapped copy open until the process exits.
    let _ = std::fs::remove_dir_all(&folder);
}
