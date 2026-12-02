extends GutTest
## T-35: slot adaleti — simetrik harita, sıra bağımsızlığı, aynı tick ölümleri, dönen sarmal

const T := GameState.TICK


func _make(players := 4, seed := 5, crates := true) -> GameState:
	var cfg := MatchConfig.new()
	cfg.player_count = players
	cfg.seed = seed
	cfg.powerup_drop_chance = 0.0
	var g := GameState.new(cfg)
	g.start_round()
	g.skip_countdown()
	if not crates:
		for y in GameState.H:
			for x in GameState.W:
				if g.tile_at(Vector2i(x, y)) == GameState.Tile.CRATE:
					g._tiles[y * GameState.W + x] = GameState.Tile.EMPTY
	return g


func _idle(g: GameState, ticks: int) -> void:
	for i in ticks:
		g.step(T, [null, null, null, null])


func test_crate_layout_is_four_fold_symmetric() -> void:
	for seed in [1, 2, 3, 99]:
		var g := _make(4, seed)
		for y in GameState.H:
			for x in GameState.W:
				var t := g.tile_at(Vector2i(x, y))
				assert_eq(g.tile_at(Vector2i(GameState.W - 1 - x, y)), t, "x yansıma (%d,%d)" % [x, y])
				assert_eq(g.tile_at(Vector2i(x, GameState.H - 1 - y)), t, "y yansıma (%d,%d)" % [x, y])


func test_contested_powerup_goes_to_each_player_across_tick_parity() -> void:
	var winners := {}
	for extra in [0, 1]:
		var g := _make(2, 5, false)
		_idle(g, extra)
		g.players()[0].pos = Vector2(5, 5)
		g.players()[1].pos = Vector2(5, 5)
		g._powerups[Vector2i(5, 5)] = "range"
		_idle(g, 1)
		for p: PlayerState in g.players():
			if p.stats["range"] == 2:
				winners[p.id] = true
	assert_eq(winners.size(), 2, "çakışan güçlendirmeyi sırayla iki oyuncu da alır")


func test_same_tick_deaths_are_a_draw() -> void:
	var g := _make(2, 5, false)
	g.players()[0].pos = Vector2(3, 3)
	g.players()[1].pos = Vector2(3, 3)
	var result := [-2]
	g.round_ended.connect(func(w: int) -> void: result[0] = w)
	g._fire[Vector2i(3, 3)] = {"t": 0.5, "owner": 0}
	_idle(g, 2)
	assert_eq(result[0], -1, "aynı tick'te iki ölüm = berabere")


func test_same_cell_bomb_placement_rotates() -> void:
	var owners := {}
	for extra in [0, 1]:
		var g := _make(2, 5, false)
		_idle(g, extra)
		g.players()[0].pos = Vector2(5, 5)
		g.players()[1].pos = Vector2(5, 5)
		var a := PlayerCommand.new()
		a.place_bomb = true
		var b := PlayerCommand.new()
		b.place_bomb = true
		g.step(T, [a, b])
		assert_eq(g.bombs().size(), 1)
		owners[g.bombs()[0].owner] = true
	assert_eq(owners.size(), 2, "aynı hücreye bomba önceliği döner")


func test_spiral_start_corner_rotates_per_round() -> void:
	var cfg := MatchConfig.new()
	cfg.player_count = 4
	cfg.seed = 3
	var g := GameState.new(cfg)
	var starts := {}
	for r in 4:
		g.start_round()
		starts[g._sudden_order[0]] = true
	assert_eq(starts.size(), 4, "4 turda 4 farklı başlangıç köşesi")
