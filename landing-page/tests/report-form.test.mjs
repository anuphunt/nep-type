import test from 'node:test';
import assert from 'node:assert/strict';
import {readFile} from 'node:fs/promises';
import {reportFromHash, reportToSend, sentenceAround} from '../report-form.mjs';
import {reportFrom} from '../report-server.mjs';
import {analyticsPage, safeEvents} from '../analytics-policy.mjs';

test('an app can fill the form from the part of the link that is never sent', () => {
  const hash = '#typed=jharna&gave=%E0%A4%9D%E0%A4%B0%E0%A5%8D%E0%A4%A8&choice=%E0%A4%9D%E0%A4%B0%E0%A4%A8%E0%A4%BE&platform=android&mode=mixed&version=0.1.0';
  assert.deepEqual(reportFromHash(hash), {typed:'jharna', gave:'झर्न', sentence:'', choices:['झरना'], platform:'android', mode:'mixed', version:'0.1.0'});
  assert.equal(reportFromHash('').platform, 'web');
  assert.equal(analyticsPage('https://neptype.com/report/' + hash, ['/report/']), 'https://neptype.com/report/');
});
test('the word revision in a link reaches the sent report, and a bad one does not', () => {
  const stored = hash => reportFrom(JSON.parse(JSON.stringify(reportToSend('word', reportFromHash(hash), {typed:'jharna'}, ''))));
  assert.equal(stored('#typed=jharna&platform=ios&words=42').words, 42);
  assert.equal(stored('#typed=jharna&platform=ios&words=0').words, 0);
  for (const bad of ['', '&words=', '&words=new', '&words=-1', '&words=1.5', '&words=1000000000'])
    assert.deepEqual(stored('#typed=jharna&platform=ios' + bad), {kind:'word', platform:'ios', typed:'jharna'});
});
test('only the sentence around the word is offered', () => {
  const text = 'मेरो पिन १२३४ हो। हामी झर्न हेर्न जाने? भोलि भेटौँ।', start = text.indexOf('झर्न');
  assert.equal(sentenceAround(text, start, start + 4), 'हामी झर्न हेर्न जाने');
  assert.equal(sentenceAround('पहिलो लाइन\nझर्न', 11, 15), 'झर्न');
  assert.equal(sentenceAround('क'.repeat(400), 0, 1), '');
});
test('reports never pass through analytics', async () => {
  assert.doesNotMatch(await readFile(new URL('../report-form.mjs', import.meta.url), 'utf8'), /NepTypeAnalytics|posthog|gtag/i);
  assert.ok(![...safeEvents].some(name => name.includes('report')));
});

test('a word report is thanked in Nepali and told the word will be fixed', async () => {
  const source = await readFile(new URL('../report-form.mjs', import.meta.url), 'utf8');
  assert.match(source, /en: \{[^}]*thanks:'धन्यवाद!'[^}]*wordDone:'Thank you! We’ll fix this word in the next release\.'/s);
  assert.match(source, /kind === 'word' && words\.wordDone \|\| words\.done/);
});
