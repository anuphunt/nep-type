// Without a country code, Apple opens the visitor's own storefront.
export const iosAppUrl = 'https://apps.apple.com/app/id6829130224';
export const androidAppUrl = 'https://play.google.com/store/apps/details?id=app.neptype';

// Best-effort presentation only. Every platform remains available on /download/.
export function detectPlatform(device = {}) {
  const ua = device.userAgent || '';
  const platform = device.userAgentData?.platform || device.platform || '';
  // iPadOS can identify as a desktop Mac; check touch before macOS.
  if (/iPhone|iPad|iPod/i.test(ua) || (/Mac/i.test(platform || ua) && device.maxTouchPoints > 1)) return 'iOS';
  if (/Android/i.test(ua + ' ' + platform)) return 'Android';
  if (/Windows|Win32|Win64/i.test(platform + ' ' + ua)) return 'Windows';
  if (/Mac/i.test(platform + ' ' + ua)) return 'macOS';
  if (/Linux|CrOS/i.test(platform + ' ' + ua)) return 'Linux';
  return 'unknown';
}

export function downloadAction(platform, locale, releases) {
  const ne = locale === 'ne';
  const prefix = ne ? '/ne' : '';
  if (platform === 'macOS' && releases.mac) return {
    href: releases.mac, label: ne ? 'Mac का लागि डाउनलोड गर्नुहोस्' : 'Download for Mac',
    event: 'neptype_download_clicked', platform, note: ne ? 'macOS 13 वा पछिल्लो · Apple silicon र Intel' : 'macOS 13 or later · Apple silicon & Intel'
  };
  if (platform === 'Windows' && releases.windows) return {
    href: releases.windows, label: ne ? 'Windows का लागि डाउनलोड गर्नुहोस्' : 'Download for Windows',
    event: 'neptype_download_clicked', platform,
    note: ne ? 'Windows 10 वा 11 · Intel वा AMD x64' : 'Windows 10 or 11 · Intel or AMD x64'
  };
  if (platform === 'iOS') return {
    href: iosAppUrl, label: ne ? 'App Store मा हेर्नुहोस्' : 'Get on the App Store',
    event: 'neptype_download_clicked', platform, note: ne ? 'iOS 17 वा पछिल्लो' : 'iOS 17 or later'
  };
  if (platform === 'Android') return {
    href: androidAppUrl, label: ne ? 'Google Play मा हेर्नुहोस्' : 'Get it on Google Play',
    event: 'neptype_download_clicked', platform, note: ne ? 'Android 9 वा पछिल्लो' : 'Android 9 or later'
  };
  if (platform === 'Linux') return {
    href: prefix + '/#try', label: ne ? 'अनलाइन नेपाली लेख्नुहोस्' : 'Type Nepali online',
    event: 'neptype_tool_cta_clicked', platform,
    note: ne ? 'यो उपकरणको एप आउँदैछ। अहिले ब्राउजरमा लेख्नुहोस्।' : 'The app for your device is coming soon. Try it in your browser.'
  };
  return {href: prefix + '/download/', label: ne ? 'NepType लिनुहोस्' : 'Get NepType', event: 'neptype_app_cta_clicked', platform: 'unknown', note: ne ? 'iPhone, Android, Mac र Windows एप उपलब्ध छन्।' : 'Available for iPhone, Android, Mac and Windows.'};
}

// The label of the bar shown above the header on phones. It always opens the download page.
export function appBarLabel(platform, locale) {
  const ne = locale === 'ne';
  if (platform === 'iOS') return ne ? 'App Store बाट डाउनलोड गर्नुहोस्' : 'Download on the App Store';
  if (platform === 'Android') return ne ? 'Google Play बाट डाउनलोड गर्नुहोस्' : 'Get it on Google Play';
  if (platform === 'macOS') return ne ? 'Mac का लागि डाउनलोड गर्नुहोस्' : 'Download for Mac';
  if (platform === 'Windows') return ne ? 'Windows का लागि डाउनलोड गर्नुहोस्' : 'Download for Windows';
  return ne ? 'फोन वा कम्प्युटरमा लिनुहोस्' : 'Get it for phone or computer';
}

export function configureDownloads(document, device) {
  const platform = detectPlatform(device);
  document.querySelectorAll('[data-app-bar]').forEach(bar => {
    bar.dataset.platform = ['iOS', 'Android', 'macOS', 'Windows'].includes(platform) ? platform : 'unknown';
    const label = bar.querySelector('[data-app-bar-label]');
    if (label) label.textContent = appBarLabel(platform, document.documentElement.lang);
  });
  const first = document.querySelector('[data-device-download]');
  if (first) {
    const action = downloadAction(platform, document.documentElement.lang, {mac:first.dataset.macUrl, windows:first.dataset.windowsUrl});
    document.querySelectorAll('[data-device-download]').forEach(link => {
      link.href = action.href;
      link.textContent = action.label;
      link.dataset.analyticsEvent = action.event;
      link.dataset.platform = action.platform;
    });
    document.querySelectorAll('[data-online-alternative]').forEach(link => { link.hidden = action.event === 'neptype_tool_cta_clicked'; });
    document.querySelectorAll('[data-device-note]').forEach(note => { note.textContent = action.note; });
  }
  document.querySelectorAll('[data-platform-card]').forEach(card => {
    const current = card.dataset.platformCard === platform;
    card.classList.toggle('is-current', current);
    const badge = card.querySelector('[data-current-device]');
    if (badge) badge.hidden = !current;
  });
}
