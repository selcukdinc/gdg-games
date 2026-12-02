#!/usr/bin/env python3
"""Generate 7 crisp 64x64 HUD power-up icons (and 256x256 bug crate albedo texture).
All designs are original developer icons — zero Google product logos.
Matches STYLE_GUIDE.md color palette.
"""
import math
import os
from PIL import Image, ImageDraw

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
ASSETS_DIR = os.path.dirname(SCRIPT_DIR)
ICONS_DIR = os.path.join(ASSETS_DIR, "ui", "icons")
TEX_DIR = os.path.join(SCRIPT_DIR, "_tmp_tex")
os.makedirs(ICONS_DIR, exist_ok=True)
os.makedirs(TEX_DIR, exist_ok=True)

# STYLE_GUIDE.md palette
BLUE = (66, 133, 244, 255)       # #4285F4
BLUE_LT = (116, 168, 255, 255)   # #74A8FF
BLUE_DK = (26, 86, 196, 255)     # #1A56C4
RED = (234, 67, 53, 255)         # #EA4335
RED_DK = (179, 38, 30, 255)      # #B3261E
YELLOW = (249, 171, 0, 255)      # #F9AB00
YELLOW_LT = (255, 209, 77, 255)  # #FFD14D
YELLOW_DK = (194, 125, 0, 255)   # #C27D00
GREEN = (52, 168, 83, 255)       # #34A853
GREEN_LT = (99, 212, 127, 255)   # #63D47F
GREEN_DK = (30, 122, 55, 255)    # #1E7A37
ORANGE = (255, 109, 0, 255)      # #FF6D00
ORANGE_DK = (196, 74, 0, 255)
DARK = (32, 33, 36, 255)         # #202124
WHITE = (255, 255, 255, 255)
CREAM = (248, 249, 250, 255)


def new_canvas():
    """Render at 4x (256x256) and downsample with LANCZOS for crisp anti-aliased 64x64."""
    img = Image.new("RGBA", (256, 256), (0, 0, 0, 0))
    return img, ImageDraw.Draw(img, "RGBA")


def draw_badge(draw, bg_color, border_color):
    """Soft rounded-square badge readable on both dark and light HUD."""
    draw.rounded_rectangle([12, 12, 244, 244], radius=52, fill=border_color)
    draw.rounded_rectangle([22, 22, 234, 234], radius=44, fill=bg_color)


def save_icon(img, name):
    out = img.resize((64, 64), Image.Resampling.LANCZOS)
    path = os.path.join(ICONS_DIR, f"ico_{name}.png")
    out.save(path, "PNG", optimize=True)
    print(f"Saved {path} ({os.path.getsize(path)} bytes)")


def make_ico_range():
    """Range+: Stylized fluffy cloud + signal ring (blue #4285F4)."""
    img, d = new_canvas()
    draw_badge(d, BLUE, DARK)
    # Signal arc above cloud
    d.arc([70, 44, 186, 138], start=210, end=330, fill=YELLOW_LT, width=14)
    d.arc([94, 66, 162, 122], start=210, end=330, fill=WHITE, width=12)
    # Fluffy cloud
    d.ellipse([54, 122, 124, 192], fill=WHITE)
    d.ellipse([90, 96, 174, 180], fill=WHITE)
    d.ellipse([142, 126, 204, 190], fill=WHITE)
    d.rounded_rectangle([78, 146, 180, 192], radius=22, fill=WHITE)
    # Subtle bottom shadow
    d.rounded_rectangle([78, 178, 180, 192], radius=8, fill=(215, 228, 252, 255))
    save_icon(img, "range")


def make_ico_batch():
    """Batch+: Stacked 3 rounded file layers (green #34A853)."""
    img, d = new_canvas()
    draw_badge(d, GREEN, DARK)
    # 3 stacked isometric-feel cards
    for idx, y in enumerate([166, 132, 98]):
        shade = [(205, 238, 214, 255), (230, 248, 235, 255), WHITE][idx]
        pts = [(128, y - 34), (206, y), (128, y + 34), (50, y)]
        d.polygon(pts, fill=shade, outline=GREEN_DK, width=6)
    save_icon(img, "batch")


def make_ico_cache():
    """Cache: Bold rounded lightning bolt (yellow #F9AB00)."""
    img, d = new_canvas()
    draw_badge(d, YELLOW, DARK)
    bolt = [
        (144, 46), (76, 138), (124, 138),
        (106, 212), (182, 114), (132, 114),
    ]
    d.polygon(bolt, fill=WHITE, outline=DARK, width=8)
    save_icon(img, "cache")


def make_ico_push():
    """Push: Bold upward arrow + speed lines (blue #4285F4)."""
    img, d = new_canvas()
    draw_badge(d, BLUE, DARK)
    # Up arrow
    arrow = [
        (128, 48), (194, 118), (156, 118),
        (156, 174), (100, 174), (100, 118), (62, 118),
    ]
    d.polygon(arrow, fill=WHITE, outline=BLUE_DK, width=6)
    # Speed bars underneath
    d.rounded_rectangle([84, 190, 172, 206], radius=8, fill=YELLOW_LT)
    save_icon(img, "push")


def make_ico_firewall():
    """Firewall: Rounded pentagon shield (green #34A853)."""
    img, d = new_canvas()
    draw_badge(d, GREEN, DARK)
    shield = [
        (128, 46), (194, 72), (184, 150),
        (128, 208), (72, 150), (62, 72),
    ]
    d.polygon(shield, fill=WHITE, outline=GREEN_DK, width=8)
    inner = [
        (128, 68), (174, 86), (166, 144),
        (128, 186), (90, 144), (82, 86),
    ]
    d.polygon(inner, fill=GREEN_LT)
    save_icon(img, "firewall")


def make_ico_deploy():
    """Deploy: Chunky toy rocket (orange #FF6D00)."""
    img, d = new_canvas()
    draw_badge(d, ORANGE, DARK)
    # Fins
    d.polygon([(92, 142), (62, 184), (102, 172)], fill=RED, outline=DARK, width=5)
    d.polygon([(164, 142), (194, 184), (154, 172)], fill=RED, outline=DARK, width=5)
    # Exhaust flame
    d.polygon([(108, 178), (128, 218), (148, 178)], fill=YELLOW_LT)
    # Rocket body
    d.ellipse([90, 48, 166, 186], fill=WHITE, outline=DARK, width=6)
    # Nose tip
    d.pieslice([92, 48, 164, 116], start=180, end=360, fill=RED)
    # Porthole window
    d.ellipse([108, 96, 148, 136], fill=BLUE, outline=DARK, width=6)
    save_icon(img, "deploy")


def make_ico_hotfix():
    """Hotfix (bad): Red bandage/patch with cross/warning (red #EA4335)."""
    img, d = new_canvas()
    draw_badge(d, RED, DARK)
    # Diagonal warning patch (two overlapping tilted rounded rects via polygon)
    def rot_rect(angle_deg, w, h, fill, outline):
        rad = math.radians(angle_deg)
        c, s = math.cos(rad), math.sin(rad)
        corners = [(-w / 2, -h / 2), (w / 2, -h / 2), (w / 2, h / 2), (-w / 2, h / 2)]
        pts = [(128 + x * c - y * s, 128 + x * s + y * c) for x, y in corners]
        d.polygon(pts, fill=fill, outline=outline, width=7)

    rot_rect(45, 162, 54, WHITE, DARK)
    rot_rect(-45, 162, 54, WHITE, DARK)
    # Center danger square + exclamation
    d.rounded_rectangle([104, 104, 152, 152], radius=10, fill=YELLOW, outline=DARK, width=5)
    d.rounded_rectangle([123, 112, 133, 133], radius=3, fill=DARK)
    d.ellipse([122, 138, 134, 148], fill=DARK)
    save_icon(img, "hotfix")


def make_bug_crate_texture():
    """256x256 warm crate albedo texture with crisp pixel-beetle icon in center."""
    img = Image.new("RGBA", (256, 256), (201, 154, 107, 255))  # #C99A6B
    d = ImageDraw.Draw(img)
    # Outer wood/plastic frame border
    frame = (168, 120, 76, 255)
    inner = (214, 170, 124, 255)
    plank_line = (148, 102, 62, 255)
    d.rectangle([0, 0, 255, 255], fill=frame)
    d.rounded_rectangle([22, 22, 234, 234], radius=14, fill=inner, outline=plank_line, width=6)
    # Subtle horizontal slat seams
    d.line([(24, 92), (232, 92)], fill=(186, 140, 96, 255), width=3)
    d.line([(24, 164), (232, 164)], fill=(186, 140, 96, 255), width=3)
    # Corner rivets
    for rx in (36, 220):
        for ry in (36, 220):
            d.ellipse([rx - 6, ry - 6, rx + 6, ry + 6], fill=plank_line)

    # Pixel-art beetle stencil (12x12 grid, centered)
    beetle = [
        "..X......X..",
        "...X....X...",
        "....XXXX....",
        "..XXXXXXXX..",
        "X..XX..XX..X",
        ".XXXXXXXXXX.",
        "..XXXXXXXX..",
        "X..XXXXXX..X",
        "..XXXXXXXX..",
        "...XX..XX...",
        "..X......X..",
        ".X........X.",
    ]
    cell = 11
    ox = (256 - 12 * cell) // 2
    oy = (256 - 12 * cell) // 2
    beetle_col = (52, 56, 61, 255)  # #34383D dark charcoal stencil
    accent_col = (234, 67, 53, 255)  # tiny red spots on back
    for r, row in enumerate(beetle):
        for c, ch in enumerate(row):
            if ch == "X":
                x0 = ox + c * cell
                y0 = oy + r * cell
                d.rectangle([x0, y0, x0 + cell - 1, y0 + cell - 1], fill=beetle_col)
    # Cute subtle orange-red bug eyes/wing dots
    d.rectangle([ox + 4 * cell, oy + 4 * cell, ox + 5 * cell - 1, oy + 5 * cell - 1], fill=accent_col)
    d.rectangle([ox + 7 * cell, oy + 4 * cell, ox + 8 * cell - 1, oy + 5 * cell - 1], fill=accent_col)

    path = os.path.join(TEX_DIR, "bug_crate_albedo.png")
    img.convert("RGB").save(path, "PNG", optimize=True)
    print(f"Saved {path} ({os.path.getsize(path)} bytes)")


if __name__ == "__main__":
    make_ico_range()
    make_ico_batch()
    make_ico_cache()
    make_ico_push()
    make_ico_firewall()
    make_ico_deploy()
    make_ico_hotfix()
    make_bug_crate_texture()
