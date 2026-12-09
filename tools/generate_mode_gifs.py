#!/usr/bin/env python3
"""Generate crisp, lightweight animated GIFs for every v2.0 game mode & core feature,
plus compose the v2.0 cover image (thumb.webp & og-image.png).

Outputs:
  - site/assets/img/modes/mode_blackout.gif
  - site/assets/img/modes/mode_memory_leak.gif
  - site/assets/img/modes/mode_ddos_storm.gif
  - site/assets/img/modes/mode_sudden_death.gif
  - site/assets/img/modes/mode_overclock.gif
  - site/assets/img/modes/mode_loot_fiesta.gif
  - site/assets/img/modes/feature_combat.gif
  - games/bug-bash-arena/thumb.webp (from cover_v2_raw.png if present)
  - site/assets/img/og-image.png    (from cover_v2_raw.png if present)
"""

from __future__ import annotations

import math
import subprocess
import tempfile
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
MODES_DIR = ROOT / "site" / "assets" / "img" / "modes"
MODES_DIR.mkdir(parents=True, exist_ok=True)

W, H = 520, 320
COLS, ROWS = 9, 5
CELL = 46
OX = (W - COLS * CELL) // 2
OY = 62

FONT_BOLD_PATH = ROOT / "games" / "bug-bash-arena" / "assets" / "ui" / "fonts" / "Roboto-Bold.ttf"
FONT_REG_PATH = ROOT / "games" / "bug-bash-arena" / "assets" / "ui" / "fonts" / "Roboto-Regular.ttf"


def get_font(size: int, bold: bool = True) -> ImageFont.FreeTypeFont:
    p = FONT_BOLD_PATH if bold else FONT_REG_PATH
    if p.exists():
        return ImageFont.truetype(str(p), size)
    return ImageFont.load_default()


F_TITLE = get_font(18, True)
F_SUB = get_font(12, False)
F_BADGE = get_font(12, True)


def cell_rect(gx: float, gy: float, pad: int = 2) -> tuple[int, int, int, int]:
    x0 = int(OX + gx * CELL + pad)
    y0 = int(OY + gy * CELL + pad)
    return (x0, y0, x0 + CELL - 2 * pad, y0 + CELL - 2 * pad)


def cell_center(gx: float, gy: float) -> tuple[int, int]:
    return (int(OX + (gx + 0.5) * CELL), int(OY + (gy + 0.5) * CELL))


def base_frame(title: str, subtitle: str, accent: str, bg=(20, 24, 34), tile_a=(44, 52, 68), tile_b=(36, 43, 58)) -> tuple[Image.Image, ImageDraw.ImageDraw]:
    img = Image.new("RGBA", (W, H), (*bg, 255))
    dr = ImageDraw.Draw(img, "RGBA")
    # Header bar
    dr.rounded_rectangle([14, 10, W - 14, 52], radius=10, fill=(28, 34, 48, 240), outline=accent, width=2)
    dr.text((28, 16), title, font=F_TITLE, fill=(248, 250, 255, 255))
    dr.text((28, 36), subtitle, font=F_SUB, fill=(180, 195, 220, 255))
    # Board frame
    dr.rounded_rectangle([OX - 6, OY - 6, OX + COLS * CELL + 6, OY + ROWS * CELL + 6], radius=10, fill=(18, 22, 30, 255), outline=(66, 78, 102, 255), width=2)
    for y in range(ROWS):
        for x in range(COLS):
            c = tile_a if (x + y) % 2 == 0 else tile_b
            dr.rounded_rectangle(cell_rect(x, y, 2), radius=5, fill=(*c, 255))
    # Pillar walls
    for y in (1, 3):
        for x in (1, 3, 5, 7):
            dr.rounded_rectangle(cell_rect(x, y, 4), radius=6, fill=(58, 64, 78, 255), outline=(92, 100, 118, 255), width=2)
    return img, dr


def draw_crate(dr: ImageDraw.ImageDraw, gx: int, gy: int, gift: bool = False):
    r = cell_rect(gx, gy, 5)
    if gift:
        dr.rounded_rectangle(r, radius=6, fill=(215, 56, 41, 255), outline=(255, 213, 79, 255), width=2)
        cx, cy = cell_center(gx, gy)
        dr.rectangle([cx - 3, r[1], cx + 3, r[3]], fill=(255, 213, 79, 255))
        dr.rectangle([r[0], cy - 3, r[2], cy + 3], fill=(255, 213, 79, 255))
    else:
        dr.rounded_rectangle(r, radius=6, fill=(198, 148, 96, 255), outline=(140, 98, 56, 255), width=2)
        dr.line([r[0] + 6, r[1] + 6, r[2] - 6, r[3] - 6], fill=(140, 98, 56, 255), width=2)
        dr.line([r[2] - 6, r[1] + 6, r[0] + 6, r[3] - 6], fill=(140, 98, 56, 255), width=2)


def draw_player(dr: ImageDraw.ImageDraw, gx: float, gy: float, color: tuple[int, int, int], shield: bool = False):
    cx, cy = cell_center(gx, gy)
    if shield:
        dr.ellipse([cx - 20, cy - 20, cx + 20, cy + 20], outline=(110, 190, 255, 220), width=3)
    dr.ellipse([cx - 14, cy - 14, cx + 14, cy + 14], fill=(*color, 255), outline=(255, 255, 255, 230), width=2)
    dr.ellipse([cx - 6, cy - 4, cx - 2, cy], fill=(255, 255, 255, 255))
    dr.ellipse([cx + 2, cy - 4, cx + 6, cy], fill=(255, 255, 255, 255))


def draw_bomb(dr: ImageDraw.ImageDraw, gx: float, gy: float, pulse: float = 0.0, y_off: int = 0):
    cx, cy = cell_center(gx, gy)
    cy += y_off
    rad = int(11 + 3 * math.sin(pulse * 12.0))
    dr.ellipse([cx - rad, cy - rad, cx + rad, cy + rad], fill=(32, 36, 44, 255), outline=(255, 110, 30, 255), width=2)
    dr.ellipse([cx - 4, cy - 4, cx + 4, cy + 4], fill=(255, 195, 50, 255))


def draw_blast(dr: ImageDraw.ImageDraw, cells: list[tuple[int, int]], alpha: int = 230):
    for gx, gy in cells:
        r = cell_rect(gx, gy, 4)
        dr.rounded_rectangle(r, radius=8, fill=(255, 115, 20, alpha))
        r2 = cell_rect(gx, gy, 10)
        dr.rounded_rectangle(r2, radius=6, fill=(255, 238, 145, alpha))


def save_gif(frames: list[Image.Image], name: str, fps: int = 16) -> None:
    out_path = MODES_DIR / name
    with tempfile.TemporaryDirectory() as td:
        for i, im in enumerate(frames):
            im.convert("RGB").save(Path(td) / f"f_{i:03d}.png")
        pal = Path(td) / "pal.png"
        subprocess.run(
            ["ffmpeg", "-y", "-loglevel", "error", "-framerate", str(fps),
             "-i", f"{td}/f_%03d.png", "-vf", "palettegen=max_colors=96:stats_mode=diff", str(pal)],
            check=True,
        )
        subprocess.run(
            ["ffmpeg", "-y", "-loglevel", "error", "-framerate", str(fps),
             "-i", f"{td}/f_%03d.png", "-i", str(pal),
             "-lavfi", "paletteuse=dither=bayer:bayer_scale=3", str(out_path)],
            check=True,
        )
    kb = out_path.stat().st_size / 1024.0
    print(f"[GIF] {out_path.name:<24} | {len(frames)} frames | {kb:5.1f} KB")


def gen_blackout():
    frames = []
    N = 48
    for i in range(N):
        t = i / N
        img, dr = base_frame("Elektrik Kesintisi", "Yalnız kendi fenerin + kutu engeline duyarlı ses!", "#42A5F5")
        crates = [(4, 2), (5, 2)] if i < 28 else []
        for c in crates:
            draw_crate(dr, *c)
        px = 1.0 + 1.2 * math.sin(t * 2 * math.pi)
        py = 2.0
        draw_player(dr, px, py, (66, 165, 245))
        draw_player(dr, 7.5, 2.0, (234, 67, 53))
        if 20 <= i < 28:
            draw_bomb(dr, 6.0, 2.0, t)
        blast_on = 28 <= i < 36
        if blast_on:
            draw_blast(dr, [(6, 2), (5, 2), (7, 2), (6, 1), (6, 3)], 230)
            # Sound wave rings
            cx, cy = cell_center(6, 2)
            rad = (i - 28) * 26 + 18
            dr.ellipse([cx - rad, cy - rad, cx + rad, cy + rad], outline=(255, 210, 90, max(20, 210 - (i - 28) * 24)), width=3)

        # Darkness mask with lantern cutout around player + explosion flash
        mask = Image.new("RGBA", (W, H), (5, 8, 16, 238))
        md = ImageDraw.Draw(mask, "RGBA")
        # Keep header crisp
        md.rectangle([0, 0, W, 56], fill=(0, 0, 0, 0))
        pcx, pcy = cell_center(px, py)
        for r_step, a in [(96, 180), (76, 105), (56, 35), (40, 0)]:
            md.ellipse([pcx - r_step, pcy - r_step, pcx + r_step, pcy + r_step], fill=(12, 16, 24, a))
        if blast_on:
            bcx, bcy = cell_center(6, 2)
            for r_step, a in [(85, 165), (58, 70), (35, 0)]:
                md.ellipse([bcx - r_step, bcy - r_step, bcx + r_step, bcy + r_step], fill=(30, 16, 6, a))
        img = Image.alpha_composite(img, mask)
        dr2 = ImageDraw.Draw(img, "RGBA")
        lbl = "Kutu var: ses boguk" if i < 28 else "Kutu kirildi: ses ulasti!"
        dr2.rounded_rectangle([16, H - 30, 215, H - 8], radius=6, fill=(22, 28, 42, 230))
        dr2.text((24, H - 26), lbl, font=F_BADGE, fill=(130, 210, 255, 255))
        frames.append(img)
    save_gif(frames, "mode_blackout.gif")


def gen_memory_leak():
    frames = []
    N = 48
    pits = [(2, 2), (4, 2), (6, 2), (4, 0)]
    for i in range(N):
        img, dr = base_frame("Bellek Sizintisi", "Kirmizi yanip sonen kareler gecici bosluga acilir!", "#EA4335")
        phase = "warn" if 6 <= i < 22 else ("open" if 22 <= i < 40 else "safe")
        for gx, gy in pits:
            r = cell_rect(gx, gy, 3)
            if phase == "warn":
                a = int(95 + 135 * abs(math.sin(i * 0.65)))
                dr.rounded_rectangle(r, radius=5, fill=(255, 32, 64, a), outline=(255, 90, 90, 255), width=2)
            elif phase == "open":
                dr.rounded_rectangle(r, radius=5, fill=(255, 87, 34, 240), outline=(255, 202, 40, 255), width=2)
                dr.rounded_rectangle(cell_rect(gx, gy, 10), radius=4, fill=(180, 30, 10, 255))
        # Blue player dodges safely from (2,2) -> (2,0)
        py = 2.0 if i < 10 else max(0.0, 2.0 - (i - 10) * 0.22)
        draw_player(dr, 2.0, py, (66, 165, 245))
        # Red player stays on (6,2) and falls when open
        if i < 24:
            draw_player(dr, 6.0, 2.0, (234, 67, 53))
        elif i < 32:
            cx, cy = cell_center(6, 2)
            s = max(2, 14 - (i - 24) * 2)
            dr.ellipse([cx - s, cy - s, cx + s, cy + s], fill=(234, 67, 53, 200))
        st_txt = "UYARI: Kirmizi kareler!" if phase == "warn" else ("ACILDI: Dusen elenir!" if phase == "open" else "Kareler geri kapandi")
        dr.rounded_rectangle([16, H - 30, 210, H - 8], radius=6, fill=(36, 20, 26, 235))
        dr.text((24, H - 26), st_txt, font=F_BADGE, fill=(255, 145, 130, 255))
        frames.append(img)
    save_gif(frames, "mode_memory_leak.gif")


def gen_ddos_storm():
    frames = []
    N = 48
    targets = [(2, 2), (4, 2), (6, 2)]
    for i in range(N):
        img, dr = base_frame("DDoS Firtinasi", "Kutular azalinca gokten rastgele bombalar yagar!", "#F9AB00")
        draw_crate(dr, 0, 0, gift=True)
        draw_crate(dr, 8, 4, gift=True)
        px = 0.2 + 0.8 * math.sin(i * 0.15)
        draw_player(dr, px, 4.0, (52, 168, 83))
        draw_player(dr, 8.0, 0.0, (249, 171, 0))
        if 4 <= i < 18:
            for tx, ty in targets:
                cx, cy = cell_center(tx, ty)
                rad = int(18 - (i - 4) * 0.6)
                dr.ellipse([cx - rad, cy - rad, cx + rad, cy + rad], outline=(255, 185, 30, 240), width=3)
        elif 18 <= i < 34:
            drop_y = max(0, int((23 - i) * 14)) if i < 23 else 0
            for tx, ty in targets:
                draw_bomb(dr, tx, ty, i / 12.0, y_off=-drop_y)
        elif 34 <= i < 44:
            for tx, ty in targets:
                draw_blast(dr, [(tx, ty), (tx - 1, ty), (tx + 1, ty), (tx, ty - 1), (tx, ty + 1)], 225)
        frames.append(img)
    save_gif(frames, "mode_ddos_storm.gif")


def gen_sudden_death():
    frames = []
    N = 44
    spiral = [(0,0),(1,0),(2,0),(3,0),(4,0),(5,0),(6,0),(7,0),(8,0),
              (8,1),(8,2),(8,3),(8,4),(7,4),(6,4),(5,4),(4,4),(3,4),(2,4),(1,4),(0,4),(0,3),(0,2),(0,1)]
    for i in range(N):
        img, dr = base_frame("Duvar Daralmasi (Sudden Death)", "Son 30 sn: sunucu kasalari sarmal olarak iner!", "#FF7043")
        k = min(len(spiral), int(i * 0.65))
        for gx, gy in spiral[:k]:
            dr.rounded_rectangle(cell_rect(gx, gy, 3), radius=5, fill=(72, 78, 92, 255), outline=(255, 90, 50, 230), width=2)
        draw_player(dr, 4.0 + 0.6 * math.cos(i * 0.25), 2.0, (66, 165, 245))
        draw_player(dr, 4.0 - 0.6 * math.cos(i * 0.25), 2.0, (234, 67, 53))
        frames.append(img)
    save_gif(frames, "mode_sudden_death.gif")


def gen_overclock():
    frames = []
    N = 40
    for i in range(N):
        t = i / N
        img, dr = base_frame("Overclock (Hizli Baslangic)", "+Hiz, 2 menzil ve 2 bomba ile dogrudan aksiyon!", "#00E5FF")
        px = 0.5 + 6.5 * abs(math.sin(t * math.pi))
        # Speed trail
        for tr in (1, 2, 3):
            tx = max(0.5, px - tr * 0.35)
            cx, cy = cell_center(tx, 2.0)
            dr.ellipse([cx - 10, cy - 10, cx + 10, cy + 10], fill=(0, 229, 255, 110 - tr * 25))
        draw_player(dr, px, 2.0, (66, 165, 245))
        if i >= 10:
            draw_bomb(dr, 2.0, 2.0, t)
        if i >= 18:
            draw_bomb(dr, 4.0, 2.0, t)
        if i >= 30:
            draw_blast(dr, [(2,2),(3,2),(4,2),(5,2),(6,2),(2,1),(2,3),(4,1),(4,3)], 225)
        frames.append(img)
    save_gif(frames, "mode_overclock.gif")


def gen_loot_fiesta():
    frames = []
    N = 44
    crates = [(2, 2), (4, 2), (6, 2), (4, 0), (4, 4)]
    perks = [((2, 2), (126, 224, 255), "R"), ((4, 2), (201, 160, 255), "B"),
             ((6, 2), (255, 225, 77), "S"), ((4, 0), (255, 154, 60), "F"), ((4, 4), (109, 255, 156), "P")]
    for i in range(N):
        img, dr = base_frame("Kaos Kutulari (Loot Fiesta)", "%80 guclendirme dusme orani ile tam kaos!", "#AB47BC")
        if i < 16:
            for c in crates:
                draw_crate(dr, *c, gift=True)
            draw_bomb(dr, 3.0, 2.0, i / 12.0)
        elif i < 24:
            draw_blast(dr, [(3,2),(2,2),(4,2),(5,2),(6,2),(4,1),(4,0),(4,3),(4,4)], 230)
        else:
            for (px, py), col, ch in perks:
                cx, cy = cell_center(px, py)
                bob = int(4 * math.sin(i * 0.4 + px))
                dr.ellipse([cx - 13, cy - 13 + bob, cx + 13, cy + 13 + bob], fill=(*col, 245), outline=(255, 255, 255, 255), width=2)
                dr.text((cx - 4, cy - 7 + bob), ch, font=F_BADGE, fill=(20, 24, 34, 255))
        draw_player(dr, 1.0, 2.0, (249, 171, 0))
        frames.append(img)
    save_gif(frames, "mode_loot_fiesta.gif")


def gen_feature_combat():
    frames = []
    N = 48
    for i in range(N):
        img, dr = base_frame("Bomba, Kutu Korumasi & Kalkan", "Kutu patlamayi emer, Firewall 1 patlamayi engeller!", "#34A853")
        if i < 24:
            draw_crate(dr, 4, 2)
        draw_player(dr, 5.0, 2.0, (52, 168, 83))   # Behind crate -> SAFE!
        draw_player(dr, 2.0, 4.0, (66, 165, 245), shield=(i < 26))  # Firewall absorbs blast!
        if i < 24:
            draw_bomb(dr, 2.0, 2.0, i / 12.0)
        elif i < 34:
            draw_blast(dr, [(2,2),(3,2),(1,2),(2,1),(2,3),(2,4)], 230)
            if 24 <= i < 30:
                cx, cy = cell_center(2, 4)
                r = 16 + (i - 24) * 4
                dr.ellipse([cx - r, cy - r, cx + r, cy + r], outline=(110, 210, 255, 230), width=3)
        lbl = "Kutu arkasi GUVENLI · Firewall kalkan aktif" if i >= 24 else "Bomba yerlestirildi..."
        dr.rounded_rectangle([16, H - 30, 320, H - 8], radius=6, fill=(20, 36, 28, 235))
        dr.text((24, H - 26), lbl, font=F_BADGE, fill=(130, 245, 165, 255))
        frames.append(img)
    save_gif(frames, "feature_combat.gif")


def compose_v2_cover():
    raw = ROOT / "games" / "bug-bash-arena" / "assets" / "_src" / "cover_v2_raw.png"
    if not raw.exists():
        print("WARN: cover_v2_raw.png missing, skipping cover compose")
        return
    im = Image.open(raw).convert("RGBA")
    grad = Image.new("RGBA", im.size, (0, 0, 0, 0))
    gdr = ImageDraw.Draw(grad, "RGBA")
    # Smooth transparent vignette gradient top & bottom (no hard edge!)
    for y in range(175):
        a = int(175 * ((1.0 - y / 175.0) ** 1.8))
        gdr.line([(0, y), (im.width, y)], fill=(12, 16, 28, a))
    for y in range(135):
        a = int(185 * ((y / 135.0) ** 1.8))
        gdr.line([(0, im.height - 135 + y), (im.width, im.height - 135 + y)], fill=(12, 16, 28, a))
    im = Image.alpha_composite(im, grad)
    dr = ImageDraw.Draw(im, "RGBA")

    f_big = get_font(62, True)
    f_tag = get_font(23, True)
    f_pill = get_font(20, True)

    title = "MERGE CONFLICT"
    bbox = dr.textbbox((0, 0), title, font=f_big)
    tw = bbox[2] - bbox[0]
    tx = (im.width - tw) // 2
    dr.text((tx + 4, 26), title, font=f_big, fill=(10, 14, 24, 220))
    dr.text((tx, 22), title, font=f_big, fill=(255, 255, 255, 255))

    # GDG 4-color accent bar under title
    bar_w = 340
    bx0 = (im.width - bar_w) // 2
    for idx, col in enumerate(["#4285F4", "#EA4335", "#F9AB00", "#34A853"]):
        dr.rounded_rectangle([bx0 + idx * 86, 96, bx0 + idx * 86 + 78, 104], radius=4, fill=col)

    # v2.0 badge pill top-right
    dr.rounded_rectangle([im.width - 175, 24, im.width - 26, 64], radius=20, fill=(66, 133, 244, 242))
    dr.text((im.width - 150, 32), "v2.0 YENİ!", font=f_pill, fill=(255, 255, 255, 255))

    # Bottom tagline
    sub = "4 Yeni Maskot  ·  Yılbaşı & Magma Haritaları  ·  Kombinlenebilir Modlar"
    sb = dr.textbbox((0, 0), sub, font=f_tag)
    sx = (im.width - (sb[2] - sb[0])) // 2
    dr.text((sx + 2, im.height - 54), sub, font=f_tag, fill=(10, 14, 24, 210))
    dr.text((sx, im.height - 56), sub, font=f_tag, fill=(235, 242, 255, 255))

    # Export thumb.webp (1280x720) & og-image.png (1200x630)
    thumb_path = ROOT / "games" / "bug-bash-arena" / "thumb.webp"
    im.convert("RGB").save(thumb_path, "WEBP", quality=88)
    print(f"[COVER] {thumb_path} ({thumb_path.stat().st_size / 1024:.1f} KB)")

    og = im.convert("RGB").resize((1200, 675), Image.Resampling.LANCZOS).crop((0, 22, 1200, 652))
    og_path = ROOT / "site" / "assets" / "img" / "og-image.png"
    og.save(og_path, "PNG", optimize=True)
    print(f"[OG]    {og_path} ({og_path.stat().st_size / 1024:.1f} KB)")


if __name__ == "__main__":
    gen_blackout()
    gen_memory_leak()
    gen_ddos_storm()
    gen_sudden_death()
    gen_overclock()
    gen_loot_fiesta()
    gen_feature_combat()
    compose_v2_cover()
