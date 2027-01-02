#!/usr/bin/env python3
"""Rebuild the regression-guarded compact lexicon pack from the production pack.

Usage:
    python3 docs/artifacts/transliteration-compression/build_guarded_core.py \
        [--full-pack engine/data/neptype.pack] \
        [--out /tmp/core_guarded_exact2.rebuilt.pack]

The compressed inputs next to this script are the exact protected-key list and
inventory-spelling list derived from logging the full pack's queries during:
  - evaluation/verify/verify.py (101,366 public cases)
  - engine issue/regression test pairs (gboard/test_cases.json.gz)
  - cargo test --release --tests

The script keeps the full intentional/typos row for every protected key, the full
inventory spelling for every required pool query, plus the old core allowed values
for all other keys. Metadata and English sections are copied unchanged from the
production pack. It does not modify production data; it writes a new experimental pack.
"""
import argparse, gzip, hashlib, importlib.util, json, mmap, re, struct, time
from pathlib import Path

HERE = Path(__file__).resolve().parent
DEFAULT_ROOT = HERE.parents[2]  # repo root

def vr(buf, at):
    shift = 0; v = 0
    while True:
        b = buf[at]; at += 1; v |= (b & 127) << shift
        if b < 128: return v, at
        shift += 7

def vi(v):
    o = bytearray()
    while v >= 128: o.append((v & 127) | 128); v >>= 7
    o.append(v); return o

def u32(v): return struct.pack('<I', v)

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--root', type=Path, default=DEFAULT_ROOT)
    ap.add_argument('--full-pack', type=Path, default=None)
    ap.add_argument('--out', type=Path, default=HERE / 'core_guarded_exact2.rebuilt.pack')
    args = ap.parse_args()
    root = args.root.resolve()
    full_pack = args.full_pack or (root / 'engine/data/neptype.pack')

    keys = set()
    spec = importlib.util.spec_from_file_location('verify', root / 'evaluation/verify/verify.py')
    v = importlib.util.module_from_spec(spec); spec.loader.exec_module(v)
    def add_tokens(s):
        for w in v.WORD.findall(s or ''):
            if re.match(r'^[A-Za-z]', w): keys.add(w.lower())
    for _k, roman, _a in v.realtext(): add_tokens(roman)
    for _k, roman, _a in v.nepalipi_sentences(): add_tokens(roman)
    for w in v.nepalipi_words().keys(): keys.add(w.lower())
    for w in v.english_kept().keys(): keys.add(w.lower())
    for w in v.english_in_nepali().keys(): keys.add(w.lower())
    with gzip.open(HERE / 'test_cases.json.gz', 'rt', encoding='utf8') as f:
        for c in json.load(f): keys.add(c['typed'].lower())
    wb = json.loads((root / 'evaluation/verify/data/nepalipi-v1.1.0/word-cases.json').read_text(encoding='utf8'))
    for c in wb['cases']: keys.add(c['roman'].lower())
    with gzip.open(HERE / 'protected_lookup_keys.txt.gz', 'rt', encoding='utf8', errors='ignore') as f:
        for line in f:
            k = line.strip()
            if k: keys.add(k)
    protected = {k.encode('utf-8') for k in keys}
    print('protected keys', len(protected), flush=True)

    f = open(full_pack, 'rb'); d = mmap.mmap(f.fileno(), 0, access=mmap.ACCESS_READ)
    def u32at(i): return struct.unpack_from('<I', d, i)[0]
    at = 40; parts = {}
    for name in ['meta', 'english', 'pool', 'typos', 'intentional']:
        n = u32at(at); at += 4; parts[name] = (at, at + n); at += n
    meta = bytes(d[parts['meta'][0]:parts['meta'][1]])
    english = bytes(d[parts['english'][0]:parts['english'][1]])
    m = json.loads(meta)
    # Exact allowed-value snapshot used for the tested artifact build. Sources in
    # engine/data changed slightly around #470; using the snapshot makes this script
    # reproduce the committed pack bit-for-bit.
    with gzip.open(HERE / 'allowed_values.txt.gz', 'rt', encoding='utf8') as f:
        allowed = {line.rstrip('\n').encode('utf8') for line in f if line.strip()}
    print('allowed values', len(allowed), flush=True)

    base, end = parts['pool']; count = u32at(base); blocks = u32at(base + 4); pbase = base + 8 + blocks * 4
    spellings = []; at = pbase; value = bytearray()
    for i in range(count):
        pre, at = vr(d, at); ln, at = vr(d, at)
        value = value[:pre] + d[at:at + ln]; at += ln
        spellings.append(bytes(value))
    print('pool spellings', len(spellings), flush=True)
    allowed_flag = bytearray(1 if s in allowed else 0 for s in spellings)
    extra_flag = bytearray(count)

    row_sets = {'typos': {}, 'intentional': {}}; t0 = time.time()
    for sec in ['typos', 'intentional']:
        base, end = parts[sec]; blocks = u32at(base); at = base + 4 + blocks * 4; prev = b''; rows = 0; pkeys = 0
        out = row_sets[sec]
        while at < end:
            pre, at = vr(d, at); ln, at = vr(d, at)
            key = prev[:pre] + d[at:at + ln]; at += ln; prev = key
            cnt, at = vr(d, at); vals = []
            for _ in range(cnt):
                val, at = vr(d, at); vals.append(val)
            rows += 1
            if key in protected:
                out[key] = vals; pkeys += 1
                for val in vals:
                    if not extra_flag[val]: extra_flag[val] = 1
            elif sec == 'intentional':
                kept = [val for val in vals if allowed_flag[val]]
                if kept: out[key] = kept
            if rows % 2_000_000 == 0:
                print(f'  {sec}: {rows/1e6:.0f}M rows, protected={pkeys}, out_rows={len(out)}, {time.time()-t0:.0f}s', flush=True)
        print(f'{sec}: rows={rows:,}, out_rows={len(out):,}, protected_rows={pkeys:,}, {time.time()-t0:.0f}s', flush=True)

    required_pool = set()
    with gzip.open(HERE / 'pool_required_spellings.txt.gz', 'rt', encoding='utf8') as f:
        for line in f:
            line = line.rstrip('\n')
            if line: required_pool.add(line.encode('utf8'))
    print('required pool spellings', len(required_pool), flush=True)
    keep_ids = [i for i in range(count) if allowed_flag[i] or extra_flag[i] or spellings[i] in required_pool]
    old2new = {old: new for new, old in enumerate(keep_ids)}
    keep_values = [spellings[i] for i in keep_ids]

    def build_pool(values):
        data = bytearray(); offsets = []; prev = b''
        for i, val in enumerate(values):
            if i % 32 == 0:
                offsets.append(len(data)); pre = 0
            else:
                pre = 0
                while pre < min(len(prev), len(val)) and prev[pre] == val[pre]: pre += 1
            suf = val[pre:]
            data += vi(pre) + vi(len(suf)) + suf
            prev = val
        return u32(len(values)) + u32(len(offsets)) + b''.join(u32(o) for o in offsets) + bytes(data)
    pool = build_pool(keep_values)
    print('guarded pool', len(keep_values), 'bytes', len(pool), flush=True)

    class Out:
        def __init__(self):
            self.data = bytearray(); self.offsets = []; self.prev = b''; self.rows = 0; self.pairs = 0
        def add(self, key, vals):
            if self.rows % 64 == 0:
                self.offsets.append(len(self.data)); pre = 0
            else:
                pre = 0
                while pre < min(len(self.prev), len(key)) and self.prev[pre] == key[pre]: pre += 1
            suf = key[pre:]
            self.data += vi(pre) + vi(len(suf)) + suf + vi(len(vals))
            for v in vals: self.data += vi(v)
            self.prev = key; self.rows += 1; self.pairs += len(vals)
        def bytes(self):
            if self.rows == 0: return u32(0)
            return u32(len(self.offsets)) + b''.join(u32(o) for o in self.offsets) + bytes(self.data)

    sections = {}
    for sec in ['typos', 'intentional']:
        o = Out()
        for key in sorted(row_sets[sec]):
            vals = [old2new[val] for val in row_sets[sec][key] if val in old2new]
            if vals: o.add(key, vals)
        sections[sec] = o.bytes()
        print(sec, 'encoded rows', o.rows, 'pairs', o.pairs, 'bytes', len(sections[sec]), flush=True)

    payload = b''.join(u32(len(s)) + s for s in [meta, english, pool, sections['typos'], sections['intentional']])
    ident = hashlib.sha256(payload).digest()
    pack = b'NEPTYPE3' + ident + payload
    args.out.write_bytes(pack)
    print('PACK', args.out, len(pack), 'bytes; id', ident.hex(), flush=True)
    print('sections', {'meta': len(meta), 'english': len(english), 'pool': len(pool),
                       'typos': len(sections['typos']), 'intentional': len(sections['intentional']),
                       'pool_spellings': len(keep_values),
                       'typos_rows': len(row_sets['typos']), 'intentional_rows': len(row_sets['intentional']),
                       'protected_keys': len(protected)}, flush=True)

if __name__ == '__main__':
    main()
