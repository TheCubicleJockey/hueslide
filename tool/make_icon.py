#!/usr/bin/env python3
"""Draws the Hue Slide launcher icon and writes every size Android and
F-Droid need. Run from the repo root: python3 tool/make_icon.py"""
from PIL import Image, ImageDraw
import os

BG = (0x1B, 0x1C, 0x2A)
FRAME = (0x3D, 0x40, 0x5B)
FLOOR = (0x2B, 0x2D, 0x42)
RED, BLUE, YELLOW, GREEN = (0xE5, 0x39, 0x35), (0x1E, 0x88, 0xE5), (0xFD, 0xD8, 0x35), (0x43, 0xA0, 0x47)
S = 1024  # design canvas; artwork stays inside the adaptive-icon safe zone


def shade(c, f):
    return tuple(max(0, min(255, int(v * f))) for v in c)


def block(d, box, color, r):
    x0, y0, x1, y1 = box
    lift = (y1 - y0) * 0.08 if (y1 - y0) < (x1 - x0) else (x1 - x0) * 0.08
    d.rounded_rectangle((x0, y0 + lift, x1, y1 + lift), r, fill=shade(color, 0.72))
    d.rounded_rectangle(box, r, fill=color)


def art(size, bg=True, lo=0.2, hi=0.8):
    """Board drawn so its frame spans [lo, hi] of the canvas."""
    img = Image.new("RGBA", (S, S), BG + (255,) if bg else (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    a, b = lo * S, hi * S
    L = b - a
    pad = L * 0.07                     # frame thickness
    g = L * 0.025                      # gap between cells
    c = (L - 2 * pad - 4 * g) / 3      # 3x3 grid
    r = c * 0.2
    d.rounded_rectangle((a, a, b, b), L * 0.1, fill=FRAME)
    d.rounded_rectangle((a + pad, a + pad, b - pad, b - pad), L * 0.05, fill=FLOOR)

    def cell(cx, cy, w=1, h=1):
        x0 = a + pad + g + cx * (c + g)
        y0 = a + pad + g + cy * (c + g)
        return (x0, y0, x0 + w * c + (w - 1) * g, y0 + h * c + (h - 1) * g)

    t = pad * 0.45  # gate bar thickness, centred in the frame edge
    def gate_right(cy):
        x0, y0, x1, y1 = cell(2, cy)
        d.rounded_rectangle((b - pad / 2 - t / 2, y0, b - pad / 2 + t / 2, y1), t / 2, fill=YELLOW)
    def gate_bottom(cx, w):
        x0, y0, x1, y1 = cell(cx, 2, w)
        d.rounded_rectangle((x0, b - pad / 2 - t / 2, x1, b - pad / 2 + t / 2), t / 2, fill=BLUE)

    gate_right(0)
    gate_bottom(0, 2)
    block(d, cell(0, 0, 1, 2), RED, r)
    block(d, cell(1, 0), GREEN, r)
    block(d, cell(0, 2, 2, 1), BLUE, r)
    block(d, cell(2, 1, 1, 2), RED, r)
    # The yellow block is halfway out through its gate.
    x0, y0, x1, y1 = cell(2, 0)
    block(d, (x0 + c * 0.55, y0, x1 + c * 0.55, y1), YELLOW, r)
    return img.resize((size, size), Image.LANCZOS)


def rounded(img, radius_frac=0.22):
    m = Image.new("L", img.size, 0)
    ImageDraw.Draw(m).rounded_rectangle((0, 0) + img.size, int(img.size[0] * radius_frac), fill=255)
    out = Image.new("RGBA", img.size, (0, 0, 0, 0))
    out.paste(img, (0, 0), m)
    return out


res = "android/app/src/main/res"
for name, legacy, fg in [("mdpi", 48, 108), ("hdpi", 72, 162), ("xhdpi", 96, 216),
                         ("xxhdpi", 144, 324), ("xxxhdpi", 192, 432)]:
    rounded(art(legacy, lo=0.13, hi=0.82)).save(f"{res}/mipmap-{name}/ic_launcher.png")
    art(fg, bg=False, lo=0.25, hi=0.75).save(f"{res}/mipmap-{name}/ic_launcher_foreground.png")
os.makedirs(f"{res}/mipmap-anydpi-v26", exist_ok=True)
with open(f"{res}/mipmap-anydpi-v26/ic_launcher.xml", "w") as f:
    f.write('<?xml version="1.0" encoding="utf-8"?>\n'
            '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
            '    <background android:drawable="@color/ic_launcher_background"/>\n'
            '    <foreground android:drawable="@mipmap/ic_launcher_foreground"/>\n'
            '    <monochrome android:drawable="@mipmap/ic_launcher_foreground"/>\n'
            '</adaptive-icon>\n')
with open(f"{res}/values/ic_launcher_background.xml", "w") as f:
    f.write('<?xml version="1.0" encoding="utf-8"?>\n<resources>\n'
            '    <color name="ic_launcher_background">#1B1C2A</color>\n</resources>\n')
meta = "fastlane/metadata/android/en-US/images"
os.makedirs(meta, exist_ok=True)
art(512, lo=0.13, hi=0.82).save(f"{meta}/icon.png")
