## Bot beyni. Her tick `command(state)` çağrılır ve yalnızca bir PlayerCommand üretir
## (insanın yapamadığını yapamaz). Karar sırası: tehlikedeysen kaç (BFS) → güçlendirme → kutu kır → rakibi sıkıştır.
## Zorluk: tepki gecikmesi (yeniden planlama aralığı), hata olasılığı, saldırganlık.
## Hotfix: sim ters uygular; Kolay/Orta bunu bilmez, Zor komutu ters üreterek telafi eder.
class_name BotBrain
extends RefCounted

enum Level { EASY, MEDIUM, HARD }

const PARAMS := {
	# error: her yeniden planlamada amaçsız adım atma olasılığı (zaman kaybı, asla tehlikeye girmez)
	# careless: bomba koymadan önce kaçış kontrolünü atlama olasılığı (yalnızca Kolay)
	Level.EASY: {"reaction": 0.45, "error": 0.20, "aggression": 0.2, "careless": 0.04},
	Level.MEDIUM: {"reaction": 0.25, "error": 0.08, "aggression": 0.5, "careless": 0.0},
	Level.HARD: {"reaction": 0.10, "error": 0.02, "aggression": 0.85, "careless": 0.0},
}
const SAFETY_MARGIN := 0.18       # bir hücreye ateşten bu kadar önce varılmalı (sn)
const SPEED_FACTOR := 0.8         # hizalama payı: gerçek hızın %80'i ile hesapla
const MIN_OPEN_AREA := 4         # kaçış hedefi çıkmaz sokak olmasın: en az bu kadar bağlı güvenli hücre
const SAFE_ENEMY_DIST := 6         # dar kaçışla bomba için rakip en az bu kadar uzakta olmalı
const ENCLOSED_CELLS := 8          # ulaşılabilir bölge bu kadar hücreden küçükse bot sıkışık sayılır
const BOMB_CROWD_DIST := 5          # kutu için bomba koyarken çevrede başka bomba olmamalı
const MAX_ESCAPE_STEPS := 5      # bomba koyduktan sonra güvenli hücreye en çok bu kadar adım (rakip kıstırmasın)
const SITE_RADIUS := 12           # bomba yeri/güçlendirme aramasında en çok adım
const DIRS := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]

## Yalnızca simülasyon/ayar için: >= 0 ise hata olasılığını ezer
static var debug_error := -1.0

var slot: int
var level: int
var reaction: float
var error_p: float
var careless_p: float
var aggression: float
var rng := RandomNumberGenerator.new()

var _timer := 0.0
var _path: Array = []
var _goal_cell := Vector2i(-1, -1)
var _goal_action := ""            # "bomb" | "kick" | ""
var _kick_dir := Vector2i.ZERO
var _goal_careless := false
var _last_round := -1
var _last_pos := Vector2.ZERO
var _stuck := 0.0
var _enclosed := false


func _init(p_slot: int, p_level: int, p_seed: int = 0) -> void:
	slot = p_slot
	level = p_level
	var prm: Dictionary = PARAMS[p_level]
	reaction = prm["reaction"]
	error_p = prm["error"] if debug_error < 0.0 else debug_error
	aggression = prm["aggression"]
	careless_p = prm["careless"]
	rng.seed = p_seed + p_slot * 7919


func command(state: GameState) -> PlayerCommand:
	var cmd := PlayerCommand.new()
	var p: PlayerState = state.players()[slot]
	if not p.alive or state.phase() != GameState.Phase.PLAYING:
		_clear_plan()
		return cmd
	if state.round_index() != _last_round:
		_last_round = state.round_index()
		_clear_plan()
		_timer = reaction * rng.randf_range(0.5, 1.0)
	_timer -= GameState.TICK
	# Takılma tespiti: yol var ama konum değişmiyor
	if not _path.is_empty() and p.pos.distance_to(_last_pos) < 0.001:
		_stuck += GameState.TICK
		if _stuck > 0.5:
			_timer = 0.0
			_stuck = 0.0
	else:
		_stuck = 0.0
	_last_pos = p.pos
	if _timer <= 0.0:
		_timer = reaction * rng.randf_range(0.8, 1.2)
		_replan(state, p)
	_follow(state, p, cmd)
	_use_effects(state, p, cmd)
	if level == Level.HARD and p.effects.has("hotfix"):
		cmd.move = -cmd.move   # Zor: ters kontrolü bilir ve telafi eder
	return cmd


func _clear_plan() -> void:
	_path.clear()
	_goal_cell = Vector2i(-1, -1)
	_goal_action = ""


# ------------------------------------------------------------------ algı

func _idx(c: Vector2i) -> int:
	return c.y * GameState.W + c.x


## Tehlike haritası + sudden death'te yakında inecek kasalar
func _danger(state: GameState, base: PackedFloat32Array) -> PackedFloat32Array:
	var d := base
	var soon := state.upcoming_servers(14)
	for i in soon.size():
		var c: Vector2i = soon[i]
		d[_idx(c)] = minf(d[_idx(c)], (i + 1) * GameState.SUDDEN_INTERVAL)
	return d


func _bomb_cells(state: GameState) -> Dictionary:
	var out := {}
	for b: BombState in state.bombs():
		out[b.cell] = true
	return out


func _passable(state: GameState, c: Vector2i, bombs: Dictionary, start: Vector2i) -> bool:
	if state.tile_at(c) != GameState.Tile.EMPTY:
		return false
	if bombs.has(c) and c != start:
		return false
	if level != Level.EASY and state.powerup_at(c) == "hotfix":
		return false   # Kolay dışında kötü güçlendirmeye basma
	return true


## Güvenli zaman çizelgeli BFS. Dönen: {cell: adım sayısı}, parent: {cell: önceki hücre}
## Eşit uzaklıkta yön seçimi sabit sırayla olursa bot köşeye göre yan tutar (slot adaleti): her aramada karıştır.
func _shuffled_dirs() -> Array:
	var a := DIRS.duplicate()
	for i in range(a.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t = a[i]
		a[i] = a[j]
		a[j] = t
	return a


func _bfs(state: GameState, dmap: PackedFloat32Array, start: Vector2i, speed: float, bombs: Dictionary, max_steps := 40) -> Dictionary:
	var dist := {start: 0}
	var parent := {}
	var dirs := _shuffled_dirs()
	var queue: Array = [start]
	var qi := 0
	var step_t := 1.0 / maxf(0.5, speed)
	while qi < queue.size():
		var cur: Vector2i = queue[qi]
		qi += 1
		var k: int = dist[cur]
		if k >= max_steps:
			continue
		for d: Vector2i in dirs:
			var n := cur + d
			if dist.has(n) or not _passable(state, n, bombs, start):
				continue
			var t := (k + 1) * step_t
			var dn := dmap[_idx(n)]
			if dn != INF and t + SAFETY_MARGIN >= dn:
				continue
			dist[n] = k + 1
			parent[n] = cur
			queue.append(n)
	return {"dist": dist, "parent": parent}


func _path_to(parent: Dictionary, start: Vector2i, goal: Vector2i) -> Array:
	var out: Array = []
	var c := goal
	while c != start:
		out.push_front(c)
		if not parent.has(c):
			return []
		c = parent[c]
	return out


## Güvenli hücrenin etrafındaki açık alan (çıkmaz sokak mı?): tehlikesiz bağlı hücre sayısı (en çok limit)
func _open_area(state: GameState, dmap: PackedFloat32Array, cell: Vector2i, bombs: Dictionary, limit: int) -> int:
	var seen := {cell: true}
	var queue: Array = [cell]
	var qi := 0
	while qi < queue.size() and seen.size() < limit:
		var cur: Vector2i = queue[qi]
		qi += 1
		for d: Vector2i in DIRS:
			var n := cur + d
			if seen.has(n) or state.tile_at(n) != GameState.Tile.EMPTY or bombs.has(n) or dmap[_idx(n)] != INF:
				continue
			seen[n] = true
			queue.append(n)
	return seen.size()


## Bu hücreye bomba koyup güvenle kaçabilir miyim? Dönen: kaçış hedefinin açık alanı (0 = kaçış yok)
func _escape_area(state: GameState, p: PlayerState, cell: Vector2i, bombs: Dictionary) -> int:
	var hyp := _danger(state, state.danger_map_with_bomb(cell, int(p.stats["range"])))
	var hyp_bombs := bombs.duplicate()
	hyp_bombs[cell] = true
	var res := _bfs(state, hyp, cell, float(p.stats["speed"]) * SPEED_FACTOR, bombs, MAX_ESCAPE_STEPS)
	var best := 0
	for c: Vector2i in res["dist"]:
		if hyp[_idx(c)] == INF:
			best = maxi(best, _open_area(state, hyp, c, hyp_bombs, MIN_OPEN_AREA))
	return best


## Kaçış hedefi geniş olmalı (çıkmaz sokakta rakip bomba koyup kıstırabilir). Gevşetme denendi
## (açılış istisnası): kendi kendini öldürme %9'dan %24-27'ye çıktı, bu yüzden katı.
func _nearest_enemy_dist(state: GameState, p: PlayerState, cell: Vector2i) -> int:
	var best := 999
	for o: PlayerState in state.players():
		if o.alive and o.id != p.id:
			best = mini(best, absi(o.cell().x - cell.x) + absi(o.cell().y - cell.y))
	return best


func _escape_exists(state: GameState, p: PlayerState, cell: Vector2i, bombs: Dictionary) -> bool:
	var area := _escape_area(state, p, cell, bombs)
	if area >= MIN_OPEN_AREA:
		return true
	# Dar kaçış (ör. doğuş cebi): yalnızca yakında rakip yoksa kıstırılma riski düşüktür
	return area >= 1 and _enclosed and _nearest_enemy_dist(state, p, cell) > SAFE_ENEMY_DIST


# ------------------------------------------------------------------ karar

func _replan(state: GameState, p: PlayerState) -> void:
	var my := p.cell()
	var speed := float(p.stats["speed"]) * SPEED_FACTOR
	var dmap := _danger(state, state.danger_map())
	var bombs := _bomb_cells(state)
	var search := _bfs(state, dmap, my, speed, bombs)
	# Kutularla çevrili dar bölgede (doğuş cebi) sıkışık: dışarı kazmak için dar kaçışlı bomba serbest
	_enclosed = search["dist"].size() <= ENCLOSED_CELLS
	_clear_plan()

	# 0) Push: bombayı rakibe doğru tekmele (Orta/Zor); bomba menzilindeysem bile vaktim varsa
	if level != Level.EASY and p.effects.has("push") and dmap[_idx(my)] > 1.0 and _plan_kick(state, p, search, bombs):
		return

	# 1) Tehlikedeysen kaç
	if dmap[_idx(my)] != INF:
		_plan_escape(state, dmap, my, search)
		return

	# Hata: bu aralıkta rastgele bir adım at
	if rng.randf() < error_p:
		_blunder(state, dmap, my, bombs)
		return

	var sites := _bomb_sites(state, p, my, search, dmap)
	# 3) Saldırgan: rakibi vuracak yer
	var enemy_sites := sites.filter(func(s: Dictionary) -> bool: return s["enemy"] > 0)
	if not enemy_sites.is_empty() and rng.randf() < aggression:
		if _commit_site(state, p, enemy_sites, search, bombs):
			return
	# 4) Güçlendirme
	if _plan_powerup(state, p, search):
		return
	# 5) Kutu kır / rakibe bomba
	if _commit_site(state, p, sites, search, bombs):
		return
	# 6) Rakibi sıkıştır
	_plan_hunt(state, p, search)


func _plan_escape(state: GameState, dmap: PackedFloat32Array, my: Vector2i, search: Dictionary) -> void:
	var best := Vector2i(-1, -1)
	var best_score := 9999.0
	var bombs := _bomb_cells(state)
	for c: Vector2i in search["dist"]:
		if dmap[_idx(c)] != INF:
			continue
		var area := _open_area(state, dmap, c, bombs, MIN_OPEN_AREA)
		var score := float(search["dist"][c]) + (0.0 if area >= MIN_OPEN_AREA else 6.0 + (MIN_OPEN_AREA - area))
		# Rakibin yakınındaki hücrelerden kaçış: rakip bomba koyup kıstırabilir
		for o: PlayerState in state.players():
			if o.alive and o.id != slot:
				var od := absi(o.cell().x - c.x) + absi(o.cell().y - c.y)
				score += maxf(0.0, 4.0 - od) * 1.5
		if score < best_score:
			best = c
			best_score = score
	if best.x < 0:
		# Kaçış yok: ulaşılabilir en geç yanacak hücre
		var best_t := dmap[_idx(my)]
		for c: Vector2i in search["dist"]:
			if dmap[_idx(c)] > best_t:
				best_t = dmap[_idx(c)]
				best = c
	if best.x >= 0 and best != my:
		_path = _path_to(search["parent"], my, best)
		_goal_cell = best


## Hata: bu aralıkta amaçsız bir adım (zaman kaybı). Tehlikeli hücreye ASLA girmez.
func _blunder(state: GameState, dmap: PackedFloat32Array, my: Vector2i, bombs: Dictionary) -> void:
	var opts: Array = []
	for d: Vector2i in DIRS:
		if _passable(state, my + d, bombs, my) and dmap[_idx(my + d)] == INF:
			opts.append(my + d)
	if not opts.is_empty():
		_path = [opts[rng.randi() % opts.size()]]


func _bomb_sites(state: GameState, p: PlayerState, my: Vector2i, search: Dictionary, dmap: PackedFloat32Array) -> Array:
	var sites: Array = []
	var rng_cells := int(p.stats["range"])
	var enemies: Array = []
	for o: PlayerState in state.players():
		if o.alive and o.id != p.id:
			enemies.append(o)
	var can_bomb := p.bombs_active < int(p.stats["max_bombs"])
	if not can_bomb:
		return sites
	for c: Vector2i in search["dist"]:
		if search["dist"][c] > SITE_RADIUS:
			continue
		if dmap[_idx(c)] != INF:
			continue   # başka bir bombanın menzilindeki hücreye bomba koyma (zincir tuzağı)
		var blast := state.blast_cells_at(c, rng_cells)
		var crates := 0
		var hit := 0
		for b: Vector2i in blast:
			if state.tile_at(b) == GameState.Tile.CRATE:
				crates += 1
		for e: PlayerState in enemies:
			if blast.has(e.cell()):
				hit += 1
		var value := crates + hit * (3.0 + 6.0 * aggression)
		if value <= 0.0:
			continue
		# Kalabalık bomba alanı zincir/kıstırma riski doğurur: yakında başka bomba varsa yalnız rakibi vuracaksa koy
		if hit == 0 and _bombs_near(state, c) > 0:
			continue
		sites.append({"cell": c, "value": value, "enemy": hit, "steps": search["dist"][c],
			"score": value / (float(search["dist"][c]) + 2.0)})
	sites.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["score"] > b["score"])
	return sites


func _bombs_near(state: GameState, c: Vector2i) -> int:
	var n := 0
	for b: BombState in state.bombs():
		if absi(b.cell.x - c.x) + absi(b.cell.y - c.y) <= BOMB_CROWD_DIST:
			n += 1
	return n


func _commit_site(state: GameState, p: PlayerState, sites: Array, search: Dictionary, bombs: Dictionary) -> bool:
	var checked := 0
	for s: Dictionary in sites:
		if checked >= 5:
			break
		checked += 1
		var c: Vector2i = s["cell"]
		# Dikkatsiz bomba: kaçış kontrolünü atla (yalnızca hata payı kadar)
		var careless := careless_p > 0.0 and rng.randf() < careless_p
		if not careless and not _escape_exists(state, p, c, bombs):
			continue
		_goal_cell = c
		_goal_action = "bomb"
		_goal_careless = careless
		_path = _path_to(search["parent"], p.cell(), c)
		return true
	return false


func _plan_powerup(state: GameState, p: PlayerState, search: Dictionary) -> bool:
	var best := Vector2i(-1, -1)
	var best_steps := 9999
	for c: Vector2i in search["dist"]:
		if state.powerup_at(c) == "" or search["dist"][c] > 8:
			continue
		if level != Level.EASY and state.powerup_at(c) == "hotfix":
			continue
		if search["dist"][c] < best_steps:
			best = c
			best_steps = search["dist"][c]
	if best.x < 0 or best == p.cell():
		return false
	_path = _path_to(search["parent"], p.cell(), best)
	_goal_cell = best
	return not _path.is_empty()


func _plan_hunt(state: GameState, p: PlayerState, search: Dictionary) -> void:
	var target := Vector2i(-1, -1)
	var best_d := 9999
	for o: PlayerState in state.players():
		if not o.alive or o.id == p.id:
			continue
		var oc := o.cell()
		var d := absi(oc.x - p.cell().x) + absi(oc.y - p.cell().y)
		if d < best_d:
			best_d = d
			target = oc
	if target.x < 0:
		return
	var best := p.cell()
	var best_score := best_d
	for c: Vector2i in search["dist"]:
		var d := absi(target.x - c.x) + absi(target.y - c.y)
		if d < best_score:
			best_score = d
			best = c
	if best != p.cell():
		_path = _path_to(search["parent"], p.cell(), best)
		_goal_cell = best


## Push: bir bombanın arkasına geçip rakibin olduğu çizgi boyunca it
func _plan_kick(state: GameState, p: PlayerState, search: Dictionary, bombs: Dictionary) -> bool:
	for b: BombState in state.bombs():
		if b.moving_dir != Vector2i.ZERO:
			continue
		for d: Vector2i in DIRS:
			var stand := b.cell - d
			if not search["dist"].has(stand):
				continue
			var hit := false
			var c := b.cell + d
			for _i in 8:
				if state.tile_at(c) != GameState.Tile.EMPTY or bombs.has(c):
					break
				for o: PlayerState in state.players():
					if o.alive and o.id != p.id and o.cell() == c:
						hit = true
				if hit:
					break
				c += d
			if hit and (b.remote or b.fuse_left > 1.0):
				_goal_cell = stand
				_goal_action = "kick"
				_kick_dir = d
				_path = _path_to(search["parent"], p.cell(), stand)
				return true
	return false


# ------------------------------------------------------------------ uygulama

func _follow(state: GameState, p: PlayerState, cmd: PlayerCommand) -> void:
	var my := p.cell()
	# Hedefe varıldı mı (ortalanmış)?
	while not _path.is_empty() and _path[0] == my and _centered(p, my):
		_path.pop_front()
	if _path.is_empty():
		_arrive(state, p, cmd, my)
		return
	var nxt: Vector2i = _path[0]
	var off := p.pos - Vector2(my)
	if nxt == my:
		cmd.move = _toward(-off)   # hücrede ama ortalanmamış: merkeze doğru
		return
	var d := nxt - my
	if absi(d.x) + absi(d.y) != 1:
		_path.clear()
		_timer = 0.0
		return
	if level != Level.EASY and state.fire_cells().has(nxt):
		return   # alevlere yürüme
	if d.x != 0 and absf(off.y) > 0.1:
		cmd.move = Vector2i(0, -int(signf(off.y)))
	elif d.y != 0 and absf(off.x) > 0.1:
		cmd.move = Vector2i(-int(signf(off.x)), 0)
	else:
		cmd.move = d


func _arrive(state: GameState, p: PlayerState, cmd: PlayerCommand, my: Vector2i) -> void:
	if _goal_action == "bomb" and my == _goal_cell:
		var bombs := _bomb_cells(state)
		if p.bombs_active < int(p.stats["max_bombs"]) and not bombs.has(my) \
				and (_goal_careless or _escape_exists(state, p, my, bombs)):
			cmd.place_bomb = true
			_timer = 0.0   # koyar koymaz kaçışı planla
		_clear_plan()
	elif _goal_action == "kick" and my == _goal_cell:
		cmd.move = _kick_dir
	elif not _centered(p, my):
		cmd.move = _toward(Vector2(my) - p.pos)


func _centered(p: PlayerState, c: Vector2i) -> bool:
	return p.pos.distance_to(Vector2(c)) < 0.12


func _toward(v: Vector2) -> Vector2i:
	if absf(v.x) >= absf(v.y):
		return Vector2i(int(signf(v.x)), 0) if absf(v.x) > 0.02 else Vector2i.ZERO
	return Vector2i(0, int(signf(v.y))) if absf(v.y) > 0.02 else Vector2i.ZERO


## Deploy: uzaktan patlatma
func _use_effects(state: GameState, p: PlayerState, cmd: PlayerCommand) -> void:
	if not p.effects.has("deploy"):
		return
	var mine: Array = []
	for b: BombState in state.bombs():
		if b.owner == p.id and b.remote:
			mine.append(b)
	if mine.is_empty():
		return
	var my := p.cell()
	var enemy_in_blast := false
	for b: BombState in mine:
		var blast := state.blast_cells_at(b.cell, b.range)
		if blast.has(my):
			return   # kendim menzildeyim: patlatma
		for o: PlayerState in state.players():
			if o.alive and o.id != p.id and blast.has(o.cell()):
				enemy_in_blast = true
	var ending := float(p.effects["deploy"]) < 1.5
	var full := mine.size() >= int(p.stats["max_bombs"])
	if level == Level.EASY or enemy_in_blast or ending or full:
		cmd.action = true
