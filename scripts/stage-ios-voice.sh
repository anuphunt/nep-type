#!/bin/bash
# Build phase of the iPhone app: builds the voice library it links and puts the speech model and
# the notices into the app. NEPTYPE_VOICE is 1, the default, or 0 for a build without voice typing.
set -euo pipefail
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
voice="${NEPTYPE_VOICE-1}"
case "$voice" in
 1) kind=real;;
 0) kind=stub;;
 *) echo "error: NEPTYPE_VOICE is 1 (with voice typing) or 0 (without), not '$voice'." >&2; exit 1;;
esac
case "${NEPTYPE_VOICE_DEFAULT-1}" in
 0|1) ;;
 *) echo "error: NEPTYPE_VOICE_DEFAULT is 1 (on until someone turns it off) or 0, not '$NEPTYPE_VOICE_DEFAULT'." >&2; exit 1;;
esac
resources="$TARGET_BUILD_DIR/$UNLOCALIZED_RESOURCES_FOLDER_PATH"
notices="RUNTIME-LICENSE MODEL-LICENSE MODEL-NOTICE"
mkdir -p "$resources"
# What an earlier build of the other kind left.
rm -f "$resources/voice-model.bin"
for notice in $notices; do rm -f "$resources/VOICE-$notice.txt"; done
# The library is a stub on the Intel simulator, so an app for it alone has no use for the model.
case " $ARCHS " in *" arm64 "*) ;; *) kind=stub;; esac
if [ "$kind" = real ]; then
 staged="$root/build/voice-runtime"
 python3 - "$root" <<'PY' || { echo "error: The speech model is not fetched. Run: python3 scripts/fetch-voice-runtime.py" >&2; exit 1; }
import json, runpy, sys
from pathlib import Path
root = Path(sys.argv[1])
verifies = runpy.run_path(str(root / "scripts/fetch-voice-runtime.py"))["verifies"]
model = json.loads((root / "voice/vendor/manifest.json").read_text(encoding="utf8"))["model"]
sys.exit(not verifies(root / "build/voice-runtime/voice-model.bin", model["file"]))
PY
fi
if [ "$voice" = 1 ]; then "$root/scripts/build-apple-voice.sh" "$PLATFORM_NAME"; else "$root/scripts/build-apple-voice.sh" "$PLATFORM_NAME" stub; fi
[ "$kind" = real ] || exit 0
cp -c "$staged/voice-model.bin" "$resources/voice-model.bin" 2>/dev/null || cp "$staged/voice-model.bin" "$resources/voice-model.bin"
for notice in $notices; do cp "$staged/licenses/$notice" "$resources/VOICE-$notice.txt"; done
