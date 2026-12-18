import test from 'node:test';
import assert from 'node:assert/strict';
import {readFile} from 'node:fs/promises';
import {windowsDownload, windowsModeSwitch, windowsPage} from '../windows-release.mjs';
import {pages} from '../page-content.mjs';

const verifiedFixture = {
  version:'0.1.0-preview.1', verified:true, sha256:'a'.repeat(64), bytes:123,
  sourceCommit:'b'.repeat(40), signing:'unsigned', systemKeyboard:false,
  verificationUrl:'https://github.com/anuphunt/nep-type/actions/runs/123',
  url:'https://github.com/anuphunt/nep-type/releases/download/windows-v0.1.0-preview.1/NepType-0.1.0-preview.1-windows-x64-setup.exe'
};
test('pending Windows builds never expose an installer download', async () => {
  assert.equal(windowsDownload({verified:false, url:verifiedFixture.url}), null);
  const current = windowsDownload(JSON.parse(await readFile(new URL('../windows-release.json',import.meta.url))));
  if (!current) assert.match(windowsPage(current,'en').sections[0][0], /in preparation/);
});
test('a Windows preview requires an immutable installer, checksum, source and CI evidence', () => {
  assert.equal(windowsDownload(verifiedFixture), verifiedFixture);
  for (const [key,value] of Object.entries({sha256:null,sourceCommit:null,bytes:0,signing:'signed',systemKeyboard:undefined,verificationUrl:null,url:'https://example.com/setup.exe'})) {
    assert.throws(()=>windowsDownload({...verifiedFixture,[key]:value}), undefined, key);
  }
  for (const locale of ['en','ne']) assert.equal(windowsPage(verifiedFixture,locale).sections.length,5);
  assert.match(JSON.stringify(windowsPage(verifiedFixture,'en')), /not digitally signed/);
  assert.match(JSON.stringify(windowsPage(verifiedFixture,'en')), /does not install a system keyboard/);
});
test('the system keyboard preview says it installs for every user, needs approval and is unsigned', () => {
  const keyboard = {...verifiedFixture, systemKeyboard:true};
  assert.equal(windowsDownload(keyboard), keyboard);
  for (const locale of ['en','ne']) {
    const page = windowsPage(keyboard, locale);
    assert.equal(page.sections.length, 5);
    assert.equal(page.sections[0][2].steps.length, 4);
    assert.match(JSON.stringify(page), /Win\+Space/);
    assert.doesNotMatch(JSON.stringify(page), /does not install a system keyboard|सिस्टम किबोर्ड इन्स्टल गर्दैन/);
  }
  const english = JSON.stringify(windowsPage(keyboard, 'en'));
  assert.match(english, /unsigned preview/);
  assert.match(english, /administrator approval/);
  assert.match(english, /every user of the PC/);
});
test('the Windows page names the mode shortcuts of the build it offers', async () => {
  assert.equal(windowsModeSwitch('0.1.7-preview.1'), false);
  assert.equal(windowsModeSwitch('0.1.6-preview.3'), false);
  assert.equal(windowsModeSwitch('0.1.7-preview.2'), true);
  assert.equal(windowsModeSwitch('0.1.8-preview.1'), true);
  assert.equal(windowsModeSwitch('junk'), false);
  const keyboard = version => ({...verifiedFixture, version, systemKeyboard:true,
    url:`https://github.com/anuphunt/nep-type/releases/download/windows-v${version}/NepType-${version}-windows-x64-setup.exe`});
  for (const locale of ['en','ne']) {
    const old = JSON.stringify(windowsPage(keyboard('0.1.7-preview.1'), locale));
    assert.doesNotMatch(old, /Ctrl\+Shift\+Alt\+Space/);
    const next = JSON.stringify(windowsPage(keyboard('0.1.8-preview.1'), locale));
    assert.match(next, /Ctrl\+Shift\+Space/);
    assert.match(next, /Ctrl\+Shift\+Alt\+Space/);
    assert.match(next, /Option-Z/);
  }
  // The shortcut changed after 0.1.7-preview.1 (issue 196): the first release with the
  // new shortcuts must say so in its notes, which also go into the in-app update.
  const current = JSON.parse(await readFile(new URL('../windows-release.json', import.meta.url)));
  if (windowsModeSwitch(current.version)) {
    assert.ok(current.notes.some(note => /Ctrl\+Shift\+Alt\+Space/.test(note) && /Ctrl\+Shift\+Space/.test(note)),
      'Windows release notes must explain the new mode shortcuts');
  }
});
test('the Mac page names the same two mode shortcuts', () => {
  for (const locale of ['en','ne']) {
    const mac = JSON.stringify(pages.mac[locale]);
    assert.match(mac, /Option-Z/);
    assert.match(mac, /Option-Shift-Z/);
  }
});
