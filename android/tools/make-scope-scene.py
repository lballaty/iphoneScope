#!/usr/bin/env python3
# File: android/tools/make-scope-scene.py
# Description: Draws an outdoor "view through a spotting scope" test picture for the Android emulator's camera:
#              a small bird on a branch in daylight, soft distant trees and sky, seen through a round eyepiece with
#              a dark ring around it (what justScope sees before zooming in). Fine feather and bark texture gives
#              focus something to bite on. Deterministic (fixed random seed) so test runs are comparable.
#              Used as the emulator's "wall poster" by emulator-scope-test.sh. Needs Pillow only.
#              Usage: make-scope-scene.py <out.png> [--size 2048] [--field 0.62]
#                     --field is the eyepiece circle's diameter as a fraction of the picture.
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
# Created: 2026-12-24

import argparse
import math
import random

from PIL import Image, ImageDraw, ImageFilter


def lerp(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))


def outdoor_scene(size, rng):
    img = Image.new("RGB", (size, size))
    d = ImageDraw.Draw(img)
    # Hazy daylight sky, lighter near the horizon.
    for y in range(size):
        d.line([(0, y), (size, y)], fill=lerp((120, 160, 205), (210, 220, 228), y / size))
    # Distant tree line and meadow, heavily out of focus (the subject is far away, the background further).
    bg = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    b = ImageDraw.Draw(bg)
    for _ in range(260):
        x = rng.uniform(-0.1, 1.1) * size
        y = rng.uniform(0.45, 0.8) * size
        r = rng.uniform(0.03, 0.09) * size
        g = rng.randint(70, 120)
        b.ellipse([x - r, y - r, x + r, y + r], fill=(g // 2, g, g // 3, 255))
    b.rectangle([0, int(size * 0.72), size, size], fill=(96, 120, 60, 255))
    bg = bg.filter(ImageFilter.GaussianBlur(size * 0.012))
    img.paste(bg, (0, 0), bg)
    d = ImageDraw.Draw(img)
    # Branch across the picture, with bark texture.
    y0 = size * 0.62
    pts = [(x, y0 + math.sin(x / size * 5) * size * 0.02 + (x / size) * size * 0.05) for x in range(0, size + 1, 8)]
    d.line(pts, fill=(78, 58, 40), width=int(size * 0.035))
    for _ in range(1600):
        x = rng.uniform(0, size)
        y = y0 + math.sin(x / size * 5) * size * 0.02 + (x / size) * size * 0.05 + rng.uniform(-1, 1) * size * 0.014
        d.line([(x, y), (x + rng.uniform(4, 14), y + rng.uniform(-1, 1))], fill=(rng.randint(40, 110),) * 2 + (30,), width=2)
    # Bird (robin-like) perched on the branch, centre of the picture.
    cx, cy, s = size * 0.5, size * 0.52, size * 0.11
    d.ellipse([cx - s * 1.1, cy - s * 0.75, cx + s * 1.0, cy + s * 0.85], fill=(105, 82, 60))        # body
    d.ellipse([cx - s * 0.7, cy - s * 0.25, cx + s * 0.55, cy + s * 0.8], fill=(214, 110, 50))       # breast
    d.ellipse([cx + s * 0.35, cy - s * 1.25, cx + s * 1.15, cy - s * 0.45], fill=(100, 78, 58))      # head
    d.polygon([(cx + s * 1.1, cy - s * 0.9), (cx + s * 1.45, cy - s * 0.8), (cx + s * 1.1, cy - s * 0.72)], fill=(40, 34, 28))  # beak
    d.ellipse([cx + s * 0.82, cy - s * 1.02, cx + s * 0.95, cy - s * 0.89], fill=(10, 10, 10))      # eye
    d.ellipse([cx + s * 0.86, cy - s * 1.0, cx + s * 0.89, cy - s * 0.97], fill=(240, 240, 240))    # catch-light
    d.polygon([(cx - s * 1.0, cy - s * 0.1), (cx - s * 1.9, cy + s * 0.5), (cx - s * 0.9, cy + s * 0.45)], fill=(80, 62, 46))  # tail
    for _ in range(2500):  # feather texture: short strokes, fine detail for judging focus
        a = rng.uniform(0, 2 * math.pi)
        rr = math.sqrt(rng.uniform(0, 1))
        x = cx - s * 0.05 + math.cos(a) * rr * s * 0.95
        y = cy + s * 0.05 + math.sin(a) * rr * s * 0.7
        base = img.getpixel((int(x), int(y)))
        shade = rng.uniform(0.75, 1.2)
        col = tuple(max(0, min(255, int(c * shade))) for c in base)
        d.line([(x, y), (x - rng.uniform(3, 8), y + rng.uniform(1, 5))], fill=col, width=1)
    d.line([(cx - s * 0.1, cy + s * 0.8), (cx - s * 0.15, y0 + s * 0.05)], fill=(60, 50, 40), width=4)  # legs
    d.line([(cx + s * 0.2, cy + s * 0.8), (cx + s * 0.22, y0 + s * 0.05)], fill=(60, 50, 40), width=4)
    # Slight softness and haze: through a scope at distance nothing is razor sharp.
    return img.filter(ImageFilter.GaussianBlur(1.2))


def eyepiece(img, field):
    size = img.width
    r = size * field / 2
    c = size / 2
    mask = Image.new("L", (size, size), 0)
    ImageDraw.Draw(mask).ellipse([c - r, c - r, c + r, c + r], fill=255)
    mask = mask.filter(ImageFilter.GaussianBlur(size * 0.012))  # soft edge of the eyepiece field stop
    # Darkening towards the edge of the field (vignetting).
    vign = Image.new("L", (size, size), 0)
    v = ImageDraw.Draw(vign)
    for i in range(40):
        rr = r * (1 - i / 40)
        v.ellipse([c - rr, c - rr, c + rr, c + rr], fill=int(150 + 105 * (i / 40) ** 0.5))
    vign = vign.filter(ImageFilter.GaussianBlur(size * 0.02))
    lit = Image.composite(img, Image.new("RGB", img.size, (0, 0, 0)), vign)
    out = Image.new("RGB", img.size, (6, 6, 8))
    out.paste(lit, (0, 0), mask)
    return out


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("out")
    p.add_argument("--size", type=int, default=2048)
    p.add_argument("--field", type=float, default=0.62)
    a = p.parse_args()
    img = eyepiece(outdoor_scene(a.size, random.Random(20261224)), a.field)
    img.save(a.out)
    print(a.out)


if __name__ == "__main__":
    main()
