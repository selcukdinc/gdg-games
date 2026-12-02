# Ses anahtarları — Merge Conflict (slug: bug-bash-arena)

Sahibi: Haiku. Kullanım: Sonnet'in `Audio` autoload'u bu tabloya göre `Assets.sfx(key)` / `Assets.music(key)` çağırır.
Dosyalar `games/bug-bash-arena/assets/audio/<anahtar>.ogg` yolundadır (Godot'ta `res://assets/audio/<anahtar>.ogg`).
Kaynaklar ve lisanslar: [CREDITS.md](../CREDITS.md).

Format: OGG Vorbis. Efektler en fazla 2 sn; müzik parçaları en fazla 75 sn ve 1,2 MB'ın altında.

## Efektler (sfx_)

| Anahtar | Dosya | Döngü | Kullanım |
| --- | --- | --- | --- |
| `sfx_bomb_place` | `sfx_bomb_place.ogg` | hayır | Bomba koyma |
| `sfx_fuse` | `sfx_fuse.ogg` | **evet** (1,5 sn) | Bomba fitili, bomba koyulduktan sonra sürekli çalar |
| `sfx_explosion_a` | `sfx_explosion_a.ogg` | hayır | Patlama, varyant A |
| `sfx_explosion_b` | `sfx_explosion_b.ogg` | hayır | Patlama, varyant B (A ile rastgele seçilir) |
| `sfx_crate_break` | `sfx_crate_break.ogg` | hayır | Kırılabilir kutu kırıldığında |
| `sfx_powerup_spawn` | `sfx_powerup_spawn.ogg` | hayır | Güçlendirme doğduğunda |
| `sfx_powerup_collect` | `sfx_powerup_collect.ogg` | hayır | İyi güçlendirme toplandığında |
| `sfx_powerup_bad` | `sfx_powerup_bad.ogg` | hayır | Hotfix (kötü güçlendirme) toplandığında |
| `sfx_shield` | `sfx_shield.ogg` | hayır | Firewall kalkanı devreye girdiğinde |
| `sfx_kick` | `sfx_kick.ogg` | hayır | Push ile bomba tekmelendiğinde |
| `sfx_eliminate` | `sfx_eliminate.ogg` | hayır | Oyuncu elendiğinde |
| `sfx_countdown` | `sfx_countdown.ogg` | hayır | Maç başı geri sayımında her sayı |
| `sfx_go` | `sfx_go.ogg` | hayır | Geri sayım bitince ("GO") |
| `sfx_round_win` | `sfx_round_win.ogg` | hayır | Tur galibiyetinde |
| `sfx_match_win` | `sfx_match_win.ogg` | hayır | Maç galibiyetinde |
| `sfx_ui_move` | `sfx_ui_move.ogg` | hayır | Menüde gezinme |
| `sfx_ui_select` | `sfx_ui_select.ogg` | hayır | Menüde seçim |
| `sfx_ui_back` | `sfx_ui_back.ogg` | hayır | Menüde geri |
| `sfx_server_drop` | `sfx_server_drop.ogg` | hayır | Sudden death'te sunucu kasası düştüğünde |

## Müzik (mus_)

| Anahtar | Dosya | Döngü | Kullanım |
| --- | --- | --- | --- |
| `mus_menu` | `mus_menu.ogg` | **evet** | Menü ekranları |
| `mus_match` | `mus_match.ogg` | **evet** | Maç sırasında (enerjik) |
| `mus_sudden_death` | `mus_sudden_death.ogg` | **evet** | Sudden death sırasında (gergin) |

## Notlar

- Döngüler (`sfx_fuse`, `mus_*`) dosya sonu ile başı arasında kusursuz birleşmeyebilir; Sonnet'in autoload'u döngüyü yazılımsal olarak yapmalı.
- `sfx_countdown`, `sfx_powerup_bad` ve `sfx_ui_move` çok kısa (20–50 ms) kaynak kliklerdir. Duyulabilirliği oyunda kontrol edilmeli; yetersiz kalırsa daha uzun bir kaynak seçilir.
- `sfx_fuse` bir gürültü yatağıdır (Kenney "Computer Noise"); gerçek bir fitil sızıltısı değildir. Neon veya Haiku daha uygun bir kaynak bulursa bu anahtarın dosyası değiştirilebilir.
- Müzik parçalarının ruhu (menü: lo-fi; maç: enerjik; sudden death: gergin) kaynak sayfalarındaki açıklamalara göre seçildi. Sudden death parçasının "gergin" hissi henüz dinleme ile teyit edilmedi.
- Toplam ses boyutu yaklaşık 3,4 MB (sınır 5 MB).
