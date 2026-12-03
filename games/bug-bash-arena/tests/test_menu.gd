extends GutTest
## T-25: slot yapılandırması, menü gezintisi, maç kurulumu (1P+3 bot, 2P+2 bot, 4 slot klavye+gamepad), duraklatma, ses bağları.

var _nodes: Array = []


func after_each() -> void:
	get_tree().paused = false
	for n in _nodes:
		if is_instance_valid(n):
			n.queue_free()
	_nodes.clear()
	for slot in 4:
		for what in ["up", "down", "left", "right", "bomb", "action"]:
			Input.action_release(InputRouter.action_name(slot, what))


func _add(n: Node) -> Node:
	add_child(n)
	_nodes.append(n)
	return n


func _match() -> ArenaView:
	var scene := load("res://scenes/match.tscn") as PackedScene
	return _add(scene.instantiate()) as ArenaView


# ---- MatchSetup

func test_preset_vs_bots_is_one_human_three_bots() -> void:
	MatchSetup.preset_vs_bots()
	var a := MatchSetup.active()
	assert_eq(a.size(), 4)
	assert_eq(a[0]["kind"], MatchSetup.Kind.KEYBOARD1)
	for i in [1, 2, 3]:
		assert_eq(a[i]["kind"], MatchSetup.Kind.BOT)


func test_local_preset_two_players_valid_and_needs_two() -> void:
	MatchSetup.preset_local()
	assert_true(MatchSetup.valid())
	MatchSetup.slots[1] = MatchSetup.slot(MatchSetup.Kind.OFF)
	assert_false(MatchSetup.valid(), "tek oyuncuyla başlanamaz")
	MatchSetup.slots[2] = MatchSetup.slot(MatchSetup.Kind.PAD, 1, -1)
	assert_false(MatchSetup.valid(), "katılmamış gamepad sayılmaz")
	MatchSetup.slots[2]["device"] = 0
	assert_true(MatchSetup.valid())


func test_active_players_are_compacted() -> void:
	MatchSetup.slots = [MatchSetup.slot(MatchSetup.Kind.OFF), MatchSetup.slot(MatchSetup.Kind.KEYBOARD2),
		MatchSetup.slot(MatchSetup.Kind.OFF), MatchSetup.slot(MatchSetup.Kind.BOT, 2)]
	var a := MatchSetup.active()
	assert_eq(a.size(), 2)
	assert_eq(a[0]["kind"], MatchSetup.Kind.KEYBOARD2)
	assert_eq(MatchSetup.bind_inputs(), {0: 1})


# ---- Maç kurulumu

func test_match_one_human_three_bots_runs() -> void:
	MatchSetup.preset_vs_bots()
	var v := _match()
	await wait_physics_frames(2)
	assert_eq(v.state.players().size(), 4)
	assert_eq(v.human_slots, {0: 0})
	assert_eq(v.bots.keys(), [1, 2, 3])
	v.state.skip_countdown()
	await wait_physics_frames(240)
	var moved := false
	for p: PlayerState in v.state.players():
		if p.id > 0 and p.pos != Vector2(GameState.SPAWN_CELLS[p.id]):
			moved = true
	assert_true(moved, "botlar hareket etmeli")


func test_match_two_humans_two_bots() -> void:
	MatchSetup.slots = [MatchSetup.slot(MatchSetup.Kind.KEYBOARD1), MatchSetup.slot(MatchSetup.Kind.KEYBOARD2),
		MatchSetup.slot(MatchSetup.Kind.BOT, 0), MatchSetup.slot(MatchSetup.Kind.BOT, 2)]
	var v := _match()
	await wait_physics_frames(2)
	assert_eq(v.human_slots, {0: 0, 1: 1})
	assert_eq(v.bots.size(), 2)
	assert_eq((v.bots[3] as BotBrain).level, BotBrain.Level.HARD)


func test_four_slots_two_keyboards_two_gamepads() -> void:
	MatchSetup.slots = [MatchSetup.slot(MatchSetup.Kind.KEYBOARD1), MatchSetup.slot(MatchSetup.Kind.KEYBOARD2),
		MatchSetup.slot(MatchSetup.Kind.PAD, 1, 7), MatchSetup.slot(MatchSetup.Kind.PAD, 1, 9)]
	var v := _match()
	await wait_physics_frames(2)
	assert_eq(v.human_slots, {0: 0, 1: 1, 2: 2, 3: 3})
	assert_eq(InputRouter.pad_for_slot[2], 7)
	assert_eq(InputRouter.pad_for_slot[3], 9)
	# Gamepad'in InputMap olayı o cihaza bağlı mı (A = bomba)
	for slot in [2, 3]:
		var ok := false
		for ev in InputMap.action_get_events(InputRouter.action_name(slot, "bomb")):
			if ev is InputEventJoypadButton and ev.device == InputRouter.pad_for_slot[slot]:
				ok = true
		assert_true(ok, "slot %d A düğmesi cihaza bağlı" % slot)
	# Her insan kendi tuşuyla kendi oyuncusunu sürer (klavye 2 → oyuncu 1)
	v.state.skip_countdown()
	var before: Vector2 = v.state.players()[1].pos
	Input.action_press(InputRouter.action_name(1, "down"))
	await wait_physics_frames(20)
	Input.action_release(InputRouter.action_name(1, "down"))
	assert_gt(v.state.players()[1].pos.y, before.y + 0.1, "klavye 2 oyuncu 1'i hareket ettirir")
	# Gamepad slotu (3) oyuncu 3'ü sürer: sol çubuk yukarı
	var before3: Vector2 = v.state.players()[3].pos
	Input.action_press(InputRouter.action_name(3, "up"))
	await wait_physics_frames(20)
	Input.action_release(InputRouter.action_name(3, "up"))
	assert_lt(v.state.players()[3].pos.y, before3.y - 0.1, "gamepad slotu oyuncu 3'ü hareket ettirir")


# ---- Duraklatma ve ekranlar

func test_pause_resume_restart_menu_flow() -> void:
	MatchSetup.preset_vs_bots()
	var v := _match()
	await wait_physics_frames(2)
	v.overlay.pause()
	assert_true(get_tree().paused)
	assert_eq(v.overlay.panel_kind(), "pause")
	var t: float = v.state.time_left()
	await wait_physics_frames(30)
	assert_eq(v.state.time_left(), t, "duraklatılmış oyun ilerlemez")
	v.overlay.resume()
	assert_false(get_tree().paused)
	assert_eq(v.overlay.panel_kind(), "")


func test_match_end_shows_buttons() -> void:
	MatchSetup.preset_local()
	var v := _match()
	await wait_physics_frames(2)
	v.state.match_ended.emit(0)
	await wait_physics_frames(2)
	assert_eq(v.overlay.panel_kind(), "match")
	var buttons := v.overlay.find_children("*", "Button", true, false)
	assert_eq(buttons.size(), 2, "Tekrar oyna + Ana menü")


# ---- Menü

func _menu() -> Control:
	var m := (load("res://scenes/menu.tscn") as PackedScene).instantiate() as Control
	_add(m)
	return m


func test_menu_screens_and_back() -> void:
	var m := _menu()
	await wait_physics_frames(2)
	assert_eq(m.current_screen(), "main")
	m._mode_screen()
	assert_eq(m.current_screen(), "mode")
	m._slots_screen()
	assert_eq(m.current_screen(), "slots")
	for s in ["_settings_screen", "_controls_screen", "_about_screen"]:
		m.call(s)
		await wait_physics_frames(1)
		assert_true(m._back.is_valid(), "geri hedefi var")


func test_slot_screen_gamepad_join_and_start_enabled() -> void:
	MatchSetup.preset_local()
	MatchSetup.slots[1] = MatchSetup.slot(MatchSetup.Kind.OFF)
	var m := _menu()
	await wait_physics_frames(2)
	m._slots_screen()
	await wait_physics_frames(2)
	assert_true(m._start_btn.disabled, "yalnız 1 oyuncu: Başla kapalı")
	# 2. slot: Gamepad seç (bekliyor), A ile katıl
	m._slot_rows[1].index = 3
	m._on_slot_changed(3, 1)
	assert_true(m._start_btn.disabled, "katılmamış gamepad sayılmaz")
	assert_true(m.join_pad(5))
	assert_false(m.join_pad(5), "aynı cihaz ikinci kez katılamaz")
	assert_eq(MatchSetup.slots[1]["device"], 5)
	assert_false(m._start_btn.disabled)


func test_keyboard_is_exclusive_between_slots() -> void:
	MatchSetup.preset_local()
	var m := _menu()
	await wait_physics_frames(2)
	m._slots_screen()
	await wait_physics_frames(2)
	m._on_slot_changed(1, 2)   # slot 3'e Klavye 1 ver
	assert_eq(MatchSetup.slots[2]["kind"], MatchSetup.Kind.KEYBOARD1)
	assert_eq(MatchSetup.slots[0]["kind"], MatchSetup.Kind.OFF, "klavye 1 tek slotta")


func test_settings_change_saved_values() -> void:
	var m := _menu()
	await wait_physics_frames(2)
	var old_music := Settings.music_volume
	var old_fx := Settings.reduced_fx
	m._settings_screen()
	await wait_physics_frames(2)
	var rows := m.find_children("*", "HSlider", true, false)
	assert_eq(rows.size(), 3)
	(rows[0] as HSlider).value = 0.3
	assert_almost_eq(Settings.music_volume, 0.3, 0.001)
	var check := m.find_children("*", "CheckButton", true, false)[0] as CheckButton
	check.button_pressed = true
	assert_true(Settings.reduced_fx)
	Settings.music_volume = old_music
	Settings.reduced_fx = old_fx
	Settings.save_settings()


# ---- Ses

func test_audio_music_follows_match_signals() -> void:
	var cfg := MatchConfig.new()
	var g := GameState.new(cfg)
	Audio.bind_state(g)
	g.start_round()
	assert_eq(Audio.current_music(), "mus_match")
	g.sudden_death_started.emit()
	assert_eq(Audio.current_music(), "mus_sudden_death")
	Audio.unbind_state()
	Audio.music("mus_menu")
	assert_eq(Audio.current_music(), "mus_menu")


func test_touch2_slot_tag_updates_from_bot() -> void:
	MatchSetup.force_tablet = 1
	MatchSetup.preset_vs_bots()
	MatchSetup.slots[1] = MatchSetup.slot(MatchSetup.Kind.BOT, 2)
	var m := _menu()
	await wait_physics_frames(2)
	m._slots_screen()
	await wait_physics_frames(2)
	assert_eq((m._slot_tags[1] as Label).text, "Bot · Zor")
	m._on_slot_changed(7, 1)
	assert_eq((m._slot_tags[1] as Label).text, "Dokunmatik 2", "alt yazı Bot · Zor'da kalmaz")
	MatchSetup.force_tablet = -1
	MatchSetup.preset_vs_bots()
