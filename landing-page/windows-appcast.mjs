// WinSparkle update feed for the Windows pad, served at /updates/windows/appcast.xml.
// Built from windows-release.json so the website download and the in-app update
// always point at the same verified installer. Releases without an EdDSA
// signature (everything before in-app updates) produce no feed.
import {windowsDownload} from './windows-release.mjs';

export const windowsAppcastPath = 'updates/windows/appcast.xml';

// Inno Setup switches for an in-app update: a progress window but no wizard
// pages, no automatic restart, errors still shown (the pad has already closed),
// and reopen the pad once the keyboard upgrade has committed (see
// RelaunchAfterUpdate in platforms/windows/installer/neptype.iss).
// platforms/windows/installer/verify.ps1 runs the installer with this exact string.
export const windowsUpdateArguments = '/SILENT /SP- /NORESTART /RELAUNCH=1';

const escape = text => String(text).replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;');

// The pad compares this four-part number (built from installer/version.txt) with sparkle:version.
export function windowsBuildVersion(version) {
  const parts = /^(\d+)\.(\d+)\.(\d+)-preview\.(\d+)$/.exec(version ?? '');
  if (!parts) throw Error('Windows versions must look like x.y.z-preview.n.');
  return parts.slice(1).join('.');
}

export function windowsAppcast(release, origin = 'https://neptype.com') {
  if (!release?.edSignature) return null;
  if (!windowsDownload(release)) throw Error('Only a verified Windows release can become an in-app update.');
  // Sparkle EdDSA (ed25519) signatures are 64 bytes, base64 encoded.
  if (!/^[A-Za-z0-9+/]{86}==$/.test(release.edSignature) || Number.isNaN(Date.parse(release.published ?? ''))) {
    throw Error('Windows in-app update requires a published date and the installer\'s EdDSA signature.');
  }
  const notes = Array.isArray(release.notes) && release.notes.length
    ? `\n      <description><![CDATA[<ul>${release.notes.map(note => `<li>${escape(note)}</li>`).join('')}</ul>]]></description>` : '';
  return `<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>NepType for Windows</title>
    <link>${origin}/${windowsAppcastPath}</link>
    <language>en</language>
    <item>
      <title>NepType ${release.version}</title>
      <pubDate>${new Date(release.published).toUTCString()}</pubDate>
      <sparkle:version>${windowsBuildVersion(release.version)}</sparkle:version>
      <sparkle:shortVersionString>${release.version}</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>10.0</sparkle:minimumSystemVersion>${notes}
      <enclosure url="${escape(release.url)}" length="${release.bytes}" type="application/octet-stream" sparkle:os="windows-x64" sparkle:installerArguments="${windowsUpdateArguments}" sparkle:edSignature="${release.edSignature}"/>
    </item>
  </channel>
</rss>
`;
}
