# CODE_CONTRACT — Merge Conflict (slug: bug-bash-arena) kod sözleşmesi

Sahibi: Opus (şef). Arayüz dosyası: `games/bug-bash-arena/scripts/sim/game_state.gd` (imzalar burada sabit,
gövdeyi Sonnet yazar). İmza değişikliği gerekiyorsa Sonnet şefe sorar.

## 1. Katmanlar

```
 Girdi cihazı (klavye/gamepad)      Bot AI (ai/)
          │                              │
          ▼                              ▼
   InputRouter ──────► PlayerCommand ◄── BotBrain        (aynı komut tipi: bot insanın yapamadığını yapamaz)
                          │
                          ▼
                 GameState.step(dt, commands)            (scripts/sim/  — saf mantık, Node değil, görsel yok)
                          │  sinyaller
                          ▼
   ArenaView / FxDirector / Hud / AudioDirector          (scripts/view/ — sahneler ve efektler)
```

- `scripts/sim/` **hiçbir** `Node`, sahne, `Input`, ses veya asset'e bağımlı olmaz. `RefCounted` sınıflardır.
  Böylece birim testleri headless çalışır ve ileride online çok oyunculu (komut senkronu) mümkündür.
- Rastgelelik yalnızca `GameState.rng` (`RandomNumberGenerator`, `seed` ile kurulur) üzerinden. Aynı seed +
  aynı komut dizisi = aynı sonuç (deterministik).
- Simülasyon sabit adımla ilerler: `TICK_RATE = 60` Hz. Görsel katman konumları ara değerler (interpolate).
- Görsel katman `GameState`'i **yalnızca okur** ve sinyalleri dinler; durumu değiştirmez.

- **Fizik motoru kullanılmaz.** Çarpışma ve hareket tamamen grid mantığıyla `GameState`'te çözülür
  (CharacterBody3D, Area3D, RigidBody3D yok). Bu, özel web şablonunda fizik modüllerinin kapatılmasına izin verir.
- `PlayerState` ve `BombState` (`scripts/sim/player_state.gd`, `bomb_state.gd`) `RefCounted` veri sınıflarıdır;
  alanları §4'teki parantezlerdeki gibidir.

## 2. Koordinatlar

- Hücre: `Vector2i(x, y)`, `x ∈ [0, 12]`, `y ∈ [0, 10]`. `(0,0)` sol üst (kuzey-batı).
- Oyuncu konumu: `Vector2` (hücre biriminde, sürekli). Hücre merkezi tam sayıdır.
- Dünya: `Vector3(pos.x - 6, 0, pos.y - 5)` → `GameState.cell_to_world()` yardımcı fonksiyonu.
- Başlangıç köşeleri: P0 `(1,1)`, P1 `(11,9)`, P2 `(11,1)`, P3 `(1,9)`.

## 3. Tipler

```gdscript
# scripts/sim/player_command.gd
class_name PlayerCommand extends RefCounted
var move: Vector2i = Vector2i.ZERO   # tek eksen: (±1,0) veya (0,±1) ya da ZERO. Çapraz girişi InputRouter/BotBrain
                                     # "son basılan eksen öncelikli" kuralıyla tek eksene indirger.
var place_bomb: bool = false         # bu tick'te bomba koy (kenar tetiklemeli)
var action: bool = false             # Deploy: uzaktan patlat (kenar tetiklemeli)
```

Hücre içerikleri (`GameState.Tile`): `EMPTY, WALL, BORDER, CRATE, SERVER` (sudden death kasası).
Güçlendirme anahtarları (`String`): `range, batch, cache, push, firewall, deploy, hotfix`.

## 4. GameState genel API

```gdscript
class_name GameState extends RefCounted

const W := 13
const H := 11
const TICK_RATE := 60

# Yapılandırma (MatchConfig): oyuncu sayısı, kazanma turu, tur süresi, seed, arena anahtarı, güçlendirme oranları
func _init(config: MatchConfig) -> void
func start_round() -> void                       # grid'i kurar, oyuncuları yerleştirir, round_started yayar
func step(dt: float, commands: Array) -> void    # commands[i] = PlayerCommand veya null (oyuncu i)

# Okuma
func tile_at(cell: Vector2i) -> int
func powerup_at(cell: Vector2i) -> String         # "" yoksa
func bombs() -> Array                             # Array[BombState]  (id, cell, pos, owner, fuse_left, range, moving_dir)
func players() -> Array                           # Array[PlayerState] (id, pos, alive, stats, effects, wins)
func time_left() -> float
func is_sudden_death() -> bool
func round_index() -> int
func danger_map() -> PackedFloat32Array           # W*H; hücre başına "ateşe kalan saniye", güvenliyse INF (bot için)
static func cell_to_world(p: Vector2) -> Vector3
```

### 4.1 Uygulamada eklenen API (T-12/T-13/T-24, sözleşmeye işlendi)

```gdscript
enum Phase { COUNTDOWN, PLAYING, ROUND_OVER, MATCH_OVER }
func phase() -> int                               # Phase
func countdown_left() -> float                    # geri sayımda kalan sn
func skip_countdown() -> void                     # testler / hızlı yeniden başlatma
func match_winner() -> int                        # -1 = henüz yok
func alpha() -> float                             # görsel interpolasyon: sonraki tick'e oran (0..1)
func fire_cells() -> Array                        # Array[Vector2i], şu an yanan hücreler
func danger_map_with_bomb(cell: Vector2i, bomb_range: int) -> PackedFloat32Array   # bot: "buraya bomba koysam"
func blast_cells_at(cell: Vector2i, bomb_range: int) -> Array                      # merkez dahil
func upcoming_servers(n: int) -> Array            # sudden death dışında []; sıradaki n kasa hücresi (WALL/SERVER atlanır)
```

Ek alanlar: `PlayerState.prev_pos` (interpolasyon), `bombs_active`, `grace` (Firewall emdikten sonra aynı ateşe karşı
kısa koruma, sn), `facing`; `BombState.pass_ids` (koyulduğu anda üstünden çıkabilecek oyuncular), `remote` (Deploy
bombası, fitille patlamaz). Görsel katman bunları yalnızca okur.

`MatchConfig`: `player_count (2..4)`, `wins_to_match = 3`, `round_seconds = 120.0`,
`sudden_death_at = 30.0`, `fuse_seconds = 2.5`, `crate_fill = 0.70`, `powerup_drop_chance`,
`powerup_weights: Dictionary`, `seed: int`, `arena: String`.

## 5. Sinyaller (efekt ve ses bağlama noktaları)

Tüm sinyaller `GameState` üzerinde. Parametre adları ve sırası sabittir.

| Sinyal | Parametreler | Ne zaman |
| --- | --- | --- |
| `round_started` | `round_index: int` | Tur kuruldu, geri sayım başlıyor |
| `countdown_tick` | `seconds_left: int` | 3, 2, 1, 0 (0 = "BAŞLA") |
| `round_ended` | `winner_id: int` | `-1` = berabere |
| `match_ended` | `winner_id: int` | 3 galibiyete ulaşan |
| `player_moved` | `id: int, pos: Vector2, facing: Vector2i` | Her tick'te konum değiştiyse |
| `player_eliminated` | `id: int, cell: Vector2i, by_id: int` | `by_id` bombanın sahibi (`-1` sudden death) |
| `player_powered` | `id: int, kind: String` | Güçlendirme etkisi uygulandı |
| `player_effect_ended` | `id: int, kind: String` | Hotfix/Deploy süresi bitti |
| `shield_consumed` | `id: int` | Firewall bir patlamayı emdi |
| `bomb_placed` | `bomb_id: int, cell: Vector2i, owner_id: int, fuse: float` | |
| `bomb_kicked` | `bomb_id: int, dir: Vector2i` | Push ile kaydı |
| `bomb_moved` | `bomb_id: int, pos: Vector2` | Kayan bomba konumu |
| `bomb_stopped` | `bomb_id: int, cell: Vector2i` | |
| `explosion_started` | `bomb_id: int, center: Vector2i, cells: Array` | `cells`: `Array[Vector2i]`, merkez dahil. Zincirde her bomba için ayrı yayılır |
| `crate_destroyed` | `cell: Vector2i` | |
| `powerup_spawned` | `cell: Vector2i, kind: String` | |
| `powerup_collected` | `cell: Vector2i, kind: String, player_id: int` | |
| `powerup_destroyed` | `cell: Vector2i, kind: String` | Patlama yaktı |
| `sudden_death_started` | — | Son 30 sn |
| `server_dropped` | `cell: Vector2i` | Sudden death kasası indi (altındaki oyuncu elenir, bomba patlar) |
| `time_changed` | `seconds_left: int` | Tam saniye değişince |

## 6. Kurallar (sayısal başlangıç değerleri — T-30'da ayarlanır)

| Değer | Başlangıç |
| --- | --- |
| Oyuncu hızı | 4.0 hücre/sn; Cache başına +0.6, en fazla 7.0 |
| Bomba menzili | 1 (Range+ başına +1, en fazla 8) |
| Bomba sayısı | 1 (Batch+ başına +1, en fazla 8) |
| Fitil | 2.5 sn |
| Patlama süresi (ateş hücrede kalır) | 0.5 sn |
| Zincir gecikmesi | 0.06 sn |
| Kutu yoğunluğu | %70 |
| Güçlendirme düşme olasılığı | %45 (T-56); ağırlıklar: range 24, batch 22, cache 12, push 14, firewall 9, deploy 13, hotfix 6 |
| Hotfix | 10 sn ters kontrol |
| Deploy | 15 sn; süre içinde koyulan bombalar fitille patlamaz, `action` ile patlar (sürenin sonunda hepsi patlar) |
| Köşe kaydırma | hedef hücre doluysa ve dik eksende sapma ≤ 0.35 hücre ise oyuncu hizaya kaydırılır |
| Tur | 120 sn, son 30 sn sudden death: dış halkadan içe sarmal, her 0.5 sn bir kasa |
| Maç | 3 tur galibiyeti |

## 7. Autoload'lar (project.godot)

| Ad | Dosya | Sahip | Görev |
| --- | --- | --- | --- |
| `Settings` | `scripts/core/settings.gd` | Sonnet | `reduced_fx`, ses seviyeleri, kayıt (`user://settings.cfg`) |
| `Assets` | `scripts/core/assets.gd` | Sonnet | ASSET_SPEC §7 — model/vfx/arena yükleme + greybox |
| `InputRouter` | `scripts/core/input_router.gd` | Sonnet | Slot ↔ cihaz eşlemesi, `PlayerCommand` üretimi, InputMap'i kodla kurar |
| `Audio` | `scripts/core/audio.gd` | Sonnet | Ses akışı, ilk etkileşimden sonra açılır |

## 8. Testler

- GUT ile `games/bug-bash-arena/tests/` altında. `GameState` için en az: hareket/çarpışma, bomba sayısı limiti,
  + şeklinde patlama ve kutuda durma, zincirleme, güçlendirme düşme/yanma, firewall, push, deploy, hotfix,
  sudden death, tur ve maç bitişi.
- CI: `godot --headless -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit`.
