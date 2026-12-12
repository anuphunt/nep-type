//! Read-only file mappings for data that is shipped beside the library instead of
//! inside it (`external-pack`, `external-model`). A mapping is paged in on demand and
//! clean, so the operating system can drop and re-read its pages under memory pressure.
use std::ffi::c_void;
extern "C" {
    // On 32-bit Android and Linux plain mmap takes a 32-bit offset; mmap64 always takes 64 bits.
    #[cfg_attr(target_pointer_width = "32", link_name = "mmap64")]
    fn mmap(addr: *mut c_void, len: usize, prot: i32, flags: i32, fd: i32, offset: i64) -> *mut c_void;
    fn munmap(addr: *mut c_void, len: usize) -> i32;
}
const PROT_READ: i32 = 1;
const MAP_PRIVATE: i32 = 2;
// A multiple of every page size in use (4, 16 and 64 KiB).
const ALIGN: u64 = 64 * 1024;

/// Maps `length` bytes at `offset` in the open file `fd`, then keeps the mapping for the
/// life of the process if `accept` approves the bytes; otherwise unmaps it.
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
pub fn map_file(path: &std::path::Path, what: &str, accept: impl FnOnce(&'static [u8]) -> bool) -> Result<&'static [u8], String> {
    use std::os::fd::AsRawFd;
    let file = std::fs::File::open(path).map_err(|e| format!("Cannot open the {what} at {}: {e}", path.display()))?;
    let length = file.metadata().map_err(|e| format!("Cannot read the {what} at {}: {e}", path.display()))?.len();
    let length = usize::try_from(length).map_err(|_| format!("The {what} at {} is too large", path.display()))?;
    // The mapping outlives the file descriptor, which closes when `file` drops.
    map(file.as_raw_fd(), 0, length, accept)
        .ok_or_else(|| format!("The {what} at {} is damaged or belongs to a different NepType build", path.display()))
}
