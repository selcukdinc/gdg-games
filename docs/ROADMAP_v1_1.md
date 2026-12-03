# Yol haritası v1.1 — "Merge Conflict Online"

Kullanıcı istekleri (2026-12-03): çok daha iyi UI/UX + görünür sürüm numarası; GDG temalı karakterler (Google maskotları:
Flutter'ın mavi kuşu Dash, yeşil Android robotu — GDG on Campus kullanım hakkı kullanıcı beyanı); daha iyi sesler; aksiyon
perklerinin daha sık düşmesi; çevrimiçi lobi (herkese açık / parolalı / özel + davet linki, listeleme), ms cinsinden ping,
GDG'ye özgü anlık emoji; 2 kişi gamepad ile. Testler ihmal edilmez.

Çalışma kuralı: 03:30–07:00 arası yalnız Gemini (Antigravity) ajanları + şef; 07:00'dan sonra Claude ajanları döner.

## Faz 4 (paralel, Gemini) — 03:30–07:00
| Kart | Sahip | Alan (dosya sahipliği) |
| --- | --- | --- |
| T-50 GDG karakterleri | Neon | assets/models/chr_*.glb, assets/_src/build_characters.py, assets/concepts/ |
| T-51 UI/UX yenileme + sürüm etiketi | Neon-2 | scripts/ui/*, scripts/view/hud.gd, assets/ui/* (touch hariç), site/ görsel dili |
| T-52 GDG emoji seti | Neon-2 (T-51'den önce, kısa) | assets/ui/emoji/ |
| T-53 Çevrimiçi sunucu | Gemini Net-Sunucu | server/, wrangler.jsonc, tools/net_e2e.py |
| T-54 Çevrimiçi istemci + 2 gamepad | Gemini Net-İstemci | scripts/net/*, scripts/ui/online_*.gd, arena_view.gd (yalnız komut kaynağı soyutlaması), input_router.gd |
| T-55 Ses yenileme | Gemini Ses | assets/audio/*, scripts/core/audio.gd |
| T-56 Perk dengesi + testler | Şef | scripts/sim/match_config.gd, tests/ |

## Faz 5 (07:00 sonrası, Claude + Gemini)
- Sonnet: T-43 dokunmatik cilası, T-30a-2 bot temposu, çevrimiçi entegrasyon incelemesi/düzeltmeleri.
- Haiku: kabul listesine çevrimiçi + mobil maddeleri, CONTROLS/INTEGRATION/CREDITS (maskot atıfları), T-33 kabul koşusu.
- Site istasyonu: çevrimiçi yük testi (8 lobi × 4 istemci), mobil performans.

## Faz 6 — v1.1.0 sürümü (kullanıcı onayı)
