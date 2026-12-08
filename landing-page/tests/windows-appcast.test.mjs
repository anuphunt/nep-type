import test from 'node:test';
import assert from 'node:assert/strict';
import {readFile} from 'node:fs/promises';
import {windowsAppcast, windowsBuildVersion, windowsUpdateArguments} from '../windows-appcast.mjs';

const release = {
  version:'0.1.5-preview.2', verified:true, sha256:'a'.repeat(64), bytes:186054413,
  sourceCommit:'b'.repeat(40), signing:'unsigned', systemKeyboard:true,
  verificationUrl:'https://github.com/anuphunt/nep-type/actions/runs/123',
  url:'https://github.com/anuphunt/nep-type/releases/download/windows-v0.1.5-preview.2/NepType-0.1.5-preview.2-windows-x64-setup.exe',
  published:'2026-12-10T18:00:00Z', edSignature:'A'.repeat(86)+'==', notes:['Updates now install from inside the pad.', 'Faster <suggestions>']
};
const repository = path => readFile(new URL(`../../${path}`, import.meta.url), 'utf8');

test('releases from before in-app updates publish no feed', async () => {
  const {edSignature, published, ...unsigned} = release;
  assert.equal(windowsAppcast(unsigned), null);
  const current = JSON.parse(await readFile(new URL('../windows-release.json', import.meta.url)));
  windowsAppcast(current); // the committed manifest must either be valid or produce no feed
});

test('the feed points WinSparkle at the verified x64 installer with its signature', () => {
  const xml = windowsAppcast(release);
  assert.match(xml, /<sparkle:version>0\.1\.5\.2<\/sparkle:version>/);
  assert.match(xml, /<sparkle:shortVersionString>0\.1\.5-preview\.2<\/sparkle:shortVersionString>/);
  assert.match(xml, /<sparkle:minimumSystemVersion>10\.0</);
  assert.match(xml, new RegExp(`url="${release.url}" length="186054413"`));
  assert.match(xml, /sparkle:os="windows-x64"/);
  assert.match(xml, /sparkle:installerArguments="\/SILENT \/SP- \/NORESTART \/RELAUNCH=1"/);
  assert.match(xml, /sparkle:edSignature="A{86}=="/);
  assert.match(xml, /<li>Faster &lt;suggestions&gt;<\/li>/);
  assert.match(xml, /<pubDate>Thu, 10 Dec 2026 18:00:00 GMT<\/pubDate>/);
});

test('an unverified, incomplete or mismatched release never becomes an update', () => {
  for (const [key, value] of Object.entries({verified:false, edSignature:'short', bytes:0, published:'soon', sha256:'nope',
    url:'https://example.com/setup.exe', version:'0.1.5', verificationUrl:null})) {
    assert.throws(() => windowsAppcast({...release, [key]:value}), undefined, key);
  }
});

test('the build number matches the version the pad is built with', async () => {
  assert.equal(windowsBuildVersion('0.1.4-preview.1'), '0.1.4.1');
  assert.throws(() => windowsBuildVersion('0.1.4'));
  // The pad reports installer/version.txt; the feed must compare like-for-like.
  assert.match(windowsBuildVersion((await repository('platforms/windows/installer/version.txt')).trim()), /^\d+\.\d+\.\d+\.\d+$/);
});

test('CI exercises the installer with the exact in-app update arguments', async () => {
  assert.ok((await repository('platforms/windows/installer/verify.ps1')).includes(`$updateArguments = '${windowsUpdateArguments}'`));
  assert.match(await repository('platforms/windows/installer/neptype.iss'), /\{param:relaunch\|0\}/);
});

test('only the pad loads the updater; the keyboard DLL never does', async () => {
  const cmake = await repository('platforms/windows/CMakeLists.txt');
  const keyboard = /add_library\(NepTypeTsf SHARED ([^)]*)\)/.exec(cmake)[1];
  assert.doesNotMatch(keyboard, /main\.cpp|updater/i);
  assert.match(cmake, /target_compile_definitions\(NepTypeWindows PRIVATE\s+NEPTYPE_UPDATE_FEED_URL="https:\/\/neptype\.com\/updates\/windows\/appcast\.xml"/);
  for (const file of ['tsf/live_service.cpp', 'tsf/registration.cpp']) {
    assert.doesNotMatch(await repository(`platforms/windows/${file}`), /pad_updater|WinSparkle|winhttp|wininet/i, file);
  }
});
