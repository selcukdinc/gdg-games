#!/usr/bin/env python3
"""P2P ev sahibi modu iki tarayıcılı duman testi (T-79).

İki ayrı Chromium bağlamı (ayrı user:// → ayrı client_id): A lobi kurar (ev sahibi), B davet linkiyle katılır.
Bekleme odasında WebRTC bağlantısı kurulmalı (window.__netStats.links), A maçı başlatır; maç P2P (host/guest kanalı)
yürümeli: iki tarafta kare ilerler, misafirin girdileri kabul edilir. ?net=relay ile aynı akış relay modunda koşar
(karşılaştırma). Web şablonunda module_webrtc_enabled=yes gerekir.

Kullanım:
  npx wrangler@4 dev --assets build/site --port 8787   (ayrı terminal; önce tools/ci_local.sh ile build/site)
  python3 tools/p2p_smoke.py [--url http://127.0.0.1:8787] [--seconds 20] [--relay] [--headed]
Çıkış: 0 geçti, 1 kaldı. Ekran görüntüleri build/p2p_smoke/.
"""
from __future__ import annotations

import argparse
import json
import os
import sys
import time
import uuid

TOOLS_DIR = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, TOOLS_DIR)
import net_e2e as ne  # noqa: E402

GAME_PATH = "/games/bug-bash-arena/"
VIEWPORT = (1280, 720)
CREATE = {"browser_create": (640, 285), "create_name": (640, 200), "create_confirm": (640, 552),
          "room_start": (873, 491)}


class Browser:
    def __init__(self, pw, args, name: str, out_dir: str) -> None:
        launch = ["--ignore-gpu-blocklist"]
        if not args.headed:
            launch += ["--use-angle=swiftshader", "--enable-unsafe-swiftshader"]
        self.browser = pw.chromium.launch(headless=not args.headed, args=launch)
        self.ctx = self.browser.new_context(viewport={"width": VIEWPORT[0], "height": VIEWPORT[1]})
        # WebRTC tanısı: her RTCPeerConnection olayını konsola yaz (<ad>_console.txt)
        self.ctx.add_init_script("""
(() => { const O = window.RTCPeerConnection; if (!O) return;
  window.RTCPeerConnection = function(cfg) { const pc = new O(cfg); const id = Math.random().toString(36).slice(2,6);
    console.log('[rtc '+id+'] new '+JSON.stringify(cfg));
    pc.addEventListener('icecandidate', e => console.log('[rtc '+id+'] cand '+(e.candidate ? e.candidate.candidate : 'END')));
    pc.addEventListener('icecandidateerror', e => console.log('[rtc '+id+'] canderr '+e.url+' '+e.errorCode+' '+e.errorText));
    pc.addEventListener('iceconnectionstatechange', () => console.log('[rtc '+id+'] ice '+pc.iceConnectionState));
    pc.addEventListener('connectionstatechange', () => console.log('[rtc '+id+'] conn '+pc.connectionState));
    const sr = pc.setRemoteDescription.bind(pc);
    pc.setRemoteDescription = d => { console.log('[rtc '+id+'] setRemote '+(d && d.type)); return sr(d).catch(err => { console.log('[rtc '+id+'] setRemote ERR '+err); throw err; }); };
    const ai = pc.addIceCandidate.bind(pc);
    pc.addIceCandidate = c => { console.log('[rtc '+id+'] addIce '+(c && c.candidate)); return ai(c).catch(err => { console.log('[rtc '+id+'] addIce ERR '+err); throw err; }); };
    return pc; };
  window.RTCPeerConnection.prototype = O.prototype;
})();""")
        self.page = self.ctx.new_page()
        self.name = name
        self.out_dir = out_dir
        self.errors: list[str] = []
        self.log: list[str] = []
        self.page.on("console", lambda m: (self.log.append(f"[{m.type}] {m.text[:300]}"),
                                           self.errors.append(m.text[:200]) if m.type == "error" else None))
        self.page.on("pageerror", lambda e: self.errors.append(f"pageerror: {e}"))

    def boot(self, url: str, timeout_s: int) -> None:
        self.page.goto(url, wait_until="domcontentloaded")
        play = self.page.locator("#play")
        play.wait_for(state="visible", timeout=timeout_s * 1000)
        play.click()
        self.page.wait_for_timeout(3000)

    def key(self, k: str, wait_ms: int = 400) -> None:
        self.page.keyboard.press(k)
        self.page.wait_for_timeout(wait_ms)

    def tap(self, xy: tuple[int, int], wait_ms: int = 700) -> None:
        self.page.mouse.click(*xy)
        self.page.wait_for_timeout(wait_ms)

    def shot(self, label: str) -> None:
        self.page.screenshot(path=os.path.join(self.out_dir, f"{self.name}_{label}.png"))

    def stats(self) -> dict:
        try:
            return self.page.evaluate("window.__netStats || {}") or {}
        except Exception:  # noqa: BLE001
            return {}

    def close(self) -> None:
        with open(os.path.join(self.out_dir, f"{self.name}_console.txt"), "w") as fh:
            fh.write("\n".join(self.log))
        self.browser.close()


def wait_for(pred, timeout_s: float, step_s: float = 0.5):
    end = time.monotonic() + timeout_s
    while time.monotonic() < end:
        v = pred()
        if v:
            return v
        time.sleep(step_s)
    return None


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--url", default="http://127.0.0.1:8787")
    ap.add_argument("--seconds", type=int, default=20)
    ap.add_argument("--relay", action="store_true", help="?net=relay: P2P kapalı (karşılaştırma)")
    ap.add_argument("--headed", action="store_true")
    ap.add_argument("--turn-only", action="store_true",
                    help="?net=turn: yalnız TURN adayları (sunucuda TURN anahtarı gerekir; canlıda)")
    ap.add_argument("--rejoin", action="store_true", help="maç ortasında misafir sayfayı yeniler ve davet linkiyle döner")
    ap.add_argument("--load-timeout", type=int, default=90)
    args = ap.parse_args()

    from playwright.sync_api import sync_playwright

    root = os.path.dirname(TOOLS_DIR)
    out_dir = os.path.join(root, "build", "p2p_smoke")
    os.makedirs(out_dir, exist_ok=True)
    base = args.url.rstrip("/")
    net = "net=relay" if args.relay else ("net=turn" if args.turn_only else "")
    q = "?" + net if net else ""
    ne.wait_for_health(base)
    _, before = ne.http_json(base, "GET", "/api/lobbies")
    old_ids = {lob["id"] for lob in before.get("lobbies", [])}
    tag = "P2P" + uuid.uuid4().hex[:4].upper()
    results: list[tuple[str, bool, str]] = []

    def check(name: str, ok: bool, detail: str = "") -> None:
        results.append((name, ok, detail))
        print(f"[{'PASS' if ok else 'FAIL'}] {name}  {detail}")

    with sync_playwright() as pw:
        host = Browser(pw, args, "host", out_dir)
        guest = Browser(pw, args, "guest", out_dir)
        try:
            # Ev sahibi: menü → Çevrimiçi → Lobi Oluştur
            host.boot(base + GAME_PATH + q, args.load_timeout)
            host.key("Enter", 2000)
            host.key("ArrowDown", 300)
            host.key("Enter", 2500)
            host.tap(CREATE["browser_create"], 1500)
            host.tap(CREATE["create_name"], 300)
            host.page.keyboard.type(tag)
            host.tap(CREATE["create_confirm"], 3000)
            host.shot("1_room")

            # Lobi kimliği ve davet kodu ev sahibinin davet linkinden (arayüzdeki "Davet Linki" ile aynı)
            inv_url = wait_for(lambda: host.stats().get("invite_url"), 30) or ""
            qs = dict(p.split("=", 1) for p in inv_url.split("?", 1)[-1].split("&") if "=" in p) if inv_url else {}
            lobby_id, invite = qs.get("join", ""), qs.get("invite", "")
            check("lobi oluşturuldu", bool(lobby_id), lobby_id or "davet linki yok")
            if not lobby_id:
                return 1

            # Misafir: davet linki → açılış → katılma ekranı → Katıl
            params = (net + "&" if net else "") + f"join={lobby_id}&invite={invite}"
            guest.boot(base + GAME_PATH + "?" + params, args.load_timeout)
            guest.key("Enter", 2500)
            guest.shot("1_join")
            guest.key("Tab", 300)
            guest.key("Enter", 3000)
            guest.shot("2_room")
            joined = wait_for(lambda: guest.stats().get("slot", -1) >= 0, 20)
            gs = guest.stats()
            check("misafir lobiye katıldı", bool(joined), f"slot={gs.get('slot')}")

            if not args.relay:
                linked = wait_for(lambda: any(v.get("open") and v.get("rtt", -1) >= 0
                                              for v in host.stats().get("links", {}).values()), 25)
                hs = host.stats()
                check("WebRTC bağlantısı kuruldu (bekleme odası)", bool(linked),
                      f"desteklenir={hs.get('supported')} turn={hs.get('turn')} links={json.dumps(hs.get('links'))} "
                      f"diag host={json.dumps(hs.get('diag'))} guest={json.dumps(guest.stats().get('diag'))}")
                time.sleep(1.5)   # ≥ 3 RTT örneği
            host.shot("2_room_linked")

            host.tap(CREATE["room_start"], 500)
            started = wait_for(lambda: host.stats().get("frame", -1) > 30 and guest.stats().get("frame", -1) > 30, 40)
            hs, gs = host.stats(), guest.stats()
            want_host, want_guest = ("relay", "relay") if args.relay else ("host", "guest")
            check("maç başladı, iki tarafta kare ilerliyor", bool(started),
                  f"host frame={hs.get('frame')} guest frame={gs.get('frame')}")
            check("kanal türleri", hs.get("channel") == want_host and gs.get("channel") == want_guest,
                  f"host={hs.get('channel')} guest={gs.get('channel')} tpf={hs.get('tpf')} d={hs.get('d')}")

            # Ölçüm: N sn boyunca kare hızı, misafir takılması, ev sahibinde geç girdi
            f0h, f0g, s0g, t0 = hs.get("frame", 0), gs.get("frame", 0), gs.get("stall", 0), time.monotonic()
            for _ in range(args.seconds):
                guest.page.keyboard.down("ArrowRight")
                time.sleep(0.5)
                guest.page.keyboard.up("ArrowRight")
                time.sleep(0.5)
            hs, gs = host.stats(), guest.stats()
            dt = time.monotonic() - t0
            tpf = max(1, int(hs.get("tpf", 3) or 3))
            fps_h = (hs.get("frame", 0) - f0h) / dt
            fps_g = (gs.get("frame", 0) - f0g) / dt
            expect = 60.0 / tpf
            check("ev sahibi kare hızı", fps_h > expect * 0.8, f"{fps_h:.1f}/sn (beklenen {expect:.0f})")
            check("misafir kare hızı", fps_g > expect * 0.8, f"{fps_g:.1f}/sn, takılma tick={gs.get('stall', 0) - s0g}")
            if not args.relay:
                late = float(hs.get("late", -1))
                check("misafir girdileri zamanında (ev sahibinde geç oranı)", 0 <= late < 0.1, f"{late * 100:.1f}%")
                rtt = next(iter(hs.get("links", {}).values()), {}).get("rtt")
                print(f"      P2P RTT ~{rtt} ms")
            host.shot("3_match")
            guest.shot("3_match")

            if args.rejoin:
                # Misafir sayfayı yeniler (aynı bağlam → aynı client_id) ve aynı davet linkiyle maça döner
                guest.boot(base + GAME_PATH + "?" + params, args.load_timeout)
                guest.key("Enter", 2500)
                guest.key("Tab", 300)
                guest.key("Enter", 3000)
                back = wait_for(lambda: guest.stats().get("channel") == ("relay" if args.relay else "guest")
                                and guest.stats().get("frame", -1) > 0, 40)
                hs = host.stats()
                caught = wait_for(lambda: abs(host.stats().get("frame", 0) - guest.stats().get("frame", 0)) < 30, 30)
                hs, gs = host.stats(), guest.stats()
                check("yenilenen misafir maça döndü ve yetişti", bool(back) and bool(caught),
                      f"host frame={hs.get('frame')} guest frame={gs.get('frame')} kanal={gs.get('channel')}")
                f1 = gs.get("frame", 0)
                time.sleep(3)
                gs = guest.stats()
                check("dönüşten sonra kareler ilerliyor", gs.get("frame", 0) - f1 > 30, f"{gs.get('frame', 0) - f1} kare / 3 sn")
                guest.shot("4_rejoined")
            errs = [e for e in host.errors + guest.errors if "favicon" not in e]
            check("konsol hatası yok", not errs, "; ".join(errs[:3]))
        finally:
            host.close()
            guest.close()

    failed = [r for r in results if not r[1]]
    print(f"\n{len(results) - len(failed)}/{len(results)} geçti; görüntüler: {out_dir}")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
