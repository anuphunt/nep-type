"""Bind the setup helper to the exact keyboard, engine and dictionary pack it can install.

Arguments: the 64-bit keyboard and engine, the header to write, then the dictionary pack
and, when the installer carries it, the 32-bit keyboard and engine. A missing optional
file binds an empty hash: that payload has no such file."""
import hashlib
import pathlib
import sys

def digest(path):
    value = hashlib.sha256()
    with open(path, 'rb') as file:
        for block in iter(lambda: file.read(1 << 20), b''):
            value.update(block)
    return value.hexdigest()

tsf, engine, destination = map(pathlib.Path, sys.argv[1:4])
optional = [pathlib.Path(arg) if arg else None for arg in (sys.argv[4:7] + [''] * 3)[:3]]
pack, tsf32, engine32 = (digest(path) if path else '' for path in optional)
if bool(tsf32) != bool(engine32):
    sys.exit('The 32-bit keyboard and its engine go together')
destination.parent.mkdir(parents=True, exist_ok=True)
destination.write_text(
    '#pragma once\nnamespace neptype::setup {\n'
    f'inline constexpr wchar_t expected_tsf[] = L"{digest(tsf)}";\n'
    f'inline constexpr wchar_t expected_engine[] = L"{digest(engine)}";\n'
    f'inline constexpr wchar_t expected_pack[] = L"{pack}";\n'
    f'inline constexpr wchar_t expected_tsf32[] = L"{tsf32}";\n'
    f'inline constexpr wchar_t expected_engine32[] = L"{engine32}";\n'
    '}\n', encoding='utf-8')
