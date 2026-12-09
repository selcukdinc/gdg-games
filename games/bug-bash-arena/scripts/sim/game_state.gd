## Oyun durumu — görselden bağımsız saf mantık katmanı.
## İMZALAR SABİTTİR (docs/CODE_CONTRACT.md). Değişiklik gerekiyorsa şefe (Opus) sor.
## Node, sahne, Input, ses veya asset'e bağımlı DEĞİLDİR; fizik motoru kullanılmaz.
class_name GameState
extends RefCounted

const W := 13
const H := 11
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

var config: MatchConfig
var rng := RandomNumberGenerator.new()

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


func _init(p_config: MatchConfig) -> void:
	config = p_config
	rng.seed = p_config.seed
	_tiles.resize(W * H)
	_build_spiral()
	for i in clampi(config.player_count, 2, 4):
		var p := PlayerState.new()
		p.id = i
		_players.append(p)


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
	_build_grid()
	_build_spiral()
	var overclock := config.has_mod("overclock")
	for p: PlayerState in _players:
		p.pos = Vector2(SPAWN_CELLS[p.id])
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
	for y in H:
		for x in W:
			var t := Tile.EMPTY
			if x == 0 or y == 0 or x == W - 1 or y == H - 1:
				t = Tile.BORDER
			elif x % 2 == 0 and y % 2 == 0:
				t = Tile.WALL
			_tiles[y * W + x] = t
	# Köşe güvenli bölgeleri: köşe + iki komşusu (merkeze doğru)
	var safe := {}
	for s: Vector2i in SPAWN_CELLS:
		var dx := 1 if s.x < W / 2 else -1
		var dy := 1 if s.y < H / 2 else -1
		safe[s] = true
		safe[s + Vector2i(dx, 0)] = true
		safe[s + Vector2i(0, dy)] = true
	# 4 çeyrek ayna simetrisi: her köşe aynı kutu düzenini görür (slot adaleti). Sol üst çeyrek
	# (orta sütun/satır dahil) karıştırılır, kalan üç çeyreğe yansıtılır.
	var eligible: Array = []
	for y in range(1, H / 2 + 1):
		for x in range(1, W / 2 + 1):
			var c := Vector2i(x, y)
			if _tiles[y * W + x] == Tile.EMPTY and not safe.has(c):
				eligible.append(c)
	for i in range(eligible.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp: Vector2i = eligible[i]
		eligible[i] = eligible[j]
		eligible[j] = tmp
	var crates := roundi(eligible.size() * config.crate_fill)
	for i in crates:
		var c: Vector2i = eligible[i]
		for m: Vector2i in [c, Vector2i(W - 1 - c.x, c.y), Vector2i(c.x, H - 1 - c.y), Vector2i(W - 1 - c.x, H - 1 - c.y)]:
			_tiles[m.y * W + m.x] = Tile.CRATE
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
	var x1 := W - 2
	var y1 := H - 2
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
		_sudden_order[i] = Vector2i(W - 1 - c.x if flip_x else c.x, H - 1 - c.y if flip_y else c.y)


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
		_move_player(p, dir, float(p.stats["speed"]) * TICK)
		if p.pos != before:
			player_moved.emit(p.id, p.pos, p.facing)
	if cmd.place_bomb:
		_try_place_bomb(p)
	if cmd.action and p.effects.has("deploy"):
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
	if cell.x < 0 or cell.y < 0 or cell.x >= W or cell.y >= H:
		return true
	if _tiles[cell.y * W + cell.x] != Tile.EMPTY:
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
	if _tiles[c.y * W + c.x] != Tile.EMPTY or _bomb_at(c) != null or _fire.has(c):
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
			_tiles[c.y * W + c.x] = Tile.EMPTY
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
			if _fire.has(c):
				return int(_fire[c]["owner"])
	return -2


func _check_fire_deaths() -> void:
	for p: PlayerState in _players:
		if not p.alive or p.grace > 0.0:
			continue
		var owner := _fire_hit_owner(p.pos)
		if owner == -2:
			continue
		if p.effects.has("firewall"):
			p.effects.erase("firewall")
			p.grace = SHIELD_GRACE
			shield_consumed.emit(p.id)
			continue
		_eliminate(p, owner)


func _eliminate(p: PlayerState, by_id: int) -> void:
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
	_tiles[c.y * W + c.x] = Tile.SERVER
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
	if cell.x < 0 or cell.y < 0 or cell.x >= W or cell.y >= H:
		return Tile.BORDER
	return _tiles[cell.y * W + cell.x]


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
	for y in range(1, H - 1):
		for x in range(1, W - 1):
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
	for y in range(1, H - 1):
		for x in range(1, W - 1):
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
	out.resize(W * H)
	out.fill(INF)
	for c: Vector2i in _fire.keys():
		out[c.y * W + c.x] = 0.0
	for c: Vector2i in _leak_open.keys():
		out[c.y * W + c.x] = 0.0
	for c: Vector2i in _leak_warn.keys():
		var idx := c.y * W + c.x
		out[idx] = minf(out[idx], float(_leak_warn[c]))
	for c: Vector2i in _ddos_warn.keys():
		var idx := c.y * W + c.x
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
			var i := c.y * W + c.x
			out[i] = minf(out[i], t[b])
	return out


static func cell_to_world(p: Vector2) -> Vector3:
	return Vector3(p.x - 6.0, 0.0, p.y - 5.0)
