import test from 'node:test';
import assert from 'node:assert/strict';
import {readFile} from 'node:fs/promises';
import {macAppcast} from '../mac-appcast.mjs';

const release = {
  version:'0.1.8', build:'9', published:'2026-12-10T18:00:00Z', minimumMacOS:'13.0', bytes:551785438,
  url:'https://github.com/anuphunt/nep-type/releases/download/mac-v0.1.8/NepType-0.1.8-macos-universal.dmg',
  edSignature:'A'.repeat(86)+'==', notes:['Updates now install from inside the app.', 'Faster <suggestions>']
};

test('releases from before in-app updates publish no feed', async () => {
  assert.equal(macAppcast({version:'0.1.7', url:'https://example.com'}), null);
  const current = JSON.parse(await readFile(new URL('../mac-release.json', import.meta.url)));
  macAppcast(current); // the committed manifest must either be valid or produce no feed
});

test('the feed points Sparkle at the verified DMG with its build number and signature', () => {
  const xml = macAppcast(release);
  assert.match(xml, /<sparkle:version>9<\/sparkle:version>/);
  assert.match(xml, /<sparkle:shortVersionString>0\.1\.8<\/sparkle:shortVersionString>/);
  assert.match(xml, /<sparkle:minimumSystemVersion>13\.0</);
  assert.match(xml, new RegExp(`url="${release.url}" length="551785438"`));
  assert.match(xml, /sparkle:edSignature="A{86}=="/);
  assert.match(xml, /<li>Faster &lt;suggestions&gt;<\/li>/);
  assert.match(xml, /<pubDate>Thu, 10 Dec 2026 18:00:00 GMT<\/pubDate>/);
});

test('an incomplete or mismatched release never becomes an update', () => {
  for (const [key, value] of Object.entries({build:'nine', edSignature:'short', bytes:0, published:'soon', minimumMacOS:null,
    url:'https://example.com/neptype.dmg', version:'0.1'})) {
    assert.throws(() => macAppcast({...release, [key]:value}), undefined, key);
  }
  assert.throws(() => macAppcast({...release, edSignature:undefined}));
});
