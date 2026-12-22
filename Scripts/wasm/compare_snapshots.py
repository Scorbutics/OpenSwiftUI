#!/usr/bin/env python3
"""Compares two _HeadlessSnapshot JSON files (a native and a wasm run of HeadlessWasmExample).

Usage: compare_snapshots.py <native.json> <wasm.json>

Prints whether they are identical; else every difference, with the largest numeric difference and
whether each numeric difference is what rounding to a 32-bit float explains (wasm32's CGFloat is
Float). Exits 0 when identical, 1 when only float rounding differs, 2 otherwise.
"""
import json
import struct
import sys


def as_float32(value):
    return struct.unpack("f", struct.pack("f", value))[0]


def walk(a, b, path, out):
    if isinstance(a, dict) and isinstance(b, dict):
        for key in sorted(set(a) | set(b)):
            if key not in a or key not in b:
                out.append((path + "." + key, a.get(key, "<absent>"), b.get(key, "<absent>"), "structure"))
            else:
                walk(a[key], b[key], path + "." + key, out)
    elif isinstance(a, list) and isinstance(b, list):
        if len(a) != len(b):
            out.append((path, "%d elements" % len(a), "%d elements" % len(b), "structure"))
        for index, (x, y) in enumerate(zip(a, b)):
            walk(x, y, "%s[%d]" % (path, index), out)
    elif isinstance(a, (int, float)) and isinstance(b, (int, float)) and not isinstance(a, bool):
        if a != b:
            # Explained by Float geometry when the native value rounded to 32 bits is the wasm one,
            # or the two are within a few 32-bit ulps of each other.
            rounded = as_float32(float(a))
            tolerance = max(abs(a), 1.0) * 2 ** -21
            kind = "float32" if rounded == b or abs(a - b) <= tolerance else "value"
            out.append((path, a, b, kind))
    elif a != b:
        out.append((path, a, b, "value"))


def main():
    native = json.load(open(sys.argv[1]))
    wasm = json.load(open(sys.argv[2]))
    differences = []
    walk(native, wasm, "$", differences)
    if not differences:
        print("identical: %d items" % len(native.get("items", [])))
        return 0
    numeric = [abs(a - b) for _, a, b, kind in differences if isinstance(a, (int, float)) and isinstance(b, (int, float))]
    print("%d differences in %d items; largest numeric difference %g" % (
        len(differences), len(native.get("items", [])), max(numeric) if numeric else 0))
    for path, a, b, kind in differences:
        print("  %-8s %s: native %r, wasm %r" % (kind, path, a, b))
    return 1 if all(kind == "float32" for *_, kind in differences) else 2


if __name__ == "__main__":
    sys.exit(main())
