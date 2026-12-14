#!/usr/bin/env python3
"""Verify the canonical dictionary pack, build its runtime container, stage identity."""
import argparse, hashlib, json, shutil, struct, subprocess, sys, os, zlib
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
# The canonical pack is the pinned source of truth. The app ships a derived container
# that stores its two large indexes as independent zlib chunks; it is built here and
# validated against the manifest before any app or test links it.
SOURCE=ROOT/'engine/data/neptype.source.pack'
PACK=ROOT/'engine/data/neptype.pack'
MANIFEST=ROOT/'engine/data/manifest.json'
CHUNK_SIZE=16*1024
CHUNK_MAGIC=b'NTCHUNK5'
FORMAT_VERSION=1
def digest(path):
 h=hashlib.sha256()
 with path.open('rb') as stream:
  for part in iter(lambda:stream.read(1024*1024),b''): h.update(part)
 return h.hexdigest()
def container_matches(data):
 # A container is only reusable if every byte still decodes to the canonical pack;
 # comparing the header alone would let a damaged or stale body pass `check`.
 if not PACK.exists(): return False
 try:
  pack=PACK.read_bytes()
  if len(pack)<56 or pack[:8]!=CHUNK_MAGIC or pack[8:40]!=data[8:40]: return False
  raw_len,chunk_size,chunks,version=struct.unpack_from('<IIII',pack,40)
  if version!=FORMAT_VERSION or (raw_len,chunk_size,chunks)!=(len(data),CHUNK_SIZE,(len(data)+CHUNK_SIZE-1)//CHUNK_SIZE): return False
  header=56+(chunks+1)*4+chunks
  offsets=[struct.unpack_from('<I',pack,56+i*4)[0] for i in range(chunks+1)]
  flags=pack[56+(chunks+1)*4:header]
  if offsets[0]!=0 or offsets[-1]!=len(pack)-header: return False
  position=0
  for index in range(chunks):
   body=pack[header+offsets[index]:header+offsets[index+1]]
   chunk=body if flags[index] else zlib.decompress(body)
   end=min(position+chunk_size,len(data))
   if chunk!=data[position:end]: return False
   position=end
  return position==len(data)
 except Exception:
  return False
def build_container():
 data=SOURCE.read_bytes(); identity=data[8:40]; chunks=(len(data)+CHUNK_SIZE-1)//CHUNK_SIZE
 if container_matches(data): return
 # Metadata, English words and the spelling pool are small and hot, so their chunks are
 # stored verbatim for zero-copy startup and prefix search. Only the two huge indexes are
 # inflated, one 16 KiB chunk at a time.
 hot=[]; at=40
 if len(data)>=48:
  for _ in range(5):
   if at+4>len(data): hot=[]; break
   length=struct.unpack_from('<I',data,at)[0]; start=at+4; end=start+length
   if end>len(data): hot=[]; break
   hot.append((start,end)); at=end
  else: hot=hot[:3]
 body=bytearray(); offsets=[0]; flags=bytearray()
 for index in range(chunks):
  start=index*CHUNK_SIZE; end=min(start+CHUNK_SIZE,len(data))
  raw=any(start<b and end>a for a,b in hot)
  chunk=data[start:end]
  body.extend(chunk if raw else zlib.compress(chunk,9)); offsets.append(len(body)); flags.append(1 if raw else 0)
 header=CHUNK_MAGIC+identity+struct.pack('<IIII',len(data),CHUNK_SIZE,chunks,FORMAT_VERSION)+b''.join(struct.pack('<I',offset) for offset in offsets)+bytes(flags)
 temporary=PACK.with_name(PACK.name+f'.{os.getpid()}.staging')
 temporary.write_bytes(header+body); temporary.replace(PACK)
def main():
 parser=argparse.ArgumentParser(description=__doc__);parser.add_argument('command',choices=['refresh','check','stage']);parser.add_argument('destination',nargs='?');args=parser.parse_args()
 manifest=json.loads(MANIFEST.read_text())
 if args.command=='refresh':
  subprocess.run([sys.executable,str(ROOT/'scripts/build-dictionary-pack.py')],check=True,stdout=subprocess.DEVNULL)
  manifest=json.loads(MANIFEST.read_text())
 if manifest.get('schema')!=3 or manifest.get('dictionary')!='roman-nepali-v2-pilot-v1':
  raise SystemExit('The app requires the standalone Roman Nepali dictionary; run engine-data.py refresh')
 # A clean source checkout intentionally excludes the private alias exports.
 # Fetch the independently hashed compiled runtime in that case; local data
 # authoring still validates every available source and refresh needs exports.
 raw_sources = ('data/compiled/roman-nepali-intentional.tsv.gz', 'data/compiled/roman-nepali-typos.tsv.gz', 'data/compiled/roman-nepali-reviewed.json')
 missing = [name for name in raw_sources if not (ROOT/name).exists()]
 pack_only = os.environ.get('NEPTYPE_PACK_ONLY') == '1' or len(missing) == len(raw_sources)
 if missing and not pack_only:
  raise SystemExit('Incomplete dictionary exports; restore all source files or explicitly use NEPTYPE_PACK_ONLY=1')
 if pack_only and not SOURCE.exists():
  subprocess.run([sys.executable,str(ROOT/'scripts/fetch-runtime-dictionary.py')],check=True)
 for name,expected in manifest['sources'].items():
  if pack_only and not (ROOT/name).exists() and name in raw_sources:
   continue
  if digest(ROOT/name)!=expected: raise SystemExit('Dictionary source changed; review and run scripts/engine-data.py refresh: '+name)
 if not SOURCE.exists():
  if pack_only: raise SystemExit('Verified runtime download did not produce the dictionary pack')
  subprocess.run([sys.executable,str(ROOT/'scripts/build-dictionary-pack.py')],check=True,stdout=subprocess.DEVNULL)
  if json.loads(MANIFEST.read_text())!=manifest: raise SystemExit('Regenerated dictionary does not match the pinned manifest')
 if digest(SOURCE)!=manifest['sha256']: raise SystemExit('Dictionary pack does not match its pinned fingerprint')
 build_container()
 if args.command=='stage':
  if not args.destination: parser.error('stage needs a destination')
  out=Path(args.destination);out.mkdir(parents=True,exist_ok=True)
  # Remove obsolete platform snapshots from earlier builds. The current data
  # lives only inside the shared engine, never in these legacy TSV resources.
  for name in ['google-ne-aliases.tsv','google-ne-lexicon.tsv','aksharantar-indiccorp-v1.tsv','aksharantar-indiccorp-v1.manifest.json','nepali-authored-v1.json','nepali-authored-v1.tsv','AKSHARANTAR-PROVENANCE.json']:
   (out/name).unlink(missing_ok=True)
   (out/'Licenses'/name).unlink(missing_ok=True)
  (out/'neptype-dictionaries.json').write_text(json.dumps(manifest,indent=2,sort_keys=True)+'\n')
  shutil.copyfile(ROOT/'data/compiled/roman-nepali.manifest.json',out/'ROMAN-NEPALI-PROVENANCE.json')
  shutil.copyfile(ROOT/'engine/data/RUST-LICENSES.txt',out/'RUST-LICENSES.txt')
  for name in ['CMUDICT-LICENSE.txt','GOOGLE-NE-ATTRIBUTION.txt','AKSHARANTAR-ATTRIBUTION.txt']: shutil.copyfile(ROOT/'data/sources'/name,out/name)
 print('Embedded dictionary:',manifest['id'])
if __name__=='__main__':main()
