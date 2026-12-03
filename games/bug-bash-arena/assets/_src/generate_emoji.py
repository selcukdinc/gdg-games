"""
Generate the 12 T-52 GDG emoji stickers (128x128 transparent RGBA PNGs, 4x supersampled)
and index.json under games/bug-bash-arena/assets/ui/emoji/.

Also outputs preview sheet: /Volumes/KIOXIA/Projects/gdg-games-tasks/T-52-sheet.png
showing all 12 emojis on light and dark backgrounds at 128px and 64px.
"""

import json
import math
import os
from PIL import Image, ImageDraw, ImageFilter, ImageFont

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
EMOJI_DIR = os.path.normpath(os.path.join(SCRIPT_DIR, "..", "ui", "emoji"))
FONTS_DIR = os.path.normpath(os.path.join(SCRIPT_DIR, "..", "ui", "fonts"))
SHEET_OUT = "/Volumes/KIOXIA/Projects/gdg-games-tasks/T-52-sheet.png"
os.makedirs(EMOJI_DIR, exist_ok=True)

S = 512  # 4x supersampling -> 128x128 final

# GDG palette
BLUE = (66, 133, 244, 255)
BLUE_L = (116, 168, 255, 255)
BLUE_D = (26, 86, 196, 255)
CYAN = (84, 197, 248, 255)
CYAN_L = (165, 228, 255, 255)
RED = (234, 67, 53, 255)
RED_L = (255, 116, 104, 255)
RED_D = (179, 38, 30, 255)
YELLOW = (249, 171, 0, 255)
YELLOW_L = (255, 213, 79, 255)
YELLOW_D = (194, 125, 0, 255)
ORANGE = (255, 109, 0, 255)
GREEN = (52, 168, 83, 255)
GREEN_L = (99, 212, 127, 255)
GREEN_D = (30, 122, 55, 255)
WHITE = (255, 255, 255, 255)
CREAM = (255, 247, 224, 255)
INK = (26, 30, 40, 255)
BROWN = (92, 56, 34, 255)
COFFEE = (68, 38, 20, 255)
GREY = (154, 160, 166, 255)

OUTLINE_W = 16


def load_font(size: int, pixel: bool = False):
    candidates = []
    if pixel:
        candidates.append(os.path.join(FONTS_DIR, "PressStart2P-Regular.ttf"))
    candidates.extend([
        os.path.join(FONTS_DIR, "Roboto-Bold.ttf"),
        "/System/Library/Fonts/Supplemental/Arial Bold.ttf",
        "/System/Library/Fonts/Helvetica.ttc",
    ])
    for p in candidates:
        if os.path.exists(p):
            try:
                return ImageFont.truetype(p, size)
            except Exception:
                pass
    return ImageFont.load_default()


def add_sticker_rim(img: Image.Image, dark_px: int = 10, white_px: int = 12) -> Image.Image:
    """Add a clean thick dark contour + crisp white outer sticker halo for light & dark readability."""
    alpha = img.split()[3]
    # Dark inner contour
    dark_mask = alpha.filter(ImageFilter.MaxFilter(dark_px * 2 + 1))
    # White outer sticker halo
    white_mask = dark_mask.filter(ImageFilter.MaxFilter(white_px * 2 + 1))

    out = Image.new("RGBA", img.size, (0, 0, 0, 0))
    out.paste(Image.new("RGBA", img.size, (255, 255, 255, 245)), (0, 0), white_mask)
    out.paste(Image.new("RGBA", img.size, INK), (0, 0), dark_mask)
    out.alpha_composite(img)
    return out


def new_canvas():
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    return img, ImageDraw.Draw(img)


def heart_poly(cx, cy, scale=1.0, steps=80):
    pts = []
    for i in range(steps):
        t = 2.0 * math.pi * i / steps
        x = 16 * (math.sin(t) ** 3)
        y = -(13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t))
        pts.append((cx + x * scale, cy + y * scale))
    return pts


def draw_gdg_heart():
    img, _ = new_canvas()
    # Create heart mask
    mask = Image.new("L", (S, S), 0)
    md = ImageDraw.Draw(mask)
    pts = heart_poly(256, 258, scale=11.6)
    md.polygon(pts, fill=255)

    # 4 GDG quadrant stripes inside heart
    fill = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    fd = ImageDraw.Draw(fill)
    fd.rectangle([0, 0, 256, 256], fill=BLUE)
    fd.rectangle([256, 0, 512, 256], fill=RED)
    fd.rectangle([0, 256, 256, 512], fill=YELLOW)
    fd.rectangle([256, 256, 512, 512], fill=GREEN)
    # Crisp divider lines
    fd.line([(256, 0), (256, 512)], fill=INK, width=10)
    fd.line([(0, 256), (512, 256)], fill=INK, width=10)
    # Gloss highlight on top-left lobe
    fd.ellipse([115, 130, 185, 190], fill=(255, 255, 255, 145))

    img.paste(fill, (0, 0), mask)
    d = ImageDraw.Draw(img)
    d.line(pts + [pts[0]], fill=INK, width=12, joint="curve")
    return add_sticker_rim(img, dark_px=6, white_px=12)


def draw_gdg_brackets():
    img, d = new_canvas()
    # Left "<" (Blue top, Red bottom)
    d.line([(205, 140), (92, 245)], fill=BLUE, width=48, joint="curve")
    d.line([(92, 245), (205, 350)], fill=RED, width=48, joint="curve")
    for pt in [(205, 140), (92, 245), (205, 350)]:
        d.ellipse([pt[0] - 24, pt[1] - 24, pt[0] + 24, pt[1] + 24], fill=BLUE if pt[1] < 245 else RED)
    d.ellipse([92 - 24, 245 - 24, 92 + 24, 245 + 24], fill=BLUE)

    # Right ">" (Green top, Yellow bottom)
    d.line([(307, 140), (420, 245)], fill=GREEN, width=48, joint="curve")
    d.line([(420, 245), (307, 350)], fill=YELLOW, width=48, joint="curve")
    for pt in [(307, 140), (420, 245), (307, 350)]:
        d.ellipse([pt[0] - 24, pt[1] - 24, pt[0] + 24, pt[1] + 24], fill=GREEN if pt[1] < 245 else YELLOW)

    # Cute waving motion lines at top-right
    d.arc([365, 65, 455, 155], start=295, end=355, fill=YELLOW, width=14)
    d.arc([392, 52, 472, 132], start=300, end=352, fill=BLUE, width=12)
    # Cute happy eyes in center
    d.ellipse([212, 224, 240, 260], fill=INK)
    d.ellipse([272, 224, 300, 260], fill=INK)
    d.arc([226, 262, 286, 308], start=15, end=165, fill=INK, width=12)
    return add_sticker_rim(img, dark_px=10, white_px=12)


def draw_android_wave():
    img, d = new_canvas()
    # Antennae
    d.line([(178, 128), (146, 72)], fill=GREEN, width=20)
    d.ellipse([136, 62, 156, 82], fill=GREEN)
    d.line([(334, 128), (366, 72)], fill=GREEN, width=20)
    d.ellipse([356, 62, 376, 82], fill=GREEN)

    # Dome head
    d.pieslice([126, 108, 386, 358], start=180, end=360, fill=GREEN, outline=INK, width=12)
    d.rectangle([126, 224, 386, 244], fill=GREEN)
    d.line([(126, 242), (386, 242)], fill=INK, width=12)
    # Eyes
    d.ellipse([184, 168, 214, 198], fill=WHITE)
    d.ellipse([298, 168, 328, 198], fill=WHITE)

    # Rounded torso
    d.rounded_rectangle([136, 256, 376, 424], radius=38, fill=GREEN, outline=INK, width=12)
    # Left resting arm
    d.rounded_rectangle([72, 264, 122, 382], radius=24, fill=GREEN, outline=INK, width=12)
    # Right waving arm raised up!
    arm_pts = [(380, 286), (434, 186)]
    d.line(arm_pts, fill=INK, width=64)
    d.line(arm_pts, fill=GREEN, width=42)
    d.ellipse([408, 160, 460, 212], fill=GREEN, outline=INK, width=10)
    # Wave motion arcs
    d.arc([408, 114, 480, 186], start=280, end=355, fill=YELLOW, width=12)
    d.arc([388, 92, 464, 168], start=265, end=330, fill=BLUE, width=10)
    return add_sticker_rim(img, dark_px=8, white_px=12)


def draw_dash_happy():
    img, d = new_canvas()
    # Cute plump blue Flutter Dash bird
    # Head tuft feathers
    d.ellipse([226, 62, 266, 128], fill=BLUE, outline=INK, width=10)
    d.ellipse([252, 72, 294, 134], fill=CYAN, outline=INK, width=10)
    # Raised happy wings
    d.ellipse([54, 200, 168, 304], fill=BLUE_D, outline=INK, width=12)
    d.ellipse([344, 200, 458, 304], fill=BLUE_D, outline=INK, width=12)
    # Main round body
    d.ellipse([112, 114, 400, 412], fill=CYAN, outline=INK, width=12)
    # White belly patch
    d.ellipse([162, 268, 350, 402], fill=WHITE)
    # Blue eye mask circles
    d.ellipse([144, 174, 242, 268], fill=BLUE)
    d.ellipse([270, 174, 368, 268], fill=BLUE)
    # Happy ^ ^ eyes
    d.arc([168, 198, 224, 250], start=195, end=345, fill=WHITE, width=14)
    d.arc([288, 198, 344, 250], start=195, end=345, fill=WHITE, width=14)
    # Cute orange-yellow beak
    d.polygon([(256, 236), (222, 276), (290, 276)], fill=YELLOW, outline=INK)
    d.line([(256, 236), (222, 276), (290, 276), (256, 236)], fill=INK, width=10)
    # Little brown feet
    d.rounded_rectangle([186, 396, 234, 434], radius=12, fill=ORANGE, outline=INK, width=8)
    d.rounded_rectangle([278, 396, 326, 434], radius=12, fill=ORANGE, outline=INK, width=8)
    # Joy sparkles
    for sx, sy, col in [(102, 118, YELLOW), (412, 118, YELLOW)]:
        d.polygon([(sx, sy - 26), (sx + 8, sy - 8), (sx + 26, sy), (sx + 8, sy + 8),
                   (sx, sy + 26), (sx - 8, sy + 8), (sx - 26, sy), (sx - 8, sy - 8)], fill=col)
    return add_sticker_rim(img, dark_px=8, white_px=12)


def draw_bug():
    img, d = new_canvas()
    # Legs (3 pairs)
    for y_off in (210, 285, 355):
        d.line([(90, y_off - 16), (170, y_off + 10)], fill=INK, width=20)
        d.line([(422, y_off - 16), (342, y_off + 10)], fill=INK, width=20)
    # Antennae
    d.line([(216, 130), (168, 70)], fill=INK, width=16)
    d.ellipse([148, 52, 186, 90], fill=YELLOW, outline=INK, width=8)
    d.line([(296, 130), (344, 70)], fill=INK, width=16)
    d.ellipse([326, 52, 364, 90], fill=YELLOW, outline=INK, width=8)
    # Shell body (vibrant red-orange ladybug/beetle)
    d.ellipse([132, 178, 380, 436], fill=RED, outline=INK, width=14)
    d.line([(256, 186), (256, 430)], fill=INK, width=12)
    # Cute spots
    for sx, sy, r in [(194, 274, 24), (318, 274, 24), (206, 358, 20), (306, 358, 20)]:
        d.ellipse([sx - r, sy - r, sx + r, sy + r], fill=INK)
    # Cute dark head + big googly eyes
    d.ellipse([172, 108, 340, 224], fill=INK)
    d.ellipse([196, 136, 248, 190], fill=WHITE)
    d.ellipse([264, 136, 316, 190], fill=WHITE)
    d.ellipse([212, 150, 238, 178], fill=INK)
    d.ellipse([274, 150, 300, 178], fill=INK)
    return add_sticker_rim(img, dark_px=8, white_px=12)


def draw_merge_conflict():
    img, d = new_canvas()
    # Two colliding branch arrows (Blue from left, Red from right)
    d.line([(74, 340), (156, 256), (230, 256)], fill=BLUE, width=44, joint="curve")
    d.polygon([(252, 256), (192, 198), (192, 314)], fill=BLUE)
    d.line([(438, 340), (356, 256), (282, 256)], fill=RED, width=44, joint="curve")
    d.polygon([(260, 256), (320, 198), (320, 314)], fill=RED)
    # Collision star burst in center!
    burst = []
    for i in range(16):
        ang = i * math.pi / 8.0
        r = 104 if i % 2 == 0 else 52
        burst.append((256 + math.cos(ang) * r, 232 + math.sin(ang) * r))
    d.polygon(burst, fill=YELLOW, outline=INK)
    d.line(burst + [burst[0]], fill=INK, width=10)
    # Surprised "!" inside burst
    d.rounded_rectangle([242, 176, 270, 242], radius=10, fill=INK)
    d.ellipse([241, 254, 271, 284], fill=INK)
    # Branch nodes at bottom ends
    d.ellipse([48, 316, 104, 372], fill=BLUE_L, outline=INK, width=10)
    d.ellipse([408, 316, 464, 372], fill=RED_L, outline=INK, width=10)
    return add_sticker_rim(img, dark_px=8, white_px=12)


def draw_ship_it():
    img, d = new_canvas()
    # Flame tail at bottom-left
    d.polygon([(148, 364), (72, 444), (174, 418), (118, 462), (218, 384)], fill=ORANGE, outline=INK)
    d.polygon([(156, 356), (112, 412), (188, 378)], fill=YELLOW)
    # Red fins
    d.polygon([(142, 258), (94, 344), (188, 320)], fill=RED, outline=INK)
    d.polygon([(256, 368), (168, 418), (192, 326)], fill=RED, outline=INK)
    # Rocket body (tilted 45 deg top-right)
    rocket_pts = [(164, 348), (194, 240), (318, 114), (424, 88), (398, 194), (272, 318)]
    d.polygon(rocket_pts, fill=WHITE, outline=INK)
    d.line(rocket_pts + [rocket_pts[0]], fill=INK, width=12)
    # Red nose cone
    d.polygon([(318, 114), (424, 88), (398, 194)], fill=RED, outline=INK)
    d.line([(318, 114), (424, 88), (398, 194), (318, 114)], fill=INK, width=10)
    # Blue porthole window
    d.ellipse([246, 194, 318, 266], fill=BLUE, outline=INK, width=12)
    d.ellipse([264, 210, 286, 232], fill=CYAN_L)
    return add_sticker_rim(img, dark_px=8, white_px=12)


def draw_lgtm():
    img, d = new_canvas()
    # Green approval seal badge
    d.rounded_rectangle([54, 96, 458, 416], radius=68, fill=GREEN, outline=INK, width=14)
    # Top highlight band
    d.rounded_rectangle([78, 116, 434, 198], radius=44, fill=GREEN_L)
    # Bold checkmark at top center
    d.line([(194, 192), (240, 238), (324, 146)], fill=WHITE, width=28, joint="curve")
    # Crisp "LGTM" text
    font = load_font(96, pixel=False)
    bbox = d.textbbox((0, 0), "LGTM", font=font)
    tw = bbox[2] - bbox[0]
    tx = (S - tw) // 2
    ty = 266
    for ox, oy in [(-4, 0), (4, 0), (0, -4), (0, 4), (4, 6)]:
        d.text((tx + ox, ty + oy), "LGTM", font=font, fill=INK)
    d.text((tx, ty), "LGTM", font=font, fill=WHITE)
    return add_sticker_rim(img, dark_px=8, white_px=12)


def draw_fire():
    img, d = new_canvas()
    # Outer vibrant orange-red flame
    outer = [
        (256, 56), (314, 152), (356, 116), (392, 238), (402, 326),
        (352, 418), (256, 448), (160, 418), (110, 326), (126, 224),
        (172, 142), (206, 178)
    ]
    d.polygon(outer, fill=ORANGE, outline=INK)
    d.line(outer + [outer[0]], fill=INK, width=12)
    # Mid golden flame
    mid = [
        (256, 146), (322, 250), (344, 336), (308, 408), (256, 428),
        (204, 408), (168, 336), (190, 250)
    ]
    d.polygon(mid, fill=YELLOW)
    # Hot cream core
    d.ellipse([206, 294, 306, 414], fill=CREAM)
    return add_sticker_rim(img, dark_px=8, white_px=12)


def draw_gg():
    img, d = new_canvas()
    # Blue star-shield badge with golden border
    d.rounded_rectangle([54, 102, 458, 410], radius=72, fill=BLUE, outline=YELLOW, width=22)
    d.rounded_rectangle([54, 102, 458, 410], radius=72, outline=INK, width=10)
    # Crown/stars at top
    for sx, sy, r in [(176, 104, 24), (256, 82, 32), (336, 104, 24)]:
        d.ellipse([sx - r, sy - r, sx + r, sy + r], fill=YELLOW, outline=INK, width=8)
    # Bold "GG"
    font = load_font(154, pixel=False)
    bbox = d.textbbox((0, 0), "GG", font=font)
    tw, th = bbox[2] - bbox[0], bbox[3] - bbox[1]
    tx = (S - tw) // 2
    ty = 166
    for ox, oy in [(-5, 0), (5, 0), (0, -5), (0, 5), (6, 8)]:
        d.text((tx + ox, ty + oy), "GG", font=font, fill=INK)
    d.text((tx, ty), "GG", font=font, fill=WHITE)
    return add_sticker_rim(img, dark_px=8, white_px=12)


def draw_thinking():
    img, d = new_canvas()
    # Yellow face shifted slightly left to leave room for bold "?"
    d.ellipse([66, 112, 370, 416], fill=YELLOW, outline=INK, width=14)
    # Raised eyebrow + skeptical eyebrow
    d.arc([118, 174, 194, 224], start=195, end=340, fill=INK, width=14)
    d.line([(244, 200), (314, 192)], fill=INK, width=14)
    # Eyes looking up-right
    d.ellipse([142, 218, 182, 260], fill=INK)
    d.ellipse([256, 218, 296, 260], fill=INK)
    # Thinking mouth
    d.line([(178, 314), (264, 304)], fill=INK, width=14)
    # Hand on chin
    d.rounded_rectangle([120, 344, 232, 424], radius=26, fill=YELLOW_L, outline=INK, width=12)
    # Bold blue "?" on right
    font = load_font(176, pixel=False)
    for ox, oy in [(-5, 0), (5, 0), (0, -5), (0, 5)]:
        d.text((356 + ox, 76 + oy), "?", font=font, fill=INK)
    d.text((356, 76), "?", font=font, fill=BLUE)
    return add_sticker_rim(img, dark_px=8, white_px=12)


def draw_coffee():
    img, d = new_canvas()
    # Rising steam wisps
    for sx in (188, 246, 304):
        d.arc([sx - 24, 62, sx + 24, 134], start=110, end=270, fill=WHITE, width=14)
        d.arc([sx - 24, 114, sx + 24, 176], start=290, end=70, fill=WHITE, width=14)
    # Handle on right
    d.arc([314, 214, 444, 358], start=270, end=90, fill=INK, width=48)
    d.arc([314, 214, 444, 358], start=270, end=90, fill=CREAM, width=26)
    # Ceramic mug body
    d.rounded_rectangle([96, 184, 368, 434], radius=42, fill=CREAM, outline=INK, width=14)
    # Coffee surface ellipse at top
    d.ellipse([110, 172, 354, 232], fill=COFFEE, outline=INK, width=12)
    # GDG 4-color stripe band around mug
    band_y1, band_y2 = 296, 348
    segs = [(108, 170, BLUE), (170, 232, RED), (232, 294, YELLOW), (294, 356, GREEN)]
    for x1, x2, col in segs:
        d.rectangle([x1, band_y1, x2, band_y2], fill=col)
    d.line([(104, band_y1), (360, band_y1)], fill=INK, width=8)
    d.line([(104, band_y2), (360, band_y2)], fill=INK, width=8)
    return add_sticker_rim(img, dark_px=8, white_px=12)


EMOJIS = [
    ("gdg_heart", "GDG Kalbi", draw_gdg_heart),
    ("gdg_brackets", "Selam < >", draw_gdg_brackets),
    ("android_wave", "Android Selam", draw_android_wave),
    ("dash_happy", "Mutlu Dash", draw_dash_happy),
    ("bug", "Bug!", draw_bug),
    ("merge_conflict", "Merge Conflict", draw_merge_conflict),
    ("ship_it", "Yayınla!", draw_ship_it),
    ("lgtm", "LGTM", draw_lgtm),
    ("fire", "Alev", draw_fire),
    ("gg", "GG", draw_gg),
    ("thinking", "Düşünüyorum", draw_thinking),
    ("coffee", "Kahve", draw_coffee),
]


def main():
    index_data = []
    thumbs_128 = []

    for key, label, fn in EMOJIS:
        hi = fn()
        out_128 = hi.resize((128, 128), Image.Resampling.LANCZOS)
        out_path = os.path.join(EMOJI_DIR, f"{key}.png")
        out_128.save(out_path, "PNG", optimize=True)
        kb = os.path.getsize(out_path) / 1024.0
        print(f"[OK] {key}.png | 128x128 | {kb:.1f} KB")
        index_data.append({"key": key, "label": label})
        thumbs_128.append((key, label, out_128))

    index_path = os.path.join(EMOJI_DIR, "index.json")
    with open(index_path, "w", encoding="utf-8") as f:
        json.dump(index_data, f, ensure_ascii=False, indent=2)
        f.write("\n")
    print(f"[OK] {index_path} ({len(index_data)} entries)")

    # Build T-52-sheet.png preview (Light row + Dark row at 128px + 64px readability strip)
    W, H = 1660, 620
    sheet = Image.new("RGBA", (W, H), (248, 249, 250, 255))
    sd = ImageDraw.Draw(sheet)
    f_lbl = load_font(15, pixel=False)
    f_hdr = load_font(22, pixel=False)

    # Top half: Light background (#F8F9FA)
    sd.rectangle([0, 0, W, 310], fill=(248, 249, 250, 255))
    sd.text((24, 14), "T-52 GDG Emoji Seti — Açık Zemin (128px + 64px)", fill=INK, font=f_hdr)

    # Bottom half: Dark background (#141926)
    sd.rectangle([0, 310, W, 620], fill=(20, 25, 38, 255))
    sd.text((24, 324), "T-52 GDG Emoji Seti — Koyu Zemin (128px + 64px)", fill=WHITE, font=f_hdr)

    col_w = (W - 40) // 12
    for i, (key, label, im128) in enumerate(thumbs_128):
        x = 20 + i * col_w
        im64 = im128.resize((64, 64), Image.Resampling.LANCZOS)
        # Light
        sheet.alpha_composite(im128, (x, 52))
        sheet.alpha_composite(im64, (x + 32, 190))
        sd.text((x + 6, 266), key[:14], fill=(60, 64, 67, 255), font=f_lbl)
        # Dark
        sheet.alpha_composite(im128, (x, 362))
        sheet.alpha_composite(im64, (x + 32, 500))
        sd.text((x + 6, 576), key[:14], fill=(210, 218, 232, 255), font=f_lbl)

    sheet.convert("RGB").save(SHEET_OUT, "PNG")
    print(f"[OK] Preview sheet -> {SHEET_OUT}")


if __name__ == "__main__":
    main()
