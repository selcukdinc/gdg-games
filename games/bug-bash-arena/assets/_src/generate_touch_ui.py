#!/usr/bin/env python3
"""Generate T-43a on-screen touch gamepad assets (@2x transparent PNGs)
and 1280x720 in-game placement mockup (T-43a-mock.png).
Matches T-23 UI theme & STYLE_GUIDE.md 4-color palette; readable on both
Hackathon Desk (light) and Campus Lab (dark) even at 60% opacity.
"""
import math
import os
from PIL import Image, ImageDraw

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
GAME_DIR = os.path.dirname(os.path.dirname(SCRIPT_DIR))
REPO_ROOT = os.path.dirname(os.path.dirname(GAME_DIR))
TOUCH_DIR = os.path.join(GAME_DIR, "assets", "ui", "touch")
os.makedirs(TOUCH_DIR, exist_ok=True)

# Palette (STYLE_GUIDE.md & T-23)
BLUE = (66, 133, 244, 255)        # #4285F4
BLUE_DK = (26, 86, 196, 255)      # #1A56C4
RED = (234, 67, 53, 255)          # #EA4335
RED_DK = (179, 38, 30, 255)       # #B3261E
YELLOW = (249, 171, 0, 255)       # #F9AB00
YELLOW_LT = (255, 224, 112, 255)
GREEN = (52, 168, 83, 255)        # #34A853
ORANGE = (255, 109, 0, 255)       # #FF6D00
ORANGE_DK = (198, 76, 0, 255)
DARK = (24, 28, 38, 255)          # #181C26
PANEL_DK = (30, 36, 51, 210)      # #1E2433 semi-opaque
WHITE = (255, 255, 255, 255)
WHITE_SOFT = (255, 255, 255, 190)


def save_supersampled(img, out_size, name):
    out = img.resize((out_size, out_size), Image.Resampling.LANCZOS)
    path = os.path.join(TOUCH_DIR, name)
    out.save(path, "PNG", optimize=True)
    print(f"Saved {name} ({out_size}x{out_size}, {os.path.getsize(path) / 1024:.1f} KB)")
    return out


def make_joy_base():
    """256x256 semi-transparent ring + 4 directional chevron hints (GDG 4 colors)."""
    S = 1024
    im = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    c = S // 2

    # Outer dark contrast halo (for light backgrounds) + translucent dark disc
    d.ellipse([24, 24, S - 24, S - 24], fill=(20, 25, 38, 135), outline=(20, 25, 38, 235), width=26)
    # Bright white inner ring (for dark backgrounds)
    d.ellipse([48, 48, S - 48, S - 48], outline=(255, 255, 255, 200), width=14)
    # Subtle center crosshair ring
    d.ellipse([c - 120, c - 120, c + 120, c + 120], outline=(255, 255, 255, 75), width=10)

    # 4 directional chevrons with dark outline + GDG accent fill
    def chevron(cx, cy, ang_deg, col):
        rad = math.radians(ang_deg)
        ca, sa = math.cos(rad), math.sin(rad)
        # Triangle pointing up in local space
        pts_local = [(0, -48), (52, 30), (-52, 30)]
        pts = [(cx + x * ca - y * sa, cy + x * sa + y * ca) for x, y in pts_local]
        d.polygon(pts, fill=col, outline=(20, 25, 38, 220), width=10)

    r_off = 310
    chevron(c, c - r_off, 0, BLUE)       # Up
    chevron(c + r_off, c, 90, RED)       # Right
    chevron(c, c + r_off, 180, YELLOW)   # Down
    chevron(c - r_off, c, 270, GREEN)    # Left

    return save_supersampled(im, 256, "joy_base.png")


def make_joy_knob():
    """128x128 tactile thumbstick knob with crisp double-contrast rim."""
    S = 512
    im = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    # Dark outer edge + white inner highlight + vivid blue puck
    d.ellipse([18, 18, S - 18, S - 18], fill=DARK)
    d.ellipse([36, 36, S - 36, S - 36], fill=WHITE)
    d.ellipse([54, 54, S - 54, S - 54], fill=BLUE)
    # Subtle tactile inner bevel ring
    d.ellipse([108, 108, S - 108, S - 108], outline=(138, 186, 255, 210), width=16)
    d.ellipse([188, 188, S - 188, S - 188], fill=(255, 255, 255, 215))
    return save_supersampled(im, 128, "joy_knob.png")


def draw_round_button(S, fill, shadow_col, pressed=False):
    im = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    pad = int(S * 0.04)
    if pressed:
        # Pressed: bright yellow outer ring + slightly inset darker fill
        d.ellipse([pad, pad, S - pad, S - pad], fill=YELLOW)
        d.ellipse([pad + 20, pad + 20, S - pad - 20, S - pad - 20], fill=DARK)
        d.ellipse([pad + 36, pad + 36, S - pad - 36, S - pad - 36], fill=shadow_col)
    else:
        # Normal: dark outer stroke -> white high-contrast rim -> vibrant fill + bottom bevel
        d.ellipse([pad, pad, S - pad, S - pad], fill=DARK)
        d.ellipse([pad + 18, pad + 18, S - pad - 18, S - pad - 18], fill=WHITE)
        d.ellipse([pad + 32, pad + 32, S - pad - 32, S - pad - 32], fill=shadow_col)
        d.ellipse([pad + 32, pad + 26, S - pad - 32, S - pad - 48], fill=fill)
    return im, d


def make_btn_bomb(pressed=False):
    """192x192 large clear bomb button (normal & pressed)."""
    S = 768
    im, d = draw_round_button(S, RED, RED_DK, pressed=pressed)
    dy = 12 if pressed else 0
    c = S // 2

    # Fuse curve + spark star (top right)
    d.arc([c - 20, c - 260 + dy, c + 190, c - 50 + dy], start=210, end=340, fill=DARK, width=32)
    d.arc([c - 20, c - 260 + dy, c + 190, c - 50 + dy], start=210, end=340, fill=(240, 232, 210, 255), width=18)

    # Spark burst at fuse tip
    sx, sy = c + 158, c - 188 + dy
    star = []
    for i in range(8):
        ang = math.radians(i * 45)
        r = 66 if i % 2 == 0 else 28
        star.append((sx + r * math.cos(ang), sy + r * math.sin(ang)))
    d.polygon(star, fill=YELLOW, outline=DARK, width=10)
    d.ellipse([sx - 18, sy - 18, sx + 18, sy + 18], fill=WHITE)

    # Collar
    d.rounded_rectangle([c - 64, c - 178 + dy, c + 64, c - 116 + dy], radius=18, fill=(180, 188, 198, 255), outline=DARK, width=14)
    # Chunky round bomb body
    d.ellipse([c - 176, c - 134 + dy, c + 176, c + 218 + dy], fill=(42, 46, 56, 255), outline=DARK, width=16)
    # Specular toy highlight
    d.ellipse([c - 118, c - 86 + dy, c - 44, c - 14 + dy], fill=(255, 255, 255, 195))

    name = "btn_bomb_pressed.png" if pressed else "btn_bomb.png"
    return save_supersampled(im, 192, name)


def make_btn_action(pressed=False):
    """144x144 Deploy remote-detonate button (matching pwr_deploy rocket icon)."""
    S = 576
    im, d = draw_round_button(S, ORANGE, ORANGE_DK, pressed=pressed)
    dy = 10 if pressed else 0
    c = S // 2

    # Rocket fins
    d.polygon([(c - 72, c + 36 + dy), (c - 136, c + 124 + dy), (c - 52, c + 96 + dy)], fill=RED, outline=DARK, width=12)
    d.polygon([(c + 72, c + 36 + dy), (c + 136, c + 124 + dy), (c + 52, c + 96 + dy)], fill=RED, outline=DARK, width=12)
    # Exhaust flame
    d.polygon([(c - 42, c + 106 + dy), (c, c + 188 + dy), (c + 42, c + 106 + dy)], fill=YELLOW_LT, outline=DARK, width=10)
    # Rocket body
    d.ellipse([c - 82, c - 168 + dy, c + 82, c + 124 + dy], fill=WHITE, outline=DARK, width=14)
    # Nose cone
    d.pieslice([c - 78, c - 164 + dy, c + 78, c - 16 + dy], start=180, end=360, fill=RED, outline=DARK, width=10)
    # Blue porthole
    d.ellipse([c - 40, c - 68 + dy, c + 40, c + 12 + dy], fill=BLUE, outline=DARK, width=12)

    name = "btn_action_pressed.png" if pressed else "btn_action.png"
    return save_supersampled(im, 144, name)


def make_btn_pause():
    """96x96 crisp pause button readable on light & dark arenas."""
    S = 384
    im = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rounded_rectangle([16, 16, S - 16, S - 16], radius=84, fill=DARK)
    d.rounded_rectangle([30, 30, S - 30, S - 30], radius=72, fill=WHITE)
    d.rounded_rectangle([42, 42, S - 42, S - 42], radius=62, fill=(32, 38, 54, 240))
    # Two bold white pause bars
    d.rounded_rectangle([118, 102, 166, 282], radius=16, fill=WHITE)
    d.rounded_rectangle([218, 102, 266, 282], radius=16, fill=WHITE)
    return save_supersampled(im, 96, "btn_pause.png")


def make_ico_rotate_landscape():
    """256x256 clean 'rotate phone to landscape' icon."""
    S = 1024
    im = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)

    # Background circular badge for readability
    d.ellipse([36, 36, S - 36, S - 36], fill=(24, 30, 44, 225), outline=(66, 133, 244, 255), width=22)

    # Portrait phone (faded outline, left-top)
    d.rounded_rectangle([240, 240, 460, 620], radius=36, fill=(52, 60, 80, 140), outline=(180, 190, 210, 210), width=16)
    d.rounded_rectangle([268, 290, 432, 558], radius=12, fill=(36, 44, 62, 140))

    # Landscape phone (bright active, bottom-right)
    d.rounded_rectangle([390, 490, 790, 720], radius=38, fill=WHITE, outline=DARK, width=16)
    d.rounded_rectangle([442, 520, 738, 690], radius=16, fill=BLUE)
    # Tiny GDG 4-dot accent inside landscape screen
    for i, col in enumerate([WHITE, YELLOW, GREEN, RED]):
        d.ellipse([512 + i * 44, 590, 540 + i * 44, 618], fill=col)

    # Bold curved rotation arrow (top-right, yellow)
    d.arc([430, 180, 770, 520], start=275, end=355, fill=YELLOW, width=28)
    # Arrowhead pointing down-right toward landscape phone
    d.polygon([(762, 385), (710, 325), (812, 325)], fill=YELLOW)

    return save_supersampled(im, 256, "ico_rotate_landscape.png")


def make_mockup(joy_base, joy_knob, btn_bomb, btn_action, btn_pause):
    """Composite 1280x720 preview mockup over real game_match.webp."""
    bg_path = os.path.join(REPO_ROOT, "docs", "img", "game_match.webp")
    bg = Image.open(bg_path).convert("RGBA").resize((1280, 720), Image.Resampling.LANCZOS)

    def paste_alpha(canvas, sprite, xy, opacity=0.80, scale=1.0):
        sp = sprite.copy()
        if scale != 1.0:
            sp = sp.resize((int(sp.width * scale), int(sp.height * scale)), Image.Resampling.LANCZOS)
        r, g, b, a = sp.split()
        a = a.point(lambda p: int(p * opacity))
        sp = Image.merge("RGBA", (r, g, b, a))
        canvas.alpha_composite(sp, dest=xy)

    # Bottom-left joystick (190px base + slightly offset knob, 75% opacity)
    paste_alpha(bg, joy_base, (56, 476), opacity=0.75, scale=0.75)
    paste_alpha(bg, joy_knob, (118, 514), opacity=0.88, scale=0.75)

    # Bottom-right Bomb (big) + Action (Deploy, upper-left of bomb), 82% opacity
    paste_alpha(bg, btn_bomb, (1064, 504), opacity=0.85, scale=0.82)
    paste_alpha(bg, btn_action, (950, 444), opacity=0.82, scale=0.78)

    # Top-right Pause button (neatly tucked beside/below HUD corner), 85% opacity
    paste_alpha(bg, btn_pause, (1202, 118), opacity=0.85, scale=0.62)

    out_path = "/Volumes/KIOXIA/Projects/gdg-games-tasks/T-43a-mock.png"
    bg.convert("RGB").save(out_path, "PNG", optimize=True)
    print(f"Saved mockup: {out_path} ({os.path.getsize(out_path) / 1024:.1f} KB)")


if __name__ == "__main__":
    jb = make_joy_base()
    jk = make_joy_knob()
    bb = make_btn_bomb(pressed=False)
    make_btn_bomb(pressed=True)
    ba = make_btn_action(pressed=False)
    make_btn_action(pressed=True)
    bp = make_btn_pause()
    make_ico_rotate_landscape()
    make_mockup(jb, jk, bb, ba, bp)
    print("All T-43a touch UI assets generated successfully.")
