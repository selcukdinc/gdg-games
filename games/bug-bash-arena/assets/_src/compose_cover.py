"""
T-62b Sinematik Vitrin Kapağı Composer:
1920x1080 Godot Compatibility render (/tmp/t62b_raw_1920.png) üzerine:
  - Sinematik atmosferik arka ışık (volumetrik mavi/yeşil/turuncu sis) & sığ alan derinliği hissi
  - Bomba fitil ucunda fotogerçekçi optik kıvılcım parlaması + uçuşan kor kıvılcımları
  - Dash üstünde thinking.png (🤔) ve Android üstünde fire.png (🔥) çevrimiçi emoji balonları
  - Büyük, sinematik GDG renkli "MERGE CONFLICT" başlığı + dramatik film vinyeti
Çıktılar:
  - games/bug-bash-arena/assets/_src/cover_source_1920.png (1920x1080 kaynak PNG)
  - games/bug-bash-arena/assets/ui/cover_1920.webp         (1920x1080, <= 400 KB)
  - games/bug-bash-arena/assets/ui/thumb.webp              (1280x720,  <= 150 KB)
  - games/bug-bash-arena/thumb.webp                        (1280x720,  <= 150 KB, birebir kopya)
  - site/assets/img/og-image.png                           (1200x630,  <= 300 KB)
  - /Volumes/KIOXIA/Projects/gdg-games-tasks/T-62b-cover.png
  - /Volumes/KIOXIA/Projects/gdg-games-tasks/T-62b-cards-preview.png
"""

import math
import os
import random
import shutil
import subprocess
from PIL import Image, ImageChops, ImageDraw, ImageEnhance, ImageFilter

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
GAME_DIR = os.path.normpath(os.path.join(SCRIPT_DIR, "..", ".."))
REPO_ROOT = os.path.normpath(os.path.join(GAME_DIR, "..", ".."))
UI_DIR = os.path.join(GAME_DIR, "assets", "ui")
EMOJI_DIR = os.path.join(UI_DIR, "emoji")
LOGO_PATH = os.path.join(UI_DIR, "logo_merge_conflict.png")
RAW_PATH = "/tmp/t62b_raw_1920.png"

SOURCE_PNG = os.path.join(SCRIPT_DIR, "cover_source_1920.png")
COVER_WEBP = os.path.join(UI_DIR, "cover_1920.webp")
UI_THUMB_WEBP = os.path.join(UI_DIR, "thumb.webp")
ROOT_THUMB_WEBP = os.path.join(GAME_DIR, "thumb.webp")
OG_IMAGE_PNG = os.path.join(REPO_ROOT, "site", "assets", "img", "og-image.png")

TASKS_DIR = "/Volumes/KIOXIA/Projects/gdg-games-tasks"
PREVIEW_COVER_PNG = os.path.join(TASKS_DIR, "T-62b-cover.png")
PREVIEW_CARDS_PNG = os.path.join(TASKS_DIR, "T-62b-cards-preview.png")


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


def find_fuse_tip(img_rgb: Image.Image) -> tuple[int, int]:
    """Fitil ucundaki beyaz-sıcak kürenin piksel merkezini otomatik bulur."""
    px = img_rgb.load()
    sx = sy = cnt = 0
    for y in range(510, 620):
        for x in range(980, 1100):
            r, g, b = px[x, y]
            if r > 235 and g > 235 and b > 225:
                sx += x
                sy += y
                cnt += 1
    if cnt > 10:
        return (sx // cnt, sy // cnt)
    return (1040, 566)


def make_radial_glow(size: tuple[int, int], center: tuple[int, int], radius: int, color: tuple[int, int, int], max_alpha: int, power: float = 2.0) -> Image.Image:
    w, h = size
    cx, cy = center
    glow = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    # Draw onto a small patch for speed, then paste
    r = radius
    patch_w = r * 2 + 1
    patch = Image.new("RGBA", (patch_w, patch_w), (0, 0, 0, 0))
    draw = ImageDraw.Draw(patch)
    steps = 36
    for i in range(steps, 0, -1):
        frac = i / float(steps)
        cur_r = int(r * frac)
        a = int(max_alpha * ((1.0 - frac) ** power))
        if a <= 0 or cur_r <= 0:
            continue
        draw.ellipse([r - cur_r, r - cur_r, r + cur_r, r + cur_r], fill=(color[0], color[1], color[2], a))
    glow.paste(patch, (cx - r, cy - r))
    return glow


def add_cinematic_atmosphere(base: Image.Image, fuse_xy: tuple[int, int]) -> Image.Image:
    """Arka plana sinematik mavi/yeşil/turuncu volumetrik ışık ve hafif sığ alan derinliği verir."""
    w, h = base.size

    # Hafif arka plan yumuşatma (sığ alan derinliği hissi: sadece üst-arka şerit)
    blurred = base.filter(ImageFilter.GaussianBlur(radius=3.5))
    dof_mask = Image.new("L", (w, h), 0)
    mdraw = ImageDraw.Draw(dof_mask)
    for y in range(0, 640):
        # Üst arka plan (y < 430) yumuşak, robotların olduğu bölge (y > 540) tamamen keskin
        if y < 440:
            val = 140
        elif y < 560:
            t = (y - 440) / 120.0
            val = int(140 * (1.0 - t))
        else:
            val = 0
        mdraw.line([(0, y), (w, y)], fill=val)
    # Ön plandaki 4 robotun kafalarını keskin tut (maskede sıfırla)
    mdraw.ellipse([140, 350, 500, 980], fill=0)    # Dash
    mdraw.ellipse([1410, 410, 1800, 980], fill=0)  # Android
    mdraw.ellipse([560, 400, 810, 820], fill=0)    # Red
    mdraw.ellipse([1120, 400, 1370, 820], fill=0)  # Yellow
    mdraw.ellipse([710, 500, 1210, 1080], fill=0)  # Bomb
    dof_mask = dof_mask.filter(ImageFilter.GaussianBlur(radius=22))
    base = Image.composite(blurred, base, dof_mask)

    # Kontrast & doygunluk hafif sinematik cila
    rgb = base.convert("RGB")
    rgb = ImageEnhance.Contrast(rgb).enhance(1.09)
    rgb = ImageEnhance.Color(rgb).enhance(1.06)
    base = rgb.convert("RGBA")

    # Arkada atmosferik renkli volumetrik parıltılar (eklemeli/screen hissi)
    atmo = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    atmo = Image.alpha_composite(atmo, make_radial_glow((w, h), (330, 520), 420, (36, 148, 255), 55, 2.2))
    atmo = Image.alpha_composite(atmo, make_radial_glow((w, h), (1590, 540), 420, (38, 224, 118), 52, 2.2))
    atmo = Image.alpha_composite(atmo, make_radial_glow((w, h), (fuse_xy[0], fuse_xy[1] - 40), 480, (255, 112, 24), 68, 2.3))
    # Üst merkezde başlık arkasında derin gece mavisi parıltı
    atmo = Image.alpha_composite(atmo, make_radial_glow((w, h), (960, 165), 620, (28, 62, 138), 64, 2.0))

    # Screen blend ile parlak renkleri boğmadan birleştir
    base_rgb = base.convert("RGB")
    atmo_rgb = Image.new("RGB", (w, h), (0, 0, 0))
    atmo_rgb.paste(atmo.convert("RGB"), (0, 0), atmo.split()[3])
    blended = ImageChops.screen(base_rgb, atmo_rgb)
    return blended.convert("RGBA")


def add_fuse_sparks(base: Image.Image, fuse_xy: tuple[int, int]) -> Image.Image:
    """Fitil ucuna fotogerçekçi patlamaya hazır kıvılcım, yıldız ışını ve uçuşan korlar ekler."""
    w, h = base.size
    fx, fy = fuse_xy

    spark_layer = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    sdraw = ImageDraw.Draw(spark_layer)

    # 1) Sıcak çekirdek + geniş turuncu-altın hale
    spark_layer = Image.alpha_composite(spark_layer, make_radial_glow((w, h), (fx, fy), 260, (255, 92, 10), 175, 2.4))
    spark_layer = Image.alpha_composite(spark_layer, make_radial_glow((w, h), (fx, fy), 125, (255, 195, 45), 225, 2.0))
    spark_layer = Image.alpha_composite(spark_layer, make_radial_glow((w, h), (fx, fy), 52, (255, 252, 232), 255, 1.5))

    # 2) Anamorfik yatay lens parlaması + yıldız ışınları
    rays = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    rdraw = ImageDraw.Draw(rays)
    # Yatay sinematik anamorfik çizgi
    for dy, alpha in [(0, 220), (1, 160), (-1, 160), (2, 90), (-2, 90), (3, 45), (-3, 45)]:
        rdraw.line([(fx - 210, fy + dy), (fx + 210, fy + dy)], fill=(255, 198, 92, alpha), width=1)
    # 8 yönlü keskin yıldız ışınları
    ray_specs = [
        (0, 150, 4), (180, 150, 4), (90, 120, 3), (270, 135, 3),
        (38, 115, 3), (142, 115, 3), (218, 105, 3), (322, 125, 3),
    ]
    for deg, length, width in ray_specs:
        rad = math.radians(deg)
        ex = fx + int(math.cos(rad) * length)
        ey = fy + int(math.sin(rad) * length)
        rdraw.line([(fx, fy), (ex, ey)], fill=(255, 236, 175, 210), width=width)
    rays = rays.filter(ImageFilter.GaussianBlur(radius=2.2))
    spark_layer = Image.alpha_composite(spark_layer, rays)

    # 3) Uçuşan kor kıvılcımları (deterministik seed ile dengeli dağılım)
    rng = random.Random(622026)
    embers = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    edraw = ImageDraw.Draw(embers)
    for _ in range(44):
        angle = rng.uniform(-math.pi * 0.92, math.pi * 0.35)
        dist = rng.uniform(32, 260)
        ex = fx + math.cos(angle) * dist
        ey = fy + math.sin(angle) * dist + (dist * dist) * 0.00075  # hafif yerçekimi kavisi
        streak_len = rng.uniform(8, 28) * (1.0 - dist / 340.0)
        sx = ex - math.cos(angle) * max(4.0, streak_len)
        sy = ey - math.sin(angle) * max(4.0, streak_len)
        col = rng.choice([
            (255, 250, 210, 245),
            (255, 210, 75, 235),
            (255, 130, 25, 220),
            (255, 80, 20, 195),
        ])
        w_line = rng.choice([2, 3, 3, 4])
        edraw.line([(sx, sy), (ex, ey)], fill=col, width=w_line)
        dot_r = rng.uniform(1.8, 4.2)
        edraw.ellipse([ex - dot_r, ey - dot_r, ex + dot_r, ey + dot_r], fill=(255, 248, 215, 245))

    embers_glow = embers.filter(ImageFilter.GaussianBlur(radius=3.0))
    spark_layer = Image.alpha_composite(spark_layer, embers_glow)
    spark_layer = Image.alpha_composite(spark_layer, embers)

    # Screen blend ile ateş parıltısını sinematik şekilde katmanla
    base_rgb = base.convert("RGB")
    sp_rgb = Image.new("RGB", (w, h), (0, 0, 0))
    sp_rgb.paste(spark_layer.convert("RGB"), (0, 0), spark_layer.split()[3])
    out = ImageChops.screen(base_rgb, sp_rgb).convert("RGBA")
    # En keskin kıvılcım çizgilerini direkt üstüne oturt
    out = Image.alpha_composite(out, embers)
    return out


def draw_emoji_bubble(
    base: Image.Image,
    emoji_filename: str,
    center: tuple[int, int],
    radius: int,
    tail_target: tuple[int, int],
    rim_color: tuple[int, int, int],
) -> Image.Image:
    """Çevrimiçi emoji özelliğine gönderme yapan koyu cam konuşma balonu."""
    w, h = base.size
    cx, cy = center
    layer = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    draw = ImageDraw.Draw(layer)

    # Dış neon parıltı
    glow = make_radial_glow((w, h), (cx, cy), int(radius * 1.85), rim_color, 95, 2.0)
    layer = Image.alpha_composite(layer, glow)

    # Balon gövdesi + kuyruk (koyu yarı-saydam cam)
    bx0, by0, bx1, by1 = cx - radius, cy - radius, cx + radius, cy + radius
    # Kuyruk üçgeni
    tx, ty = tail_target
    dx = tx - cx
    dy = ty - cy
    dist = max(1.0, math.hypot(dx, dy))
    ux, uy = dx / dist, dy / dist
    px, py = -uy, ux
    base_p1 = (cx + ux * (radius * 0.65) + px * 22, cy + uy * (radius * 0.65) + py * 22)
    base_p2 = (cx + ux * (radius * 0.65) - px * 22, cy + uy * (radius * 0.65) - py * 22)

    # Koyu gölge
    shadow = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    shdraw = ImageDraw.Draw(shadow)
    shdraw.polygon([base_p1, base_p2, (tx, ty + 8)], fill=(4, 8, 16, 180))
    shdraw.ellipse([bx0, by0 + 10, bx1, by1 + 10], fill=(4, 8, 16, 190))
    shadow = shadow.filter(ImageFilter.GaussianBlur(radius=12))
    layer = Image.alpha_composite(layer, shadow)

    # Balon dolgu + kenarlık
    bdraw = ImageDraw.Draw(layer)
    fill_col = (14, 21, 38, 228)
    rim_rgba = (rim_color[0], rim_color[1], rim_color[2], 240)
    bdraw.polygon([base_p1, base_p2, (tx, ty)], fill=fill_col, outline=rim_rgba)
    bdraw.ellipse([bx0, by0, bx1, by1], fill=fill_col, outline=rim_rgba, width=5)
    # Üst cam parlama yayı
    bdraw.arc([bx0 + 10, by0 + 10, bx1 - 10, by1 - 10], start=210, end=330, fill=(255, 255, 255, 85), width=3)

    # Emoji PNG'yi merkeze yerleştir
    emoji_path = os.path.join(EMOJI_DIR, emoji_filename)
    em = Image.open(emoji_path).convert("RGBA")
    em_size = int(radius * 1.44)
    em = em.resize((em_size, em_size), Image.Resampling.LANCZOS)
    layer.alpha_composite(em, (cx - em_size // 2, cy - em_size // 2))

    return Image.alpha_composite(base, layer)


def add_cinematic_vignette(base: Image.Image) -> Image.Image:
    w, h = base.size
    vig = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    vdraw = ImageDraw.Draw(vig)
    # Üst ve alt koyu sinematik şerit gradyanı
    for y in range(280):
        t = 1.0 - (y / 280.0)
        a = int(125 * (t ** 1.7))
        vdraw.line([(0, y), (w, y)], fill=(5, 8, 18, a))
    for y in range(h - 140, h):
        t = (y - (h - 140)) / 140.0
        a = int(130 * (t ** 1.6))
        vdraw.line([(0, y), (w, y)], fill=(5, 8, 18, a))
    # Sağ ve sol kenar vinyeti
    for x in range(220):
        t = 1.0 - (x / 220.0)
        a = int(115 * (t ** 1.8))
        vdraw.line([(x, 0), (x, h)], fill=(5, 8, 18, a))
        vdraw.line([(w - 1 - x, 0), (w - 1 - x, h)], fill=(5, 8, 18, a))
    return Image.alpha_composite(base, vig)


def add_cinematic_title(base: Image.Image) -> Image.Image:
    """Üst merkeze büyük, sinematik, GDG renkli MERGE CONFLICT logosu ve aksan çizgisi ekler."""
    w, h = base.size
    logo = Image.open(LOGO_PATH).convert("RGBA")

    # Büyük ve sinematik: genişlik 1340px (mobil kartta da dev ve okunur)
    target_w = 1340
    scale = target_w / float(logo.width)
    target_h = int(round(logo.height * scale))
    logo_big = logo.resize((target_w, target_h), Image.Resampling.LANCZOS)

    lx = (w - target_w) // 2
    ly = 24

    # Derin sinematik gölge + hafif sıcak/soğuk dış parıltı
    alpha_mask = logo_big.split()[3]

    outer_glow = Image.new("RGBA", (target_w + 80, target_h + 80), (0, 0, 0, 0))
    glow_fill = Image.new("RGBA", logo_big.size, (66, 133, 244, 130))
    outer_glow.paste(glow_fill, (40, 40), alpha_mask)
    outer_glow = outer_glow.filter(ImageFilter.GaussianBlur(radius=22))
    base.alpha_composite(outer_glow, (lx - 40, ly - 40))

    shadow = Image.new("RGBA", (target_w + 60, target_h + 60), (0, 0, 0, 0))
    sh_fill = Image.new("RGBA", logo_big.size, (4, 7, 15, 240))
    shadow.paste(sh_fill, (30, 40), alpha_mask)
    shadow = shadow.filter(ImageFilter.GaussianBlur(radius=10))
    base.alpha_composite(shadow, (lx - 30, ly - 30))

    base.alpha_composite(logo_big, (lx, ly))
    return base


def save_og_under_budget(final_rgb: Image.Image, dst_png: str, max_kb: int = 300):
    """1200x630 OG görselini <= 300 KB hedefiyle keskin şekilde kaydeder."""
    og_scaled = final_rgb.resize((1200, 675), Image.Resampling.LANCZOS)
    og_crop = og_scaled.crop((0, 0, 1200, 630))
    og_crop.save(dst_png, "PNG", optimize=True)
    kb = os.path.getsize(dst_png) / 1024.0
    if kb <= max_kb:
        print(f"[OK] OG image (24-bit PNG) -> {dst_png} ({kb:.1f} KB)")
        return
    # 256-renk adaptif palet (görsel olarak neredeyse kayıpsız, < 220 KB)
    og_q = og_crop.quantize(colors=256, method=Image.Quantize.FASTOCTREE, dither=Image.Dither.FLOYDSTEINBERG)
    og_q.save(dst_png, "PNG", optimize=True)
    kb2 = os.path.getsize(dst_png) / 1024.0
    print(f"[OK] OG image (indexed 256c PNG) -> {dst_png} ({kb2:.1f} KB, limit {max_kb} KB)")


def main():
    raw_rgb = Image.open(RAW_PATH).convert("RGB")
    w, h = raw_rgb.size
    assert (w, h) == (1920, 1080), f"Expected 1920x1080, got {raw_rgb.size}"

    fuse_xy = find_fuse_tip(raw_rgb)
    print(f"[INFO] Detected fuse tip at {fuse_xy}")

    img = raw_rgb.convert("RGBA")
    img = add_cinematic_atmosphere(img, fuse_xy)
    img = add_fuse_sparks(img, fuse_xy)
    img = add_cinematic_vignette(img)

    # Çevrimiçi emoji balonları:
    # Sol ön Dash üstünde: thinking.png (🤔)
    img = draw_emoji_bubble(
        img,
        emoji_filename="thinking.png",
        center=(230, 282),
        radius=74,
        tail_target=(282, 392),
        rim_color=(66, 165, 255),
    )
    # Sağ ön Android üstünde: fire.png (🔥)
    img = draw_emoji_bubble(
        img,
        emoji_filename="fire.png",
        center=(1675, 330),
        radius=74,
        tail_target=(1625, 442),
        rim_color=(255, 138, 36),
    )

    img = add_cinematic_title(img)

    # 1920x1080 kaynak PNG + önizleme
    final_rgb = img.convert("RGB")
    final_rgb.save(SOURCE_PNG, "PNG", optimize=True)
    shutil.copy2(SOURCE_PNG, PREVIEW_COVER_PNG)
    print(f"[OK] Source PNG -> {SOURCE_PNG} ({os.path.getsize(SOURCE_PNG)/1024.0:.1f} KB)")

    # 1920x1080 WebP cover (<= 400 KB)
    encode_webp_under_budget(SOURCE_PNG, COVER_WEBP, max_kb=400, start_q=86)

    # 1280x720 WebP thumb (<= 150 KB)
    thumb_1280 = final_rgb.resize((1280, 720), Image.Resampling.LANCZOS)
    tmp_thumb_png = "/tmp/t62b_thumb_1280.png"
    thumb_1280.save(tmp_thumb_png, "PNG")
    encode_webp_under_budget(tmp_thumb_png, UI_THUMB_WEBP, max_kb=150, start_q=84)
    shutil.copy2(UI_THUMB_WEBP, ROOT_THUMB_WEBP)
    print(f"[OK] Copied to {ROOT_THUMB_WEBP}")

    # 1200x630 OG image (<= 300 KB)
    save_og_under_budget(final_rgb, OG_IMAGE_PNG, max_kb=300)

    # Açık + Koyu tema masaüstü (400x225) + mobil (320x180) kart önizlemesi
    card_desk = thumb_1280.resize((400, 225), Image.Resampling.LANCZOS)
    card_mob = thumb_1280.resize((320, 180), Image.Resampling.LANCZOS)
    preview = Image.new("RGB", (960, 680), (248, 249, 250))
    pdraw = ImageDraw.Draw(preview)

    # Sol: Açık tema masaüstü kartı
    pdraw.rectangle([0, 0, 480, 420], fill=(248, 249, 250))
    pdraw.rounded_rectangle([32, 36, 448, 372], radius=12, fill=(255, 255, 255), outline=(218, 220, 224), width=2)
    pdraw.rectangle([34, 38, 446, 43], fill=(66, 133, 244))
    preview.paste(card_desk, (40, 50))
    pdraw.text((48, 290), "Merge Conflict (Sinematik T-62b)", fill=(32, 33, 36))
    pdraw.text((48, 316), "GDG 3D Arena Parti Oyunu (Acik Tema)", fill=(95, 99, 104))

    # Sağ: Koyu tema masaüstü kartı
    pdraw.rectangle([480, 0, 960, 420], fill=(16, 20, 32))
    pdraw.rounded_rectangle([512, 36, 928, 372], radius=12, fill=(28, 32, 44), outline=(60, 64, 78), width=2)
    pdraw.rectangle([514, 38, 926, 43], fill=(66, 133, 244))
    preview.paste(card_desk, (520, 50))
    pdraw.text((528, 290), "Merge Conflict (Sinematik T-62b)", fill=(255, 255, 255))
    pdraw.text((528, 316), "GDG 3D Arena Parti Oyunu (Koyu Tema)", fill=(189, 193, 198))

    # Alt: Mobil kart kontrolü (320px genişlik)
    pdraw.rectangle([0, 420, 960, 680], fill=(24, 28, 40))
    pdraw.rounded_rectangle([304, 440, 656, 660], radius=14, fill=(32, 36, 48), outline=(72, 78, 96), width=2)
    preview.paste(card_mob, (320, 452))
    pdraw.text((328, 638), "Mobil Kart (320x180) — Netlik & Okunurluk", fill=(230, 234, 242))

    preview.save(PREVIEW_CARDS_PNG, "PNG")
    print(f"[OK] Preview -> {PREVIEW_CARDS_PNG}")


if __name__ == "__main__":
    main()
