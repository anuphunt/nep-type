#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
. scripts/mac-voice.sh
neptype_voice_choose 1
SCRATCH="${NEPTYPE_INPUT_BUILD_SCRATCH_PATH:-${TMPDIR:-/tmp}/neptype-input-build-${UID}}"
export CLANG_MODULE_CACHE_PATH="$SCRATCH/ModuleCache"
export SWIFTPM_MODULECACHE_OVERRIDE="$SCRATCH/ModuleCache"
bash scripts/build-apple-engine.sh macosx
export NEPTYPE_RUST_LIBRARY="$PWD/build/rust-apple/macosx/libneptype_engine.a"
if [ "$NEPTYPE_VOICE" = 1 ]; then
  # Verified against voice/vendor/manifest.json; a file that is not the pinned one is never kept.
  python3 scripts/fetch-voice-runtime.py --target aarch64-apple-darwin --target x86_64-apple-darwin
  python3 scripts/check-mac-bundle.py runtime build/voice-runtime/x86_64-apple-darwin/libcactus.dylib --minimum "$neptype_voice_minimum"
fi
neptype_voice_library
swift build -c release --product NepTypeInput --scratch-path "$SCRATCH" --cache-path "$SCRATCH/cache" --config-path "$SCRATCH/config" --security-path "$SCRATCH/security" "$@"
APP="$SCRATCH/NepType Input.app"
# Nothing may stay from an earlier build with the other form.
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
mkdir -p "$APP/Contents/Resources/Licenses"
cp branding/assets/NepType.icns "$APP/Contents/Resources/NepType.icns"
cp branding/assets/NepTypeInput.png "$APP/Contents/Resources/NepTypeInput.png"
cp branding/assets/NepTypeInput@2x.png "$APP/Contents/Resources/NepTypeInput@2x.png"
python3 scripts/engine-data.py stage "$APP/Contents/Resources"
# The one copy of the engine data in the Mac download. NepType.app reads it from this
# nested bundle, and the installed input method carries it with it.
cp engine/data/neptype.pack engine/data/translit.model "$APP/Contents/Resources/"
cp data/sources/CMUDICT-LICENSE.txt "$APP/Contents/Resources/Licenses/CMUDICT-LICENSE.txt"
cp data/compiled/roman-nepali.manifest.json "$APP/Contents/Resources/Licenses/ROMAN-NEPALI-PROVENANCE.json"
cp data/sources/AKSHARANTAR-ATTRIBUTION.txt "$APP/Contents/Resources/Licenses/AKSHARANTAR-ATTRIBUTION.txt"
cp data/sources/SAMBAT-ATTRIBUTION.txt "$APP/Contents/Resources/Licenses/SAMBAT-ATTRIBUTION.txt"
cp data/sources/GOOGLE-NE-ATTRIBUTION.txt "$APP/Contents/Resources/Licenses/GOOGLE-NE-ATTRIBUTION.txt"
NEPTYPE_INPUT_BIN_PATH=$(swift build -c release --product NepTypeInput --scratch-path "$SCRATCH" --cache-path "$SCRATCH/cache" --config-path "$SCRATCH/config" --security-path "$SCRATCH/security" "$@" --show-bin-path)
cp "$NEPTYPE_INPUT_BIN_PATH/NepTypeInput" "$APP/Contents/MacOS/NepTypeInput"
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>NepTypeInput</string>
<key>CFBundleIdentifier</key><string>local.anup.inputmethod.NepType</string>
<key>CFBundleName</key><string>NepType Nepali</string>
<key>CFBundleDisplayName</key><string>NepType Nepali</string>
<key>CFBundleIconFile</key><string>NepType.icns</string>
<key>tsInputMethodIconFileKey</key><string>NepTypeInput.png</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>3</string>
<key>CFBundleShortVersionString</key><string>0.1.2</string>
<key>LSMinimumSystemVersion</key><string>13.0</string>
<key>LSUIElement</key><true/>
<key>NSPrincipalClass</key><string>NSApplication</string>
<key>InputMethodConnectionName</key><string>NepTypeInput_Connection</string>
<key>InputMethodServerControllerClass</key><string>NepTypeInputController</string>
<key>TISIntendedLanguage</key><string>ne</string>
<key>tsInputMethodCharacterRepertoireKey</key><array><string>Devanagari</string></array>
</dict></plist>
PLIST
signing=()
if [ "$NEPTYPE_VOICE" = 1 ]; then
  cp build/voice-runtime/voice-model.bin "$APP/Contents/Resources/voice-model.bin"
  cp build/voice-runtime/licenses/* "$APP/Contents/Resources/Licenses/"
  plist="$APP/Contents/Info.plist"
  plutil -insert NSMicrophoneUsageDescription -string "NepType voice typing (Beta) turns your speech into Nepali text on this Mac. Audio never leaves your Mac and is not saved." "$plist"
  plutil -insert NepTypeVoiceMinimumSystem -string "$neptype_voice_minimum" "$plist"
  plutil -insert NepTypeVoiceArchitectures -json "[$(printf '"%s",' $neptype_voice_architectures | sed 's/,$//')]" "$plist"
  # The app that carries this input method; package-mac.sh changes both identifiers.
  plutil -insert NepTypeAppIdentifier -string local.anup.neptype.prototype "$plist"
  case " $neptype_voice_architectures " in *" x86_64 "*)
    mkdir -p "$APP/Contents/Frameworks"
    cp build/voice-runtime/x86_64-apple-darwin/libcactus.dylib "$APP/Contents/Frameworks/libcactus.dylib"
    codesign --force --sign - "$APP/Contents/Frameworks/libcactus.dylib";;
  esac
  signing=(--entitlements platforms/mac/NepTypeInput.entitlements)
fi
# Remove Finder decoration from generated bundles before signature verification.
for attribute in com.apple.FinderInfo com.apple.ResourceFork; do
  xattr -dr "$attribute" "$APP" 2>/dev/null || true
done
codesign --force --sign - ${signing[@]+"${signing[@]}"} "$APP"
codesign --verify --deep --strict "$APP"
mkdir -p build
rm -rf "build/NepType Input.app"
ditto --noextattr --norsrc "$APP" "build/NepType Input.app"
for attribute in com.apple.FinderInfo com.apple.ResourceFork; do
  xattr -dr "$attribute" "build/NepType Input.app" 2>/dev/null || true
done
printf '\nBuilt %s\n' "$(pwd)/build/NepType Input.app"
