#!/usr/bin/env python3
"""Build the compact read-only speller index (SPEL1) from the guarded dictionary pack.

Each trigram posting list and each 64-entry reverse-index block is zlib-compressed so only
the queried lists are decompressed; offsets stay in the header.
"""
import collections, struct, sys, zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parent
PACK = ROOT / 'core_guarded_exact2.pack'
OUT = ROOT / 'speller.bin'

def varint(d, at):
    v = 0; sh = 0
    while True:
        b = d[at]; at += 1
        v |= (b & 127) << sh
        if b < 128:
            return v, at
        sh += 7

def enc_varint(out, v):
    while v >= 128:
        out.append((v & 127) | 128); v >>= 7
    out.append(v)

def gram_code(a, b, c):
    def cv(x): return 0 if x == 94 else (1 if x == 36 else x - 97 + 2)
    return (cv(a) * 29 + cv(b)) * 29 + cv(c)

def key_codes(key):
    if len(key) < 3:
        return {gram_code(94, key[0] if key else 36, 36)}
    gs = {gram_code(94, key[0], key[1])}
    for i in range(2, len(key)):
        gs.add(gram_code(key[i-2], key[i-1], key[i]))
    gs.add(gram_code(key[-2], key[-1], 36))
    return gs

def clean(w):
    simple = '\u200c' not in w and '\u200d' not in w and w.strip() == w
    if simple:
        return w
    return ''.join(ch for ch in w if ch not in '\u200c\u200d').strip()

pack = PACK.read_bytes()
at = 40; parts = []
for _ in range(5):
    ln = struct.unpack_from('<I', pack, at)[0]; at += 4
    parts.append(pack[at:at+ln]); at += ln
meta, eng, pool, aliases, aksh = parts

# Decode all pool spellings once (32 entries per block).
pcnt, pblocks = struct.unpack_from('<II', pool, 0)
pbase = 8 + pblocks * 4
spell = [None] * pcnt
for b in range(pblocks):
    pos = pbase + struct.unpack_from('<I', pool, 8 + b * 4)[0]
    val = b''
    for j in range(min(32, pcnt - b * 32)):
        pre, pos = varint(pool, pos)
        ln, pos = varint(pool, pos)
        val = val[:pre] + pool[pos:pos+ln]; pos += ln
        spell[b * 32 + j] = val.decode('utf8')

# Stream aksh rows (all are lowercase nonempty in this pack).
blocks = struct.unpack_from('<I', aksh, 0)[0]
pos = 4 + blocks * 4
key = b''
lens = bytearray()
idx = collections.defaultdict(list)
rev = collections.defaultdict(list)
n = 0
while pos < len(aksh):
    pre, pos = varint(aksh, pos)
    ln, pos = varint(aksh, pos)
    key = key[:pre] + aksh[pos:pos+ln]; pos += ln
    cnt, pos = varint(aksh, pos)
    ids = []
    for _ in range(cnt):
        vid, pos = varint(aksh, pos); ids.append(vid)
    assert key and all(97 <= ch <= 122 for ch in key) and cnt > 0
    if n >= 64 * blocks and False:
        pass
    lens.append(len(key))
    for code in key_codes(key):
        idx[code].append(n)
    for vid in ids:
        rev[clean(spell[vid])].append(n)
    n += 1
assert n == 64 * (blocks - 1) + 46, (n, blocks)
assert len(lens) == n

NCODES = 29 ** 3
offsets = [0] * (NCODES + 1)
counts = [0] * NCODES
posts = bytearray()
for code in range(NCODES):
    offsets[code] = len(posts)
    lst = idx.get(code)
    counts[code] = len(lst) if lst else 0
    prev = 0
    if lst:
        raw = bytearray()
        for x in lst:
            enc_varint(raw, x - prev); prev = x
        posts += zlib.compress(bytes(raw), 9)
offsets[NCODES] = len(posts)
assert sum(counts) == 3666410, sum(counts)

# Reverse index in blocks of 64 sorted cleaned spellings.
vals = sorted(rev.keys(), key=lambda s: s.encode('utf8'))
BS = 64
rev_data = bytearray()
rev_offs = []
for start in range(0, len(vals), BS):
    rev_offs.append(len(rev_data))
    raw = bytearray()
    prev = b''
    for val in vals[start:start+BS]:
        kb = val.encode('utf8')
        cp = 0
        lim = min(len(prev), len(kb))
        while cp < lim and prev[cp] == kb[cp]: cp += 1
        enc_varint(raw, cp)
        enc_varint(raw, len(kb) - cp)
        raw += kb[cp:]
        lst = rev[val]
        enc_varint(raw, len(lst))
        prev_i = 0
        for x in lst:
            enc_varint(raw, x - prev_i); prev_i = x
        prev = kb
    rev_data += zlib.compress(bytes(raw), 9)
rev_offs.append(len(rev_data))

header = bytearray(b'SPEL1\0\0\0')
header += struct.pack('<IIIII', n, NCODES, len(rev_offs) - 1, len(rev_data), BS)
blob = bytearray(header)
blob += lens
blob += struct.pack('<%dI' % len(offsets), *offsets)
blob += struct.pack('<%dH' % len(counts), *counts)
blob += posts
blob += struct.pack('<%dI' % len(rev_offs), *rev_offs)
blob += rev_data
OUT.write_bytes(blob)
print(f'{OUT}: {len(blob)} bytes (entries={n}, posts={len(posts)}, rev_blocks={len(rev_offs)-1}, rev_data={len(rev_data)})')
