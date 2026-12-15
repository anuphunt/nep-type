import test from 'node:test';
import assert from 'node:assert/strict';
import {readFile} from 'node:fs/promises';
import init, {query, dictionaryId, PadEngine} from '../engine-build/neptype_engine.js';
await init({module_or_path:await readFile(new URL('../engine-build/neptype_engine_bg.wasm',import.meta.url))});
const run = request => JSON.parse(query(JSON.stringify(request)));

test('WebAssembly matches all standalone dictionary candidate, rendering and session cases',async()=>{
  const cases=(await readFile(new URL('../../shared/fixtures/standalone-baseline.jsonl',import.meta.url),'utf8')).trim().split('\n');
  for (const line of cases) { const {request,expected}=JSON.parse(line); const value=run(request); assert.deepEqual(request.op==='session'?{trace:value.trace}:value,expected,JSON.stringify(request)); }
  assert.ok(cases.length>2000);
});
test('browser embeds the exact pinned native dictionary and source versions',async()=>{
  const manifest=JSON.parse(await readFile(new URL('../../engine/data/manifest.json',import.meta.url),'utf8'));
  assert.equal(dictionaryId(),manifest.id);
  assert.deepEqual(run({op:'info'}).dictionary,manifest);
  for(const [source,spelling] of [['bato','बाटो'],['bhaisakeko','भइसकेको']]) assert.ok(run({op:'candidates',source}).includes(spelling));
});
test('shared pad preserves explicit corrections, undo/redo, emoji ranges and repeated-word safety',()=>{
  const session = new PadEngine();
  const pad=(source,extra={})=>JSON.parse(session.request(JSON.stringify({op:"pad",source,mode:0,caret:source.length,...extra})));
  let value=pad('ma pani');const token=value.active;
  assert.equal(value.rendered.text,'म पनि');
  // A pick at the end of the word writes its space.
  value=pad('ma pani',{token,choice:'पानी'});assert.equal(value.source,'ma pani ');
  assert.equal(value.rendered.text,'म पानी ');
  assert.equal(pad('👋 ma pani ').rendered.text,'👋 म पानी ');
  assert.equal(pad('👋 ma pani ',{operation:'undo'}).rendered.text,'म पानी ');
  assert.equal(pad('ma pani',{operation:'undo'}).rendered.text,'म पनि');
  assert.equal(pad('ma pani',{operation:'redo'}).rendered.text,'म पानी ');
  assert.equal(pad('ma pani pani').rendered.text,'म पनि पनि');
});
test('a space key after a pick keeps the one space, and a mark typed there takes it',()=>{
  const pad=(session,source,extra={})=>JSON.parse(session.request(JSON.stringify({op:'pad',source,mode:0,caret:source.length,...extra})));
  const start=()=>new PadEngine();
  let session=start(),value=pad(session,'pani'),token=value.active;
  value=pad(session,'pani',{token,choice:'पानी'});assert.equal(value.source,'pani ');
  // The space key is the space the pick wrote.
  value=pad(session,'pani  ',{caret:6});assert.equal(value.source,'pani ');assert.equal(value.caret,5);
  assert.equal(value.rendered.text,'पानी ');
  // A mark typed after it takes its place.
  session=start();value=pad(session,'pani');token=value.active;
  value=pad(session,'pani',{token,choice:'पानी'});
  value=pad(session,'pani )',{caret:6});assert.equal(value.source,'pani)');assert.equal(value.caret,5);
  // A word a mark already follows gets no space at all.
  session=start();value=pad(session,'pani.',{caret:4});token=value.active;
  value=pad(session,'pani.',{token,choice:'पानी',caret:4});assert.equal(value.source,'pani.');assert.equal(value.caret,undefined);
});
test('existing Roman input remains literal in English mode and protects typed identifiers',()=>{
  const source='HTTPS://example.com `ma` foo_bar fooBar me@example.com 😀 नेपाली';
  for(const mode of [0,1,2]) assert.equal(run({op:'render',source,mode}).text,source);
  assert.equal(run({op:'render',source:'Maile yo',mode:0}).text,'मैले यो');
});
