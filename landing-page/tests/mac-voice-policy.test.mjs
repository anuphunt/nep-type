import test from 'node:test';
import assert from 'node:assert/strict';
import {readFile} from 'node:fs/promises';
import {legalPages, macVoicePublished, privacySections} from '../legal-pages.mjs';

const headings = {en: 'Voice typing on the Mac (Beta)', ne: 'Mac मा बोलेर लेख्ने सुविधा (बिटा)'};
// The page as it is now, with the phones' sections if they are published. Below only the Mac is switched.
const written = locale => legalPages.privacy[locale].sections.filter(([heading]) => heading !== headings[locale]);
const statements = {
  en: [/on the Mac is a beta feature/, /speech into text on your Mac/, /speech model comes with the app/, /microphone is used only while voice typing is active/, /audio is not stored, and it is not sent anywhere/],
  ne: [/Mac मा .* बिटा चरणमा छ/, /बोलीलाई तपाईंको Mac मै पाठमा बदल्छ/, /मोडेल एपसँगै आउँछ/, /बोलेर लेखिरहेको बेला मात्र माइक्रोफोन प्रयोग हुन्छ/, /आवाज कतै राखिँदैन र कतै पठाइँदैन/],
};

// The update feed offers the release in mac-release.json, so voice typing there needs the policy.
const problem = (release, published) => typeof release.voiceTyping !== 'boolean' ? 'voiceTyping must be true or false'
  : release.voiceTyping && !published ? 'voice typing is offered and the privacy policy does not cover it' : null;

test('voice typing is in the privacy policy exactly when it is published', () => {
  for (const locale of ['en', 'ne']) {
    const sections = legalPages.privacy[locale].sections;
    assert.equal(sections.length - written(locale).length, macVoicePublished ? 1 : 0, locale);
    assert.deepEqual(privacySections(locale, written(locale), false, false, false), written(locale), locale);
  }
});

test('the published section makes the five statements and changes nothing else', () => {
  for (const locale of ['en', 'ne']) {
    const sections = privacySections(locale, written(locale), true, false, false), added = sections.filter(([heading]) => heading === headings[locale]);
    assert.equal(added.length, 1, locale);
    for (const statement of statements[locale]) assert.match(added[0][1], statement, locale);
    assert.doesNotMatch(added[0][1], /analytic|एनालिटिक्स/i, locale);
    assert.deepEqual(sections.filter(section => section !== added[0]), written(locale), locale);
  }
});

test('the Mac release says whether it has voice typing, and never before the policy does', async () => {
  const release = JSON.parse(await readFile(new URL('../mac-release.json', import.meta.url), 'utf8'));
  assert.equal(problem(release, macVoicePublished), null);
  assert.ok(problem({}, true));
  assert.ok(problem({voiceTyping: 'false'}, true));
  assert.ok(problem({voiceTyping: true}, false));
  assert.equal(problem({voiceTyping: true}, true), null);
});
