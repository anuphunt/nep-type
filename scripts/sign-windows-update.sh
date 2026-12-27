#!/usr/bin/env bash
# Signs a verified Windows installer for in-app updates and records the
# signature in landing-page/windows-release.json, which builds the WinSparkle
# feed at neptype.com/updates/windows/appcast.xml.
#
# WinSparkle uses Sparkle's EdDSA format, so this signs with the same key as
# the Mac app: the private half stays in the login Keychain, and the public
# half is platforms/windows/installer/update-public-key.txt.
#
# Usage: scripts/sign-windows-update.sh path/to/NepType-<version>-windows-x64-setup.exe
# Run it after windows-release.json describes this exact installer (CI run, SHA-256, size).
set -euo pipefail
cd "$(dirname "$0")/.."
installer="${1:?Usage: scripts/sign-windows-update.sh NepType-<version>-windows-x64-setup.exe}"
case "$(basename "$installer")" in *voice-test*)
  echo 'This is the installer for people who test voice typing. It is not public yet and never goes into the update feed.' >&2; exit 1 ;;
esac
[ -f "$installer" ] || { echo "No such installer: $installer" >&2; exit 1; }
# Sparkle's tools come with the Mac build (swift build); override with SPARKLE_BIN.
sparkle_bin="${SPARKLE_BIN:-.build/artifacts/sparkle/Sparkle/bin}"
[ -x "$sparkle_bin/sign_update" ] || { echo "Sparkle's sign_update is missing. Run swift build once, or set SPARKLE_BIN." >&2; exit 1; }
public_key="$(tr -d '[:space:]' < platforms/windows/installer/update-public-key.txt)"
[ "$("$sparkle_bin/generate_keys" -p 2>/dev/null || true)" = "$public_key" ] || {
  echo 'The Keychain signing key does not match update-public-key.txt; installed pads would reject this update.' >&2; exit 1; }
signature="$("$sparkle_bin/sign_update" -p "$installer")"
"$sparkle_bin/sign_update" --verify "$installer" "$signature"
python3 - "$installer" "$signature" <<'PY'
import datetime, hashlib, json, pathlib, sys
installer = pathlib.Path(sys.argv[1])
manifest = pathlib.Path('landing-page/windows-release.json')
release = json.loads(manifest.read_text())
data = installer.read_bytes()
if (not release.get('verified') or installer.name != release['url'].rsplit('/', 1)[-1]
        or hashlib.sha256(data).hexdigest() != release['sha256'] or len(data) != release['bytes']):
    sys.exit('This installer is not the verified release in windows-release.json (name, SHA-256 and size must match).')
release['edSignature'] = sys.argv[2]
release['published'] = datetime.datetime.now(datetime.timezone.utc).replace(microsecond=0).isoformat().replace('+00:00', 'Z')
manifest.write_text(json.dumps(release, indent=2, ensure_ascii=False) + '\n')
print(f'Signed {installer.name} for in-app updates. Review and commit landing-page/windows-release.json.')
PY
