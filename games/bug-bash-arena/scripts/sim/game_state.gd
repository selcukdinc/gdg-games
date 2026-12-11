## Oyun durumu — görselden bağımsız saf mantık katmanı.
## İMZALAR SABİTTİR (docs/CODE_CONTRACT.md). Değişiklik gerekiyorsa şefe (Opus) sor.
## Node, sahne, Input, ses veya asset'e bağımlı DEĞİLDİR; fizik motoru kullanılmaz.
class_name GameState
extends RefCounted

const W := 13
const H := 11
const ADV_W := 21
const ADV_H := 17
const TICK_RATE := 60
const TICK := 1.0 / TICK_RATE

enum Tile { EMPTY, WALL, BORDER, CRATE, SERVER }
enum Phase { COUNTDOWN, PLAYING, ROUND_OVER, MATCH_OVER }

const POWERUPS := ["range", "batch", "cache", "push", "firewall", "deploy", "hotfix"]
const SPAWN_CELLS := [Vector2i(1, 1), Vector2i(11, 9), Vector2i(11, 1), Vector2i(1, 9)]

# Sayısal değerler (CODE_CONTRACT §6)
const PLAYER_HALF := 0.4          # oyuncu çarpışma kutusunun yarı genişliği (hücre)
const FIRE_HIT_HALF := 0.26       # ateş/patlama temas kutusu yarı genişliği (görsel-mantık tutarlılığı)
const CRATE_SHIELD_WINDOW := 0.12 # kırılan kutunun zincirleme ikinci patlamayı engelleme süresi (> CHAIN_DELAY)
const BASE_SPEED := 4.0
const SPEED_PER_CACHE := 0.6
const MAX_SPEED := 7.0
const SLIDE_TOLERANCE := 0.5      # köşe kaydırma: dik eksende en yakın şeride hizadan en çok sapma (T-66: 0.35 → 0.5; ölü bant kalmaz)
const FIRE_TIME := 0.5
## Patlama animasyonunun son sönme/duman kuyruğu (sn): görsel solarken zemin artık güvenlidir (hayalet ölümü önler).
const FIRE_FADE_SAFE := 0.16
const CHAIN_DELAY := 0.06
const MAX_RANGE := 8
const MAX_BOMBS := 8
const DEPLOY_TIME := 15.0
const HOTFIX_TIME := 10.0
const KICK_SPEED := 8.0           # tekmelenen bombanın hızı (hücre/sn)
const SUDDEN_INTERVAL := 0.5      # sudden death: her 0.5 sn bir kasa
const COUNTDOWN_SECONDS := 3
const SHIELD_GRACE := 0.6         # firewall bir patlamayı emdikten sonra aynı ateşe karşı koruma süresi
const LEAK_INTERVAL := 6.5        # Bellek Sızıntısı: yeni dalga aralığı (sn)
const LEAK_WARN_TIME := 1.8       # Bellek Sızıntısı: kırmızı yanıp sönme uyarısı (sn)
const LEAK_OPEN_TIME := 2.8       # Bellek Sızıntısı: karenin boşlukta kalma süresi (sn)
const DDOS_INTERVAL := 5.5        # DDoS Fırtınası: yeni bomba yağmuru dalgası (sn)
const DDOS_WARN_TIME := 0.9       # DDoS Fırtınası: hedef halkası uyarısı (sn)
const DDOS_BOMB_FUSE := 1.8       # DDoS Fırtınası: düşen bombanın fitil süresi (sn)
const DDOS_CRATE_THRESHOLD := 0.45 # Başlangıç kutularının bu oranı veya altı kalınca başlar

signal round_started(round_index: int)
signal countdown_tick(seconds_left: int)
signal round_ended(winner_id: int)
signal match_ended(winner_id: int)
signal player_moved(id: int, pos: Vector2, facing: Vector2i)
signal player_eliminated(id: int, cell: Vector2i, by_id: int)
signal player_powered(id: int, kind: String)
signal player_effect_ended(id: int, kind: String)
signal shield_consumed(id: int)
signal bomb_placed(bomb_id: int, cell: Vector2i, owner_id: int, fuse: float)
signal bomb_kicked(bomb_id: int, dir: Vector2i)
signal bomb_moved(bomb_id: int, pos: Vector2)
signal bomb_stopped(bomb_id: int, cell: Vector2i)
signal explosion_started(bomb_id: int, center: Vector2i, cells: Array)
signal crate_destroyed(cell: Vector2i)
signal powerup_spawned(cell: Vector2i, kind: String)
signal powerup_collected(cell: Vector2i, kind: String, player_id: int)
signal powerup_destroyed(cell: Vector2i, kind: String)
signal sudden_death_started()
signal server_dropped(cell: Vector2i)
signal time_changed(seconds_left: int)
signal tile_leak_warn(cells: Array)
signal tile_leak_open(cells: Array)
signal tile_leak_close(cells: Array)
signal ddos_warn(cells: Array)
signal ddos_bomb_dropped(bomb_id: int, cell: Vector2i)
signal adv_terminal_spawned(cell: Vector2i)
signal adv_terminal_used(cell: Vector2i, player_id: int, reward: String)
signal adv_mech_spawned(cell: Vector2i)
signal adv_mech_mounted(player_id: int)
signal adv_mech_dismounted(player_id: int)
signal adv_gate_changed(cells: Array, state_kind: String)
signal adv_notice(text: String, player_id: int)

var config: MatchConfig
var rng := RandomNumberGenerator.new()
var grid_w: int = W
var grid_h: int = H
var active_layout: String = "classic"
var spawn_cells: Array[Vector2i] = [Vector2i(1, 1), Vector2i(11, 9), Vector2i(11, 1), Vector2i(1, 9)]

var _tiles := PackedInt32Array()
var _players: Array = []        # Array[PlayerState]
var _bombs: Array = []          # Array[BombState]
var _fire: Dictionary = {}      # Vector2i -> {"t": kalan sn, "owner": bomba sahibi}
var _crate_shields: Dictionary = {} # Vector2i -> kalan sn (kırılan kutu aynı dalgadaki zincir patlamayı engeller)
var _powerups: Dictionary = {}  # Vector2i -> kind
var _round := 0
var _tick_count := 0
var _next_bomb_id := 0
var _accum := 0.0
var _time_left := 0.0
var _phase := Phase.ROUND_OVER
var _countdown_left := 0.0
var _last_countdown := 0
var _last_secs := 0
var _sudden := false
var _sudden_timer := 0.0
var _sudden_order: Array = []
var _sudden_idx := 0
var _match_winner := -1
var _initial_crates := 0
var _leak_timer := 0.0
var _leak_warn: Dictionary = {}   # Vector2i -> kalan uyarı sn
var _leak_open: Dictionary = {}   # Vector2i -> kalan boşluk sn
var _ddos_active := false
var _ddos_timer := 0.0
var _ddos_warn: Dictionary = {}   # Vector2i -> kalan düşüş sn
# v3.0 Macera Modu rastgele olayları (tamamı deterministik)
var _adv_terminals: Dictionary = {}   # Vector2i -> true (aktif duvar terminali)
var _adv_terminal_respawn := 0.0
var _adv_mech_spawn_timer := 12.0
var _adv_mech_cell := Vector2i(-1, -1) # Yerde bekleyen Arena Kralı aracı
var _adv_mech_rider := -1              # Araca binmiş oyuncu ID (-1: yok)
var _adv_mech_hp := 0
var _adv_mech_time := 0.0
var _adv_mech_throw_cd := 0.0
var _adv_rogues: Array = []            # [{id, pos: Vector2, dir: Vector2i, alive: bool}]
var _adv_rogue_timer := 8.0
var _adv_next_rogue_id := 1
var _adv_gate_timer := 11.0
var _adv_gate_warn: Dictionary = {}    # Vector2i -> kalan uyarı sn
var _adv_gate_locked: Dictionary = {}  # Vector2i -> kalan kilit sn


func _init(p_config: MatchConfig) -> void:
	config = p_config
	rng.seed = p_config.seed
	_sync_grid_dims()
	_tiles.resize(grid_w * grid_h)
	_build_spiral()
	for i in clampi(config.player_count, 2, 4):
		var p := PlayerState.new()
		p.id = i
		_players.append(p)


func is_adventure() -> bool:
	return config.has_mod("adventure")


func _sync_grid_dims() -> void:
	if is_adventure():
		grid_w = ADV_W
		grid_h = ADV_H
		spawn_cells = [
			Vector2i(1, 1),
			Vector2i(grid_w - 2, grid_h - 2),
			Vector2i(grid_w - 2, 1),
			Vector2i(1, grid_h - 2),
		]
	else:
		grid_w = W
		grid_h = H
		spawn_cells = [Vector2i(1, 1), Vector2i(11, 9), Vector2i(11, 1), Vector2i(1, 9)]


# ---------------------------------------------------------------- tur kurulumu

func start_round() -> void:
	_round += 1
	_bombs.clear()
	_fire.clear()
	_crate_shields.clear()
	_powerups.clear()
	_next_bomb_id = 0
	_accum = 0.0
	_time_left = config.round_seconds
	_last_secs = ceili(_time_left - 1e-4)
	_sudden = false
	_sudden_timer = SUDDEN_INTERVAL
	_sudden_idx = 0
	_match_winner = -1
	_leak_timer = 3.5
	_leak_warn.clear()
	_leak_open.clear()
	_ddos_active = false
	_ddos_timer = 1.5
	_ddos_warn.clear()
	_adv_terminals.clear()
	_adv_terminal_respawn = 20.0
	_adv_mech_spawn_timer = 12.0
	_adv_mech_cell = Vector2i(-1, -1)
	_adv_mech_rider = -1
	_adv_mech_hp = 0
	_adv_mech_time = 0.0
	_adv_mech_throw_cd = 0.0
	_adv_rogues.clear()
	_adv_rogue_timer = 7.0
	_adv_next_rogue_id = 1
	_adv_gate_timer = 11.0
	_adv_gate_warn.clear()
	_adv_gate_locked.clear()
	_sync_grid_dims()
	_tiles.resize(grid_w * grid_h)
	_build_grid()
	_build_spiral()
	if is_adventure() and config.has_mod("adv_terminals"):
		_spawn_initial_terminals()
	var overclock := config.has_mod("overclock")
	for p: PlayerState in _players:
		p.pos = Vector2(spawn_cells[p.id])
		p.prev_pos = p.pos
		p.facing = Vector2i(0, 1)
		p.alive = true
		p.bombs_active = 0
		p.grace = 0.0
		p.stats = {
			"speed": BASE_SPEED + (1.0 if overclock else 0.0),
			"range": 2 if overclock else 1,
			"max_bombs": 2 if overclock else 1,
		}
		p.effects = {}
	_phase = Phase.COUNTDOWN
	_countdown_left = float(COUNTDOWN_SECONDS)
	_last_countdown = COUNTDOWN_SECONDS
	round_started.emit(_round)
	countdown_tick.emit(COUNTDOWN_SECONDS)


## Geri sayımı atlayıp hemen oyuna geçer (testler ve hızlı yeniden başlatma için).
func skip_countdown() -> void:
	if _phase != Phase.COUNTDOWN:
		return
	_countdown_left = 0.0
	_finish_countdown()


func _build_grid() -> void:
	var req_layout := config.effective_layout()
	if is_adventure():
		var adv_pool := ["dungeon_corridors", "dungeon_rooms", "dungeon_caverns"]
		if req_layout == "random" or not adv_pool.has(req_layout):
			active_layout = adv_pool[rng.randi_range(0, adv_pool.size() - 1)]
		else:
			active_layout = req_layout
		_build_adventure_dungeon(active_layout)
		return

	var norm_pool := ["classic", "plaza", "labyrinth", "islands"]
	if req_layout == "random":
		active_layout = norm_pool[rng.randi_range(0, norm_pool.size() - 1)]
	elif norm_pool.has(req_layout):
		active_layout = req_layout
	else:
		active_layout = "classic"

	for y in grid_h:
		for x in grid_w:
			var t := Tile.EMPTY
			if x == 0 or y == 0 or x == grid_w - 1 or y == grid_h - 1:
				t = Tile.BORDER
			elif _is_normal_layout_wall(active_layout, x, y):
				t = Tile.WALL
			_tiles[y * grid_w + x] = t
	# Köşe güvenli bölgeleri: köşe + iki komşusu (merkeze doğru)
	var safe := {}
	for s: Vector2i in spawn_cells:
		var dx := 1 if s.x < grid_w / 2 else -1
		var dy := 1 if s.y < grid_h / 2 else -1
		safe[s] = true
		safe[s + Vector2i(dx, 0)] = true
		safe[s + Vector2i(0, dy)] = true
	# 4 çeyrek ayna simetrisi: her köşe aynı kutu düzenini görür (slot adaleti). Sol üst çeyrek
	# (orta sütun/satır dahil) karıştırılır, kalan üç çeyreğe yansıtılır.
	var eligible: Array = []
	for y in range(1, grid_h / 2 + 1):
		for x in range(1, grid_w / 2 + 1):
			var c := Vector2i(x, y)
			if _tiles[y * grid_w + x] == Tile.EMPTY and not safe.has(c):
				eligible.append(c)
	for i in range(eligible.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp: Vector2i = eligible[i]
		eligible[i] = eligible[j]
		eligible[j] = tmp
	var crates := roundi(eligible.size() * config.crate_fill)
	for i in crates:
		var c: Vector2i = eligible[i]
		for m: Vector2i in [c, Vector2i(grid_w - 1 - c.x, c.y), Vector2i(c.x, grid_h - 1 - c.y), Vector2i(grid_w - 1 - c.x, grid_h - 1 - c.y)]:
			_tiles[m.y * grid_w + m.x] = Tile.CRATE
	# Başlangıç koridorlarında iki oyuncu arasında tamamen kutusuz açık yol kalmasını engelle
	if config.crate_fill > 0.0:
		var top_has := false
		for x in range(3, grid_w / 2 + 1):
			if _tiles[1 * grid_w + x] == Tile.CRATE:
				top_has = true
				break
		if not top_has:
			var tc := Vector2i(3, 1)
			for m: Vector2i in [tc, Vector2i(grid_w - 1 - tc.x, tc.y), Vector2i(tc.x, grid_h - 1 - tc.y), Vector2i(grid_w - 1 - tc.x, grid_h - 1 - tc.y)]:
				if _tiles[m.y * grid_w + m.x] == Tile.EMPTY:
					_tiles[m.y * grid_w + m.x] = Tile.CRATE
		var left_has := false
		for y in range(3, grid_h / 2 + 1):
			if _tiles[y * grid_w + 1] == Tile.CRATE:
				left_has = true
				break
		if not left_has:
			var lc := Vector2i(1, 3)
			for m: Vector2i in [lc, Vector2i(grid_w - 1 - lc.x, lc.y), Vector2i(lc.x, grid_h - 1 - lc.y), Vector2i(grid_w - 1 - lc.x, grid_h - 1 - lc.y)]:
				if _tiles[m.y * grid_w + m.x] == Tile.EMPTY:
					_tiles[m.y * grid_w + m.x] = Tile.CRATE
	_initial_crates = _count_crates()


func _is_normal_layout_wall(lay: String, x: int, y: int) -> bool:
	var mx := mini(x, grid_w - 1 - x)
	var my := mini(y, grid_h - 1 - y)
	match lay:
		"plaza":
			# Ortada 5×3 açık meydan; dış halkada klasik sütunlar
			if mx >= 4 and my >= 3:
				return false
			return x % 2 == 0 and y % 2 == 0
		"labyrinth":
			# Simetrik dar koridor duvarları + köşelerde siper odacıkları
			if x % 2 == 0 and y % 2 == 0:
				return true
			if (mx == 2 and my == 3) or (mx == 4 and my == 3) or (mx == 3 and my == 4):
				return true
			return false
		"islands":
			# 4 köşe adası + merkezde köprü geçitli haç duvarı
			var mid_x := grid_w / 2
			var mid_y := grid_h / 2
			if x == mid_x and my != 2 and my != mid_y:
				return true
			if y == mid_y and mx != 3 and mx != mid_x:
				return true
			return mx == 2 and my == 2
		_:
			return x % 2 == 0 and y % 2 == 0


func _build_adventure_dungeon(lay: String) -> void:
	# Her yeri duvarla başlat, sonra deterministik prosedürel odalar + koridorlar oy
	for y in grid_h:
		for x in grid_w:
			if x == 0 or y == 0 or x == grid_w - 1 or y == grid_h - 1:
				_tiles[y * grid_w + x] = Tile.BORDER
			else:
				_tiles[y * grid_w + x] = Tile.WALL

	var carve := func(cx: int, cy: int) -> void:
		if cx > 0 and cy > 0 and cx < grid_w - 1 and cy < grid_h - 1:
			_tiles[cy * grid_w + cx] = Tile.EMPTY

	var carve_rect := func(x0: int, y0: int, x1: int, y1: int) -> void:
		for yy in range(maxi(1, y0), mini(grid_h - 2, y1) + 1):
			for xx in range(maxi(1, x0), mini(grid_w - 2, x1) + 1):
				_tiles[yy * grid_w + xx] = Tile.EMPTY

	var carve_corridor := func(a: Vector2i, b: Vector2i) -> void:
		var cur := a
		while cur.x != b.x:
			carve.call(cur.x, cur.y)
			cur.x += 1 if b.x > cur.x else -1
		while cur.y != b.y:
			carve.call(cur.x, cur.y)
			cur.y += 1 if b.y > cur.y else -1
		carve.call(b.x, b.y)

	var mid := Vector2i(grid_w / 2, grid_h / 2)

	if lay == "dungeon_corridors":
		# Randomized DFS labirent (tek koordinatlar) + ekstra döngüler + merkez oda + düzensiz kenar cepleri
		var visited := {}
		var stack: Array[Vector2i] = [Vector2i(1, 1)]
		visited[Vector2i(1, 1)] = true
		carve.call(1, 1)
		while not stack.is_empty():
			var cur: Vector2i = stack[stack.size() - 1]
			var dirs := [Vector2i(2, 0), Vector2i(-2, 0), Vector2i(0, 2), Vector2i(0, -2)]
			for i in range(dirs.size() - 1, 0, -1):
				var j := rng.randi_range(0, i)
				var tmp: Vector2i = dirs[i]
				dirs[i] = dirs[j]
				dirs[j] = tmp
			var moved := false
			for d: Vector2i in dirs:
				var nxt := cur + d
				if nxt.x > 0 and nxt.y > 0 and nxt.x < grid_w - 1 and nxt.y < grid_h - 1 and not visited.has(nxt):
					# Kenarlarda organik girinti çıkıntı bırak (dikdörtgen olmasın)
					var edge_pocket := (nxt.x == 1 or nxt.x == grid_w - 2) and (nxt.y >= 5 and nxt.y <= grid_h - 6) and rng.randf() < 0.35
					if edge_pocket:
						visited[nxt] = true
						continue
					visited[nxt] = true
					carve.call(cur.x + d.x / 2, cur.y + d.y / 2)
					carve.call(nxt.x, nxt.y)
					stack.append(nxt)
					moved = true
					break
			if not moved:
				stack.pop_back()
		# Bazı duvarları açarak taktiksel döngüler oluştur (tek çıkmaz olmasın)
		for y in range(2, grid_h - 2):
			for x in range(2, grid_w - 2):
				if _tiles[y * grid_w + x] == Tile.WALL and ((x % 2 == 0) != (y % 2 == 0)):
					if rng.randf() < 0.24:
						carve.call(x, y)
		# Merkez salon (3×3)
		carve_rect.call(mid.x - 1, mid.y - 1, mid.x + 1, mid.y + 1)
	elif lay == "dungeon_rooms":
		# 4 köşe odası + merkez büyük oda + 4 rastgele yan oda, koridorlarla bağlanır
		var centers: Array[Vector2i] = [mid]
		carve_rect.call(mid.x - 2, mid.y - 1, mid.x + 2, mid.y + 1)
		for s: Vector2i in spawn_cells:
			var rx0 := s.x if s.x < mid.x else s.x - 2
			var ry0 := s.y if s.y < mid.y else s.y - 2
			carve_rect.call(rx0, ry0, rx0 + 2, ry0 + 2)
			centers.append(Vector2i(rx0 + 1, ry0 + 1))
		for _r in 5:
			var cx := rng.randi_range(3, grid_w - 4)
			var cy := rng.randi_range(3, grid_h - 4)
			var rw := rng.randi_range(1, 2)
			var rh := rng.randi_range(1, 2)
			carve_rect.call(cx - rw, cy - rh, cx + rw, cy + rh)
			centers.append(Vector2i(cx, cy))
		for i in range(1, centers.size()):
			carve_corridor.call(centers[i], centers[0])
			if i > 1:
				carve_corridor.call(centers[i], centers[i - 1])
	else:
		# dungeon_caverns: organik adalar & mağara geçitleri
		for y in range(1, grid_h - 1):
			for x in range(1, grid_w - 1):
				var dx := absf(float(x - mid.x)) / float(mid.x)
				var dy := absf(float(y - mid.y)) / float(mid.y)
				var edge_bias := 0.22 if (dx > 0.78 or dy > 0.78) else 0.0
				if rng.randf() > 0.36 + edge_bias:
					carve.call(x, y)
		# 1 tur hücresel yumuşatma
		var snap := _tiles.duplicate()
		for y in range(2, grid_h - 2):
			for x in range(2, grid_w - 2):
				var walls := 0
				for oy in range(-1, 2):
					for ox in range(-1, 2):
						if snap[(y + oy) * grid_w + (x + ox)] != Tile.EMPTY:
							walls += 1
				_tiles[y * grid_w + x] = Tile.WALL if walls >= 5 else Tile.EMPTY
		carve_rect.call(mid.x - 1, mid.y - 1, mid.x + 1, mid.y + 1)

	# Tüm başlangıç köşelerini güvenli alanla aç ve merkeze bağla (erişilebilirlik %100 garanti)
	var safe := {}
	for s: Vector2i in spawn_cells:
		var dx := 1 if s.x < mid.x else -1
		var dy := 1 if s.y < mid.y else -1
		for sc: Vector2i in [s, s + Vector2i(dx, 0), s + Vector2i(0, dy), s + Vector2i(dx, dy)]:
			carve.call(sc.x, sc.y)
			safe[sc] = true
		carve_corridor.call(s + Vector2i(dx, 0), mid)

	# Merkez odayı kutusuz bırak (Arena Kralı aracı için temiz alan)
	for oy in range(-1, 2):
		for ox in range(-1, 2):
			safe[mid + Vector2i(ox, oy)] = true

	# Macera modunda daha keşfedilebilir yoğunluk (~%36 kutu)
	var adv_fill := minf(config.crate_fill, 0.36)
	var empty_cells: Array[Vector2i] = []
	for y in range(1, grid_h - 1):
		for x in range(1, grid_w - 1):
			var c := Vector2i(x, y)
			if _tiles[y * grid_w + x] == Tile.EMPTY and not safe.has(c):
				empty_cells.append(c)
	for i in range(empty_cells.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp: Vector2i = empty_cells[i]
		empty_cells[i] = empty_cells[j]
		empty_cells[j] = tmp
	var crate_count := roundi(empty_cells.size() * adv_fill)
	for i in crate_count:
		var c: Vector2i = empty_cells[i]
		_tiles[c.y * grid_w + c.x] = Tile.CRATE
	_initial_crates = _count_crates()


## Tur numarasına göre sarmal yönelimi (0..3): 4 turluk bloklarda rastgele permütasyon, tohuma bağlı (deterministik)
func _round_orientation(round_no: int) -> int:
	if config.sudden_orient >= 0:
		return config.sudden_orient
	var block := (round_no - 1) / 4
	var perm := [0, 1, 2, 3]
	var r := RandomNumberGenerator.new()
	r.seed = hash([config.seed, block])
	for i in range(3, 0, -1):
		var j := r.randi_range(0, i)
		var t: int = perm[i]
		perm[i] = perm[j]
		perm[j] = t
	return perm[(round_no - 1) % 4]


## Sudden death sırası: dış halkadan içe sarmal (saat yönünde)
func _build_spiral() -> void:
	_sudden_order.clear()
	var x0 := 1
	var y0 := 1
	var x1 := grid_w - 2
	var y1 := grid_h - 2
	while x0 <= x1 and y0 <= y1:
		for x in range(x0, x1 + 1):
			_sudden_order.append(Vector2i(x, y0))
		for y in range(y0 + 1, y1 + 1):
			_sudden_order.append(Vector2i(x1, y))
		if y1 > y0:
			for x in range(x1 - 1, x0 - 1, -1):
				_sudden_order.append(Vector2i(x, y1))
		if x1 > x0:
			for y in range(y1 - 1, y0, -1):
				_sudden_order.append(Vector2i(x0, y))
		x0 += 1
		y0 += 1
		x1 -= 1
		y1 -= 1
	# Sarmalın başladığı köşedeki oyuncu sistematik avantajlıdır (ölçüldü: o turun %85+'ını kazanır).
	# Bu yüzden başlangıç köşesi her 4 turluk blokta tohuma bağlı rastgele sırayla hepsini bir kez dolaşır:
	# her slot blokta tam bir kez avantajlı olur, hangisinin önce geleceği ise sıralı değil rastgeledir.
	var orient := _round_orientation(_round)
	var flip_x := orient & 1 == 1
	var flip_y := (orient >> 1) & 1 == 1
	for i in _sudden_order.size():
		var c: Vector2i = _sudden_order[i]
		_sudden_order[i] = Vector2i(grid_w - 1 - c.x if flip_x else c.x, grid_h - 1 - c.y if flip_y else c.y)


# ---------------------------------------------------------------- adım

func step(dt: float, commands: Array) -> void:
	_accum += dt
	var first := true
	while _accum >= TICK - 1e-9:
		_accum -= TICK
		_tick(commands if first else _without_edges(commands))
		first = false
	if _accum < 0.0:
		_accum = 0.0


## Görsel interpolasyon için: bir sonraki tick'e ne kadar yaklaşıldı (0..1)
func alpha() -> float:
	return clampf(_accum / TICK, 0.0, 1.0)


## Aynı step() çağrısında birden çok tick koşarsa kenar tetiklemeli girişler yalnız ilkinde geçerlidir.
func _without_edges(commands: Array) -> Array:
	var out: Array = []
	for c in commands:
		if c == null:
			out.append(null)
		else:
			var n := PlayerCommand.new()
			n.move = c.move
			out.append(n)
	return out


func _tick(commands: Array) -> void:
	for p: PlayerState in _players:
		p.prev_pos = p.pos
	match _phase:
		Phase.COUNTDOWN:
			_tick_countdown()
		Phase.PLAYING:
			_tick_playing(commands)
		_:
			# Tur bitti: komut yok, ama bombalar ve ateş sönene kadar akar
			_update_bombs()
			_update_fire()


func _tick_countdown() -> void:
	_countdown_left -= TICK
	if _countdown_left <= 0.0:
		_finish_countdown()
		return
	var secs := ceili(_countdown_left)
	if secs < _last_countdown:
		_last_countdown = secs
		countdown_tick.emit(secs)


func _finish_countdown() -> void:
	_phase = Phase.PLAYING
	_last_countdown = 0
	countdown_tick.emit(0)   # "BAŞLA"
	time_changed.emit(_last_secs)


## Aynı tick'te çakışan eylemlerde (aynı hücreye bomba, aynı güçlendirme) öncelik her tick döner.
func _tick_order() -> Array:
	var n := _players.size()
	var out: Array = []
	for k in n:
		out.append(_players[(_tick_count + k) % n])
	return out


func _tick_playing(commands: Array) -> void:
	_tick_count += 1
	_time_left = maxf(0.0, _time_left - TICK)
	var secs := ceili(_time_left - 1e-4)
	if secs != _last_secs:
		_last_secs = secs
		time_changed.emit(secs)
	for p: PlayerState in _tick_order():
		if not p.alive:
			continue
		var cmd: PlayerCommand = commands[p.id] if p.id < commands.size() else null
		if cmd == null:
			continue
		_apply_command(p, cmd)
	_update_pass_ids()
	_update_effects()
	_collect_powerups()
	_update_bombs()
	_update_fire()
	_update_memory_leak()
	_update_ddos_storm()
	_update_adventure_events()
	_update_sudden_death()
	_check_fire_deaths()
	_check_leak_deaths()
	_check_round_end()


func _apply_command(p: PlayerState, cmd: PlayerCommand) -> void:
	var dir := _resolve_axis(p, cmd.move)
	if p.effects.has("hotfix"):
		dir = -dir   # Hotfix: kontroller ters
	if dir != Vector2i.ZERO:
		var before := p.pos
		p.facing = dir
		var spd := float(p.stats["speed"]) + (0.65 if _adv_mech_rider == p.id else 0.0)
		_move_player(p, dir, spd * TICK)
		if p.pos != before:
			player_moved.emit(p.id, p.pos, p.facing)
	if cmd.place_bomb:
		_try_place_bomb(p)
	if cmd.action:
		var used_adv := false
		if is_adventure():
			if _adv_mech_rider == p.id and _adv_mech_throw_cd <= 0.0:
				used_adv = _mech_launch_bomb(p)
			if not used_adv and config.has_mod("adv_terminals"):
				used_adv = _try_use_terminal(p)
		if not used_adv and p.effects.has("deploy"):
			_remote_detonate(p)


func _single_axis(v: Vector2i) -> Vector2i:
	if v.x != 0 and v.y != 0:
		return Vector2i(v.x, 0)
	return v


## Çapraz giriş (dokunmatik joystick) tek eksene iner (T-66). Durumsuz ve kararlı kural: bakış ekseninde ilerlenebiliyorsa
## orada devam edilir; o eksen kapalıysa (köşe/duvar) diğer eksen, yani "dönmek istenen" yön seçilir. Böylece köşede durmaz, köşeyi döner.
func _resolve_axis(p: PlayerState, v: Vector2i) -> Vector2i:
	if v.x == 0 or v.y == 0:
		return v
	var xd := Vector2i(v.x, 0)
	var yd := Vector2i(0, v.y)
	var keep := xd if p.facing.x != 0 else yd
	var turn := yd if p.facing.x != 0 else xd
	var inv := -1 if p.effects.has("hotfix") else 1   # çağıran sonra tersler; gerçek yön = komut * inv
	if _can_enter(p, keep * inv):
		return keep
	return turn if _can_enter(p, turn * inv) else keep


## Bu (gerçek) yönde şu an ilerlenebilir mi (doğrudan ya da köşe kaydırmayla)?
func _can_enter(p: PlayerState, dir: Vector2i) -> bool:
	var d := Vector2(dir)
	if not _collides(p.pos + d * 0.02, p):
		return true
	return not is_nan(_pick_lane(p, dir))


## Dik eksende hizalanılacak şerit (merkez koordinatı): en yakın şerit, tam yarıda (eşitlikte) öteki şerit de denenir.
## Şeridin ilerisi boş değilse ya da sapma SLIDE_TOLERANCE'ı aşıyorsa NAN.
func _pick_lane(p: PlayerState, dir: Vector2i) -> float:
	var perp := Vector2(0, 1) if dir.x != 0 else Vector2(1, 0)
	var coord := p.pos.dot(perp)
	var near := roundf(coord)
	var cur := p.cell()
	for lane in [near, near + (1.0 if coord > near else -1.0)]:
		if absf(coord - lane) > SLIDE_TOLERANCE + 1e-6:
			continue
		var ahead := Vector2i(cur.x, int(lane)) + dir if dir.x != 0 else Vector2i(int(lane), cur.y) + dir
		if not _is_solid(ahead, p):
			return lane
	return NAN


# ---------------------------------------------------------------- hareket

func _move_player(p: PlayerState, dir: Vector2i, dist: float) -> void:
	var d := Vector2(dir)
	var np := p.pos + d * dist
	if not _collides(np, p):
		p.pos = np
		return
	# Temas noktasına kadar ilerle (ikili arama)
	var lo := 0.0
	var hi := dist
	for _i in 8:
		var mid := (lo + hi) * 0.5
		if _collides(p.pos + d * mid, p):
			hi = mid
		else:
			lo = mid
	p.pos += d * lo
	# Push: bombaya yürüyerek çarpınca kaydır
	if p.effects.has("push"):
		_try_kick(p, dir)
	# Köşe kaydırma: dik eksendeki sapma küçükse ve gerçek koridor boşsa hizaya kaydır
	var perp := Vector2(0, 1) if dir.x != 0 else Vector2(1, 0)
	var lane := _pick_lane(p, dir)
	if is_nan(lane):
		return
	var off := p.pos.dot(perp) - lane
	if absf(off) > 1e-5:
		var slide := minf(dist, absf(off)) * (-signf(off))
		var sp := p.pos + perp * slide
		if not _collides(sp, p):
			p.pos = sp
			# Hız korunur: kaymaya harcanmayan mesafe ileri gider (T-66; köşede yavaşlama/takılma hissi olmasın)
			var rest := dist - absf(slide)
			if rest > 1e-6 and not _collides(p.pos + d * rest, p):
				p.pos += d * rest


func _collides(center: Vector2, p: PlayerState) -> bool:
	var x0 := floori(center.x - PLAYER_HALF + 0.5 + 1e-6)
	var x1 := floori(center.x + PLAYER_HALF + 0.5 - 1e-6)
	var y0 := floori(center.y - PLAYER_HALF + 0.5 + 1e-6)
	var y1 := floori(center.y + PLAYER_HALF + 0.5 - 1e-6)
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			if _is_solid(Vector2i(x, y), p):
				return true
	return false


## Oyuncu için bu hücre geçilemez mi (duvar, kutu, bomba)?
func _is_solid(cell: Vector2i, p: PlayerState) -> bool:
	if cell.x < 0 or cell.y < 0 or cell.x >= grid_w or cell.y >= grid_h:
		return true
	if _tiles[cell.y * grid_w + cell.x] != Tile.EMPTY:
		return true
	if _adv_gate_locked.has(cell):
		return true
	for b: BombState in _bombs:
		if b.cell == cell and not b.pass_ids.has(p.id):
			return true
	return false


func _overlaps_cell(center: Vector2, cell: Vector2i) -> bool:
	return absf(center.x - cell.x) < PLAYER_HALF + 0.5 - 1e-6 \
		and absf(center.y - cell.y) < PLAYER_HALF + 0.5 - 1e-6


func _update_pass_ids() -> void:
	for b: BombState in _bombs:
		for i in range(b.pass_ids.size() - 1, -1, -1):
			var p: PlayerState = _players[b.pass_ids[i]]
			if not p.alive or not _overlaps_cell(p.pos, b.cell):
				b.pass_ids.remove_at(i)


# ---------------------------------------------------------------- bombalar

func _try_place_bomb(p: PlayerState) -> void:
	if p.bombs_active >= int(p.stats["max_bombs"]):
		return
	var c := p.cell()
	if _tiles[c.y * grid_w + c.x] != Tile.EMPTY or _adv_gate_locked.has(c) or _bomb_at(c) != null or _fire.has(c):
		return
	var b := BombState.new()
	b.id = _next_bomb_id
	_next_bomb_id += 1
	b.cell = c
	b.pos = Vector2(c)
	b.owner = p.id
	b.fuse_left = config.fuse_seconds
	b.range = int(p.stats["range"])
	b.remote = p.effects.has("deploy")
	for other: PlayerState in _players:
		if other.alive and _overlaps_cell(other.pos, c):
			b.pass_ids.append(other.id)
	_bombs.append(b)
	p.bombs_active += 1
	bomb_placed.emit(b.id, b.cell, b.owner, b.fuse_left)


func _bomb_at(c: Vector2i) -> BombState:
	for b: BombState in _bombs:
		if b.cell == c:
			return b
	return null


func _update_bombs() -> void:
	var due: Array = []
	for b: BombState in _bombs:
		if b.moving_dir != Vector2i.ZERO:
			_move_bomb(b)
		if not b.remote:
			b.fuse_left -= TICK
		if b.fuse_left <= 0.0:
			due.append(b)
	for b: BombState in due:
		if _bombs.has(b):
			_detonate(b)


# --- Push (tekme)

func _try_kick(p: PlayerState, dir: Vector2i) -> void:
	var front := p.cell() + dir
	var b := _bomb_at(front)
	if b == null or b.moving_dir != Vector2i.ZERO or b.pass_ids.has(p.id):
		return
	if _bomb_blocked(front + dir, b):
		return
	b.moving_dir = dir
	bomb_kicked.emit(b.id, dir)


func _bomb_blocked(c: Vector2i, self_bomb: BombState) -> bool:
	if tile_at(c) != Tile.EMPTY:
		return true
	var other := _bomb_at(c)
	if other != null and other != self_bomb:
		return true
	for p: PlayerState in _players:
		if p.alive and _overlaps_cell(p.pos, c):
			return true
	return false


func _move_bomb(b: BombState) -> void:
	var dir := b.moving_dir
	var d := Vector2(dir)
	var remaining := KICK_SPEED * TICK
	var moved := false
	while remaining > 1e-9:
		var to_center := (Vector2(b.cell) - b.pos).dot(d)
		if to_center > 1e-6:
			var adv := minf(remaining, to_center)
			b.pos += d * adv
			remaining -= adv
			moved = true
			continue
		# Hücre merkezinde: sonraki hücre boşsa ilerle, değilse dur
		var nxt := b.cell + dir
		if _bomb_blocked(nxt, b):
			b.pos = Vector2(b.cell)
			b.moving_dir = Vector2i.ZERO
			bomb_stopped.emit(b.id, b.cell)
			break
		b.cell = nxt
	if moved:
		bomb_moved.emit(b.id, b.pos)


# --- Deploy (uzaktan patlatma)

func _remote_detonate(p: PlayerState) -> void:
	for b: BombState in _bombs:
		if b.owner == p.id and b.remote:
			b.remote = false
			b.fuse_left = 0.0


func _release_remote_bombs(owner_id: int) -> void:
	for b: BombState in _bombs:
		if b.owner == owner_id and b.remote:
			b.remote = false
			b.fuse_left = 0.0


func _blast_cells(b: BombState) -> Array:
	var cells: Array = [b.cell]
	for dir: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		for i in range(1, b.range + 1):
			var c: Vector2i = b.cell + dir * i
			var t := tile_at(c)
			if t == Tile.WALL or t == Tile.BORDER or t == Tile.SERVER:
				break
			if _crate_shields.has(c):
				break
			cells.append(c)
			if t == Tile.CRATE:
				break
	return cells


func _detonate(b: BombState) -> void:
	_bombs.erase(b)
	b.cell = Vector2i(roundi(b.pos.x), roundi(b.pos.y))
	if b.owner >= 0 and b.owner < _players.size():
		var owner_p: PlayerState = _players[b.owner]
		owner_p.bombs_active = maxi(0, owner_p.bombs_active - 1)
	var cells := _blast_cells(b)
	explosion_started.emit(b.id, b.cell, cells)
	var destroyed: Array = []
	for c: Vector2i in cells:
		if tile_at(c) == Tile.CRATE:
			# Kutu patlamayı emer: ölümcül ateş yazılmaz ve kısa süre zincir patlamayı bloke eder
			_tiles[c.y * grid_w + c.x] = Tile.EMPTY
			_crate_shields[c] = CRATE_SHIELD_WINDOW
			destroyed.append(c)
		else:
			_fire[c] = {"t": FIRE_TIME, "owner": b.owner}
		if _powerups.has(c):
			var kind: String = _powerups[c]
			_powerups.erase(c)
			powerup_destroyed.emit(c, kind)
		var other := _bomb_at(c)
		if other != null:
			other.remote = false
			other.fuse_left = minf(other.fuse_left, CHAIN_DELAY)
	for c: Vector2i in destroyed:
		crate_destroyed.emit(c)
		_maybe_drop_powerup(c)


func _update_fire() -> void:
	for c in _fire.keys():
		_fire[c]["t"] -= TICK
		if _fire[c]["t"] <= 0.0:
			_fire.erase(c)
	for c in _crate_shields.keys():
		_crate_shields[c] -= TICK
		if _crate_shields[c] <= 0.0:
			_crate_shields.erase(c)


func _fire_hit_owner(pos: Vector2) -> int:
	var x0 := floori(pos.x - FIRE_HIT_HALF + 0.5 + 1e-6)
	var x1 := floori(pos.x + FIRE_HIT_HALF + 0.5 - 1e-6)
	var y0 := floori(pos.y - FIRE_HIT_HALF + 0.5 + 1e-6)
	var y1 := floori(pos.y + FIRE_HIT_HALF + 0.5 - 1e-6)
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var c := Vector2i(x, y)
			if _fire.has(c) and float(_fire[c]["t"]) > FIRE_FADE_SAFE:
				return int(_fire[c]["owner"])
	return -2


func _check_fire_deaths() -> void:
	for p: PlayerState in _players:
		if not p.alive or p.grace > 0.0:
			continue
		var owner := _fire_hit_owner(p.pos)
		if owner == -2:
			continue
		if _adv_mech_rider == p.id and _adv_mech_hp > 0:
			_adv_mech_hp -= 1
			p.grace = SHIELD_GRACE
			shield_consumed.emit(p.id)
			if _adv_mech_hp <= 0:
				_dismount_mech()
			continue
		if p.effects.has("firewall"):
			p.effects.erase("firewall")
			p.grace = SHIELD_GRACE
			shield_consumed.emit(p.id)
			continue
		_eliminate(p, owner)


func _eliminate(p: PlayerState, by_id: int) -> void:
	if _adv_mech_rider == p.id:
		_dismount_mech()
	p.alive = false
	_release_remote_bombs(p.id)
	player_eliminated.emit(p.id, p.cell(), by_id)


# ---------------------------------------------------------------- güçlendirmeler

func _maybe_drop_powerup(cell: Vector2i) -> void:
	var drop_chance := 0.80 if config.has_mod("loot_fiesta") else config.powerup_drop_chance
	if rng.randf() >= drop_chance:
		return
	var total := 0
	for k in POWERUPS:
		total += int(config.powerup_weights.get(k, 0))
	if total <= 0:
		return
	var roll := rng.randi_range(1, total)
	for k: String in POWERUPS:
		roll -= int(config.powerup_weights.get(k, 0))
		if roll <= 0:
			_powerups[cell] = k
			powerup_spawned.emit(cell, k)
			return


func _collect_powerups() -> void:
	for p: PlayerState in _tick_order():
		if not p.alive:
			continue
		var c := p.cell()
		if _powerups.has(c):
			var kind: String = _powerups[c]
			_powerups.erase(c)
			_apply_powerup(p, kind)
			powerup_collected.emit(c, kind, p.id)
			player_powered.emit(p.id, kind)


func _apply_powerup(p: PlayerState, kind: String) -> void:
	match kind:
		"range":
			p.stats["range"] = mini(MAX_RANGE, int(p.stats["range"]) + 1)
		"batch":
			p.stats["max_bombs"] = mini(MAX_BOMBS, int(p.stats["max_bombs"]) + 1)
		"cache":
			p.stats["speed"] = minf(MAX_SPEED, float(p.stats["speed"]) + SPEED_PER_CACHE)
		"push":
			p.effects["push"] = true
		"firewall":
			p.effects["firewall"] = true
		"deploy":
			p.effects["deploy"] = DEPLOY_TIME
		"hotfix":
			p.effects["hotfix"] = HOTFIX_TIME


func _update_effects() -> void:
	for p: PlayerState in _players:
		if p.grace > 0.0:
			p.grace = maxf(0.0, p.grace - TICK)
		if not p.alive:
			continue
		for k in ["deploy", "hotfix"]:
			if not p.effects.has(k):
				continue
			p.effects[k] = float(p.effects[k]) - TICK
			if p.effects[k] <= 0.0:
				p.effects.erase(k)
				if k == "deploy":
					_release_remote_bombs(p.id)   # sürenin sonunda hepsi patlar
				player_effect_ended.emit(p.id, k)


# ---------------------------------------------------------------- sudden death, tur ve maç

func _update_sudden_death() -> void:
	if not config.has_mod("sudden_death"):
		return
	if not _sudden and _time_left <= config.sudden_death_at:
		_sudden = true
		sudden_death_started.emit()
	if not _sudden:
		return
	_sudden_timer += TICK
	while _sudden_timer >= SUDDEN_INTERVAL - 1e-9 and _sudden_idx < _sudden_order.size():
		var c: Vector2i = _sudden_order[_sudden_idx]
		_sudden_idx += 1
		var t := tile_at(c)
		if t == Tile.WALL or t == Tile.SERVER:
			continue   # kırılmaz blok / zaten sunucu: beklemeden sıradaki
		_sudden_timer -= SUDDEN_INTERVAL
		_drop_server(c)
	if _sudden_idx >= _sudden_order.size():
		_sudden_timer = 0.0


func _drop_server(c: Vector2i) -> void:
	var b := _bomb_at(c)
	if b != null:
		_detonate(b)   # altındaki bomba patlar
	if _powerups.has(c):
		var kind: String = _powerups[c]
		_powerups.erase(c)
		powerup_destroyed.emit(c, kind)
	_tiles[c.y * grid_w + c.x] = Tile.SERVER
	server_dropped.emit(c)
	for p: PlayerState in _players:
		if p.alive and p.cell() == c:
			_eliminate(p, -1)   # firewall sunucuyu emmez


func _check_round_end() -> void:
	if _phase != Phase.PLAYING:
		return
	var alive: Array = []
	for p: PlayerState in _players:
		if p.alive:
			alive.append(p.id)
	if alive.size() <= 1:
		_end_round(alive[0] if alive.size() == 1 else -1)
	elif _time_left <= 0.0:
		_end_round(-1)


func _end_round(winner_id: int) -> void:
	_phase = Phase.ROUND_OVER
	if winner_id >= 0:
		(_players[winner_id] as PlayerState).wins += 1
	round_ended.emit(winner_id)
	if winner_id >= 0 and (_players[winner_id] as PlayerState).wins >= config.wins_to_match:
		_phase = Phase.MATCH_OVER
		_match_winner = winner_id
		match_ended.emit(winner_id)


# ---------------------------------------------------------------- okuma

func tile_at(cell: Vector2i) -> int:
	if cell.x < 0 or cell.y < 0 or cell.x >= grid_w or cell.y >= grid_h:
		return Tile.BORDER
	return _tiles[cell.y * grid_w + cell.x]


func powerup_at(cell: Vector2i) -> String:
	return _powerups.get(cell, "")


func bombs() -> Array:
	return _bombs


func players() -> Array:
	return _players


func fire_cells() -> Array:
	return _fire.keys()


func time_left() -> float:
	return _time_left


func is_sudden_death() -> bool:
	return _sudden


func round_index() -> int:
	return _round


func phase() -> int:
	return _phase


func countdown_left() -> float:
	return _countdown_left


func match_winner() -> int:
	return _match_winner


## W*H: hücre başına "ateşe kalan saniye" (şu an yanıyorsa 0), güvenliyse INF.
## Bomba zincirleri hesaba katılır. Uzaktan (deploy) bombalar kendiliğinden patlamaz: INF fitil sayılır
## ama menzilleri yine de tehlikeli bölge olarak işaretlenir (en kötü durum: 0.5 sn).
func danger_map() -> PackedFloat32Array:
	return _danger(null)


## Bot için: (cell, range) konumuna şimdi bir bomba konsaydı tehlike haritası nasıl olurdu?
func danger_map_with_bomb(cell: Vector2i, bomb_range: int) -> PackedFloat32Array:
	var b := BombState.new()
	b.id = -1
	b.cell = cell
	b.pos = Vector2(cell)
	b.range = bomb_range
	b.fuse_left = config.fuse_seconds
	return _danger(b)


## Bu hücreye bomba konsa patlama hangi hücrelere yayılırdı (merkez dahil)
func blast_cells_at(cell: Vector2i, bomb_range: int) -> Array:
	var b := BombState.new()
	b.cell = cell
	b.range = bomb_range
	return _blast_cells(b)


## Sudden death'te sıradaki n kasanın hücreleri (WALL'lar atlanır); her 0.5 sn biri iner.
func upcoming_servers(n: int) -> Array:
	var out: Array = []
	if not _sudden:
		return out
	var i := _sudden_idx
	while out.size() < n and i < _sudden_order.size():
		var c: Vector2i = _sudden_order[i]
		i += 1
		var t := tile_at(c)
		if t == Tile.WALL or t == Tile.SERVER:
			continue
		out.append(c)
	return out


func _count_crates() -> int:
	var n := 0
	for t in _tiles:
		if t == Tile.CRATE:
			n += 1
	return n


# ---------------------------------------------------------------- v2.0 Bellek Sızıntısı & DDoS Fırtınası

func _update_memory_leak() -> void:
	if not config.has_mod("memory_leak"):
		return
	# 1) Uyarı fazındaki kareler -> boşluğa açılır
	var newly_open: Array = []
	for c: Vector2i in _leak_warn.keys():
		_leak_warn[c] = float(_leak_warn[c]) - TICK
		if float(_leak_warn[c]) <= 0.0:
			_leak_warn.erase(c)
			if tile_at(c) == Tile.EMPTY:
				_leak_open[c] = LEAK_OPEN_TIME
				newly_open.append(c)
				# Altındaki bomba ve güçlendirme boşluğa düşer
				var b := _bomb_at(c)
				if b != null:
					_bombs.erase(b)
					if b.owner >= 0 and b.owner < _players.size():
						var op: PlayerState = _players[b.owner]
						op.bombs_active = maxi(0, op.bombs_active - 1)
				if _powerups.has(c):
					var kind: String = _powerups[c]
					_powerups.erase(c)
					powerup_destroyed.emit(c, kind)
	if not newly_open.is_empty():
		tile_leak_open.emit(newly_open)

	# 2) Açık boşluk kareleri -> kapanır
	var newly_closed: Array = []
	for c: Vector2i in _leak_open.keys():
		_leak_open[c] = float(_leak_open[c]) - TICK
		if float(_leak_open[c]) <= 0.0:
			_leak_open.erase(c)
			newly_closed.append(c)
	if not newly_closed.is_empty():
		tile_leak_close.emit(newly_closed)

	# 3) Yeni dalga seç (deterministik RNG)
	_leak_timer -= TICK
	if _leak_timer > 0.0:
		return
	_leak_timer = LEAK_INTERVAL
	var candidates: Array = []
	for y in range(1, grid_h - 1):
		for x in range(1, grid_w - 1):
			var c := Vector2i(x, y)
			if tile_at(c) == Tile.EMPTY and not _leak_warn.has(c) and not _leak_open.has(c):
				candidates.append(c)
	if candidates.is_empty():
		return
	for i in range(candidates.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp: Vector2i = candidates[i]
		candidates[i] = candidates[j]
		candidates[j] = tmp
	var count := mini(candidates.size(), rng.randi_range(3, 5))
	var warned: Array = []
	for i in count:
		var c: Vector2i = candidates[i]
		_leak_warn[c] = LEAK_WARN_TIME
		warned.append(c)
	if not warned.is_empty():
		tile_leak_warn.emit(warned)


func _check_leak_deaths() -> void:
	if _leak_open.is_empty():
		return
	for p: PlayerState in _players:
		if not p.alive:
			continue
		if _leak_open.has(p.cell()):
			_eliminate(p, -1)   # boşluğa düşme: firewall emmez


func _update_ddos_storm() -> void:
	if not config.has_mod("ddos_storm"):
		return
	if not _ddos_active:
		var rem := _count_crates()
		if _initial_crates == 0 or rem <= maxi(8, roundi(_initial_crates * DDOS_CRATE_THRESHOLD)):
			_ddos_active = true
			_ddos_timer = 1.0
	if not _ddos_active:
		return

	# 1) Uyarı süresi dolan karelere aktif bomba indir
	for c: Vector2i in _ddos_warn.keys():
		_ddos_warn[c] = float(_ddos_warn[c]) - TICK
		if float(_ddos_warn[c]) <= 0.0:
			_ddos_warn.erase(c)
			if tile_at(c) == Tile.EMPTY and _bomb_at(c) == null and not _leak_open.has(c):
				var b := BombState.new()
				b.id = _next_bomb_id
				_next_bomb_id += 1
				b.cell = c
				b.pos = Vector2(c)
				b.owner = -1
				b.fuse_left = DDOS_BOMB_FUSE
				b.range = 2
				b.remote = false
				for other: PlayerState in _players:
					if other.alive and _overlaps_cell(other.pos, c):
						b.pass_ids.append(other.id)
				_bombs.append(b)
				bomb_placed.emit(b.id, b.cell, b.owner, b.fuse_left)
				ddos_bomb_dropped.emit(b.id, b.cell)

	# 2) Yeni DDoS bomba dalgası
	_ddos_timer -= TICK
	if _ddos_timer > 0.0:
		return
	_ddos_timer = DDOS_INTERVAL
	var candidates: Array = []
	for y in range(1, grid_h - 1):
		for x in range(1, grid_w - 1):
			var c := Vector2i(x, y)
			if tile_at(c) == Tile.EMPTY and _bomb_at(c) == null and not _fire.has(c) \
					and not _leak_open.has(c) and not _ddos_warn.has(c):
				candidates.append(c)
	if candidates.is_empty():
		return
	for i in range(candidates.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp: Vector2i = candidates[i]
		candidates[i] = candidates[j]
		candidates[j] = tmp
	var count := mini(candidates.size(), rng.randi_range(2, 4))
	var warned: Array = []
	for i in count:
		var c: Vector2i = candidates[i]
		_ddos_warn[c] = DDOS_WARN_TIME
		warned.append(c)
	if not warned.is_empty():
		ddos_warn.emit(warned)


func leak_warn_cells() -> Array:
	return _leak_warn.keys()


func leak_open_cells() -> Array:
	return _leak_open.keys()


func ddos_warn_cells() -> Array:
	return _ddos_warn.keys()


func is_ddos_active() -> bool:
	return _ddos_active


func _danger(extra: BombState) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(grid_w * grid_h)
	out.fill(INF)
	for c: Vector2i in _fire.keys():
		out[c.y * grid_w + c.x] = 0.0
	for c: Vector2i in _leak_open.keys():
		out[c.y * grid_w + c.x] = 0.0
	for c: Vector2i in _leak_warn.keys():
		var idx := c.y * grid_w + c.x
		out[idx] = minf(out[idx], float(_leak_warn[c]))
	for c: Vector2i in _ddos_warn.keys():
		var idx := c.y * grid_w + c.x
		out[idx] = minf(out[idx], float(_ddos_warn[c]) + DDOS_BOMB_FUSE)
	var all: Array = _bombs.duplicate()
	if extra != null:
		all.append(extra)
	var at: Dictionary = {}
	for b: BombState in all:
		at[b.cell] = b
	# Her bombanın patlama zamanı (zincirle erken patlayabilir): kararlı olana dek gevşet
	var t: Dictionary = {}
	var blast: Dictionary = {}
	for b: BombState in all:
		t[b] = 0.5 if b.remote else b.fuse_left
		blast[b] = _blast_cells(b)
	var changed := true
	while changed:
		changed = false
		for b: BombState in all:
			for c: Vector2i in blast[b]:
				var other: BombState = at.get(c)
				if other != null and other != b and t[other] > t[b] + CHAIN_DELAY:
					t[other] = t[b] + CHAIN_DELAY
					changed = true
	for b: BombState in all:
		for c: Vector2i in blast[b]:
			var i := c.y * grid_w + c.x
			out[i] = minf(out[i], t[b])
	return out


func to_world(p: Vector2) -> Vector3:
	return Vector3(p.x - float(grid_w - 1) * 0.5, 0.0, p.y - float(grid_h - 1) * 0.5)


static func cell_to_world(p: Vector2) -> Vector3:
	return Vector3(p.x - 6.0, 0.0, p.y - 5.0)


# ---------------------------------------------------------------- v3.0 Macera Olayları

func _spawn_initial_terminals() -> void:
	var cands: Array[Vector2i] = []
	for y in range(2, grid_h - 2):
		for x in range(2, grid_w - 2):
			var c := Vector2i(x, y)
			if tile_at(c) != Tile.EMPTY:
				continue
			var adj_wall := false
			for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if tile_at(c + d) == Tile.WALL:
					adj_wall = true
					break
			if adj_wall:
				cands.append(c)
	for i in range(cands.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp: Vector2i = cands[i]
		cands[i] = cands[j]
		cands[j] = tmp
	var picked := 0
	for c: Vector2i in cands:
		if picked >= 3:
			break
		var too_close := false
		for ex: Vector2i in _adv_terminals.keys():
			if Vector2(c).distance_to(Vector2(ex)) < 5.0:
				too_close = true
				break
		if not too_close:
			_adv_terminals[c] = true
			adv_terminal_spawned.emit(c)
			picked += 1


func _try_use_terminal(p: PlayerState) -> bool:
	var target := Vector2i(-1, -1)
	for c: Vector2i in _adv_terminals.keys():
		if p.pos.distance_to(Vector2(c)) <= 1.35:
			target = c
			break
	if target.x < 0:
		return false
	_adv_terminals.erase(target)
	var roll := rng.randi_range(0, 2)
	var reward := "radar"
	if roll == 0:
		reward = "radar"
		p.effects["radar"] = 6.5
		adv_notice.emit("Terminal Hack: 6.5 sn Radar Tarama!", p.id)
	elif roll == 1:
		reward = "supply"
		var drops := 0
		for d: Vector2i in [Vector2i.ZERO, Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var nc := target + d
			if tile_at(nc) == Tile.EMPTY and not _powerups.has(nc) and drops < 2:
				var pk: String = POWERUPS[rng.randi_range(0, 4)]
				_powerups[nc] = pk
				powerup_spawned.emit(nc, pk)
				drops += 1
		adv_notice.emit("Terminal Hack: Gizli Tedarik Düştü!", p.id)
	else:
		reward = "breach"
		var broken := 0
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var nc := target + d
			if tile_at(nc) == Tile.WALL and nc.x > 1 and nc.y > 1 and nc.x < grid_w - 2 and nc.y < grid_h - 2 and broken < 2:
				_tiles[nc.y * grid_w + nc.x] = Tile.EMPTY
				crate_destroyed.emit(nc)
				broken += 1
		adv_notice.emit("Terminal Hack: Gizli Geçit Açıldı!", p.id)
	adv_terminal_used.emit(target, p.id, reward)
	return true


func _mech_launch_bomb(p: PlayerState) -> bool:
	var dir := p.facing if p.facing != Vector2i.ZERO else Vector2i(0, 1)
	var spawn_c := p.cell() + dir
	if tile_at(spawn_c) != Tile.EMPTY or _adv_gate_locked.has(spawn_c) or _bomb_at(spawn_c) != null:
		spawn_c = p.cell()
		if tile_at(spawn_c) != Tile.EMPTY or _bomb_at(spawn_c) != null:
			return false
	var b := BombState.new()
	b.id = _next_bomb_id
	_next_bomb_id += 1
	b.cell = spawn_c
	b.pos = Vector2(spawn_c)
	b.owner = p.id
	b.fuse_left = 1.45
	b.range = maxi(3, int(p.stats["range"]))
	b.remote = false
	b.moving_dir = dir
	for other: PlayerState in _players:
		if other.alive and _overlaps_cell(other.pos, spawn_c):
			b.pass_ids.append(other.id)
	_bombs.append(b)
	p.bombs_active += 1
	_adv_mech_throw_cd = 2.4
	bomb_placed.emit(b.id, b.cell, b.owner, b.fuse_left)
	bomb_kicked.emit(b.id, dir)
	return true


func _dismount_mech() -> void:
	if _adv_mech_rider < 0:
		return
	var prev := _adv_mech_rider
	_adv_mech_rider = -1
	_adv_mech_hp = 0
	_adv_mech_time = 0.0
	_adv_mech_spawn_timer = 22.0
	adv_mech_dismounted.emit(prev)


func _update_adventure_events() -> void:
	if not is_adventure() or not config.has_mod("adv_events"):
		return
	if config.has_mod("adv_terminals") and _adv_terminals.size() < 2:
		_adv_terminal_respawn -= TICK
		if _adv_terminal_respawn <= 0.0:
			_adv_terminal_respawn = 22.0
			_spawn_initial_terminals()
	if config.has_mod("adv_king_mech"):
		if _adv_mech_throw_cd > 0.0:
			_adv_mech_throw_cd = maxf(0.0, _adv_mech_throw_cd - TICK)
		if _adv_mech_rider >= 0:
			_adv_mech_time -= TICK
			if _adv_mech_time <= 0.0:
				adv_notice.emit("Arena Kralı Aracı enerjisi bitti!", _adv_mech_rider)
				_dismount_mech()
		elif _adv_mech_cell.x >= 0:
			for p: PlayerState in _players:
				if p.alive and p.pos.distance_to(Vector2(_adv_mech_cell)) <= 0.65:
					_adv_mech_rider = p.id
					_adv_mech_hp = 2
					_adv_mech_time = 20.0
					_adv_mech_throw_cd = 0.0
					_adv_mech_cell = Vector2i(-1, -1)
					adv_mech_mounted.emit(p.id)
					adv_notice.emit("ARENA KRALI ARACI! Radar + E ile Bomba Fırlat!", p.id)
					break
		else:
			_adv_mech_spawn_timer -= TICK
			if _adv_mech_spawn_timer <= 0.0:
				var mid := Vector2i(grid_w / 2, grid_h / 2)
				if tile_at(mid) == Tile.EMPTY:
					_adv_mech_cell = mid
					adv_mech_spawned.emit(mid)
					adv_notice.emit("Arena Kralı Aracı merkezde belirdi!", -1)
				else:
					_adv_mech_spawn_timer = 3.0
	if config.has_mod("adv_rogue_bug"):
		if _adv_rogues.size() < 2:
			_adv_rogue_timer -= TICK
			if _adv_rogue_timer <= 0.0:
				_adv_rogue_timer = 14.0
				_spawn_rogue_bug()
		_update_rogue_bugs()
	if config.has_mod("adv_short_circuit"):
		_update_short_circuit_gates()


func _spawn_rogue_bug() -> void:
	var cands: Array[Vector2i] = []
	for y in range(2, grid_h - 2):
		for x in range(2, grid_w - 2):
			var c := Vector2i(x, y)
			if tile_at(c) != Tile.EMPTY or _adv_gate_locked.has(c):
				continue
			var far := true
			for p: PlayerState in _players:
				if p.alive and p.pos.distance_to(Vector2(c)) < 4.5:
					far = false
					break
			if far:
				cands.append(c)
	if cands.is_empty():
		return
	var pick := cands[rng.randi_range(0, cands.size() - 1)]
	var dirs := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	_adv_rogues.append({
		"id": _adv_next_rogue_id,
		"pos": Vector2(pick),
		"dir": dirs[rng.randi_range(0, 3)],
	})
	_adv_next_rogue_id += 1


func _update_rogue_bugs() -> void:
	var dirs := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	for i in range(_adv_rogues.size() - 1, -1, -1):
		var rb: Dictionary = _adv_rogues[i]
		var rpos: Vector2 = rb["pos"]
		var rcell := Vector2i(roundi(rpos.x), roundi(rpos.y))
		if _fire.has(rcell):
			_adv_rogues.remove_at(i)
			if not _powerups.has(rcell) and tile_at(rcell) == Tile.EMPTY:
				var pk: String = POWERUPS[rng.randi_range(0, 4)]
				_powerups[rcell] = pk
				powerup_spawned.emit(rcell, pk)
			continue
		var chase_dir := Vector2i.ZERO
		var best_d := 4.2
		for p: PlayerState in _players:
			if not p.alive:
				continue
			var dist := rpos.distance_to(p.pos)
			if dist < best_d:
				best_d = dist
				var diff := p.pos - rpos
				if absf(diff.x) >= absf(diff.y):
					chase_dir = Vector2i(1 if diff.x > 0 else -1, 0)
				else:
					chase_dir = Vector2i(0, 1 if diff.y > 0 else -1)
		var spd := 3.1 if chase_dir != Vector2i.ZERO else 2.2
		var cur_dir: Vector2i = chase_dir if chase_dir != Vector2i.ZERO else rb["dir"]
		var nxt := rpos + Vector2(cur_dir) * (spd * TICK)
		var nxt_cell := Vector2i(roundi(nxt.x + float(cur_dir.x) * 0.35), roundi(nxt.y + float(cur_dir.y) * 0.35))
		if tile_at(nxt_cell) != Tile.EMPTY or _adv_gate_locked.has(nxt_cell) or _bomb_at(nxt_cell) != null:
			var open_dirs: Array[Vector2i] = []
			for d: Vector2i in dirs:
				var tc := rcell + d
				if tile_at(tc) == Tile.EMPTY and not _adv_gate_locked.has(tc) and _bomb_at(tc) == null:
					open_dirs.append(d)
			if not open_dirs.is_empty():
				rb["dir"] = open_dirs[rng.randi_range(0, open_dirs.size() - 1)]
			rb["pos"] = Vector2(rcell)
		else:
			rb["dir"] = cur_dir
			rb["pos"] = nxt
		for p: PlayerState in _players:
			if not p.alive or p.grace > 0.0:
				continue
			if (rb["pos"] as Vector2).distance_to(p.pos) <= 0.58:
				if _adv_mech_rider == p.id and _adv_mech_hp > 0:
					_adv_mech_hp -= 1
					p.grace = SHIELD_GRACE
					shield_consumed.emit(p.id)
					if _adv_mech_hp <= 0:
						_dismount_mech()
					_adv_rogues.remove_at(i)
					break
				elif p.effects.has("firewall"):
					p.effects.erase("firewall")
					p.grace = SHIELD_GRACE
					shield_consumed.emit(p.id)
					_adv_rogues.remove_at(i)
					break
				else:
					_eliminate(p, -1)
					_adv_rogues.remove_at(i)
					break


func _update_short_circuit_gates() -> void:
	var to_lock: Array = []
	for c: Vector2i in _adv_gate_warn.keys():
		_adv_gate_warn[c] = float(_adv_gate_warn[c]) - TICK
		if float(_adv_gate_warn[c]) <= 0.0:
			_adv_gate_warn.erase(c)
			var occupied := false
			for p: PlayerState in _players:
				if p.alive and p.pos.distance_to(Vector2(c)) < 0.8:
					occupied = true
					break
			if not occupied and tile_at(c) == Tile.EMPTY and _bomb_at(c) == null:
				_adv_gate_locked[c] = 6.0
				to_lock.append(c)
	if not to_lock.is_empty():
		adv_gate_changed.emit(to_lock, "locked")
	var to_open: Array = []
	for c: Vector2i in _adv_gate_locked.keys():
		_adv_gate_locked[c] = float(_adv_gate_locked[c]) - TICK
		if float(_adv_gate_locked[c]) <= 0.0:
			_adv_gate_locked.erase(c)
			to_open.append(c)
	if not to_open.is_empty():
		adv_gate_changed.emit(to_open, "open")
	_adv_gate_timer -= TICK
	if _adv_gate_timer <= 0.0:
		_adv_gate_timer = 13.0
		var chokes: Array[Vector2i] = []
		for y in range(2, grid_h - 2):
			for x in range(2, grid_w - 2):
				var c := Vector2i(x, y)
				if tile_at(c) != Tile.EMPTY or _adv_gate_warn.has(c) or _adv_gate_locked.has(c):
					continue
				var h_choke := tile_at(c + Vector2i(0, -1)) == Tile.WALL and tile_at(c + Vector2i(0, 1)) == Tile.WALL
				var v_choke := tile_at(c + Vector2i(-1, 0)) == Tile.WALL and tile_at(c + Vector2i(1, 0)) == Tile.WALL
				if h_choke or v_choke:
					chokes.append(c)
		for i in range(chokes.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var tmp: Vector2i = chokes[i]
			chokes[i] = chokes[j]
			chokes[j] = tmp
		var warned: Array = []
		for i in mini(2, chokes.size()):
			_adv_gate_warn[chokes[i]] = 2.0
			warned.append(chokes[i])
		if not warned.is_empty():
			adv_gate_changed.emit(warned, "warn")


func adv_terminal_cells() -> Array:
	return _adv_terminals.keys()


func adv_mech_cell() -> Vector2i:
	return _adv_mech_cell


func adv_mech_rider() -> int:
	return _adv_mech_rider


func adv_rogues() -> Array:
	return _adv_rogues


func adv_gate_warn_cells() -> Array:
	return _adv_gate_warn.keys()


func adv_gate_locked_cells() -> Array:
	return _adv_gate_locked.keys()


func player_has_radar(pid: int) -> bool:
	if _adv_mech_rider == pid:
		return true
	if pid >= 0 and pid < _players.size():
		return (_players[pid] as PlayerState).effects.has("radar")
	return false
