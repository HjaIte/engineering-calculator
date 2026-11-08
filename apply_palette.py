#!/usr/bin/env python3
"""Swaps the fixed dark-theme colours in lib/*.dart for theme-aware Pal.* ones.

Run from the project root:   python3 apply_palette.py
- Code inside CustomPainter classes is left alone: graphs, Bode plots and the
  z-plane stay dark in light mode on purpose.
- Adds `import 'app_theme.dart';` to every file it changes.
Undo with:  git checkout lib
"""
import pathlib
import re

NAMES = {
    "1A1A1F": "Pal.panel",
    "16161A": "Pal.card",
    "1F1F25": "Pal.cell",
    "25252A": "Pal.keyAlt",
    "2B1A08": "Pal.arcBg",
    "FFB74D": "Pal.sciFg",
}
COLOR = re.compile(
    r"(?:const\s+)?Color\(0xFF(" + "|".join(NAMES) + r")\)")
BORDER = re.compile(
    r"const\s+BorderSide\(\s*color:\s*Color\(0xFF8A5200\),\s*width:\s*1\s*\)")


def block_ranges(lines):
    """(first, last) line index of every top-level declaration."""
    ranges, start, depth = [], None, 0
    for i, line in enumerate(lines):
        code = re.sub(r"//.*", "", line)
        if start is None:
            if not code.strip():
                continue
            start = i
        depth += code.count("{") - code.count("}")
        if depth == 0 and code.rstrip().endswith((";", "}")):
            ranges.append((start, i))
            start = None
    if start is not None:
        ranges.append((start, len(lines) - 1))
    return ranges


def main():
    total = 0
    for path in sorted(pathlib.Path("lib").glob("*.dart")):
        if path.name == "app_theme.dart":
            continue
        lines = path.read_text(encoding="utf-8").splitlines(keepends=True)
        skip = set()
        for s, e in block_ranges(lines):
            if any("CustomPainter" in l for l in lines[s:e + 1]):
                skip.update(range(s, e + 1))
        changed = 0
        for i, line in enumerate(lines):
            if i in skip:
                continue
            new = BORDER.sub("BorderSide(color: Pal.arcBorder, width: 1)", line)
            new = COLOR.sub(lambda m: NAMES[m.group(1)], new)
            if new != line:
                lines[i] = new
                changed += 1
        if not changed:
            continue
        text = "".join(lines)
        if "import 'app_theme.dart';" not in text:
            ls = text.splitlines(keepends=True)
            last = max((i for i, l in enumerate(ls) if l.startswith("import ")),
                       default=-1)
            ls.insert(last + 1, "import 'app_theme.dart';\n")
            text = "".join(ls)
        path.write_text(text, encoding="utf-8")
        print(f"  {path}: {changed} lines")
        total += changed
    print(f"Done, {total} lines changed. Now run: flutter analyze")


main()
