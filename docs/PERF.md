# PERF — bot dayanıklılığı ve web performansı (T-32)

Ölçüm tarihi: 2026-12-03 · main: T-35 (#39), T-36 (#40), T-21c (#38) dahil · Özel şablon (19,60 MiB wasm).
Makine: MacBook, **Apple M1, 8 çekirdek, 8 GB RAM**, macOS 26.7.3. Tarayıcı: Playwright Chromium 159, 1280×720, `--headed` (gerçek GPU, Metal/ANGLE).
Araçlar: `games/bug-bash-arena/tests/bot_sim.gd` (headless sim), `tools/perf_web.py` (web ölçümü). Ham sonuçlar `build/perf/*.json` (commit'li değil).

## 1. Bot dayanıklılık (headless, `bot_sim.gd`)
| Senaryo | Maç | Maç kazanan dağılımı (slot 0..3) | Ort. maç / tur (sn) | Beraberlik (tur) | Sudden death'e kalan tur | Kendi bombasıyla ölüm (oyuncu-tur başına) | Takılma |
|---|---:|---|---|---:|---:|---:|---|
| 4 Orta | 100 | 24 / 25 / 26 / 25 → **%24–26** | 836,7 / 104,4 | %6,1 | **%97,1** | 0,027 (kışkırtılmamış 0,007) | yok (0 bitmemiş tur, 1 maç 12 tur sınırında kesildi) |
| 2 Orta | 50 | 16 / 34 → **%32 / %68** | 412,3 / 92,4 | %3,6 | %91,5 | 0,034 (0,020) | yok |
| 4 Kolay | 50 | 7 / 15 / 8 / 10, berabere maç 10 → %14–30 | 876,6 / 89,4 | **%39,4** | %55,7 | **0,289** (0,155) | yok; **13/50 maç 12 tur sınırında kesildi** |

Tur kazananı, 4 Orta, tur sırasına göre (r0..r3): belirgin kayma yok (r3'te slot 0 %17, slot 1 %31).

Değerlendirme
- **Slot adaleti (4 oyuncu):** her slot %15–35 aralığında → geçti. **2 oyuncuda ise slot 1 %68** kazanıyor (aralık dışı); 2 kişilik başlangıç köşeleri/oyuncu sırası kaynaklı olabilir.
- **Takılı kalma / sonsuz döngü:** yok; her tur 120 sn içinde bitti (`all_rounds_finished = true`, 3 senaryoda da).
- **Orta botlar pasif:** turların %97'si sudden death'e kalıyor, ölümlerin çoğu (2144) sunucu kasası. Ort. maç ≈ 14 dk (hedef kitle için uzun).
- **Kolay botlar kendi bombasıyla çok ölüyor** (tur başına oyuncu başı 0,29; Orta'da 0,03). Tasarım gereği "hata" olsa da %39 beraberlik ve 12 tur sınırı hissi bozar.

### Sonnet için (oyun kodu; ben değiştirmedim)
1. Orta/Zor bot saldırganlığı: turların %97'si sudden death'e kalıyor → bot `aggression`/kutu kırma önceliği artırılmalı, maç süresi 14 dk → hedef 5–7 dk.
2. 2 oyunculu maçta slot 1 avantajı (%68/32): başlangıç köşeleri (slot→köşe eşlemesi) ve tick sırası 2 oyuncuda gözden geçirilmeli (T-35 adaleti 4 oyuncu için doğrulandı).
3. Kolay bot `careless` oranı beraberlik/12 tur kesilmesini yükseltiyor (%39 / 13 maç).

## 2. Web performansı (`tools/perf_web.py`)
Akış: açılış → "Oynamak için tıkla" → menü → Botlara karşı → 4 bot → Başla → ölçüm. rAF örneklemesi (60 Hz ekran). Açılış = wasm indirmesi bittikten sonra başlatma ekranına kadar.

| Senaryo | Süre | FPS ort | Medyan | En düşük 1 sn | En düşük 0,25 sn | Kare p99 | En kötü kare | ≥100 ms kare | JS heap (MiB) | Konsol |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---|---|
| 4 Orta bot | 60 sn | **59,5** | 59,9 | 50,8 | 29,9 | 17,7 ms | 134 ms | — | 94 → 96 | hata yok |
| 4 Orta bot (sudden death dahil) | 100 sn | **58,1** | 59,9 | 29,5 | 17,1 | 17,7 ms | 1883 ms | — | 95 → **147** → 102 | hata yok |
| 4 Kolay bot (çok bomba) | 60 sn | **28,2** | 59,9 | **4,0** | 4,3 | 400 ms | **4767 ms** | — | 96 → 107 | hata yok |
| 4 Kolay bot, tekrar 1 | 60 sn | 40,4 | 59,9 | 1,1 | 4,0 | 333 ms | 949 ms | 61 | 99 → 106 | hata yok |
| 4 Kolay bot, tekrar 2 | 60 sn | 45,9 | 59,9 | 8,1 | 4,0 | 200 ms | 833 ms | 56 | 99 → 111 | hata yok |
| 4 Orta, yazılım GL (SwiftShader) | 58 sn | 0,3 | — | — | — | — | — | — | 98 | hata yok (**anlamsız**, bkz. not) |

- **Açılış (indirme hariç):** 1,7–3,7 sn (wasm hazır → başlatma ekranı; pck indirmesi dahil olabilir).
- **Hedef (≥ 55 FPS ort., hata yok):** sakin maçta (Orta botlar) **geçti**; bombanın çok olduğu maçta (Kolay botlar) **geçmedi**: medyan 60 FPS ama ortalama 28–46, çünkü rastgele **100–900 ms'lik takılmalar** (hatta tek seferde 4,8 sn) oluşuyor. Konsolda hata/uyarı yok.
- **Zincir patlama anı:** ayrı olayı işaretleyemiyorum (oyun içi olay kancası yok); patlama yoğun maçlardaki en düşük 0,25 sn'lik pencere 4 FPS. Takılmalar maç boyunca dağınık (ör. 3,1 / 17,4 / 41,4 sn), yani tek seferlik açılış derlemesi değil, **patlamalarla tekrarlanıyor**.
- **Bellek:** JS heap 95–147 MiB, sızıntı belirtisi yok (sonda düşüyor). Godot'nun wasm belleği JS heap'te görünmez; ölçülemedi.
- **Not (SwiftShader):** headless Chromium yazılım GL'de 3D sahne 0,3 FPS'e iniyor; performans ölçümü için `--headed` (gerçek GPU) şart. CI'da çalıştırılmamalı.

### Sonnet için (oyun kodu; ben değiştirmedim)
1. **Patlama takılmaları (en önemli):** `assets/vfx/vfx_explosion.gd`, `vfx_crate_break.gd`, `vfx_fuse.gd` her patlamada koddan yeni `StandardMaterial3D`/`ShaderMaterial`, mesh, `CPUParticles3D` ve `OmniLight3D` oluşturuyor. Compatibility (WebGL2) renderer'da yeni materyal/ışık sayısı değişimi shader derlemesini tetikleyip yüzlerce ms'lik takılma üretebilir. **Doğrulanmış değil (profil çıkarmadım).** Öneri: materyalleri/mesh'leri bir kez oluşturup paylaş (statik önbellek), oyun açılışında "ısındırma" (tüm VFX tiplerini görünmez bir kez çiz), `OmniLight3D`'yi havuzla (hep aynı sayıda ışık sahnede dursun, yalnızca enerjisi değişsin). Hızlı doğrulama: "Az efekt" açıkken (ışık kapalı) aynı Kolay-bot senaryosunu tekrar ölç.
2. Sudden death ve yoğun anlarda 1,9 sn'lik tek takılma (Orta, 100 sn): aynı sınıf neden olabilir.

## 3. Takılma analizi (T-32b)
Taban: main + #52 (T-21d statik önbellek, OmniLight kaldırıldı, `prewarm()` bağlı). `perf_web.py --headed --probe --level easy`, M1.
Yöntem: oyunda `scripts/core/perf_probe.gd` (yalnızca web + URL'de `?perf=1`; aksi halde hiçbir şey yapmaz; autoload değil, `ArenaView._ready` içinde tek satır `PerfProbe.attach(state)`). `window.__perfEvents`'e GameState sinyallerini, `Audio.sfx/_stream`, `Assets.model/vfx` çağrılarını (süreleriyle) ve >80 ms karelerde önceki karenin `TIME_PROCESS / TIME_PHYSICS_PROCESS / render-CPU` değerlerini yazar. `perf_web.py` her uzun kareyi (≥100 ms) çakışan olaylara, `longtask`'a ve JS heap düşüşüne (GC) eşler. Ham: `build/perf/probe*.json`.

### Bulgu: ilk-kullanım takılmaları, maç başına tekrarlanabilir
5 koşunun hepsinde (60 sn, 4 Kolay bot) ilk 12 saniyede aynı kalıp:
| Olay (ilk kez) | Takılma | Koşulardaki görülme |
|---|---:|---|
| İlk `bomb_placed` (bmb_commit + vfx_fuse + sfx) | 450–520 ms | 3/5 (diğerlerinde ilk bomba ölçüm penceresi öncesinde) |
| İlk `explosion_started` + `crate_destroyed` | 650–900 ms | 5/5 |
| Hemen ardından (~0,8 sn sonra, kesintisiz) ikinci takılma | 430–830 ms | 5/5; bu karede Godot'nun kendi `process` süresi 775–870 ms |
| İlk `powerup_spawned` (pwr_*.glb + vfx_powerup_spawn) | 150–180 ms | 3/5 |
| İlk eleme / tur sonu (vfx_eliminate, vfx_confetti) | 130–220 ms | 2/5 |
Toplam: maçın ilk saniyelerinde ≈ 2–3 sn'lik donma; sonra temiz. Ortalama 5,0 kare ≥ 100 ms / koşu (2,6 kare ≥ 400 ms), FPS ort 57,8.

### Hipotezler
| Hipotez | Sonuç | Kanıt |
|---|---|---|
| Model yükleme (pwr_*.glb, bmb_commit) | **Yükleme maliyeti çürütüldü** | `Assets.model` `load()+instantiate()` 2–3 ms (ölçüldü); ilk *çizim* maliyeti aşağıda |
| İlk ses akışı çözme | **Çürütüldü** | `_stream()` yükleme 2–3 ms; tüm sfx'leri -80 dB'de önceden çalan deneyde (`warm=audio`, 3 koşu) takılmalar aynen sürdü (ilk 12 sn: 2,7 kare/koşu, taban 3,2; ≥400 ms: 2,0 vs 2,6) |
| GC | **Çürütüldü** | hiçbir uzun karede >4 MiB'lik JS heap düşüşü yok; heap 95–110 MiB sabit |
| İlk eleme (ghost/shader) | **Kısmen doğrulandı** | eleme/tur sonu karesinde 130–220 ms; ama asıl yük patlama/bomba |
| Sudden death kasası | **Doğrulanmadı** | 60 sn'lik koşularda sudden death'e girilmedi; 100 sn Orta koşusunda 1,9 sn'lik tek takılma görülmüştü (T-32), probe ile yeniden yakalanmadı |
| **İlk çizimde GPU/sürücü tarafı derleme (shader/doku)** | **Büyük ölçüde doğrulandı** | takılmalar Godot'nun ölçtüğü `render_cpu` (3–5 ms) ve çoğunlukla `process` (10 ms) dışında kalıyor (stall tarayıcı/GPU sürücüsünde, ana iş parçacığında `longtask` olarak görünüyor); yalnızca yeni bir efekt/model *ilk kez ekranda çizilirken* oluşuyor; aşağıdaki deney bunu kesin gösteriyor |

### Deney: `?perf=1&warm=draw` (geri sayımda her efekti/modeli gerçekten bir kez çiz)
`PerfProbe._warm_draw()` maç kurulumunun 0,3 sn sonrası FxDirector işleyicilerini (explosion, crate_break, powerup_spawn, eliminate, round_ended→confetti) ve bomba + 7 `pwr_*` modelini arena ortasında çağırır (kamerada görünür).
| Koşu (60 sn, 4 Kolay bot) | Taban (5 koşu) | `warm=draw` (5 koşu) |
|---|---:|---:|
| ortalama FPS | 57,8 | **58,9** |
| ≥100 ms kare / koşu | 5,0 | **1,4** |
| ≥400 ms kare / koşu | 2,6 | **0,8** |
| ilk 12 sn'de ≥100 ms kare / koşu | 3,2 | **0,2** |
| 0 uzun karelik koşu | 0/5 | **3/5** |
→ İlk-kullanım takılmaları büyük ölçüde maç öncesine taşındı. **`prewarm()` (T-21d) bunu yapmıyor çünkü yalnızca nesne/materyal oluşturuyor; Compatibility renderer shader/dokuyu ilk *çizimde* derlediği için kaynaklar çizilmedikçe ısınmıyor.**
Kalan: `warm=draw` ile bile 2/5 koşuda 350–950 ms'lik seyrek takılma sürdü (ör. 48. sn'de bir patlama 952 ms, 43. sn'de p3'ün bombası 401 ms): yeni bir materyal varyantı (farklı oyuncu rengi, farklı kol uzunluğu/şeffaflık durumu, başka bir pwr türü) ilk kez çiziliyor olabilir. Tek tek kanıtlanmadı.

### Düzeltme önerisi (Sonnet/Opus için; kodu ben değiştirmedim, deney yalnızca PerfProbe'da)
1. **Çizerek ısındırma** (`warm=draw`'ın kalıcı hali): maç sahnesi kurulunca ilk geri sayım karelerinde (veya "Tur 1" kartı arkasında opak bir `ColorRect` ile örtülüyken) FxDirector `PREWARM_KEYS`'in her birini ve `bmb_commit` + 7 `pwr_*` modelini **kamerada, görünür** bir kez 2–3 kare boyunca çiz, sonra `queue_free`. Şu anki `prewarm(parent)` yalnızca oluşturuyor, çizmiyor.
2. Isındırmayı oyuncu başına renkler (4 `Assets.PLAYER_COLORS`) ve farklı patlama kol sayıları/şeffaflık değerleri için de kapsa (kalan seyrek takılmalar).
3. Aynı kalıp menüden maça geçişte yapılırsa ilk maç çizimi "Oynamak için tıkla" ekranında ısınır; hedef: ilk 12 sn'de 0 kare ≥ 100 ms, ort ≥ 58 FPS.
4. Not: ilk patlamadan ~0,8 sn sonra gelen ikinci takılmada Godot'nun kendi `process` süresi 775–870 ms; bu, `vfx_crate_break` yaşam süresi sonu temizliğine (0,82 sn `queue_free`) denk geliyor olabilir ama zaman damgası eşleşmesi (takılmalar kesintisiz art arda) kesin ayırt etmiyor. `warm=draw` ikisini birden ortadan kaldırdığı için ayrıca ele alınması gerekmeyebilir.

## 3b. Kalıcı çizerek ısındırma (T-32c)

`FxDirector.warm_draw()` (arena_view `_ready` → `fx.setup` sonrası tek çağrı) maç kurulurken, geri sayım sırasında çalışır; `Settings.reduced_fx`'ten bağımsız, her zaman açıktır:
- Kamera frustum'u içinde, 3 kare boyunca (`frame_post_draw` beklenerek) GERÇEKTEN rasterize edilir: `bmb_commit` (+ fitil), 7 `pwr_*`, 4 oyuncu karakteri (animasyon klibi oynayarak), 4 blok türü, 3 patlama varyantı (1/5/9 hücre), crate_break, server_drop, powerup_spawn ×7, eliminate, confetti ×4 renk, shield.
- Üstte opak bir örtü (`CanvasLayer` 200, arena zemin rengi) olduğundan oyuncu görmez; ardından holder ve örtü `queue_free` edilir. Neon'un statik `prewarm()` işlevleri korundu (kaynak oluşturur); çizim adımı onları kullanır.
- `Audio.prewarm()`: tüm sfx akışları -80 dB'de bir kez çalınır (aşağıdaki bulgu).
- `?perf=1&warm=off` A/B için çizerek ısındırmayı kapatır (yalnız ölçümde; normal oyunda kapatılamaz).
Ekran görüntüleri (geri sayım, ısındırma sürerken): `docs/img/perf-countdown-warmup-a.png` (3), `-b.png` (2): artefakt yok.

### Yeni materyal varyantı hipotezi: ÇÜRÜTÜLDÜ; kalan takılma ses
Yalnız çizerek ısındırmayla (5 koşu, headed, Kolay, 60 sn) ort FPS 59,9 ve ≥100 ms kare 1/1/1/0/0'dı (koşu başına 0,6; ilk 12 sn'de 0,6): hedefin (≤0,5) hemen dışında. Üç kalan kare (184, 166, 117 ms; 6,7 / 4,95 / 10,2 sn) üçü de `explosion_started` + `crate_destroyed` ile ve `sfx_explosion_a/b` ilk çalışıyla çakışıyordu; Godot'nun ölçtüğü kare küçüktü (process 10,5 ms, render CPU 4,6 ms). Yeni oyuncu rengi/kol sayısı/pwr türü varyantı eklemek bunu değiştirmedi (patlama 1/5/9 hücre ve 4 renk zaten ısınıyordu), ilk patlama sesi ise çözülüp oynatıcıya ilk kez verilince takılıyordu. `warm=audio` ile birlikte çalışılınca 5 koşunun 5'inde 0 uzun kare → `Audio.prewarm()` kalıcı yapıldı. Bu yeni materyal varyantı değil, ses ilk-kullanım takılması; listeye "ilk sfx_explosion_*/diğer ses çalışı" olarak eklendi.

| Koşu (60 sn, 4 Kolay bot, headed) | Taban | T-32c nihai (5 koşu) |
|---|---:|---:|
| ortalama FPS | 57,8 | **59,9** (59,9–60,0) |
| ≥100 ms kare / koşu | 5,0 | **0,2** (0/1/0/0/0) |
| ilk 12 sn'de ≥100 ms kare / koşu | 3,2 | **0,2** (tek kare 117 ms @5,4 sn) |
| en kötü kare | – | 17–117 ms |
| konsol hatası | 0 | 0 |

Kabul: ilk 12 sn ≤0,5 ✔, toplam ≤1/koşu ✔, ort FPS ≥57 ✔; GUT + `GODOT_WEB_TEMPLATE=… sh tools/ci_local.sh` geçti. Arta kalan tek 117 ms kare (1/5 koşu) tanımlanmadı; ölçüm gürültüsü sınırında.

## 3c. Mobil emülasyon (T-58): menüdeki dönen 3D arena + maç

`perf_web.py --headed --probe --mobile --cpu-slowdown 4 --menu-seconds 20 --level easy --seconds 60` (Playwright Pixel 7 cihaz tanımı: 412×915 @2,625×, dokunmatik, mobil UA; CDP `Emulation.setCPUThrottlingRate=4`). v1.1.0-dev (T-51 arkaplan SubViewport menü).

| Koşu (3 temiz koşu) | Menü 20 sn ort FPS (min 1 sn) | Menü ≥100 ms | Maç 60 sn ort FPS (min 1 sn) | Maç ≥100 ms kare |
|---|---|---:|---|---:|
| 1 | 53,3 (44,7) | 0 | 57,2 (37,6) | 0 |
| 2 | 59,6 (56,8) | 0 | 55,8 (32,0) | 3 (101–118 ms, ilk 4 sn'de 2) |
| 3 | 59,9 (57,9) | 0 | 59,9 (51,8) | 1 (117 ms) |

Konsol hatası 0. (Ekran görüntüsü alınan ilk koşuda 30 ve 61. sn'deki 117/216 ms kareler ekran görüntüsü kaynaklıydı; tablo dışı.)
- **Menü FPS ≥ 45 → T-51b için öneri gerekmiyor** (ort 53–60, en kötü 1 sn'lik pencere 44,7).
- Önemli sınırlama: CPU 4× yavaşlatıldı ama **GPU gerçek M1**; Pixel 7'nin Mali GPU'su ve 2,625× piksel yoğunluğundaki dolgu hızı (fill-rate) bu ölçümde taklit edilmiyor. Gerçek cihaz sonucu daha kötü olabilir; kesin sonuç için gerçek telefonda `?perf=1` ile denenmeli.

### Mobil 3 botlu maç: netlik, FPS, patlama (T-61)
`perf_web.py --headed --mobile --cpu-slowdown N --level hard --seconds 30 --probe` (4 Zor bot; Pixel 7 **yatay** 863×360 @2,625×; `--mobile` artık yatay cihaz tanımı kullanır, dikeyde "telefonu çevir" örtüsü tıklamayı engelliyordu). `--exp nobots,noanim,nohud` (yalnız `?perf=1` ile) bileşen kapatma deneyidir.

- **Netlik (asıl "çamur" nedeni):** T-43b dokunmatikte 3B ölçeği %85 yapıyordu; GL Compatibility'de bu bilinear büyütme demek, kenarlar yumuşuyordu. Artık ayar **Otomatik** (varsayılan, hepsinde): %100 başlar, ortalama FPS iki ardışık 2 sn'lik pencerede < 46 ise 1,0→0,85→0,75→0,65 basamak iner, geri çıkmaz (`scripts/view/auto_quality.gd`). Eski %85 kayıtları Otomatik'e göçürülür (`meta/quality_version`).
- **Patlama:** T-43b'nin dokunmatik varsayılanı `reduced_fx=true` idi: alev şeridi donuk (`flow_speed 0`), parlama yok, duman 16 parçacık. Varsayılan artık tam efekt; "Az efekt" açıkken de alev akar (parlama ışık hassasiyeti için kapalı kalır).
- **CPU:** HUD her karede Label metnini/tema rengini/panel anchor'larını yeniden yazıyordu (dokunmatik yerleşimde her kare yeniden yerleşim); yalnız değişince yazılır. Bot AI: `_escape_area` bileşen başına bir kez tarar ve eşik aşılınca durur (kararlar **birebir aynı**: bot_sim JSON eşit).
- **Ölçüm uyarısı:** makine yüklüyken (load 20+) aynı build 28 FPS, sakinken 54 FPS verdi; tablo yalnızca sakin makinede alınan, kodlar arası dönüşümlü koşulardır. Gerçek telefonun Mali GPU'su ve doldurma hızı emüle edilemez (yukarıdaki sınırlama).

## 4. Tekrarlama

```
sh tools/build_site.sh                       # (GODOT_WEB_TEMPLATE=<zip> ile özel şablon)
python3 tools/serve_subpath.py --dir build/site --port 8000 &
python3 tools/perf_web.py --headed --seconds 60 --level medium --json build/perf/web.json --screenshots build/perf
python3 tools/perf_web.py --headed --seconds 60 --level easy       # çok bomba / zincir patlama stresi
python3 tools/perf_web.py --headed --probe --level easy             # uzun kare ↔ oyun olayı tablosu (T-32b)
python3 tools/perf_web.py --headed --probe --warm off --level easy  # ısındırma kapalı taban (A/B)
godot --headless --path games/bug-bash-arena -s tests/bot_sim.gd -- --matches 100 --players 4 --level 1 --seed 1000
```
Sınırlar: tek makine (M1), tek tarayıcı (Chromium), 60 Hz ekran; Firefox/Safari ve düşük donanım ölçülmedi. Zincir patlama anı ayrı işaretlenemedi.
