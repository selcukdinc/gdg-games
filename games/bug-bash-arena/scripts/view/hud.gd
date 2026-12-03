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
	root.theme = UiKit.theme()
	add_child(root)
	_time = _label(30)
	_time.theme_type_variation = &"RetroLabel"   # yalnızca rakamlar: Press Start 2P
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
		var panel := PanelContainer.new()
		panel.theme = UiKit.theme()
		panel.set_anchors_preset(corners[p.id][0])
		panel.position += corners[p.id][1]
		if p.id == 1 or p.id == 2:
			panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		if p.id == 1 or p.id == 3:
			panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 2)
		panel.add_child(box)
		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 6)
		box.add_child(top)
		var badge := UiKit.badge(p.id, 34)
		if badge:
			top.add_child(badge)
		var name_l := _label(20, Assets.PLAYER_COLORS.get(ArenaView.PLAYER_MODELS[p.id], Color.WHITE))
		name_l.text = PLAYER_NAMES[p.id]
		top.add_child(name_l)
		var stars := HBoxContainer.new()
		stars.add_theme_constant_override("separation", 2)
		top.add_child(stars)
		var stats := HBoxContainer.new()
		stats.add_theme_constant_override("separation", 4)
		box.add_child(stats)
		root.add_child(panel)
		_panels.append({"stars": stars, "stats": stats, "name": name_l, "sig": "", "panel": panel, "id": p.id})


## Dokunmatik modda alt köşedeki kartlar (P2, P4) joystick/bomba düğmesiyle çakışmasın diye üst şeride taşınır.
func set_touch_layout(on: bool) -> void:
	_touch_layout = on
	_apply_touch_layout()


var _touch_layout := false
var _touch_saved := {}   # id -> [anchors preset uygulanmadan önceki konum]


## P4 → P1'in sağına, P2 → P3'ün soluna (aynı satır). Kart genişlikleri istatistikle değiştiği için her karede uygulanır.
func _apply_touch_layout() -> void:
	var by_id := {}
	for d: Dictionary in _panels:
		by_id[d["id"]] = d["panel"]
	for pair in [[3, 0, false], [1, 2, true]]:
		if not by_id.has(pair[0]) or not by_id.has(pair[1]):
			continue
		var panel: PanelContainer = by_id[pair[0]]
		var ref: PanelContainer = by_id[pair[1]]
		if _touch_layout:
			if not _touch_saved.has(pair[0]):
				_touch_saved[pair[0]] = [panel.anchor_left, panel.anchor_top, panel.anchor_right, panel.anchor_bottom, panel.position]
			panel.anchor_left = ref.anchor_left
			panel.anchor_right = ref.anchor_right
			panel.anchor_top = ref.anchor_top
			panel.anchor_bottom = ref.anchor_bottom
			var x: float = ref.position.x + ref.size.x + 8 if not pair[2] else ref.position.x - panel.size.x - 8
			panel.position = Vector2(x, ref.position.y)
		elif _touch_saved.has(pair[0]):
			var sv: Array = _touch_saved[pair[0]]
			panel.anchor_left = sv[0]; panel.anchor_top = sv[1]; panel.anchor_right = sv[2]; panel.anchor_bottom = sv[3]
			panel.position = sv[4]
			_touch_saved.erase(pair[0])


## İkon + sayı grubu (ikon yoksa kısaltma yazısı)
func _stat(parent: Control, kind: String, text: String) -> void:
	var ic := UiKit.icon(kind, 26)
	if ic:
		parent.add_child(ic)
		var l := _label(18)
		l.text = text
		parent.add_child(l)
	else:
		var l := _label(18)
		l.text = "%s %s" % [kind.substr(0, 2).to_upper(), text]
		parent.add_child(l)


func _refresh_panel(p: PlayerState) -> void:
	var d: Dictionary = _panels[p.id]
	var sig := "%d|%d|%d|%d|%s|%s|%s" % [p.wins, p.stats["range"], p.stats["max_bombs"], roundi(float(p.stats["speed"]) * 10.0),
		p.alive, p.effects.has("push") or p.effects.has("firewall"), _effect_sig(p)]
	if sig == d["sig"]:
		return
	d["sig"] = sig
	for c in (d["stars"] as Control).get_children():
		c.queue_free()
	for c in (d["stats"] as Control).get_children():
		c.queue_free()
	var star_full := UiKit.tex("res://assets/ui/star_filled.png")
	var star_empty := UiKit.tex("res://assets/ui/star_empty.png")
	for i in _state.config.wins_to_match:
		var t := star_full if i < p.wins else star_empty
		if t:
			var r := TextureRect.new()
			r.texture = t
			r.custom_minimum_size = Vector2(26, 26)
			r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			d["stars"].add_child(r)
		else:
			var l := _label(18)
			l.text = "*" if i < p.wins else "-"
			d["stars"].add_child(l)
	(d["name"] as Label).text = PLAYER_NAMES[p.id] + ("" if p.alive else " X")
	_stat(d["stats"], "range", str(p.stats["range"]))
	_stat(d["stats"], "batch", str(p.stats["max_bombs"]))
	_stat(d["stats"], "cache", "%.1f" % float(p.stats["speed"]))
	for k in ["push", "firewall"]:
		if p.effects.has(k):
			_stat(d["stats"], k, "")
	for k in ["deploy", "hotfix"]:
		if p.effects.has(k):
			_stat(d["stats"], k, str(ceili(float(p.effects[k]))))


func _effect_sig(p: PlayerState) -> String:
	var out := ""
	for k in ["push", "firewall"]:
		out += "1" if p.effects.has(k) else "0"
	for k in ["deploy", "hotfix"]:
		out += "|%d" % (ceili(float(p.effects[k])) if p.effects.has(k) else 0)
	return out


func _process(_delta: float) -> void:
	if _state == null:
		return
	var t := int(ceil(_state.time_left() - 1e-4))
	_time.text = "%d:%02d" % [t / 60, t % 60]
	_time.add_theme_color_override("font_color", Color(1, 0.35, 0.3) if _state.is_sudden_death() else Color.WHITE)
	for p: PlayerState in _state.players():
		_refresh_panel(p)
	if _touch_layout:
		_apply_touch_layout()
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
	_sub.text = ""
