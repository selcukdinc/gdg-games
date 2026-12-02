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


if __name__ == "__main__":
    make_glow()
    make_flame()
    make_ring()
    make_bug_pixel()
