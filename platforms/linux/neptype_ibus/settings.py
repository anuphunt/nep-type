"""The person's saved NepType choices, shared by the IBus engine and the typing pad.

Only explicit choices are written. A missing key means "not chosen yet", so the
current mode's default (asked from the engine) applies. Nothing typed is kept.
"""
import json
import os
from pathlib import Path

NEPALI_DIGITS = "nepaliDigits"
PURNABIRAM_SPACE = "purnabiramSpace"


def config_path(environ=None):
    environ = os.environ if environ is None else environ
    base = environ.get("XDG_CONFIG_HOME", "")
    # The XDG spec says to ignore a relative path.
    root = Path(base) if base and os.path.isabs(base) else Path.home() / ".config"
    return root / "neptype" / "settings.json"


def _load(path):
    try:
        with open(path, encoding="utf-8") as file:
            value = json.load(file)
    except (OSError, ValueError):
        return {}
    return value if isinstance(value, dict) else {}


def load_nepali_digits(path=None):
    """True or False once the person has chosen, otherwise None."""
    value = _load(path or config_path()).get(NEPALI_DIGITS)
    return value if isinstance(value, bool) else None


def save_nepali_digits(on, path=None):
    """Save the choice, keeping any other settings. Returns False if it could not be written."""
    return _save(NEPALI_DIGITS, on, path)


def load_purnabiram_space(path=None):
    """Whether "Space before ।" is on: off until the person turns it on."""
    return _load(path or config_path()).get(PURNABIRAM_SPACE) is True


def save_purnabiram_space(on, path=None):
    """As save_nepali_digits, for "Space before ।"."""
    return _save(PURNABIRAM_SPACE, on, path)


def _save(key, on, path):
    path = Path(path or config_path())
    values = _load(path)
    values[key] = bool(on)
    try:
        path.parent.mkdir(parents=True, exist_ok=True)
        temporary = path.with_name(path.name + ".tmp")
        with open(temporary, "w", encoding="utf-8") as file:
            json.dump(values, file, ensure_ascii=False, indent=2, sort_keys=True)
            file.write("\n")
        os.replace(temporary, path)
    except OSError:
        return False
    return True


def effective_nepali_digits(saved, default):
    """The saved choice, or the mode's default until there is one. Callers and the engine
    still allow Nepali digits only in All Nepali."""
    return bool(default) if saved is None else saved
