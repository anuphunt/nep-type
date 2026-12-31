import test from 'node:test';
import assert from 'node:assert/strict';
import {fileIssue, issueFor} from '../report-github.mjs';

const word = {kind:'word', typed:'jharna', gave:'झर्न', expected:'झरना', platform:'web', mode:'mixed', received:'2026-12-14T20:00:00.000Z'};
function github({isPrivate = true, commentStatus = 201} = {}) {
  const calls = [], numbers = new Map(); let next = 1;
  const request = async (url, options) => {
    const path = url.replace('https://api.github.com/repos/o/r', '');
    if (!path) return Response.json({private:isPrivate});
    calls.push({path, ...JSON.parse(options.body)});
    return path === '/issues' ? Response.json({number:next++}, {status:201}) : Response.json({}, {status:commentStatus});
  };
  const file = report => fileIssue(report, {repo:'o/r', token:'test', request, issues:{get:async key => numbers.get(key), set:async (key, value) => numbers.set(key, value)}});
  return {calls, file};
}

test('a new word opens an issue and a repeat becomes a comment', async () => {
  const {calls, file} = github();
  assert.equal(await file(word), 1);
  assert.equal(await file({...word, typed:'Jharna', expected:undefined, platform:'ios'}), 1);
  assert.equal(await file({...word, typed:'dhilo'}), 2);
  assert.deepEqual(calls.map(call => call.path), ['/issues', '/issues/1/comments', '/issues']);
  assert.equal(calls[0].title, 'jharna → झर्न, want झरना');
  assert.deepEqual(calls[0].labels, ['word', 'web']);
});
test('a deleted issue is replaced, other failures are not hidden', async () => {
  const gone = github({commentStatus:410}); await gone.file(word); assert.equal(await gone.file(word), 2);
  const broken = github({commentStatus:500}); await broken.file(word); await assert.rejects(broken.file(word), /500/);
});
test('the issue says which word revision was in use', () => {
  assert.match(issueFor({...word, version:'0.2.0', words:42}).body, /\n\nweb · 0\.2\.0 · word revision 42 · mixed · 2026/);
  assert.match(issueFor({...word, words:0}).body, /word revision 0/);
  assert.doesNotMatch(issueFor(word).body, /revision/);
});
test('nothing is filed in a public repository', async () => {
  const {calls, file} = github({isPrivate:false});
  await assert.rejects(file(word), /not private/); assert.equal(calls.length, 0);
});
test('text from people cannot mention anyone or break out of its block', () => {
  const {body, title} = issueFor({kind:'other', platform:'mac', comment:'```\n@someone see #1\n![x](https://tracker.example/a.png)', received:'now'});
  assert.match(body, /^\*\*What happened\*\*\n````text\n```\n@someone see #1\n!\[x\].*\n````\n\nmac · now$/s);
  assert.ok(!title.includes('\n'));
});
