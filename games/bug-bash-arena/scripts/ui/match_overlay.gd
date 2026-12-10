## Maç içi menüler: duraklatma (Esc / Start), tur sonu özeti, maç sonu şampiyonluk ekranı
## (büyük kazanan portresi, 2D GDG konfetisi, istatistikler: kırılan kutu, eleme, perk).
## process_mode ALWAYS: oyun duraklatılmışken de gezilebilir. GameState'i yalnızca okur.
class_name MatchOverlay
extends CanvasLayer

const COLOR_NAMES := ["Mavi", "Kırmızı", "Sarı", "Yeşil"]

var _view: Node
var _state: GameState
var _players: Array = []
var _root: Control
var _panel: Control
var _kind := ""
var _match_over := false
var _crates_broken := 0
var _eliminations := 0
var _perks_collected := 0


func setup(view: Node, state: GameState, players: Array) -> void:
	_view = view
	_state = state
	_players = players
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = UiKit.theme()
	add_child(_root)
	state.round_started.connect(func(_i: int) -> void:
		if _kind == "round":
			_close())
	state.crate_destroyed.connect(func(_c: Vector2i) -> void: _crates_broken += 1)
	state.player_eliminated.connect(func(_id: int, _c: Vector2i, _by: int) -> void: _eliminations += 1)
	state.powerup_collected.connect(func(_c: Vector2i, _k: String, _pid: int) -> void: _perks_collected += 1)
	state.round_ended.connect(_on_round_ended)
	state.match_ended.connect(_on_match_ended)


func is_paused() -> bool:
	return _kind == "pause"


func panel_kind() -> String:
	return _kind


func player_name(id: int) -> String:
	var who := ""
	if id < _players.size():
		who = " (%s)" % MatchSetup.label(_players[id]).split(" (")[0]
	return COLOR_NAMES[id] + who


func _unhandled_input(event: InputEvent) -> void:
	var pause_key: bool = (event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE) \
		or (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_START)
	if not pause_key:
		return
	if _kind == "pause":
		Audio.ui_back()
		resume()
	elif _kind == "" or _kind == "round":
		if not _match_over:
			Audio.ui_select()
			pause()
	get_viewport().set_input_as_handled()


func pause() -> void:
	_close()
	_kind = "pause"
	if OnlineSession.active:
		var col := _make_panel("Menü", 480)
		col.add_child(UiKit.button("Devam", resume, true))
		if is_instance_valid(OnlineSession.client) and OnlineSession.client.is_host:
			col.add_child(UiKit.button("Yeniden başlat", _online_host_restart))
		if is_instance_valid(OnlineSession.client) and OnlineSession.client.is_ws_open():
			col.add_child(UiKit.button("Bekleme odasına dön", func() -> void:
				OnlineSession.end_match_to_room("")
				get_tree().paused = false
				Audio.unbind_state()
				get_tree().change_scene_to_file("res://scenes/online.tscn")))
		col.add_child(UiKit.button("Ana menü", to_menu))
		UiKit.fade_in(_panel, 10.0, 0.20)
		UiKit.focus_first(_panel)
		return
	get_tree().paused = true
	var col := _make_panel("Duraklatıldı", 480)
	col.add_child(UiKit.button("Devam", resume, true))
	col.add_child(UiKit.button("Yeniden başlat", restart))
	col.add_child(UiKit.button("Ana menü", to_menu))
	UiKit.fade_in(_panel, 10.0, 0.20)
	UiKit.focus_first(_panel)


func _online_host_restart() -> void:
	_close()
	if not is_instance_valid(OnlineSession.client) or not OnlineSession.client.is_host:
		return
	var lobby := OnlineSession.client.current_lobby
	var mesh := OnlineSession.mesh
	var decision: Dictionary = mesh.resolve_start_transport(lobby) if is_instance_valid(mesh) else {"ok": true, "mode": "relay"}
	if not bool(decision.get("ok", false)):
		return
	var mode := str(decision.get("mode", "relay"))
	if mode == "lan" or mode == "p2p":
		OnlineSession.client.send_start_p2p(int(decision["tpf"]), int(decision["d"]), mode)
	else:
		OnlineSession.client.send_start()


func resume() -> void:
	_close()
	get_tree().paused = false
	InputRouter.clear_latches()


func restart() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()


func to_menu() -> void:
	if OnlineSession.active:
		OnlineSession.clear_all()
	get_tree().paused = false
	Audio.unbind_state()
	get_tree().change_scene_to_file("res://scenes/menu.tscn")


func _make_panel(title: String, width := 560, dim_alpha := 0.58) -> VBoxContainer:
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.04, 0.08, dim_alpha)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dim)
	_panel = dim
	var col := UiKit.column(dim, width)
	col.add_child(UiKit.title(title, 40))
	return col


func _close() -> void:
	if _panel:
		_panel.queue_free()
		_panel = null
	_kind = ""


func _add_winner_hero(col: VBoxContainer, winner_id: int) -> void:
	if winner_id < 0 or winner_id >= COLOR_NAMES.size():
		return
	var wrap := CenterContainer.new()
	col.add_child(wrap)
	var ring := PanelContainer.new()
	var wcol: Color = UiKit.GDG_COLORS[winner_id]
	ring.add_theme_stylebox_override("panel", UiKit.box_style(wcol * Color(1, 1, 1, 0.22), wcol, 3, 56, 12, 12, 10))
	wrap.add_child(ring)
	var b := UiKit.badge(winner_id, 88)
	if b:
		ring.add_child(b)
	if not Settings.reduced_fx and ring.is_inside_tree():
		ring.scale = Vector2(0.7, 0.7)
		var tw := ring.create_tween()
		tw.tween_property(ring, "scale", Vector2.ONE, 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _add_scoreboard(col: VBoxContainer) -> void:
	var board := VBoxContainer.new()
	board.add_theme_constant_override("separation", 6)
	col.add_child(board)
	var star_full := UiKit.tex("res://assets/ui/star_filled.png")
	var star_empty := UiKit.tex("res://assets/ui/star_empty.png")
	for p: PlayerState in _state.players():
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var b := UiKit.badge(p.id, 32)
		if b:
			row.add_child(b)
		var nm := UiKit.text(player_name(p.id), 20, UiKit.GDG_COLORS[p.id].lightened(0.22))
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(nm)
		for i in _state.config.wins_to_match:
			var t := star_full if i < p.wins else star_empty
			if t:
				var sr := TextureRect.new()
				sr.texture = t
				sr.custom_minimum_size = Vector2(24, 24)
				sr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				sr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				row.add_child(sr)
		board.add_child(row)


func _add_stats_strip(col: VBoxContainer) -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	col.add_child(h)
	for item in [
		["Kırılan Kutu", str(_crates_broken), Color("#F9AB00")],
		["Eleme", str(_eliminations), Color("#EA4335")],
		["Toplanan Perk", str(_perks_collected), Color("#34A853")],
	]:
		var pill := PanelContainer.new()
		pill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pill.add_theme_stylebox_override("panel",
			UiKit.box_style(UiKit.BG_CARD, item[2] * Color(1, 1, 1, 0.7), 2, 12, 10, 8))
		var pv := VBoxContainer.new()
		pv.add_theme_constant_override("separation", 2)
		var val := UiKit.text(item[1], 24, Color.WHITE)
		val.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var lbl := UiKit.text(item[0], 18, Color(0.74, 0.80, 0.90))
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		pv.add_child(val)
		pv.add_child(lbl)
		pill.add_child(pv)
		h.add_child(pill)


func _spawn_confetti(parent: Control) -> void:
	if Settings.reduced_fx or DisplayServer.get_name() == "headless":
		return
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var vp_size := get_viewport().get_visible_rect().size
	if vp_size.x <= 0.0:
		vp_size = Vector2(1280, 720)
	for i in 36:
		var piece := ColorRect.new()
		piece.size = Vector2(rng.randf_range(8, 14), rng.randf_range(12, 20))
		piece.color = UiKit.GDG_COLORS[i % 4]
		piece.position = Vector2(rng.randf_range(40.0, vp_size.x - 40.0), rng.randf_range(-160.0, -20.0))
		piece.rotation = rng.randf_range(0.0, TAU)
		piece.mouse_filter = Control.MOUSE_FILTER_IGNORE
		parent.add_child(piece)
		var dur := rng.randf_range(1.6, 2.8)
		var tw := piece.create_tween().set_parallel(true)
		tw.tween_property(piece, "position:y", vp_size.y + 40.0, dur).set_trans(Tween.TRANS_SINE)
		tw.tween_property(piece, "position:x", piece.position.x + rng.randf_range(-90.0, 90.0), dur)
		tw.tween_property(piece, "rotation", piece.rotation + rng.randf_range(-6.0, 6.0), dur)
		tw.chain().tween_callback(piece.queue_free)


func _on_round_ended(winner_id: int) -> void:
	if _match_over or _kind == "pause":
		return
	_close()
	_kind = "round"
	var col := _make_panel("Berabere!" if winner_id < 0 else "Turu %s aldı!" % COLOR_NAMES[winner_id], 540, 0.40)
	_add_winner_hero(col, winner_id)
	_add_scoreboard(col)
	var next := UiKit.text("Sonraki tur birazdan…", 19, Color(0.72, 0.78, 0.88))
	next.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(next)
	UiKit.fade_in(_panel, 12.0, 0.25)


func _on_match_ended(winner_id: int) -> void:
	_match_over = true
	_close()
	if OnlineSession.active:
		return
	_kind = "match"
	var col := _make_panel("Şampiyon: %s!" % COLOR_NAMES[winner_id], 600, 0.62)
	_spawn_confetti(_panel)
	_add_winner_hero(col, winner_id)
	_add_scoreboard(col)
	_add_stats_strip(col)
	# Kesin 2 Button (test_match_end_shows_buttons sözleşmesi)
	var btns := HBoxContainer.new()
	btns.add_theme_constant_override("separation", 10)
	col.add_child(btns)
	var again := UiKit.button("Tekrar oyna", restart, true)
	again.custom_minimum_size = Vector2(130, 52)
	again.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var menu_btn := UiKit.button("Ana menü", to_menu)
	menu_btn.custom_minimum_size = Vector2(130, 52)
	menu_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btns.add_child(again)
	btns.add_child(menu_btn)
	UiKit.fade_in(_panel, 14.0, 0.25)
	UiKit.focus_first(_panel)
