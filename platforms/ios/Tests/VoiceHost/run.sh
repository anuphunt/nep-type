#!/bin/sh
# Runs voice typing in the simulator: the app and the keyboard in one program, with stand-ins for
# the microphone and the model, and then the real library and model on the recorded fixtures.
set -eu
if [ "$#" -ne 1 ]; then echo "Usage: $0 BOOTED_SIMULATOR_UDID" >&2; exit 2; fi
udid=$1
project=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
root=$(CDPATH= cd -- "$project/../.." && pwd)
app_id=app.neptype.voicehost
if xcrun simctl get_app_container "$udid" "$app_id" data >/dev/null 2>&1; then
  echo "A test host with this ID already exists; refusing to overwrite it." >&2; exit 1
fi
work=$(mktemp -d "${TMPDIR:-/tmp}/neptype-voice-host.XXXXXX")
app="$work/VoiceHost.app"
mkdir -p "$app" "$work/cache"
cleanup() { xcrun simctl uninstall "$udid" "$app_id" >/dev/null 2>&1 || true; rm -rf "$work"; }
trap cleanup EXIT HUP INT TERM
bash "$root/scripts/build-apple-engine.sh" iphonesimulator
bash "$root/scripts/build-apple-voice.sh" iphonesimulator
. "$project/Tests/VoiceHost/files.sh"
xcrun --sdk iphonesimulator swiftc -Onone -D NEPTYPE_CONTAINER_TEST -I "$root/shared/include" "$root/build/rust-apple/iphonesimulator/libneptype_engine.a" \
  "$root/build/voice-apple/iphonesimulator/libneptype_voice.a" -lc++ -sdk "$(xcrun --sdk iphonesimulator --show-sdk-path)" -target arm64-apple-ios17.0-simulator \
  -module-cache-path "$work/cache" -parse-as-library $sources "$project"/Tests/VoiceHost/*.swift -o "$app/VoiceHost"
python3 "$root/scripts/engine-data.py" stage "$app/"
cp "$root/engine/data/neptype.pack" "$root/engine/data/translit.model" "$project/NepTypeMobile/HapticsDemo.gif" "$app/"
cp "$root/build/voice-runtime/voice-model.bin" "$app/"
for notice in RUNTIME-LICENSE MODEL-LICENSE MODEL-NOTICE; do cp "$root/build/voice-runtime/licenses/$notice" "$app/VOICE-$notice.txt"; done
# Made and fetched by evaluation/voice/clips.py: recordings without speech, and two public ones with it.
cp -R "$root/evaluation/voice/audio/fixtures" "$app/fixtures"
python3 - "$root/evaluation/voice" "$app/fixtures" <<'PY'
import json, shutil, sys
from pathlib import Path
voice, target = map(Path, sys.argv[1:])
clips = json.loads((voice / "manifest.json").read_text(encoding="utf8"))["fleurs"]["clips"][:2]
for clip in clips:
    shutil.copy(voice / "audio/fleurs" / (clip["id"] + ".wav"), target)
(target / "speech.json").write_text(json.dumps({clip["id"]: clip["reference"] for clip in clips}), encoding="utf8")
PY
cat > "$app/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?><!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd"><plist version="1.0"><dict><key>CFBundleIdentifier</key><string>app.neptype.voicehost</string><key>CFBundleName</key><string>NepType Voice Test</string><key>CFBundleExecutable</key><string>VoiceHost</string><key>CFBundlePackageType</key><string>APPL</string><key>CFBundleVersion</key><string>1</string><key>CFBundleShortVersionString</key><string>1.0</string><key>NepTypeAppGroup</key><string>app.neptype.voicehost.shared</string><key>MinimumOSVersion</key><string>17.0</string><key>UIDeviceFamily</key><array><integer>1</integer><integer>2</integer></array><key>UIApplicationSceneManifest</key><dict><key>UIApplicationSupportsMultipleScenes</key><false/></dict><key>UILaunchScreen</key><dict/></dict></plist>
PLIST
codesign --force --sign - "$app"
xcrun simctl install "$udid" "$app"
container=$(xcrun simctl get_app_container "$udid" "$app_id" data)
xcrun simctl launch --console "$udid" "$app_id" || true
result="$container/tmp/voice-host.json"
test -f "$result" || { echo "Host produced no result" >&2; exit 1; }
cp "$result" "$project/Tests/VoiceHost/last-results.json"
mkdir -p "$root/evidence/voice-ios"
cp "$container"/tmp/voice-*.png "$root/evidence/voice-ios/" 2>/dev/null || true
python3 - "$result" "$root/shared/voice/check.py" <<'PY'
import json, runpy, sys
result = json.load(open(sys.argv[1]))
check = runpy.run_path(sys.argv[2])
texts = result["texts"]
problems = result["failed"]
# How it is started is said a little differently on the practice page and in the settings.
for shown, other in (("use_text", "settings_text"), ("settings_text", "use_text")):
    problems = problems + check["text_problems"]("ios", {key: text for key, text in texts["texts"].items() if key != other},
                                                 texts["values"] | {"trigger": texts["texts"][shown]}, texts["unused"] + [other])
for event in result["events"]:
    problems += check["event_problems"](event["event"], event["properties"])
print("\n".join(problems) or "Voice typing passed")
sys.exit(bool(problems) or not result["passed"] or not result["events"])
PY
