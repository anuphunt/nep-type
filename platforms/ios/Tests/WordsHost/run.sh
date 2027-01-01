#!/bin/sh
# Runs word updates in the simulator: the app and the keyboard in one program, with an engine that
# accepts the key tests sign with. The engine chooses its words once in a process, so each case is
# a start of its own, in the order below; some use what the one before them left.
# "measure" alone instead prints the first keyboard's start and memory, without and with saved words.
set -eu
if [ "$#" -lt 1 ]; then echo "Usage: $0 BOOTED_SIMULATOR_UDID [CASE...]" >&2; exit 2; fi
udid=$1; shift
project=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
root=$(CDPATH= cd -- "$project/../.." && pwd)
app_id=app.neptype.wordshost
cases=${*:-"keyboard pad missing damaged unreadable second-keyboard due results runs opened folder requests fetch fetched background-start links starts before-update after-update no-group"}
optimize=-Onone
if [ "$cases" = measure ]; then
  optimize=-O; some="measure measure measure measure measure"
  cases="clear $some seed $some clear $some seed $some"
fi
if xcrun simctl get_app_container "$udid" "$app_id" data >/dev/null 2>&1; then
  echo "A test host with this ID already exists; refusing to overwrite it." >&2; exit 1
fi
export PATH="$HOME/.cargo/bin:$PATH"
work=$(mktemp -d "${TMPDIR:-/tmp}/neptype-words-host.XXXXXX")
app="$work/WordsHost.app"
mkdir -p "$app" "$work/cache"
server=
cleanup() { [ -z "$server" ] || kill "$server" 2>/dev/null || true; xcrun simctl uninstall "$udid" "$app_id" >/dev/null 2>&1 || true; rm -rf "$work"; }
trap cleanup EXIT HUP INT TERM
bash "$root/scripts/build-apple-engine.sh" iphonesimulator --test-key
bash "$root/scripts/build-apple-engine.sh" iphonesimulator
bash "$root/scripts/build-apple-voice.sh" iphonesimulator
cargo build --locked --profile ci-test --example sign_test_words --features checkout-pack --manifest-path "$root/engine/Cargo.toml" --target-dir "$root/engine/target/test-key"
python3 - "$root" "$app" <<'PY'
import json, subprocess, sys
from pathlib import Path
root, app = map(Path, sys.argv[1:])
for revision, words in ((1, {"qwxqz": ["नेप्टाइप"], "qwxqt": ["कमल"], "qwxqk": ["फूल", "फल"], "haina": ["हैन", "होइन"]}),
                        (2, {"qwxqz": ["नेपटाइप"], "qwxqt": ["कलम"], "qwxqk": ["फूल", "फल"], "haina": ["हैन"]})):
    content = json.loads(subprocess.run([sys.executable, root / "scripts/word-update.py", "build", "--revision", str(revision), "--published", "2027-01-10"], check=True, capture_output=True).stdout)
    content["spellings"].update(words)
    text = json.dumps(content, ensure_ascii=False, sort_keys=True, separators=(",", ":")).encode("utf8")
    signed = subprocess.run([root / "engine/target/test-key/ci-test/examples/sign_test_words"], input=text, check=True, capture_output=True).stdout
    (app / f"words-{revision}.txt").write_bytes(signed)
PY
sdk=$(xcrun --sdk iphonesimulator --show-sdk-path)

# The engine that ships takes no file signed with the test key.
mkdir -p "$work/probe"
sed '/^import NepaliCore$/d' "$root/shared/tests/words.swift" > "$work/probe/main.swift"
xcrun --sdk iphonesimulator swiftc -Onone -I "$root/shared/include" -sdk "$sdk" -target arm64-apple-ios17.0-simulator -module-cache-path "$work/cache" \
  "$root"/Sources/NepaliCore/*.swift "$work/probe/main.swift" "$root/build/rust-apple/iphonesimulator/libneptype_engine.a" -o "$work/probe/words"
refused=$(SIMCTL_CHILD_NEPTYPE_DATA_DIR="$root/engine/data" xcrun simctl spawn "$udid" "$work/probe/words" "$work/probe/saved" "$app/words-1.txt")
case "$refused" in
  "1 1 1 1 1 -1"*"0 "*) echo "PASS: the engine that ships refuses the test key";;
  *) echo "The engine that ships did not refuse the test key: $refused" >&2; exit 1;;
esac

. "$project/Tests/VoiceHost/files.sh"
# A simulator app has its App Group from a section of the program, not from its signature.
cat > "$work/entitlements.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?><!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd"><plist version="1.0"><dict><key>application-identifier</key><string>app.neptype.wordshost</string><key>com.apple.security.application-groups</key><array><string>group.app.neptype.wordshost</string></array></dict></plist>
PLIST
xcrun --sdk iphonesimulator swiftc $optimize -D NEPTYPE_CONTAINER_TEST -I "$root/shared/include" "$root/build/rust-apple-test-key/iphonesimulator/libneptype_engine.a" \
  "$root/build/voice-apple/iphonesimulator/libneptype_voice.a" -lc++ -sdk "$sdk" -target arm64-apple-ios17.0-simulator -module-cache-path "$work/cache" \
  -Xlinker -sectcreate -Xlinker __TEXT -Xlinker __entitlements -Xlinker "$work/entitlements.plist" \
  -parse-as-library $sources "$project"/Tests/WordsHost/*.swift -o "$app/WordsHost"
cp "$root/engine/data/neptype.pack" "$root/engine/data/translit.model" "$project/NepTypeMobile/HapticsDemo.gif" "$root/build/voice-runtime/voice-model.bin" "$app/"
cat > "$app/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?><!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd"><plist version="1.0"><dict><key>CFBundleIdentifier</key><string>app.neptype.wordshost</string><key>CFBundleName</key><string>NepType Words Test</string><key>CFBundleExecutable</key><string>WordsHost</string><key>CFBundlePackageType</key><string>APPL</string><key>CFBundleVersion</key><string>1</string><key>CFBundleShortVersionString</key><string>1.0</string><key>NepTypeAppGroup</key><string>group.app.neptype.wordshost</string><key>MinimumOSVersion</key><string>17.0</string><key>UIDeviceFamily</key><array><integer>1</integer><integer>2</integer></array><key>UIApplicationSceneManifest</key><dict><key>UIApplicationSupportsMultipleScenes</key><false/></dict><key>UILaunchScreen</key><dict/><key>NSAppTransportSecurity</key><dict><key>NSAllowsLocalNetworking</key><true/></dict></dict></plist>
PLIST
codesign --force --sign - "$app"
xcrun simctl install "$udid" "$app"
# What neptype.com serves, on this Mac.
mkdir -p "$work/site/words/v1"
cp "$app/words-1.txt" "$work/site/words/v1/"
echo '{"revision": 1}' > "$work/site/words/v1/latest.json"
python3 "$project/Tests/WordsHost/server.py" "$work/site" > "$work/port" &
server=$!
while [ ! -s "$work/port" ]; do kill -0 "$server" || exit 1; sleep 0.1; done
for name in $cases; do
  if [ "$name" = no-group ]; then # the last case: the app no longer names its App Group
    plutil -remove NepTypeAppGroup "$app/Info.plist"
    codesign --force --sign - "$app"
    xcrun simctl install "$udid" "$app"
  fi
  SIMCTL_CHILD_NEPTYPE_TEST_SERVER="http://localhost:$(cat "$work/port")" xcrun simctl launch --console --terminate-running-process "$udid" "$app_id" -AppleLanguages "(ne-NP, en)" "$name" || true
done
container=$(xcrun simctl get_app_container "$udid" "$app_id" data)
python3 - "$container/tmp" "$project/Tests/WordsHost/last-results.json" $cases <<'PY'
import json, sys
from pathlib import Path
folder, target, cases = Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3:]
results = {name: json.loads(file.read_text()) if (file := folder / f"words-{name}.json").exists() else {"no result": False} for name in cases}
target.write_text(json.dumps(results, indent=1, sort_keys=True, ensure_ascii=False))
failed = [f"{name}: {check}" for name, checks in results.items() for check, passed in checks.items() if not passed]
print("\n".join(failed) or f"Word updates passed: {sum(map(len, results.values()))} checks in {len(cases)} starts")
sys.exit(bool(failed))
PY
