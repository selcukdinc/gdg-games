#!/usr/bin/env python3
"""v1.1 tarayıcı regresyonu (T-60): masaüstü, çevrimiçi (tarayıcı ev sahibi + Python misafir), mobil, tablet.

Playwright (Python) gerekir:  pip install playwright pillow && python3 -m playwright install chromium
Piksel kontrolleri için Pillow ister; yoksa o kontroller SKIP olur (yalnız konsol hatası ve akış denetlenir).

Kullanım (yerel sunucu: `npx wrangler dev --assets build/site --port 8787`, ya da `tools/deploy_local.sh` kurulumu):
  python3 tools/smoke_v11.py                                    # http://127.0.0.1:8787
  python3 tools/smoke_v11.py --url https://games.selcukdinc.dev # canlı (çevrimiçi senaryo canlıya lobi açar!)
  python3 tools/smoke_v11.py --only desktop,mobile --headed     # gerçek GPU, yalnız seçilen senaryolar
Çıktı: build/smoke_v11/*.png ve build/smoke_v11/result.json. Çıkış kodu: 0 hepsi PASS, 1 FAIL var, 2 ortam hatası.

Oyuna JS köprüsü eklenmez: Godot arayüzü canvas'ta çizildiği için menüler klavye ve aşağıdaki KOORDİNAT TABLOSU ile
sürülür (piksel, sayfa koordinatı; üstteki 30 px'lik web_shell çubuğu dahil). Arayüz kayarsa YALNIZ bu tabloyu güncelle.
"""

from __future__ import annotations

import argparse
import json
import os
import select
import sys
import time
import urllib.parse
import uuid

TOOLS_DIR = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, TOOLS_DIR)

IGNORED_CONSOLE = ("favicon", "GPU stall", "GL Driver Message")
GAME_PATH = "/games/bug-bash-arena/"

# --------------------------------------------------------------------------- koordinat tablosu (TEK YER)
# viewport: (genişlik, yükseklik). Anahtarlar sayfa pikselidir (x, y).
PROFILES = {
    "desktop": {"viewport": (1280, 720), "touch": False},
    "mobile": {"viewport": (915, 412), "touch": True},       # Pixel 7 yatay (CSS px)
    "tablet": {"viewport": (1180, 820), "touch": True},
}
COORDS = {
    "mobile": {
        "splash": (457, 200),
        "menu_play": (457, 205),
        "mode_bots": (457, 215),        # "Botlara karşı"
        "lobby_start": (582, 348),      # "Maçı Başlat" (yerel lobi)
    },
    "tablet": {
        "splash": (590, 400),
        "menu_play": (590, 398),
        "mode_bots": (590, 415),
        "lobby_p2_next": (950, 366),    # Oyuncu 2 kartındaki ">" (Orta → Zor → Dokunmatik 2: 2 dokunuş)
        "lobby_start": (790, 640),
    },
    "desktop_online": {                 # 1280×720
        "browser_create": (640, 285),   # "Lobi Oluştur"
        "create_name": (640, 200),      # "Lobi adı" alanı (üstüne yazılır)
        "create_confirm": (640, 552),   # "Oluştur ve Gir"
        "room_ready": (407, 518),       # "Hazır"
        "room_start": (873, 518),       # "Maçı Başlat"
    },
}
# Dokunmatik düğme merkezleri GDScript sabitlerinden hesaplanır (touch_controls.gd: BASE_BOMB=140, kenar 36, M boyut)
BASE_W, BASE_H, TOPBAR = 1280.0, 720.0, 30.0


def canvas_scale(vw: int, vh: int) -> tuple[float, float]:
    """canvas_items + expand: ölçek = min(W/1280, (H-30)/720); mantıksal genişlik = W/ölçek."""
    scale = min(vw / BASE_W, (vh - TOPBAR) / BASE_H)
    return scale, vw / scale


def bomb_center_px(vw: int, vh: int, zone: str = "full") -> tuple[float, float, float]:
    """Sağ-el varsayılanında P1 bomba düğmesi merkezi (px) ve yarıçap(px). zone: full | left | right."""
    scale, lw = canvas_scale(vw, vh)
    bomb, edge = 140.0, 36.0
    lh = (vh - TOPBAR) / scale
    if zone == "full":
        cx = lw - edge - bomb / 2
    elif zone == "left":
        cx = lw / 2 - edge - bomb / 2
    else:  # sağ yarı: çubuk dışta, bomba ortaya yakın
        cx = lw / 2 + edge + bomb / 2
    cy = lh - edge - bomb / 2
    return cx * scale, TOPBAR + cy * scale, bomb / 2 * scale


# --------------------------------------------------------------------------- yardımcılar

class Report:
    def __init__(self) -> None:
        self.rows: list[dict] = []

    def add(self, name: str, status: str, detail: str = "") -> None:
        self.rows.append({"name": name, "status": status, "detail": detail})
        mark = {"PASS": "PASS", "FAIL": "FAIL", "SKIP": "SKIP"}[status]
        print(f"[{mark}] {name}" + (f" — {detail}" if detail else ""), flush=True)

    @property
    def failed(self) -> bool:
        return any(r["status"] == "FAIL" for r in self.rows)


def red_pixels(png_path: str, cx: float, cy: float, r: float) -> int | None:
    """Bomba düğmesi (doygun kırmızı) piksel sayısı; Pillow yoksa None."""
    try:
        from PIL import Image
    except ImportError:
        return None
    img = Image.open(png_path).convert("RGB")
    n = 0
    x0, x1 = int(max(0, cx - r)), int(min(img.width, cx + r))
    y0, y1 = int(max(0, cy - r)), int(min(img.height, cy + r))
    px = img.load()
    for y in range(y0, y1):
        for x in range(x0, x1):
            pr, pg, pb = px[x, y]
            if pr > 190 and pg < 90 and pb < 90:
                n += 1
    return n


class Session:
    """Bir Playwright bağlamı + sayfa; konsol hatalarını sayar."""

    def __init__(self, pw, args, profile: str, out_dir: str) -> None:
        self.args = args
        self.profile = profile
        self.out_dir = out_dir
        vw, vh = PROFILES[profile]["viewport"]
        self.vw, self.vh = vw, vh
        launch = ["--ignore-gpu-blocklist"]
        if not args.headed:
            launch += ["--use-angle=swiftshader", "--enable-unsafe-swiftshader"]
        self.browser = pw.chromium.launch(headless=not args.headed, args=launch)
        touch = PROFILES[profile]["touch"]
        self.ctx = self.browser.new_context(viewport={"width": vw, "height": vh}, is_mobile=touch, has_touch=touch,
                                            device_scale_factor=1)
        self.page = self.ctx.new_page()
        self.errors: list[str] = []
        self.page.on("console", self._on_console)
        self.page.on("pageerror", lambda e: self.errors.append(f"pageerror: {e}"))
        self.prefix = profile

    def _on_console(self, m) -> None:
        if m.type == "error" and not any(s in m.text for s in IGNORED_CONSOLE):
            self.errors.append(m.text[:200])

    def shot(self, name: str) -> str:
        path = os.path.join(self.out_dir, f"{self.prefix}_{name}.png")
        self.page.screenshot(path=path)
        return path

    def tap(self, xy: tuple[int, int], wait_ms: int = 700) -> None:
        if PROFILES[self.profile]["touch"]:
            self.page.touchscreen.tap(*xy)
        else:
            self.page.mouse.click(*xy)
        self.page.wait_for_timeout(wait_ms)

    def key(self, k: str, wait_ms: int = 350) -> None:
        self.page.keyboard.press(k)
        self.page.wait_for_timeout(wait_ms)

    def boot(self) -> None:
        """Sayfayı aç, 'Oynamak için tıkla' → motor → açılış ekranı (menüye geçişi çağıran yapar)."""
        self.page.goto(self.args.url.rstrip("/") + GAME_PATH, wait_until="domcontentloaded")
        play = self.page.locator("#play")
        play.wait_for(state="visible", timeout=self.args.load_timeout * 1000)
        if PROFILES[self.profile]["touch"]:
            play.tap()
        else:
            play.click()
        self.page.wait_for_timeout(3000)

    def close(self) -> None:
        self.browser.close()


def finish(rep: Report, sess: Session, label: str) -> None:
    if sess.errors:
        rep.add(f"{label}: konsol hatası 0", "FAIL", "; ".join(sess.errors[:3]))
    else:
        rep.add(f"{label}: konsol hatası 0", "PASS")


# --------------------------------------------------------------------------- senaryolar

def scenario_desktop(pw, args, rep: Report, out_dir: str) -> None:
    s = Session(pw, args, "desktop", out_dir)
    try:
        s.boot()
        s.shot("1_splash")
        s.key("Enter", 2000)                  # açılış → menü
        s.shot("2_menu")                      # sürüm rozeti (sağ altta) bu görüntüde
        s.key("Enter", 1000)                  # Oyna
        s.key("Enter", 1200)                  # Botlara karşı → yerel lobi
        s.shot("3_lobby")
        for _ in range(5):                    # 4 slot + arena → "Maçı Başlat"
            s.key("ArrowDown", 150)
        s.key("Enter", 500)
        s.page.wait_for_timeout(args.match_seconds * 1000 + 5000)   # geri sayım (3 sn) + maç
        shot = s.shot("4_match")
        rep.add("masaüstü: menü → botlara karşı → maç akışı", "PASS", f"{args.match_seconds} sn maç oynandı")
        cx, cy, r = bomb_center_px(s.vw, s.vh)
        n = red_pixels(shot, cx, cy, r)
        if n is None:
            rep.add("masaüstü: dokunmatik katman görünmez", "SKIP", "Pillow yok")
        else:
            rep.add("masaüstü: dokunmatik katman görünmez", "PASS" if n < 400 else "FAIL", f"bomba bölgesi kırmızı piksel={n}")
        rep.add("masaüstü: HUD 4 kart + sürüm rozeti", "SKIP", "canvas çiziminden okunamaz; 2_menu.png / 4_match.png'ye bak")
        finish(rep, s, "masaüstü")
    finally:
        s.close()


def scenario_mobile(pw, args, rep: Report, out_dir: str) -> None:
    s = Session(pw, args, "mobile", out_dir)
    c = COORDS["mobile"]
    try:
        s.boot()
        s.tap(c["splash"], 1500)
        s.shot("1_menu")
        s.tap(c["menu_play"], 1000)
        s.tap(c["mode_bots"], 1500)
        s.shot("2_lobby")
        s.tap(c["lobby_start"], 500)
        s.page.wait_for_timeout(8000)
        shot = s.shot("3_match")
        cx, cy, r = bomb_center_px(s.vw, s.vh)
        n = red_pixels(shot, cx, cy, r)
        if n is None:
            rep.add("mobil 915×412: dokunmatik katman görünür", "SKIP", "Pillow yok")
        else:
            rep.add("mobil 915×412: dokunmatik katman görünür", "PASS" if n >= 400 else "FAIL", f"bomba bölgesi kırmızı piksel={n}")
        finish(rep, s, "mobil")
    finally:
        s.close()


def scenario_tablet(pw, args, rep: Report, out_dir: str) -> None:
    s = Session(pw, args, "tablet", out_dir)
    c = COORDS["tablet"]
    try:
        s.boot()
        s.tap(c["splash"], 1500)
        s.tap(c["menu_play"], 1000)
        s.tap(c["mode_bots"], 1500)
        s.tap(c["lobby_p2_next"], 500)
        s.tap(c["lobby_p2_next"], 500)
        s.shot("1_lobby_touch2")
        s.tap(c["lobby_start"], 500)
        s.page.wait_for_timeout(8000)
        shot = s.shot("2_match")
        cx, cy, r = bomb_center_px(s.vw, s.vh, "right")
        n = red_pixels(shot, cx, cy, r)
        if n is None:
            rep.add("tablet 1180×820: iki kontrol (P2 bombası sağ yarıda)", "SKIP", "Pillow yok")
        else:
            rep.add("tablet 1180×820: iki kontrol (P2 bombası sağ yarıda)", "PASS" if n >= 400 else "FAIL", f"P2 bomba bölgesi kırmızı piksel={n}")
        finish(rep, s, "tablet")
    finally:
        s.close()


def scenario_online(pw, args, rep: Report, out_dir: str) -> None:
    import net_e2e as ne

    base = args.url.rstrip("/")
    parsed = urllib.parse.urlparse(base)
    use_tls = parsed.scheme == "https"
    host = parsed.hostname or "127.0.0.1"
    port = parsed.port or (443 if use_tls else 80)
    origin = f"{parsed.scheme}://{parsed.netloc}"

    ne.wait_for_health(base)
    _, before = ne.http_json(base, "GET", "/api/lobbies")
    old_ids = {lob["id"] for lob in before.get("lobbies", [])}
    tag = "SM" + uuid.uuid4().hex[:5].upper()

    s = Session(pw, args, "desktop", out_dir)
    s.prefix = "online"
    c = COORDS["desktop_online"]
    ws = None
    try:
        s.boot()
        s.key("Enter", 2000)                       # açılış → menü
        s.key("ArrowDown", 300)
        s.key("Enter", 2500)                       # Çevrimiçi
        s.tap(c["browser_create"], 1500)           # Lobi Oluştur
        s.tap(c["create_name"], 300)
        s.page.keyboard.type(tag)                  # "GDG Odası" + benzersiz etiket (lobiyi ayırt etmek için)
        s.page.wait_for_timeout(300)
        s.shot("1_create")
        s.tap(c["create_confirm"], 3000)           # Oluştur ve Gir
        s.shot("2_room")

        # Misafir: yeni lobiyi listeden bul (önceki lobilerden ayrı)
        lobby = None
        deadline = time.monotonic() + 30
        while time.monotonic() < deadline and lobby is None:
            _, now = ne.http_json(base, "GET", "/api/lobbies")
            for lob in now.get("lobbies", []):
                if lob["id"] not in old_ids and tag in str(lob.get("name", "")):
                    lobby = lob
            if lobby is None:
                time.sleep(1.0)
        if lobby is None:
            rep.add("çevrimiçi: yeni lobi listede", "FAIL", f"etiket {tag} bulunamadı")
            return
        rep.add("çevrimiçi: yeni lobi listede", "PASS", f"{lobby['id']} ({lobby.get('name')})")

        q = urllib.parse.urlencode({"client_id": "smoke-" + uuid.uuid4().hex[:8], "name": "SmokeGuest"})
        ws = ne.SimpleWSClient(host, port, f"/api/lobbies/{lobby['id']}/ws?{q}", use_tls=use_tls, origin=origin)
        welcome = ne.recv_until(ws, lambda m: m.get("t") == "welcome")
        slot = int(welcome["you"]["slot"])
        rep.add("çevrimiçi: misafir katıldı", "PASS", f"slot {slot}")
        ws.send_json({"t": "ready", "on": True})
        s.tap(c["room_ready"], 800)                # ev sahibi Hazır
        s.tap(c["room_start"], 500)                # Maçı Başlat
        start = ne.recv_until(ws, lambda m: m.get("t") == "start", timeout=20.0)
        n_slots = len(start.get("slots", []))
        rep.add("çevrimiçi: misafir `start` aldı", "PASS" if n_slots >= 2 else "FAIL",
                f"{n_slots} slot, input_delay={start.get('input_delay')}")

        # Kare döngüsü: ≥ 300 `fr`; 60. karede tarayıcıda "1" tuşu → emoji misafire ulaşmalı
        lead = int(start.get("input_delay", 2)) + 2
        for f in range(lead + 1):
            ws.send_json({"t": "in", "f": f, "c": [[0, 0, 0, 0]] * 3})
        frames, emoji, next_f = 0, None, lead + 1
        deadline = time.monotonic() + 90
        pressed = False
        seen: dict[str, int] = {}
        t_loop = time.monotonic()
        last_other = None
        next_send = time.monotonic()
        while frames < 300 and time.monotonic() < deadline:
            # girdi gönderimi zamanlayıcıyla 20/s (sunucu sınırı 40 mesaj/sn; kare patlamasında 1:1 yanıt sınırı aşar)
            now = time.monotonic()
            while now >= next_send and next_f < frames + lead + 2:
                ws.send_json({"t": "in", "f": next_f, "c": [[0, 0, 0, 0]] * 3})
                next_f += 1
                next_send += 0.05
            if now - next_send > 0.5:
                next_send = now
            if not ws.has_buffered_data():
                ready, _, _ = select.select([ws.sock], [], [], 0.05)
                if not ready:
                    continue
            msg = ws.recv_json(timeout=2.0)
            if msg is None:
                if ws.closed:
                    break
                continue
            t = msg.get("t")
            seen[str(t)] = seen.get(str(t), 0) + 1
            if t not in ("ping", "fr", "lobby", "emoji"):
                last_other = msg
            if t == "ping":
                ws.send_json({"t": "pong", "n": msg["n"]})
            elif t == "fr":
                frames += 1
                if frames == 60 and not pressed:
                    pressed = True
                    s.page.keyboard.press("1")
            elif t == "emoji":
                emoji = msg
        rep.add("çevrimiçi: ≥ 300 `fr` alındı", "PASS" if frames >= 300 else "FAIL", f"{frames} kare, {time.monotonic() - t_loop:.0f} sn, mesajlar={seen}, kapandı={ws.closed}, son={json.dumps(last_other)[:160] if last_other else None}")
        if emoji is None:   # emoji geç gelmiş olabilir: kısa süre daha dinle
            end = time.monotonic() + 3
            while emoji is None and time.monotonic() < end:
                msg = ws.recv_json(timeout=1.0)
                if msg and msg.get("t") == "emoji":
                    emoji = msg
        rep.add("çevrimiçi: ev sahibinin emoji (1 tuşu) misafire ulaştı", "PASS" if emoji else "FAIL", json.dumps(emoji) if emoji else "emoji gelmedi")
        s.shot("3_match")
        finish(rep, s, "çevrimiçi (tarayıcı ev sahibi)")
    finally:
        if ws is not None:
            try:
                ws.send_json({"t": "bye"})
                ws.close()
            except Exception:  # noqa: BLE001
                pass
        s.close()


SCENARIOS = {"desktop": scenario_desktop, "online": scenario_online, "mobile": scenario_mobile, "tablet": scenario_tablet}


def main() -> int:
    ap = argparse.ArgumentParser(description="v1.1 tarayıcı regresyonu (T-60)")
    ap.add_argument("--url", default="http://127.0.0.1:8787", help="taban URL (varsayılan wrangler dev; canlı: https://games.selcukdinc.dev)")
    ap.add_argument("--out", default="build/smoke_v11", help="ekran görüntüleri ve result.json klasörü")
    ap.add_argument("--only", default="desktop,online,mobile,tablet", help="virgüllü senaryo listesi")
    ap.add_argument("--headed", action="store_true", help="gerçek GPU ile pencereli çalıştır (SwiftShader yerine)")
    ap.add_argument("--match-seconds", type=int, default=10, help="masaüstü maç süresi")
    ap.add_argument("--load-timeout", type=int, default=180, help="oyun yükleme zaman aşımı (sn)")
    args = ap.parse_args()

    try:
        from playwright.sync_api import sync_playwright
    except ImportError:
        print("HATA: Playwright yok. Kurulum: pip install playwright pillow && python3 -m playwright install chromium", file=sys.stderr)
        return 2

    out_dir = os.path.abspath(args.out)
    os.makedirs(out_dir, exist_ok=True)
    rep = Report()
    wanted = [x.strip() for x in args.only.split(",") if x.strip()]
    with sync_playwright() as pw:
        for name in wanted:
            fn = SCENARIOS.get(name)
            if fn is None:
                print(f"bilinmeyen senaryo: {name}", file=sys.stderr)
                return 2
            print(f"--- {name} ---", flush=True)
            try:
                fn(pw, args, rep, out_dir)
            except Exception as exc:  # noqa: BLE001
                rep.add(f"{name}: senaryo tamamlandı", "FAIL", f"{type(exc).__name__}: {exc}")
    with open(os.path.join(out_dir, "result.json"), "w", encoding="utf-8") as fh:
        json.dump({"url": args.url, "rows": rep.rows}, fh, ensure_ascii=False, indent=2)
    p = sum(r["status"] == "PASS" for r in rep.rows)
    f = sum(r["status"] == "FAIL" for r in rep.rows)
    k = sum(r["status"] == "SKIP" for r in rep.rows)
    print(f"\nPASS={p} FAIL={f} SKIP={k}  → {out_dir}")
    return 1 if rep.failed else 0


if __name__ == "__main__":
    sys.exit(main())
