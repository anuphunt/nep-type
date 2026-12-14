//! A randomly accessible, chunk-compressed view of the dictionary pack.
//!
//! The canonical `neptype.source.pack` is hundreds of megabytes. Embedding it
//! verbatim costs that much in every architecture slice of every app (and again
//! for the input method). `scripts/engine-data.py` turns it into
//! `neptype.pack`, independent zlib chunks with an offset table; readers then
//! inflate only the 16 KiB chunk they touch. The metadata, English list and
//! spelling pool are small and hot, so their chunks are stored verbatim and
//! accessed without copying.
//!
//! Container layout (all integers little-endian):
//!
//! ```text
//!  0   magic "NTCHUNK4"
//!  8   identity (32 bytes, copied from the canonical pack's 8..40)
//! 40   uncompressed length
//! 44   chunk size (bytes of uncompressed data per chunk)
//! 48   chunk count
//! 52   format version
//! 56   chunk count + 1 offsets into the compressed payload
//! ..   one flag byte per chunk (1 = stored verbatim, 0 = zlib)
//! ..   compressed payload
//! ```
use std::sync::{Arc, Mutex, OnceLock};

pub const MAGIC: &[u8; 8] = b"NTCHUNK5";
pub const HEADER_BASE: usize = 56;
const VERSION: usize = 1;
/// One flag byte per chunk follows the offset table: 1 = stored verbatim.
pub fn flag_at(chunks: usize, index: usize) -> usize {
    HEADER_BASE + (chunks + 1) * 4 + index
}

fn u32at(data: &[u8], at: usize) -> usize {
    u32::from_le_bytes(data[at..at + 4].try_into().unwrap()) as usize
}

pub struct Header<'a> {
    pub raw_len: usize,
    pub chunk_size: usize,
    pub chunks: usize,
    pub identity: &'a [u8],
    pub header_len: usize,
}

/// Validate a container header without taking ownership of the bytes.
pub fn header(data: &[u8]) -> Option<Header<'_>> {
    if data.len() < HEADER_BASE || &data[..8] != MAGIC {
        return None;
    }
    if u32at(data, 52) != VERSION {
        return None;
    }
    let raw_len = u32at(data, 40);
    let chunk_size = u32at(data, 44);
    let chunks = u32at(data, 48);
    if raw_len == 0 || chunk_size == 0 || chunks == 0 {
        return None;
    }
    // Every chunk but the last is full; the last holds the remainder.
    if raw_len > chunks * chunk_size || raw_len <= (chunks - 1) * chunk_size {
        return None;
    }
    let header_len = HEADER_BASE.checked_add((chunks + 1) * 4)?.checked_add(chunks)?;
    if header_len > data.len() {
        return None;
    }
    let mut previous = 0;
    for index in 0..=chunks {
        let offset = u32at(data, HEADER_BASE + index * 4);
        if index == 0 {
            if offset != 0 {
                return None;
            }
        } else if offset < previous {
            return None;
        }
        previous = offset;
    }
    if u32at(data, HEADER_BASE + chunks * 4) != data.len() - header_len {
        return None;
    }
    for index in 0..chunks {
        if data[flag_at(chunks, index)] > 1 {
            return None;
        }
    }
    Some(Header { raw_len, chunk_size, chunks, identity: &data[8..40], header_len })
}

pub struct Packed {
    raw: &'static [u8],
    raw_len: usize,
    chunk_size: usize,
    chunks: usize,
    data_start: usize,
    /// Recently decoded chunks. A binary search touches the same handful of
    /// chunks on every keystroke, so a small LRU removes almost all refills.
    recent: Mutex<ChunkCache>,
}

/// The cache holds decoded 16 KiB chunks. Mobile keyboards have a tight memory
/// limit, so keep it near 1 MiB there; desktop/web can keep a larger working set.
#[cfg(any(target_os = "ios", target_os = "android"))]
const CACHE_SLOTS: usize = 64;
#[cfg(not(any(target_os = "ios", target_os = "android")))]
const CACHE_SLOTS: usize = 1024;

struct ChunkCache {
    slots: Vec<Option<(usize, Arc<Vec<u8>>)>>,
}

impl ChunkCache {
    fn new() -> Self {
        Self { slots: vec![None; CACHE_SLOTS] }
    }
    fn get(&mut self, index: usize) -> Option<Arc<Vec<u8>>> {
        match &self.slots[index & (CACHE_SLOTS - 1)] {
            Some((cached, bytes)) if *cached == index => Some(Arc::clone(bytes)),
            _ => None,
        }
    }
    fn put(&mut self, index: usize, bytes: Arc<Vec<u8>>) {
        self.slots[index & (CACHE_SLOTS - 1)] = Some((index, bytes));
    }
}

impl Packed {
    pub fn parse(raw: &'static [u8]) -> Option<Self> {
        let header = header(raw)?;
        Some(Self {
            raw,
            raw_len: header.raw_len,
            chunk_size: header.chunk_size,
            chunks: header.chunks,
            data_start: header.header_len,
            recent: Mutex::new(ChunkCache::new()),
        })
    }
    pub fn raw_len(&self) -> usize {
        self.raw_len
    }
    pub fn identity(&self) -> &'static [u8] {
        &self.raw[8..40]
    }
    pub fn identity_hex(&self) -> String {
        self.identity().iter().map(|b| format!("{b:02x}")).collect()
    }
    fn offset(&self, index: usize) -> usize {
        u32at(self.raw, HEADER_BASE + index * 4)
    }
    fn raw_chunk(&self, index: usize) -> bool {
        self.raw[flag_at(self.chunks, index)] == 1
    }
    fn chunk_raw_len(&self, index: usize) -> usize {
        if index + 1 == self.chunks {
            self.raw_len - index * self.chunk_size
        } else {
            self.chunk_size
        }
    }
    fn chunk(&self, index: usize) -> Arc<Vec<u8>> {
        assert!(index < self.chunks, "Chunk index out of range");
        if let Ok(mut recent) = self.recent.lock() {
            if let Some(bytes) = recent.get(index) {
                return bytes;
            }
        }
        let start = self.data_start + self.offset(index);
        let end = self.data_start + self.offset(index + 1);
        let bytes = if self.raw_chunk(index) {
            self.raw[start..end].to_vec()
        } else {
            miniz_oxide::inflate::decompress_to_vec_zlib(&self.raw[start..end])
                .expect("Corrupt dictionary chunk")
        };
        assert_eq!(bytes.len(), self.chunk_raw_len(index), "Dictionary chunk length mismatch");
        let bytes = Arc::new(bytes);
        if let Ok(mut recent) = self.recent.lock() {
            recent.put(index, Arc::clone(&bytes));
        }
        bytes
    }
    /// Copy `len` bytes starting at uncompressed offset `at`.
    pub fn read(&self, at: usize, len: usize) -> Vec<u8> {
        assert!(at <= self.raw_len && len <= self.raw_len - at, "Dictionary read out of range");
        let end = at + len;
        let mut out = Vec::with_capacity(len);
        let mut cursor = at;
        while cursor < end {
            let chunk = self.chunk(cursor / self.chunk_size);
            let start = cursor % self.chunk_size;
            let take = (end - cursor).min(chunk.len() - start);
            out.extend_from_slice(&chunk[start..start + take]);
            cursor += take;
        }
        out
    }
    pub fn u32at(&self, at: usize) -> usize {
        u32::from_le_bytes(self.read(at, 4).try_into().unwrap()) as usize
    }
    /// Read a base-128 variable-length integer and advance `at` past it.
    pub fn varint(&self, at: &mut usize) -> usize {
        let window = self.read(*at, (self.raw_len - *at).min(5));
        let mut value = 0usize;
        for (shift, byte) in window.iter().enumerate() {
            value |= ((byte & 127) as usize) << (shift * 7);
            if byte < &128 {
                *at += shift + 1;
                return value;
            }
        }
        panic!("Oversized dictionary integer");
    }
    pub fn to_vec(&self) -> Vec<u8> {
        self.read(0, self.raw_len)
    }
    /// A zero-copy view of a logical range that lies entirely in verbatim
    /// chunks. The hot metadata, English list and spelling pool are stored that
    /// way, so initialisation does not copy tens of megabytes.
    pub fn raw_slice(&self, start: usize, len: usize) -> Option<&'static [u8]> {
        if len == 0 {
            return None;
        }
        let end = start.checked_add(len)?;
        if end > self.raw_len {
            return None;
        }
        let first = start / self.chunk_size;
        let last = (end - 1) / self.chunk_size;
        if !(first..=last).all(|index| self.raw_chunk(index)) {
            return None;
        }
        let begin = self.data_start + self.offset(first) + start % self.chunk_size;
        let stop = self.data_start + self.offset(last + 1);
        if begin + len > stop {
            return None;
        }
        let raw: &'static [u8] = self.raw;
        Some(&raw[begin..begin + len])
    }
}

/// A slice of one [`Packed`] pack, addressed with offsets relative to the slice.
#[derive(Clone, Copy)]
pub struct Section {
    pack: &'static Packed,
    start: usize,
    len: usize,
}

impl Section {
    pub fn new(pack: &'static Packed, start: usize, len: usize) -> Self {
        assert!(start <= pack.raw_len() && len <= pack.raw_len() - start);
        Self { pack, start, len }
    }
    pub fn len(&self) -> usize {
        self.len
    }
    pub fn u32at(&self, at: usize) -> usize {
        self.pack.u32at(self.start + at)
    }
    pub fn varint(&self, at: &mut usize) -> usize {
        let mut absolute = self.start + *at;
        let value = self.pack.varint(&mut absolute);
        *at = absolute - self.start;
        value
    }
    pub fn bytes(&self, at: usize, len: usize) -> Vec<u8> {
        assert!(at <= self.len && len <= self.len - at, "Dictionary section read out of range");
        self.pack.read(self.start + at, len)
    }
    pub fn to_vec(&self) -> Vec<u8> {
        self.bytes(0, self.len)
    }
    pub fn raw_slice(&self) -> Option<&'static [u8]> {
        self.pack.raw_slice(self.start, self.len)
    }
}

pub fn packed_from_static(raw: &'static [u8]) -> &'static Packed {
    static CACHE: OnceLock<Packed> = OnceLock::new();
    CACHE.get_or_init(|| Packed::parse(raw).expect("Invalid dictionary pack container"))
}

#[cfg(test)]
mod tests {
    use super::*;

    fn container_bytes(raw: &[u8], verbatim: impl Fn(usize) -> bool) -> Vec<u8> {
        let chunk_size = 7;
        let chunks = raw.len().div_ceil(chunk_size).max(1);
        let mut compressed = Vec::new();
        let mut offsets = vec![0u32];
        let mut flags = Vec::new();
        for index in 0..chunks {
            let start = index * chunk_size;
            let end = (start + chunk_size).min(raw.len());
            let body = if raw.is_empty() { &[][..] } else { &raw[start..end] };
            if verbatim(index) {
                compressed.extend_from_slice(body);
                flags.push(1u8);
            } else {
                compressed.extend(zlib_compress(body));
                flags.push(0u8);
            }
            offsets.push(compressed.len() as u32);
        }
        let mut out = MAGIC.to_vec();
        out.extend([0u8; 32]);
        out.extend((raw.len() as u32).to_le_bytes());
        out.extend((chunk_size as u32).to_le_bytes());
        out.extend((chunks as u32).to_le_bytes());
        out.extend((VERSION as u32).to_le_bytes());
        for offset in offsets {
            out.extend(offset.to_le_bytes());
        }
        out.extend(flags);
        out.extend(compressed);
        out
    }

    fn container(raw: &[u8]) -> &'static [u8] {
        Box::leak(container_bytes(raw, |_| false).into_boxed_slice())
    }

    fn zlib_compress(data: &[u8]) -> Vec<u8> {
        // Minimal stored-block zlib stream so the test does not need a compressor.
        let mut out = vec![0x78, 0x01];
        let mut at = 0;
        while at < data.len() {
            let take = (data.len() - at).min(0xFFFF);
            let last = at + take == data.len();
            out.push(if last { 1 } else { 0 });
            out.extend((take as u16).to_le_bytes());
            out.extend(((!(take as u16)) as u16).to_le_bytes());
            out.extend_from_slice(&data[at..at + take]);
            at += take;
        }
        if data.is_empty() {
            out.extend([1, 0, 0, 0xFF, 0xFF]);
        }
        out.extend(adler(data).to_be_bytes());
        out
    }

    fn adler(data: &[u8]) -> u32 {
        let (mut a, mut b) = (1u32, 0u32);
        for byte in data {
            a = (a + *byte as u32) % 65521;
            b = (b + a) % 65521;
        }
        (b << 16) | a
    }

    #[test]
    fn reads_across_and_within_chunks() {
        let raw = b"the quick brown fox jumps over the lazy dog, repeatedly and then some";
        let packed = Packed::parse(container(raw)).expect("container");
        assert_eq!(packed.raw_len(), raw.len());
        assert_eq!(packed.to_vec(), raw);
        for at in 0..raw.len() {
            for len in 1..=(raw.len() - at).min(11) {
                assert_eq!(packed.read(at, len), raw[at..at + len], "at {at} len {len}");
            }
        }
    }

    #[test]
    fn sections_use_relative_offsets() {
        let raw = b"\x02\x00\x00\x00\x03\x00\x00\x00abcdefg";
        let packed = Packed::parse(container(raw)).expect("container");
        let section = Section::new(Box::leak(Box::new(packed)), 8, 7);
        assert_eq!(section.len(), 7);
        assert_eq!(section.bytes(0, 7), b"abcdefg");
        let mut at = 0;
        assert_eq!(section.varint(&mut at), b'a' as usize);
        assert_eq!(at, 1);
    }

    #[test]
    fn verbatim_chunks_are_zero_copy_and_crossing_ranges_are_not() {
        let raw = b"0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ";
        // chunk size is 7: chunks 2, 3 and 4 cover bytes 14..35 and are verbatim.
        let packed = Packed::parse(Box::leak(container_bytes(raw, |index| (2..=4).contains(&index)).into_boxed_slice()))
            .expect("container");
        assert_eq!(packed.read(0, raw.len()), raw);
        assert_eq!(packed.raw_slice(14, 21), Some(&raw[14..35]));
        assert_eq!(packed.raw_slice(14, 22), None, "crosses into a compressed chunk");
        assert_eq!(packed.raw_slice(0, 7), None, "compressed chunk");
    }

    #[test]
    fn rejects_malformed_headers() {
        let raw = b"malformed header checks";
        let bytes = container_bytes(raw, |_| false);
        assert!(Packed::parse(Box::leak(bytes[..bytes.len() - 1].to_vec().into_boxed_slice())).is_none());
        let mut version = bytes.clone();
        version[52] ^= 1;
        assert!(Packed::parse(Box::leak(version.into_boxed_slice())).is_none());
        let chunks = raw.len().div_ceil(7);
        let mut flag = bytes;
        flag[HEADER_BASE + (chunks + 1) * 4] = 2;
        assert!(Packed::parse(Box::leak(flag.into_boxed_slice())).is_none());
        assert!(Packed::parse(&[]).is_none());
    }

    #[test]
    #[should_panic(expected = "Corrupt dictionary chunk")]
    fn rejects_a_damaged_chunk() {
        let raw = b"a damaged compressed chunk must not decode";
        let mut bytes = container_bytes(raw, |_| false);
        let last = bytes.len() - 1;
        bytes[last] ^= 1;
        let packed = Packed::parse(Box::leak(bytes.into_boxed_slice())).expect("header is intact");
        let _ = packed.read(raw.len() - 1, 1);
    }
}
