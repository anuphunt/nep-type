#!/bin/bash
# Developer verification only: no input source installation or settings changes.
set -uo pipefail
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
results=0
run() {
  local title="$1"; shift
  printf '\n%s\n' "== $title =="
  if "$@"; then printf '%s\n' "PASS: $title"; else printf '%s\n' "FAIL: $title"; results=1; fi
}
scratch="${TMPDIR:-/tmp}/neptype-local-verification-${UID}"
mkdir -p "$scratch"
export CLANG_MODULE_CACHE_PATH="$scratch/clang-cache"
export SWIFTPM_MODULECACHE_OVERRIDE="$scratch/clang-cache"
export PYTHONPYCACHEPREFIX="$scratch/python-cache"
export NEPTYPE_ALIAS_INDEX="$root/data/compiled/google-ne-aliases.tsv"
export NEPTYPE_AKSHARANTAR_INDEX="$root/data/compiled/aksharantar-indiccorp-v1.tsv"
# SwiftPM's own sandbox cannot be nested in some managed environments.
# Tests leave an engine in target/ that reads the dictionary from this checkout; the host
# build after them puts the embedded one, as shipped, back for the checks below.
run "Rust core and exhaustive dictionary parity" "$HOME/.cargo/bin/cargo" test --release --locked --manifest-path "$root/engine/Cargo.toml"
run "Rust host build" bash "$root/scripts/build-shared-engine.sh"
run "English autocorrect evaluation" python3 "$root/evaluation/english-autocorrect/verify.py"
run "English swipe evaluation" python3 "$root/evaluation/english-swipe/verify.py"
run "Nepali swipe word list" python3 "$root/scripts/build-nepali-swipe.py" --check
run "Nepali swipe evaluation" python3 "$root/evaluation/nepali-swipe/verify.py"
run "Swift core tests" swift test --disable-sandbox --package-path "$root" --scratch-path "$scratch/swift" --cache-path "$scratch/cache" --config-path "$scratch/config" --security-path "$scratch/security"
run "Mac app with voice typing" bash "$root/scripts/build.sh"
run "Mac build scripts and built app" env NEPTYPE_VOICE=1 NEPTYPE_MAC_APP="$root/build/NepType.app" python3 -m unittest discover -s "$root/scripts/tests" -p 'test_mac*.py'
# Voice typing is off on Intel Macs, so there are no practice texts to compare.
run "Mac typing pad" bash -c '"$1/build/NepType.app/Contents/MacOS/NepType" --smoke-test "$2/mac-smoke" >/dev/null && { [ "$(uname -m)" = x86_64 ] || python3 "$1/shared/voice/check.py" texts --platform mac "$2/mac-smoke/voice-texts.json"; }' _ "$root" "$scratch"
run "Portable core build" swift build --disable-sandbox --package-path "$root/portable-core" --scratch-path "$scratch/portable" --cache-path "$scratch/portable-cache" --config-path "$scratch/portable-config" --security-path "$scratch/portable-security"
export NEPTYPE_TEST_CORE="$root/engine/target/release/neptype-conformance"
run "Portable protocol" python3 "$root/portable-core/tests/conformance.py" "$NEPTYPE_TEST_CORE"
run "Portable input preservation" python3 "$root/portable-core/tests/safety_corpus.py" "$NEPTYPE_TEST_CORE"
run "Legacy external files cannot override embedded data" python3 "$root/portable-core/tests/corrupt-index-check.py" "$NEPTYPE_TEST_CORE"
run "Bundled index shape" python3 "$root/scripts/audit-index-shape.py" "$NEPTYPE_ALIAS_INDEX" "$NEPTYPE_AKSHARANTAR_INDEX"
run "Linux mock IBus" bash -c 'cd "$1" && python3 -m unittest discover -s tests -q' _ "$root/platforms/linux"
run "Windows mock TSF" "$root/platforms/windows/tests/run.sh"
if [ -n "${ANDROID_HOME:-}" ] && command -v gradle >/dev/null 2>&1; then
  # Gradle needs the pinned speech model before it compiles the tests. They build no native
  # code, so this step needs no NDK; files that are already there are only verified.
  run "Android voice typing files" python3 "$root/scripts/fetch-voice-runtime.py" --target aarch64-linux-android --target armv7-linux-androideabi
  run "Android keyboard unit tests" bash -c 'cd "$1" && gradle -q testDebugUnitTest' _ "$root/platforms/android"
else
  printf '\n%s\n' 'SKIP: Android keyboard unit tests (set ANDROID_HOME and put gradle on PATH)'
fi
run "Canonical dictionary hashes" python3 "$root/scripts/engine-data.py" check
run "Word updates" python3 "$root/scripts/word-update.py" check
run "Word update publishing" python3 -m unittest "$root/scripts/tests/test_word_update.py"
run "Shared engine binding parity" bash "$root/shared/tests/run.sh"
run "Website WebAssembly and SEO" npm --prefix "$root/landing-page" test
run "iOS shared-source consistency" "$root/platforms/ios/sync-core.sh" --check "$root"
printf '\n%s\n' 'Native host behavior, Android SDK build, Windows SDK build, real IBus and enabled iOS/macOS keyboards are not tested by this script.'
exit "$results"
