import test from 'node:test';
import assert from 'node:assert/strict';
import {legalPages, windowsWordUpdatesPublished, withWindowsWordUpdates} from '../legal-pages.mjs';

const text = sections => JSON.stringify(sections);
const headings = {en: 'Checking for word fixes', ne: 'शब्द सुधार आएको छ कि भनेर हेर्ने'};
const statements = {
  en: [/On Windows, NepType checks neptype\.com about once a day/, /open or waiting in the notification area/, /“Check for updates automatically” does not stop it/, /no typed text, no app version/, /receives your IP address/, /keyboard never makes this request/],
  ne: [/Windows मा NepType ले दिनको करिब एक पटक neptype\.com/, /नोटिफिकेसन एरियामा/, /“Check for updates automatically” बन्द गरे पनि यो रोकिँदैन/, /लेखेको पाठ, एपको संस्करण/, /IP ठेगाना पाउँछ/, /किबोर्डले यो अनुरोध कहिल्यै गर्दैन/],
};
const after = {
  en: [/Netlify serves this website, its fonts and word fixes for the NepType apps\. When/, /app version and word list number when known, and the time/],
  ne: [/यो वेबसाइट, फन्ट र NepType एपका शब्द सुधार Netlify बाट उपलब्ध हुन्छन्। वेबसाइट/, /एपको संस्करण र शब्द सूचीको नम्बर, र समय/],
};

test('the check on Windows is in the privacy policy exactly when it is published', () => {
  for (const locale of ['en', 'ne'])
    assert.equal(statements[locale][0].test(text(legalPages.privacy[locale].sections)), windowsWordUpdatesPublished, locale);
});

test('publishing it says what is checked and what the server receives, in both languages', () => {
  for (const locale of ['en', 'ne']) {
    const now = legalPages.privacy[locale].sections;
    const then = windowsWordUpdatesPublished ? now : withWindowsWordUpdates(locale, now, true);
    const [added, ...more] = then.filter(([heading]) => heading === headings[locale]);
    assert.equal(more.length, 0, locale);
    for (const statement of statements[locale]) assert.match(text(added), statement, locale);
    for (const sentence of after[locale]) assert.match(text(then), sentence, locale);
  }
});

test('it joins the section that another app already has', () => {
  for (const locale of ['en', 'ne']) {
    const sections = withWindowsWordUpdates(locale, [[headings[locale], 'Another app.']], true);
    assert.equal(sections.length, 1, locale);
    const [, first, {blocks}] = sections[0];
    assert.equal(first, 'Another app.', locale);
    assert.equal(blocks.length, 1, locale);
    assert.match(blocks[0], statements[locale][0], locale);
  }
});
