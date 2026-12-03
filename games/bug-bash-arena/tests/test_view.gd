extends GutTest
## T-36: model entegrasyonu — ölçek, animasyon klipleri, eleme gecikmesi, bomba nabzı, Az efekt

var _view: ArenaView


func before_each() -> void:
	MatchSetup.preset_vs_bots()
	_view = (load("res://scenes/match.tscn") as PackedScene).instantiate() as ArenaView
	add_child(_view)


func after_each() -> void:
	get_tree().paused = false
	Settings.reduced_fx = false
	_view.queue_free()


func test_characters_scaled_and_animated() -> void:
	await wait_physics_frames(2)
	assert_eq(_view._player_nodes.size(), 4)
	for n: Node3D in _view._player_nodes:
		assert_almost_eq(n.scale.x, ArenaView.CHAR_SCALE, 0.001)
	assert_eq(_view._anim_players.size(), 4, "4 karakterin de AnimationPlayer'ı var")
	for ap: AnimationPlayer in _view._anim_players.values():
		for clip in ["idle", "walk", "place", "eliminated", "win"]:
			assert_true(ap.has_animation(clip), clip)


func test_walk_idle_place_and_win_clips() -> void:
	await wait_physics_frames(2)
	_view.state.skip_countdown()
	var ap: AnimationPlayer = _view._anim_players[0]
	await wait_physics_frames(3)
	assert_eq(ap.current_animation, "idle")
	Input.action_press(InputRouter.action_name(0, "down"))
	await wait_physics_frames(10)
	assert_eq(ap.current_animation, "walk", "hareket ederken walk")
	Input.action_release(InputRouter.action_name(0, "down"))
	_view.state.bomb_placed.emit(99, Vector2i(1, 1), 0, 2.5)
	assert_eq(ap.current_animation, "place", "bomba koyunca place")
	_view._on_round_ended(0)
	await wait_physics_frames(30)
	assert_eq(ap.current_animation, "win", "tur kazananı win oynar")


func test_eliminated_node_hidden_only_after_clip() -> void:
	await wait_physics_frames(2)
	_view.state.skip_countdown()
	var p: PlayerState = _view.state.players()[2]
	_view.state._eliminate(p, -1)
	await wait_physics_frames(3)
	assert_true((_view._player_nodes[2] as Node3D).visible, "eleme klibi sürerken görünür")
	await wait_seconds(0.9)
	assert_false((_view._player_nodes[2] as Node3D).visible, "klip bitince gizlenir")


func test_reduced_fx_disables_camera_shake() -> void:
	await wait_physics_frames(2)
	Settings.reduced_fx = true
	_view.state.explosion_started.emit(1, Vector2i(5, 5), [Vector2i(5, 5)])
	await wait_physics_frames(5)
	assert_eq(_view.camera.h_offset, 0.0)
	assert_eq(_view.camera.v_offset, 0.0)
	Settings.reduced_fx = false
	_view.state.explosion_started.emit(2, Vector2i(5, 5), [Vector2i(5, 5)])
	await wait_frames(3)
	assert_ne(_view.camera.h_offset, 0.0, "normalde sarsıntı var")


func test_hud_uses_badges_and_stars() -> void:
	await wait_physics_frames(3)
	var rects := _view.hud.find_children("*", "TextureRect", true, false)
	assert_gt(rects.size(), 4 * 3, "rozet + yıldız + ikonlar")


func _skew(n: Node3D) -> float:
	# Karakterin "yukarı" ekseninin dikeyden sapması (derece)
	return rad_to_deg((n.global_transform.basis.y.normalized()).angle_to(Vector3.UP))


func test_bottom_row_leans_toward_camera_top_row_upright() -> void:
	await wait_physics_frames(3)
	var top: Node3D = _view._player_nodes[0]      # (1,1)
	var bottom: Node3D = _view._player_nodes[1]   # (11,9)
	assert_lt(_skew(top), 3.0, "üst sıra dik")
	assert_gt(_skew(bottom), 10.0, "alt sıra kameraya doğru yatık (tepeden görünüm telafisi)")
	assert_lt(_skew(bottom), ArenaView.TILT_MAX_DEG + 1.0)


func test_new_round_resets_poses_and_faces_camera_in_countdown() -> void:
	await wait_physics_frames(2)
	_view.state.skip_countdown()
	_view.state._eliminate(_view.state.players()[3], -1)
	await wait_seconds(0.9)
	_view.state.start_round()
	await wait_physics_frames(3)
	assert_eq(_view.state.phase(), GameState.Phase.COUNTDOWN)
	for p: PlayerState in _view.state.players():
		var n: Node3D = _view._player_nodes[p.id]
		assert_true(n.visible, "yeni turda herkes görünür")
		assert_eq(_view._anim_players[p.id].current_animation, "idle", "eleme klibi sıfırlandı")
		# yüz +Z (kameraya): yerel +Z ekseninin yatay bileşeni +Z'ye bakar
		var fwd := n.global_transform.basis.z
		assert_gt(fwd.z, 0.9, "geri sayımda +Z'ye bakar")
		assert_almost_eq(n.global_transform.basis.get_scale().x, ArenaView.CHAR_SCALE, 0.001)


func test_touch_layout_moves_all_hud_cards_to_top_and_speed_has_decimal() -> void:
	_view.get_node("Touch")._set_active(true)
	await wait_seconds(5.0)
	var vh: float = _view.get_viewport().get_visible_rect().size.y
	var panels: Array = []
	for d: Dictionary in _view.hud._panels:
		panels.append(d["panel"])
	assert_eq(panels.size(), 4)
	for p: PanelContainer in panels:
		assert_lt(p.get_global_rect().end.y, vh * 0.5, "dokunmatikte kart üstte: %s" % p.get_global_rect())
	var texts: Array = []
	for l: Label in _view.hud.find_children("*", "Label", true, false):
		texts.append(l.text)
	assert_has(texts, "4.0", "hız ondalıklı gösterilir")


func test_touch_controls_hidden_without_touchscreen() -> void:
	var t: TouchControls = _view.get_node("Touch")
	if DisplayServer.is_touchscreen_available():
		pass_test("dokunmatik cihaz")
		return
	assert_false(t._root.visible, "masaüstünde dokunmatik kontroller gizli")
