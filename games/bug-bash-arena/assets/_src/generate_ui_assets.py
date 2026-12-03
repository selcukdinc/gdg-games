#!/usr/bin/env python3
"""Generate T-23 UI assets:
- Merge local site woff2 fonts (latin + latin-ext) into TTFs with verified Turkish glyphs
- Copy OFL / Apache licenses
- Generate 9-slice panels, button states, P1-P4 color+accessory badges, round stars, and 1024px transparent logo_merge_conflict.png
"""
import math
import os
import shutil
import subprocess
import sys
import tempfile
import types

# Shim brotli using /opt/homebrew/bin/brotli if python brotli extension isn't installed
try:
    import brotli  # noqa: F401
except ImportError:
    _b = types.ModuleType("brotli")
    def _decompress(data: bytes) -> bytes:
        res = subprocess.run(["/opt/homebrew/bin/brotli", "-d"], input=data, stdout=subprocess.PIPE, check=True)
        return res.stdout
    _b.decompress = _decompress
    sys.modules["brotli"] = _b

from fontTools.ttLib import TTFont
from fontTools.merge import Merger
from PIL import Image, ImageDraw, ImageFont

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
GAME_DIR = os.path.dirname(os.path.dirname(SCRIPT_DIR))
REPO_ROOT = os.path.dirname(os.path.dirname(GAME_DIR))
SITE_FONTS = os.path.join(REPO_ROOT, "site", "assets", "fonts")
UI_DIR = os.path.join(GAME_DIR, "assets", "ui")
UI_FONTS = os.path.join(UI_DIR, "fonts")
os.makedirs(UI_FONTS, exist_ok=True)

# Palette (STYLE_GUIDE.md & talha-index.html)
BLUE = (66, 133, 244, 255)       # #4285F4
BLUE_HV = (94, 154, 248, 255)
BLUE_DK = (26, 86, 196, 255)     # #1A56C4
RED = (234, 67, 53, 255)         # #EA4335
YELLOW = (249, 171, 0, 255)      # #F9AB00
GREEN = (52, 168, 83, 255)       # #34A853
DARK = (32, 33, 36, 255)         # #202124
PANEL_DK = (30, 36, 51, 245)     # #1E2433
BORDER_DK = (61, 71, 97, 255)    # #3D4761
BORDER_LT = (218, 220, 224, 255) # #DADCE0
GRAY = (95, 99, 104, 255)        # #5F6368
WHITE = (255, 255, 255, 255)

TR_CHARS = "ğüşıöçĞÜŞİÖÇ"


def build_ttf_from_woff2_pair(latin_name, ext_name, out_name):
    tmp_dir = tempfile.mkdtemp(prefix="gdg_font_")
    t_lat = os.path.join(tmp_dir, "lat.ttf")
    t_ext = os.path.join(tmp_dir, "ext.ttf")
    for src, dst in [(latin_name, t_lat), (ext_name, t_ext)]:
        f = TTFont(os.path.join(SITE_FONTS, src))
        f.flavor = None
        f.save(dst)
        f.close()
    merger = Merger()
    merged = merger.merge([t_lat, t_ext])
    out_path = os.path.join(UI_FONTS, out_name)
    merged.save(out_path)
    cmap = merged.getBestCmap()
    missing = [ch for ch in TR_CHARS if ord(ch) not in cmap]
    merged.close()
    shutil.rmtree(tmp_dir, ignore_errors=True)
    if missing:
        raise RuntimeError(f"{out_name} missing Turkish chars: {missing}")
    print(f"Built {out_name} ({os.path.getsize(out_path) // 1024} KB) — Turkish chars OK")
    return out_path


def build_fonts():
    p2p = build_ttf_from_woff2_pair(
        "press-start-2p-latin-400.woff2",
        "press-start-2p-latin-ext-400.woff2",
        "PressStart2P-Regular.ttf",
    )
    build_ttf_from_woff2_pair(
        "roboto-latin-400.woff2",
        "roboto-latin-ext-400.woff2",
        "Roboto-Regular.ttf",
    )
    build_ttf_from_woff2_pair(
        "roboto-latin-700.woff2",
        "roboto-latin-ext-700.woff2",
        "Roboto-Bold.ttf",
    )
    for lic in ("LICENSE-PressStart2P-OFL.txt", "LICENSE-Roboto.txt"):
        shutil.copy2(os.path.join(SITE_FONTS, lic), os.path.join(UI_FONTS, lic))
    return p2p


def make_9slice_panel(name, fill, border, radius=14, border_w=2):
    # 2x supersample (128 -> 64)
    im = Image.new("RGBA", (128, 128), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rounded_rectangle([2, 2, 125, 125], radius=radius * 2, fill=border)
    b = border_w * 2
    d.rounded_rectangle([2 + b, 2 + b, 125 - b, 125 - b], radius=max(2, radius * 2 - b), fill=fill)
    im.resize((64, 64), Image.Resampling.LANCZOS).save(os.path.join(UI_DIR, name), "PNG", optimize=True)


def make_pill_btn(name, fill, shadow_col, pressed=False, outline_only=False):
    im = Image.new("RGBA", (128, 96), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    if outline_only:
        d.rounded_rectangle([4, 4, 123, 91], radius=44, fill=(0, 0, 0, 0), outline=fill, width=8)
    else:
        if not pressed:
            d.rounded_rectangle([4, 10, 123, 92], radius=41, fill=shadow_col)
            d.rounded_rectangle([4, 4, 123, 84], radius=40, fill=fill)
        else:
            d.rounded_rectangle([4, 10, 123, 90], radius=40, fill=fill)
    im.resize((64, 48), Image.Resampling.LANCZOS).save(os.path.join(UI_DIR, name), "PNG", optimize=True)


def make_badge(name, bg_col, accessory):
    """192x192 (2x/4x mobile crisp) player badge rendered at 512x512 -> 192x192.
    T-64: P1 = Flutter mavi kuş Dash, P4 = Android robotu, P2/P3 = mevcut kırmızı/sarı robotlar.
    """
    im = Image.new("RGBA", (512, 512), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    # Outer dark ring + player color fill (same framing & ratio as original)
    d.ellipse([20, 20, 492, 492], fill=DARK)
    d.ellipse([44, 44, 468, 468], fill=bg_col)
    # Subtle inner highlight ring for crispness on both light & dark UI panels
    d.ellipse([52, 52, 460, 460], outline=(255, 255, 255, 55), width=6)

    if accessory == "dash":
        # Flutter mavi kuş Dash — koyu konturlu, yüksek kontrastlı 2B portre
        dash_sky = (79, 195, 247, 255)      # #4FC3F7 açık gök mavisi kafa
        dash_mid = (41, 182, 246, 255)      # #29B6F6 kanat / tepe tüyü gölgesi
        dash_belly = (232, 248, 255, 255)   # #E8F8FF açık göğüs/yanak vurgusu
        beak_col = (255, 179, 0, 255)       # #FFB300 sıcak altın gaga
        beak_hi = (255, 213, 79, 255)

        # Üst 3 karakteristik tepe tüyü (arkadan öne)
        d.ellipse([186, 62, 246, 172], fill=dash_mid, outline=DARK, width=14)
        d.ellipse([266, 62, 326, 172], fill=dash_mid, outline=DARK, width=14)
        d.ellipse([222, 46, 290, 168], fill=dash_sky, outline=DARK, width=14)

        # Yan minik kanat uçları (silueti kuş olarak güçlendirir)
        d.ellipse([86, 268, 166, 378], fill=dash_mid, outline=DARK, width=14)
        d.ellipse([346, 268, 426, 378], fill=dash_mid, outline=DARK, width=14)

        # Ana yuvarlak Dash kafası & gövde üstü
        d.ellipse([116, 128, 396, 404], fill=dash_sky, outline=DARK, width=16)

        # Açık renk göğüs / alt yüz kavisi (pürüzsüz alpha_composite — gökyüzü mavisi korunur!)
        belly_mask = Image.new("L", (512, 512), 0)
        ImageDraw.Draw(belly_mask).ellipse([124, 136, 388, 396], fill=255)
        belly_layer = Image.new("RGBA", (512, 512), (0, 0, 0, 0))
        ImageDraw.Draw(belly_layer).ellipse([146, 274, 366, 434], fill=dash_belly)
        belly_clipped = Image.new("RGBA", (512, 512), (0, 0, 0, 0))
        belly_clipped.paste(belly_layer, (0, 0), belly_mask)
        im = Image.alpha_composite(im, belly_clipped)
        d = ImageDraw.Draw(im)
        # Dış konturu tekrar temiz kapat
        d.ellipse([116, 128, 396, 404], outline=DARK, width=16)

        # İki büyük sevimli göz (beyaz halka + koyu gözbebeği + parlak beyaz ışıltı)
        d.ellipse([156, 190, 242, 282], fill=WHITE, outline=DARK, width=12)
        d.ellipse([270, 190, 356, 282], fill=WHITE, outline=DARK, width=12)
        d.ellipse([182, 214, 232, 268], fill=DARK)
        d.ellipse([280, 214, 330, 268], fill=DARK)
        d.ellipse([194, 224, 212, 242], fill=WHITE)
        d.ellipse([292, 224, 310, 242], fill=WHITE)

        # Karakteristik turuncu-altın gaga (elmas/üçgen yuvarlak)
        d.polygon([(256, 256), (294, 286), (256, 336), (218, 286)], fill=beak_col, outline=DARK)
        d.line([(256, 256), (294, 286), (256, 336), (218, 286), (256, 256)], fill=DARK, width=12, joint="curve")
        d.polygon([(256, 268), (278, 286), (256, 300), (234, 286)], fill=beak_hi)

    elif accessory == "android":
        # Android robotu — koyu konturlu, yüksek kontrastlı 2B portre
        and_green = (61, 220, 132, 255)     # #3DDC84 parlak Android yeşili (rozet yeşilinden ayrışır)
        and_hi = (146, 242, 186, 255)       # üst kubbe parlama şeridi

        # İki açılı anten (koyu kalın dış çizgi + parlak yeşil iç, çember içinde ferah boşluk)
        d.line([(194, 186), (154, 114)], fill=DARK, width=30)
        d.line([(318, 186), (358, 114)], fill=DARK, width=30)
        d.ellipse([139, 99, 169, 129], fill=DARK)
        d.ellipse([343, 99, 373, 129], fill=DARK)
        d.line([(194, 186), (154, 114)], fill=and_green, width=13)
        d.line([(318, 186), (358, 114)], fill=and_green, width=13)
        d.ellipse([147, 107, 161, 121], fill=and_green)
        d.ellipse([351, 107, 365, 121], fill=and_green)

        # Gövde üstü ipucu (boyun boşluğu altında)
        d.rounded_rectangle([130, 326, 382, 412], radius=24, fill=and_green, outline=DARK, width=14)
        # Minik kollar
        d.rounded_rectangle([84, 328, 122, 398], radius=18, fill=and_green, outline=DARK, width=12)
        d.rounded_rectangle([390, 328, 428, 398], radius=18, fill=and_green, outline=DARK, width=12)

        # Klasik yarım kubbe Android kafası
        d.pieslice([104, 140, 408, 434], start=180, end=360, fill=and_green, outline=DARK, width=16)
        # Alt kenar düz çizgisi
        d.rounded_rectangle([104, 274, 408, 314], radius=12, fill=and_green, outline=DARK, width=14)
        # İç birleşim çizgisini temizle
        d.rectangle([120, 266, 392, 298], fill=and_green)
        # Üst parlama yayı
        d.arc([132, 162, 380, 396], start=210, end=330, fill=and_hi, width=10)

        # İki net parlak beyaz göz (koyu ince kontur ile mobilde jilet gibi)
        d.ellipse([172, 206, 220, 254], fill=WHITE, outline=DARK, width=10)
        d.ellipse([292, 206, 340, 254], fill=WHITE, outline=DARK, width=10)

    else:
        # Mevcut kırmızı (<) ve sarı (>) robot rozetleri (2x/4x keskin 192x192)
        d.rounded_rectangle([148, 192, 364, 372], radius=48, fill=WHITE, outline=DARK, width=14)
        d.rounded_rectangle([176, 224, 336, 336], radius=28, fill=DARK)
        # İki LED göz
        d.ellipse([208, 260, 240, 296], fill=bg_col)
        d.ellipse([272, 260, 304, 296], fill=bg_col)

        if accessory == "headphones":
            d.arc([116, 112, 396, 356], start=180, end=360, fill=WHITE, width=32)
            d.rounded_rectangle([96, 220, 152, 332], radius=24, fill=WHITE, outline=DARK, width=12)
            d.rounded_rectangle([360, 220, 416, 332], radius=24, fill=WHITE, outline=DARK, width=12)
        elif accessory == "cap":
            d.pieslice([140, 112, 372, 272], start=180, end=360, fill=WHITE, outline=DARK, width=14)
            d.rounded_rectangle([192, 172, 424, 216], radius=20, fill=WHITE, outline=DARK, width=14)
        elif accessory == "antenna":
            d.line([(256, 192), (256, 108)], fill=DARK, width=24)
            d.line([(256, 192), (256, 108)], fill=WHITE, width=12)
            d.ellipse([216, 56, 296, 136], fill=WHITE, outline=DARK, width=14)
        elif accessory == "glasses":
            d.ellipse([140, 212, 252, 324], outline=DARK, width=24)
            d.ellipse([260, 212, 372, 324], outline=DARK, width=24)
            d.line([(244, 268), (268, 268)], fill=DARK, width=20)

    im.resize((192, 192), Image.Resampling.LANCZOS).save(os.path.join(UI_DIR, name), "PNG", optimize=True)


def make_star(name, filled=True):
    im = Image.new("RGBA", (256, 256), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    pts = []
    for i in range(10):
        ang = math.radians(-90 + i * 36)
        r = 104 if i % 2 == 0 else 48
        pts.append((128 + r * math.cos(ang), 132 + r * math.sin(ang)))
    if filled:
        d.polygon(pts, fill=YELLOW, outline=DARK, width=10)
    else:
        d.polygon(pts, fill=(40, 46, 62, 180), outline=GRAY, width=10)
    im.resize((64, 64), Image.Resampling.LANCZOS).save(os.path.join(UI_DIR, name), "PNG", optimize=True)


def make_logo_merge_conflict(p2p_path):
    """1024px wide transparent arcade logo for Merge Conflict (no Google product logos)."""
    W, H = 1024, 280
    im = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)

    # Stylized git-merge spark badge at top-center
    cx, cy = W // 2, 42
    d.line([(cx - 46, cy + 16), (cx, cy - 10), (cx + 46, cy + 16)], fill=BLUE, width=8)
    d.line([(cx, cy - 10), (cx, cy + 22)], fill=YELLOW, width=8)
    for px, py, col in [(cx - 46, cy + 16, BLUE), (cx + 46, cy + 16, GREEN), (cx, cy - 10, RED)]:
        d.ellipse([px - 11, py - 11, px + 11, py + 11], fill=col, outline=DARK, width=4)

    f_main = ImageFont.truetype(p2p_path, 56)
    f_sub = ImageFont.truetype(p2p_path, 16)

    # Line 1: MERGE (blue/green) + CONFLICT (red/yellow)
    words = [
        ("M", BLUE), ("E", BLUE), ("R", BLUE), ("G", GREEN), ("E", GREEN),
        (" ", WHITE),
        ("C", RED), ("O", RED), ("N", RED), ("F", YELLOW), ("L", YELLOW),
        ("I", YELLOW), ("C", RED), ("T", RED),
    ]
    full_text = "".join(ch for ch, _ in words)
    total_w = sum(d.textlength(ch, font=f_main) for ch, _ in words)
    sx = (W - total_w) / 2.0
    sy = 102

    # Chunky 3D dark outline + drop shadow
    x = sx
    for ch, col in words:
        if ch != " ":
            for ox, oy in [(0, 8), (4, 8), (-4, 8), (0, 12)]:
                d.text((x + ox, sy + oy), ch, font=f_main, fill=DARK)
            for ox in (-4, 0, 4):
                for oy in (-4, 0, 4):
                    if ox != 0 or oy != 0:
                        d.text((x + ox, sy + oy), ch, font=f_main, fill=DARK)
            d.text((x, sy), ch, font=f_main, fill=col)
        x += d.textlength(ch, font=f_main)

    # 4-color accent bar + retro tagline pill
    bar_y = 186
    bar_w = 560
    bx0 = (W - bar_w) // 2
    for i, col in enumerate([BLUE, RED, YELLOW, GREEN]):
        d.rounded_rectangle([bx0 + i * 140, bar_y, bx0 + (i + 1) * 140 - 6, bar_y + 10], radius=5, fill=col)

    sub = "GDG TOPLULUK ARENASI"
    sw = d.textlength(sub, font=f_sub)
    px0 = (W - sw) / 2.0 - 20
    d.rounded_rectangle([px0, 212, px0 + sw + 40, 248], radius=18, fill=PANEL_DK, outline=BORDER_DK, width=3)
    d.text((px0 + 20, 222), sub, font=f_sub, fill=WHITE)

    out_path = os.path.join(UI_DIR, "logo_merge_conflict.png")
    im.save(out_path, "PNG", optimize=True)
    print(f"Saved {out_path} ({im.size}, {os.path.getsize(out_path) // 1024} KB)")


if __name__ == "__main__":
    import sys
    badges_only = "--badges-only" in sys.argv
    if not badges_only:
        p2p_path = build_fonts()
        make_9slice_panel("panel_dark.png", PANEL_DK, BORDER_DK, radius=12, border_w=2)
        make_9slice_panel("panel_light.png", WHITE, BORDER_LT, radius=12, border_w=2)
        make_pill_btn("btn_normal.png", BLUE, BLUE_DK, pressed=False)
        make_pill_btn("btn_hover.png", BLUE_HV, BLUE, pressed=False)
        make_pill_btn("btn_pressed.png", BLUE_DK, BLUE_DK, pressed=True)
        make_pill_btn("btn_focus.png", YELLOW, YELLOW, outline_only=True)
    make_badge("badge_p1_blue.png", BLUE, "dash")
    make_badge("badge_p2_red.png", RED, "cap")
    make_badge("badge_p3_yellow.png", YELLOW, "antenna")
    make_badge("badge_p4_green.png", GREEN, "android")
    if not badges_only:
        make_star("star_filled.png", filled=True)
        make_star("star_empty.png", filled=False)
        make_logo_merge_conflict(p2p_path)
    print("UI badge assets generated successfully.")
