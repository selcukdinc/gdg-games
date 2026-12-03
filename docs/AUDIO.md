# Ses tasarımı ve anahtarları — Merge Conflict (slug: bug-bash-arena)

Tüm ses dosyaları `games/bug-bash-arena/assets/audio/<anahtar>.ogg` yolundadır (`res://assets/audio/<anahtar>.ogg`).
Kaynak sentez betiği: `games/bug-bash-arena/assets/_src/audio/generate_audio.py` (deterministik, yeniden üretilebilir, **CC0 1.0**).
Lisans özeti: [CREDITS.md](../CREDITS.md).

Format: 44,1 kHz stereo OGG Vorbis. Toplam ses boyutu **1,13 MB** (sınır ≤ 1,30 MB); toplam müzik **0,81 MB** (sınır ≤ 1,50 MB).

## Bus düzeni (`default_bus_layout.tres`)

| Bus | Hedef | Efektler | Ayarlar kaydırıcısı |
| --- | --- | --- | --- |
| `Master` | — | `AudioEffectHardLimiter` (ceiling -0,3 dB) | `Settings.master_volume` |
| `Music` | `Master` | — | `Settings.music_volume` (-4 dB headroom) |
| `SFX` | `Master` | `AudioEffectHardLimiter` (ceiling -0,5 dB) | `Settings.sfx_volume` |
| `UI` | `Master` | — | `Settings.sfx_volume` |

## Ses dosyaları tablosu

### Efektler (`sfx_*`)

| Dosya | Kaynak | Lisans | Süre (sn) | Boyut (KB) | Döngü |
| --- | --- | --- | ---: | ---: | --- |
| `sfx_bomb_place.ogg` | `assets/_src/audio/generate_audio.py` (`gen_bomb_place`) | CC0 1.0 | 0,22 | 4,6 | hayır |
| `sfx_fuse.ogg` | `assets/_src/audio/generate_audio.py` (`gen_fuse_loop`) | CC0 1.0 | 2,00 | 78,2 | **evet** |
| `sfx_explosion_a.ogg` | `assets/_src/audio/generate_audio.py` (`gen_explosion(0)`) | CC0 1.0 | 1,15 | 24,7 | hayır |
| `sfx_explosion_b.ogg` | `assets/_src/audio/generate_audio.py` (`gen_explosion(1)`) | CC0 1.0 | 1,05 | 23,4 | hayır |
| `sfx_crate_break.ogg` | `assets/_src/audio/generate_audio.py` (`gen_crate_break`) | CC0 1.0 | 0,42 | 7,2 | hayır |
| `sfx_powerup_spawn.ogg` | `assets/_src/audio/generate_audio.py` (`gen_powerup_spawn`) | CC0 1.0 | 0,38 | 6,7 | hayır |
| `sfx_powerup_collect.ogg` | `assets/_src/audio/generate_audio.py` (`gen_powerup_collect`) | CC0 1.0 | 0,48 | 7,1 | hayır |
| `sfx_powerup_action.ogg` | `assets/_src/audio/generate_audio.py` (`gen_powerup_action`) | CC0 1.0 | 0,58 | 11,1 | hayır |
| `sfx_powerup_bad.ogg` | `assets/_src/audio/generate_audio.py` (`gen_powerup_bad`) | CC0 1.0 | 0,52 | 7,9 | hayır |
| `sfx_shield.ogg` | `assets/_src/audio/generate_audio.py` (`gen_shield`) | CC0 1.0 | 0,46 | 7,0 | hayır |
| `sfx_kick.ogg` | `assets/_src/audio/generate_audio.py` (`gen_kick`) | CC0 1.0 | 0,24 | 6,9 | hayır |
| `sfx_eliminate.ogg` | `assets/_src/audio/generate_audio.py` (`gen_eliminate`) | CC0 1.0 | 0,68 | 7,7 | hayır |
| `sfx_countdown.ogg` | `assets/_src/audio/generate_audio.py` (`gen_countdown`) | CC0 1.0 | 0,24 | 4,6 | hayır |
| `sfx_go.ogg` | `assets/_src/audio/generate_audio.py` (`gen_go`) | CC0 1.0 | 0,52 | 11,1 | hayır |
| `sfx_sudden_death_warn.ogg` | `assets/_src/audio/generate_audio.py` (`gen_sudden_death_warn`) | CC0 1.0 | 0,92 | 9,1 | hayır |
| `sfx_server_drop.ogg` | `assets/_src/audio/generate_audio.py` (`gen_server_drop`) | CC0 1.0 | 0,52 | 7,5 | hayır |
| `sfx_round_win.ogg` | `assets/_src/audio/generate_audio.py` (`gen_round_win`) | CC0 1.0 | 1,15 | 19,8 | hayır |
| `sfx_match_win.ogg` | `assets/_src/audio/generate_audio.py` (`gen_match_win`) | CC0 1.0 | 1,95 | 32,3 | hayır |
| `sfx_ui_move.ogg` | `assets/_src/audio/generate_audio.py` (`gen_ui_move`) | CC0 1.0 | 0,06 | 3,8 | hayır |
| `sfx_ui_select.ogg` | `assets/_src/audio/generate_audio.py` (`gen_ui_select`) | CC0 1.0 | 0,15 | 4,8 | hayır |
| `sfx_ui_back.ogg` | `assets/_src/audio/generate_audio.py` (`gen_ui_back`) | CC0 1.0 | 0,15 | 4,6 | hayır |
| `sfx_emoji_pop.ogg` | `assets/_src/audio/generate_audio.py` (`gen_emoji_pop`) | CC0 1.0 | 0,16 | 4,4 | hayır |
| `sfx_net_join.ogg` | `assets/_src/audio/generate_audio.py` (`gen_net_join`) | CC0 1.0 | 0,24 | 5,1 | hayır |
| `sfx_net_leave.ogg` | `assets/_src/audio/generate_audio.py` (`gen_net_leave`) | CC0 1.0 | 0,22 | 4,8 | hayır |
| `sfx_net_ready.ogg` | `assets/_src/audio/generate_audio.py` (`gen_net_ready`) | CC0 1.0 | 0,28 | 6,0 | hayır |
| `sfx_net_start.ogg` | `assets/_src/audio/generate_audio.py` (`gen_net_start`) | CC0 1.0 | 0,50 | 9,8 | hayır |
| `sfx_net_lost.ogg` | `assets/_src/audio/generate_audio.py` (`gen_net_lost`) | CC0 1.0 | 0,40 | 6,1 | hayır |
| `sfx_net_back.ogg` | `assets/_src/audio/generate_audio.py` (`gen_net_back`) | CC0 1.0 | 0,32 | 5,8 | hayır |

### Müzik (`mus_*`)

| Dosya | Kaynak | Lisans | Süre (sn) | Boyut (KB) | Döngü |
| --- | --- | --- | ---: | ---: | --- |
| `mus_menu.ogg` | `assets/_src/audio/generate_audio.py` (`gen_mus_menu`) | CC0 1.0 | 17,14 | 124,6 | **evet** (kesintisiz) |
| `mus_match.ogg` | `assets/_src/audio/generate_audio.py` (`gen_mus_match`) | CC0 1.0 | 29,54 | 369,3 | **evet** (kesintisiz) |
| `mus_sudden_death.ogg` | `assets/_src/audio/generate_audio.py` (`gen_mus_sudden_death`) | CC0 1.0 | 25,26 | 332,5 | **evet** (kesintisiz) |

- **SFX toplam:** 332,0 KB (0,32 MB)
- **Müzik toplam:** 826,3 KB (0,81 MB) — sınır ≤ 1,50 MB
- **Genel toplam:** 1158,3 KB (1,13 MB) — sınır ≤ 1,30 MB

## Kısa dinleme notu (hangi olay hangi ses)

- **Bomba koyma (`bomb_placed`)**: `sfx_bomb_place` — dolgun kauçuk/metalik tok bırakma + mekanik kurma tıkı (±%5 perde).
- **Fitil cızırtısı (global döngü)**: `sfx_fuse` — bomba başına ayrı oynatıcı açılmaz; tek kesintisiz cızırtı/kıvılcım döngüsü aktif bomba sayısına göre -10 dB'den -3 dB'ye yumuşakça yükselir, son bomba patlayınca durur.
- **Patlama (`explosion_started`)**: `sfx_explosion_a` / `sfx_explosion_b` — katmanlı alt bas gümbürtü + orta gövde darbe + yüksek frekanslı çıtırtı/parçacık; zincir patlamalarda aynı karede en fazla 3 ses, ±%8 rastgele perde ve `SFX` bus'ta Limiter ile clipping önlenir.
- **Kutu kırılma (`crate_destroyed`)**: `sfx_crate_break` — ahşap kırılma/çatırtı katmanı + hemen ardından küçük böcek cıvıltısı (±%6 perde).
- **Güçlendirme doğma (`powerup_spawned`)**: `sfx_powerup_spawn` — parlak kristal çan parıltısı.
- **Güçlendirme alma (`powerup_collected`)** — perk türüne göre 3 ayrı ton:
  - İstatistik perkleri (`range`, `batch`, `cache`): `sfx_powerup_collect` — sıcak yükselen majör arpej çanı.
  - Aksiyon perkleri (`push`, `firewall`, `deploy`): `sfx_powerup_action` — enerjik sentez akor + yüksek parlaklık.
  - Kötü perk (`hotfix`): `sfx_powerup_bad` — alçalan komik glitch/cızırtı uyarısı.
- **Firewall kalkanı (`shield_consumed`)**: `sfx_shield` — dijital enerji kalkanı saptırma tınısı.
- **Bomba tekmeleme (`bomb_kicked`)**: `sfx_kick` — kısa tok darbe + hava savurma sesi.
- **Eleme (`player_eliminated`)**: `sfx_eliminate` — darbe + alçalan arcade KO zap'ı.
- **Geri sayım (`countdown_tick`)**: `sfx_countdown` (3-2-1, her adımda hafifçe yükselen perdeyle net çan bip'i) ve `sfx_go` (BAŞLA — parlak oktav üstü fanfar akoru).
- **Sudden Death (`sudden_death_started` & `server_dropped`)**: `sfx_sudden_death_warn` (çift darbeli acil alarm/klakson) + `mus_sudden_death` (152 BPM F# minör gerilimli tempo/filtre varyantı); düşen her sunucu kasası için `sfx_server_drop` (ağır metalik çarpma + alt bas).
- **Tur ve maç galibiyeti (`round_ended`, `match_ended`)**: `sfx_round_win` (4 notalı neşeli tur fanfarı) ve `sfx_match_win` (zengin armonili, ışıltılı maç zafer jingle'ı).
- **UI & Emoji (`UI` bus)**: `sfx_ui_move` (yumuşak marimba hover tıkı), `sfx_ui_select` (çift tonlu onay), `sfx_ui_back` (alçalan yumuşak geri dönüş), `sfx_emoji_pop` (`Audio.ui_emoji()` — neşeli baloncuk "pop").
- **Çevrimiçi lobi & bağlantı (`Audio.net_event(kind)`, `UI` bus)**:
  - `"join"` (`sfx_net_join`): oyuncu odaya girdi — sıcak yükselen 2 notalı karşılama çanı.
  - `"leave"` (`sfx_net_leave`): oyuncu ayrıldı — yumuşak alçalan 2 notalı ayrılma sesi.
  - `"ready"` (`sfx_net_ready`): oyuncu hazır — net kilitlenen 3 notalı akor.
  - `"start"` (`sfx_net_start`): çevrimiçi maç başlıyor — geri sayımdan ayrı, yükselen sentez süpürmesi + sıcak güç akoru.
  - `"lost"` (`sfx_net_lost`): bağlantı koptu — alçalan çift tonlu sinyal kaybı uyarısı.
  - `"back"` (`sfx_net_back`): bağlantı geri geldi — güven veren yükselen 3 notalı senkronizasyon çanı.
  - Bilinmeyen `kind` değerleri hata vermeden sessizce yoksayılır.
- **Müzikler (`Music` bus)**: `mus_menu` (112 BPM sıcak Rhodes/marimba lobi groove'u), `mus_match` (130 BPM enerjik arcade-elektro arena döngüsü), `mus_sudden_death` (152 BPM yoğunlaştırılmış filtreli sudden death döngüsü). Tüm müzikler dairesel yankı/gecikme ile tam ölçü sınırında kesintisiz döner.

## Web & mobil performans notları

- Tarayıcıda ve mobilde (iOS/Android) ilk kullanıcı etkileşiminden (tuş, tıklama, gamepad veya `InputEventScreenTouch` basma) önce hiçbir ses çalmaz; `unlock()` tek seferliktir (idempotent).
- `Audio.prewarm()` tüm 28 SFX akışını geri sayım sırasında -80 dB'de bir kez ısıtarak web'de ilk çalma takılmasını önler.
