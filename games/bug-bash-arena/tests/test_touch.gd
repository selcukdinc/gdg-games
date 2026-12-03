## Dokunmatik kontrol (T-43): joystick → tek eksen, kenar tetikli bomba, çoklu dokunma, solak modu, ayarlar.
extends GutTest

var _t: TouchControls


func before_each() -> void:
	InputRouter.reset_default_assignments()
	InputRouter.clear_latches()
	Settings.touch_size = 1
	Settings.touch_opacity = 0.85
	Settings.touch_left_handed = false
	_t = TouchControls.new()
	add_child_autofree(_t)
	_t._set_active(true)


func after_each() -> void:
	_t._set_dir("")
	Settings.touch_left_handed = false
	Settings.touch_size = 1
	InputRouter.clear_latches()


func _touch(index: int, pressed: bool, pos: Vector2) -> void:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.pressed = pressed
	e.position = pos
	_t._on_touch(e)


func _center(c: Control) -> Vector2:
	return c.position + c.size * 0.5


func _joy_start() -> Vector2:
	return Vector2(200, 400)


func test_joystick_gives_single_axis_command() -> void:
	_touch(0, true, _joy_start())
	_t._drag(_joy_start() + Vector2(60, 0))
	assert_eq(InputRouter.poll(0).move, Vector2i(1, 0))
	# çapraz sürükleme: baskın eksen kazanır, tek eksen kalır
	_t._drag(_joy_start() + Vector2(40, -70))
	assert_eq(InputRouter.poll(0).move, Vector2i(0, -1))
	_t._drag(_joy_start() + Vector2(-70, 40))
	assert_eq(InputRouter.poll(0).move, Vector2i(-1, 0))


func test_joystick_deadzone_and_release() -> void:
	_touch(0, true, _joy_start())
	_t._drag(_joy_start() + Vector2(8, 0))
	assert_eq(InputRouter.poll(0).move, Vector2i.ZERO, "ölü bölgede hareket yok")
	_t._drag(_joy_start() + Vector2(0, 60))
	assert_eq(InputRouter.poll(0).move, Vector2i(0, 1))
	_touch(0, false, _joy_start())
	assert_eq(InputRouter.poll(0).move, Vector2i.ZERO, "bırakınca durur")


func test_bomb_is_edge_triggered() -> void:
	var pos := _center(_t._bomb)
	_touch(3, true, pos)
	assert_true(InputRouter.poll(0).place_bomb, "basınca bir kez bomba")
	assert_false(InputRouter.poll(0).place_bomb, "basılı tutmak tekrar tetiklemez")
	_touch(3, false, pos)
	_touch(3, true, pos)
	assert_true(InputRouter.poll(0).place_bomb, "yeniden basış yeniden tetikler")
	_touch(3, false, pos)


func test_action_button_edge() -> void:
	_touch(2, true, _center(_t._action))
	var c := InputRouter.poll(0)
	assert_true(c.action)
	assert_false(c.place_bomb)
	assert_false(InputRouter.poll(0).action)


func test_multitouch_joystick_and_bomb_together() -> void:
	_touch(0, true, _joy_start())
	_t._drag(_joy_start() + Vector2(0, -60))
	_touch(1, true, _center(_t._bomb))
	var c := InputRouter.poll(0)
	assert_eq(c.move, Vector2i(0, -1), "çubuk basılıyken bomba da çalışır")
	assert_true(c.place_bomb)
	_touch(1, false, _center(_t._bomb))
	assert_eq(InputRouter.poll(0).move, Vector2i(0, -1), "bomba parmağı kalkınca yön sürer")


func test_pause_button_does_not_move_or_bomb() -> void:
	_touch(0, true, _center(_t._pause))
	var c := InputRouter.poll(0)
	assert_eq(c.move, Vector2i.ZERO)
	assert_false(c.place_bomb)


func test_left_handed_swaps_sides() -> void:
	var vp: Vector2 = _t._vp()
	assert_lt(_center(_t._joy).x, vp.x * 0.5, "sağ elde çubuk solda")
	assert_gt(_center(_t._bomb).x, vp.x * 0.5)
	Settings.touch_left_handed = true
	Settings.touch_changed.emit()
	assert_gt(_center(_t._joy).x, vp.x * 0.5, "solak: çubuk sağda")
	assert_lt(_center(_t._bomb).x, vp.x * 0.5)
	# sol yarıya dokunmak artık çubuğu açmaz; sağ yarı açar
	_touch(0, true, Vector2(100, 300))
	assert_eq(_t._joy_touch, -1)
	_touch(1, true, Vector2(vp.x - 200, 300))
	assert_eq(_t._joy_touch, 1)


func test_size_and_opacity_settings_apply() -> void:
	var m: float = _t._bomb.size.x
	Settings.touch_size = 2
	Settings.touch_opacity = 0.5
	Settings.touch_changed.emit()
	assert_gt(_t._bomb.size.x, m)
	assert_almost_eq(_t._bomb.modulate.a, 0.5, 0.001)
	Settings.touch_size = 0
	Settings.touch_changed.emit()
	assert_lt(_t._bomb.size.x, m)


func test_online_local_arrows_also_drive_the_slot() -> void:
	InputRouter.setup_online_local(0)
	var evs := InputMap.action_get_events("p0_up")
	var codes: Array = []
	for e in evs:
		if e is InputEventKey:
			codes.append(e.physical_keycode)
	assert_has(codes, KEY_W)
	assert_has(codes, KEY_UP, "oklar da aynı yerel oyuncuyu sürer")
	InputRouter.reset_default_assignments()
	codes.clear()
	for e in InputMap.action_get_events("p0_up"):
		if e is InputEventKey:
			codes.append(e.physical_keycode)
	assert_does_not_have(codes, KEY_UP)


func test_touch_label_and_local_default() -> void:
	MatchSetup.touch_seen = true
	MatchSetup.preset_local()
	assert_eq(MatchSetup.label(MatchSetup.slots[0]), "Dokunmatik")
	assert_eq(MatchSetup.active().size(), 4, "1 insan + 3 bot")
	MatchSetup.touch_seen = false


# ---------------------------------------------------------------- tablet 2 oyuncu (T-43b)

func _split_pair() -> Array:
	var a := TouchControls.new()
	var b := TouchControls.new()
	add_child_autofree(a)
	add_child_autofree(b)
	a.configure_split(TouchControls.Zone.LEFT, 0, true)
	b.configure_split(TouchControls.Zone.RIGHT, 1, false)
	return [a, b]


func _ev(index: int, pressed: bool, pos: Vector2) -> InputEventScreenTouch:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.pressed = pressed
	e.position = pos
	return e


func test_split_layout_halves_and_mirroring() -> void:
	var pair := _split_pair()
	var a: TouchControls = pair[0]
	var b: TouchControls = pair[1]
	var half: float = a._vp().x * 0.5
	assert_lt(a._joy.position.x + a._joy.size.x * 0.5, half, "P1 çubuğu sol yarıda")
	assert_gt(b._joy.position.x + b._joy.size.x * 0.5, half, "P2 çubuğu sağ yarıda (dış kenar)")
	assert_lt(a._bomb.position.x + a._bomb.size.x, half + 1.0, "P1 bomba kendi yarısında")
	assert_gt(b._bomb.position.x, half - 1.0, "P2 bomba kendi yarısında")
	assert_false(b._pause.visible, "Duraklat yalnız P1 kontrolünde")


func test_split_touches_do_not_cross_between_controls() -> void:
	var pair := _split_pair()
	var a: TouchControls = pair[0]
	var b: TouchControls = pair[1]
	var half: float = a._vp().x * 0.5
	# P1 sol yarıda çubuk (indeks 0), P2 sağ yarıda çubuk (indeks 1) — aynı anda
	var p1 := Vector2(150, 400)
	var p2 := Vector2(half * 2.0 - 150, 400)
	a._input(_ev(0, true, p1))
	b._input(_ev(0, true, p1))   # aynı olay iki kontrole de gider; yalnız sahibi alır
	a._input(_ev(1, true, p2))
	b._input(_ev(1, true, p2))
	assert_eq(a._joy_touch, 0)
	assert_eq(b._joy_touch, 1)
	a._drag(p1 + Vector2(60, 0))
	b._drag(p2 + Vector2(0, -60))
	assert_eq(InputRouter.poll(0).move, Vector2i(1, 0))
	assert_eq(InputRouter.poll(1).move, Vector2i(0, -1))
	# P2 parmağı kalkınca P1 etkilenmez
	a._input(_ev(1, false, p2))
	b._input(_ev(1, false, p2))
	assert_eq(InputRouter.poll(1).move, Vector2i.ZERO)
	assert_eq(InputRouter.poll(0).move, Vector2i(1, 0))
	a._set_dir("")
	b._set_dir("")


func test_split_bombs_are_per_slot() -> void:
	var pair := _split_pair()
	var a: TouchControls = pair[0]
	var b: TouchControls = pair[1]
	var bpos: Vector2 = b._bomb.position + b._bomb.size * 0.5
	a._input(_ev(5, true, bpos))
	b._input(_ev(5, true, bpos))
	assert_true(InputRouter.poll(1).place_bomb, "P2 bombası P2'ye")
	assert_false(InputRouter.poll(0).place_bomb)


func test_split_keyboard_does_not_hide() -> void:
	var pair := _split_pair()
	var k := InputEventKey.new()
	k.pressed = true
	k.keycode = KEY_A
	(pair[0] as TouchControls)._input(k)
	assert_true((pair[0] as TouchControls)._root.visible)


func test_touch2_lobby_option_and_binding() -> void:
	MatchSetup.force_tablet = 1
	MatchSetup.slots = [MatchSetup.slot(MatchSetup.Kind.KEYBOARD1), MatchSetup.slot(MatchSetup.Kind.TOUCH2), MatchSetup.slot(MatchSetup.Kind.OFF), MatchSetup.slot(MatchSetup.Kind.OFF)]
	assert_true(MatchSetup.has_touch2())
	assert_eq(MatchSetup.label(MatchSetup.slots[1]), "Dokunmatik 2")
	var map := MatchSetup.bind_inputs()
	assert_eq(map[0], 0)
	assert_eq(map[1], 1)
	MatchSetup.force_tablet = 0
	assert_false(MatchSetup.tablet_mode())
	MatchSetup.force_tablet = -1
	MatchSetup.preset_vs_bots()
	InputRouter.reset_default_assignments()


func test_render_scale_index_and_mobile_defaults() -> void:
	var old: float = Settings.render_scale
	Settings.render_scale = 0.85
	assert_eq(Settings.render_scale_index(), 2)
	Settings.render_scale = 0.75
	assert_eq(Settings.render_scale_index(), 3)
	Settings.render_scale = 1.0
	assert_eq(Settings.render_scale_index(), 1)
	Settings.render_scale = 0.0
	assert_eq(Settings.render_scale_index(), 0)
	Settings.render_scale = old


func test_split_controls_tinted_with_player_colors_single_not() -> void:
	var pair := _split_pair()
	var a: TouchControls = pair[0]
	var b: TouchControls = pair[1]
	assert_ne(a._joy.self_modulate, Color.WHITE, "iki oyuncuda tonlu")
	assert_ne(a._bomb.self_modulate, b._bomb.self_modulate, "renkler farklı")
	assert_eq(_t._joy.self_modulate, Color.WHITE, "tek oyuncuda değişiklik yok")
	assert_eq(_t._bomb.self_modulate, Color.WHITE)
