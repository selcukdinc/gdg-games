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

const POWERUPS := ["range", "batch", "cache", "push", "firewall", "deploy", "hotfix"]
const SPAWN_CELLS := [Vector2i(1, 1), Vector2i(11, 9), Vector2i(11, 1), Vector2i(1, 9)]

# Sayısal değerler (CODE_CONTRACT §6)
const PLAYER_HALF := 0.4          # oyuncu çarpışma kutusunun yarı genişliği (hücre)
const BASE_SPEED := 4.0
const SLIDE_TOLERANCE := 0.35     # köşe kaydırma: dik eksende hizadan en çok sapma
const FIRE_TIME := 0.5
const CHAIN_DELAY := 0.06
const MAX_RANGE := 8
const MAX_BOMBS := 8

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

var config: MatchConfig
var rng := RandomNumberGenerator.new()

var _tiles := PackedInt32Array()
var _players: Array = []        # Array[PlayerState]
var _bombs: Array = []          # Array[BombState]
var _fire: Dictionary = {}      # Vector2i -> {"t": kalan sn, "owner": bomba sahibi}
var _round := 0
var _next_bomb_id := 0
var _accum := 0.0
var _time_left := 0.0


func _init(p_config: MatchConfig) -> void:
	config = p_config
	rng.seed = p_config.seed
	_tiles.resize(W * H)
	for i in clampi(config.player_count, 2, 4):
		var p := PlayerState.new()
		p.id = i
		_players.append(p)


# ---------------------------------------------------------------- tur kurulumu

func start_round() -> void:
	_round += 1
	_bombs.clear()
	_fire.clear()
	_next_bomb_id = 0
	_accum = 0.0
	_time_left = config.round_seconds
	_build_grid()
	for p: PlayerState in _players:
		p.pos = Vector2(SPAWN_CELLS[p.id])
		p.prev_pos = p.pos
		p.facing = Vector2i(0, 1)
		p.alive = true
		p.bombs_active = 0
		p.stats = {"speed": BASE_SPEED, "range": 1, "max_bombs": 1}
		p.effects = {}
	round_started.emit(_round)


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
	var eligible: Array = []
	for y in H:
		for x in W:
			var c := Vector2i(x, y)
			if _tiles[y * W + x] == Tile.EMPTY and not safe.has(c):
				eligible.append(c)
	# Tam yüzde: karıştır, ilk n'i kutu yap (deterministik, seed'e bağlı)
	for i in range(eligible.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp: Vector2i = eligible[i]
		eligible[i] = eligible[j]
		eligible[j] = tmp
	var crates := roundi(eligible.size() * config.crate_fill)
	for i in crates:
		var c: Vector2i = eligible[i]
		_tiles[c.y * W + c.x] = Tile.CRATE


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
	_time_left = maxf(0.0, _time_left - TICK)
	for p: PlayerState in _players:
		if not p.alive:
			continue
		var cmd: PlayerCommand = commands[p.id] if p.id < commands.size() else null
		if cmd == null:
			continue
		_apply_command(p, cmd)
	_update_pass_ids()
	_update_bombs()
	_update_fire()
	_check_fire_deaths()


func _apply_command(p: PlayerState, cmd: PlayerCommand) -> void:
	var dir := _single_axis(cmd.move)
	if dir != Vector2i.ZERO:
		var before := p.pos
		p.facing = dir
		_move_player(p, dir, float(p.stats["speed"]) * TICK)
		if p.pos != before:
			player_moved.emit(p.id, p.pos, p.facing)
	if cmd.place_bomb:
		_try_place_bomb(p)


func _single_axis(v: Vector2i) -> Vector2i:
	if v.x != 0 and v.y != 0:
		return Vector2i(v.x, 0)
	return v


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
	# Köşe kaydırma: dik eksendeki sapma küçükse ve gerçek koridor boşsa hizaya kaydır
	var perp := Vector2(0, 1) if dir.x != 0 else Vector2(1, 0)
	var coord := p.pos.dot(perp)
	var off := coord - roundf(coord)
	if absf(off) > 1e-5 and absf(off) <= SLIDE_TOLERANCE:
		var lane_cell := p.cell()
		if not _is_solid(lane_cell + dir, p):
			var slide := minf(dist, absf(off)) * (-signf(off))
			var sp := p.pos + perp * slide
			if not _collides(sp, p):
				p.pos = sp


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
		b.fuse_left -= TICK
		if b.fuse_left <= 0.0:
			due.append(b)
	for b: BombState in due:
		if _bombs.has(b):
			_detonate(b)


func _blast_cells(b: BombState) -> Array:
	var cells: Array = [b.cell]
	for dir: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		for i in range(1, b.range + 1):
			var c: Vector2i = b.cell + dir * i
			var t := tile_at(c)
			if t == Tile.WALL or t == Tile.BORDER or t == Tile.SERVER:
				break
			cells.append(c)
			if t == Tile.CRATE:
				break
	return cells


func _detonate(b: BombState) -> void:
	_bombs.erase(b)
	var owner_p: PlayerState = _players[b.owner]
	owner_p.bombs_active = maxi(0, owner_p.bombs_active - 1)
	var cells := _blast_cells(b)
	explosion_started.emit(b.id, b.cell, cells)
	var destroyed: Array = []
	for c: Vector2i in cells:
		_fire[c] = {"t": FIRE_TIME, "owner": b.owner}
		if tile_at(c) == Tile.CRATE:
			_tiles[c.y * W + c.x] = Tile.EMPTY
			destroyed.append(c)
		var other := _bomb_at(c)
		if other != null:
			other.fuse_left = minf(other.fuse_left, CHAIN_DELAY)
	for c: Vector2i in destroyed:
		crate_destroyed.emit(c)


func _update_fire() -> void:
	for c in _fire.keys():
		_fire[c]["t"] -= TICK
		if _fire[c]["t"] <= 0.0:
			_fire.erase(c)


func _check_fire_deaths() -> void:
	for p: PlayerState in _players:
		if not p.alive:
			continue
		var c := p.cell()
		if _fire.has(c):
			_eliminate(p, _fire[c]["owner"])


func _eliminate(p: PlayerState, by_id: int) -> void:
	p.alive = false
	player_eliminated.emit(p.id, p.cell(), by_id)


# ---------------------------------------------------------------- okuma

func tile_at(cell: Vector2i) -> int:
	if cell.x < 0 or cell.y < 0 or cell.x >= W or cell.y >= H:
		return Tile.BORDER
	return _tiles[cell.y * W + cell.x]


func powerup_at(_cell: Vector2i) -> String:
	return ""


func bombs() -> Array:
	return _bombs


func players() -> Array:
	return _players


func fire_cells() -> Array:
	return _fire.keys()


func time_left() -> float:
	return _time_left


func is_sudden_death() -> bool:
	return false


func round_index() -> int:
	return _round


## W*H: hücre başına "ateşe kalan saniye" (şu an yanıyorsa 0), güvenliyse INF.
## Bomba zincirleri hesaba katılır.
func danger_map() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(W * H)
	out.fill(INF)
	for c: Vector2i in _fire.keys():
		out[c.y * W + c.x] = 0.0
	# Her bombanın patlama zamanı (zincirle erken patlayabilir): kararlı olana dek gevşet
	var t: Dictionary = {}
	var blast: Dictionary = {}
	for b: BombState in _bombs:
		t[b] = b.fuse_left
		blast[b] = _blast_cells(b)
	var changed := true
	while changed:
		changed = false
		for b: BombState in _bombs:
			for c: Vector2i in blast[b]:
				var other := _bomb_at(c)
				if other != null and other != b and t[other] > t[b] + CHAIN_DELAY:
					t[other] = t[b] + CHAIN_DELAY
					changed = true
	for b: BombState in _bombs:
		for c: Vector2i in blast[b]:
			var i := c.y * W + c.x
			out[i] = minf(out[i], t[b])
	return out


static func cell_to_world(p: Vector2) -> Vector3:
	return Vector3(p.x - 6.0, 0.0, p.y - 5.0)
