import test from 'node:test';
import assert from 'node:assert/strict';
import {mkdir, mkdtemp, readFile, rm, writeFile} from 'node:fs/promises';
import {tmpdir} from 'node:os';
import path from 'node:path';
import {listenPage} from '../listen.mjs';
import {handleRecording, maxAudioBytes} from '../server.mjs';
import {agreement, lines} from '../public/lines.js';
import {wav} from '../public/wav.js';

const id = '3f1c9a52-7f0e-4c3b-9b1a-2f6f0c8f1d11';
const audio = new Uint8Array(await wav([new Float32Array(1600).fill(.2)], 16000).arrayBuffer());
async function send({path = `${id}/read-01`, type = 'audio/wav', body = audio, method = 'POST', agreed = agreement, save} = {}) {
  const saved = [];
  const request = new Request(`https://recorder.example/api/recording/${path}`, {method, headers:{'content-type':type, 'x-agreement':agreed, 'x-nf-client-connection-ip':'203.0.113.9'}, body:method === 'GET' ? undefined : body});
  const response = await handleRecording(request, {save:save || (async (...entry) => { saved.push(entry); }), now:() => new Date('2026-12-25T10:00:00Z')});
  return {status:response.status, saved};
}

test('there are 35 different sentences, each with its own id, and no questions', () => {
  assert.deepEqual(['read', 'extra', 'own'].map(kind => lines.filter(line => line.kind === kind).length), [20, 15, 0]);
  for (const field of ['id', 'text']) assert.equal(new Set(lines.map(line => line[field])).size, 35);
});
test('a clip is stored with only the agreement and the time', async () => {
  const {status, saved} = await send();
  assert.equal(status, 200);
  assert.deepEqual(saved, [[`${id}/read-01.wav`, audio, {agreement, received:'2026-12-25T10:00:00.000Z'}]]);
});
test('nothing is stored without the current agreement', async () => {
  for (const agreed of ['', '2020-01-01']) { const {status, saved} = await send({agreed}); assert.equal(status, 403); assert.equal(saved.length, 0); }
});
test('unknown clips, other files and oversized audio are refused', async () => {
  for (const path of [`${id}/read-99`, 'someone/read-01', `${id}/..`]) assert.equal((await send({path})).status, 404);
  assert.equal((await send({body:new Uint8Array(100)})).status, 400);
  assert.equal((await send({body:new Uint8Array(maxAudioBytes + 1)})).status, 413);
  assert.equal((await send({type:'text/plain'})).status, 415);
  assert.equal((await send({method:'GET'})).status, 405);
});
test('a page opened before the questions were removed can still send its answers', async () => {
  const body = JSON.stringify({said:' आज gym गएँ\n'}), type = 'application/json';
  const {saved} = await send({path:`${id}/own-01`, type, body});
  assert.equal(saved[0][0], `${id}/own-01.txt`); assert.equal(new TextDecoder().decode(saved[0][1]), 'आज gym गएँ');
  assert.equal((await send({path:`${id}/own-01`})).status, 200);
  for (const path of [`${id}/read-01`, `${id}/extra-01`]) assert.equal((await send({path, type, body})).status, 415);
  for (const bad of ['{', '{}', '{"said":" "}', 'null']) assert.equal((await send({path:`${id}/own-01`, type, body:bad})).status, 400);
});
test('a name and email are stored once, apart from the clips', async () => {
  const type = 'application/json', path = `${id}/person`;
  const {status, saved} = await send({path, type, body:JSON.stringify({name:' Sample Person ', email:'person@example.com', phone:'1'})});
  assert.equal(status, 200); assert.equal(saved[0][0], `${id}/person.json`);
  assert.deepEqual(JSON.parse(new TextDecoder().decode(saved[0][1])), {name:'Sample Person', email:'person@example.com'});
  for (const x of ['sample_1', '@sample_1', 'https://x.com/sample_1?s=20', 'twitter.com/sample_1/']) {
    const {saved} = await send({path, type, body:JSON.stringify({name:'A', email:'a@example.com', x})});
    assert.equal(JSON.parse(new TextDecoder().decode(saved[0][1])).x, 'sample_1');
  }
  for (const bad of [{name:'A', email:'a@example.com', x:'not a handle'}, {name:'A', email:'a@example.com', x:'@'}, {}, {name:'A'}, {name:'', email:'a@example.com'}, {name:'A', email:'nope'}, null]) assert.equal((await send({path, type, body:JSON.stringify(bad)})).status, 400);
  assert.equal((await send({path})).status, 415);
});
test('the listening page shows names and answers as plain text', async () => {
  const folder = await mkdtemp(path.join(tmpdir(), 'recordings-'));
  try {
    await mkdir(path.join(folder, id));
    await writeFile(path.join(folder, id, 'person.json'), JSON.stringify({name:'<b>A</b>', email:'a@example.com'}));
    await writeFile(path.join(folder, id, 'read-01.wav'), audio);
    await writeFile(path.join(folder, id, 'own-01.wav'), audio); await writeFile(path.join(folder, id, 'own-01.txt'), '<img src=x>');
    assert.equal(await listenPage(folder), 1);
    const html = await readFile(path.join(folder, 'index.html'), 'utf8');
    assert.match(html, /&lt;b&gt;A&lt;\/b&gt;/); assert.match(html, /&lt;img src=x&gt;/); assert.doesNotMatch(html, /<b>A|<img/);
    assert.equal(html.match(/<audio/g).length, 2);
  } finally { await rm(folder, {recursive:true}); }
});
test('a storage failure is reported so the page can try again', async () => {
  assert.equal((await send({save:async () => { throw Error('down'); }})).status, 503);
});
