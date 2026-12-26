#!/usr/bin/env python3
"""Check the staged speech runtime and model against voice/vendor/manifest.json.

    python3 scripts/voice-runtime.py check                       # the model, the notices and every staged target
    python3 scripts/voice-runtime.py check --target <rust-target>  # that target must be staged too
"""
import argparse
import importlib.util
import json
from pathlib import Path

spec = importlib.util.spec_from_file_location("fetch_voice_runtime", Path(__file__).with_name("fetch-voice-runtime.py"))
fetcher = importlib.util.module_from_spec(spec)
spec.loader.exec_module(fetcher)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("command", choices=["check"])
    parser.add_argument("--target", action="append", default=[])
    args = parser.parse_args()
    manifest = json.loads(fetcher.MANIFEST.read_text(encoding="utf8"))
    targets = {t for t in manifest["runtime"]["targets"] if (fetcher.STAGE / t).is_dir()} | set(args.target)
    unknown = targets - set(manifest["runtime"]["targets"])
    if unknown:
        raise SystemExit("No speech runtime is pinned for: " + ", ".join(sorted(unknown)))
    bad = [str(path.relative_to(fetcher.STAGE)) for path, pin, _ in fetcher.staged(manifest, sorted(targets))
           if not fetcher.verifies(path, pin)]
    if bad:
        raise SystemExit("Missing or not the pinned file: " + ", ".join(bad) + "\nRun scripts/fetch-voice-runtime.py")
    model = manifest["model"]
    print(f"Voice runtime verified: {model['id']}@{model['revision']}, {len(targets)} target(s)")


if __name__ == "__main__":
    main()
