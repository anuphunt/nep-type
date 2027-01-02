#!/bin/sh
set -eu
project_dir=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
root="${1:-$project_dir/../..}"
"$project_dir/sync-core.sh" --check "$root"
cache="${TMPDIR:-/tmp}/neptype-ios-core-test-cache"
mkdir -p "$cache"
bash "$root/scripts/build-shared-engine.sh"
xcrun swiftc -I "$root/shared/include" "$root/engine/target/release/libneptype_engine.a" -module-cache-path "$cache" "$root"/Sources/NepaliCore/*.swift "$project_dir/NepTypeKeyboard/KeyLayout.swift" "$project_dir/NepTypeKeyboard/OneHanded.swift" "$project_dir/NepTypeKeyboard/KeyLetterModel.swift" "$project_dir/NepTypeKeyboard/KeyLetterModel+Language.swift" "$project_dir/NepTypeKeyboard/KeyDecoder.swift" "$project_dir/NepTypeKeyboard/EditHistory.swift" "$project_dir/NepTypeKeyboard/DoubleSpace.swift" "$project_dir/Tests/KeyLayoutTests.swift" "$project_dir/Tests/OneHandedTests.swift" "$project_dir/Tests/KeyDecoderTests.swift" "$project_dir/Tests/EditHistoryTests.swift" "$project_dir/Tests/DoubleSpaceTests.swift" "$project_dir/Tests/main.swift" -o "$cache/test-core"
"$cache/test-core" "$root/shared/fixtures/phone-undo-redo.json"
