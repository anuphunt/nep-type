import test from 'node:test';
import assert from 'node:assert/strict';
import {readFile, access, readdir} from 'node:fs/promises';
import {execFileSync} from 'node:child_process';
import {createHash} from 'node:crypto';
import {fileURLToPath} from 'node:url';
import {siteConfig} from '../site-config.mjs';
import {examples} from '../typing-guide.mjs';
import {loadArticles, articleLocales} from '../article-content.mjs';
import initRust, {query} from '../engine-build/neptype_engine.js';
await initRust({module_or_path:await readFile(new URL('../engine-build/neptype_engine_bg.wasm',import.meta.url))});

const root = fileURLToPath(new URL('../', import.meta.url));
const dist = new URL('../dist/', import.meta.url);
const read = name => readFile(new URL(name, dist), 'utf8');
const hashedAsset = /^([a-z0-9-]+)\.([0-9a-f]{12})\.(css|js|mjs|woff2)$/;
const readHashed = async pattern => {
  const [file] = (await readdir(dist)).filter(name => pattern.test(name));
  assert.ok(file, `missing built asset ${pattern}`);
  return read(file);
};
// ENGINE_CDN_BASE stays empty: Netlify runs these tests with the real R2 keys, and a production
// build with them set deletes old engines from the live bucket.
function build(context) {
  const env = {...process.env, ENGINE_CDN_BASE: '', SITE_URL: 'https://neptype.com', CONTEXT: context, PUBLIC_POSTHOG_KEY: '', PUBLIC_POSTHOG_HOST: '', APP_DOWNLOAD_URL: ''};
  execFileSync(process.execPath, ['build.mjs'], {cwd: root, env, stdio: 'pipe'});
}
const matches = (html, pattern) => [...html.matchAll(pattern)];
const graph = html => JSON.parse(html.match(/<script type="application\/ld\+json">(.*?)<\/script>/s)[1])['@graph'];
// Search results show about 160 description characters and 580–600px of a title. Description length is
// exact and enforced; title width is approximate, so long titles only warn and never fail the build.
const descriptionLimit = 160;
const titleLimit = 65;
const titlePixelLimit = 600;
const devanagari = /[\u0900-\u097F]/u;
const graphemes = new Intl.Segmenter('en', {granularity: 'grapheme'});
// Segment first so Devanagari matras and the virama ride along with their consonant cluster
// instead of each costing a full character width. Approximate, and only used for warnings.
const estimatedTitleWidth = text => [...graphemes.segment(text)].reduce((width, {segment}) => {
  const chars = [...segment];
  if (devanagari.test(chars[0])) return width + 10;
  return width + chars.reduce((sum, char) => sum + (/[A-Z0-9@#%&MW]/.test(char) ? 13 : /[ ilI.,:;'’!|]/.test(char) ? 5 : 10), 0);
}, 0);

test('indexing requires explicit production context and a safe canonical origin', () => {
  for (const context of ['', 'dev', 'deploy-preview', 'branch-deploy', 'preview-server']) {
    assert.equal(siteConfig({CONTEXT: context, SITE_URL: 'https://neptype.com'}).production, false);
  }
  assert.deepEqual(siteConfig({CONTEXT: 'production'}), {origin: 'https://neptype.com', production: true});
  assert.equal(siteConfig({URL: 'https://deploy-preview-8--neptype.netlify.app'}).origin, 'https://neptype.com');
  for (const value of ['http://neptype.com', 'https://localhost', 'https://127.0.0.1', 'https://example.com/path', 'https://example.com?x=1', 'https://user:pass@example.com', 'https://branch--neptype.netlify.app', 'javascript:alert(1)']) {
    assert.throws(() => siteConfig({SITE_URL: value, CONTEXT: 'production'}), undefined, value);
  }
});

test('production pages expose unique crawlable content, correct locales and valid links', async t => {
  build('production');
  assert.match(JSON.parse(await read('engine-config.json')).compressed, /^\/engine\//, 'test builds must not use the live engine storage');
  const sitemap = await read('sitemap.xml');
  const urls = matches(sitemap, /<loc>(.*?)<\/loc>/g).map(match => match[1]);
  const articles = await loadArticles();
  const englishOnly = new Set(articles.filter(article => article.englishOnly).map(article => `/articles/${article.slug}/`));
  assert.equal(urls.length, 28 + articles.flatMap(articleLocales).length);
  assert.equal(new Set(urls).size, urls.length);
  const titles = new Set(), descriptions = new Set(), titleWarnings = [], documents = new Map();
  for (const url of urls) {
    const pathname = new URL(url).pathname;
    documents.set(pathname, await read(pathname.slice(1) + 'index.html'));
  }
  for (const [pathname, html] of documents) {
    const ne = pathname.startsWith('/ne/');
    assert.match(html, new RegExp(`<html lang="${ne ? 'ne' : 'en'}"`), pathname);
    assert.match(html, /name="robots" content="index,follow,max-image-preview:large"/);
    assert.equal(matches(html, /<h1\b/g).length, 1, pathname);
    assert.equal(matches(html, /<title>/g).length, 1, pathname);
    const title = html.match(/<title>(.*?)<\/title>/s)[1];
    const description = html.match(/name="description" content="([^"]+)"/)[1];
    assert.ok([...description].length <= descriptionLimit, `${pathname}: description is ${[...description].length} characters (limit ${descriptionLimit}): shorten it and keep the meaning`);
    if ([...title].length > titleLimit || estimatedTitleWidth(title) > titlePixelLimit) titleWarnings.push(`${pathname}: title is ${[...title].length} characters (~${estimatedTitleWidth(title)}px, soft limit ${titleLimit} chars / ${titlePixelLimit}px): consider shortening it`);
    assert.ok(!titles.has(title), `duplicate title: ${title}`); titles.add(title);
    assert.ok(!descriptions.has(description), `duplicate description: ${description}`); descriptions.add(description);
    assert.match(html, new RegExp(`rel="canonical" href="https://neptype.com${pathname}"`));
    const slug = pathname.replace(/^\/ne\//, '/');
    if (englishOnly.has(slug)) assert.ok(!ne && !html.includes('hreflang="ne" href="https://neptype.com') && !documents.has('/ne'+slug), `${pathname}: no Nepali page yet`);
    for (const [language, target] of [['en', slug], ...(englishOnly.has(slug) ? [] : [['ne', '/ne' + (slug === '/' ? '/' : slug)]]), ['x-default', slug]]) {
      assert.ok(html.includes(`hreflang="${language}" href="https://neptype.com${target}"`), `${pathname}: ${language}`);
    }
    assert.equal(graph(html).filter(entity => entity['@type'] === 'WebSite').length, 1);
    assert.ok(graph(html).some(entity => entity.inLanguage === (ne ? 'ne' : 'en')));
    const entities = graph(html), byId = new Map(entities.map(entity => [entity['@id'], entity]));
    assert.equal(byId.size, entities.length, `${pathname}: duplicate entity ID`);
    const checkReferences = value => {
      if (!value || typeof value !== 'object') return;
      if (Object.keys(value).length === 1 && value['@id']) assert.ok(byId.has(value['@id']), `${pathname}: dangling reference ${value['@id']}`);
      for (const child of Object.values(value)) checkReferences(child);
    };
    checkReferences(entities);
    const page = byId.get(`https://neptype.com${pathname}#page`);
    assert.ok(['WebPage', 'CollectionPage'].includes(page['@type']));
    const breadcrumbs = entities.find(entity => entity['@type'] === 'BreadcrumbList');
    if (breadcrumbs) {
      assert.equal(page.breadcrumb['@id'], breadcrumbs['@id']);
      assert.deepEqual(breadcrumbs.itemListElement.map(item => item.position), breadcrumbs.itemListElement.map((_, index) => index + 1));
      assert.equal(breadcrumbs.itemListElement.at(-1).item, page.url);
    }
    for (const app of entities.filter(entity => /Application$/.test(entity['@type']))) {
      assert.equal(page.mainEntity['@id'], app['@id']);
      assert.equal(app.offers.price, 0);
      assert.equal(app.offers.priceCurrency, 'USD');
      assert.equal(app.isAccessibleForFree, true);
      assert.match(html, /free|निःशुल्क|नि:शुल्क|निशुल्क/i);
      if (app.downloadUrl) assert.ok(html.includes(`href="${app.downloadUrl}"`));
      if (app.installUrl) assert.ok(html.includes(`href="${app.installUrl}"`));
      assert.equal(app.aggregateRating, undefined);
      assert.equal(app.review, undefined);
    }
    const articleEntity = entities.find(entity => entity['@type'] === 'Article');
    if (articleEntity) {
      assert.equal(page.mainEntity['@id'], articleEntity['@id']);
      assert.equal(articleEntity.mainEntityOfPage['@id'], page['@id']);
      assert.ok(html.includes(`datetime="${articleEntity.datePublished}"`));
      assert.equal(byId.get(articleEntity.author['@id']).name, 'NepType');
    }

    assert.ok(!html.includes('<!-- HOME_HELP -->'));
    assert.ok(html.includes(`href="${ne ? '/ne' : ''}/privacy/"`), `${pathname}: privacy footer link`);
    assert.ok(html.includes(`href="${ne ? '/ne' : ''}/terms/"`), `${pathname}: terms footer link`);
    assert.ok(html.includes(`href="${ne ? '/ne' : ''}/iphone/"`), `${pathname}: iPhone link`);
    assert.ok(html.includes(`href="${ne ? '/ne' : ''}/android/"`), `${pathname}: Android link`);
    if (ne) for (const slug of ['iphone', 'android']) {
      const englishLinks = matches(html, new RegExp(`href="/${slug}/"`, 'g')).length;
      assert.equal(englishLinks, pathname === `/ne/${slug}/` ? 1 : 0, `${pathname}: unlocalized ${slug} link`);
    }
    assert.ok(!html.includes('Playfair'));
    assert.ok(!html.includes('fonts.googleapis.com'));
    assert.match(html, /rel="preload" href="\/assets\/fonts\/[a-z-]+\.[0-9a-f]{12}\.woff2"/);
    assert.match(html, new RegExp(`rel="preload" href="/assets/fonts/${ne ? 'noto-sans-devanagari' : 'dm-sans-latin'}\\.[0-9a-f]{12}\\.woff2" as="font" type="font/woff2" crossorigin>`), `${pathname}: preloads its own hashed font`);
    assert.ok(!html.includes('fonts.gstatic.com'));
    // Appearance: no-flash head script before the stylesheet, one server-rendered Light/System/Dark control.
    assert.equal(matches(html, /<script>\(function\(\)\{var d=document\.documentElement,p;try\{p=localStorage\.getItem\("theme"\)/g).length, 1, `${pathname}: inline theme script`);
    const themeScriptAt = html.indexOf('localStorage.getItem("theme")');
    const firstStyleAt = html.indexOf('<link rel="stylesheet"');
    assert.ok(themeScriptAt > 0 && firstStyleAt > themeScriptAt, `${pathname}: theme script before stylesheets`);
    const stylesheets = matches(html, /<link rel="stylesheet" href="([^"]+)">/g).map(match => match[1]);
    assert.equal(stylesheets.length, 1, `${pathname}: stylesheets combined into one`);
    assert.match(stylesheets[0], /^\/styles\.[0-9a-f]{12}\.css$/, `${pathname}: hashed stylesheet`);
    assert.match(html, /<link rel="modulepreload" href="\/theme-toggle\.[0-9a-f]{12}\.js">/, `${pathname}: hashed toggle module preload`);
    assert.match(html, /<script type="module" src="\/theme\.[0-9a-f]{12}\.js"><\/script>/, `${pathname}: hashed toggle element module`);
    assert.match(html, /<script type="module" src="\/analytics\.[0-9a-f]{12}\.js"><\/script>/, `${pathname}: hashed analytics module`);
    assert.ok(!html.includes('src="/analytics.js"'), `${pathname}: plain analytics entry`);
    assert.equal(matches(html, /<nepali-theme-toggle\b/g).length, 1, `${pathname}: one header toggle`);
    const [group, light, system, dark] = ne ? ['थिम', 'लाइट', 'सिस्टम', 'डार्क'] : ['Appearance', 'Light', 'System', 'Dark'];
    assert.ok(html.includes(`<nepali-theme-toggle variant="segmented" transition="fade" night="dim" storage-key="theme" attribute="data-theme" default-preference="system" label="${group}" label-light="${light}" label-system="${system}" label-dark="${dark}"`), `${pathname}: toggle options`);
    assert.ok(html.includes(`data-ntt="segmented|${group}|${light}|${system}|${dark}" role="radiogroup" aria-label="${group}"`), `${pathname}: control label`);
    assert.deepEqual(matches(html, /role="radio" data-value="([^"]+)"[^>]*aria-label="([^"]+)"/g).map(match => [match[1], match[2]]), [['light', light], ['system', system], ['dark', dark]], `${pathname}: three options`);
    assert.ok(!html.includes('neptype_theme') && !html.includes('themechange" data-analytics'), `${pathname}: no analytics theme hook`);
    for (const [, kind, raw] of matches(html, /\b(href|src)="([^"]+)"/g)) {
      if (raw.startsWith('http') || raw.startsWith('mailto:')) continue;
      const target = new URL(raw.replaceAll('&amp;', '&'), 'https://neptype.com' + pathname);
      if (kind === 'href' && !target.pathname.split('/').at(-1).includes('.')) {
        const page = documents.get(target.pathname);
        assert.ok(page, `${pathname}: broken link ${raw}`);
        if (target.hash) assert.ok(page.includes(`id="${target.hash.slice(1)}"`), `${pathname}: missing fragment ${raw}`);
      } else {
        await assert.doesNotReject(access(new URL(target.pathname.slice(1), dist)), `${pathname}: missing asset ${raw}`);
      }
    }
    assert.ok(html.includes(`href="${pathname === '/' || pathname === '/ne/' ? '' : ne ? '/ne/' : '/'}#try"`), `${pathname}: tool is reachable`);
  }
  for (const warning of titleWarnings) t.diagnostic(warning);
  assert.ok(!urls.some(url => /\/(?:ne\/)?app\//.test(url)), 'no duplicate editor route');
  for (const file of ['app/index.html','ne/app/index.html']) await assert.rejects(access(new URL(file,dist)));
  for (const pathname of ['/','/ne/']) {
    const html = documents.get(pathname), locale = pathname === '/' ? 'en' : 'ne';
    assert.equal(matches(html, /id="web-input"/g).length,1);
    // iOS Safari autocorrects Roman Nepali (bholi -> Holi) unless autocorrect is off (#24).
    assert.match(html, /<textarea id="web-input"[^>]*autocorrect="off"[^>]*spellcheck="false"/);
    // Output actions are icons like the iPhone app: share (shown only where supported) then copy, with localized labels.
    const copyLabel = locale === 'ne' ? 'पाठ कपी गर्नुहोस्' : 'Copy text', shareLabel = locale === 'ne' ? 'पाठ सेयर गर्नुहोस्' : 'Share text';
    assert.ok(html.includes(`id="web-share" class="web-icon-button" disabled hidden aria-label="${shareLabel}"`), `${pathname}: share icon`);
    assert.ok(html.includes(`id="web-copy" class="web-icon-button" disabled aria-label="${copyLabel}"`), `${pathname}: copy icon`);
    assert.ok(html.indexOf('id="web-share"') < html.indexOf('id="web-copy"'));
    assert.ok(html.indexOf('id="web-pad"') < html.indexOf('id="downloads"'));
    assert.ok(!html.includes('class="hero-visual"'));
    assert.ok(!html.includes('<!-- HOME_DOWNLOADS -->'));
    const heading = locale === 'ne' ? 'अनलाइन नेपाली टाइपिङ।' : 'Nepali typing online.';
    const title = locale === 'ne' ? 'नेपाली टाइपिङ अनलाइन – नेपाली युनिकोड किबोर्ड | NepType' : 'Nepali Typing Online – Unicode Nepali Keyboard | NepType';
    assert.ok(html.includes(`<title>${title}</title>`), `${pathname}: Unicode keyboard title`);
    assert.ok(html.includes(`<h1 data-copy="headline">${heading}</h1>`), `${pathname}: homepage heading`);
    assert.ok(html.includes(`property="og:title" content="${title}"`), `${pathname}: social title matches`);
    const keyboardHelp = html.match(/<h2 id="keyboard-choice-title">[\s\S]*?<\/section>/)?.[0];
    assert.ok(keyboardHelp, `${pathname}: visible keyboard comparison`);
    assert.ok(html.indexOf('id="web-pad"') < html.indexOf('id="keyboard-choice-title"'));
    const options = locale === 'ne' ? ['रोमन नेपाली', 'परम्परागत नेपाली किबोर्ड (Traditional)', 'उपकरणमै भएको किबोर्ड'] : ['Roman Nepali', 'Traditional Nepali', 'Built-in device keyboards'];
    for (const option of options) assert.ok(keyboardHelp.includes(`<h3>${option}</h3>`));
    const prefix = locale === 'ne' ? '/ne' : '';
    for (const slug of ['iphone', 'android', 'typing-guide']) assert.ok(keyboardHelp.includes(`href="${prefix}/${slug}/"`), `${pathname}: comparison links to localized ${slug}`);

    assert.equal(matches(html, /data-platform-card=/g).length,5);
    assert.match(html, /<section id="downloads"[^>]*>[\s\S]*<h2 id="downloads-title">/);
    assert.ok(!html.includes('class="desktop-downloads'));
    assert.equal(matches(html, /<main\b/g).length,1);
    assert.ok(!html.includes('No connection needed') && !html.includes('Works offline'));
    assert.ok(html.includes(`property="og:image" content="https://neptype.com/assets/neptype-web-${locale}.png"`));
    assert.ok(html.includes('property="og:image:width" content="1200"'));
    assert.ok(!html.includes('href="/app/') && !html.includes('href="/ne/app/'));
    const phonePrefix = locale === 'ne' ? '/ne' : '';
    assert.ok(html.includes(`<a href="${phonePrefix}/iphone/"><span class="platform-name">`), `${pathname}: iPhone platform card`);
    assert.ok(html.includes(`<a href="${phonePrefix}/android/"><span class="platform-name">`), `${pathname}: Android platform card`);
  }
  assert.match(documents.get('/mac/'), /property="og:image" content="https:\/\/neptype.com\/assets\/neptype-mac.png"/);
  const home = documents.get('/');
  assert.match(home, /Nepali typing online/);
  assert.match(home, /How to type Nepali with English letters/);
  assert.ok(graph(home).some(entity => entity['@type'] === 'WebApplication'));
  assert.ok(!graph(documents.get('/privacy/')).some(entity => /Application$/.test(entity['@type'])));
  assert.ok(graph(documents.get('/mac/')).some(entity => entity['@type'] === 'SoftwareApplication' && entity.operatingSystem === 'macOS'));
  const organization = graph(documents.get('/')).find(entity => entity['@type'] === 'Organization');
  assert.deepEqual(organization.sameAs, ['https://github.com/anuphunt/nep-type', 'https://apps.apple.com/app/id6829130224', 'https://play.google.com/store/apps/details?id=app.neptype']);
  for (const [slug, name, operatingSystem, installUrl, screenshot] of [
    ['iphone', 'NepType for iPhone', 'iOS 17 or later', 'https://apps.apple.com/app/id6829130224', 'https://neptype.com/assets/neptype-iphone.png'],
    ['android', 'NepType for Android', 'Android 9 or later', 'https://play.google.com/store/apps/details?id=app.neptype', 'https://neptype.com/assets/neptype-android.png']
  ]) for (const [locale, prefix] of [['en', ''], ['ne', 'ne/']]) {
    const path = `/${prefix}${slug}/`, html = documents.get(path), preview = screenshot.replace('.png', '-preview.png');
    assert.ok(html, path);
    const apps = graph(html).filter(entity => entity['@type'] === 'MobileApplication');
    assert.equal(apps.length, 1, path);
    const app = apps[0];
    assert.equal(app.name, name, path);
    assert.equal(app.operatingSystem, operatingSystem, path);
    assert.equal(app.installUrl, installUrl, path);
    assert.equal(app.offers.price, 0, path);
    assert.equal(app.offers.priceCurrency, 'USD', path);
    assert.equal(app.offers.url, installUrl, path);
    assert.equal(app.isAccessibleForFree, true, path);
    assert.deepEqual(app.inLanguage, ['en', 'ne'], path);
    assert.equal(app.screenshot, screenshot, path);
    assert.equal(app.image, 'https://neptype.com/assets/neptype-icon.png', path);
    assert.equal(app.aggregateRating, undefined, path);
    assert.equal(app.review, undefined, path);
    assert.equal(app.sameAs, 'https://github.com/anuphunt/nep-type', path);
    assert.ok(html.includes(`href="${installUrl}"`), `${path}: store link`);
    assert.ok(html.includes(`property="og:image" content="${preview}"`), `${path}: og:image`);
    assert.ok(html.includes(`name="twitter:image" content="${preview}"`), `${path}: twitter:image`);
    assert.ok(html.includes(`property="og:image:width" content="1200"`), `${path}: og:image width`);
    assert.ok(html.includes(`property="og:image:height" content="630"`), `${path}: og:image height`);
    const main = html.slice(html.indexOf('<main'), html.indexOf('</main>'));
    const ctaAt = main.indexOf(`class="button" href="${installUrl}"`);
    const facts = locale === 'ne' ? `निःशुल्क · ${slug === 'android' ? 'Android 9 वा पछिल्लो' : 'iOS 17 वा पछिल्लो'}।` : `Free · ${operatingSystem}.`;
    const factsAt = main.indexOf(`<p>${facts}</p>`);
    const sectionsAt = main.indexOf('<h2>');
    assert.ok(ctaAt > 0 && ctaAt < sectionsAt, `${path}: store CTA at top`);
    assert.ok(factsAt > ctaAt && factsAt < sectionsAt, `${path}: free facts after CTA`);
    assert.equal(matches(main, new RegExp(`data-placement="${slug}"`, 'g')).length, 1, `${path}: one CTA`);
    assert.ok(main.includes(`data-placement="${slug}" data-platform="${slug === 'android' ? 'Android' : 'iOS'}"`), `${path}: analytics platform`);
    const figures = matches(main, /<figure[^>]*><img src="([^"]+)" width="(\d+)" height="(\d+)"/g);
    assert.deepEqual(figures.map(match => 'https://neptype.com' + match[1]), [screenshot], `${path}: one screenshot`);
    assert.ok(main.indexOf('<figure') > main.indexOf('</ol>'), `${path}: screenshot after the setup steps`);
    // Width and height sit at a fixed place in every PNG header.
    const size = async url => { const png = await readFile(new URL(new URL(url).pathname.slice(1), dist)); return [png.readUInt32BE(16), png.readUInt32BE(20)]; };
    assert.deepEqual(await size(screenshot), figures[0].slice(2, 4).map(Number), `${path}: screenshot size`);
    assert.deepEqual(await size(preview), [1200, 630], `${path}: preview size`);
  }
  for (const path of ['/typing-guide/', '/ne/typing-guide/']) {
    const article = graph(documents.get(path)).find(entity => entity['@type'] === 'Article');
    assert.equal(article.datePublished, '2026-11-01');
    assert.ok(documents.get(path).includes('datetime="2026-11-01"'));
    assert.ok(!JSON.stringify(article).includes('aggregateRating'));
  }
  assert.match(await read('robots.txt'), /Sitemap: https:\/\/neptype.com\/sitemap.xml/);
  const notFoundPage = await read('404.html');
  assert.match(notFoundPage, /name="robots" content="noindex"/);
  assert.ok(notFoundPage.indexOf('localStorage.getItem("theme")') > 0 && notFoundPage.indexOf('localStorage.getItem("theme")') < notFoundPage.indexOf('<link rel="stylesheet"'));
  assert.equal(matches(notFoundPage, /<nepali-theme-toggle\b/g).length, 1, '404: one header toggle');
  assert.ok(notFoundPage.includes('role="radiogroup" aria-label="Appearance"'), '404: control markup');
  for (const file of ['concept.html','designs.html','previews/graphite.png']) await assert.rejects(access(new URL(file, dist)), file);
  const digest = async file => createHash('sha256').update(await readFile(file)).digest('hex');
  const builtFiles = (await readdir(dist)).filter(name => /\.(?:css|js|mjs)$/.test(name)).sort();
  assert.deepEqual(builtFiles.map(file => file.match(hashedAsset)?.[1]).sort(), ['analytics','chunk','engine-worker','module','platform','report-form','site','styles','suggestion-shortcuts','theme','theme-toggle','web-engine','web-tool']);
  for (const file of builtFiles) {
    const [, , hash] = file.match(hashedAsset);
    assert.equal((await digest(new URL(file, dist))).slice(0, 12), hash, `${file}: filename matches content`);
  }
  const fontFiles = (await readdir(new URL('assets/fonts/', dist))).filter(name => name.endsWith('.woff2'));
  assert.equal(fontFiles.length, 5);
  for (const file of fontFiles) {
    const [, , hash] = file.match(hashedAsset);
    assert.equal((await digest(new URL('assets/fonts/' + file, dist))).slice(0, 12), hash, `${file}: filename matches content`);
  }
  const combinedCss = await readHashed(/^styles\.[0-9a-f]{12}\.css$/);
  assert.ok(!combinedCss.includes('@import'));
  assert.ok(!combinedCss.includes('fonts.gstatic.com'));
  assert.ok(combinedCss.includes(':not(:defined)'));
  const cascade = ['nepali-theme-toggle:not(:defined)', '/* Google Fonts variable subsets;', ':root{--bg:#1e1e1e', '/* Selected Graphite direction.', '@media(prefers-color-scheme:light){html.final-site:not([data-theme])'];
  for (const marker of cascade) assert.ok(combinedCss.includes(marker), marker);
  for (let index = 1; index < cascade.length; index++) assert.ok(combinedCss.indexOf(cascade[index - 1]) < combinedCss.indexOf(cascade[index]), `${cascade[index - 1]} before ${cascade[index]}`);
  const cssFonts = matches(combinedCss, /url\(\s*['"]?(\/assets\/fonts\/[^)'"\s]+)['"]?\s*\)/g).map(match => match[1]);
  assert.equal(cssFonts.length, 5);
  for (const ref of cssFonts) {
    assert.match(ref, /^\/assets\/fonts\/[a-z0-9-]+\.[0-9a-f]{12}\.woff2$/);
    await assert.doesNotReject(access(new URL(ref.slice(1), dist)), `CSS font ${ref}`);
  }
  const relativeSpecifier = /(['"`])(\.{1,2}\/[^'"`]*)(\1)/g;
  for (const file of builtFiles.filter(file => /\.m?js$/.test(file))) {
    const source = await read(file);
    for (const other of builtFiles.filter(name => /\.m?js$/.test(name) && name !== file && source.includes(name))) {
      assert.match(source, new RegExp(`['"\`](?:\\.{1,2}/|/)${other.replaceAll('.', '\\.')}['"\`]`), `${file}: ${other} must use an explicit relative or root path`);
    }
    for (const match of source.matchAll(relativeSpecifier)) {
      const [, , specifier] = match;
      const [, rawPath] = specifier.match(/^([^?#]+)([?#].*)?$/);
      const target = new URL(rawPath, 'https://site.invalid/' + file).pathname.slice(1);
      assert.match(target, /^[a-z0-9-]+\.[0-9a-f]{12}\.(?:js|mjs)$/, `${file} -> ${specifier}`);
      await assert.doesNotReject(access(new URL(target, dist)), `${file}: missing module ${specifier}`);
    }
  }
  assert.ok((await readHashed(/^theme-toggle\.[0-9a-f]{12}\.js$/)).includes('nepali-theme-toggle'));
  // Split analytics keeps its hashed entry, shared chunk and lazy PostHog chunk linked to each other.
  const analyticsSource = await readHashed(/^analytics\.[0-9a-f]{12}\.js$/);
  const lazyAnalytics = await readHashed(/^module\.[0-9a-f]{12}\.js$/);
  const sharedChunkUrl = analyticsSource.match(/from["'](\/chunk\.[0-9a-f]{12}\.js)["']/)?.[1];
  assert.ok(sharedChunkUrl, 'analytics entry imports the hashed shared chunk');
  assert.match(analyticsSource, /import\("\/module\.[0-9a-f]{12}\.js"\)/, 'analytics entry lazy-loads the hashed PostHog chunk');
  assert.ok(lazyAnalytics.includes(sharedChunkUrl), 'lazy PostHog chunk imports the hashed shared chunk');
  assert.ok(lazyAnalytics.includes('PostHog'), 'lazy analytics chunk contains PostHog');
  const netlify = await readFile(new URL('../../netlify.toml', import.meta.url), 'utf8');
  // Netlify placeholders and splats match dots in filenames, and a trailing slash is optional.
  const netlifyPattern = pattern => {
    const source = pattern.replace(/[.+?^${}()|[\]\\]/g, '\\$&').replace(/:\w+/g, '[^/]+').replaceAll('*', '.*');
    const withSlash = pattern !== '/' && source.endsWith('/') ? source.slice(0, -1) + '/?' : source;
    return new RegExp(`^${withSlash}$`);
  };
  const rules = [...netlify.matchAll(/\[\[headers\]\]\s+for = "([^"]+)"\s+\[headers\.values\]([^[]*)/g)].map(([, pattern, values]) => ({
    pattern:netlifyPattern(pattern), cache:values.match(/Cache-Control = "([^"]+)"/)?.[1]}));
  const cache = address => rules.filter(rule => rule.cache && rule.pattern.test(address)).map(rule => rule.cache);
  const immutable = 'public, max-age=31536000, immutable', revalidate = 'public, max-age=0, must-revalidate';
  for (const file of builtFiles) assert.deepEqual(cache('/' + file), [immutable], file);
  for (const file of fontFiles) assert.deepEqual(cache('/assets/fonts/' + file), [immutable], file);
  for (const pathname of urls.map(url => new URL(url).pathname).concat('/404.html')) assert.deepEqual(cache(pathname), [revalidate], pathname);
  assert.deepEqual(cache('/assets/fonts/NOTICE.txt'), []);
  for (const asset of ['neptype-mac.png','neptype-web-en.png','neptype-web-ne.png','neptype-iphone.png','neptype-iphone-preview.png','neptype-android.png','neptype-android-preview.png']) {
    assert.equal(await digest(new URL('assets/' + asset, dist)), await digest(new URL('../assets/' + asset, import.meta.url)), asset);
  }
  for (const path of ['/articles/','/ne/articles/','/articles/type-nepali-and-english-together/','/ne/articles/type-nepali-and-english-together/']) assert.ok(documents.has(path), path);
  const article = graph(documents.get('/articles/type-nepali-and-english-together/')).find(entity => entity['@type'] === 'Article');
  assert.equal(article.datePublished, '2026-11-01');
  assert.equal(graph(documents.get('/articles/type-nepali-and-english-together/')).find(entity => entity['@type'] === 'BreadcrumbList').itemListElement.length, 3);
  // Each feed lists its locale's 20 newest articles, newest first.
  for (const [locale, prefix] of [['en',''],['ne','ne/']]) {
    const items = matches(await read(prefix + 'articles/feed.xml'), /<item>.*?<link>(.*?)<\/link>/gs).map(match => match[1]);
    const newest = articles.filter(article => articleLocales(article).includes(locale)).slice(0, 20);
    assert.ok(newest.length, `no ${locale} articles`);
    assert.deepEqual(items, newest.map(({slug}) => `https://neptype.com/${prefix}articles/${slug}/`));
  }
  assert.ok(!urls.some(url => url.endsWith('.xml')));
  for (const file of ['dmsans-OFL.txt','notosansdevanagari-OFL.txt','NOTICE.txt']) assert.ok((await read('assets/fonts/' + file)).length > 100);
  await assert.rejects(access(new URL('_headers', dist)));
});

test('published typing examples match the actual browser dictionary', async () => {
  const engine = {render:source=>JSON.parse(query(JSON.stringify({op:'render',source}))),candidates:source=>JSON.parse(query(JSON.stringify({op:'candidates',source})))};
  for (const [input, output] of examples) assert.equal(engine.render(input, 'mixed').text, output, input);
  for (const word of ['पानी', 'पनि', 'pani']) assert.ok(engine.candidates('pani').includes(word));
});

test('preview and local builds stay noindex with production canonicals', async () => {
  for (const context of ['deploy-preview', '']) {
    build(context);
    for (const file of ['index.html', 'ne/index.html', 'typing-guide/index.html', 'ne/typing-guide/index.html', 'mac/index.html']) {
      const html = await read(file);
      assert.match(html, /name="robots" content="noindex,follow"/);
      assert.match(html, /rel="canonical" href="https:\/\/neptype.com\//);
      assert.ok(!html.includes('127.0.0.1'));
    }
    assert.match(await read('_headers'), /X-Robots-Tag: noindex, follow/);
    assert.ok(!(await read('robots.txt')).includes('Disallow: /'), 'crawlers can see noindex');
    assert.ok(!(await read('robots.txt')).includes('Sitemap:'));
  }
});
