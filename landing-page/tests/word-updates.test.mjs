import test from 'node:test';
import assert from 'node:assert/strict';
import {mkdir, mkdtemp, readFile, readdir, rm, writeFile} from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import {copyWordUpdates} from '../word-updates.mjs';

async function publish(t, files) {
  const root = await mkdtemp(path.join(os.tmpdir(), 'neptype-words-')), source = path.join(root, 'source'), output = path.join(root, 'dist');
  t.after(() => rm(root, {recursive:true}));
  for (const [name, text] of Object.entries(files)) {
    await mkdir(path.dirname(path.join(source, name)), {recursive:true});
    await writeFile(path.join(source, name), text);
  }
  await copyWordUpdates(source, output);
  return output;
}

test('the site builds before the first word update', async t => {
  await assert.rejects(readdir(path.join(await publish(t, {}), 'updates')), /ENOENT/);
});
test('revision 0 is published alone, before the first word update', async t => {
  const output = await publish(t, {'v1/latest.json':'{"revision": 0}\n'});
  assert.deepEqual(await readdir(path.join(output, 'updates/words/v1')), ['latest.json']);
  await assert.rejects(publish(t, {'v1/latest.json':'{"revision": 0}', 'v1/words-1.txt':'one'}), /words-0\.txt is missing/);
});
test('word updates are published byte for byte, and nothing else is', async t => {
  const output = await publish(t, {'v1/latest.json':'{"revision":2}\n', 'v1/words-1.txt':'one', 'v1/words-2.txt':'दुई\n', 'v1/.DS_Store':'x', 'notes.txt':'x'});
  assert.deepEqual((await readdir(path.join(output, 'updates/words/v1'))).sort(), ['latest.json', 'words-1.txt', 'words-2.txt']);
  assert.deepEqual(await readdir(path.join(output, 'updates/words')), ['v1']);
  assert.equal(await readFile(path.join(output, 'updates/words/v1/words-2.txt'), 'utf8'), 'दुई\n');
});
test('the build fails when latest.json is missing or names a missing file', async t => {
  await assert.rejects(publish(t, {'v1/latest.json':'{"revision":3}', 'v1/words-2.txt':'two'}), /words-3\.txt is missing/);
  await assert.rejects(publish(t, {'v1/words-2.txt':'two'}), /no latest\.json/);
});
test('latest.json is cached for five minutes at most and word files for good', async () => {
  const config = await readFile(new URL('../../netlify.toml', import.meta.url), 'utf8');
  // What Netlify does when two rules set the same header is not documented, so exactly one may match.
  const rules = [...config.matchAll(/\[\[headers\]\]\s+for = "([^"]+)"\s+\[headers\.values\]([^[]*)/g)].map(([, pattern, values]) => ({
    pattern:new RegExp(`^${pattern.replace(/[.+?^${}()|[\]\\]/g, '\\$&').replace(/:\w+/g, '[^/]+').replaceAll('*', '.*')}$`), cache:values.match(/Cache-Control = "([^"]+)"/)?.[1]}));
  const cache = address => rules.filter(rule => rule.cache && rule.pattern.test(address)).map(rule => rule.cache);
  assert.deepEqual(cache('/updates/words/v1/latest.json'), ['public, max-age=300']);
  assert.deepEqual(cache('/updates/words/v1/words-42.txt'), ['public, max-age=31536000, immutable']);
});
