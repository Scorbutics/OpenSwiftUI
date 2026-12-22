#!/usr/bin/env python3
"""Tests for compare_snapshots.py: python3 Scripts/wasm/test_compare_snapshots.py"""
import copy
import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from compare_snapshots import classify, compare  # noqa: E402

BASE = {"width": 402, "height": 100, "scale": 3, "items": [
    {"kind": "fill", "identity": 1, "opacity": 1, "frame": [0, 0, 10, 10], "path": "M0 0 L10 0 C1 2 3 4 5 6 Z"},
]}


def changed(edit):
    snapshot = copy.deepcopy(BASE)
    edit(snapshot["items"][0])
    return compare(BASE, snapshot)


class ClassifyTests(unittest.TestCase):
    def test_float_precision(self):
        self.assertEqual(classify(72.66666666666666, 72.66667, 3), "float precision")
        self.assertEqual(classify(0.138265, 0.1382752, 3), "float precision")

    def test_half_pixel_tie_rounded_to_neighbouring_pixels(self):
        # Centred at 93.5 px: Double rounded up to 94 px, Float down to 93 px.
        self.assertEqual(classify(31.333333333333332, 31.0, 3), "half-pixel tie")

    def test_half_pixel_tie_before_rounding(self):
        self.assertEqual(classify(31.1666667, 31.0, 3), "half-pixel tie")

    def test_larger_differences_fail(self):
        self.assertEqual(classify(10.0, 10.5, 3), "difference")
        self.assertEqual(classify(5.0, 5.0002, 3), "difference")
        # One pixel apart but neither on the grid nor a half pixel.
        self.assertEqual(classify(10.1, 10.4, 3), "difference")


class CompareTests(unittest.TestCase):
    def test_equal(self):
        self.assertEqual(compare(BASE, copy.deepcopy(BASE)), [])

    def test_paths_are_compared_point_by_point(self):
        found = changed(lambda item: item.update(path="M0 0 L10.000049999 0 C1 2 3 4 5 6 Z"))
        self.assertEqual([kind for *_, kind in found], ["float precision"])
        found = changed(lambda item: item.update(path="M0 0 L10 0 Z"))
        self.assertEqual(found[0][3], "difference")
        found = changed(lambda item: item.update(path="M0 0 Q10 0 C1 2 3 4 5 6 Z"))
        self.assertEqual(found[0][3], "difference")

    def test_identities_and_colours_are_exact(self):
        self.assertEqual(changed(lambda item: item.update(identity=2))[0][3], "difference")
        self.assertEqual(changed(lambda item: item.update(opacity=0.99999))[0][3], "difference")

    def test_structure(self):
        self.assertEqual(changed(lambda item: item.update(kind="text"))[0][3], "difference")
        self.assertEqual(changed(lambda item: item.pop("path"))[0][3], "difference")


if __name__ == "__main__":
    unittest.main()
