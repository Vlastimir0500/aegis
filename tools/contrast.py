"""Checks WCAG 2.2 contrast for every color pairing the app uses.

Text needs 4.5:1 (AA); rings, outlines, and marks need 3:1.
Usage: python tools/contrast.py   (exit status 1 if any pairing fails)
"""
import json
import pathlib
import sys

ASSETS = pathlib.Path(__file__).resolve().parent.parent / "AEGIS/Assets.xcassets"
MODES = ("light", "dark", "light high contrast", "dark high contrast")


def load(name):
    out = []
    for c in json.loads((ASSETS / f"{name}.colorset/Contents.json").read_text())["colors"]:
        k = c["color"]["components"]
        if float(k["alpha"]) != 1 or c["color"]["color-space"] != "srgb":
            raise ValueError(f"Expected an opaque sRGB color for {name}")
        out.append([int(k[x], 16) / 255 for x in ("red", "green", "blue")])
    if len(out) != len(MODES):
        raise ValueError(f"Missing appearance for {name}")
    return out


def luminance(rgb):
    linear = [v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4 for v in rgb]
    return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]


def ratio(a, b):
    x, y = sorted((luminance(a), luminance(b)), reverse=True)
    return (x + 0.05) / (y + 0.05)


PAIRS = [
    ("Ink", "Paper", 4.5), ("Ink", "Card", 4.5), ("QuietInk", "Paper", 4.5), ("QuietInk", "Card", 4.5),
    ("AccentColor", "Card", 4.5), ("AccentColor", "Paper", 4.5), ("Paper", "AccentColor", 4.5),
    ("Paper", "Brand0", 4.5), ("Paper", "Brand1", 4.5), ("Paper", "Brand2", 4.5),
    ("Brand0", "Paper", 3), ("Brand1", "Paper", 3), ("Brand2", "Paper", 3),
    ("Line", "Card", 3), ("Line", "Paper", 3),
    ("Ink", "AccentSoft", 4.5), ("Ink", "CautionSoft", 4.5), ("Ink", "AlertSoft", 4.5),
    ("QuietInk", "AccentSoft", 4.5), ("QuietInk", "CautionSoft", 4.5), ("QuietInk", "AlertSoft", 4.5),
    ("AccentColor", "AccentSoft", 4.5), ("Caution", "CautionSoft", 4.5), ("Alert", "AlertSoft", 4.5),
    ("Caution", "Card", 4.5), ("Caution", "Paper", 4.5), ("Alert", "Card", 4.5), ("Alert", "Paper", 4.5),
    ("Paper", "Caution", 4.5), ("Paper", "Alert", 4.5),
    ("Line", "AccentSoft", 3), ("Caution", "Paper", 3), ("Alert", "Paper", 3),
]

failed = 0
for fg, bg, need in PAIRS:
    values = [ratio(a, b) for a, b in zip(load(fg), load(bg))]
    ok = min(values) >= need
    failed += not ok
    if fg == "Ink" and bg in ("Paper", "Card", "AccentSoft", "AlertSoft") and round(min(values), 2) < 12.26:
        print(f"FAIL mobile reading contrast on {bg}")
        failed += 1
    print(f"{'ok  ' if ok else 'FAIL'} {fg:12} on {bg:12} need {need}: " + "  ".join(f"{m} {v:.2f}" for m, v in zip(MODES, values)))
sys.exit(bool(failed))
