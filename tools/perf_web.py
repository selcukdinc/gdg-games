#!/usr/bin/env python3
"""Web sürümü performans ölçümü: menü -> 4 bot maçı, FPS / JS heap / açılış süresi / konsol.

Playwright (Python) gerektirir:
  pip install playwright && python3 -m playwright install chromium

Ölçülenler
  boot_ms     wasm indirmesi bittikten sonra "Oynamak için tıkla" ekranına kadar geçen süre (indirme hariç)
  fps         maç sırasında requestAnimationFrame örneklemesi: ortalama, medyan, en düşük 1 sn'lik pencere,
              en düşük 0,25 sn'lik pencere (zincir patlama gibi ani düşüşler), p99 kare süresi, en kötü kare
  heap        JS heap (performance.memory, yalnızca Chromium) başlangıç / en yüksek / son, MiB
  console     hata ve uyarı satırları (favicon ve SwiftShader "GPU stall" gürültüsü hariç)
Not: Godot oyun belleği (wasm) JS heap'te görünmez; wasm bellek boyutu ayrıca ölçülür (memory_mib).

Önkoşul (yerel):
  sh tools/build_site.sh && python3 tools/serve_subpath.py        # http://localhost:8000/
Kullanım:
  python3 tools/perf_web.py --root http://localhost:8000/ --seconds 60
  python3 tools/perf_web.py --headed            # gerçek GPU (macOS Metal/ANGLE); varsayılan yazılım GL (SwiftShader)
  python3 tools/perf_web.py --json build/perf/web.json --screenshots build/perf

Çıkış kodu: 0 = hedefler tuttu, 1 = ortalama FPS < --min-fps veya konsol hatası, 2 = ortam hatası / akış tamamlanamadı.
"""

import argparse
import json
import os
import statistics
import sys
import urllib.parse

# Sayfaya erken enjekte edilir: rAF kare zamanları + saniyelik heap örneği.
SAMPLER_JS = """
(() => {
  const P = window.__perf = { frames: [], heap: [], heapT: [], longtasks: [], on: false };
  try {
    new PerformanceObserver(list => { for (const e of list.getEntries()) if (P.on) P.longtasks.push([e.startTime, e.duration]); })
      .observe({ entryTypes: ['longtask'] });
  } catch (e) {}
  let last = 0;
  function tick(t) {
    if (P.on) P.frames.push(t);
    requestAnimationFrame(tick);
  }
  requestAnimationFrame(tick);
  setInterval(() => {
    if (P.on && performance.memory) { P.heap.push(performance.memory.usedJSHeapSize); P.heapT.push(performance.now()); }
  }, 250);
})();
"""

IGNORED_CONSOLE = ("favicon", "GPU stall", "GL Driver Message")


def join(base, rel):
    if not base.endswith("/"):
        base += "/"
    return urllib.parse.urljoin(base, rel)


def window_min_fps(frames, window_ms):
    """Kayan pencerede (window_ms) en düşük FPS. frames: artan ms zamanları."""
    if len(frames) < 2:
        return 0.0
    worst = float("inf")
    j = 0
    for i in range(len(frames)):
        while frames[i] - frames[j] > window_ms:
            j += 1
        span = frames[i] - frames[j]
        if span >= window_ms * 0.9:
            worst = min(worst, (i - j) * 1000.0 / span)
    return 0.0 if worst == float("inf") else worst


def summarize_frames(frames):
    if len(frames) < 3:
        return None
    dts = [b - a for a, b in zip(frames, frames[1:])]
    total_s = (frames[-1] - frames[0]) / 1000.0
    dts_sorted = sorted(dts)
    p99 = dts_sorted[min(len(dts_sorted) - 1, int(len(dts_sorted) * 0.99))]
    spikes = sorted(((round((b - frames[0]) / 1000.0, 1), round(b - a)) for a, b in zip(frames, frames[1:]) if b - a >= 100),
                    key=lambda x: -x[1])[:10]
    return {
        "spikes_ge_100ms_count": sum(1 for d in dts if d >= 100),
        "spikes_top10_t_s_and_ms": spikes,
        "frames": len(frames),
        "seconds": round(total_s, 1),
        "fps_avg": round((len(frames) - 1) / total_s, 1),
        "fps_median": round(1000.0 / statistics.median(dts), 1),
        "fps_min_1s": round(window_min_fps(frames, 1000), 1),
        "fps_min_250ms": round(window_min_fps(frames, 250), 1),
        "frame_ms_p99": round(p99, 1),
        "frame_ms_worst": round(max(dts), 1),
    }


def correlate(data, long_ms, pad_ms=60.0):
    """Her uzun kareyi (>= long_ms) çakışan oyun olaylarına, longtask'a ve JS heap düşüşüne (GC) eşler."""
    frames, events = data["frames"], data["events"]
    out = []
    heap_pairs = list(zip(data["heapT"], data["heap"]))
    for k in range(1, len(frames)):
        dt = frames[k] - frames[k - 1]
        if dt < long_ms:
            continue
        lo, hi = frames[k - 1] - pad_ms, frames[k] + pad_ms
        evs = [e for e in events if lo <= e["t"] <= hi]
        lts = [[round(s - frames[0]), round(d)] for s, d in data["longtasks"] if s + d >= frames[k - 1] and s <= frames[k]]
        gc = any(h0 - h1 > 4 * 1024 * 1024 for (t0, h0), (t1, h1) in zip(heap_pairs, heap_pairs[1:])
                 if t1 >= frames[k - 1] and t0 <= frames[k])
        out.append({"t_s": round((frames[k - 1] - frames[0]) / 1000.0, 2), "ms": round(dt),
                    "events": [(e["e"] + (f" [{e['d']:.0f} ms]" if "d" in e else "")) for e in evs][:12],
                    "longtask_ms": lts, "heap_drop_gt4MiB": gc})
    return out


def main():
    ap = argparse.ArgumentParser(description="Web performans ölçümü (Playwright, Chromium).")
    ap.add_argument("--root", default="http://localhost:8000/", help="vitrin kök URL'si")
    ap.add_argument("--game", default="bug-bash-arena", help="oyun slug'ı")
    ap.add_argument("--seconds", type=int, default=60, help="maç ölçüm süresi (sn)")
    ap.add_argument("--min-fps", type=float, default=55.0, help="ortalama FPS hedefi")
    ap.add_argument("--headed", action="store_true", help="görünür pencere / gerçek GPU (varsayılan: headless SwiftShader)")
    ap.add_argument("--keep-human", action="store_true",
                    help="slot 1'i Klavye 1 bırak (1 insan + 3 bot); varsayılan 4 bot")
    ap.add_argument("--level", choices=["easy", "medium", "hard"], default="medium",
                    help="bot zorluğu (Kolay botlar çok bomba koyar: zincir patlama stresi için)")
    ap.add_argument("--probe", action="store_true",
                    help="URL'ye ?perf=1 ekler: oyundaki PerfProbe olayları (window.__perfEvents) toplanır ve uzun karelerle eşleştirilir")
    ap.add_argument("--warm", default="", help="deney: oyun içi ön ısıtma (?warm=audio) ile ilk-kullanım takılmasını A/B ölç (--probe ile)")
    ap.add_argument("--exp", default="", help="deney anahtarları (?exp=nobots,noanim,nohud; --probe ile; T-61)")
    ap.add_argument("--long-ms", type=float, default=100.0, help="uzun kare eşiği (ms)")
    ap.add_argument("--mobile", action="store_true",
                    help="Chrome cihaz emülasyonu Pixel 7 (dokunmatik, 412x915 @2,625x) (T-58)")
    ap.add_argument("--cpu-slowdown", type=float, default=1.0, help="CDP Emulation.setCPUThrottlingRate (ör. 4)")
    ap.add_argument("--menu-seconds", type=int, default=0,
                    help="menü açıldıktan sonra bu kadar sn FPS ölç (arkada dönen 3D arena; T-51/T-58)")
    ap.add_argument("--width", type=int, default=1280)
    ap.add_argument("--height", type=int, default=720)
    ap.add_argument("--start-text", default="Oynamak için tıkla")
    ap.add_argument("--boot-timeout", type=int, default=120, help="başlatma ekranı için bekleme (sn)")
    ap.add_argument("--json", help="sonucu JSON olarak yaz")
    ap.add_argument("--screenshots", help="ekran görüntüleri klasörü")
    args = ap.parse_args()

    try:
        from playwright.sync_api import sync_playwright
    except ImportError:
        print("HATA: Playwright yok. Kurulum: pip install playwright && python3 -m playwright install chromium",
              file=sys.stderr)
        return 2

    url = join(join(args.root, "games/"), args.game + "/")
    if args.probe:
        url += "?perf=1" + (f"&warm={args.warm}" if args.warm else "") + (f"&exp={args.exp}" if args.exp else "")
    if args.screenshots:
        os.makedirs(args.screenshots, exist_ok=True)

    def shot(page, name):
        if args.screenshots:
            try:   # CPU kısıtlı + HiDPI'da ekran görüntüsü zaman aşımına düşebilir; ölçümü bozmasın
                page.screenshot(path=os.path.join(args.screenshots, f"perf_{name}.png"), timeout=90000)
            except Exception as exc:  # noqa: BLE001
                print(f"uyarı: ekran görüntüsü alınamadı ({name}): {type(exc).__name__}", file=sys.stderr)

    launch_args = ["--ignore-gpu-blocklist"]
    if not args.headed:
        launch_args += ["--use-angle=swiftshader", "--enable-unsafe-swiftshader"]
    console_lines = []
    result = {"url": url, "level": args.level, "keep_human": args.keep_human, "headed": args.headed, "viewport": f"{args.width}x{args.height}", "seconds": args.seconds}

    with sync_playwright() as pw:
        browser = pw.chromium.launch(headless=not args.headed, args=launch_args)
        if args.mobile:
            ctx = browser.new_context(**pw.devices["Pixel 7 landscape"])
            result["device"] = "Pixel 7 yatay (emülasyon)"
        else:
            ctx = browser.new_context(viewport={"width": args.width, "height": args.height})
        ctx.add_init_script(SAMPLER_JS)
        page = ctx.new_page()
        if args.cpu_slowdown > 1.0:
            cdp = ctx.new_cdp_session(page)
            cdp.send("Emulation.setCPUThrottlingRate", {"rate": args.cpu_slowdown})
            result["cpu_slowdown"] = args.cpu_slowdown
        page.on("console", lambda m: console_lines.append((m.type, m.text)) if m.type in ("error", "warning") else None)
        page.on("pageerror", lambda e: console_lines.append(("pageerror", str(e))))

        try:
            page.goto(url, wait_until="domcontentloaded")
            page.get_by_text(args.start_text, exact=False).first.wait_for(timeout=args.boot_timeout * 1000)
        except Exception as exc:  # noqa: BLE001
            print(f"HATA: başlatma ekranı gelmedi ({type(exc).__name__})", file=sys.stderr)
            browser.close()
            return 2
        now = page.evaluate("performance.now()")
        wasm_end = page.evaluate(
            "(performance.getEntriesByType('resource').filter(e => e.name.includes('.wasm'))[0] || {responseEnd: 0}).responseEnd")
        result["boot_ms"] = round(now - wasm_end)
        result["boot_note"] = "wasm responseEnd -> başlatma ekranı görünür (pck indirmesi dahil olabilir)"
        shot(page, "1_boot")

        # Başlatma tıklaması -> ses/odak -> menü
        page.get_by_text(args.start_text, exact=False).first.click()
        page.wait_for_timeout(2500)
        shot(page, "2_splash")
        kb = page.keyboard
        kb.press("Enter")            # "Başlamak için tıkla / bir tuşa bas"
        page.wait_for_timeout(2000)
        shot(page, "3_menu")
        if args.menu_seconds:
            page.evaluate("window.__perf.on = true")
            page.wait_for_timeout(args.menu_seconds * 1000)
            page.evaluate("window.__perf.on = false")
            menu_frames = page.evaluate("window.__perf.frames.slice()")
            result["menu_fps"] = summarize_frames(menu_frames)
            page.evaluate("window.__perf.frames.length = 0; window.__perf.longtasks.length = 0")
            shot(page, "3b_menu_after")
        kb.press("Enter")            # Oyna
        page.wait_for_timeout(1000)
        kb.press("Enter")            # Botlara karşı (1 oyuncu + 3 bot)
        page.wait_for_timeout(1000)
        # Seçenekler: 0 Kapalı, 1 Klavye 1, 2 Klavye 2, 3 Gamepad, 4 Bot Kolay, 5 Orta, 6 Zor.
        # Ön ayar (botlara karşı): slot 1 = Klavye 1 (1), slot 2-4 = Orta (5). Hepsini --level botuna çevir.
        target = {"easy": 4, "medium": 5, "hard": 6}[args.level]
        current = [1, 5, 5, 5]
        for i in range(4):
            if i == 0 and args.keep_human:
                delta = 0
            else:
                delta = target - current[i]
            for _ in range(abs(delta)):
                kb.press("ArrowRight" if delta > 0 else "ArrowLeft")
                page.wait_for_timeout(200)
            if i < 3:
                kb.press("ArrowDown")
                page.wait_for_timeout(150)
        shot(page, "4_slots")
        for _ in range(2):           # slot 4 -> arena -> Başla
            kb.press("ArrowDown")
            page.wait_for_timeout(150)
        kb.press("Enter")            # Başla
        page.wait_for_timeout(500)   # geri sayım + çizerek ısındırma sürerken (T-32c: artefakt kontrolü)
        shot(page, "4b_countdown_a")
        page.wait_for_timeout(1000)
        shot(page, "4c_countdown_b")
        page.wait_for_timeout(4500)  # sayım + tur girişi
        shot(page, "5_match_start")

        # Ölçüm
        page.evaluate("window.__perf.on = true")
        heap0 = page.evaluate("performance.memory ? performance.memory.usedJSHeapSize : 0")
        half = args.seconds // 2
        page.wait_for_timeout(half * 1000)
        shot(page, "6_match_mid")
        page.wait_for_timeout((args.seconds - half) * 1000)
        shot(page, "7_match_end")
        page.evaluate("window.__perf.on = false")
        data = page.evaluate("({frames: window.__perf.frames, heap: window.__perf.heap, heapT: window.__perf.heapT,"
                             " longtasks: window.__perf.longtasks, events: window.__perfEvents || []})")
        mem = page.evaluate(
            "(() => { try { const m = window.Module && window.Module.HEAPU8; return m ? m.length : 0 } catch (e) { return 0 } })()")
        browser.close()

    summary = summarize_frames(data["frames"])
    result["fps"] = summary
    heaps = [h for h in data["heap"] if h]
    if heaps or heap0:
        mib = 1024 * 1024
        result["js_heap_mib"] = {"start": round(heap0 / mib, 1), "max": round(max(heaps + [heap0]) / mib, 1),
                                 "end": round((heaps[-1] if heaps else heap0) / mib, 1)}
    result["wasm_memory_mib"] = round(mem / (1024 * 1024), 1) if mem else None
    noisy = [(t, x) for t, x in console_lines if not any(s in x for s in IGNORED_CONSOLE)]
    result["console"] = [f"{t}: {x[:200]}" for t, x in noisy]
    result["events_total"] = len(data["events"])
    result["long_frames"] = correlate(data, args.long_ms)

    print(f"URL: {url}  ({'gerçek GPU' if args.headed else 'SwiftShader (yazılım GL)'}, {args.width}x{args.height})")
    print(f"Açılış (indirme hariç): {result['boot_ms']} ms")
    if summary:
        print("FPS: ort {fps_avg} · medyan {fps_median} · min(1 sn) {fps_min_1s} · min(0,25 sn) {fps_min_250ms} · "
              "kare p99 {frame_ms_p99} ms · en kötü kare {frame_ms_worst} ms  ({frames} kare / {seconds} sn)".format(**summary))
        print("  >=100 ms kare sayısı: {spikes_ge_100ms_count}; en kötü 10 (ölçüm başından sn, ms): {spikes_top10_t_s_and_ms}".format(**summary))
    else:
        print("FPS: ölçüm yok (kare toplanamadı)")
    if result.get("menu_fps"):
        print("MENÜ FPS: ort {fps_avg} · medyan {fps_median} · min(1 sn) {fps_min_1s} · p99 {frame_ms_p99} ms · "
              ">=100 ms kare {spikes_ge_100ms_count} ({frames} kare / {seconds} sn)".format(**result["menu_fps"]))
    if "js_heap_mib" in result:
        print("JS heap (MiB): {start} -> en yüksek {max} -> son {end}".format(**result["js_heap_mib"]))
    print(f"Konsol hata/uyarı: {len(noisy)}")
    for line in result["console"][:20]:
        print("  " + line)

    if args.probe:
        print(f"Probe olayı: {result['events_total']}; uzun kare (>= {args.long_ms:.0f} ms): {len(result['long_frames'])}")
        for lf in result["long_frames"]:
            print(f"  t={lf['t_s']:>6} sn  {lf['ms']:>5} ms  longtask={lf['longtask_ms']}  gc={lf['heap_drop_gt4MiB']}")
            for e in lf["events"]:
                print(f"        · {e}")

    if args.json:
        os.makedirs(os.path.dirname(os.path.abspath(args.json)), exist_ok=True)
        with open(args.json, "w", encoding="utf-8") as f:
            json.dump(result, f, ensure_ascii=False, indent=2)

    if not summary:
        return 2
    bad = summary["fps_avg"] < args.min_fps or any(t in ("error", "pageerror") for t, _ in noisy)
    print("SONUÇ: " + ("HEDEF TUTMADI" if bad else "hedefler tuttu"))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
