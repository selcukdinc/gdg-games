#!/usr/bin/env python3
"""Web sürümü için duman (smoke) testi: vitrin, oyun sayfaları, iframe ve alt yol.

Playwright (Python) gerektirir:
  pip install playwright && python3 -m playwright install chromium

Tüm HTTP istekleri Playwright'in kendi istemcisiyle (BrowserContext.request) yapılır.
Python urllib kullanılmaz: canlı sitede (games.selcukdinc.dev) Cloudflare bot korumasına
takılıp 403 döner; Playwright istekleri aynı kanaldan 200 döner.

Kontroller:
  D0  games.json okunur (kök URL'den)
  V1  Vitrin kök URL'den açılır (HTTP 200, dizin listesi değil), konsolda hata yok
  V2  Kart sayısı games.json kayıt sayısıyla eşleşir      (--card-selector ile)
  G*  Her oyunun "path"i açılır, başlatma metnine tıklanır,
      --timeout saniye içinde <canvas> oluşur, konsolda hata yok (export yoksa SKIP)
  F*  Oyun bir iframe içinde açılır (kök URL ile aynı origin'de sunulan test sayfası)
  F*k Iframe'de ok tuşları / boşluk üst sayfayı kaydırmaz
  S*  Oyun alt yolda (--subpath-root) açılır ve canvas oluşur

Kullanım:
  python3 tools/smoke_web.py                                   # http://localhost:8000/
  python3 tools/smoke_web.py --root https://games.selcukdinc.dev/
  python3 tools/smoke_web.py --root http://localhost:8000/ \
      --subpath-root http://localhost:8000/GDG-Games/ --screenshots build/smoke
  python3 tools/smoke_web.py --json build/smoke/result.json

Not: /index.html gibi adresler / adresine yönlenebilir; vitrin her zaman kök URL'den açılır.

Çıkış kodu: 0 = FAIL yok (SKIP olabilir), 1 = en az bir FAIL, 2 = ortam hatası (Playwright yok, vb.).
"""

import argparse
import json
import os
import sys
import urllib.parse

IFRAME_PATH = "__smoke_iframe__/"  # kök URL ile aynı origin: Chrome yerel ağ kuralı için şart
IGNORED_CONSOLE = ("favicon",)
DIRLIST_MARKERS = ("Directory listing for", "<title>Index of")


def join(base, rel):
    """Taban URL'ye göreli yol ekler; taban her zaman '/' ile biter."""
    if not base.endswith("/"):
        base += "/"
    return urllib.parse.urljoin(base, rel)


class Results:
    def __init__(self):
        self.rows = []

    def add(self, cid, name, status, detail=""):
        assert status in ("PASS", "FAIL", "SKIP")
        self.rows.append({"id": cid, "name": name, "status": status, "detail": detail})

    @property
    def failed(self):
        return any(r["status"] == "FAIL" for r in self.rows)

    def table(self):
        widths = [max(len("ID"), *(len(r["id"]) for r in self.rows)),
                  max(len("Kontrol"), *(len(r["name"]) for r in self.rows)),
                  len("Durum")]
        lines = []
        header = f"{'ID':<{widths[0]}}  {'Kontrol':<{widths[1]}}  {'Durum':<{widths[2]}}  Ayrıntı"
        lines.append(header)
        lines.append("-" * len(header))
        for r in self.rows:
            lines.append(f"{r['id']:<{widths[0]}}  {r['name']:<{widths[1]}}  {r['status']:<{widths[2]}}  {r['detail']}")
        counts = {s: sum(1 for r in self.rows if r["status"] == s) for s in ("PASS", "FAIL", "SKIP")}
        lines.append("")
        lines.append(f"PASS={counts['PASS']}  FAIL={counts['FAIL']}  SKIP={counts['SKIP']}")
        return "\n".join(lines)


class Console:
    """Bir sayfanın konsol hatalarını ve sayfa hatalarını toplar."""

    def __init__(self, page):
        self.errors = []
        page.on("console", self._on_console)
        page.on("pageerror", self._on_pageerror)
        page.on("response", self._on_response)

    def _on_response(self, resp):
        if resp.status >= 400 and not any(t in resp.url for t in IGNORED_CONSOLE):
            self.errors.append(f"HTTP {resp.status}: {resp.url}")

    def _on_console(self, msg):
        if msg.type != "error":
            return
        if any(token in msg.text for token in IGNORED_CONSOLE):
            return
        self.errors.append(f"console: {msg.text[:200]}")

    def _on_pageerror(self, exc):
        self.errors.append(f"pageerror: {str(exc)[:200]}")

    def summary(self):
        return "; ".join(self.errors[:3]) + (" ..." if len(self.errors) > 3 else "")


def pw_get(request_ctx, url, timeout_ms):
    """Playwright istemcisiyle GET (yönlendirmeleri izler). Döner: (durum | None, son_url, yanıt | None)."""
    try:
        resp = request_ctx.get(url, timeout=timeout_ms, max_redirects=5)
        return resp.status, resp.url, resp
    except Exception:
        return None, url, None


def pw_ok(request_ctx, url, timeout_ms):
    status, _final, _resp = pw_get(request_ctx, url, timeout_ms)
    return status == 200


def screenshot(page, shots_dir, name):
    if not shots_dir:
        return
    os.makedirs(shots_dir, exist_ok=True)
    page.screenshot(path=os.path.join(shots_dir, f"{name}.png"))


def start_and_wait_canvas(frame_or_page, start_text, click_timeout_ms, timeout_ms, label):
    """Başlatma metnine tıklar ve canvas'ın oluşmasını bekler. (ok, ayrıntı) döndürür.

    click_timeout_ms: başlatma düğmesinin çıkması için (yükleme süresi dahil).
    timeout_ms: tıklamadan sonra canvas için.
    """
    try:
        frame_or_page.get_by_text(start_text, exact=False).first.click(timeout=click_timeout_ms)
    except Exception as exc:  # Playwright TimeoutError dahil
        return False, f"başlatma metni '{start_text}' {click_timeout_ms // 1000} sn içinde tıklanamadı ({type(exc).__name__})"
    try:
        frame_or_page.locator("canvas").first.wait_for(state="attached", timeout=timeout_ms)
    except Exception:
        return False, f"{timeout_ms // 1000} sn içinde canvas oluşmadı ({label})"
    return True, "canvas oluştu"


def check_site(context, root, res, timeout_ms, card_selector, games, shots_dir):
    """V1 / V2: vitrin kök URL'den açılır. Vitrin var sayılır: HTTP 200 ve dizin listesi değil."""
    page = context.new_page()
    console = Console(page)
    try:
        resp = page.goto(root, wait_until="load", timeout=timeout_ms)
        status = None if resp is None else resp.status
        if status != 200:
            res.add("V1", "vitrin açılır, konsolda hata yok", "SKIP",
                    f"kök URL yanıt vermiyor (HTTP {status}); site henüz yayında değil")
            res.add("V2", "kart sayısı games.json ile eşleşir", "SKIP", "vitrin yok")
            return
        body = page.content()
        if any(marker in body for marker in DIRLIST_MARKERS):
            res.add("V1", "vitrin açılır, konsolda hata yok", "SKIP",
                    "kök URL dizin listesi gösteriyor; site/index.html yok")
            res.add("V2", "kart sayısı games.json ile eşleşir", "SKIP", "vitrin yok")
            return

        page.wait_for_timeout(1000)
        if console.errors:
            res.add("V1", "vitrin açılır, konsolda hata yok", "FAIL", console.summary())
        else:
            res.add("V1", "vitrin açılır, konsolda hata yok", "PASS", f"HTTP 200, {page.url}")

        cards = page.locator(card_selector).count()
        expected = len(games) if games is not None else -1
        if cards == expected:
            res.add("V2", "kart sayısı games.json ile eşleşir", "PASS", f"{cards} kart")
        else:
            res.add("V2", "kart sayısı games.json ile eşleşir", "FAIL",
                    f"{cards} kart (selector '{card_selector}'), games.json: {expected}")
        screenshot(page, shots_dir, "vitrin")
    except Exception as exc:
        res.add("V1", "vitrin açılır, konsolda hata yok", "FAIL", f"{type(exc).__name__}: {str(exc)[:150]}")
    finally:
        page.close()


def run(args):
    try:
        from playwright.sync_api import sync_playwright
    except ImportError:
        print("HATA: Playwright yok. Kurulum: pip install playwright && python3 -m playwright install chromium",
              file=sys.stderr)
        return 2

    root = join(args.root, "")
    iframe_host = join(root, IFRAME_PATH)
    res = Results()
    timeout_ms = int(args.timeout * 1000)
    load_ms = int(args.load_timeout * 1000)

    with sync_playwright() as pw:
        launch_args = ["--use-angle=swiftshader", "--enable-unsafe-swiftshader",
                       "--autoplay-policy=no-user-gesture-required"]
        try:
            browser_type = getattr(pw, args.browser)
            browser = browser_type.launch(headless=True, args=launch_args if args.browser == "chromium" else None)
        except Exception as exc:
            print(f"HATA: {args.browser} başlatılamadı: {exc}", file=sys.stderr)
            return 2

        context = browser.new_context(viewport={"width": 1280, "height": 800})
        req = context.request

        # D0: games.json (Playwright istemcisiyle; urllib canlı sitede 403 alıyor)
        games = None
        games_url = join(root, "games.json")
        status, _final, resp = pw_get(req, games_url, timeout_ms)
        if status == 200:
            try:
                games = json.loads(resp.text())
                res.add("D0", "games.json okunur", "PASS", f"{len(games)} kayıt ({games_url})")
            except Exception as exc:
                res.add("D0", "games.json okunur", "FAIL", f"JSON ayrıştırılamadı: {type(exc).__name__}")
        else:
            res.add("D0", "games.json okunur", "FAIL", f"{games_url} -> HTTP {status}")

        # V1 / V2: vitrin (kök URL)
        check_site(context, root, res, timeout_ms, args.card_selector, games, args.screenshots)

        # Oyunlar
        for g in (games or []):
            slug = g.get("slug", "?")
            path = g.get("path", "")
            game_url = join(root, path)
            cid = f"G:{slug}"
            if not pw_ok(req, join(game_url, "index.html"), timeout_ms):
                res.add(cid, f"oyun açılır ve canvas oluşur ({slug})", "SKIP",
                        f"export yok ({game_url}); tools/export_web.sh çalıştırılmalı")
                res.add(f"F:{slug}", f"iframe içinde açılır ({slug})", "SKIP", "export yok")
                res.add(f"F:{slug}:keys", f"iframe'de ok tuşları üst sayfayı kaydırmaz ({slug})", "SKIP", "export yok")
                if args.subpath_root:
                    res.add(f"S:{slug}", f"alt yolda açılır ({slug})", "SKIP", "export yok")
                continue

            # G: doğrudan açılış
            page = context.new_page()
            console = Console(page)
            try:
                page.goto(game_url, wait_until="load", timeout=timeout_ms)
                ok, detail = start_and_wait_canvas(page, args.start_text, load_ms, timeout_ms, "doğrudan")
                screenshot(page, args.screenshots, f"{slug}-direct")
                if not ok:
                    res.add(cid, f"oyun açılır ve canvas oluşur ({slug})", "FAIL", detail)
                elif console.errors:
                    res.add(cid, f"oyun açılır ve canvas oluşur ({slug})", "FAIL", console.summary())
                else:
                    res.add(cid, f"oyun açılır ve canvas oluşur ({slug})", "PASS", detail)
            except Exception as exc:
                res.add(cid, f"oyun açılır ve canvas oluşur ({slug})", "FAIL", f"{type(exc).__name__}: {str(exc)[:150]}")
            finally:
                page.close()

            # F: iframe içinde açılış + ok tuşları
            page = context.new_page()
            console = Console(page)
            fid = f"F:{slug}"
            kid = f"F:{slug}:keys"
            try:
                html = (
                    "<!doctype html><meta charset='utf-8'><title>iframe test</title>"
                    "<body style='margin:0'><div style='height:2000px;background:linear-gradient(#fff,#ccc)'>"
                    "Üst sayfa (kaydırılabilir)</div>"
                    f"<iframe src='{game_url}' width='960' height='540' style='border:0' "
                    "allow='fullscreen; gamepad'></iframe>"
                    "<div style='height:2000px'></div></body>"
                )
                page.route(iframe_host + "**",
                           lambda route: route.fulfill(status=200, content_type="text/html", body=html))
                page.goto(iframe_host, wait_until="load", timeout=timeout_ms)
                frame = page.frame_locator("iframe").first
                ok, detail = start_and_wait_canvas(frame, args.start_text, load_ms, timeout_ms, "iframe")
                screenshot(page, args.screenshots, f"{slug}-iframe")
                if not ok:
                    res.add(fid, f"iframe içinde açılır ({slug})", "FAIL", detail)
                elif console.errors:
                    res.add(fid, f"iframe içinde açılır ({slug})", "FAIL", console.summary())
                else:
                    res.add(fid, f"iframe içinde açılır ({slug})", "PASS", detail)

                # Ok tuşları / boşluk: üst sayfanın scrollY'si değişmemeli
                before = page.evaluate("window.scrollY")
                frame.locator("canvas").first.click(timeout=timeout_ms, position={"x": 50, "y": 50})
                for key in ["ArrowDown"] * 5 + ["Space"] + ["ArrowUp"] * 2 + ["PageDown"]:
                    page.keyboard.press(key)
                    page.wait_for_timeout(60)
                after = page.evaluate("window.scrollY")
                if before == after:
                    res.add(kid, f"iframe'de ok tuşları üst sayfayı kaydırmaz ({slug})", "PASS",
                            f"scrollY {before} -> {after}")
                else:
                    res.add(kid, f"iframe'de ok tuşları üst sayfayı kaydırmaz ({slug})", "FAIL",
                            f"scrollY {before} -> {after}")
            except Exception as exc:
                res.add(fid, f"iframe içinde açılır ({slug})", "FAIL", f"{type(exc).__name__}: {str(exc)[:150]}")
                res.add(kid, f"iframe'de ok tuşları üst sayfayı kaydırmaz ({slug})", "FAIL",
                        "iframe açılmadığı için ölçülemedi")
            finally:
                page.unroute(iframe_host + "**")
                page.close()

            # S: alt yol
            if args.subpath_root:
                sub_url = join(join(args.subpath_root, ""), path)
                sid = f"S:{slug}"
                if not pw_ok(req, join(sub_url, "index.html"), timeout_ms):
                    res.add(sid, f"alt yolda açılır ({slug})", "FAIL", f"alt yol yanıt vermiyor: {sub_url}index.html")
                    continue
                page = context.new_page()
                console = Console(page)
                try:
                    page.goto(sub_url, wait_until="load", timeout=timeout_ms)
                    ok, detail = start_and_wait_canvas(page, args.start_text, load_ms, timeout_ms, "alt yol")
                    screenshot(page, args.screenshots, f"{slug}-subpath")
                    if not ok:
                        res.add(sid, f"alt yolda açılır ({slug})", "FAIL", detail)
                    elif console.errors:
                        res.add(sid, f"alt yolda açılır ({slug})", "FAIL", console.summary())
                    else:
                        res.add(sid, f"alt yolda açılır ({slug})", "PASS", detail)
                except Exception as exc:
                    res.add(sid, f"alt yolda açılır ({slug})", "FAIL", f"{type(exc).__name__}: {str(exc)[:150]}")
                finally:
                    page.close()

        browser.close()

    print(res.table())
    if args.json:
        os.makedirs(os.path.dirname(os.path.abspath(args.json)), exist_ok=True)
        with open(args.json, "w", encoding="utf-8") as fh:
            json.dump({"root": root, "subpath_root": args.subpath_root, "results": res.rows}, fh,
                      ensure_ascii=False, indent=2)
        print(f"\nJSON: {args.json}")
    return 1 if res.failed else 0


def main():
    parser = argparse.ArgumentParser(
        description="Vitrin ve oyun web sürümü için duman testi (Playwright, Chromium)."
    )
    parser.add_argument("--root", default="http://localhost:8000/",
                        help="Vitrin kök URL'si (varsayılan: http://localhost:8000/; canlı: https://games.selcukdinc.dev/)")
    parser.add_argument("--subpath-root", default=None,
                        help="Alt yol kök URL'si, ör. http://localhost:8000/GDG-Games/ (verilmezse S kontrolleri yapılmaz)")
    parser.add_argument("--screenshots", default=None, metavar="DIR", help="Ekran görüntüleri bu klasöre yazılır")
    parser.add_argument("--json", default=None, metavar="PATH", help="Sonuçları JSON olarak bu dosyaya yaz")
    parser.add_argument("--timeout", type=float, default=10.0,
                        help="Canvas ve tıklama beklemesi, saniye (varsayılan: 10)")
    parser.add_argument("--load-timeout", type=float, default=90.0,
                        help="Başlatma düğmesinin çıkması için bekleme, saniye (yükleme dahil; varsayılan: 90)")
    parser.add_argument("--start-text", default="Oynamak için tıkla",
                        help="Oyunu başlatan metin (varsayılan: 'Oynamak için tıkla')")
    parser.add_argument("--card-selector", default=".game-card",
                        help="Vitrin kart seçicisi (varsayılan: .game-card)")
    parser.add_argument("--browser", default="chromium", choices=["chromium", "firefox", "webkit"],
                        help="Tarayıcı (varsayılan: chromium; firefox/webkit için ayrıca install gerekir)")
    args = parser.parse_args()
    return run(args)


if __name__ == "__main__":
    sys.exit(main())
