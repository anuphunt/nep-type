//! The model file: mapped read-only and compared with the pinned size and hash.
use sha2::{Digest, Sha256};
use std::path::Path;

const SHA256: &str = env!("VOICE_MODEL_SHA256");

pub const UNREADABLE: &str = "The speech model file is missing or cannot be read";
pub const NOT_PINNED: &str = "The speech model file is not the one this library was built for";

/// The pinned size, checked at compile time.
pub const BYTES: u64 = {
    let digits = env!("VOICE_MODEL_BYTES").as_bytes();
    let (mut value, mut at) = (0, 0);
    while at < digits.len() {
        value = value * 10 + (digits[at] - b'0') as u64;
        at += 1;
    }
    value
};

pub fn sha256(bytes: &[u8]) -> String {
    Sha256::digest(bytes).iter().map(|b| format!("{b:02x}")).collect()
}

fn check(bytes: &[u8]) -> Result<(), &'static str> {
    if bytes.len() as u64 == BYTES && sha256(bytes) == SHA256 { Ok(()) } else { Err(NOT_PINNED) }
}

/// Gives `use_model` the verified model. The mapping is gone when this returns.
pub fn with_path<T>(path: &Path, use_model: impl FnOnce(&[u8]) -> T) -> Result<T, &'static str> {
    let file = std::fs::File::open(path).map_err(|_| UNREADABLE)?;
    let metadata = file.metadata().map_err(|_| UNREADABLE)?;
    if !metadata.is_file() {
        return Err(UNREADABLE);
    }
    if metadata.len() != BYTES {
        return Err(NOT_PINNED);
    }
    mapping::with_file(&file, use_model)
}

/// The same for the pinned length at `offset` in an open descriptor, which stays the caller's.
#[cfg(unix)]
pub fn with_descriptor<T>(fd: i32, offset: i64, length: i64, use_model: impl FnOnce(&[u8]) -> T) -> Result<T, &'static str> {
    if length as u64 != BYTES {
        return Err(NOT_PINNED);
    }
    // SAFETY: only borrowed to ask the file's size; ManuallyDrop leaves it open.
    let file = std::mem::ManuallyDrop::new(unsafe { <std::fs::File as std::os::fd::FromRawFd>::from_raw_fd(fd) });
    let end = offset.checked_add(length).ok_or(NOT_PINNED)?;
    // Reading a mapping past the end of its file ends the process, so the range must be inside.
    if file.metadata().map_err(|_| UNREADABLE)?.len() < end as u64 {
        return Err(NOT_PINNED);
    }
    mapping::with_range(fd, offset, length as usize, use_model)
}

#[cfg(unix)]
mod mapping {
    use super::*;
    use std::{ffi::{c_int, c_void}, os::fd::AsRawFd};
    const PROT_READ: c_int = 1;
    const MAP_PRIVATE: c_int = 2;
    extern "C" {
        // Plain mmap takes a 32-bit offset on 32-bit Android.
        #[cfg_attr(all(target_os = "android", target_pointer_width = "32"), link_name = "mmap64")]
        fn mmap(address: *mut c_void, length: usize, protection: c_int, flags: c_int, fd: c_int, offset: i64) -> *mut c_void;
        fn munmap(address: *mut c_void, length: usize) -> c_int;
        fn getpagesize() -> c_int;
    }
    struct Mapping(*mut c_void, usize);
    impl Drop for Mapping {
        fn drop(&mut self) {
            unsafe { munmap(self.0, self.1) };
        }
    }
    pub fn with_file<T>(file: &std::fs::File, use_model: impl FnOnce(&[u8]) -> T) -> Result<T, &'static str> {
        with_range(file.as_raw_fd(), 0, BYTES as usize, use_model)
    }
    pub fn with_range<T>(fd: i32, offset: i64, length: usize, use_model: impl FnOnce(&[u8]) -> T) -> Result<T, &'static str> {
        // A mapping starts at a page; an asset inside a package may not.
        let lead = (offset % unsafe { getpagesize() } as i64) as usize;
        let address = unsafe { mmap(std::ptr::null_mut(), length + lead, PROT_READ, MAP_PRIVATE, fd, offset - lead as i64) };
        if address as isize == -1 {
            return Err(UNREADABLE);
        }
        let mapping = Mapping(address, length + lead);
        let bytes = unsafe { std::slice::from_raw_parts(mapping.0.cast::<u8>().add(lead), length) };
        check(bytes)?;
        Ok(use_model(bytes))
    }
}

#[cfg(not(unix))]
mod mapping {
    use super::*;
    use std::io::Read;
    /// Windows reads the file: the runtime copies it anyway, and the copy here is freed at once.
    pub fn with_file<T>(file: &std::fs::File, use_model: impl FnOnce(&[u8]) -> T) -> Result<T, &'static str> {
        let mut bytes = Vec::with_capacity(BYTES as usize);
        file.take(BYTES + 1).read_to_end(&mut bytes).map_err(|_| UNREADABLE)?;
        check(&bytes)?;
        Ok(use_model(&bytes))
    }
}
