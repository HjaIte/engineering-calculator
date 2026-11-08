#!/usr/bin/env python3
"""Splits lib/calculator.dart into part files under lib/src/.

Run from the project root:   python3 split_calculator.py
Nothing is renamed: the parts share one library, so private names (_Parser,
_siAt, ...) keep working exactly as before.
"""
import pathlib
import re
import sys

SRC = pathlib.Path("lib/calculator.dart")
OUT = pathlib.Path("lib/src")

FILES = {
    "parser": ["_Parser", "_siExp", "_siAt"],
    "rational": ["Rational", "_NotExact", "_RationalParser"],
    "complex": ["Complex", "_ComplexParser"],
    "plot": ["PointKind", "PlotPoint", "FunctionPlot", "ComplexPlot",
             "DomainJob", "DomainResult", "renderDomainColoring", "_putHsv"],
    "response": ["ResponsePoint", "FrequencyResponse"],
}
WHERE = {n: f for f, names in FILES.items() for n in names}


def code_part(line):
    return re.sub(r"//.*", "", line)


def chunks(lines):
    """Top-level declarations, each with the comments right above it."""
    out, cur, depth, started = [], [], 0, False
    for line in lines:
        code = code_part(line)
        if not started and not line.strip():
            continue
        cur.append(line)
        if not code.strip():
            continue  # comment line before the declaration
        started = True
        depth += code.count("{") - code.count("}")
        if depth == 0 and code.rstrip().endswith((";", "}")):
            out.append("".join(cur))
            cur, started = [], False
    if "".join(cur).strip():
        out.append("".join(cur))
    return out


def declared_name(block):
    for line in block.splitlines():
        if not line.strip() or line.lstrip().startswith("//"):
            continue
        m = re.match(r"(?:abstract\s+)?(?:class|enum|mixin|extension)\s+(\w+)", line)
        if m:
            return m.group(1)
        m = re.match(r"(?:const|final|var)\s+(?:[\w<>?, ]+\s+)?(\w+)\s*=", line)
        if m:
            return m.group(1)
        m = re.match(r"[\w<>?, ]+?\s+(\w+)\s*\(", line)
        if m:
            return m.group(1)
        return None
    return None


def main():
    text = SRC.read_text(encoding="utf-8")
    if "part 'src/" in text:
        sys.exit("calculator.dart is already split.")
    header, keep = [], []
    moved = {f: [] for f in FILES}
    for b in chunks(text.splitlines(keepends=True)):
        first = next((l for l in b.splitlines()
                      if l.strip() and not l.lstrip().startswith("//")), "")
        if first.startswith(("import ", "export ")):
            header.append(b.strip() + "\n")
            continue
        name = declared_name(b)
        target = WHERE.get(name)
        (moved[target] if target else keep).append(b)
        if not target:
            print("  stays in calculator.dart:", name)

    OUT.mkdir(parents=True, exist_ok=True)
    for f, blocks in moved.items():
        if not blocks:
            continue
        body = "\n".join(b.rstrip("\n") + "\n" for b in blocks)
        (OUT / f"{f}.dart").write_text(
            "part of '../calculator.dart';\n\n" + body, encoding="utf-8")
        print(f"  lib/src/{f}.dart: {len(blocks)} declarations")

    parts = "".join(f"part 'src/{f}.dart';\n" for f, b in moved.items() if b)
    new = "".join(header) + "\n" + parts + "\n" + \
        "\n".join(b.rstrip("\n") + "\n" for b in keep)
    SRC.write_text(new, encoding="utf-8")
    print("Done. Now run: flutter analyze && flutter test")


main()
