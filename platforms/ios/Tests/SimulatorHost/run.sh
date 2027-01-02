#!/bin/sh
# Temporary standalone simulator host. This is NOT a keyboard extension.
set -eu
if [ "$#" -ne 1 ]; then echo "Usage: $0 BOOTED_SIMULATOR_UDID" >&2; exit 2; fi
udid=$1
project=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
app_id=app.neptype.simulatorhost
if xcrun simctl get_app_container "$udid" "$app_id" data >/dev/null 2>&1; then
  echo "A test host with this ID already exists; refusing to overwrite it." >&2; exit 1
fi
work=$(mktemp -d "${TMPDIR:-/tmp}/neptype-ios-host.XXXXXX")
app="$work/NepTypeHost.app"
mkdir -p "$app" "$work/cache"
cleanup() { xcrun simctl uninstall "$udid" "$app_id" >/dev/null 2>&1 || true; rm -rf "$work"; }
trap cleanup EXIT HUP INT TERM
bash "$project/../../scripts/build-apple-engine.sh" iphonesimulator
xcrun --sdk iphonesimulator swiftc -O -I "$project/../../shared/include" "$project/../../build/rust-apple/iphonesimulator/libneptype_engine.a" -sdk "$(xcrun --sdk iphonesimulator --show-sdk-path)" -target arm64-apple-ios17.0-simulator -module-cache-path "$work/cache" -parse-as-library "$project"/NepTypeKeyboard/*.swift "$project"/../../Sources/NepaliCore/*.swift "$project/../../Sources/VoiceDictation/VoicePreferences.swift" "$project/../../Sources/VoiceDictation/VoiceClock.swift" "$project"/Tests/SimulatorHost/*.swift -o "$app/NepTypeHost"
python3 "$project/../../scripts/engine-data.py" stage "$app/"
cp "$project/../../engine/data/neptype.pack" "$project/../../engine/data/translit.model" "$app/"
cat > "$app/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?><!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd"><plist version="1.0"><dict><key>CFBundleIdentifier</key><string>app.neptype.simulatorhost</string><key>CFBundleName</key><string>NepType Test Host</string><key>CFBundleExecutable</key><string>NepTypeHost</string><key>CFBundlePackageType</key><string>APPL</string><key>CFBundleVersion</key><string>1</string><key>CFBundleShortVersionString</key><string>1.0</string><key>MinimumOSVersion</key><string>17.0</string><key>UIApplicationSceneManifest</key><dict><key>UIApplicationSupportsMultipleScenes</key><false/></dict><key>UILaunchScreen</key><dict/></dict></plist>
PLIST
codesign --force --sign - "$app"
xcrun simctl install "$udid" "$app"
container=$(xcrun simctl get_app_container "$udid" "$app_id" data)
xcrun simctl launch --console "$udid" "$app_id" || true
result="$container/tmp/neptype-simulator-host.json"
test -f "$result" || { echo "Host produced no result" >&2; exit 1; }
cp "$result" "$project/Tests/SimulatorHost/last-results.json"
mkdir -p "$project/../../evidence/native-keyboard"
for variant in dark shift light suggestions all-suggestions report report-thanks my-words-row add-word add-word-no-access typing-mode settings settings-no-access full-access emoji swipe swipe-nepali swipe-trail swipe-trail-light; do
  cp "$container/tmp/neptype-native-keyboard-$variant.png" "$project/../../evidence/native-keyboard/$variant.png"
done
mkdir -p "$project/../../evidence/number-row"
for variant in settings-320 settings-430 nepali-en-320 nepali-en-430 english-393 all-nepali-393 traditional-393; do
  cp "$container/tmp/neptype-number-row-$variant.png" "$project/../../evidence/number-row/iphone-$variant.png"
done
mkdir -p "$project/../../evidence/nepali-digits"
cp "$container/tmp/neptype-nepali-digits-all-nepali.png" "$project/../../evidence/nepali-digits/iphone-all-nepali-digits.png"
cp "$container/tmp/neptype-nepali-digits-nepali-en.png" "$project/../../evidence/nepali-digits/iphone-nepali-en-digits.png"
for variant in nepali-en-320 nepali-en-430 all-nepali; do
  cp "$container/tmp/neptype-held-digit-$variant.png" "$project/../../evidence/nepali-digits/iphone-held-digit-$variant.png"
done
mkdir -p "$project/../../evidence/letter-digits"
for variant in nepali-en-375 nepali-en-440 held-375 held-440 all-nepali-375 all-nepali-440 english-375 english-440 capitals-320 one-handed; do
  cp "$container/tmp/neptype-letter-digits-$variant.png" "$project/../../evidence/letter-digits/iphone-$variant.png"
done
python3 -c 'import json,sys; r=json.load(open(sys.argv[1])); sys.exit(0 if r["passed"] else 1)' "$result"
