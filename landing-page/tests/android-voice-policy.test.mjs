import test from 'node:test';
import assert from 'node:assert/strict';
import {androidVoicePublished, legalPages, macVoicePublished, privacySections} from '../legal-pages.mjs';

const headings = {en: 'Voice typing on Android (Beta)', ne: 'Android मा बोलेर लेख्ने सुविधा (बिटा)'};
// These tests start from the page without voice typing, which is what the site shows until a release has it.
const waiting = {skip: androidVoicePublished || macVoicePublished ? 'voice typing is published' : false};
const text = sections => JSON.stringify(sections);
const statements = {
  en: [/on Android is a beta feature/, /speech into text on your phone/, /speech model comes with the app/, /microphone is used only while voice typing is active/, /audio is not stored, and it is not sent anywhere/, /only counts and ranges, never audio or dictated text/],
  ne: [/Android मा .* बिटा चरणमा छ/, /बोलीलाई तपाईंको फोनमै पाठमा बदल्छ/, /मोडेल एपसँगै आउँछ/, /बोलेर लेखिरहेको बेला मात्र माइक्रोफोन प्रयोग हुन्छ/, /आवाज कतै राखिँदैन र कतै पठाइँदैन/, /गन्ती र मोटामोटी दायरा मात्र हुन्छन्, आवाज वा बोलेको पाठ कहिल्यै हुँदैन/],
};
// Sentences that stop being true when the Android app sends the ranges.
const untrue = {
  en: [/keyboard notes only the date, and the app/, /what you typed, how much/, /deletes dates that have not/, /contents, text lengths/],
  ne: [/किबोर्डले मिति मात्र टिप्छ र एपले/, /कति लेखियो, कति बजे/, /पठाउन बाँकी मिति मेटिन्छन्/, /क्लिपबोर्ड, पाठको लम्बाइ/],
};
const reworded = {
  en: [/On Android, for voice typing, it also notes the ranges/, /keyboard sends nothing itself/, /what you typed or said/, /deletes dates and ranges/, /exact text lengths/, /On Android, for voice typing only, the app sends broad ranges/],
  ne: [/Android मा बोलेर लेख्दा तल बताइएका मोटामोटी दायरा/, /किबोर्ड आफैँले केही पठाउँदैन/, /के लेखियो वा बोलियो/, /मिति र दायरा मेटिन्छन्/, /ठ्याक्कै लम्बाइ/, /Android मा बोलेर लेख्दा मात्र एपले/],
};

test('voice typing on Android is in the privacy policy exactly when it is published', () => {
  for (const locale of ['en', 'ne'])
    assert.equal(text(legalPages.privacy[locale].sections).includes(headings[locale]), androidVoicePublished, locale);
});

test('publishing it adds the statements and leaves no sentence untrue', waiting, () => {
  for (const locale of ['en', 'ne']) {
    const before = legalPages.privacy[locale].sections, after = privacySections(locale, before, false, true);
    assert.equal(after.length, before.length + 1, locale);
    const added = after.find(([heading]) => heading === headings[locale]);
    for (const statement of statements[locale]) assert.match(added[1], statement, locale);
    for (const sentence of untrue[locale]) {
      assert.match(text(before), sentence, locale);
      assert.doesNotMatch(text(after), sentence, locale);
    }
    for (const sentence of reworded[locale]) assert.match(text(after), sentence, locale);
  }
});

test('only the phone analytics paragraphs change, and the ranges are said of Android alone', waiting, () => {
  for (const locale of ['en', 'ne']) {
    const before = legalPages.privacy[locale].sections, after = privacySections(locale, before, false, true);
    const changed = after.filter(section => !before.some(old => text(old) === text(section)));
    assert.equal(changed.length, 3, locale);
    for (const section of changed) assert.match(section[1], /Android/, locale);
  }
});

test('the Mac and Android sections can be published in either order', waiting, () => {
  for (const locale of ['en', 'ne']) {
    const before = legalPages.privacy[locale].sections;
    assert.equal(privacySections(locale, before, true, true).length, before.length + 2, locale);
    assert.deepEqual(privacySections(locale, before, false, false), before, locale);
  }
});
