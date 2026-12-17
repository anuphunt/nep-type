//! Read-only file mappings for data that is shipped beside the library instead of
//! inside it (`external-pack`, `external-model`). A mapping is paged in on demand and
//! clean, so the operating system can drop and re-read its pages under memory pressure.
//! Windows (the keyboard and the pad) maps the whole file by path with `map_file`.
use std::ffi::c_void;
#[cfg(unix)]
extern "C" {
    // On 32-bit Android and Linux plain mmap takes a 32-bit offset; mmap64 always takes 64 bits.
    #[cfg_attr(target_pointer_width = "32", link_name = "mmap64")]
    fn mmap(addr: *mut c_void, len: usize, prot: i32, flags: i32, fd: i32, offset: i64) -> *mut c_void;
    fn munmap(addr: *mut c_void, len: usize) -> i32;
}
#[cfg(unix)]
const PROT_READ: i32 = 1;
#[cfg(unix)]
const MAP_PRIVATE: i32 = 2;
// A multiple of every page size in use (4, 16 and 64 KiB).
#[cfg(unix)]
const ALIGN: u64 = 64 * 1024;

/// Maps `length` bytes at `offset` in the open file `fd`, then keeps the mapping for the
/// life of the process if `accept` approves the bytes; otherwise unmaps it.
#[cfg(unix)]
pub fn map(fd: i32, offset: u64, length: usize, accept: impl FnOnce(&'static [u8]) -> bool) -> Option<&'static [u8]> {
    if length == 0 {
        return None;
    }
    let start = offset - offset % ALIGN;
    let skip = (offset - start) as usize;
    let span = length.checked_add(skip)?;
    let file_offset = i64::try_from(start).ok()?;
    // SAFETY: a fresh private read-only mapping; it is never unmapped once accepted.
    let base = unsafe { mmap(std::ptr::null_mut(), span, PROT_READ, MAP_PRIVATE, fd, file_offset) };
    if base.is_null() || base as isize == -1 {
        return None;
    }
    let data: &'static [u8] = unsafe { std::slice::from_raw_parts(base.cast::<u8>().add(skip), length) };
    if accept(data) {
        Some(data)
    } else {
        unsafe { munmap(base, span) };
        None
    }
}

/// Maps the whole file at `path`. `what` names it in error messages.
#[cfg(unix)]
pub fn map_file(path: &std::path::Path, what: &str, accept: impl FnOnce(&'static [u8]) -> bool) -> Result<&'static [u8], String> {
    use std::os::fd::AsRawFd;
    let file = std::fs::File::open(path).map_err(|e| format!("Cannot open the {what} at {}: {e}", path.display()))?;
    let length = file.metadata().map_err(|e| format!("Cannot read the {what} at {}: {e}", path.display()))?.len();
    let length = usize::try_from(length).map_err(|_| format!("The {what} at {} is too large", path.display()))?;
    // The mapping outlives the file descriptor, which closes when `file` drops.
    map(file.as_raw_fd(), 0, length, accept)
        .ok_or_else(|| format!("The {what} at {} is damaged or belongs to a different NepType build", path.display()))
}

#[cfg(windows)]
#[link(name = "kernel32")]
extern "system" {
    fn CreateFileMappingW(file: *mut c_void, attributes: *mut c_void, protect: u32, size_high: u32, size_low: u32, name: *const u16) -> *mut c_void;
    fn MapViewOfFile(mapping: *mut c_void, access: u32, offset_high: u32, offset_low: u32, bytes: usize) -> *mut c_void;
    fn UnmapViewOfFile(base: *const c_void) -> i32;
    fn CloseHandle(handle: *mut c_void) -> i32;
}
#[cfg(windows)]
const PAGE_READONLY: u32 = 0x02;
#[cfg(windows)]
const FILE_MAP_READ: u32 = 0x04;

/// Maps the whole file at `path` read-only. `what` names it in error messages. The 32-bit
/// and 64-bit keyboards share one copy of the file, and every app the keyboard loads into
/// shares its pages.
#[cfg(windows)]
pub fn map_file(path: &std::path::Path, what: &str, accept: impl FnOnce(&'static [u8]) -> bool) -> Result<&'static [u8], String> {
    use std::os::windows::io::AsRawHandle;
    let file = std::fs::File::open(path).map_err(|e| format!("Cannot open the {what} at {}: {e}", path.display()))?;
    let length = file.metadata().map_err(|e| format!("Cannot read the {what} at {}: {e}", path.display()))?.len();
    let length = usize::try_from(length).map_err(|_| format!("The {what} at {} is too large", path.display()))?;
    let damaged = || format!("The {what} at {} is damaged or belongs to a different NepType build", path.display());
    if length == 0 {
        return Err(damaged());
    }
    // SAFETY: a read-only view of a file opened above. The view keeps the file and the
    // mapping object alive after both handles close; it is never unmapped once accepted.
    unsafe {
        let mapping = CreateFileMappingW(file.as_raw_handle().cast(), std::ptr::null_mut(), PAGE_READONLY, 0, 0, std::ptr::null());
        if mapping.is_null() {
            return Err(damaged());
        }
        let base = MapViewOfFile(mapping, FILE_MAP_READ, 0, 0, 0);
        CloseHandle(mapping);
        if base.is_null() {
            return Err(damaged());
        }
        let data: &'static [u8] = std::slice::from_raw_parts(base.cast::<u8>(), length);
        if accept(data) {
            Ok(data)
        } else {
            UnmapViewOfFile(base);
            Err(damaged())
        }
    }
}
