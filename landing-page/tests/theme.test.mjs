import test from 'node:test';
import assert from 'node:assert/strict';
import {readFile} from 'node:fs/promises';
import {fileURLToPath} from 'node:url';

const root = fileURLToPath(new URL('../', import.meta.url));
const read = name => readFile(root + name, 'utf8');

function block(css, selector) {
  const start = css.indexOf(selector);
  assert.ok(start >= 0, selector);
  const open = css.indexOf('{', start);
  const close = css.indexOf('}', open);
  assert.ok(open >= 0 && close > open, selector);
  return css.slice(open + 1, close);
}
function tokens(css, selector) {
  const out = {};
  for (const match of block(css, selector).matchAll(/--([a-z0-9-]+)\s*:\s*([^;]+)/gi)) out[match[1]] = match[2].trim();
  return out;
}
function rgb(value) {
  value = value.trim();
  if (value.startsWith('#')) {
    const hex = value.slice(1);
    const full = hex.length === 3 ? [...hex].map(c => c + c).join('') : hex;
    return [0, 2, 4].map(i => parseInt(full.slice(i, i + 2), 16));
  }
  const match = value.match(/^rgba?\(([^)]+)\)$/);
  if (!match) throw Error('unknown colour ' + value);
  return match[1].split(',').slice(0, 3).map(Number);
}
function luminance(value) {
  const channel = v => { v /= 255; return v <= 0.04045 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4; };
  const [r, g, b] = rgb(value).map(channel);
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
}
function contrast(a, b) {
  const [x, y] = [luminance(a), luminance(b)].sort((m, n) => n - m);
  return (x + 0.05) / (y + 0.05);
}

const css = await read('final.css');
const dark = tokens(css, 'html.final-site[data-theme="dark"]');
const light = tokens(css, 'html.final-site[data-theme="light"]');

test('public pages define the shared light and dark tokens and pass AA contrast pairs', () => {
  const expected = {
    dark: { bg: '#1e1e1e', surface: '#272727', ink: '#e8e8e8', muted: '#aaa', faint: '#9a9a9a', line: '#3d3d3d', 'toggle-border': '#808080', 'note-label': '#555', accent: '#d7d7d7', 'on-accent': '#222', link: '#8ab4ff', 'brand-blue': '#6ba3ff', ring: '#8ab4ff', crimson: '#7a1129', emblem: '#f3e4e7', 'flag-blue': '#003893', hairline: 'rgba(255,255,255,.07)' },
    light: { bg: '#f4f4f2', surface: '#fff', ink: '#1d1d1c', muted: '#5f5f5b', faint: '#6f6f69', line: '#d9d9d4', 'toggle-border': '#808080', 'note-label': '#b8b8b6', accent: '#242423', 'on-accent': '#fbfbf9', link: '#0a5bd7', 'brand-blue': '#0a63ff', ring: '#0a63ff', crimson: '#dc143c', emblem: '#fff', 'flag-blue': '#003893', hairline: 'rgba(24,24,22,.07)' }
  };
  for (const [name, values] of Object.entries(expected)) {
    const palette = name === 'dark' ? dark : light;
    for (const [token, value] of Object.entries(values)) assert.equal(palette[token]?.toLowerCase(), value, `${name} --${token}`);
  }
  for (const [name, p] of [['dark', dark], ['light', light]]) {
    for (const fg of ['ink', 'muted', 'faint', 'link', 'success', 'warning']) for (const bg of ['bg', 'surface'])
      assert.ok(contrast(p[fg], p[bg]) >= 4.5, `${name} ${fg} on ${bg}: ${contrast(p[fg], p[bg])}`);
    assert.ok(contrast(p['on-accent'], p.accent) >= 4.5, `${name} on-accent on accent`);
    for (const fg of ['ring', 'brand-blue']) for (const bg of ['bg', 'surface'])
      assert.ok(contrast(p[fg], p[bg]) >= 3, `${name} ${fg} on ${bg}`);
    assert.ok(contrast(p.emblem, p.crimson) >= 3, `${name} emblem on knob`);
    assert.ok(contrast(p['note-label'], p.accent) >= 4.5, `${name} note label on accent`);
    assert.ok(contrast(p['on-accent'], p['brand-blue']) >= 4.5, `${name} selection text on brand blue`);
    assert.ok(contrast(p.accent, p.surface) >= 3, `${name} accent on surface`);
    for (const bg of ['bg', 'surface']) assert.ok(contrast(p['toggle-border'], p[bg]) >= 3, `${name} toggle border on ${bg}`);
    // Report form fields and buttons sit on the page background; light ones must also show on white.
    for (const bg of name === 'light' ? ['bg', 'surface'] : ['bg'])
      assert.ok(contrast(p['field-border'], p[bg]) >= 3, `${name} field border on ${bg}: ${contrast(p['field-border'], p[bg])}`);
    for (const [fg, bg] of [['status-warning-fg','status-warning-bg'],['status-success-fg','status-success-bg'],['status-error-fg','status-error-bg'],['download-button-fg','download-button-bg'],['badge-success-fg','badge-success-bg']]) {
      const background = p[bg] === 'transparent' ? p.bg : p[bg];
      assert.ok(contrast(p[fg], background) >= 4.5, `${name} ${fg} on ${bg}`);
    }
  }
  assert.match(css, /html\.final-site\[data-theme="light"\]\{[^}]*color-scheme:light/);
  assert.match(css, /html\.final-site,html\.final-site\[data-theme="dark"\]\{[^}]*color-scheme:dark/);
  assert.match(css, /--ntt-ring:var\(--ring\)/);
  assert.match(css, /--ntt-border:var\(--toggle-border\)/);
});

test('package, notice and source boundaries match the website theme scope', async () => {
  const pkg = JSON.parse(await read('package.json'));
  const lock = JSON.parse(await read('package-lock.json'));
  assert.equal(pkg.dependencies['nepali-theme-toggle'], '1.2.0');
  assert.equal(lock.packages[''].dependencies['nepali-theme-toggle'], '1.2.0');
  assert.equal(lock.packages['node_modules/nepali-theme-toggle'].version, '1.2.0');
  assert.equal(lock.packages['node_modules/nepali-theme-toggle'].resolved, 'https://registry.npmjs.org/nepali-theme-toggle/-/nepali-theme-toggle-1.2.0.tgz');
  const notices = await readFile(root + '../THIRD_PARTY_NOTICES.md', 'utf8');
  for (const text of ['Nepali Theme Toggle (website theme package)', 'Sanam Pakuwal', 'Copyright (c) 2026 Sanam Pakuwal', 'https://github.com/sanamhub/nepali-theme-toggle', 'Permission is hereby granted', 'version 1.2.0'])
    assert.ok(notices.includes(text), text);
  const [concept, designs] = await Promise.all([read('concept.html'), read('designs.html')]);
  for (const page of [concept, designs]) {
    assert.ok(!page.includes('nepali-theme-toggle'));
    assert.ok(!page.includes('data-theme'));
    assert.ok(!page.includes('final.css'));
  }
  const build = await read('build.mjs');
  assert.ok(build.includes("from 'nepali-theme-toggle'"));
  assert.ok(build.includes('themeScriptTag(themeOptions)'));
  assert.ok(build.includes("renderToggle({variant:'segmented'"));
  assert.ok(build.includes('nepali-theme-toggle.js'));
  assert.ok(!build.includes('cdn.jsdelivr.net') && !build.includes('unpkg.com'));
});
test('web-font fallbacks match metrics so navigation does not shift the heading', async () => {
  const fonts = await read('fonts.css');
  assert.match(fonts, /font-family: 'DM Sans Fallback';[\s\S]*?local\('Roboto'\);[\s\S]*?size-adjust: 104\.6%;[\s\S]*?ascent-override: 94\.65%;[\s\S]*?descent-override: 29\.64%/);
  assert.match(fonts, /font-family: 'Noto Sans Devanagari Fallback';[\s\S]*?local\('Noto Sans Devanagari'\),[\s\S]*?size-adjust: 98\.4%;[\s\S]*?ascent-override: 91\.46%;[\s\S]*?descent-override: 25\.41%/);
  const styles = await read('styles.css');
  assert.ok(styles.includes("--font:'DM Sans','DM Sans Fallback',Arial,sans-serif"));
  assert.ok(styles.includes("'Noto Sans Devanagari','Noto Sans Devanagari Fallback'"));
  for (const [name, p] of [['dark', dark], ['light', light]]) {
    assert.equal(p['privacy-device'].toLowerCase(), '#f4f4f2', `${name} privacy illustration uses the light device`);
  }
  assert.match(css, /\.final-site \.privacy-art \.device,\.final-site \.privacy-art \.device:after\{background:var\(--privacy-device\)/);
  assert.match(css, /\.final-site \.privacy-art \.privacy-chip\{background:var\(--privacy-chip-bg\)/);
});

test('platform icons use currentColor so both themes inherit their brand token', async () => {
  const page = await read('download-page.mjs');
  const icons = page.slice(page.indexOf('const icons ='), page.indexOf('const icon ='));
  assert.ok(!icons.includes('fill="#') && !icons.includes('stroke="#'));
  assert.ok(icons.includes("Linux:'<path fill=\"currentColor\" d=\"M12.504"));
  for (const p of [dark, light]) assert.ok(p['logo-linux'] && p['logo-mac'] && p['logo-windows'] && p['logo-ios'] && p['logo-android']);
});

test('fresh visits reset the control to System without saving, and brand-blue links/selection apply', async () => {
  const theme = await read('theme.js');
  assert.ok(theme.includes("new StorageEvent('storage', {key: 'theme', newValue: null})"));
  assert.ok(!theme.includes('setItem'));
  assert.ok(css.includes('.final-site ::selection{background:var(--brand-blue);color:var(--on-accent)}'));
  for (const selector of ['.document-page p a:not(.button)', '.article-list h2 a', '.typing-help a', '.related-links a']) assert.ok(css.includes(selector), selector);
  assert.ok(css.includes('color:var(--link)'));
  assert.ok(css.includes('.document-page p a:not(.button):hover'));
  assert.ok(css.includes('.related-links a:hover{color:var(--ink)}'));
});
