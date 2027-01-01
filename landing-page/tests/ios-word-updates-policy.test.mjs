import test from 'node:test';
import assert from 'node:assert/strict';
import {iosWordUpdatesPublished, legalPages, privacyBeforeWordFixes, privacySections, withIosWordUpdates, withWordUpdates} from '../legal-pages.mjs';

const text = sections => JSON.stringify(sections);
const headings = {en: 'Checking for word fixes', ne: 'शब्द सुधार आएको छ कि भनेर हेर्ने'};
const statements = {
  en: [/iPhone and iPad app checks neptype\.com about once a day/, /in the background or when you open the app/, /does not depend on the analytics setting/, /iOS decides when/, /Background App Refresh in Settings/, /no typed text, no app version/, /receives your IP address/, /keyboard never makes this request/],
  ne: [/iPhone र iPad को एपले दिनको करिब एक पटक neptype\.com/, /पृष्ठभूमिमा वा एप खोल्दा/, /एनालिटिक्सको सेटिङमा भर पर्दैन/, /iOS ले तय गर्छ/, /Settings को Background App Refresh/, /लेखेको पाठ, एपको संस्करण/, /IP ठेगाना पाउँछ/, /किबोर्डले यो अनुरोध कहिल्यै गर्दैन/],
};
const after = {
  en: [/Netlify serves this website, its fonts and word fixes for the NepType apps\. When/, /app version and word list number when known, and the time/],
  ne: [/यो वेबसाइट, फन्ट र NepType एपका शब्द सुधार Netlify बाट उपलब्ध हुन्छन्। वेबसाइट/, /एपको संस्करण र शब्द सूचीको नम्बर, र समय/],
};

test('the check on iPhone and iPad is in the privacy policy exactly when it is published', () => {
  for (const locale of ['en', 'ne'])
    assert.equal(statements[locale][0].test(text(legalPages.privacy[locale].sections)), iosWordUpdatesPublished, locale);
});

test('publishing it says what is checked and what the server receives, in both languages, with or without Android', () => {
  for (const locale of ['en', 'ne']) {
    const now = privacyBeforeWordFixes[locale];
    for (const sections of [now, withWordUpdates(locale, now, true)]) {
      const then = withIosWordUpdates(locale, sections, true);
      const [added, ...more] = then.filter(([heading]) => heading === headings[locale]);
      assert.equal(more.length, 0, locale);
      for (const statement of statements[locale]) assert.match(text(added), statement, locale);
      for (const sentence of after[locale]) assert.match(text(then), sentence, locale);
    }
  }
});

test('it joins the section that another app already has', () => {
  for (const locale of ['en', 'ne']) {
    const sections = withIosWordUpdates(locale, [[headings[locale], 'Another app.']], true);
    assert.equal(sections.length, 1, locale);
    const [, first, {blocks}] = sections[0];
    assert.equal(first, 'Another app.', locale);
    assert.equal(blocks.length, 1, locale);
    assert.match(blocks[0], statements[locale][0], locale);
  }
});

test('the text for voice typing on iPhone still finds its sentences', () => {
  for (const locale of ['en', 'ne']) {
    const words = withIosWordUpdates(locale, privacyBeforeWordFixes[locale], true);
    const before = text(words), voice = text(privacySections(locale, words, false, true, true));
    assert.notEqual(voice, before, locale);
    // Its own section, and at least the sentences it rewords in the text without word fixes.
    const plain = privacyBeforeWordFixes[locale];
    const changed = sections => privacySections(locale, sections, false, true, true).filter(section => !sections.some(other => text(other) === text(section))).length;
    assert.equal(changed(words), changed(plain), locale);
  }
});
