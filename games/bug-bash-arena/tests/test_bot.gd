extends GutTest
## Bot AI (T-24): tehlikeden kaçış, kaçışsız bomba koymama, güçlendirmeye yönelme, Deploy, Hotfix, sonlanma

const T := GameState.TICK
const W := GameState.W

var gs: GameState


func _make(players := 2, crates := false) -> GameState:
	var cfg := MatchConfig.new()
	cfg.player_count = players
	cfg.seed = 11
	cfg.powerup_drop_chance = 0.0
	var g := GameState.new(cfg)
	g.start_round()
	g.skip_countdown()
	if not crates:
		for y in GameState.H:
			for x in GameState.W:
				if g.tile_at(Vector2i(x, y)) == GameState.Tile.CRATE:
					g._tiles[y * W + x] = GameState.Tile.EMPTY
	return g


## Bot slot 0'ı sürer, diğer oyuncular boşta
func _run(brain: BotBrain, seconds: float) -> void:
	for i in roundi(seconds * 60.0):
		var cmds: Array = [brain.command(gs), null]
		gs.step(T, cmds)


func _bomb_owned_by(id: int) -> bool:
	for b: BombState in gs.bombs():
		if b.owner == id:
			return true
	return false


# ---- tehlikeden kaçış

func test_flees_from_a_bomb_on_every_level() -> void:
	for level in [BotBrain.Level.EASY, BotBrain.Level.MEDIUM, BotBrain.Level.HARD]:
		gs = _make()
		gs.players()[0].pos = Vector2(5, 5)
		gs.players()[0].stats["range"] = 3
		gs.players()[1].pos = Vector2(11, 9)
		# rakip oyuncunun bombası bot'un tam üstünde
		var c := PlayerCommand.new()
		c.place_bomb = true
		gs.players()[1].pos = Vector2(5, 5)
		gs.step(T, [null, c])
		gs.players()[1].pos = Vector2(11, 9)
		gs.players()[1].stats["range"] = 3
		_run(BotBrain.new(0, level, 1), 3.2)
		assert_true(gs.players()[0].alive, "seviye %d bombadan kaçmalı" % level)


func test_flees_from_chain_threat() -> void:
	gs = _make()
	gs.players()[0].pos = Vector2(5, 1)
	gs.players()[1].pos = Vector2(11, 9)
	gs.players()[0].stats["range"] = 2
	# (5,1) bombası: bot kendi bombasının üstünde başlar
	var c := PlayerCommand.new()
	c.place_bomb = true
	gs.step(T, [c, null])
	_run(BotBrain.new(0, BotBrain.Level.HARD, 2), 3.2)
	assert_true(gs.players()[0].alive)


# ---- kaçışsız bomba koymama

func test_does_not_place_bomb_without_escape() -> void:
	for level in [BotBrain.Level.MEDIUM, BotBrain.Level.HARD]:
		gs = _make()
		gs.players()[1].pos = Vector2(11, 9)
		# (1,1) köşesi: doğu ve güney kutu → bomba koyarsa kaçış yok
		gs._tiles[1 * W + 2] = GameState.Tile.CRATE
		gs._tiles[2 * W + 1] = GameState.Tile.CRATE
		_run(BotBrain.new(0, level, 3), 4.0)
		assert_false(_bomb_owned_by(0), "kaçışsız yerde bomba koymamalı (seviye %d)" % level)
		assert_true(gs.players()[0].alive)


# ---- güçlendirmeye yönelme

func test_goes_for_powerup() -> void:
	gs = _make()
	gs.players()[1].pos = Vector2(11, 9)
	gs._powerups[Vector2i(5, 1)] = "range"
	_run(BotBrain.new(0, BotBrain.Level.MEDIUM, 4), 4.0)
	assert_eq(gs.players()[0].stats["range"], 2, "güçlendirmeyi almalı")


func test_medium_avoids_hotfix_powerup() -> void:
	gs = _make()
	gs.players()[1].pos = Vector2(11, 9)
	gs._powerups[Vector2i(4, 1)] = "hotfix"
	_run(BotBrain.new(0, BotBrain.Level.MEDIUM, 5), 3.0)
	assert_false(gs.players()[0].effects.has("hotfix"))


func test_hard_compensates_hotfix() -> void:
	gs = _make()
	gs.players()[1].pos = Vector2(11, 9)
	gs.players()[0].effects["hotfix"] = 10.0
	gs._powerups[Vector2i(5, 1)] = "range"
	_run(BotBrain.new(0, BotBrain.Level.HARD, 6), 4.0)
	assert_eq(gs.players()[0].stats["range"], 2, "Zor ters kontrolü telafi eder")


# ---- kutu kırma

func test_breaks_crates_and_survives() -> void:
	gs = _make(2, true)
	gs.players()[1].pos = Vector2(11, 9)
	# doğuş cebinin yanındaki kutular açık: bot'a en az 4 hücrelik kaçış alanı kalır
	for c in [Vector2i(3, 1), Vector2i(4, 1), Vector2i(1, 3), Vector2i(1, 4), Vector2i(5, 2), Vector2i(2, 3)]:
		gs._tiles[c.y * GameState.W + c.x] = GameState.Tile.EMPTY
	var before := 0
	for y in GameState.H:
		for x in GameState.W:
			if gs.tile_at(Vector2i(x, y)) == GameState.Tile.CRATE:
				before += 1
	_run(BotBrain.new(0, BotBrain.Level.HARD, 7), 20.0)
	var after := 0
	for y in GameState.H:
		for x in GameState.W:
			if gs.tile_at(Vector2i(x, y)) == GameState.Tile.CRATE:
				after += 1
	assert_lt(after, before - 2, "kutu kırmalı")
	assert_true(gs.players()[0].alive, "kendi bombasında ölmemeli")


# ---- Deploy

func test_hard_detonates_deploy_when_enemy_in_blast() -> void:
	gs = _make()
	var p: PlayerState = gs.players()[0]
	p.pos = Vector2(3, 5)
	p.effects["deploy"] = 15.0
	gs.players()[1].pos = Vector2(5, 1)
	# P1'in bombası değil, P0'ın uzaktan bombası (7,5) menzil 2
	p.pos = Vector2(7, 5)
	p.stats["range"] = 2
	var c := PlayerCommand.new()
	c.place_bomb = true
	gs.step(T, [c, null])
	assert_true(gs.bombs()[0].remote)
	p.pos = Vector2(3, 5)
	gs.players()[1].pos = Vector2(8, 5)
	var brain := BotBrain.new(0, BotBrain.Level.HARD, 8)
	var cmd := brain.command(gs)
	assert_true(cmd.action, "rakip menzildeyken uzaktan patlatmalı")


func test_does_not_detonate_deploy_when_self_in_blast() -> void:
	gs = _make()
	var p: PlayerState = gs.players()[0]
	p.effects["deploy"] = 15.0
	p.pos = Vector2(7, 5)
	p.stats["range"] = 2
	var c := PlayerCommand.new()
	c.place_bomb = true
	gs.step(T, [c, null])
	p.pos = Vector2(6, 5)
	gs.players()[1].pos = Vector2(8, 5)
	var cmd := BotBrain.new(0, BotBrain.Level.HARD, 9).command(gs)
	assert_false(cmd.action, "kendi menzilindeyken patlatmaz")


# ---- Push

func test_hard_with_push_kicks_bomb_toward_enemy() -> void:
	gs = _make()
	var p: PlayerState = gs.players()[0]
	p.effects["push"] = true
	gs.players()[1].pos = Vector2(9, 1)
	# (4,1)'e bir bomba (P1 koyar), bot (1,1)'de
	gs.players()[1].pos = Vector2(4, 1)
	var c := PlayerCommand.new()
	c.place_bomb = true
	gs.step(T, [null, c])
	gs.players()[1].pos = Vector2(9, 1)
	var brain := BotBrain.new(0, BotBrain.Level.HARD, 10)
	watch_signals(gs)
	_run(brain, 2.0)
	assert_signal_emitted(gs, "bomb_kicked")


# ---- genel

func test_dead_bot_and_countdown_produce_no_input() -> void:
	gs = _make()
	var brain := BotBrain.new(0, BotBrain.Level.HARD, 1)
	gs.players()[0].alive = false
	assert_eq(brain.command(gs).move, Vector2i.ZERO)
	var g2 := GameState.new(MatchConfig.new())
	g2.start_round()
	assert_eq(BotBrain.new(0, BotBrain.Level.HARD, 1).command(g2).move, Vector2i.ZERO)


func test_commands_are_single_axis() -> void:
	gs = _make(2, true)
	var brain := BotBrain.new(0, BotBrain.Level.MEDIUM, 12)
	for i in 600:
		var cmd := brain.command(gs)
		assert_false(cmd.move.x != 0 and cmd.move.y != 0)
		gs.step(T, [cmd, null])


func test_deterministic_for_same_seed() -> void:
	var results: Array = []
	for run in 2:
		gs = _make(2, true)
		var brains := [BotBrain.new(0, BotBrain.Level.MEDIUM, 21), BotBrain.new(1, BotBrain.Level.MEDIUM, 21)]
		for i in 900:
			gs.step(T, [brains[0].command(gs), brains[1].command(gs)])
		results.append([gs.players()[0].pos, gs.players()[1].pos, gs.bombs().size()])
	assert_eq(results[0], results[1])


func test_bot_round_always_finishes() -> void:
	gs = _make(4, true)
	var brains: Array = []
	for i in 4:
		brains.append(BotBrain.new(i, BotBrain.Level.MEDIUM, 31))
	var ticks := 0
	while gs.phase() == GameState.Phase.PLAYING and ticks < 60 * 150:
		var cmds: Array = []
		for b: BotBrain in brains:
			cmds.append(b.command(gs))
		gs.step(T, cmds)
		ticks += 1
	assert_ne(gs.phase(), GameState.Phase.PLAYING, "tur 150 sn içinde bitmeli (sudden death)")
