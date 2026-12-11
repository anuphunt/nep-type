//! Apple builds (`--features external-pack,external-model`): the pack and the model are
//! mapped from files in the app bundle, named by path.
#![cfg(all(feature = "external-pack", feature = "external-model"))]
use std::ffi::{c_char, CStr, CString};
extern "C" {
    fn neptype_engine_load_data(pack: *const c_char, model: *const c_char) -> *mut c_char;
    fn neptype_string_destroy(value: *mut c_char);
}
fn load(pack: Option<&str>, model: Option<&str>) -> Result<(), String> {
    let (pack, model) = (pack.map(|p| CString::new(p).unwrap()), model.map(|m| CString::new(m).unwrap()));
    let raw = unsafe { neptype_engine_load_data(pack.as_ref().map_or(std::ptr::null(), |p| p.as_ptr()), model.as_ref().map_or(std::ptr::null(), |m| m.as_ptr())) };
    if raw.is_null() {
        return Ok(());
    }
    let message = unsafe { CStr::from_ptr(raw) }.to_string_lossy().into_owned();
    unsafe { neptype_string_destroy(raw) };
    Err(message)
}

#[test]
fn maps_the_pack_and_model_by_path_and_rejects_wrong_files() {
    let data = concat!(env!("CARGO_MANIFEST_DIR"), "/data");
    let (pack, model) = (format!("{data}/neptype.pack"), format!("{data}/translit.model"));
    let folder = std::env::temp_dir().join(format!("neptype-data-{}", std::process::id()));
    std::fs::create_dir_all(&folder).unwrap();
    let missing = folder.join("missing.pack");
    let truncated = folder.join("truncated.pack");
    let bytes = std::fs::read(&pack).unwrap();
    std::fs::write(&truncated, &bytes[..bytes.len() - 1]).unwrap();
    let empty = folder.join("empty.model");
    std::fs::write(&empty, b"").unwrap();
    let flipped = folder.join("flipped.model");
    let mut model_bytes = std::fs::read(&model).unwrap();
    *model_bytes.last_mut().unwrap() ^= 1;
    std::fs::write(&flipped, &model_bytes).unwrap();

    let error = load(None, Some(&model)).unwrap_err();
    assert!(error.contains("no path was given"), "{error}");
    let error = load(Some(missing.to_str().unwrap()), Some(&model)).unwrap_err();
    assert!(error.contains("Cannot open the dictionary pack"), "{error}");
    let error = load(Some(truncated.to_str().unwrap()), Some(&model)).unwrap_err();
    assert!(error.contains("dictionary pack") && error.contains("damaged"), "{error}");
    // The model check covers every byte, not only the size and marker.
    let error = load(Some(&pack), Some(flipped.to_str().unwrap())).unwrap_err();
    assert!(error.contains("transliteration model") && error.contains("damaged"), "{error}");
    let error = load(Some(&pack), Some(empty.to_str().unwrap())).unwrap_err();
    assert!(error.contains("transliteration model"), "{error}");
    std::fs::remove_dir_all(&folder).unwrap();

    load(Some(&pack), Some(&model)).unwrap();
    // Loading again is harmless.
    load(Some(&pack), Some(&model)).unwrap();
    let id: String = bytes[8..40].iter().map(|b| format!("{b:02x}")).collect();
    assert_eq!(neptype_engine::dictionary::Dictionaries::shared().id(), id);
    let reply = neptype_engine::query(r#"{"op":"dictionaryCandidates","source":"namaste"}"#).unwrap();
    assert!(reply.contains("नमस्ते"), "{reply}");
    // A word no list holds goes through the mapped transliteration model.
    assert!(neptype_engine::translit::Model::shared().is_some());
}
