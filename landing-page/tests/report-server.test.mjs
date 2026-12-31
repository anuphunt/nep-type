import test from 'node:test';
import assert from 'node:assert/strict';
import {handleReport, maxBytes, reportFrom} from '../report-server.mjs';
import {summarize} from '../report-summary.mjs';

const word = {kind:'word', typed:'jharna', gave:'झर्न', expected:'झरना', platform:'web', mode:'mixed'};
function send(body, {headers = {'content-type':'application/json'}, method = 'POST', save, file} = {}) {
  const saved = [];
  const request = new Request('https://neptype.com/api/report', {method, headers, body:method === 'GET' ? undefined : typeof body === 'string' ? body : JSON.stringify(body)});
  return handleReport(request, {save:save || (async (...entry) => { saved.push(entry); }), file, now:() => new Date('2026-12-14T20:00:00Z'), id:() => 'one'})
    .then(response => ({status:response.status, saved}));
}

test('a word report is stored with only the fields on the form', async () => {
  const {status, saved} = await send({...word, email:'someone@example.com', app:'com.example.bank', ip:'203.0.113.9'},
    {headers:{'content-type':'application/json', 'x-nf-client-connection-ip':'203.0.113.9', 'user-agent':'Example/1'}});
  assert.equal(status, 200);
  assert.deepEqual(saved, [['2026-12-14/one', {...word, received:'2026-12-14T20:00:00.000Z'}]]);
});
test('the right word, sentence and comment are optional', async () => {
  assert.equal((await send({kind:'word', typed:'jharna', platform:'ios'})).saved.length, 1);
});
test('empty, malformed and oversized reports are refused', async () => {
  for (const body of [{}, {kind:'word', gave:'झर्न'}, {kind:'other', typed:'jharna'}, [], 'null', '{']) {
    const {status, saved} = await send(body);
    assert.equal(status, 400); assert.equal(saved.length, 0);
  }
  assert.equal((await send({...word, comment:'क'.repeat(maxBytes)})).status, 413);
  assert.equal((await send(word, {headers:{'content-type':'text/plain'}})).status, 415);
  assert.equal((await send(word, {method:'GET'})).status, 405);
});
test('a filled hidden field looks accepted but stores nothing', async () => {
  const {status, saved} = await send({...word, website:'https://spam.example'});
  assert.equal(status, 200); assert.equal(saved.length, 0);
});
test('a storage failure is reported so the form can keep the text', async () => {
  assert.equal((await send(word, {save:async () => { throw Error('down'); }})).status, 503);
});
test('a GitHub failure never loses the report or shows an error', async t => {
  const logged = t.mock.method(console, 'error', () => {});
  const {status, saved} = await send(word, {file:async () => { throw Error('GitHub answered 500'); }});
  assert.equal(status, 200); assert.equal(saved.length, 1);
  assert.doesNotMatch(logged.mock.calls.flatMap(call => call.arguments).join(' '), /jharna|झर्न/);
});
test('values are trimmed to size, unknown labels dropped and Nepali joiners kept', () => {
  const report = reportFrom({typed:' a\u0000b ', gave:'झर्‍यो', sentence:'क'.repeat(900), platform:'toaster', mode:'x', version:'<script>'});
  assert.equal(report.typed, 'a b'); assert.equal(report.gave, 'झर्‍यो'); assert.equal(report.sentence.length, 300);
  assert.equal(report.platform, 'unknown'); assert.ok(!('mode' in report) && !('version' in report));
});
test('a word revision is kept only when it is one', () => {
  for (const words of [0, 42, 999999999]) assert.equal(reportFrom({...word, words}).words, words);
  for (const words of [undefined, null, '42', 'new', -1, 1.5, 1000000000]) assert.deepEqual(reportFrom({...word, words}), word);
});
test('the summary ranks repeated words and lists other problems', () => {
  const text = summarize([word, {...word, typed:'Jharna'}, {kind:'word', typed:'ukusmukus', comment:'missing'}, {kind:'other', platform:'mac', version:'0.1.9', comment:'Crashed'}]);
  assert.match(text, /^2×  jharna → झर्न   want झरना \(2\)\n1×  ukusmukus → \(nothing\)\n      missing\n\nOther problems\n  \[mac 0\.1\.9\] Crashed$/);
  assert.equal(summarize([]), 'No reports yet.');
});
