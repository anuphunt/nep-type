import {readFile, writeFile, mkdir, copyFile, cp, rm, readdir} from 'node:fs/promises';
import {copyWordUpdates} from './word-updates.mjs';
import {fileURLToPath} from 'node:url';
import path from 'node:path';
import process from 'node:process';
import {execFileSync} from 'node:child_process';
import {createHash} from 'node:crypto';
import {gzipSync} from 'node:zlib';
import {build as bundle} from 'esbuild';
import {homeTitle, homeDescriptions, labels, nepaliCopy, pages, repository} from './page-content.mjs';
import {siteConfig} from './site-config.mjs';
import {cdnSettings, engineConfig, engineFiles, pruneExceptLive, uploadEngine} from './engine-cdn.mjs';
import {windowsDownload, windowsPage} from './windows-release.mjs';
import {windowsAppcast, windowsAppcastPath} from './windows-appcast.mjs';
import {downloadPage, releaseFacts, renderDownloadPage, renderHomeDownloads} from './download-page.mjs';
import {homeHelp, typingGuide} from './typing-guide.mjs';
import {macAppcast, macAppcastPath} from './mac-appcast.mjs';
import {loadArticles, articlePages, articleLocales} from './article-content.mjs';
import {renderToggle, themeScriptTag} from 'nepali-theme-toggle';
import {androidAppUrl, iosAppUrl} from './platform.mjs';
const articles = await loadArticles();
Object.assign(pages, articlePages(articles));
pages['typing-guide'] = typingGuide;

const root = path.dirname(fileURLToPath(import.meta.url));
try { process.loadEnvFile(path.join(root, '.env.local')); } catch (error) { if (error.code !== 'ENOENT') throw error; }
const output = path.join(root, 'dist');
const {origin, production} = siteConfig();
const posthogKey = process.env.PUBLIC_POSTHOG_KEY || '';
const posthogHost = process.env.PUBLIC_POSTHOG_HOST || '';
const gaMeasurementId = process.env.PUBLIC_GA_MEASUREMENT_ID || '';
if (gaMeasurementId && !/^G-[A-Z0-9]{4,20}$/.test(gaMeasurementId)) throw Error('PUBLIC_GA_MEASUREMENT_ID must be a GA4 web measurement ID.');
if (Boolean(posthogKey) !== Boolean(posthogHost)) throw Error('Set PUBLIC_POSTHOG_KEY and PUBLIC_POSTHOG_HOST together.');
if (posthogHost && new URL(posthogHost).protocol !== 'https:') throw Error('PUBLIC_POSTHOG_HOST must use HTTPS.');
const macRelease = JSON.parse(await readFile(path.join(root, 'mac-release.json'), 'utf8'));
const windowsRelease = windowsDownload(JSON.parse(await readFile(path.join(root, 'windows-release.json'), 'utf8')));
pages.windows = {en: windowsPage(windowsRelease, 'en'), ne: windowsPage(windowsRelease, 'ne')};
pages.download = downloadPage;
const publicPaths = ['/', '/ne/', ...Object.entries(pages).flatMap(([slug, page]) => ['/'+slug+'/', ...(page.ne ? ['/ne/'+slug+'/'] : [])])];
const downloadUrl = process.env.APP_DOWNLOAD_URL || macRelease.url;
// Only describe the Mac file when the link is the release recorded in mac-release.json.
const releases = {mac:downloadUrl, windows:windowsRelease?.url, macInfo:downloadUrl === macRelease.url ? macRelease : null, windowsInfo:windowsRelease};
if (downloadUrl && new URL(downloadUrl).protocol !== 'https:') throw Error('APP_DOWNLOAD_URL must use HTTPS.');
const escape = text => String(text).replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;');
const route = (locale, slug = '') => `${locale === 'ne' ? '/ne' : ''}/${slug ? slug + '/' : ''}`;
const canonical = (locale, slug) => origin + route(locale, slug);
const mobileApps = {
  iphone: {id: origin + '/#iphone-app', name: 'NepType for iPhone', operatingSystem: 'iOS 17 or later', installUrl: iosAppUrl},
  android: {id: origin + '/#android-app', name: 'NepType for Android', operatingSystem: 'Android 9 or later', installUrl: androidAppUrl}
};
const themeOptions = {attribute:'data-theme', storageKey:'theme', defaultPreference:'system'};
const themePackage = path.dirname(fileURLToPath(import.meta.resolve('nepali-theme-toggle/package.json')));
const contentHash = data => createHash('sha256').update(data).digest('hex').slice(0, 12);
const hashedName = (name, content) => {
  const extension = path.extname(name);
  return `${name.slice(0, -extension.length)}.${contentHash(content)}${extension}`;
};
// Fonts, scripts and styles get content hashes so returning visitors can keep them (issue 431).
const fontDirectory = path.join(root, 'assets', 'fonts');
const fonts = new Map();
for (const name of (await readdir(fontDirectory)).sort()) {
  if (!name.endsWith('.woff2')) continue;
  const data = await readFile(path.join(fontDirectory, name));
  const file = hashedName(name, data);
  fonts.set(name, {file, data, url:`/assets/fonts/${file}`});
}
const fontUrl = name => {
  const font = fonts.get(name);
  if (!font) throw Error(`Missing font ${name}`);
  return font.url;
};
// One stylesheet in the same cascade order as the old links: theme toggle, fonts, styles, final overrides.
const finalCss = await readFile(path.join(root, 'final.css'), 'utf8');
const lightTokens = finalCss.match(/html\.final-site\[data-theme="light"\](\{[^}]*\})/)[1];
const stylesCss = (await readFile(path.join(root, 'styles.css'), 'utf8')).replace(/^@import url\([^\n]+\);\n/, '');
const fontsCss = (await readFile(path.join(root, 'fonts.css'), 'utf8'))
  .replace(/url\(\s*(['"]?)(\/assets\/fonts\/([^)'"\s]+\.woff2))\1\s*\)/g, (match, quote, url, name) => `url(${quote}${fontUrl(name)}${quote})`);
const themeCss = await readFile(path.join(themePackage, 'dist', 'styles.css'), 'utf8');
// Without JavaScript nothing sets data-theme, so repeat the light tokens for a light system.
const combinedCss = themeCss + '\n' + fontsCss + '\n' + stylesCss + '\n' +
  `${finalCss}\n@media(prefers-color-scheme:light){html.final-site:not([data-theme])${lightTokens}}\n`;
const cssFile = hashedName('styles.css', combinedCss);
const cssUrl = `/${cssFile}`;
// Modules stay readable but every relative import and worker URL points to the dependency's hashed file.
const jsSources = new Map([
  ['theme-toggle.js', await readFile(path.join(themePackage, 'dist', 'nepali-theme-toggle.js'), 'utf8')],
  ['theme.js', await readFile(path.join(root, 'theme.js'), 'utf8')],
  ['site.js', await readFile(path.join(root, 'site.js'), 'utf8')],
  ['platform.mjs', await readFile(path.join(root, 'platform.mjs'), 'utf8')],
  ['web-engine.mjs', await readFile(path.join(root, 'web-engine.mjs'), 'utf8')],
  ['engine-worker.mjs', await readFile(path.join(root, 'engine-worker.mjs'), 'utf8')],
  ['web-tool.mjs', await readFile(path.join(root, 'web-tool.mjs'), 'utf8')],
  ['suggestion-shortcuts.mjs', await readFile(path.join(root, 'suggestion-shortcuts.mjs'), 'utf8')],
  ['report-form.mjs', await readFile(path.join(root, 'report-form.mjs'), 'utf8')]
]);
const jsFiles = new Map();
function resolveModule(from, specifier) {
  const [, rawPath, suffix = ''] = specifier.match(/^([^?#]+)([?#].*)?$/);
  const resolved = path.posix.normalize(path.posix.join(path.posix.dirname(from), rawPath));
  const dependency = [resolved, `${resolved}.mjs`, `${resolved}.js`].find(candidate => jsSources.has(candidate));
  if (!dependency) throw Error(`Cannot hash relative module ${specifier} imported by ${from}`);
  return {dependency, suffix};
}
function hashModule(name, stack = []) {
  if (jsFiles.has(name)) return jsFiles.get(name);
  if (stack.includes(name)) throw Error(`Circular module import: ${[...stack, name].join(' -> ')}`);
  const source = jsSources.get(name);
  if (source === undefined) throw Error(`Unknown module ${name}`);
  const outputSource = source.replace(/(['"`])(\.{1,2}\/[^'"`]*)(\1)/g, (match, quote, specifier) => {
    const {dependency, suffix} = resolveModule(name, specifier);
    const hashed = hashModule(dependency, [...stack, name]);
    const relative = path.posix.relative(path.posix.dirname(name), hashed.file);
    return quote + (relative.startsWith('.') ? relative : './' + relative) + suffix + quote;
  });
  const file = hashedName(name, outputSource);
  const entry = {file, source: outputSource, url:`/${file}`};
  jsFiles.set(name, entry);
  return entry;
}
for (const name of jsSources.keys()) hashModule(name);
const js = name => {
  const entry = jsFiles.get(name);
  if (!entry) throw Error(`Unknown module ${name}`);
  return entry.url;
};
// Analytics is an ES module with splitting, so its entry, shared chunks and lazy PostHog
// chunk all need content hashes and their imports must point to the hashed files.
const analyticsBuild = await bundle({entryPoints:[path.join(root, 'analytics.mjs')], outdir:output, entryNames:'analytics', chunkNames:'[name]', bundle:true, write:false, minify:true, target:['es2020'], format:'esm', splitting:true, publicPath:'/', define:{__POSTHOG_KEY__:JSON.stringify(posthogKey), __POSTHOG_HOST__:JSON.stringify(posthogHost), __PRODUCTION__:JSON.stringify(production), __GA_MEASUREMENT_ID__:JSON.stringify(gaMeasurementId), __PUBLIC_PATHS__:JSON.stringify(publicPaths)}});
const analyticsOutputs = new Map(analyticsBuild.outputFiles.map(file => [path.basename(file.path), file.text]));
const analyticsFiles = new Map();
function hashAnalyticsChunk(name, stack = []) {
  if (analyticsFiles.has(name)) return analyticsFiles.get(name);
  if (stack.includes(name)) throw Error(`Circular analytics chunk import: ${[...stack, name].join(' -> ')}`);
  const source = analyticsOutputs.get(name);
  if (source === undefined) throw Error(`Unknown analytics chunk ${name}`);
  const outputSource = source.replace(/(['"])\/([A-Za-z0-9_.-]+\.js)\1/g, (match, quote, target) => {
    if (target === name || !analyticsOutputs.has(target)) return match;
    return quote + '/' + hashAnalyticsChunk(target, [...stack, name]).file + quote;
  });
  const file = hashedName(name, outputSource);
  const entry = {file, source: outputSource, url:`/${file}`};
  analyticsFiles.set(name, entry);
  return entry;
}
for (const name of [...analyticsOutputs.keys()].sort()) hashAnalyticsChunk(name);
const analytics = name => {
  const entry = analyticsFiles.get(name);
  if (!entry) throw Error(`Unknown analytics chunk ${name}`);
  return entry.url;
};
const analyticsUrl = analytics('analytics.js');
const themeHead = `${themeScriptTag(themeOptions)}\n  <link rel="stylesheet" href="${cssUrl}"><link rel="modulepreload" href="${js('theme-toggle.js')}"><script type="module" src="${js('theme.js')}"></script>`;
const renderThemeToggle = labels => renderToggle({variant:'segmented', transition:'fade', night:'dim', ...labels, ...themeOptions});
const themeToggle = renderThemeToggle({label:'Appearance', light:'Light', system:'System', dark:'Dark'});
const nepaliThemeToggle = renderThemeToggle({label:'थिम', light:'लाइट', system:'सिस्टम', dark:'डार्क'});
const template = (await readFile(path.join(root, 'index.html'), 'utf8'))
  .replace('<link rel="stylesheet" href="/styles.css"><link rel="stylesheet" href="/final.css">', '')
  .replace('src="/analytics.js"', `src="${analyticsUrl}"`)
  .replace('src="/site.js"', `src="${js('site.js')}"`)
  .replace('src="/web-tool.mjs"', `src="${js('web-tool.mjs')}"`)
  .replace('<!-- THEME_HEAD -->', themeHead).replace('<!-- THEME_TOGGLE -->', themeToggle);
const header = template.match(/<a class="app-bar"[\s\S]*?<\/header>/)[0];
const footer = template.match(/<footer class="site-footer">[\s\S]*?<\/footer>/)[0];

const hasNepali = slug => !slug || Boolean(pages[slug]?.ne);

function localize(html, locale, slug = '') {
  // An English-only article sends Nepali readers to the Nepali article list.
  const languageLink = `<a class="language" href="${route(locale === 'ne' ? 'en' : 'ne', hasNepali(slug) ? slug : 'articles')}" lang="${locale === 'ne' ? 'en' : 'ne'}" hreflang="${locale === 'ne' ? 'en' : 'ne'}" aria-label="${locale === 'ne' ? 'Read in English' : 'नेपालीमा पढ्नुहोस्'}">${locale === 'ne' ? 'ने' : 'EN'} <span>⌄</span></a>`;
  html = html.replace(/<a class="language"[^>]*>[\s\S]*?<\/a>/, '<!-- LANGUAGE_SWITCH -->');
  if (locale !== 'ne') return html.replace('<!-- LANGUAGE_SWITCH -->', languageLink);
  html = html.replace(themeToggle, () => nepaliThemeToggle);
  html = html.replace(/(<([a-z0-9]+)\b[^>]*data-copy="([^"]+)"[^>]*>)[\s\S]*?(<\/\2>)/g,
    (match, start, tag, key, end) => nepaliCopy[key] ? start + nepaliCopy[key] + end : match);
  for (const [english, nepali] of Object.entries(labels)) {
    html = html.replaceAll(`>${english}<`, `>${nepali}<`);
  }
  html = html.replaceAll('>NepType is also an app<', '>NepType एप पनि छ<').replaceAll('>Get it for phone or computer<', '>फोन वा कम्प्युटरमा लिनुहोस्<');
  html = html.replaceAll('Local processing</span>', 'उपकरणमै प्रशोधन</span>')
    .replaceAll('Works offline</span>', 'अफलाइन चल्छ</span>')
    .replaceAll('No connection needed</span>', 'इन्टरनेट चाहिँदैन</span>')
    .replaceAll('Copy example <span>', 'उदाहरण कपी गर्नुहोस् <span>')
    .replaceAll('Try another spelling</div>', 'अर्को हिज्जे रोज्नुहोस्</div>')
    .replaceAll('href="/articles/"', 'href="/ne/articles/"')
    .replaceAll('href="/typing-guide/"', 'href="/ne/typing-guide/"')
    .replaceAll('href="/mac/"', 'href="/ne/mac/"')
    .replaceAll('href="/windows/"', 'href="/ne/windows/"')
    .replaceAll('href="/iphone/"', 'href="/ne/iphone/"')
    .replaceAll('href="/android/"', 'href="/ne/android/"')
    .replaceAll('href="/download/"', 'href="/ne/download/"')
    .replaceAll('href="/faq/"', 'href="/ne/faq/"')
    .replaceAll('href="/about/"', 'href="/ne/about/"')
    .replaceAll('href="/privacy/"', 'href="/ne/privacy/"')
    .replaceAll('href="/terms/"', 'href="/ne/terms/"')
    .replaceAll('href="/changelog/"', 'href="/ne/changelog/"')
    .replaceAll('href="/report/"', 'href="/ne/report/"')
    .replaceAll('href="/"', 'href="/ne/"')
    .replaceAll('alt="NepType Mac app showing Roman input, Nepali spelling suggestions, and mixed Nepali and English output."', 'alt="NepType Mac एपमा रोमन इनपुट, नेपाली हिज्जे सुझाव र नेपाली तथा अंग्रेजी मिसिएको पाठ।"')
    .replaceAll('aria-label="Download NepType"', 'aria-label="NepType डाउनलोड"')
    .replaceAll('aria-label="Toggle navigation"', 'aria-label="नेभिगेसन खोल्नुहोस्"')
    .replaceAll('aria-label="Close dialog"', 'aria-label="बन्द गर्नुहोस्"')
    .replaceAll('Skip to content', 'मुख्य सामग्रीमा जानुहोस्')
    .replaceAll('aria-label="Main navigation"', 'aria-label="मुख्य नेभिगेसन"')
    .replaceAll('aria-label="Spelling suggestions"', 'aria-label="हिज्जेका सुझाव"')
    .replaceAll('aria-label="Copy text" title="Copy text"', 'aria-label="पाठ कपी गर्नुहोस्" title="पाठ कपी गर्नुहोस्"')
    .replaceAll('aria-label="Share text" title="Share text"', 'aria-label="पाठ सेयर गर्नुहोस्" title="पाठ सेयर गर्नुहोस्"')
    .replaceAll('aria-label="Platform availability"', 'aria-label="प्लेटफर्मको उपलब्धता"')
    .replaceAll('aria-label="NepType on Mac"', 'aria-label="Mac मा NepType"')
    .replaceAll('aria-label="Choose the meaning of pani"', 'aria-label="pani को हिज्जे रोज्नुहोस्"')
    .replaceAll('>All Nepali</option>', '>सबै नेपाली</option>')
    .replaceAll('This typing pad needs JavaScript. The app and instructions are available on', 'यो टाइपिङ प्याडलाई JavaScript चाहिन्छ। एप र निर्देशन यहाँ उपलब्ध छन्:');
  return html.replace('<!-- LANGUAGE_SWITCH -->', languageLink);
}

function metadata(locale, slug, title, description) {
  const url = canonical(locale, slug);
  const content = pages[slug]?.[locale];
  const webappId = origin + '/#browser-tool';
  const appId = origin + '/#mac-app';
  const windowsAppId = origin + '/#windows-app';
  const publisherId = origin + '/#organization';
  const mobileApp = mobileApps[slug];
  const mainEntityId = content?.kind === 'article' ? url + '#article' : !slug ? webappId : slug === 'mac' ? appId : slug === 'windows' && windowsRelease ? windowsAppId : mobileApp ? mobileApp.id : null;
  const articleImage = content?.kind === 'article' && content.image;
  const socialImage = content?.image ? {file:content.image.src.replace('/assets/', ''),width:content.image.width,height:content.image.height,alt:escape(content.image.alt)} : slug === 'mac' ? {file:'neptype-mac.png',width:720,height:540,alt:locale === 'ne' ? 'Mac मा NepType नेपाली टाइपिङ एप' : 'NepType Nepali typing app on Mac'}
    : {file:`neptype-web-${locale}.png`,width:1200,height:630,alt:locale === 'ne' ? 'NepType अनलाइन प्याडमा रोमन लेखाइ र नेपाली युनिकोड नतिजा' : 'NepType online typing pad with Roman input and Nepali Unicode output'};
  const graph = [
    {'@type': 'Organization', '@id': publisherId, name: 'NepType', url: origin + '/about/', logo: origin + '/assets/neptype-icon.png', sameAs: [repository, iosAppUrl, androidAppUrl]},
    {'@type': 'WebSite', '@id': origin + '/#website', name: 'NepType', url: origin + '/', inLanguage: ['en', 'ne'], publisher: {'@id': publisherId}},
    {'@type': content?.kind === 'collection' ? 'CollectionPage' : 'WebPage', '@id': url + '#page', url, name: title, description, inLanguage: locale, isPartOf: {'@id': origin + '/#website'},
      ...(mainEntityId ? {mainEntity: {'@id': mainEntityId}} : {}),
      ...(slug ? {breadcrumb: {'@id': url + '#breadcrumb'}} : {})}
  ];
  if (content?.kind === 'article') graph.push({
    '@type': 'Article', '@id': url + '#article', url, headline: content.heading, description, inLanguage: locale,
    mainEntityOfPage: {'@id': url + '#page'}, datePublished: content.published,
    ...(content.modified ? {dateModified: content.modified} : {}),
    ...(articleImage ? {image: origin + articleImage.src} : {}),
    author: {'@id': publisherId}, publisher: {'@id': publisherId}
  });
  if (!slug) graph.push({'@type': 'WebApplication', '@id': webappId, name: 'NepType Online Typing Pad', url: canonical(locale, '') + '#try', applicationCategory: 'UtilitiesApplication', operatingSystem: 'Any', browserRequirements: 'Requires JavaScript and an initial network connection', isAccessibleForFree: true, offers: {'@type': 'Offer', price: 0, priceCurrency: 'USD', url: url + '#try'}, description: homeDescriptions[locale], inLanguage: ['en', 'ne'], sameAs: repository});
  if (slug === 'mac') graph.push({'@type': 'SoftwareApplication', '@id': appId, name: 'NepType for Mac', url, applicationCategory: 'UtilitiesApplication', operatingSystem: 'macOS', description, isAccessibleForFree: true, ...(downloadUrl ? {offers: {'@type': 'Offer', price: 0, priceCurrency: 'USD', url}} : {}), image: origin + '/assets/neptype-icon.png', screenshot: origin + '/assets/neptype-mac.png', sameAs: repository, ...(downloadUrl ? {downloadUrl, softwareVersion:macRelease.version, softwareRequirements:'macOS 13 or later; Apple silicon or Intel'} : {})});
  if (slug === 'windows' && windowsRelease) graph.push({'@type':'SoftwareApplication', '@id':windowsAppId, name:'NepType for Windows', url, applicationCategory:'UtilitiesApplication', operatingSystem:'Windows 10 or 11 (x64)', description, isAccessibleForFree:true, offers:{'@type':'Offer',price:0,priceCurrency:'USD',url}, downloadUrl:windowsRelease.url, softwareVersion:windowsRelease.version, sameAs:repository});
  if (mobileApp) graph.push({'@type': 'MobileApplication', '@id': mobileApp.id, name: mobileApp.name, url, applicationCategory: 'UtilitiesApplication', operatingSystem: mobileApp.operatingSystem, description, isAccessibleForFree: true, offers: {'@type': 'Offer', price: 0, priceCurrency: 'USD', url: mobileApp.installUrl}, installUrl: mobileApp.installUrl, inLanguage: ['en', 'ne'], image: origin + '/assets/neptype-icon.png', screenshot: origin + content.screenshot.src, sameAs: repository});
  if (slug) graph.push({'@type': 'BreadcrumbList', '@id': url + '#breadcrumb', itemListElement: [
    {'@type': 'ListItem', position: 1, name: 'NepType', item: canonical(locale, '')},
    ...(slug.startsWith('articles/') ? [{'@type':'ListItem',position:2,name:locale === 'ne' ? 'लेखहरू' : 'Articles',item:canonical(locale,'articles')}] : []),
    {'@type': 'ListItem', position: slug.startsWith('articles/') ? 3 : 2, name: content.heading, item: url}
  ]});
  return `<title>${escape(title)}</title>
  <meta name="description" content="${escape(description)}">
  <link rel="canonical" href="${url}">
  <link rel="alternate" hreflang="en" href="${canonical('en', slug)}">
${hasNepali(slug) ? `  <link rel="alternate" hreflang="ne" href="${canonical('ne', slug)}">\n` : ''}  <link rel="alternate" hreflang="x-default" href="${canonical('en', slug)}">
  <meta name="robots" content="${production ? 'index,follow,max-image-preview:large' : 'noindex,follow'}">
  <link rel="alternate" type="application/rss+xml" title="NepType articles" href="${canonical(locale, 'articles')}feed.xml">
  <meta property="og:type" content="${content?.kind === 'article' ? 'article' : 'website'}">
  <meta property="og:site_name" content="NepType">
  <meta property="og:title" content="${escape(title)}">
  <meta property="og:description" content="${escape(description)}">
  <meta property="og:url" content="${url}">
  <meta property="og:locale" content="${locale === 'ne' ? 'ne_NP' : 'en_US'}">
${hasNepali(slug) ? `  <meta property="og:locale:alternate" content="${locale === 'ne' ? 'en_US' : 'ne_NP'}">\n` : ''}  <meta property="og:image" content="${origin}/assets/${socialImage.file}">
  <meta property="og:image:width" content="${socialImage.width}">
  <meta property="og:image:height" content="${socialImage.height}">
  <meta property="og:image:alt" content="${socialImage.alt}">
  <meta name="twitter:card" content="summary_large_image">
  <meta name="twitter:title" content="${escape(title)}">
  <meta name="twitter:description" content="${escape(description)}">
  <meta name="twitter:image" content="${origin}/assets/${socialImage.file}">
  <meta name="twitter:image:alt" content="${socialImage.alt}">
  <link rel="preload" href="${fontUrl(locale === 'ne' ? 'noto-sans-devanagari.woff2' : 'dm-sans-latin.woff2')}" as="font" type="font/woff2" crossorigin>
  <script type="application/ld+json">${JSON.stringify({'@context': 'https://schema.org', '@graph': graph}).replaceAll('<', '\\u003c')}</script>`;
}

// Long-form articles use blocks: paragraphs with [links](url), **bold** and *italics*, plus quotes, lists and figures.
function renderBlocks(blocks, href) {
  const inline = text => escape(text)
    .replace(/\[([^\[\]]+)\]\(([^()\s]+)\)/g, (match, label, target) => `<a href="${href(target)}">${label}</a>`)
    .replace(/\*\*([^*]+)\*\*/g, '<strong>$1</strong>').replace(/\*([^*]+)\*/g, '<em>$1</em>');
  return blocks.map(block => typeof block === 'string' ? `<p>${inline(block)}</p>`
    : block.quote ? `<blockquote>${escape(block.quote)}</blockquote>`
    : block.list ? `<ul>${block.list.map(item => `<li>${inline(item)}</li>`).join('')}</ul>`
    : block.ordered ? `<ol>${block.ordered.map(item => `<li>${inline(item)}</li>`).join('')}</ol>`
    : `<figure>${renderImage(block.figure)}<figcaption>${inline(block.figure.caption)}</figcaption></figure>`).join('\n');
}

function renderImage(image, loading = 'lazy') {
  return `<img src="${escape(image.src)}" width="${image.width}" height="${image.height}" alt="${escape(image.alt)}" loading="${loading}">`;
}

// A phone page shows its screenshot right after the numbered setup steps.
function renderSections(sections, locale, screenshot) {
  const href = value => locale === 'ne' && value.startsWith('/') && !value.startsWith('/ne/') ? '/ne' + value : value;
  return sections.map(([heading, text, extra = {}]) => `${heading ? `<h2>${escape(heading)}</h2>` : ''}${extra.blocks ? renderBlocks([text, ...extra.blocks], href) : `<p>${escape(text)}</p>`}
    ${extra.steps ? `<ol>${extra.steps.map(step => `<li>${escape(step)}</li>`).join('')}</ol>` : ''}
    ${extra.steps && screenshot ? `<figure class="phone-screenshot">${renderImage(screenshot)}</figure>` : ''}
    ${extra.note ? `<p class="setup-note">${escape(extra.note)}</p>` : ''}
    ${extra.code ? `<pre><code>${escape(extra.code)}</code></pre>` : ''}
    ${extra.examples ? `<div class="table-scroll"><table><caption>${locale === 'ne' ? 'Nepali + EN का उदाहरण' : 'Nepali + EN examples'}</caption><thead><tr><th scope="col">${locale === 'ne' ? 'रोमन लेखाइ' : 'Roman input'}</th><th scope="col">${locale === 'ne' ? 'नेपाली पाठ' : 'Nepali output'}</th></tr></thead><tbody>${extra.examples.map(([roman, output]) => `<tr><td><code>${escape(roman)}</code></td><td lang="ne">${escape(output)}</td></tr>`).join('')}</tbody></table></div>` : ''}
    ${extra.links ? `<ul class="related-links">${extra.links.map(([label, target]) => `<li><a href="${escape(href(target))}">${escape(label)}</a></li>`).join('')}</ul>` : ''}`).join('\n');
}

function renderHomeHelp(locale) {
  const copy = homeHelp[locale];
  return `<section class="typing-help container" aria-labelledby="how-to-title"><h2 id="how-to-title">${escape(copy.heading)}</h2><p>${escape(copy.intro)}</p><div class="typing-steps">${copy.steps.map(([heading, text]) => `<div><h3>${escape(heading)}</h3><p>${escape(text)}</p></div>`).join('')}</div><p>${escape(copy.note)}</p><h2 id="keyboard-choice-title">${escape(copy.keyboardHeading)}</h2><div class="typing-steps">${copy.keyboards.map(([heading, text]) => `<div><h3>${escape(heading)}</h3><p>${escape(text)}</p></div>`).join('')}</div><ul class="related-links">${copy.mobileLinks.map(([label, slug]) => `<li><a href="${route(locale, slug)}">${escape(label)}</a></li>`).join('')}<li><a href="${route(locale, 'typing-guide')}">${escape(copy.guide)}</a></li><li><a href="${route(locale, 'faq')}">${escape(copy.faq)}</a></li><li><a href="${route(locale, 'mac')}">${escape(copy.mac)}</a></li><li><a href="${route(locale, 'articles')}">${locale === 'ne' ? 'टाइपिङका लेख र सुझाव' : 'More typing articles and tips'}</a></li>${articles.filter(article => articleLocales(article).includes(locale)).slice(0,2).map(article => `<li><a href="${route(locale, 'articles/'+article.slug)}">${escape(article[locale].heading)}</a></li>`).join('')}</ul></section>`;
}

function displayDate(value, locale) {
  return new Intl.DateTimeFormat(locale === 'ne' ? 'ne-NP' : 'en-US', {year:'numeric',month:'long',day:'numeric',timeZone:'UTC'}).format(new Date(value+'T12:00:00Z'));
}

// The form itself comes from report-form.mjs, which also reads the word an app puts after # in the link.
function renderReportPage(locale, content) {
  return `<main id="main" class="document-page container"><a class="back-link" href="${route(locale)}">${locale === 'ne' ? 'NepType गृहपृष्ठ' : 'NepType home'}</a><div id="report-page" data-heading="h1"><h1>${escape(content.heading)}</h1></div><noscript><p>${locale === 'ne' ? 'यो फारमलाई JavaScript चाहिन्छ।' : 'This form needs JavaScript.'}</p></noscript><script type="module" src="${js('report-form.mjs')}"></script></main>`;
}

function renderArticleList(content, locale) {
  if (!content.articleList) return '';
  return `<div class="article-list">${content.articleList.map(article => `<article><p class="article-date"><time datetime="${article.published}">${escape(displayDate(article.published,locale))}</time></p><h2><a href="${route(locale,'articles/'+article.slug)}">${escape(article.heading)}</a></h2><p>${escape(article.description)}</p></article>`).join('')}</div>`;
}

function finish(html, locale, slug, title, description) {
  html = html.replaceAll('data-device-download', `data-device-download data-mac-url="${escape(downloadUrl || '')}" data-windows-url="${escape(windowsRelease?.url || '')}"`);
  if (downloadUrl) html = html.replace(/<a\b[^>]*data-mac-download[^>]*>/g, tag => tag.replace(/href="[^"]*"/, `href="${escape(downloadUrl)}"`).replace('neptype_app_cta_clicked','neptype_download_clicked'));
  html = html.replace(/<title>[\s\S]*?<\/title>/, '').replace(/\s*<meta name="description"[^>]*>/, '');
  html = html.replace('<html lang="en"', `<html lang="${locale}"`);
  return html.replace('</head>', metadata(locale, slug, title, description) + '\n</head>');
}

await rm(output, {recursive: true, force: true});
await mkdir(path.join(output, 'assets'), {recursive: true});
for (const asset of ['neptype-icon.png', 'neptype-mac.png', 'neptype-web-en.png', 'neptype-web-ne.png', 'neptype-iphone.png', 'neptype-iphone-preview.png', 'neptype-android.png', 'neptype-android-preview.png']) {
  await copyFile(path.join(root, 'assets', asset), path.join(output, 'assets', asset));
}
await mkdir(path.join(output, 'assets', 'fonts'), {recursive: true});
for (const name of (await readdir(fontDirectory)).sort()) {
  const font = fonts.get(name);
  if (font) await writeFile(path.join(output, 'assets', 'fonts', font.file), font.data);
  else await copyFile(path.join(fontDirectory, name), path.join(output, 'assets', 'fonts', name));
}
await cp(path.join(root, 'assets', 'articles'), path.join(output, 'assets', 'articles'), {recursive: true});
// Only production assets are published; design variations and evidence stay in the repo.
for (const {file, source} of jsFiles.values()) await writeFile(path.join(output, file), source);
for (const {file, source} of analyticsFiles.values()) await writeFile(path.join(output, file), source);
await writeFile(path.join(output, cssFile), combinedCss);
// Build the same Rust engine and embedded dictionary used by native adapters.
execFileSync('bash', [path.join(root, '../scripts/build-web-engine.sh')], {stdio:'inherit'});
const wasm = await readFile(path.join(root, 'engine-build/neptype_engine_bg.wasm'));
const wasmSha256 = createHash('sha256').update(wasm).digest('hex');
const compressed = gzipSync(wasm, {level:9});
const assetPath = `/engine/${wasmSha256}`;
await mkdir(path.join(output, assetPath), {recursive:true});
await copyFile(path.join(root, 'engine-build/neptype_engine.js'), path.join(output, assetPath, 'neptype_engine.js'));
// With ENGINE_CDN_BASE set, the two large files go to Cloudflare R2 instead of dist/ (issue 17).
// A failed upload throws, so the deploy stops rather than publishing a site with no engine.
const cdn = cdnSettings();
if (cdn) {
  await uploadEngine({settings:cdn, assetPath, wasm, compressed});
  // Only production prunes, so a deploy preview can never delete the engine the live site uses.
  // Also keep the engine that engine/data/runtime-source.json pins: clean checkouts and Windows CI
  // download it to recover the native dictionary pack.
  const pinned = JSON.parse(await readFile(path.join(root, '../engine/data/runtime-source.json'), 'utf8')).url.match(/\/engine\/[0-9a-f]{64}(?=\/)/)?.[0];
  if (production) await pruneExceptLive({origin, settings:cdn, currentAssetPath:assetPath, keepAssetPaths:pinned ? [pinned] : []});
}
else {
  await writeFile(path.join(output, assetPath, engineFiles.wasm.name), wasm);
  await writeFile(path.join(output, assetPath, engineFiles.compressed.name), compressed);
}
await copyWordUpdates(path.join(root, '../data/word-updates'), output);
const dictionary = JSON.parse(await readFile(path.join(root, '../engine/data/manifest.json'), 'utf8'));
await writeFile(path.join(output, 'engine-config.json'), JSON.stringify(engineConfig({assetPath, cdnBase:cdn?.base, wasmSha256, wasmBytes:wasm.length, compressedBytes:compressed.length, compressedSha256:createHash('sha256').update(compressed).digest('hex'), dictionaryId:dictionary.id})));
await writeFile(path.join(output, 'assets/neptype-dictionaries.json'), JSON.stringify(dictionary));
await copyFile(path.join(root, '../engine/data/RUST-LICENSES.txt'), path.join(output, 'assets/RUST-LICENSES.txt'));
for (const license of ['CMUDICT-LICENSE.txt','GOOGLE-NE-ATTRIBUTION.txt','AKSHARANTAR-ATTRIBUTION.txt','SAMBAT-ATTRIBUTION.txt']) await copyFile(path.join(root, '../data/sources', license), path.join(output, 'assets', license));

const urls = [];
for (const locale of ['en', 'ne']) {
  const description = homeDescriptions[locale];
  const home = finish(localize(template, locale).replace('<!-- HOME_DOWNLOADS -->', renderHomeDownloads(locale, releases, escape)).replace('<!-- HOME_HELP -->', renderHomeHelp(locale)), locale, '', homeTitle[locale], description);
  const directory = path.join(output, route(locale));
  await mkdir(directory, {recursive: true});
  await writeFile(path.join(directory, 'index.html'), home);
  urls.push({slug: '', locale});
  for (const [slug, translated] of Object.entries(pages)) {
    const content = translated[locale];
    if (!content) continue;
    const sections = renderSections(content.sections, locale, content.screenshot);
    const byline = content.kind === 'article' ? `<p class="article-byline">${locale === 'ne' ? 'लेखन: ' : 'By '}<a href="${route(locale, 'about')}">${locale === 'ne' ? 'NepType परियोजना' : 'NepType project'}</a> · <time datetime="${content.published}">${escape(displayDate(content.published,locale))}</time></p>` : '';
    const related = `<p class="page-tool-link"><a href="${route(locale)}#try">${locale === 'ne' ? 'अनलाइन नेपाली टाइपिङ प्याड खोल्नुहोस्' : 'Open the online Nepali typing pad'} →</a></p>`;
    const nativeDownload = slug === 'mac' ? downloadUrl : slug === 'windows' ? windowsRelease?.url : null;
    const storeUrl = slug === 'iphone' ? iosAppUrl : slug === 'android' ? androidAppUrl : null;
    const linkUrl = nativeDownload || storeUrl || repository;
    const linkText = nativeDownload ? (slug === 'windows' ? (locale === 'ne' ? 'Windows का लागि डाउनलोड गर्नुहोस्' : 'Download for Windows') : (locale === 'ne' ? 'Mac का लागि डाउनलोड गर्नुहोस् (.dmg)' : 'Download for Mac (.dmg)')) : content.link;
    const linkEvent = nativeDownload || storeUrl ? 'neptype_download_clicked' : 'neptype_source_opened';
    const platformName = slug === 'windows' ? 'Windows' : slug === 'iphone' ? 'iOS' : slug === 'android' ? 'Android' : '';
    const privacyControl = slug === 'privacy' ? `<p id="analytics"><button class="button" id="analytics-toggle" type="button" hidden>${locale === 'ne' ? 'एनालिटिक्स सेटिङ' : 'Analytics settings'}</button></p>` : '';
    const pageAction = (linkText ? `<p><a class="button" href="${escape(linkUrl)}" data-analytics-event="${linkEvent}" data-placement="${slug}"${platformName ? ` data-platform="${platformName}"` : ''}${nativeDownload ? '' : ' target="_blank" rel="noopener noreferrer"'}>${escape(linkText)}</a></p>` : '');
    const phonePage = slug === 'iphone' || slug === 'android';
    const phoneFacts = slug === 'iphone' ? (locale === 'ne' ? 'निःशुल्क · iOS 17 वा पछिल्लो।' : 'Free · iOS 17 or later.')
      : slug === 'android' ? (locale === 'ne' ? 'निःशुल्क · Android 9 वा पछिल्लो।' : 'Free · Android 9 or later.') : null;
    const nativePage = slug === 'mac' || slug === 'windows' || phonePage;
    const facts = phoneFacts ? `<p>${escape(phoneFacts)}</p>` : nativeDownload ? `<p>${locale === 'ne' ? 'निःशुल्क डाउनलोड' : 'Free download'}${(facts => facts ? ' · ' + escape(facts) : '')(releaseFacts(locale, slug === 'mac' ? releases.macInfo : releases.windowsInfo))}${locale === 'ne' ? '।' : '.'}</p>` : '';
    const body = slug === 'download' ? renderDownloadPage(locale, releases, escape) : content.kind === 'report' ? renderReportPage(locale, content) : `<main id="main" class="document-page container"><a class="back-link" href="${route(locale)}">${locale === 'ne' ? 'NepType गृहपृष्ठ' : 'NepType home'}</a><h1>${escape(content.heading)}</h1>${byline}${content.image && !phonePage ? `<figure>${renderImage(content.image, 'eager')}</figure>` : ''}${nativePage ? pageAction + facts : ''}${sections}${renderArticleList(content,locale)}${related}${nativePage ? '' : pageAction}${privacyControl}</main>`;
    let html = `<!doctype html><html lang="en" data-design="graphite" class="final-site"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title></title>${themeHead}<link rel="icon" href="/assets/neptype-icon.png"><script type="module" src="${analyticsUrl}"></script><script type="module" src="${js('site.js')}"></script></head><body><a class="skip-link" href="#main">Skip to content</a>${slug === 'download' ? header.replace(/<a class="app-bar"[\s\S]*?<\/a>/, '') : header}${body}${footer}</body></html>`;
    html = localize(html, locale, slug).replaceAll('href="#features"', `href="${route(locale)}#features"`).replaceAll('href="#platforms"', `href="${route(locale)}#platforms"`).replaceAll('href="#try"', `href="${route(locale)}#try"`);
    html = finish(html, locale, slug, content.title, content.description);
    const pageDirectory = path.join(output, route(locale, slug));
    await mkdir(pageDirectory, {recursive: true});
    await writeFile(path.join(pageDirectory, 'index.html'), html);
    urls.push({slug, locale});
  }
}

const sitemap = `<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n${urls.map(({locale, slug}) => `  <url><loc>${canonical(locale, slug)}</loc>${pages[slug]?.[locale]?.published ? `<lastmod>${pages[slug][locale].modified || pages[slug][locale].published}</lastmod>` : ''}</url>`).join('\n')}\n</urlset>\n`;
await writeFile(path.join(output, 'sitemap.xml'), sitemap);
for (const locale of ['en','ne']) {
  const feed = `<?xml version="1.0" encoding="UTF-8"?><rss version="2.0"><channel><title>NepType ${locale === 'ne' ? 'लेखहरू' : 'typing articles'}</title><link>${canonical(locale,'articles')}</link><description>${escape(pages.articles[locale].description)}</description><language>${locale}</language>${articles.filter(article => articleLocales(article).includes(locale)).slice(0,20).map(article => `<item><title>${escape(article[locale].heading)}</title><link>${canonical(locale,'articles/'+article.slug)}</link><guid isPermaLink="true">${canonical(locale,'articles/'+article.slug)}</guid><description>${escape(article[locale].description)}</description></item>`).join('')}</channel></rss>`;
  await writeFile(path.join(output,route(locale,'articles'),'feed.xml'),feed);
}
// Sparkle in-app update feed for the Mac app (absent until a release carries a signature).
const appcast = macAppcast(macRelease);
if (appcast) {
  await mkdir(path.dirname(path.join(output, macAppcastPath)), {recursive: true});
  await writeFile(path.join(output, macAppcastPath), appcast);
}
// WinSparkle in-app update feed for the Windows pad (absent until a release carries a signature).
const windowsFeed = windowsAppcast(JSON.parse(await readFile(path.join(root, 'windows-release.json'), 'utf8')));
if (windowsFeed) {
  await mkdir(path.dirname(path.join(output, windowsAppcastPath)), {recursive: true});
  await writeFile(path.join(output, windowsAppcastPath), windowsFeed);
}
// Crawlers must be allowed to fetch previews to see their noindex directive.
await writeFile(path.join(output, 'robots.txt'), `User-agent: *\nAllow: /\n${production ? `Sitemap: ${origin}/sitemap.xml\n` : ''}`);
if (!production) await writeFile(path.join(output, '_headers'), '/*\n  X-Robots-Tag: noindex, follow\n');
const notFoundHeader = header.replaceAll('href="#try"', 'href="/#try"');
const notFound = `<!doctype html><html lang="en" data-design="graphite" class="final-site"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>Page not found | NepType</title><meta name="robots" content="noindex">${themeHead}<script type="module" src="${js('site.js')}"></script></head><body><a class="skip-link" href="#main">Skip to content</a>${notFoundHeader}<main id="main" class="document-page container"><h1>Page not found.</h1><p><a href="/">Back to NepType</a></p></main></body></html>`;
await writeFile(path.join(output, '404.html'), notFound);
console.log(`Built ${urls.length} static pages for ${origin} (${production ? 'indexable production' : 'noindex preview'}).`);
