#!/usr/bin/env python3
"""Compares what a platform sends or shows about voice typing with the shared files beside this one.

    python3 shared/voice/check.py event EVENT.json
    python3 shared/voice/check.py texts --platform mac TEXTS.json

EVENT.json holds {"event": name, "properties": {field: value}}. TEXTS.json holds {"values":
{placeholder: text}, "texts": {key: text}} and, for texts the platform never shows, "unused": [key].
"""
import argparse
import json
import re
from pathlib import Path

HERE = Path(__file__).resolve().parent
SCHEMA = json.loads((HERE / "analytics-schema.json").read_text(encoding="utf8"))
STRINGS = json.loads((HERE / "strings.json").read_text(encoding="utf8"))


def event_problems(name, properties):
    """What is wrong with an event. The values themselves are not repeated: one could be a word."""
    fields = SCHEMA["fields"]
    problems = [] if name == SCHEMA["event"] else ["the event has another name"]
    problems += [f"{field} is missing" for field in fields if field not in properties]
    unknown = len(set(properties) - set(fields))
    if unknown:
        problems.append(f"{unknown} fields are not in the schema")
    for field, rule in fields.items():
        value = properties.get(field)
        if field in properties and not (isinstance(value, str) and (
                value in rule["values"] if "values" in rule else re.fullmatch(rule["pattern"], value, re.ASCII))):
            problems.append(f"{field} has a value that is not allowed")
    # Without inserted text there is nothing to keep or edit.
    for field in ("outcome", "edited_share"):
        if field in properties and "phrases" in properties and (properties["phrases"] == "0") != (properties[field] == "none"):
            problems.append(f"{field} does not fit the number of phrases")
    return problems


def text_problems(platform, texts, values, unused=(), language="en"):
    """Differences between a platform's texts, with their placeholders filled in, and the shared ones."""
    shared, only = STRINGS["texts"][language], STRINGS["only"]
    problems = [f"{key} is not a shared text" for key in [*texts, *unused] if key not in shared]
    for key, text in shared.items():
        fits = platform in only.get(key, [platform])
        if key not in texts:
            if fits and key not in unused:
                problems.append(f"{key} is missing")
            continue
        if not fits:
            problems.append(f"{key} is for {', '.join(only[key])}")
        missing = [name for name in re.findall(r"\{(\w+)\}", text) if name not in values]
        if missing:
            problems.append(f"{key} needs a value for {', '.join(missing)}")
        elif texts[key] != re.sub(r"\{(\w+)\}", lambda match: values[match[1]], text):
            problems.append(f"{key} differs from the shared text")
    return problems


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("event").add_argument("file", type=Path)
    texts = commands.add_parser("texts")
    texts.add_argument("--platform", required=True, choices=["ios", "android", "mac", "windows", "linux"])
    texts.add_argument("--language", default="en", choices=list(STRINGS["texts"]))
    texts.add_argument("file", type=Path)
    args = parser.parse_args()
    data = json.loads(args.file.read_text(encoding="utf8"))
    if args.command == "event":
        problems = event_problems(data.get("event"), data.get("properties", {}))
    else:
        problems = text_problems(args.platform, data["texts"], data.get("values", {}), data.get("unused", []), args.language)
    if problems:
        raise SystemExit("\n".join(problems))
    print("Matches the shared file")


if __name__ == "__main__":
    main()
