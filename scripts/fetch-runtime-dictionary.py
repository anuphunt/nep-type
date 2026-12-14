#!/usr/bin/env python3
"""Recover the pinned native pack from the already published compiled web engine.

No raw dictionary exports are downloaded or committed. Both the web artifact and
the extracted runtime pack must match their independently pinned SHA-256 values.
"""
import gzip
import hashlib
import json
import shutil
import struct
import urllib.request
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
manifest = json.loads((ROOT / 'engine/data/manifest.json').read_text())
source = json.loads((ROOT / 'engine/data/runtime-source.json').read_text())
pack = ROOT / 'engine/data/neptype.source.pack'
def unpack(blob):
    # A published engine may carry the derived container instead of the raw pack.
    # Recover the canonical bytes so the pinned SHA-256 still proves the data.
    magic = blob[:8]
    if magic == b'NTCHUNK5':
        base = 56
        raw_len, chunk_size, chunks, version = struct.unpack_from('<IIII', blob, 40)
        assert version in (1, 2), "Unsupported dictionary container version"
    elif magic == b'NTCHUNK4':
        base = 52
        raw_len, chunk_size, chunks = struct.unpack_from('<III', blob, 40)
    else:
        return blob[:manifest['bytes']]
    header = base + (chunks + 1) * 4 + chunks
    offsets = [struct.unpack_from('<I', blob, base + i * 4)[0] for i in range(chunks + 1)]
    flags = blob[base + (chunks + 1) * 4:header]
    out = bytearray()
    for index in range(chunks):
        body = blob[header + offsets[index]:header + offsets[index + 1]]
        out.extend(body if flags[index] else zlib.decompress(body))
    assert len(out) == raw_len
    return bytes(out)
if not pack.exists() or hashlib.sha256(pack.read_bytes()).hexdigest() != manifest['sha256']:
    cache = ROOT / 'build/runtime-download'
    cache.mkdir(parents=True, exist_ok=True)
    compressed = cache / 'engine.wasm.gz'
    # Cloudflare (which serves the engine from R2) rejects Python's default User-Agent with error 1010.
    request = urllib.request.Request(source['url'], headers={'User-Agent': 'neptype-runtime-fetch/1.0'})
    with urllib.request.urlopen(request, timeout=120) as response, compressed.open('wb') as output:
        shutil.copyfileobj(response, output)
    assert hashlib.sha256(compressed.read_bytes()).hexdigest() == source['compressed_sha256'], 'Downloaded engine hash mismatch'
    wasm = gzip.decompress(compressed.read_bytes())
    assert len(wasm) == source['wasm_bytes']
    assert hashlib.sha256(wasm).hexdigest() == source['wasm_sha256'], 'WebAssembly hash mismatch'
    offset = source['pack_offset']
    data = unpack(wasm[offset:])
    assert data.startswith(b'NEPTYPE3')
    assert hashlib.sha256(data).hexdigest() == manifest['sha256'], 'Native pack hash mismatch'
    pending = pack.with_suffix('.building')
    pending.write_bytes(data)
    pending.replace(pack)
provenance = ROOT / 'data/compiled/roman-nepali.manifest.json'
provenance.parent.mkdir(parents=True, exist_ok=True)
shutil.copyfile(ROOT / 'engine/data/roman-nepali-provenance.json', provenance)
assert hashlib.sha256(provenance.read_bytes()).hexdigest() == manifest['sources']['data/compiled/roman-nepali.manifest.json']
print('Verified runtime dictionary:', manifest['id'])
