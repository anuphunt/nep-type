import test from 'node:test';
import assert from 'node:assert/strict';
import {androidVoicePublished, iosVoicePublished, legalPages, macVoicePublished, privacySections} from '../legal-pages.mjs';

const headings = {en: 'Voice typing on iPhone and iPad (Beta)', ne: 'iPhone र iPad मा बोलेर लेख्ने सुविधा (बिटा)'};
// These tests start from the page without voice typing, which is what the site shows until a release has it.
const waiting = {skip: androidVoicePublished || macVoicePublished || iosVoicePublished ? 'voice typing is published' : false};
const text = sections => JSON.stringify(sections);
const statements = {
  en: [/is a beta feature/, /app turns your speech into text on your device/, /audio is not stored, and it is not sent anywhere/, /needs the microphone and Full Access/, /microphone is open during a voice session, which you start/, /when you turn it off, when you lock the phone, or by itself after 1 hour without dictation/, /5 or 15 minutes instead/, /no passcode, locking it may not end the session, so the session then always ends after 5 minutes/, /in memory for at most 5 minutes/, /never saved/, /practise voice typing in the NepType app/, /open only for that one sentence, and its text is not saved or counted/, /only counts and ranges, never audio or dictated text/],
  ne: [/बिटा चरणमा छ/, /एपले तपाईंको बोलीलाई तपाईंको उपकरणमै पाठमा बदल्छ/, /आवाज कतै राखिँदैन र कतै पठाइँदैन/, /माइक्रोफोन र Full Access दुवै चाहिन्छ/, /भ्वाइस सेसन चलुन्जेल माइक्रोफोन खुला रहन्छ/, /बन्द गर्दा, फोन लक गर्दा वा १ घण्टासम्म बोलेर नलेख्दा/, /५ वा १५ मिनेट/, /पासकोड छैन भने लक गर्दा सेसन नसकिन सक्छ/, /बढीमा ५ मिनेट मेमोरीमा मात्र/, /कहिल्यै सेभ हुँदैन/, /अभ्यास पनि गर्न सकिन्छ/, /एउटा वाक्यका लागि मात्र माइक्रोफोन खुल्छ, र त्यसको पाठ न राखिन्छ न गनिन्छ/, /गन्ती र मोटामोटी दायरा मात्र हुन्छन्/],
};
// What the page with Android's voice typing says and iPhone makes untrue.
const untrue = {
  en: [/has no analytics code and does not require Full Access/, /or said, at what time or in which app/, /On Android, for voice typing only/],
  ne: [/एनालिटिक्सको कोड छैन र Full Access चाहिँदैन/, /कति बजे र कुन एपमा भन्ने टिपिँदैन/, /Android मा बोलेर लेख्दा मात्र एपले/],
};
const reworded = {
  en: [/extension works offline and sends nothing itself\. Typing does not require Full Access\. Voice typing on iPhone and iPad needs/, /work out these ranges on your device, and the keyboard hands its part to the app without saving it/, /On Android, for voice typing, it also notes the ranges/, /one event per dictation/, /original wording was restored, how the dictation ended and any error code, how long loading and writing took, the typing mode, the speech model’s version/, /event shows about when you dictated/],
  ne: [/अफलाइन चल्छ र आफैँ केही पठाउँदैन। टाइप गर्न Full Access चाहिँदैन। iPhone र iPad मा बोलेर लेख्न भने/, /उपकरणमै निकाल्छन्, र किबोर्डले आफ्नो भाग कतै नराखी एपलाई दिन्छ/, /Android मा बोलेर लेख्दा तल बताइएका/, /हरेक पटकको एउटा घटना/, /सुरुको पाठ फर्काइयो कि फर्काइएन, .*त्रुटि भए त्यसको कोड, .*मोडेलको संस्करण/, /समय पनि त्यसबाट मोटामोटी थाहा हुन्छ/],
};

test('voice typing on iPhone is in the privacy policy exactly when it is published', () => {
  for (const locale of ['en', 'ne'])
    assert.equal(text(legalPages.privacy[locale].sections).includes(headings[locale]), iosVoicePublished, locale);
});

test('publishing it adds the statements and leaves no sentence untrue', waiting, () => {
  for (const locale of ['en', 'ne']) {
    const written = legalPages.privacy[locale].sections;
    const android = privacySections(locale, written, true, true, false), after = privacySections(locale, written, true, true, true);
    assert.equal(after.length, android.length + 1, locale);
    const added = after.find(([heading]) => heading === headings[locale]);
    for (const statement of statements[locale]) assert.match(added[1], statement, locale);
    for (const sentence of untrue[locale]) {
      assert.match(text(android), sentence, locale);
      assert.doesNotMatch(text(after), sentence, locale);
    }
    for (const sentence of reworded[locale]) assert.match(text(after), sentence, locale);
    // Only the Mac and Android sections say that the microphone is open only during dictation.
    const only = locale === 'en' ? /used only while voice typing is active/ : /बोलेर लेखिरहेको बेला मात्र माइक्रोफोन/;
    for (const [heading, body] of after) if (only.test(body)) assert.match(heading, /Mac|Android/, locale);
  }
});

test('it is not published before Android', () => {
  assert.ok(!iosVoicePublished || androidVoicePublished);
  assert.throws(() => privacySections('en', legalPages.privacy.en.sections, false, false, true));
});
