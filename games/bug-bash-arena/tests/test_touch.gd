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
