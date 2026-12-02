#!/usr/bin/env python3
"""Generate lightweight <=128px VFX sprite textures for T-21 (Compatibility WebGL 2)."""
import math
import os
from PIL import Image, ImageDraw

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
VFX_TEX_DIR = os.path.join(os.path.dirname(SCRIPT_DIR), "vfx", "tex")
os.makedirs(VFX_TEX_DIR, exist_ok=True)


def make_glow():
    """64x64 soft radial glow for additive billboards."""
    s = 64
    img = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    px = img.load()
    c = (s - 1) / 2.0
    for y in range(s):
        for x in range(s):
            d = math.hypot(x - c, y - c) / c
            if d < 1.0:
                a = int(255 * ((1.0 - d) ** 2.2))
                px[x, y] = (255, 255, 255, a)
    p = os.path.join(VFX_TEX_DIR, "spr_glow.png")
    img.save(p, "PNG", optimize=True)
    print("Saved", p, os.path.getsize(p))


def make_flame():
    """128x128 stylized warm golden-orange fire puff."""
    s = 128
    img = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    px = img.load()
    c = (s - 1) / 2.0
    for y in range(s):
        for x in range(s):
            dx = (x - c) / c
            dy = (y - c) / c
            ang = math.atan2(dy, dx)
            # Subtle 5-lobe stylized flame petal shape
            wobble = 0.86 + 0.14 * math.sin(ang * 5.0 + 0.6)
            d = math.hypot(dx, dy) / wobble
            if d < 1.0:
                t = 1.0 - d
                # White-gold core -> yellow -> orange outer
                if t > 0.62:
                    r, g, b = 255, 248, 214
                elif t > 0.30:
                    k = (t - 0.30) / 0.32
                    r, g, b = 255, int(190 + 58 * k), int(40 + 174 * k)
                else:
                    k = t / 0.30
                    r, g, b = 255, int(105 + 85 * k), int(10 + 30 * k)
                a = int(255 * min(1.0, t * 2.1))
                px[x, y] = (r, g, b, a)
    p = os.path.join(VFX_TEX_DIR, "spr_flame.png")
    img.save(p, "PNG", optimize=True)
    print("Saved", p, os.path.getsize(p))


def make_ring():
    """128x128 crisp glowing ring for power-up spawn & server drop."""
    s = 128
    img = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    px = img.load()
    c = (s - 1) / 2.0
    for y in range(s):
        for x in range(s):
            d = math.hypot(x - c, y - c) / c
            band = abs(d - 0.76)
            if band < 0.18:
                t = 1.0 - (band / 0.18)
                a = int(255 * (t ** 1.6))
                px[x, y] = (255, 255, 255, a)
    p = os.path.join(VFX_TEX_DIR, "spr_ring.png")
    img.save(p, "PNG", optimize=True)
    print("Saved", p, os.path.getsize(p))


def make_bug_pixel():
    """64x64 crisp pixel-art beetle sprite (bright green/cyan for crate break)."""
    grid = [
        "..X....X..",
        "...X..X...",
        "..XXXXXX..",
        ".X.XXXX.X.",
        "XXXXXXXXXX",
        ".XXXXXXXX.",
        "X.XXXXXX.X",
        "..XXXXXX..",
        ".X..XX..X.",
        "X........X",
    ]
    s = 64
    img = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    cell = 5
    ox = (s - len(grid[0]) * cell) // 2
    oy = (s - len(grid) * cell) // 2
    for r, row in enumerate(grid):
        for c, ch in enumerate(row):
            if ch == "X":
                x0, y0 = ox + c * cell, oy + r * cell
                col = (99, 230, 140, 255) if r >= 2 else (66, 195, 255, 255)
                d.rectangle([x0, y0, x0 + cell - 1, y0 + cell - 1], fill=col)
    # Bright cyan eyes
    d.rectangle([ox + 3 * cell, oy + 3 * cell, ox + 4 * cell - 1, oy + 4 * cell - 1], fill=(255, 255, 255, 255))
    d.rectangle([ox + 6 * cell, oy + 3 * cell, ox + 7 * cell - 1, oy + 4 * cell - 1], fill=(255, 255, 255, 255))
    p = os.path.join(VFX_TEX_DIR, "spr_bug_pixel.png")
    img.save(p, "PNG", optimize=True)
    print("Saved", p, os.path.getsize(p))


def make_flame_streak():
    """256x64 bold readable flame ribbon: ~70% opaque core, soft red-orange edges, curling tip."""
    w, h = 256, 64
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    px = img.load()
    for x in range(w):
        u = x / float(w - 1)  # 0 = center base, 1 = curling flame tip
        # Subtle curling wave toward tip
        curl = 0.16 * (u ** 1.7) * math.sin(u * math.pi * 2.3)
        # Wide solid body along 0..0.78, then tapers cleanly to a curling tongue tip
        taper = 1.0 - 0.80 * (max(0.0, (u - 0.55) / 0.45) ** 1.5)
        half_thick = 0.78 * taper * (0.94 + 0.06 * math.sin(u * 12.0))
        for y in range(h):
            v = (y / float(h - 1)) * 2.0 - 1.0  # -1..1
            dy = abs(v - curl)
            if half_thick > 0.01 and dy < half_thick:
                radial = 1.0 - (dy / half_thick)  # 1 at spine, 0 at outer edge
                heat = radial * (1.0 - 0.42 * u)
                # Rich gradient: white-yellow opaque spine -> vivid orange body -> fiery red soft edge
                if heat > 0.62:
                    k = (heat - 0.62) / 0.38
                    r, g, b = 255, int(218 + 34 * k), int(90 + 130 * k)
                elif heat > 0.28:
                    k = (heat - 0.28) / 0.34
                    r, g, b = 255, int(98 + 120 * k), int(12 + 78 * k)
                else:
                    k = heat / 0.28
                    r, g, b = int(228 + 27 * k), int(36 + 62 * k), int(12 + 8 * k)
                tip_fade = min(1.0, (1.0 - u) * 6.0)
                # Solid opaque core (radial > 0.25 => alpha 255), soft feathered outer 25%
                core_a = min(1.0, radial / 0.28)
                a = int(255 * core_a * tip_fade)
                px[x, y] = (r, g, b, a)
    p = os.path.join(VFX_TEX_DIR, "spr_flame_streak.png")
    img.save(p, "PNG", optimize=True)
    print("Saved", p, os.path.getsize(p))


if __name__ == "__main__":
    make_glow()
    make_flame()
    make_flame_streak()
    make_ring()
    make_bug_pixel()
