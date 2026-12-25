import test from 'node:test';
import assert from 'node:assert/strict';
import {handleRecording, maxAudioBytes} from '../record-server.mjs';
import {agreement, lines} from '../record/lines.js';
import {wav} from '../record/wav.js';

const id = '3f1c9a52-7f0e-4c3b-9b1a-2f6f0c8f1d11';
const audio = new Uint8Array(await wav([new Float32Array(1600).fill(.2)], 16000).arrayBuffer());
async function send({path = `${id}/read-01`, type = 'audio/wav', body = audio, method = 'POST', agreed = agreement, save} = {}) {
  const saved = [];
  const request = new Request(`https://neptype.com/api/recording/${path}`, {method, headers:{'content-type':type, 'x-agreement':agreed, 'x-nf-client-connection-ip':'203.0.113.9'}, body:method === 'GET' ? undefined : body});
  const response = await handleRecording(request, {save:save || (async (...entry) => { saved.push(entry); }), now:() => new Date('2026-12-25T10:00:00Z')});
  return {status:response.status, saved};
}

test('there are 20 sentences to read and 5 to make up, each with its own id', () => {
  assert.deepEqual(['read', 'own'].map(kind => lines.filter(line => line.kind === kind).length), [20, 5]);
  assert.equal(new Set(lines.map(line => line.id)).size, 25);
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
test('what someone said is kept only for their own sentences', async () => {
  const body = JSON.stringify({said:' आज gym गएँ\n'}), type = 'application/json';
  const {saved} = await send({path:`${id}/own-01`, type, body});
  assert.equal(saved[0][0], `${id}/own-01.txt`); assert.equal(new TextDecoder().decode(saved[0][1]), 'आज gym गएँ');
  assert.equal((await send({type, body})).status, 415);
  for (const bad of ['{', '{}', '{"said":" "}', 'null']) assert.equal((await send({path:`${id}/own-01`, type, body:bad})).status, 400);
});
test('a storage failure is reported so the page can try again', async () => {
  assert.equal((await send({save:async () => { throw Error('down'); }})).status, 503);
});
