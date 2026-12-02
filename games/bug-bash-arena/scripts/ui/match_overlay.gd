## Maç içi menüler: duraklatma (Esc / Start), tur sonu özeti, maç sonu ekranı.
## process_mode ALWAYS: oyun duraklatılmışken de gezilebilir. GameState'i yalnızca okur.
class_name MatchOverlay
extends CanvasLayer

const COLOR_NAMES := ["Mavi", "Kırmızı", "Sarı", "Yeşil"]

var _view: Node
var _state: GameState
var _players: Array = []
var _root: Control
var _panel: Control   # şu an açık olan panel (duraklatma / tur sonu / maç sonu)
var _kind := ""
var _match_over := false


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
	get_tree().paused = true
	var col := _make_panel("Duraklatıldı")
	col.add_child(UiKit.button("Devam", resume))
	col.add_child(UiKit.button("Yeniden başlat", restart))
	col.add_child(UiKit.button("Ana menü", to_menu))
	UiKit.focus_first(_panel)


func resume() -> void:
	_close()
	get_tree().paused = false
	InputRouter.clear_latches()


func restart() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()


func to_menu() -> void:
	get_tree().paused = false
	Audio.unbind_state()
	get_tree().change_scene_to_file("res://scenes/menu.tscn")


func _make_panel(title: String) -> VBoxContainer:
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dim)
	_panel = dim
	var col := UiKit.column(dim, 520)
	col.add_child(UiKit.title(title, 48))
	return col


func _close() -> void:
	if _panel:
		_panel.queue_free()
		_panel = null
	_kind = ""


func _score_text() -> String:
	var lines: PackedStringArray = []
	for p: PlayerState in _state.players():
		lines.append("%s   %d / %d" % [player_name(p.id), p.wins, _state.config.wins_to_match])
	return "\n".join(lines)


func _on_round_ended(winner_id: int) -> void:
	if _match_over or _kind == "pause":
		return
	_close()
	_kind = "round"
	var col := _make_panel("Berabere!" if winner_id < 0 else "Turu %s aldı" % COLOR_NAMES[winner_id])
	(_panel as ColorRect).color = Color(0, 0, 0, 0.35)
	col.add_child(UiKit.text(_score_text(), 26))
	var next := UiKit.text("Sonraki tur birazdan…", 20, Color(0.6, 0.65, 0.75))
	next.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(next)


func _on_match_ended(winner_id: int) -> void:
	_match_over = true
	_close()
	_kind = "match"
	var col := _make_panel("%s maçı kazandı!" % COLOR_NAMES[winner_id])
	col.add_child(UiKit.text(_score_text(), 26))
	col.add_child(UiKit.button("Tekrar oyna", restart))
	col.add_child(UiKit.button("Ana menü", to_menu))
	UiKit.focus_first(_panel)
