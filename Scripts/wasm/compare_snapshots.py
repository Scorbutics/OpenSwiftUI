#!/usr/bin/env python3
"""Compares a native and a wasm32 _HeadlessSnapshot (JSON from HeadlessWasmExample) within 1 device pixel.

Usage: compare_snapshots.py <native.json> <wasm.json>

wasm32's CGFloat is Float, so its geometry is not the native Double's (Docs/Wasm.md). Every number
is compared, and every path string point by point; a difference is tolerated only as

- float precision: the two numbers are within 1e-4 pt;
- half-pixel tie: the value lands on a half pixel at the snapshot's scale and the two round to
  neighbouring pixels. Either the native value at scale is within 1e-3 px of n + 0.5 and the two
  round to neighbouring pixels, or (when the value is already pixel-rounded) both are on the pixel
  grid within 1e-3 px, one pixel apart, so the value before rounding was the half pixel between them.

Anything else (structure, text, kinds, identities, a larger numeric difference) is a difference.
Exits 0 when only tolerated differences occur, 1 otherwise, 2 on bad input.
"""
import json
import math
import re
import sys

FLOAT_PRECISION = 1e-4  # pt
GRID_EPSILON = 1e-3  # px

# Fields compared exactly even when numeric: not geometry.
EXACT_KEYS = {"identity", "opacity", "red", "green", "blue", "alpha"}

PATH_TOKEN = re.compile(r"[MLQCZmlqcz]|[-+]?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?")


def classify(native, wasm, scale):
    """None when equal, else 'float precision', 'half-pixel tie' or 'difference'."""
    if native == wasm:
        return None
    if abs(native - wasm) <= FLOAT_PRECISION:
        return "float precision"
    a, b = native * scale, wasm * scale
    if abs(a - b) <= 1 + GRID_EPSILON:
        # The native value before rounding sits on a half pixel.
        if abs(a - math.floor(a) - 0.5) <= GRID_EPSILON and abs(round(a) - round(b)) == 1:
            return "half-pixel tie"
        # Both already rounded to the grid, one pixel apart: the unrounded value was the half pixel.
        on_grid = abs(a - round(a)) <= GRID_EPSILON and abs(b - round(b)) <= GRID_EPSILON
        if on_grid and abs(round(a) - round(b)) == 1:
            return "half-pixel tie"
    return "difference"


def path_tokens(path):
    tokens = PATH_TOKEN.findall(path)
    if "".join(tokens).replace(" ", "") != re.sub(r"[\s,]", "", path):
        raise ValueError("unparsed path data: %r" % path[:80])
    return tokens


def compare_paths(native, wasm, where, scale, out):
    try:
        a, b = path_tokens(native), path_tokens(wasm)
    except ValueError as error:
        out.append((where, native, wasm, "difference (%s)" % error))
        return
    if len(a) != len(b):
        out.append((where, "%d tokens" % len(a), "%d tokens" % len(b), "difference"))
        return
    for index, (x, y) in enumerate(zip(a, b)):
        if x.isalpha() or y.isalpha():
            if x != y:
                out.append(("%s token %d" % (where, index), x, y, "difference"))
            continue
        kind = classify(float(x), float(y), scale)
        if kind:
            out.append(("%s token %d" % (where, index), float(x), float(y), kind))


def walk(a, b, where, key, scale, out):
    if isinstance(a, dict) and isinstance(b, dict):
        for name in sorted(set(a) | set(b)):
            if name not in a or name not in b:
                out.append((where + "." + name, a.get(name, "<absent>"), b.get(name, "<absent>"), "difference"))
            else:
                walk(a[name], b[name], where + "." + name, name, scale, out)
    elif isinstance(a, list) and isinstance(b, list):
        if len(a) != len(b):
            out.append((where, "%d elements" % len(a), "%d elements" % len(b), "difference"))
        for index, (x, y) in enumerate(zip(a, b)):
            walk(x, y, "%s[%d]" % (where, index), key, scale, out)
    elif isinstance(a, bool) or isinstance(b, bool):
        if a != b:
            out.append((where, a, b, "difference"))
    elif isinstance(a, (int, float)) and isinstance(b, (int, float)):
        if key in EXACT_KEYS:
            if a != b:
                out.append((where, a, b, "difference"))
        else:
            kind = classify(a, b, scale)
            if kind:
                out.append((where, a, b, kind))
    elif isinstance(a, str) and isinstance(b, str) and key == "path":
        compare_paths(a, b, where, scale, out)
    elif a != b:
        out.append((where, a, b, "difference"))


def compare(native, wasm):
    out = []
    scale = native.get("scale", 1) or 1
    walk(native, wasm, "$", None, scale, out)
    return out


def main(argv):
    if len(argv) != 3:
        print(__doc__.strip().splitlines()[2], file=sys.stderr)
        return 2
    try:
        native = json.load(open(argv[1]))
        wasm = json.load(open(argv[2]))
    except (OSError, ValueError) as error:
        print("cannot read the snapshots: %s" % error, file=sys.stderr)
        return 2
    found = compare(native, wasm)
    counts = {}
    for *_, kind in found:
        counts[kind.split(" (")[0]] = counts.get(kind.split(" (")[0], 0) + 1
    items = len(native.get("items", []))
    failing = [entry for entry in found if entry[3].startswith("difference")]
    if not found:
        print("identical: %d items" % items)
    else:
        summary = ", ".join("%d %s" % (count, kind) for kind, count in sorted(counts.items()))
        verdict = "within 1 device pixel" if not failing else "DIFFERENT"
        print("%s: %d items; %s" % (verdict, items, summary))
        for where, a, b, kind in found:
            print("  %-16s %s: native %r, wasm %r" % (kind, where, a, b))
    return 1 if failing else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
