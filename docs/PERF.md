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

## 3. Tekrarlama
```
sh tools/build_site.sh                       # (GODOT_WEB_TEMPLATE=<zip> ile özel şablon)
python3 tools/serve_subpath.py --dir build/site --port 8000 &
python3 tools/perf_web.py --headed --seconds 60 --level medium --json build/perf/web.json --screenshots build/perf
python3 tools/perf_web.py --headed --seconds 60 --level easy       # çok bomba / zincir patlama stresi
godot --headless --path games/bug-bash-arena -s tests/bot_sim.gd -- --matches 100 --players 4 --level 1 --seed 1000
```
Sınırlar: tek makine (M1), tek tarayıcı (Chromium), 60 Hz ekran; Firefox/Safari ve düşük donanım ölçülmedi. Zincir patlama anı ayrı işaretlenemedi.
