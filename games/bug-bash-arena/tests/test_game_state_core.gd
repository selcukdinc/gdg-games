extends GutTest
## GameState çekirdeği: grid, hareket, bomba, patlama, zincirleme (T-12)

const T := GameState.TICK

var gs: GameState


func before_each() -> void:
	gs = _make(2, 1)


func _make(players: int, seed_: int) -> GameState:
	var cfg := MatchConfig.new()
	cfg.player_count = players
	cfg.seed = seed_
	var g := GameState.new(cfg)
	g.start_round()
	g.skip_countdown()
	return g


func _clear_crates() -> void:
	for y in GameState.H:
		for x in GameState.W:
			if gs.tile_at(Vector2i(x, y)) == GameState.Tile.CRATE:
				gs._tiles[y * GameState.W + x] = GameState.Tile.EMPTY


func _cmds(move := Vector2i.ZERO, bomb := false, p := 0) -> Array:
	var c := PlayerCommand.new()
	c.move = move
	c.place_bomb = bomb
	var arr: Array = [null, null, null, null]
	arr[p] = c
	return arr


func _run(seconds: float, cmds: Array = []) -> void:
	for i in roundi(seconds * 60.0):
		gs.step(T, cmds)


# ---- grid

func test_grid_border_and_checker() -> void:
	for x in GameState.W:
		assert_eq(gs.tile_at(Vector2i(x, 0)), GameState.Tile.BORDER)
		assert_eq(gs.tile_at(Vector2i(x, GameState.H - 1)), GameState.Tile.BORDER)
	for y in GameState.H:
		assert_eq(gs.tile_at(Vector2i(0, y)), GameState.Tile.BORDER)
		assert_eq(gs.tile_at(Vector2i(GameState.W - 1, y)), GameState.Tile.BORDER)
	for y in range(2, 10, 2):
		for x in range(2, 12, 2):
			assert_eq(gs.tile_at(Vector2i(x, y)), GameState.Tile.WALL, "(%d,%d)" % [x, y])
	assert_eq(gs.tile_at(Vector2i(3, 2)) == GameState.Tile.WALL, false)


func test_crate_ratio_about_70_percent() -> void:
	var empty_or_crate := 0
	var crates := 0
	for y in range(1, 10):
		for x in range(1, 12):
			var t := gs.tile_at(Vector2i(x, y))
			if t == GameState.Tile.CRATE:
				crates += 1
				empty_or_crate += 1
			elif t == GameState.Tile.EMPTY:
				empty_or_crate += 1
	# güvenli bölge (4 köşe x 3 hücre) dışındaki boş hücrelerin %70'i
	var eligible := empty_or_crate - 12
	assert_almost_eq(float(crates), eligible * 0.7, 4.0, "ayna simetrisi yüzünden tam yüzde değil, yakın")


func test_spawn_corners_and_two_neighbours_empty() -> void:
	for s: Vector2i in GameState.SPAWN_CELLS:
		var dx := 1 if s.x < 6 else -1
		var dy := 1 if s.y < 5 else -1
		for c in [s, s + Vector2i(dx, 0), s + Vector2i(0, dy)]:
			assert_eq(gs.tile_at(c), GameState.Tile.EMPTY, str(c))


func test_players_start_at_spawns() -> void:
	assert_eq(gs.players().size(), 2)
	assert_eq(gs.players()[0].pos, Vector2(1, 1))
	assert_eq(gs.players()[1].pos, Vector2(11, 9))


func test_deterministic_with_same_seed() -> void:
	var a := _make(2, 42)
	var b := _make(2, 42)
	for y in GameState.H:
		for x in GameState.W:
			assert_eq(a.tile_at(Vector2i(x, y)), b.tile_at(Vector2i(x, y)))


# ---- hareket

func test_moves_at_speed() -> void:
	_clear_crates()
	_run(0.5, _cmds(Vector2i(1, 0)))
	assert_almost_eq(gs.players()[0].pos.x, 1.0 + 2.0, 0.05)
	assert_eq(gs.players()[0].pos.y, 1.0)


func test_blocked_by_wall() -> void:
	_clear_crates()
	_run(2.0, _cmds(Vector2i(0, -1)))   # kuzey: kenar bloğu; kutu yarı genişliği 0.4 → en çok y=0.9
	assert_almost_eq(gs.players()[0].pos.y, 0.9, 0.01)
	assert_eq(gs.players()[0].cell(), Vector2i(1, 1))


func test_blocked_by_crate() -> void:
	gs._tiles[1 * GameState.W + 3] = GameState.Tile.CRATE
	_run(2.0, _cmds(Vector2i(1, 0)))
	assert_almost_eq(gs.players()[0].pos.x, 3.0 - 1.0 + 0.1, 0.15)  # kutuya 0.4+0.5 kadar yaklaşır
	assert_lt(gs.players()[0].pos.x, 2.2)


func test_diagonal_input_uses_single_axis() -> void:
	_clear_crates()
	_run(0.25, _cmds(Vector2i(1, 1)))
	var q: Vector2 = gs.players()[0].pos
	# T-66: çapraz giriş tek eksene iner; hangisi olduğu bakışa bağlı (ikisi birden kaymaz)
	assert_true(is_equal_approx(q.x, 1.0) != is_equal_approx(q.y, 1.0), "tek eksende ilerler")
	assert_gt(q.x + q.y, 2.5)


func test_corner_slide_aligns_to_free_lane() -> void:
	_clear_crates()
	# Oyuncu (3,1)'de x'ten 0.25 kayık dursun; aşağı (3,2) boş, (4,2) duvar → hizaya kaymalı
	var p: PlayerState = gs.players()[0]
	p.pos = Vector2(3.25, 1.0)
	_run(0.5, _cmds(Vector2i(0, 1)))
	assert_almost_eq(p.pos.x, 3.0, 0.11)   # kutu 0.8 geniş: 0.1 içinde serbest geçer
	assert_gt(p.pos.y, 1.5)


func test_no_slide_when_lane_is_blocked_too() -> void:
	_clear_crates()
	var p: PlayerState = gs.players()[0]
	p.pos = Vector2(2.2, 1.0)   # (2,2) duvar; en yakın koridor x=2, aşağısı duvar
	_run(0.5, _cmds(Vector2i(0, 1)))
	assert_almost_eq(p.pos.y, 1.1, 0.01)   # duvara 0.4+0.5 kadar yaklaşır, kaymaz
	assert_almost_eq(p.pos.x, 2.2, 0.001)


func test_player_moved_signal() -> void:
	_clear_crates()
	watch_signals(gs)
	gs.step(T, _cmds(Vector2i(1, 0)))
	assert_signal_emitted(gs, "player_moved")
	assert_signal_emit_count(gs, "player_moved", 1)


# ---- bomba

func test_place_bomb_signal_and_limit() -> void:
	_clear_crates()
	watch_signals(gs)
	gs.step(T, _cmds(Vector2i.ZERO, true))
	assert_signal_emitted_with_parameters(gs, "bomb_placed", [0, Vector2i(1, 1), 0, 2.5])
	assert_eq(gs.bombs().size(), 1)
	# max_bombs = 1: ikinci bomba konmaz
	_run(0.3, _cmds(Vector2i(1, 0)))
	gs.step(T, _cmds(Vector2i.ZERO, true))
	assert_eq(gs.bombs().size(), 1)


func test_bomb_edge_triggered_within_multi_tick_step() -> void:
	_clear_crates()
	gs.players()[0].stats["max_bombs"] = 5
	gs.step(T * 3.0, _cmds(Vector2i.ZERO, true))
	assert_eq(gs.bombs().size(), 1)


func test_can_leave_own_bomb_but_not_return() -> void:
	_clear_crates()
	gs.step(T, _cmds(Vector2i.ZERO, true))
	_run(0.6, _cmds(Vector2i(1, 0)))     # bomba üstünden çıkar
	var x_out: float = gs.players()[0].pos.x
	assert_gt(x_out, 2.0)
	_run(1.0, _cmds(Vector2i(-1, 0)))    # geri dönemez
	assert_gt(gs.players()[0].pos.x, 1.89)   # bomba hücresine geri giremez


func test_cannot_place_second_bomb_on_same_cell() -> void:
	_clear_crates()
	gs.players()[0].stats["max_bombs"] = 3
	gs.step(T, _cmds(Vector2i.ZERO, true))
	gs.step(T, _cmds(Vector2i.ZERO, true))
	assert_eq(gs.bombs().size(), 1)


func test_fuse_2_5_seconds_then_explodes() -> void:
	_clear_crates()
	watch_signals(gs)
	gs.step(T, _cmds(Vector2i.ZERO, true))
	_run(2.4)
	assert_signal_not_emitted(gs, "explosion_started")
	_run(0.2)
	assert_signal_emitted(gs, "explosion_started")
	assert_eq(gs.bombs().size(), 0)


func test_blast_plus_shape_range_1() -> void:
	_clear_crates()
	var p: PlayerState = gs.players()[0]
	p.pos = Vector2(5, 5)   # (5,5): tüm komşular boş
	p.stats["range"] = 2
	watch_signals(gs)
	gs.step(T, _cmds(Vector2i.ZERO, true))
	_run(2.6)
	var params = get_signal_parameters(gs, "explosion_started")
	var cells: Array = params[2]
	assert_eq(cells.size(), 9)  # merkez + 4*2
	for c in [Vector2i(5, 5), Vector2i(7, 5), Vector2i(3, 5), Vector2i(5, 7), Vector2i(5, 3)]:
		assert_true(cells.has(c), str(c))


func test_blast_stops_at_wall() -> void:
	_clear_crates()
	var p: PlayerState = gs.players()[0]
	p.pos = Vector2(1, 1)
	p.stats["range"] = 5
	watch_signals(gs)
	gs.step(T, _cmds(Vector2i.ZERO, true))
	_run(2.6)
	var cells: Array = get_signal_parameters(gs, "explosion_started")[2]
	# (1,1): kuzey/batı kenar; doğu (2,1)...(6,1) boş, güney (1,2)...(1,6) boş
	assert_false(cells.has(Vector2i(0, 1)))
	assert_false(cells.has(Vector2i(1, 0)))
	assert_true(cells.has(Vector2i(6, 1)))
	# (2,2) duvar: çapraz yayılmaz
	assert_false(cells.has(Vector2i(2, 2)))


func test_blast_stops_at_first_crate_and_destroys_it() -> void:
	_clear_crates()
	gs._tiles[1 * GameState.W + 4] = GameState.Tile.CRATE
	gs._tiles[1 * GameState.W + 5] = GameState.Tile.CRATE
	gs.players()[0].stats["range"] = 6
	watch_signals(gs)
	gs.step(T, _cmds(Vector2i.ZERO, true))
	_run(2.6)
	var cells: Array = get_signal_parameters(gs, "explosion_started")[2]
	assert_true(cells.has(Vector2i(4, 1)))
	assert_false(cells.has(Vector2i(5, 1)))
	assert_eq(gs.tile_at(Vector2i(4, 1)), GameState.Tile.EMPTY)
	assert_eq(gs.tile_at(Vector2i(5, 1)), GameState.Tile.CRATE)
	assert_signal_emitted_with_parameters(gs, "crate_destroyed", [Vector2i(4, 1)])


func test_fire_lasts_half_a_second() -> void:
	_clear_crates()
	gs.step(T, _cmds(Vector2i(0, 0), true))
	# oyuncu kaçsın ki ölmesin
	gs.players()[0].pos = Vector2(1, 1)
	_run(2.5 + 0.1)
	assert_true(gs.fire_cells().has(Vector2i(1, 1)) or gs.players()[0].alive == false)
	_run(0.6)
	assert_eq(gs.fire_cells().size(), 0)


func test_player_in_blast_is_eliminated() -> void:
	_clear_crates()
	watch_signals(gs)
	gs.step(T, _cmds(Vector2i.ZERO, true))
	_run(2.7)
	assert_false(gs.players()[0].alive)
	assert_signal_emitted_with_parameters(gs, "player_eliminated", [0, Vector2i(1, 1), 0])


func test_player_outside_blast_survives() -> void:
	_clear_crates()
	gs.step(T, _cmds(Vector2i.ZERO, true))
	_run(2.7, [null, null])
	assert_true(gs.players()[1].alive)


func test_chain_reaction() -> void:
	_clear_crates()
	gs.players()[0].stats["range"] = 3
	var cmd0 := PlayerCommand.new()
	cmd0.place_bomb = true
	gs.step(T, [cmd0, null])           # t=0: P0 (1,1) bombası, 2.5 sn
	_run(1.0)
	gs.players()[1].pos = Vector2(3, 1)
	var cmd1 := PlayerCommand.new()
	cmd1.place_bomb = true
	gs.step(T, [null, cmd1])           # t=1: P1 (3,1) bombası, tek başına t=3.5'te patlardı
	assert_eq(gs.bombs().size(), 2)
	watch_signals(gs)
	_run(1.6)                          # t=2.6: P0'ınki patladı, zincirle P1'inki 0.06 sn sonra
	assert_signal_emit_count(gs, "explosion_started", 2)
	assert_eq(gs.bombs().size(), 0)


func test_chain_does_not_happen_without_blast_reach() -> void:
	_clear_crates()
	var cmd0 := PlayerCommand.new()
	cmd0.place_bomb = true
	gs.step(T, [cmd0, null])
	_run(1.0)
	gs.players()[1].pos = Vector2(5, 1)   # menzil 1: (5,1) etkilenmez
	var cmd1 := PlayerCommand.new()
	cmd1.place_bomb = true
	gs.step(T, [null, cmd1])
	watch_signals(gs)
	_run(1.6)
	assert_signal_emit_count(gs, "explosion_started", 1)
	assert_eq(gs.bombs().size(), 1)


func test_danger_map_includes_chain() -> void:
	_clear_crates()
	gs.players()[0].stats["range"] = 3
	var cmd0 := PlayerCommand.new()
	cmd0.place_bomb = true
	gs.step(T, [cmd0, null])
	_run(2.0)                          # P0 bombası: ~0.5 sn kaldı
	gs.players()[1].pos = Vector2(3, 1)
	var cmd1 := PlayerCommand.new()
	cmd1.place_bomb = true
	gs.step(T, [null, cmd1])           # P1 bombası: 2.5 sn ama zincirle ~0.56
	var dm := gs.danger_map()
	var d := dm[1 * GameState.W + 3]
	assert_gt(d, 0.4)
	assert_lt(d, 0.6)


func test_danger_map_chain_and_safe() -> void:
	_clear_crates()
	gs.step(T, _cmds(Vector2i.ZERO, true))
	var dm := gs.danger_map()
	assert_almost_eq(dm[1 * GameState.W + 1], 2.5 - T, 0.02)
	assert_eq(dm[5 * GameState.W + 7], INF)
	assert_almost_eq(dm[1 * GameState.W + 2], 2.5 - T, 0.02)  # menzil 1: doğu komşu
	assert_eq(dm[1 * GameState.W + 3], INF)


func test_signals_have_contract_parameters() -> void:
	var expected := {
		"round_started": ["round_index"], "countdown_tick": ["seconds_left"], "round_ended": ["winner_id"],
		"match_ended": ["winner_id"], "player_moved": ["id", "pos", "facing"],
		"player_eliminated": ["id", "cell", "by_id"], "player_powered": ["id", "kind"],
		"player_effect_ended": ["id", "kind"], "shield_consumed": ["id"],
		"bomb_placed": ["bomb_id", "cell", "owner_id", "fuse"], "bomb_kicked": ["bomb_id", "dir"],
		"bomb_moved": ["bomb_id", "pos"], "bomb_stopped": ["bomb_id", "cell"],
		"explosion_started": ["bomb_id", "center", "cells"], "crate_destroyed": ["cell"],
		"powerup_spawned": ["cell", "kind"], "powerup_collected": ["cell", "kind", "player_id"],
		"powerup_destroyed": ["cell", "kind"], "sudden_death_started": [], "server_dropped": ["cell"],
		"time_changed": ["seconds_left"],
	}
	var found := {}
	for s in gs.get_signal_list():
		var names: Array = []
		for a in s["args"]:
			names.append(a["name"])
		found[s["name"]] = names
	for k in expected:
		assert_true(found.has(k), "sinyal yok: " + k)
		assert_eq(found.get(k, []), expected[k], k)


func test_round_started_signal() -> void:
	var cfg := MatchConfig.new()
	var g := GameState.new(cfg)
	watch_signals(g)
	g.start_round()
	assert_signal_emitted_with_parameters(g, "round_started", [1])
	assert_eq(g.round_index(), 1)
