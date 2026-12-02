## Basit greybox HUD: süre, oyuncu durumları + tur galibiyetleri, geri sayım ve tur/maç mesajları.
## State'i yalnızca okur. Neon'un UI teması (T-23) gelince görünüm değişir, veri bağlama aynı kalır.
class_name Hud
extends CanvasLayer

const PLAYER_NAMES := ["P1", "P2", "P3", "P4"]

var _state: GameState
var _time: Label
var _center: Label
var _sub: Label
var _panels: Array = []
var _center_hide_at := 0.0


func setup(state: GameState) -> void:
	_state = state
	state.countdown_tick.connect(_on_countdown)
	state.round_started.connect(_on_round_started)
	state.round_ended.connect(_on_round_ended)
	state.match_ended.connect(_on_match_ended)
	state.sudden_death_started.connect(func() -> void: _flash("SUDDEN DEATH!", 1.5))
	_build()


func _label(size: int, color := Color.WHITE) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", 6)
	return l


func _build() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_time = _label(36)
	_time.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_time.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_time.position.y = 8
	root.add_child(_time)
	_center = _label(96, Color(1, 0.92, 0.4))
	_center.set_anchors_preset(Control.PRESET_CENTER)
	_center.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_center.grow_vertical = Control.GROW_DIRECTION_BOTH
	_center.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(_center)
	_sub = _label(28)
	_sub.set_anchors_preset(Control.PRESET_CENTER)
	_sub.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_sub.grow_vertical = Control.GROW_DIRECTION_BOTH
	_sub.position.y = 90
	_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(_sub)
	# Köşeler: P1 sol üst, P2 sağ alt, P3 sağ üst, P4 sol alt
	var corners := [
		[Control.PRESET_TOP_LEFT, Vector2(16, 8)], [Control.PRESET_BOTTOM_RIGHT, Vector2(-16, -64)],
		[Control.PRESET_TOP_RIGHT, Vector2(-16, 8)], [Control.PRESET_BOTTOM_LEFT, Vector2(16, -64)],
	]
	for p: PlayerState in _state.players():
		var l := _label(22, Assets.PLAYER_COLORS.get(ArenaView.PLAYER_MODELS[p.id], Color.WHITE))
		l.set_anchors_preset(corners[p.id][0])
		l.position += corners[p.id][1]
		if p.id == 1 or p.id == 2:
			l.grow_horizontal = Control.GROW_DIRECTION_BEGIN
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		if p.id == 1 or p.id == 3:
			l.grow_vertical = Control.GROW_DIRECTION_BEGIN
		root.add_child(l)
		_panels.append(l)


func _process(_delta: float) -> void:
	if _state == null:
		return
	var t := int(ceil(_state.time_left() - 1e-4))
	_time.text = "%d:%02d" % [t / 60, t % 60]
	_time.add_theme_color_override("font_color", Color(1, 0.35, 0.3) if _state.is_sudden_death() else Color.WHITE)
	for p: PlayerState in _state.players():
		var stars := ""
		for i in _state.config.wins_to_match:
			stars += "[#]" if i < p.wins else "[ ]"
		var fx := ""
		for k in ["push", "firewall"]:
			if p.effects.has(k):
				fx += " " + k.to_upper().substr(0, 2)
		for k in ["deploy", "hotfix"]:
			if p.effects.has(k):
				fx += " %s %d" % [k.substr(0, 3).to_upper(), ceili(float(p.effects[k]))]
		_panels[p.id].text = "%s %s%s\nR%d B%d S%.1f%s" % [
			PLAYER_NAMES[p.id], stars, "" if p.alive else "  X",
			p.stats["range"], p.stats["max_bombs"], float(p.stats["speed"]), fx]
	if _center_hide_at > 0.0 and Time.get_ticks_msec() / 1000.0 >= _center_hide_at:
		_center.text = ""
		_center_hide_at = 0.0


func _flash(text: String, seconds: float) -> void:
	_center.text = text
	_center_hide_at = Time.get_ticks_msec() / 1000.0 + seconds


func _on_round_started(round_index: int) -> void:
	_sub.text = "Tur %d" % round_index


func _on_countdown(seconds_left: int) -> void:
	if seconds_left > 0:
		_center.text = str(seconds_left)
		_center_hide_at = 0.0
	else:
		_flash("BAŞLA!", 0.8)
		_sub.text = ""


func _on_round_ended(winner_id: int) -> void:
	_center.text = "Berabere!" if winner_id < 0 else "%s turu aldı!" % PLAYER_NAMES[winner_id]
	_center_hide_at = 0.0


func _on_match_ended(winner_id: int) -> void:
	_center.text = "%s MAÇI KAZANDI!" % PLAYER_NAMES[winner_id]
	_sub.text = "Yeni maç için R veya Enter"
