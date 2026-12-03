## T-66: hareket akıcılığı — köşe kaydırma, çapraz giriş çözümü, dokunmatik yön eşlemesi.
extends GutTest

var gs: GameState


func before_each() -> void:
	var cfg := MatchConfig.new()
	cfg.player_count = 2
	cfg.seed = 1
	gs = GameState.new(cfg)
	gs.start_round()
	for i in 4:
		gs.step(GameState.TICK * 60.0, [])   # geri sayımı geç
	for i in GameState.W * GameState.H:
		if gs._tiles[i] == GameState.Tile.CRATE:
			gs._tiles[i] = GameState.Tile.EMPTY


func _run(seconds: float, move: Vector2i, who := 0) -> void:
	for t in int(seconds * 60.0):
		var cmds: Array = [PlayerCommand.new(), PlayerCommand.new()]
		(cmds[who] as PlayerCommand).move = move
		gs.step(GameState.TICK, cmds)


func test_playing_phase() -> void:
	assert_eq(gs.phase(), GameState.Phase.PLAYING)


func test_turn_into_corridor_with_offset_does_not_stick() -> void:
	# Yatay koridorda (y=1) hücre merkezinden 2..10 piksel (1 hücre = ~48 px) kayık dururken aşağı dönülür
	for px in [2, 4, 6, 8, 10]:
		var off := float(px) / 48.0
		for sign in [-1.0, 1.0]:
			var p: PlayerState = gs.players()[0]
			p.pos = Vector2(3.0 + off * sign, 1.0)
			_run(0.4, Vector2i(0, 1))
			assert_gt(p.pos.y, 1.6, "px=%d sign=%d: aşağı dönebilmeli" % [px, sign])
			assert_almost_eq(p.pos.x, 3.0, 0.11)


func test_turn_at_cell_boundary_nearest_lane() -> void:
	# 0.45'e kadar kayık: en yakın şeride oturur
	var p: PlayerState = gs.players()[0]
	for x in [3.42, 3.5, 3.47]:
		p.pos = Vector2(x, 1.0)
		_run(0.5, Vector2i(0, 1))
		assert_gt(p.pos.y, 1.6, "x=%.2f" % x)
		p.pos = Vector2(3.0, 1.0)


func test_straight_into_wall_stops() -> void:
	var p: PlayerState = gs.players()[0]
	p.pos = Vector2(3.0, 1.0)
	_run(0.5, Vector2i(0, -1))   # y=0 sınır duvarı
	assert_almost_eq(p.pos.y, 1.0, 0.11)
	assert_almost_eq(p.pos.x, 3.0, 0.001, "duvara giden yana kaymaz")


func test_slide_keeps_forward_speed() -> void:
	var p: PlayerState = gs.players()[0]
	p.pos = Vector2(3.2, 1.0)
	_run(0.25, Vector2i(0, 1))
	# 0.25 sn * 4 hücre/sn = 1.0 hücre; kayma 0.2 → ileri en az ~0.7 gitmiş olmalı
	assert_gt(p.pos.y - 1.0, 0.7)


func test_diagonal_turns_at_corner_when_ahead_blocked() -> void:
	var p: PlayerState = gs.players()[0]
	p.pos = Vector2(11.0, 1.0)   # ileride (12,1) sınır duvarı; aşağı (11,2) açık
	p.facing = Vector2i(1, 0)
	_run(0.4, Vector2i(1, 1))
	assert_gt(p.pos.y, 1.5, "köşede durmaz, dönmek istenen yöne gider")
	assert_almost_eq(p.pos.x, 11.0, 0.11)


func test_diagonal_continues_straight_when_open() -> void:
	var p: PlayerState = gs.players()[0]
	p.pos = Vector2(3.0, 1.0)
	p.facing = Vector2i(1, 0)
	_run(0.3, Vector2i(1, 1))
	assert_gt(p.pos.x, 3.8)
	assert_almost_eq(p.pos.y, 1.0, 0.001)


func test_diagonal_keeps_going_when_turn_blocked() -> void:
	var p: PlayerState = gs.players()[0]
	p.pos = Vector2(2.0, 1.0)   # (2,2) taş duvar: aşağı kapalı
	p.facing = Vector2i(1, 0)
	_run(0.4, Vector2i(1, 1))
	assert_gt(p.pos.x, 2.8, "dönüş kapalıysa yatayda devam")
	assert_almost_eq(p.pos.y, 1.0, 0.001)


func test_bomb_cell_unchanged_by_slide() -> void:
	var p: PlayerState = gs.players()[0]
	p.pos = Vector2(3.3, 1.0)
	_run(0.05, Vector2i(0, 1))
	assert_eq(p.cell().x, 3)


func test_map_direction_deadzone_and_hysteresis() -> void:
	assert_eq(TouchControls.map_direction(Vector2(0.1, 0.0), "", "")["dir"], "")
	assert_eq(TouchControls.map_direction(Vector2(0.4, 0.0), "", "")["dir"], "right")
	# ölü bölge histerezisi: hareket başladıysa 0.2 sapma yönü korur
	assert_eq(TouchControls.map_direction(Vector2(0.2, 0.0), "right", "")["dir"], "right")
	# eksen histerezisi: x mevcutken y biraz baskın olsa da geçmez, 1.25 kat olunca geçer
	assert_eq(TouchControls.map_direction(Vector2(0.5, 0.55), "right", "")["dir"], "right")
	assert_eq(TouchControls.map_direction(Vector2(0.4, 0.7), "right", "")["dir"], "down")


func test_map_direction_diagonal_gives_aux() -> void:
	var r := TouchControls.map_direction(Vector2(0.6, 0.55), "", "")
	assert_eq(r["dir"], "right")
	assert_eq(r["aux"], "down")
	var s := TouchControls.map_direction(Vector2(0.7, 0.2), "", "")
	assert_eq(s["aux"], "")
	# çapraz kalıcılığı (0.5 oranına kadar)
	assert_eq(TouchControls.map_direction(Vector2(0.7, 0.4), "right", "down")["aux"], "down")


func test_input_router_merges_touch_aux() -> void:
	InputRouter.set_touch_aux(0, Vector2i(0, 1))
	Input.action_press(InputRouter.action_name(0, "right"))
	var c := InputRouter.poll(0)
	Input.action_release(InputRouter.action_name(0, "right"))
	InputRouter.set_touch_aux(0, Vector2i.ZERO)
	assert_eq(c.move, Vector2i(1, 1))
