#!/usr/bin/env python3
"""mkwall.py - make the wallpapers (1.png, 2.png) of the themes from their
colors: layers of waves, drawn at twice the size and scaled down.  Needs
Pillow.  themes/hyprminix has its own pictures.  Run by hand after changing
a palette; the pictures are in the repository.

  python3 desktop/themes/mkwall.py [theme...]"""
import math
import os
import random
import sys

from PIL import Image, ImageDraw

W, H, S = 1920, 1200, 2
HERE = os.path.dirname(os.path.abspath(__file__))


def colors(theme):
    c = {}
    for line in open(os.path.join(HERE, theme, "colors")):
        if line.strip() and not line.startswith("#"):
            k, v = line.split()
            c[k] = tuple(int(v[i:i + 2], 16) for i in (1, 3, 5)) if v[0] == "#" else v
    return c


def mix(a, b, t):
    return tuple(round(x + (y - x) * t) for x, y in zip(a, b))


def draw(c, n, seed):
    rnd = random.Random(seed)
    light = c["mode"] == "light"
    top, low = c["background"], c["lighter_background" if light else "dark_background"]
    img = Image.new("RGB", (W * S, H * S))
    d = ImageDraw.Draw(img)
    for y in range(H * S):
        d.line([(0, y), (W * S, y)], mix(top, low, y / (H * S)))
    hues = [c["accent"], c["magenta" if n == 1 else "cyan"]]
    if n == 2:                  # a disc behind the waves
        r, x, y = 210 * S, 1330 * S, 470 * S
        d.ellipse([x - r, y - r, x + r, y + r], mix(top, c["orange"], .45))
    layers = 6
    for i in range(layers):
        t = (i + 1) / layers
        hue = mix(hues[0], hues[1], i / (layers - 1))
        # Faint at the back, strongest in the middle, dark at the front.
        col = mix(low, hue, (.10 + .34 * math.sin(math.pi * t * .8)) * (.8 if light else 1))
        base = H * (.46 + .50 * i / layers)
        waves = [(rnd.uniform(40, 90) / k, rnd.uniform(.55, 1.1) * k, rnd.uniform(0, 7))
                 for k in (1, 2, 3)]
        pts = [(x * S, S * (base + sum(a * math.sin(f * 2 * math.pi * x / W + p)
                                       for a, f, p in waves)))
               for x in range(0, W + 4, 4)]
        d.polygon(pts + [(W * S, H * S), (0, H * S)], col)
    return img.resize((W, H), Image.LANCZOS)


def main():
    for t in sys.argv[1:] or sorted(os.listdir(HERE)):
        if t == "hyprminix" or not os.path.isdir(os.path.join(HERE, t)):
            continue
        c = colors(t)
        for n in 1, 2:
            f = os.path.join(HERE, t, f"{n}.png")
            draw(c, n, f"{n}waves{n}").quantize(192, dither=Image.Dither.NONE).save(f, optimize=True)
            print(t, n, os.path.getsize(f) // 1024, "KB")


if __name__ == "__main__":
    main()
