import {chromium} from 'playwright-core';
import assert from 'node:assert/strict';
import {createServer} from 'node:http';
import {readFile, mkdir, writeFile} from 'node:fs/promises';
import path from 'node:path';
import {fileURLToPath} from 'node:url';

const root = fileURLToPath(new URL('../dist/', import.meta.url));
const reports = new URL('../reports/theme/', import.meta.url);
const mime = {'.html':'text/html; charset=utf-8','.css':'text/css','.js':'text/javascript','.mjs':'text/javascript','.json':'application/json','.png':'image/png','.woff2':'font/woff2','.wasm':'application/wasm'};
const server = createServer(async (req, res) => {
  const pathname = new URL(req.url, 'http://localhost').pathname;
  const file = path.resolve(root, '.' + pathname + (pathname.endsWith('/') ? 'index.html' : ''));
  if (!file.startsWith(root)) return res.writeHead(403).end();
  try { res.writeHead(200, {'Content-Type': mime[path.extname(file)] || 'application/octet-stream'}).end(await readFile(file)); }
  catch { res.writeHead(404).end(); }
});
const checks = [], errors = [], telemetry = [], shots = [];
let browser;
const html = (page, theme) => page.evaluate(() => document.documentElement.dataset.theme);
const toggleState = page => page.locator('nepali-theme-toggle').evaluate(el => {
  const control = el.shadowRoot?.querySelector('[role=radiogroup]');
  const options = [...(el.shadowRoot?.querySelectorAll('[role=radio]') ?? [])];
  return {
    count: document.querySelectorAll('nepali-theme-toggle').length,
    defined: customElements.get('nepali-theme-toggle') !== undefined,
    role: control?.getAttribute('role'),
    label: control?.getAttribute('aria-label'),
    options: options.map(option => option.getAttribute('aria-label')),
    checked: options.filter(option => option.getAttribute('aria-checked') === 'true').map(option => option.dataset.value).join(),
    preference: el.dataset.preference,
    theme: el.theme,
  };
});
async function waitTheme(page, theme) {
  await page.waitForFunction(value => document.documentElement.dataset.theme === value, theme, {timeout: 5000});
}
async function makeContext(options = {}) {
  const context = await browser.newContext({viewport: {width: 1280, height: 900}, ...options});
  await context.addInitScript(() => localStorage.setItem('neptype-analytics-opt-out', 'true'));
  await context.route(/google-analytics\.com|googletagmanager\.com|posthog\.com/, route => { telemetry.push(route.request().url()); route.abort(); });
  return context;
}
async function choose(page, value) {
  await page.locator(`nepali-theme-toggle [data-value=${value}]`).click();
}
function parseRgb(value) {
  const m = value.match(/rgba?\(([^)]+)\)/);
  if (!m) throw Error('not a colour: ' + value);
  return m[1].split(',').slice(0, 3).map(Number);
}
function luminance(value) {
  const channel = v => { v /= 255; return v <= 0.04045 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4; };
  const [r, g, b] = parseRgb(value).map(channel);
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
}
function contrast(a, b) {
  const [x, y] = [luminance(a), luminance(b)].sort((m, n) => n - m);
  return (x + 0.05) / (y + 0.05);
}
function effectiveColours(page, selector) {
  return page.locator(selector).first().evaluate(el => {
    const style = getComputedStyle(el);
    let bgEl = el, bg = style.backgroundColor;
    while (bgEl && (bg === 'rgba(0, 0, 0, 0)' || bg === 'transparent')) { bgEl = bgEl.parentElement; if (bgEl) bg = getComputedStyle(bgEl).backgroundColor; }
    return { color: style.color, background: bg };
  });
}

try {
  await mkdir(reports, {recursive: true});
  await new Promise(resolve => server.listen(0, '127.0.0.1', resolve));
  const base = 'http://127.0.0.1:' + server.address().port;
  browser = await chromium.launch({channel: 'chrome', headless: true});

  // 1. Stored preference applies before the stylesheet loads: no flash of the wrong theme.
  for (const stored of ['light', 'dark']) {
    const context = await makeContext({colorScheme: stored === 'dark' ? 'light' : 'dark'});
    await context.addInitScript(value => localStorage.setItem('theme', value), stored);
    const page = await context.newPage();
    page.on('pageerror', error => errors.push(error.message));
    page.on('console', message => { if (message.type() === 'error') errors.push(message.text()); });
    let releaseCss;
    const cssGate = new Promise(resolve => { releaseCss = resolve; });
    await page.route('**/styles.*.css', async route => { await cssGate; await route.continue(); });
    const navigation = page.goto(base + '/faq/', {waitUntil: 'commit'});
    await navigation;
    await page.waitForFunction(() => document.documentElement.dataset.theme !== undefined, null, {timeout: 5000});
    assert.equal(await html(page), stored, `stored ${stored} applies before stylesheets finish`);
    assert.equal(await page.locator('nepali-theme-toggle').count(), 1);
    releaseCss();
    await page.waitForLoadState('networkidle');
    assert.equal(await html(page), stored);
    const state = await toggleState(page);
    assert.equal(state.count, 1);
    assert.equal(state.role, 'radiogroup');
    assert.equal(state.label, 'Appearance');
    assert.deepEqual(state.options, ['Light', 'System', 'Dark']);
    assert.equal(state.checked, stored);
    checks.push(`stored ${stored}: applied before stylesheet, one Light/System/Dark control, matching option checked`);
    await context.close();
  }

  // 2. Fresh visit follows System; choices persist, sync across tabs, and store only the theme key.
  {
    const context = await makeContext({colorScheme: 'light'});
    const page = await context.newPage();
    page.on('pageerror', error => errors.push(error.message));
    await page.goto(base + '/faq/', {waitUntil: 'networkidle'});
    assert.equal(await html(page), 'light');
    assert.equal(await page.evaluate(() => localStorage.getItem('theme')), null);
    assert.equal((await toggleState(page)).checked, 'system', 'fresh visit shows System');
    const keysBefore = await page.evaluate(() => Object.keys(localStorage).sort());
    await choose(page, 'dark');
    await waitTheme(page, 'dark');
    await page.waitForTimeout(500);
    assert.equal(await page.evaluate(() => localStorage.getItem('theme')), 'dark');
    assert.equal((await toggleState(page)).checked, 'dark');
    const keysAfter = await page.evaluate(() => Object.keys(localStorage).sort());
    assert.deepEqual(keysAfter, [...new Set([...keysBefore, 'theme'])].sort());
    assert.deepEqual(telemetry, []);
    await page.reload({waitUntil: 'networkidle'});
    assert.equal(await html(page), 'dark');
    assert.equal((await toggleState(page)).checked, 'dark');

    const second = await context.newPage();
    await second.goto(base + '/typing-guide/', {waitUntil: 'networkidle'});
    await choose(page, 'light');
    await waitTheme(page, 'light');
    await waitTheme(second, 'light');
    assert.equal((await toggleState(second)).checked, 'light');
    // System is always reachable again after an explicit choice.
    await page.emulateMedia({colorScheme: 'dark'});
    await choose(page, 'system');
    await waitTheme(page, 'dark');
    assert.equal(await page.evaluate(() => localStorage.getItem('theme')), 'system');
    assert.equal((await toggleState(page)).checked, 'system');
    await second.waitForFunction(() => document.querySelector('nepali-theme-toggle').dataset.preference === 'system');
    await second.close();
    checks.push('fresh visit follows System; Light, System and Dark are saved, System can be chosen again, the choice survives reload, syncs across tabs, and no analytics event is sent');
    await context.close();
  }

  // 3. Fresh visits and stored System follow live OS changes; keyboard, focus ring and checked state work.
  {
    const context = await makeContext({colorScheme: 'light'});
    const page = await context.newPage();
    page.on('pageerror', error => errors.push(error.message));
    await page.goto(base + '/faq/', {waitUntil: 'networkidle'});
    const toggle = page.locator('nepali-theme-toggle');
    await waitTheme(page, 'light');
    assert.equal(await page.evaluate(() => localStorage.getItem('theme')), null);
    await page.emulateMedia({colorScheme: 'dark'});
    await waitTheme(page, 'dark');
    assert.equal(await page.evaluate(() => localStorage.getItem('theme')), null, 'following live OS does not store a preference');
    assert.equal((await toggleState(page)).checked, 'system');
    await page.emulateMedia({colorScheme: 'light'});
    await waitTheme(page, 'light');
    assert.equal((await toggleState(page)).checked, 'system');
    await page.evaluate(() => localStorage.setItem('theme', 'system'));
    await page.reload({waitUntil: 'networkidle'});
    await waitTheme(page, 'light');
    await page.emulateMedia({colorScheme: 'dark'});
    await waitTheme(page, 'dark');
    assert.equal(await page.evaluate(() => localStorage.getItem('theme')), 'system');
    assert.equal((await toggleState(page)).checked, 'system');
    await page.emulateMedia({colorScheme: 'light'});
    await waitTheme(page, 'light');
    const ring = await toggle.evaluate(el => {
      const control = el.shadowRoot.querySelector('[role=radio][aria-checked=true]');
      control.focus();
      const style = getComputedStyle(control);
      return {outline: style.outlineStyle, width: parseFloat(style.outlineWidth), color: style.outlineColor};
    });
    assert.equal(ring.outline, 'solid');
    assert.ok(ring.width >= 2);
    assert.equal(ring.color, 'rgb(10, 99, 255)');
    await page.keyboard.press('ArrowRight');
    await waitTheme(page, 'dark');
    assert.equal((await toggleState(page)).checked, 'dark');
    await page.keyboard.press('ArrowRight');
    await waitTheme(page, 'light');
    assert.equal((await toggleState(page)).checked, 'light');
    for (const [key, value] of [['Space', 'system'], ['Enter', 'dark']]) {
      await toggle.evaluate((el, option) => el.shadowRoot.querySelector(`[data-value=${option}]`).focus(), value);
      await page.keyboard.press(key);
      await page.waitForFunction(option => document.querySelector('nepali-theme-toggle').dataset.preference === option, value);
      assert.equal((await toggleState(page)).checked, value);
    }
    checks.push('fresh and stored System visits follow live OS changes with System checked; arrows and Space/Enter choose, and the focus ring uses the ring token');
    await context.close();
  }

  // 3b. Blocked localStorage still follows live OS changes until a choice is made.
  {
    const context = await makeContext({colorScheme: 'light'});
    await context.addInitScript(() => { Object.defineProperty(window, 'localStorage', {get() { throw new DOMException('Blocked', 'SecurityError'); }}); });
    const page = await context.newPage();
    page.on('pageerror', error => errors.push(error.message));
    await page.goto(base + '/faq/', {waitUntil: 'networkidle'});
    await waitTheme(page, 'light');
    await page.emulateMedia({colorScheme: 'dark'});
    await waitTheme(page, 'dark');
    assert.equal((await toggleState(page)).checked, 'system');
    await choose(page, 'light');
    await waitTheme(page, 'light');
    await page.emulateMedia({colorScheme: 'dark'});
    await page.waitForTimeout(100);
    assert.equal(await html(page), 'light', 'in-memory choice holds when storage is blocked');
    checks.push('blocked storage follows live OS changes until a choice is made');
    await context.close();
  }

  // 3c. Storage that reads but rejects writes still holds an explicit choice.
  {
    const context = await makeContext({colorScheme: 'dark'});
    await context.addInitScript(() => {
      const original = Storage.prototype.setItem;
      Storage.prototype.setItem = function (key, value) {
        if (key === 'theme') throw new DOMException('QuotaExceededError', 'QuotaExceededError');
        return original.call(this, key, value);
      };
    });
    const page = await context.newPage();
    page.on('pageerror', error => errors.push(error.message));
    await page.goto(base + '/faq/', {waitUntil: 'networkidle'});
    await waitTheme(page, 'dark');
    await choose(page, 'light');
    await waitTheme(page, 'light');
    assert.equal(await page.evaluate(() => localStorage.getItem('theme')), null);
    await page.emulateMedia({colorScheme: 'light'});
    await page.waitForTimeout(100);
    assert.equal(await html(page), 'light');
    await page.emulateMedia({colorScheme: 'dark'});
    await page.waitForTimeout(100);
    assert.equal(await html(page), 'light', 'write-blocked explicit choice holds');
    checks.push('blocked theme writes still hold an explicit choice');
    await context.close();
  }

  // 4. Reduced motion changes immediately without view transitions; normal motion uses fade.
  for (const reduced of [true, false]) {
    const context = await makeContext({colorScheme: 'light', reducedMotion: reduced ? 'reduce' : 'no-preference'});
    const page = await context.newPage();
    page.on('pageerror', error => errors.push(error.message));
    await page.goto(base + '/faq/', {waitUntil: 'networkidle'});
    await page.evaluate(() => {
      window.__viewTransitions = 0;
      if (document.startViewTransition) {
        const original = document.startViewTransition.bind(document);
        document.startViewTransition = callback => { window.__viewTransitions += 1; return original(callback); };
      }
    });
    await choose(page, 'dark');
    await waitTheme(page, 'dark');
    const result = await page.evaluate(() => ({
      transitions: window.__viewTransitions,
      classes: document.documentElement.className,
      knobDuration: getComputedStyle(document.querySelector('nepali-theme-toggle').shadowRoot.querySelector('.pill')).transitionDuration,
    }));
    if (reduced) {
      assert.equal(result.transitions, 0, 'reduced motion skips page transition');
      assert.equal(result.knobDuration, '0s', 'reduced motion removes thumb travel');
    } else if (await page.evaluate(() => typeof document.startViewTransition === 'function')) {
      assert.ok(result.transitions >= 1, 'normal motion uses the fade view transition');
    }
    checks.push(`reduced motion ${reduced ? 'skips fade and thumb travel' : 'uses fade'}`);
    await context.close();
  }

  // 5. Typing pad state survives a theme change without reload.
  {
    const context = await makeContext({colorScheme: 'light', permissions: ['clipboard-read', 'clipboard-write']});
    const page = await context.newPage();
    page.on('pageerror', error => errors.push(error.message));
    await page.goto(base + '/', {waitUntil: 'networkidle'});
    const input = page.locator('#web-input'), output = page.locator('#web-output');
    await input.fill('pani');
    await page.waitForFunction(() => document.querySelector('#web-output').value === 'पनि', null, {timeout: 120000});
    await page.locator('#web-copy').click();
    await page.waitForFunction(() => document.querySelector('#web-copy').classList.contains('copied'));
    await input.focus();
    const before = await page.evaluate(() => ({
      input: document.querySelector('#web-input').value,
      output: document.querySelector('#web-output').value,
      suggestions: document.querySelector('#web-suggestions').textContent,
      choices: [...document.querySelectorAll('#web-suggestions button')].map(button => [button.textContent, button.getAttribute('aria-pressed')]),
      copyStatus: document.querySelector('#web-status').textContent.trim(),
      copied: document.querySelector('#web-copy').classList.contains('copied'),
      copyDisabled: document.querySelector('#web-copy').disabled,
      active: document.activeElement.id,
      marker: window.__stateMarker = 37,
    }));
    assert.equal(before.active, 'web-input');
    assert.equal(before.copied, true);
    assert.equal(before.copyDisabled, false);
    await page.locator('nepali-theme-toggle').evaluate(el => el.set('dark'));
    await waitTheme(page, 'dark');
    await page.waitForTimeout(450);
    const after = await page.evaluate(() => ({
      input: document.querySelector('#web-input').value,
      output: document.querySelector('#web-output').value,
      suggestions: document.querySelector('#web-suggestions').textContent,
      choices: [...document.querySelectorAll('#web-suggestions button')].map(button => [button.textContent, button.getAttribute('aria-pressed')]),
      copyStatus: document.querySelector('#web-status').textContent.trim(),
      copied: document.querySelector('#web-copy').classList.contains('copied'),
      copyDisabled: document.querySelector('#web-copy').disabled,
      active: document.activeElement.id,
      marker: window.__stateMarker,
    }));
    assert.equal(after.marker, 37, 'theme change did not reload the page');
    const {marker: beforeMarker, ...beforeState} = before;
    const {marker: afterMarker, ...afterState} = after;
    assert.deepEqual(afterState, beforeState);
    checks.push('typing pad input/output/suggestions/choices/copy state/focus survive theme change without reload');
    await context.close();
  }

  // 6. Both themes pass computed text contrast and mobile/desktop header reachability.
  for (const theme of ['light', 'dark']) {
    const context = await makeContext({colorScheme: theme === 'dark' ? 'light' : 'dark'});
    await context.addInitScript(value => localStorage.setItem('theme', value), theme);
    const page = await context.newPage();
    page.on('pageerror', error => errors.push(error.message));
    await page.goto(base + '/typing-guide/', {waitUntil: 'networkidle'});
    assert.equal(await html(page), theme);
    for (const selector of ['body', '.document-page p', '.document-page h1', '.document-page p a', '.button', '.language']) {
      const c = await effectiveColours(page, selector);
      assert.ok(contrast(c.color, c.background) >= 4.5, `${theme} ${selector}: ${contrast(c.color, c.background)}`);
      if (selector === '.document-page p a') {
        const expected = theme === 'light' ? 'rgb(10, 91, 215)' : 'rgb(138, 180, 255)';
        assert.equal(c.color, expected, `${theme} content link uses --link`);
        const link = page.locator('.document-page p a').first();
        await link.hover();
        assert.equal(await link.evaluate(el => getComputedStyle(el).color), await page.evaluate(() => getComputedStyle(document.body).color), `${theme} content link hover uses ink`);
      }
    }
    // The note-paper label on the dark/light message card also passes AA.
    await page.goto(base + '/', {waitUntil: 'networkidle'});
    const noteLabel = await page.locator('.note-paper > span').evaluate(el => {
      let node = el, background = getComputedStyle(node).backgroundColor;
      while (node && (background === 'rgba(0, 0, 0, 0)' || background === 'transparent')) { node = node.parentElement; if (node) background = getComputedStyle(node).backgroundColor; }
      return {color: getComputedStyle(el).color, background};
    });
    assert.ok(contrast(noteLabel.color, noteLabel.background) >= 4.5, `${theme} note-paper label: ${contrast(noteLabel.color, noteLabel.background)}`);
    checks.push(`${theme}: computed text contrast passes (including links and note label)`);
    await context.close();
  }
  for (const width of [1440, 901, 900, 820, 801, 761, 760, 700, 601, 390, 320]) {
    for (const prefix of ['/', '/ne/']) {
      const context = await makeContext({viewport: {width, height: width <= 390 ? 844 : 900}});
      const page = await context.newPage();
      page.on('pageerror', error => errors.push(error.message));
      await page.goto(base + prefix + (prefix === '/ne/' ? '' : ''), {waitUntil: 'networkidle'});
      assert.ok(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth + 1), `${width} ${prefix}: no overflow`);
      const toggle = page.locator('nepali-theme-toggle');
      if (width > 760) {
        assert.ok(await toggle.isVisible(), `${width}: toggle visible in desktop header`);
        const box = await toggle.boundingBox();
        assert.ok(box.x >= 0 && box.x + box.width <= width, `${width}: toggle within viewport`);
        const headerBoxes = await page.locator('.site-header nav .brand, .site-header nav .nav-links').evaluateAll(els => els.map(el => el.getBoundingClientRect().toJSON()));
        assert.ok(headerBoxes[1].x >= headerBoxes[0].x + headerBoxes[0].width + 7, `${width}: nav does not overlap brand`);
        const tallest = await page.locator('.nav-links > a:not(.button):not(.language)').evaluateAll(els => Math.max(...els.map(el => el.getBoundingClientRect().height)));
        assert.ok(tallest < 28, `${width} ${prefix}: navigation labels stay on one line (${tallest}px)`);
      } else {
        assert.ok(!(await toggle.isVisible()), `${width}: toggle moves into the mobile nav panel`);
        await page.locator('.mobile-menu').click();
        assert.ok(await toggle.isVisible(), `${width}: toggle reachable in open nav panel`);
        const box = await toggle.boundingBox();
        assert.ok(box.x >= 0 && box.x + box.width <= width && box.width >= 90, `${width}: toggle inside mobile viewport`);
        assert.equal(await page.locator('.mobile-menu').getAttribute('aria-expanded'), 'true');
        await page.keyboard.press('Escape');
        assert.equal(await page.locator('.mobile-menu').getAttribute('aria-expanded'), 'false');
      }
      checks.push(`${width}px ${prefix}: header toggle reachable without clipping or overflow`);
      await context.close();
    }
  }

  // 6b. The 404 page carries the same header control and can toggle appearance.
  {
    const context = await makeContext({colorScheme: 'light'});
    const page = await context.newPage();
    page.on('pageerror', error => errors.push(error.message));
    await page.goto(base + '/404.html', {waitUntil: 'networkidle'});
    const toggle = page.locator('nepali-theme-toggle');
    assert.equal(await toggle.count(), 1);
    assert.equal(await toggle.getAttribute('label'), 'Appearance');
    assert.equal((await toggleState(page)).checked, 'system');
    await choose(page, 'dark');
    await waitTheme(page, 'dark');
    assert.equal(await page.evaluate(() => localStorage.getItem('theme')), 'dark');
    checks.push('404 page has one working header theme control');
    await context.close();
  }

  // 6c. Nepali pages keep the Nepali control names after the element takes over.
  {
    const context = await makeContext({colorScheme: 'light'});
    const page = await context.newPage();
    page.on('pageerror', error => errors.push(error.message));
    await page.goto(base + '/ne/', {waitUntil: 'networkidle'});
    const state = await toggleState(page);
    assert.equal(state.defined, true);
    assert.equal(state.label, 'थिम');
    assert.deepEqual(state.options, ['लाइट', 'सिस्टम', 'डार्क']);
    checks.push('Nepali pages name the control and its options in Nepali');
    await context.close();
  }

  // 6d. Without JavaScript the page follows the system appearance.
  for (const [colorScheme, background] of [['light', 'rgb(244, 244, 242)'], ['dark', 'rgb(30, 30, 30)']]) {
    const context = await browser.newContext({colorScheme, javaScriptEnabled: false});
    const page = await context.newPage();
    await page.goto(base + '/faq/', {waitUntil: 'load'});
    assert.equal(await page.locator('body').evaluate(el => getComputedStyle(el).backgroundColor), background);
    checks.push(`JavaScript off follows a ${colorScheme} system`);
    await context.close();
  }

  // 7. Content page heading stays in place while the web font loads (metric-matched fallback).
  {
    const context = await makeContext({colorScheme: 'light'});
    const page = await context.newPage();
    page.on('pageerror', error => errors.push(error.message));
    await page.route('**/dm-sans-latin.*.woff2', async route => { await new Promise(resolve => setTimeout(resolve, 300)); await route.continue(); });
    await page.goto(base + '/typing-guide/', {waitUntil: 'domcontentloaded'});
    const heading = async () => page.locator('h1').evaluate(el => { const r = el.getBoundingClientRect(); return {top: r.top, height: r.height}; });
    const before = await heading();
    await page.waitForLoadState('networkidle');
    await page.waitForTimeout(300);
    assert.deepEqual(await heading(), before, 'typing guide heading does not jump when fonts finish loading');
    checks.push('typing guide heading stays in place while the web font loads');
    await context.close();
  }

  // 8. PR screenshots: homepage and typing guide, English and Nepali, desktop and mobile, light and dark.
  for (const theme of ['light', 'dark']) {
    for (const locale of ['en', 'ne']) {
      for (const [device, width, height] of [['desktop', 1440, 900], ['mobile', 390, 844]]) {
        const context = await makeContext({viewport: {width, height}, colorScheme: theme});
        await context.addInitScript(value => localStorage.setItem('theme', value), theme);
        const page = await context.newPage();
        page.on('pageerror', error => errors.push(error.message));
        const prefix = locale === 'ne' ? '/ne/' : '/';
        for (const [slug, path] of [['home', prefix], ['guide', prefix + 'typing-guide/']]) {
          await page.goto(base + path, {waitUntil: 'networkidle'});
          if (slug === 'home') {
            await page.waitForFunction(() => document.querySelector('#web-status')?.dataset.state === 'ready', null, {timeout: 120000}).catch(() => {});
          }
          await page.evaluate(() => document.fonts.ready);
          await page.evaluate(() => window.scrollTo(0, 0));
          const file = `${theme}-${locale}-${device}-${slug}.png`;
          await page.screenshot({path: fileURLToPath(new URL(file, reports)), fullPage: false});
          shots.push(file);
        }
        await context.close();
      }
    }
  }

  assert.deepEqual(errors, []);
  assert.deepEqual(telemetry, []);
  const result = {base, checks, errors, telemetry, shots, verifiedAt: new Date().toISOString()};
  await writeFile(new URL('results.json', reports), JSON.stringify(result, null, 2));
  console.log(JSON.stringify({checks: checks.length, errors: errors.length, telemetry: telemetry.length, shots: shots.length, verifiedAt: result.verifiedAt}));
} finally {
  if (browser) await browser.close();
  if (server.listening) await new Promise(resolve => server.close(resolve));
}
