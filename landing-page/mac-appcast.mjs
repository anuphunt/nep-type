// Sparkle update feed for the Mac app, served at /updates/mac/appcast.xml.
// Built from mac-release.json so the website download and the in-app update
// always point at the same verified DMG. Releases made before in-app updates
// (no build number or EdDSA signature) produce no feed.
export const macAppcastPath = 'updates/mac/appcast.xml';

const escape = text => String(text).replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;');

export function macAppcast(release, origin = 'https://neptype.com') {
  if (!release?.edSignature && !release?.build) return null;
  const expectedUrl = `https://github.com/anuphunt/nep-type/releases/download/mac-v${release.version}/NepType-${release.version}-macos-universal.dmg`;
  if (!/^\d+\.\d+\.\d+$/.test(release.version) || !/^\d+$/.test(String(release.build)) ||
      // Sparkle EdDSA (ed25519) signatures are 64 bytes, base64 encoded.
      !/^[A-Za-z0-9+/]{86}==$/.test(release.edSignature ?? '') ||
      !Number.isSafeInteger(release.bytes) || release.bytes <= 0 ||
      release.url !== expectedUrl || !/^\d+\.\d+$/.test(release.minimumMacOS) ||
      Number.isNaN(Date.parse(release.published ?? ''))) {
    throw Error('Mac in-app update requires version, build, published date, minimumMacOS, bytes, the immutable DMG URL and its Sparkle EdDSA signature.');
  }
  const notes = Array.isArray(release.notes) && release.notes.length
    ? `\n      <description><![CDATA[<ul>${release.notes.map(note => `<li>${escape(note)}</li>`).join('')}</ul>]]></description>` : '';
  return `<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>NepType for Mac</title>
    <link>${origin}/${macAppcastPath}</link>
    <language>en</language>
    <item>
      <title>NepType ${release.version}</title>
      <pubDate>${new Date(release.published).toUTCString()}</pubDate>
      <sparkle:version>${release.build}</sparkle:version>
      <sparkle:shortVersionString>${release.version}</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>${release.minimumMacOS}</sparkle:minimumSystemVersion>
      <sparkle:fullReleaseNotesLink>https://github.com/anuphunt/nep-type/releases/tag/mac-v${release.version}</sparkle:fullReleaseNotesLink>${notes}
      <enclosure url="${escape(release.url)}" length="${release.bytes}" type="application/octet-stream" sparkle:edSignature="${release.edSignature}"/>
    </item>
  </channel>
</rss>
`;
}
