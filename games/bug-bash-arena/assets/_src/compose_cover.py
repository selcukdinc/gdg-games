"""
T-62 Cover Composer:
Composite logo_merge_conflict.png onto the 1920x1080 Godot Compatibility render
(Dash + Android hero scene) and export:
  - games/bug-bash-arena/assets/_src/cover_source_1920.png (source PNG in repo)
  - games/bug-bash-arena/assets/ui/cover_1920.webp         (1920x1080, <= 400 KB)
  - games/bug-bash-arena/assets/ui/thumb.webp              (1280x720,  <= 150 KB)
  - games/bug-bash-arena/thumb.webp                        (1280x720,  <= 150 KB, identical copy)
  - site/assets/img/og-image.png                           (1200x630 OG share image)
  - /Volumes/KIOXIA/Projects/gdg-games-tasks/T-62-preview.png (desktop + mobile card check)
"""

import os
import shutil
import subprocess
from PIL import Image, ImageDraw, ImageFilter

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
GAME_DIR = os.path.normpath(os.path.join(SCRIPT_DIR, "..", ".."))
REPO_ROOT = os.path.normpath(os.path.join(GAME_DIR, "..", ".."))
UI_DIR = os.path.join(GAME_DIR, "assets", "ui")
LOGO_PATH = os.path.join(UI_DIR, "logo_merge_conflict.png")
RAW_PATH = "/tmp/t62_raw_1920.png"

SOURCE_PNG = os.path.join(SCRIPT_DIR, "cover_source_1920.png")
COVER_WEBP = os.path.join(UI_DIR, "cover_1920.webp")
UI_THUMB_WEBP = os.path.join(UI_DIR, "thumb.webp")
ROOT_THUMB_WEBP = os.path.join(GAME_DIR, "thumb.webp")
OG_IMAGE_PNG = os.path.join(REPO_ROOT, "site", "assets", "img", "og-image.png")

TASKS_DIR = "/Volumes/KIOXIA/Projects/gdg-games-tasks"
PREVIEW_COVER_PNG = os.path.join(TASKS_DIR, "T-62-cover.png")
PREVIEW_CARDS_PNG = os.path.join(TASKS_DIR, "T-62-cards-preview.png")


def encode_webp_under_budget(src_png: str, dst_webp: str, max_kb: int, start_q: int = 86):
    for q in range(start_q, 45, -4):
        subprocess.run(
            ["cwebp", "-q", str(q), "-m", "6", src_png, "-o", dst_webp],
            check=True,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
        kb = os.path.getsize(dst_webp) / 1024.0
        if kb <= max_kb:
            print(f"[OK] {dst_webp} | q={q} | {kb:.1f} KB (limit {max_kb} KB)")
            return kb
    raise RuntimeError(f"Could not encode {dst_webp} under {max_kb} KB")


def main():
    base = Image.open(RAW_PATH).convert("RGBA")
    w, h = base.size
    assert (w, h) == (1920, 1080), f"Expected 1920x1080, got {base.size}"

    # Subtle top gradient scrim behind Merge Conflict logo + gentle bottom edge framing
    scrim = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    draw = ImageDraw.Draw(scrim)
    scrim_h = 330
    for y in range(scrim_h):
        t = 1.0 - (y / float(scrim_h))
        alpha = int(115 * (t ** 1.6))
        draw.line([(0, y), (w, y)], fill=(18, 22, 32, alpha))
    for y in range(h - 85, h):
        t = (y - (h - 85)) / 85.0
        alpha = int(70 * (t ** 1.8))
        draw.line([(0, y), (w, y)], fill=(18, 22, 32, alpha))
    base = Image.alpha_composite(base, scrim)

    # Composite crisp logo_merge_conflict.png at top center
    logo = Image.open(LOGO_PATH).convert("RGBA")
    target_logo_w = 1160
    scale = target_logo_w / float(logo.width)
    target_logo_h = int(round(logo.height * scale))
    logo_resized = logo.resize((target_logo_w, target_logo_h), Image.Resampling.LANCZOS)

    shadow = Image.new("RGBA", (target_logo_w + 40, target_logo_h + 40), (0, 0, 0, 0))
    alpha_mask = logo_resized.split()[3]
    shadow_fill = Image.new("RGBA", logo_resized.size, (14, 18, 26, 185))
    shadow.paste(shadow_fill, (20, 26), alpha_mask)
    shadow = shadow.filter(ImageFilter.GaussianBlur(radius=10))

    lx = (w - target_logo_w) // 2
    ly = 20
    base.alpha_composite(shadow, (lx - 20, ly - 20))
    base.alpha_composite(logo_resized, (lx, ly))

    # Save 1920x1080 source PNG in repo + preview copy
    final_rgb = base.convert("RGB")
    final_rgb.save(SOURCE_PNG, "PNG", optimize=True)
    shutil.copy2(SOURCE_PNG, PREVIEW_COVER_PNG)
    print(f"[OK] Source PNG -> {SOURCE_PNG} ({os.path.getsize(SOURCE_PNG)/1024.0:.1f} KB)")

    # Encode 1920x1080 WebP cover (<= 400 KB)
    encode_webp_under_budget(SOURCE_PNG, COVER_WEBP, max_kb=400, start_q=86)

    # Encode 1280x720 WebP thumbnail (<= 150 KB, >3x sharp on mobile cards)
    thumb_1280 = final_rgb.resize((1280, 720), Image.Resampling.LANCZOS)
    tmp_thumb_png = "/tmp/t62_thumb_1280.png"
    thumb_1280.save(tmp_thumb_png, "PNG")
    encode_webp_under_budget(tmp_thumb_png, UI_THUMB_WEBP, max_kb=150, start_q=84)
    shutil.copy2(UI_THUMB_WEBP, ROOT_THUMB_WEBP)
    print(f"[OK] Copied to {ROOT_THUMB_WEBP}")

    # Export 1200x630 OG image (center crop 1200x675 -> 1200x630 keeping top logo intact)
    og_scaled = final_rgb.resize((1200, 675), Image.Resampling.LANCZOS)
    og_crop = og_scaled.crop((0, 0, 1200, 630))
    og_crop.save(OG_IMAGE_PNG, "PNG", optimize=True)
    print(f"[OK] OG image -> {OG_IMAGE_PNG} ({os.path.getsize(OG_IMAGE_PNG)/1024.0:.1f} KB)")

    # Light + Dark showcase card preview (400x225 desktop + 340x191 mobile check)
    card_img = thumb_1280.resize((400, 225), Image.Resampling.LANCZOS)
    preview = Image.new("RGB", (960, 420), (248, 249, 250))
    pdraw = ImageDraw.Draw(preview)
    pdraw.rectangle([0, 0, 480, 420], fill=(248, 249, 250))
    pdraw.rounded_rectangle([32, 42, 448, 378], radius=12, fill=(255, 255, 255), outline=(218, 220, 224), width=2)
    pdraw.rectangle([34, 44, 446, 49], fill=(66, 133, 244))
    preview.paste(card_img, (40, 56))
    pdraw.text((48, 296), "Merge Conflict (v1.1 — Dash + Android)", fill=(32, 33, 36))
    pdraw.text((48, 322), "GDG 3D Arena Parti Oyunu (Acik Tema)", fill=(95, 99, 104))

    pdraw.rectangle([480, 0, 960, 420], fill=(20, 25, 38))
    pdraw.rounded_rectangle([512, 42, 928, 378], radius=12, fill=(32, 33, 36), outline=(60, 64, 67), width=2)
    pdraw.rectangle([514, 44, 926, 49], fill=(66, 133, 244))
    preview.paste(card_img, (520, 56))
    pdraw.text((528, 296), "Merge Conflict (v1.1 — Dash + Android)", fill=(255, 255, 255))
    pdraw.text((528, 322), "GDG 3D Arena Parti Oyunu (Koyu Tema)", fill=(189, 193, 198))
    preview.save(PREVIEW_CARDS_PNG, "PNG")
    print(f"[OK] Preview -> {PREVIEW_CARDS_PNG}")


if __name__ == "__main__":
    main()
