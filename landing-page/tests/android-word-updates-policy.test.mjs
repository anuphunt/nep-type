import test from 'node:test';
import assert from 'node:assert/strict';
import {androidWordUpdatesPublished, legalPages, withWordUpdates} from '../legal-pages.mjs';

const text = sections => JSON.stringify(sections);
const headings = {en: 'Checking for word fixes', ne: 'शब्द सुधार आएको छ कि भनेर हेर्ने'};
const statements = {
  en: [/about once a day/, /in the background or when you open the app/, /does not depend on the analytics setting/, /no typed text, no app version/, /receives your IP address/, /keyboard never makes this request/],
  ne: [/दिनको करिब एक पटक/, /पृष्ठभूमिमा वा एप खोल्दा/, /एनालिटिक्सको सेटिङमा भर पर्दैन/, /लेखेको पाठ, एपको संस्करण/, /IP ठेगाना पाउँछ/, /किबोर्डले यो अनुरोध कहिल्यै गर्दैन/],
};
// Easy to misread, or incomplete, once the app fetches words.
const before = {
  en: [/NepType makes no version request of its own/, /serves this website and its fonts\./, /app version when known, and/],
  ne: [/संस्करणबारे कुनै अनुरोध पठाउँदैन/, /यो वेबसाइट र फन्टहरू Netlify/, /एपको संस्करण र समय पनि/],
};
const after = {
  en: [/Google Play checks for new app versions/, /the word fixes for the Android app/, /app version and word list number when known/],
  ne: [/नयाँ संस्करण Google Play ले हेर्छ/, /Android एपका शब्द सुधार Netlify/, /शब्द सूचीको नम्बर, र समय/],
};

test('the daily check is in the privacy policy exactly when it is published', () => {
  for (const locale of ['en', 'ne'])
    assert.equal(text(legalPages.privacy[locale].sections).includes(headings[locale]), androidWordUpdatesPublished, locale);
});

test('publishing it says what is checked, what the server receives and leaves nothing misleading', () => {
  for (const locale of ['en', 'ne']) {
    const now = legalPages.privacy[locale].sections;
    const then = androidWordUpdatesPublished ? now : withWordUpdates(locale, now, true);
    if (!androidWordUpdatesPublished) {
      assert.equal(then.length, now.length + 1, locale);
      for (const sentence of before[locale]) assert.match(text(now), sentence, locale);
    }
    const added = then.find(([heading]) => heading === headings[locale]);
    for (const statement of statements[locale]) assert.match(added[1], statement, locale);
    for (const sentence of before[locale]) assert.doesNotMatch(text(then), sentence, locale);
    for (const sentence of after[locale]) assert.match(text(then), sentence, locale);
  }
});
