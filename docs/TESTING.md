# Test kapsamı (T-59)

Çalıştırma: `godot --headless --path games/bug-bash-arena -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit` (GUT 9.7.1; toplam ≈ 25–30 sn, bütçe ≤ 60 sn).
Yeni worktree'de önce `godot --headless --path games/bug-bash-arena --import` (class_name önbelleği). Bot ölçümü: `tests/bot_sim.gd` (GUT değil, `docs/PERF.md`/T-30a).

## Kaynak → test

| Kaynak | Çalıştıran test dosyaları | Not |
|---|---|---|
| `scripts/sim/game_state.gd`, `bomb_state`, `player_state`, `player_command`, `match_config` | `test_game_state_core`, `test_game_state_rules`, `test_fairness`, `test_bot`, `test_coverage_t59` (perk oranı, 3 tohum) | Çekirdek kurallar, perkler, sudden death, adalet (T-35) |
| `ai/bot_brain.gd` | `test_bot`, `bot_sim` (ölçüm) | Güvenlik/kaçış, tuzak; seviye farkı bot_sim ile |
| `scripts/net/protocol.gd`, `lockstep.gd` | `test_net_client`, `test_coverage_t59` | Kodlama, 2000 tick determinizm, catchup, uyarlamalı input_delay 4/5 |
| `scripts/net/fake_server.gd`, `net_client.gd`, `online_session.gd`, `command_source.gd` | `test_net_client`, `test_coverage_t59` | Lobi akışı, yeniden bağlanma, tam maç (2 istemci, 3+ tur, maç sonu, yeniden oda) |
| `scripts/core/input_router.gd` | `test_touch`, `test_menu`, `test_net_client` | Slot/cihaz, kenar tetik, çevrimiçi yerel klavye+oklar |
| `scripts/core/match_setup.gd` | `test_menu`, `test_touch`, `test_net_client` | Presetler, bind_inputs, Dokunmatik 2 |
| `scripts/core/settings.gd` | `test_coverage_t59` (kaydet/yükle), `test_menu`, `test_touch` | |
| `scripts/core/audio.gd` | `test_menu` (müzik maç sinyallerini izler) | SFX sentezi/ses dosyaları test edilmiyor |
| `scripts/ui/menu.gd` | `test_menu`, `test_touch` | Ekranlar, slotlar, ayarlar |
| `scripts/ui/match_overlay.gd` | `test_menu` (duraklat, maç sonu düğmeleri), `test_coverage_t59` (kazanan, istatistik, düğme metinleri) | |
| `scripts/ui/touch_controls.gd` | `test_touch`, `test_view` | Joystick, kenar tetik, çoklu dokunma, bölünmüş ekran, tonlama |
| `scripts/ui/online_*.gd` | `test_net_client` | Yerleşim, odak/iptal gezintisi, davet akışı |
| `scripts/view/arena_view.gd`, `hud.gd` | `test_view`, `test_menu` | Poz, HUD kartları, dokunmatik yerleşim |

## Testi OLMAYAN yollar (bilinen boşluklar)

- `scripts/view/fx_director.gd` ve VFX/ışık/kamera sarsıntısı: yalnızca maç sahnesi kurulurken dolaylı çalışır (test_view); görsel doğruluk elle/ekran görüntüsüyle bakılır.
- `scripts/ui/ui_kit.gd`: yalnız menü testleri üzerinden dolaylı.
- `scripts/core/audio.gd` çalma yolları (ses dosyası yoksa sessiz geçer), `perf_probe.gd`, `boot.gd`, `assets.gd` (GLB yükleme/greybox yedeği dolaylı).
- Gerçek WebSocket/sunucu: FakeServer ile simüle edilir; canlı e2e `server` deposunda (T-53b) ve `tools/net_load.mjs` (T-58).
- Gerçek dokunmatik donanım/Safari davranışı: DevTools emülasyonu elle; GUT yalnız olay mantığını sınar.
