extends GutTest
## GameState kuralları: güçlendirmeler, tur/maç akışı, sudden death (T-13)

const T := GameState.TICK
const W := GameState.W

var gs: GameState


func before_each() -> void:
	gs = _make()


func _make(cfg: MatchConfig = null) -> GameState:
	if cfg == null:
		cfg = MatchConfig.new()
		cfg.player_count = 2
		cfg.seed = 7
	cfg.sudden_orient = 0
	var g := GameState.new(cfg)
	g.start_round()
	g.skip_countdown()
	for y in GameState.H:
		for x in GameState.W:
			if g.tile_at(Vector2i(x, y)) == GameState.Tile.CRATE:
				g._tiles[y * GameState.W + x] = GameState.Tile.EMPTY
	return g


func _cmd(move := Vector2i.ZERO, bomb := false, action := false, slot := 0) -> Array:
	var c := PlayerCommand.new()
	c.move = move
	c.place_bomb = bomb
	c.action = action
	var arr: Array = [null, null, null, null]
	arr[slot] = c
	return arr


func _run(seconds: float, cmds: Array = []) -> void:
	for i in roundi(seconds * 60.0):
		gs.step(T, cmds)


func _p(i: int) -> PlayerState:
	return gs.players()[i]


## Çevresi boş, ortada bir oyuncu bırak (sudden death/tur sonu testleri için)
func _park() -> void:
	_p(0).pos = Vector2(5, 5)
	_p(1).pos = Vector2(7, 5)


# ---------------------------------------------------------------- geri sayım

func test_countdown_ticks_and_blocks_input() -> void:
	var g := GameState.new(MatchConfig.new())
	watch_signals(g)
	g.start_round()
	assert_eq(g.phase(), GameState.Phase.COUNTDOWN)
	var start_pos: Vector2 = g.players()[0].pos
	var mv := PlayerCommand.new()
	mv.move = Vector2i(1, 0)
	for i in 60 * 2:
		g.step(T, [mv, null])
	assert_eq(g.players()[0].pos, start_pos, "geri sayımda hareket yok")
	assert_eq(g.phase(), GameState.Phase.COUNTDOWN)
	for i in 60 * 2:
		g.step(T, [mv, null])
	assert_eq(g.phase(), GameState.Phase.PLAYING)
	var seen: Array = []
	for i in get_signal_emit_count(g, "countdown_tick"):
		seen.append(get_signal_parameters(g, "countdown_tick", i)[0])
	assert_eq(seen, [3, 2, 1, 0])


# ---------------------------------------------------------------- güçlendirmeler

func test_range_batch_cache_stats_and_caps() -> void:
	var p := _p(0)
	gs._apply_powerup(p, "range")
	gs._apply_powerup(p, "batch")
	gs._apply_powerup(p, "cache")
	assert_eq(p.stats["range"], 2)
	assert_eq(p.stats["max_bombs"], 2)
	assert_almost_eq(float(p.stats["speed"]), 4.6, 0.001)
	for i in 20:
		gs._apply_powerup(p, "range")
		gs._apply_powerup(p, "batch")
		gs._apply_powerup(p, "cache")
	assert_eq(p.stats["range"], 8)
	assert_eq(p.stats["max_bombs"], 8)
	assert_almost_eq(float(p.stats["speed"]), 7.0, 0.001)


func test_effect_powerups_values() -> void:
	var p := _p(0)
	gs._apply_powerup(p, "push")
	gs._apply_powerup(p, "firewall")
	gs._apply_powerup(p, "deploy")
	gs._apply_powerup(p, "hotfix")
	assert_true(p.effects["push"])
	assert_true(p.effects["firewall"])
	assert_eq(p.effects["deploy"], 15.0)
	assert_eq(p.effects["hotfix"], 10.0)


func test_walking_over_powerup_collects_it() -> void:
	gs._powerups[Vector2i(2, 1)] = "range"
	watch_signals(gs)
	_run(0.4, _cmd(Vector2i(1, 0)))
	assert_eq(_p(0).stats["range"], 2)
	assert_eq(gs.powerup_at(Vector2i(2, 1)), "")
	assert_signal_emitted_with_parameters(gs, "powerup_collected", [Vector2i(2, 1), "range", 0])
	assert_signal_emitted_with_parameters(gs, "player_powered", [0, "range"])


func test_crate_drop_chance_and_spawn_signal() -> void:
	gs.config.powerup_drop_chance = 1.0
	gs.config.powerup_weights = {"cache": 1}
	gs._tiles[1 * W + 3] = GameState.Tile.CRATE
	_p(0).stats["range"] = 3
	watch_signals(gs)
	gs.step(T, _cmd(Vector2i.ZERO, true))
	_run(2.6)
	assert_signal_emitted_with_parameters(gs, "powerup_spawned", [Vector2i(3, 1), "cache"])
	assert_eq(gs.powerup_at(Vector2i(3, 1)), "cache")


func test_no_drop_when_chance_zero() -> void:
	gs.config.powerup_drop_chance = 0.0
	gs._tiles[1 * W + 3] = GameState.Tile.CRATE
	_p(0).stats["range"] = 3
	watch_signals(gs)
	gs.step(T, _cmd(Vector2i.ZERO, true))
	_run(2.6)
	assert_signal_not_emitted(gs, "powerup_spawned")


func test_drop_rate_about_45_percent_and_weighted() -> void:
	var n := 3000
	var spawned := 0
	var counts := {}
	for i in n:
		gs._powerups.clear()
		gs._maybe_drop_powerup(Vector2i(3, 3))
		if gs._powerups.has(Vector2i(3, 3)):
			spawned += 1
			var k: String = gs._powerups[Vector2i(3, 3)]
			counts[k] = int(counts.get(k, 0)) + 1
	assert_between(float(spawned) / n, 0.41, 0.49)
	# T-56: aksiyon perkleri (range, batch, push, deploy) toplamın en az %65'i; ceza perki hotfix en seyrek
	var action := int(counts.get("range", 0)) + int(counts.get("batch", 0)) + int(counts.get("push", 0)) + int(counts.get("deploy", 0))
	assert_gt(float(action) / spawned, 0.65)
	assert_gt(int(counts["deploy"]), int(counts["hotfix"]))
	assert_gt(int(counts["range"]), int(counts["hotfix"]) * 2)
	assert_true(counts.has("hotfix") and counts.has("firewall") and counts.has("push"))


func test_blast_burns_powerup() -> void:
	gs._powerups[Vector2i(2, 1)] = "batch"
	watch_signals(gs)
	gs.step(T, _cmd(Vector2i.ZERO, true))
	_run(2.6)
	assert_signal_emitted_with_parameters(gs, "powerup_destroyed", [Vector2i(2, 1), "batch"])
	assert_eq(gs.powerup_at(Vector2i(2, 1)), "")


func test_firewall_absorbs_one_explosion() -> void:
	_p(0).effects["firewall"] = true
	watch_signals(gs)
	gs.step(T, _cmd(Vector2i.ZERO, true))
	_run(3.2)
	assert_true(_p(0).alive)
	assert_signal_emit_count(gs, "shield_consumed", 1)
	assert_signal_emitted_with_parameters(gs, "shield_consumed", [0])
	assert_false(_p(0).effects.has("firewall"))
	# ikinci patlama öldürür
	gs.step(T, _cmd(Vector2i.ZERO, true))
	_run(3.0)
	assert_false(_p(0).alive)


func test_push_kicks_bomb_until_wall() -> void:
	_p(0).effects["push"] = true
	_p(1).pos = Vector2(3, 1)
	var c1 := PlayerCommand.new()
	c1.place_bomb = true
	gs.step(T, [null, c1])
	_p(1).pos = Vector2(11, 9)
	watch_signals(gs)
	_run(2.0, _cmd(Vector2i(1, 0)))
	assert_signal_emitted(gs, "bomb_kicked")
	assert_signal_emitted(gs, "bomb_moved")
	assert_signal_emitted_with_parameters(gs, "bomb_kicked", [0, Vector2i(1, 0)])
	assert_signal_emitted_with_parameters(gs, "bomb_stopped", [0, Vector2i(11, 1)])
	assert_eq(gs.bombs()[0].cell, Vector2i(11, 1))


func test_without_push_bomb_stays() -> void:
	_p(1).pos = Vector2(3, 1)
	var c1 := PlayerCommand.new()
	c1.place_bomb = true
	gs.step(T, [null, c1])
	_p(1).pos = Vector2(11, 9)
	watch_signals(gs)
	_run(1.5, _cmd(Vector2i(1, 0)))
	assert_signal_not_emitted(gs, "bomb_kicked")
	assert_eq(gs.bombs()[0].cell, Vector2i(3, 1))


func test_kicked_bomb_stops_before_player() -> void:
	_p(0).effects["push"] = true
	_p(1).pos = Vector2(3, 1)
	var c1 := PlayerCommand.new()
	c1.place_bomb = true
	gs.step(T, [null, c1])
	_p(1).pos = Vector2(7, 1)    # yoldaki oyuncu
	_run(1.5, _cmd(Vector2i(1, 0)))
	assert_eq(gs.bombs()[0].cell, Vector2i(6, 1))


func test_deploy_bombs_do_not_fuse_and_action_detonates() -> void:
	_p(0).effects["deploy"] = 15.0
	_p(0).stats["max_bombs"] = 3
	_p(0).pos = Vector2(5, 5)
	gs.step(T, _cmd(Vector2i.ZERO, true))
	_run(4.0)    # 2.5 sn fitili çoktan geçti
	assert_eq(gs.bombs().size(), 1, "deploy bombası fitille patlamaz")
	watch_signals(gs)
	gs.step(T, _cmd(Vector2i.ZERO, false, true))
	gs.step(T, _cmd())
	assert_signal_emitted(gs, "explosion_started")
	assert_eq(gs.bombs().size(), 0)


func test_deploy_all_explode_when_effect_ends() -> void:
	_p(0).effects["deploy"] = 1.0
	_p(0).pos = Vector2(5, 5)
	gs.step(T, _cmd(Vector2i.ZERO, true))
	watch_signals(gs)
	_run(0.9)
	assert_signal_not_emitted(gs, "explosion_started")
	_run(0.3)
	assert_signal_emitted(gs, "explosion_started")
	assert_signal_emitted_with_parameters(gs, "player_effect_ended", [0, "deploy"])


func test_deploy_lasts_15_seconds() -> void:
	gs._apply_powerup(_p(0), "deploy")
	_p(0).pos = Vector2(5, 5)
	watch_signals(gs)
	_run(14.9)
	assert_signal_not_emitted(gs, "player_effect_ended")
	_run(0.2)
	assert_signal_emitted_with_parameters(gs, "player_effect_ended", [0, "deploy"])


func test_hotfix_reverses_controls_for_10_seconds() -> void:
	_p(0).pos = Vector2(5, 5)
	gs._apply_powerup(_p(0), "hotfix")
	_run(0.25, _cmd(Vector2i(1, 0)))
	assert_lt(_p(0).pos.x, 5.0)
	watch_signals(gs)
	_run(9.8)
	assert_signal_emitted_with_parameters(gs, "player_effect_ended", [0, "hotfix"])
	var x0 := _p(0).pos.x
	_run(0.25, _cmd(Vector2i(1, 0)))
	assert_gt(_p(0).pos.x, x0)


# ---------------------------------------------------------------- tur ve maç

func test_last_player_alive_wins_round() -> void:
	_park()
	watch_signals(gs)
	gs._eliminate(_p(1), 0)
	gs.step(T, [])
	assert_signal_emitted_with_parameters(gs, "round_ended", [0])
	assert_eq(_p(0).wins, 1)
	assert_eq(gs.phase(), GameState.Phase.ROUND_OVER)
	assert_signal_not_emitted(gs, "match_ended")


func test_draw_when_both_die_same_tick() -> void:
	_park()
	watch_signals(gs)
	gs._eliminate(_p(0), 1)
	gs._eliminate(_p(1), 0)
	gs.step(T, [])
	assert_signal_emitted_with_parameters(gs, "round_ended", [-1])
	assert_eq(_p(0).wins, 0)
	assert_eq(_p(1).wins, 0)


func test_draw_on_timeout() -> void:
	var cfg := MatchConfig.new()
	cfg.sudden_death_at = -1.0   # sudden death yok
	gs = _make(cfg)
	_park()
	gs._time_left = 0.05
	watch_signals(gs)
	_run(0.2)
	assert_signal_emitted_with_parameters(gs, "round_ended", [-1])


func test_round_lasts_120_seconds() -> void:
	assert_eq(gs.time_left(), 120.0)
	_park()
	watch_signals(gs)
	_run(2.0)
	assert_almost_eq(gs.time_left(), 118.0, 0.05)
	assert_signal_emitted_with_parameters(gs, "time_changed", [118])


func test_match_ends_at_three_wins() -> void:
	_park()
	_p(0).wins = 2
	watch_signals(gs)
	gs._eliminate(_p(1), 0)
	gs.step(T, [])
	assert_signal_emitted_with_parameters(gs, "round_ended", [0])
	assert_signal_emitted_with_parameters(gs, "match_ended", [0])
	assert_eq(gs.phase(), GameState.Phase.MATCH_OVER)
	assert_eq(gs.match_winner(), 0)


func test_wins_persist_across_rounds() -> void:
	_park()
	gs._eliminate(_p(1), 0)
	gs.step(T, [])
	assert_eq(_p(0).wins, 1)
	gs.start_round()
	assert_eq(_p(0).wins, 1)
	assert_true(_p(1).alive)
	assert_eq(gs.round_index(), 2)
	assert_eq(gs.phase(), GameState.Phase.COUNTDOWN)


func test_start_round_resets_powerups_and_stats() -> void:
	gs._apply_powerup(_p(0), "range")
	gs._apply_powerup(_p(0), "push")
	gs._powerups[Vector2i(3, 3)] = "cache"
	gs.start_round()
	assert_eq(_p(0).stats["range"], 1)
	assert_false(_p(0).effects.has("push"))
	assert_eq(gs.powerup_at(Vector2i(3, 3)), "")


# ---------------------------------------------------------------- sudden death

func test_sudden_death_starts_at_30_seconds_left() -> void:
	_park()
	gs._time_left = 30.5
	watch_signals(gs)
	_run(0.3)
	assert_signal_not_emitted(gs, "sudden_death_started")
	assert_false(gs.is_sudden_death())
	_run(0.4)
	assert_signal_emit_count(gs, "sudden_death_started", 1)
	assert_true(gs.is_sudden_death())


func test_sudden_death_spiral_drops_every_half_second() -> void:
	_park()
	gs._time_left = 30.0
	watch_signals(gs)
	_run(5.0)
	var n: int = get_signal_emit_count(gs, "server_dropped")
	assert_between(n, 10, 11)
	assert_eq(get_signal_parameters(gs, "server_dropped", 0)[0], Vector2i(1, 1))
	assert_eq(get_signal_parameters(gs, "server_dropped", 1)[0], Vector2i(2, 1))
	assert_eq(get_signal_parameters(gs, "server_dropped", 10 - 1)[0], Vector2i(10, 1))
	assert_eq(gs.tile_at(Vector2i(1, 1)), GameState.Tile.SERVER)


func test_sudden_death_spiral_covers_outer_ring_first() -> void:
	var order: Array = gs._sudden_order
	assert_eq(order.size(), 11 * 9)
	# ilk 2*(11+9)-4 = 36 hücre dış halka (x veya y kenarda)
	for i in 36:
		var c: Vector2i = order[i]
		assert_true(c.x == 1 or c.x == 11 or c.y == 1 or c.y == 9, str(c))
	assert_eq(order[10], Vector2i(11, 1))
	assert_eq(order[18], Vector2i(11, 9))
	assert_eq(order[28], Vector2i(1, 9))


func test_server_drop_eliminates_player_below() -> void:
	gs._time_left = 30.0
	watch_signals(gs)
	_run(0.1)    # ilk kasa (1,1)'e iner, oyuncu 0 orada
	assert_signal_emitted_with_parameters(gs, "server_dropped", [Vector2i(1, 1)])
	assert_signal_emitted_with_parameters(gs, "player_eliminated", [0, Vector2i(1, 1), -1])
	assert_false(_p(0).alive)


func test_server_blocks_blast_and_movement() -> void:
	_park()
	gs._tiles[5 * W + 6] = GameState.Tile.SERVER
	_p(0).stats["range"] = 4
	watch_signals(gs)
	gs.step(T, _cmd(Vector2i.ZERO, true))
	_run(2.6)
	var cells: Array = get_signal_parameters(gs, "explosion_started")[2]
	assert_false(cells.has(Vector2i(6, 5)))


func test_server_drop_detonates_bomb_beneath() -> void:
	_park()
	_p(0).pos = Vector2(3, 1)
	gs.step(T, _cmd(Vector2i.ZERO, true))
	_p(0).pos = Vector2(9, 9)
	gs._sudden = true
	gs._sudden_idx = 2        # sarmalda (3,1)
	gs._sudden_timer = 0.5
	watch_signals(gs)
	gs.step(T, [])
	assert_signal_emitted(gs, "explosion_started")
	assert_signal_emitted_with_parameters(gs, "server_dropped", [Vector2i(3, 1)])


func test_server_drop_converts_crate_and_destroys_powerup() -> void:
	_park()
	gs._tiles[1 * W + 3] = GameState.Tile.CRATE
	gs._powerups[Vector2i(4, 1)] = "range"
	gs._sudden = true
	gs._sudden_idx = 2
	gs._sudden_timer = 1.0
	watch_signals(gs)
	gs.step(T, [])
	assert_eq(gs.tile_at(Vector2i(3, 1)), GameState.Tile.SERVER)
	assert_eq(gs.tile_at(Vector2i(4, 1)), GameState.Tile.SERVER)
	assert_signal_emitted_with_parameters(gs, "powerup_destroyed", [Vector2i(4, 1), "range"])


# ---------------------------------------------------------------- dayanıklılık (rastgele oyun)

func test_random_play_always_finishes_round_and_is_deterministic() -> void:
	var results: Array = []
	for run in 2:
		var cfg := MatchConfig.new()
		cfg.player_count = 4
		cfg.seed = 99
		var g := GameState.new(cfg)
		g.start_round()
		g.skip_countdown()
		var r := RandomNumberGenerator.new()
		r.seed = 5
		var ended := [false]
		var winner := [-2]
		g.round_ended.connect(func(w: int) -> void:
			ended[0] = true
			winner[0] = w)
		for i in 60 * 130:
			var cmds: Array = []
			for p in 4:
				var c := PlayerCommand.new()
				c.move = [Vector2i.ZERO, Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)][r.randi() % 5]
				c.place_bomb = r.randf() < 0.05
				c.action = r.randf() < 0.02
				cmds.append(c)
			g.step(T, cmds)
			if ended[0]:
				break
		assert_true(ended[0], "tur bitmeli")
		results.append([winner[0], g.time_left(), g.bombs().size()])
	assert_eq(results[0], results[1], "aynı seed + aynı komutlar = aynı sonuç")


# ---------------------------------------------------------------- v2.0 patlama & kutu arkası koruma

func test_crate_absorbs_blast_player_behind_pressing_against_crate_survives() -> void:
	# Bomba (2,1) menzil 4, kutu (4,1), P1 kutunun arkasında (5,1) kutuya yaslanıyor.
	# Kutu patlamayı emer: (4,1) hücresine ölümcül ateş yazılmaz, P1 hayatta kalır.
	gs._tiles[1 * W + 4] = GameState.Tile.CRATE
	_p(0).pos = Vector2(2, 1)
	_p(0).stats["range"] = 4
	_p(1).pos = Vector2(5, 1)
	gs.step(T, _cmd(Vector2i.ZERO, true, false, 0))
	_p(0).pos = Vector2(1, 5)   # P0 uzaklaşır
	_run(2.7, _cmd(Vector2i(-1, 0), false, false, 1))
	assert_eq(gs.tile_at(Vector2i(4, 1)), GameState.Tile.EMPTY, "kutu kırılmalı")
	assert_true(_p(1).alive, "kutunun arkasındaki oyuncu patlamadan ölmemeli")


func test_chained_bombs_do_not_pierce_broken_crate_shield() -> void:
	# İki zincirleme bomba: (2,1) ve (1,1), kutu (4,1), P1 (5,1)'de.
	# Birinci bomba kutuyu kırar; 0.06 sn sonra patlayan ikinci bomba kırılan kutuyu delip geçemez.
	gs._tiles[1 * W + 4] = GameState.Tile.CRATE
	_p(0).stats["max_bombs"] = 3
	_p(0).stats["range"] = 6
	_p(0).pos = Vector2(2, 1)
	gs.step(T, _cmd(Vector2i.ZERO, true, false, 0))
	_p(0).pos = Vector2(1, 1)
	gs.step(T, _cmd(Vector2i.ZERO, true, false, 0))
	_p(0).pos = Vector2(1, 5)
	_p(1).pos = Vector2(5, 1)
	_run(2.9)
	assert_eq(gs.tile_at(Vector2i(4, 1)), GameState.Tile.EMPTY)
	assert_true(_p(1).alive, "zincirleme ikinci bomba kırılan kutunun arkasındaki oyuncuyu vurmamalı")


func test_fire_inner_hitbox_hits_player_overlapping_explosion() -> void:
	# P1'in merkezi (2.40, 1.0) → roundi = 2 olsa da gövdesi (3,1) ateş hücresinin içinde.
	_p(0).pos = Vector2(1, 5)
	_p(1).pos = Vector2(2.40, 1.0)
	gs._fire[Vector2i(3, 1)] = {"t": 0.4, "owner": 0}
	gs.step(T, [])
	assert_false(_p(1).alive, "alevin içine taşan oyuncu hasar almalı")


func test_fire_fade_tail_is_non_lethal() -> void:
	# Patlama animasyonu solmaya başladıktan sonra (t <= FIRE_FADE_SAFE) kareye giren oyuncu ölmemeli.
	_p(0).pos = Vector2(1, 5)
	_p(1).pos = Vector2(3.0, 1.0)
	gs._fire[Vector2i(3, 1)] = {"t": GameState.FIRE_FADE_SAFE, "owner": 0}
	gs.step(T, [])
	assert_true(_p(1).alive, "sönme kuyruğundaki ateş oyuncuyu öldürmemeli")
