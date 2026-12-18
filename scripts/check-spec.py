#!/usr/bin/env python3
"""Check that a pull request adding a lot of app code comes with a valid OpenSpec change.

Usage: check-spec.py <base-commit>
SPEC_CHECK_MODE=require fails the check; anything else only warns.
SPEC_EXEMPT=true skips the size rule (the no-spec-needed label).
"""
import os
import re
import subprocess
import sys

MAX_LINES = 200
OPENSPEC = ["npx", "--yes", "@fission-ai/openspec@1.15.0"]
CODE_FOLDERS = ("engine/src/", "Sources/", "platforms/", "shared/", "portable-core/", "landing-page/")
CODE_FILES = (".rs", ".swift", ".kt", ".java", ".py", ".c", ".cpp", ".h", ".js", ".mjs", ".ts", ".css", ".html", ".xml")
TESTS = re.compile(r"(^|/)(tests?|Tests)/")
CHANGE = re.compile(r"^openspec/changes/(?!archive/)([a-z0-9][a-z0-9-]*)/")
ARCHIVED = re.compile(r"^openspec/changes/archive/[^/]+/")


def is_app_code(path):
    return path.startswith(CODE_FOLDERS) and path.endswith(CODE_FILES) and not TESTS.search(path)


def added_code_lines(numstat):
    """Count added app code lines in `git diff --numstat -z --no-renames` output."""
    total = 0
    for entry in filter(None, numstat.split("\0")):
        added, _, path = entry.split("\t", 2)
        if added != "-" and is_app_code(path):
            total += int(added)
    return total


def touched_changes(paths):
    """Return the active change names in the diff, and whether it has any change at all."""
    active = sorted({match[1] for path in paths if (match := CHANGE.match(path))})
    return active, bool(active) or any(ARCHIVED.match(path) for path in paths)


def git_diff(base, *options):
    command = ["git", "diff", "-z", "--no-renames", *options, f"{base}...HEAD"]
    return subprocess.run(command, check=True, capture_output=True, text=True).stdout


def main():
    base = sys.argv[1]
    problems = []
    lines = added_code_lines(git_diff(base, "--numstat"))
    paths = list(filter(None, git_diff(base, "--name-only").split("\0")))
    active, has_change = touched_changes(paths)
    print(f"App code lines added: {lines}. Spec included: {'yes' if has_change else 'no'}.")

    if lines > MAX_LINES and not has_change and os.environ.get("SPEC_EXEMPT") != "true":
        problems.append(
            f"This pull request adds {lines} lines of app code but no OpenSpec change. "
            "See 'Larger changes start with a spec' in CONTRIBUTING.md."
        )
    for name in active:
        # A change that this pull request archives or deletes is no longer there to validate.
        if os.path.isdir(f"openspec/changes/{name}"):
            if subprocess.run([*OPENSPEC, "validate", name, "--type", "change", "--strict"]).returncode:
                problems.append(f"The OpenSpec change '{name}' is not valid. See the log for details.")
    if any(path.startswith("openspec/specs/") and path.endswith(".md") for path in paths):
        if subprocess.run([*OPENSPEC, "validate", "--specs", "--strict"]).returncode:
            problems.append("The main specs in openspec/specs are not valid. See the log for details.")

    required = os.environ.get("SPEC_CHECK_MODE") == "require"
    for problem in problems:
        print(f"::{'error' if required else 'warning'} title=Spec check::{problem}")
    return 1 if problems and required else 0


if __name__ == "__main__":
    sys.exit(main())
