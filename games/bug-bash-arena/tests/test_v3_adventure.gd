extends GutTest


func _cfg(seed_val := 4242, mods := {}) -> MatchConfig:
	var c := MatchConfig.new()
	c.player_count = 4
	c.seed = seed_val
	c.modifiers = MatchSetup.default_modifiers()
	for k in mods.keys():
		c.modifiers[k] = mods[k]
	return c


func test_normal_layouts_and_guaranteed_spawn_lane_crates() -> void:
	for lay in ["classic", "plaza", "labyrinth", "islands", "random"]:
		var gs := GameState.new(_cfg(777, {"adventure": false, "layout": lay}))
		gs.start_round()
		assert_eq(gs.grid_w, GameState.W, "Normal width 13 for " + lay)
		assert_eq(gs.grid_h, GameState.H, "Normal height 11 for " + lay)
		var top_crates := 0
		for x in range(3, GameState.W / 2 + 1):
			if gs.tile_at(Vector2i(x, 1)) == GameState.Tile.CRATE:
				top_crates += 1
		assert_gt(top_crates, 0, "Spawn corridor must have >=1 crate in " + lay)


func test_adventure_dungeons_deterministic_and_wide() -> void:
	for lay in ["dungeon_corridors", "dungeon_rooms", "dungeon_caverns"]:
		var gs1 := GameState.new(_cfg(1337, {"adventure": true, "layout": lay}))
		var gs2 := GameState.new(_cfg(1337, {"adventure": true, "layout": lay}))
		gs1.start_round()
		gs2.start_round()
		assert_eq(gs1.grid_w, GameState.ADV_W, "Adventure width 21 for " + lay)
		assert_eq(gs1.grid_h, GameState.ADV_H, "Adventure height 17 for " + lay)
		assert_eq(LockstepEngine.compute_state_hash(gs1), LockstepEngine.compute_state_hash(gs2), "Deterministic hash for " + lay)


func test_adventure_events_terminals_mech_rogues_and_master_toggle() -> void:
	# Master toggle OFF disables all events
	var gs_off := GameState.new(_cfg(999, {"adventure": true, "layout": "dungeon_rooms", "adv_events": false}))
	gs_off.start_round()
	gs_off.skip_countdown()
	assert_eq(gs_off.adv_terminal_cells().size(), 0, "No terminals when adv_events=false")
	for _i in 900:
		gs_off.step(GameState.TICK, [])
	assert_eq(gs_off.adv_mech_cell(), Vector2i(-1, -1), "No mech when adv_events=false")
	assert_eq(gs_off.adv_rogues().size(), 0, "No rogue bugs when adv_events=false")

	# Master toggle ON spawns terminals, mech at ~12s, rogue bugs at ~7s
	var gs := GameState.new(_cfg(999, {"adventure": true, "layout": "dungeon_rooms", "adv_events": true}))
	gs.start_round()
	gs.skip_countdown()
	assert_gt(gs.adv_terminal_cells().size(), 0, "Terminals spawned at round start")
	for _i in 800:   # 13.3 sn
		gs.step(GameState.TICK, [])
	assert_ne(gs.adv_mech_cell(), Vector2i(-1, -1), "Arena Kralı Mech spawned at center")
	assert_gt(gs.adv_rogues().size(), 0, "Rogue Bug spawned in corridor")

	# Player mounts Mech -> gains radar + can launch bomb with action
	var p0: PlayerState = gs.players()[0]
	p0.pos = Vector2(gs.adv_mech_cell())
	gs.step(GameState.TICK, [])
	assert_eq(gs.adv_mech_rider(), 0, "Player 0 mounted Arena Kralı Mech")
	assert_true(gs.player_has_radar(0), "Mech rider has radar vision")
	var cmd := PlayerCommand.new()
	cmd.action = true
	gs.step(GameState.TICK, [cmd])
	assert_gt(gs.bombs().size(), 0, "Mech rider launched a bomb via action")
