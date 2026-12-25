import test from 'node:test';
import assert from 'node:assert/strict';
import {handleAdmin, maxWrong} from '../admin-server.mjs';

const id = '3f1c9a52-7f0e-4c3b-9b1a-2f6f0c8f1d11', bytes = text => new TextEncoder().encode(text);
const files = new Map([[`${id}/person.json`, bytes('{"name":"A","email":"a@example.com","x":"a_1"}')], [`${id}/read-01.wav`, bytes('0123456789')], [`${id}/own-01.wav`, bytes('x')], [`${id}/own-01.txt`, bytes('उत्तर')]]);
const now = Date.parse('2026-12-25T10:00:00Z');
function site(extra = {}) {
  const taken = new Set();
  const options = {passcode:'right one', secret:'test secret', now, store:{list:async () => [...files.keys()], read:async key => files.has(key) ? {bytes:files.get(key), details:{received:'2026-12-25T09:00:00Z'}} : null},
    tries:{take:async key => !taken.has(key) && Boolean(taken.add(key)), giveBack:async key => taken.delete(key)}, ...extra};
  const call = (path, init) => handleAdmin(new Request(`https://recorder.example/api/admin/${path}`, init), {...options, ...init?.with});
  const signIn = passcode => call('sign-in', {method:'POST', headers:{'content-type':'application/json'}, body:JSON.stringify({passcode})});
  return {call, signIn, cookie:async () => (await signIn('right one')).headers.get('set-cookie').split(';')[0]};
}

test('nothing is readable without signing in', async () => {
  const {call} = site();
  for (const path of ['people', `clip/${id}/read-01`]) for (const cookie of ['', 'recorder-admin=', `recorder-admin=${now + 1e9}.wrong`]) assert.equal((await call(path, {headers:{cookie}})).status, 401);
});
test('the page stays shut when no passcode is set', async () => {
  for (const missing of [{passcode:undefined}, {secret:''}]) { const {call, signIn} = site(missing); assert.equal((await call('people')).status, 503); assert.equal((await signIn('undefined')).status, 503); }
});
test('the right passcode opens the list, grouped by person, for 12 hours', async () => {
  const {call, signIn, cookie} = site(), set = (await signIn('right one')).headers.get('set-cookie');
  for (const part of ['HttpOnly', 'SameSite=Strict', 'Secure']) assert.ok(set.includes(part));
  const headers = {cookie:await cookie()};
  assert.deepEqual((await (await call('people', {headers})).json()).people, [{id, name:'A', email:'a@example.com', x:'a_1', clips:['read-01', 'own-01'], said:{'own-01':'उत्तर'}, received:'2026-12-25T09:00:00Z'}]);
  assert.equal((await call('people', {headers, with:{now:now + 13 * 3_600_000}})).status, 401);
  assert.equal((await call('people', {headers, with:{secret:'another'}})).status, 401);
});
test('wrong passcodes run out for the day, even when sent all at once', async () => {
  const {signIn} = site();
  const statuses = (await Promise.all(Array.from({length:50}, (_, i) => signIn(String(i))))).map(({status}) => status);
  assert.equal(statuses.filter(status => status === 401).length, maxWrong); assert.equal(statuses.filter(status => status === 429).length, 50 - maxWrong);
  assert.equal((await signIn('right one')).status, 429);
});
test('signing in correctly does not use up tries', async () => {
  const {signIn} = site();
  for (let i = 0; i < maxWrong * 2; i++) assert.equal((await signIn('right one')).status, 200);
});
test('audio is sent whole or in part, and only for known clips', async () => {
  const {call, cookie} = site(), headers = {cookie:await cookie()}, clip = `clip/${id}/read-01`;
  assert.equal(await (await call(clip, {headers})).text(), '0123456789');
  const part = await call(clip, {headers:{...headers, range:'bytes=2-4'}});
  assert.equal(part.status, 206); assert.equal(await part.text(), '234'); assert.equal(part.headers.get('content-range'), 'bytes 2-4/10');
  assert.equal((await call(clip, {headers:{...headers, range:'bytes=20-'}})).status, 416);
  for (const path of [`clip/${id}/person.json`, `clip/${id}/read-02`, `clip/../read-01`]) assert.equal((await call(path, {headers})).status, 404);
});
