#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
SCRATCH="${NEPTYPE_BUILD_SCRATCH_PATH:-${TMPDIR:-/tmp}/neptype-build-${UID}}"
export CLANG_MODULE_CACHE_PATH="$SCRATCH/ModuleCache"
export SWIFTPM_MODULECACHE_OVERRIDE="$SCRATCH/ModuleCache"
bash scripts/build-apple-engine.sh macosx
export NEPTYPE_RUST_LIBRARY="$PWD/build/rust-apple/macosx/libneptype_engine.a"
# SwiftPM does not track the static library behind an unsafe linker flag, so a
# rebuilt engine would otherwise leave a stale executable in the scratch path.
NEPTYPE_BIN_PATH=$(swift build -c release --scratch-path "$SCRATCH" --cache-path "$SCRATCH/cache" --config-path "$SCRATCH/config" --security-path "$SCRATCH/security" "$@" --show-bin-path)
rm -f "$NEPTYPE_BIN_PATH/NepType"
swift build -c release --scratch-path "$SCRATCH" --cache-path "$SCRATCH/cache" --config-path "$SCRATCH/config" --security-path "$SCRATCH/security" "$@"
APP="$SCRATCH/NepType.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
mkdir -p "$APP/Contents/Resources/Licenses"
cp branding/assets/NepType.icns "$APP/Contents/Resources/NepType.icns"
cp branding/assets/neptype-mark.png "$APP/Contents/Resources/NepTypeMark.png"
python3 scripts/engine-data.py stage "$APP/Contents/Resources"
cp data/sources/CMUDICT-LICENSE.txt "$APP/Contents/Resources/Licenses/CMUDICT-LICENSE.txt"
cp data/compiled/roman-nepali.manifest.json "$APP/Contents/Resources/Licenses/ROMAN-NEPALI-PROVENANCE.json"
cp data/sources/AKSHARANTAR-ATTRIBUTION.txt "$APP/Contents/Resources/Licenses/AKSHARANTAR-ATTRIBUTION.txt"
cp data/sources/GOOGLE-NE-ATTRIBUTION.txt "$APP/Contents/Resources/Licenses/GOOGLE-NE-ATTRIBUTION.txt"
cp "$NEPTYPE_BIN_PATH/NepType" "$APP/Contents/MacOS/NepType"
# The app links Sparkle (in-app updates) from Contents/Frameworks. ditto keeps
# the framework's symlinks, which its code signature depends on.
rm -rf "$APP/Contents/Frameworks"
mkdir -p "$APP/Contents/Frameworks"
ditto "$NEPTYPE_BIN_PATH/Sparkle.framework" "$APP/Contents/Frameworks/Sparkle.framework"
cp "$SCRATCH/artifacts/sparkle/Sparkle/LICENSE" "$APP/Contents/Resources/Licenses/SPARKLE-LICENSE.txt"
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>NepType</string>
<key>CFBundleIdentifier</key><string>local.anup.neptype.prototype</string>
<key>CFBundleName</key><string>NepType</string>
<key>CFBundleDisplayName</key><string>NepType</string>
<key>CFBundleIconFile</key><string>NepType.icns</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.1.2</string>
<key>CFBundleVersion</key><string>3</string>
<key>LSMinimumSystemVersion</key><string>13.0</string>
<key>NSHighResolutionCapable</key><true/>
<key>NSPrincipalClass</key><string>NSApplication</string>
</dict></plist>
PLIST
bash scripts/build-input-source.sh "$@"
mkdir -p "$APP/Contents/Resources/Input Methods"
ditto --noextattr --norsrc "build/NepType Input.app" "$APP/Contents/Resources/Input Methods/NepType Input.app"
# The main app maps these from the bundled input method; fail the build rather
# than ship an app that cannot load its dictionary.
test -f "$APP/Contents/Resources/Input Methods/NepType Input.app/Contents/Resources/neptype.pack"
test -f "$APP/Contents/Resources/Input Methods/NepType Input.app/Contents/Resources/translit.model"
# Copied source assets can carry Finder metadata that invalidates code signing.
# Remove only that metadata from the generated bundle, not quarantine attributes.
python3 - "$APP" <<'PY'
import os,subprocess,sys
for root,dirs,files in os.walk(sys.argv[1]):
    for item in [root,*[os.path.join(root,name) for name in files]]:
        if os.path.islink(item):
            continue
        for name in subprocess.check_output(['xattr',item],text=True).splitlines():
            if name in ('com.apple.FinderInfo','com.apple.ResourceFork'):
                subprocess.run(['xattr','-d',name,item],check=True)
PY
codesign --force --sign - "$APP"
codesign --verify --deep --strict "$APP"
mkdir -p build
ditto --noextattr --norsrc "$APP" build/NepType.app
printf '\nBuilt %s\n' "$(pwd)/build/NepType.app"
