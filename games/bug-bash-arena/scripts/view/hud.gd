## Oyun içi HUD: sadeleştirilmiş GDG oyuncu kartları (portre + yıldız + 3 stat ikon),
## elenme grileşme + çarpı animasyonu, güçlendirme ikon patlaması, sudden death kırmızı kenar nabzı
## ve büyük animasyonlu "3-2-1-BAŞLA" geri sayımı. GameState'i yalnızca okur.
class_name Hud
extends CanvasLayer

const PLAYER_NAMES := ["P1", "P2", "P3", "P4"]

var _state: GameState
var _root: Control
var _time: Label
var _time_pill: PanelContainer
var _center: Label
var _sub: Label
var _sd_edges: Array[ColorRect] = []
var _panels: Array = []
var _center_hide_at := 0.0
var _pulse_t := 0.0
var _touch_layout := false
var _touch_saved := {}
## v1.2: bu cihazda oynayan insan oyuncular (perk bildirimi yalnız onlara). Boşsa bildirim yok.
var local_ids: Array = []
var _tips_box: VBoxContainer
const TIP_SECONDS := 4.5
const TIP_MAX := 3


func setup(state: GameState) -> void:
	_state = state
	state.countdown_tick.connect(_on_countdown)
	state.round_started.connect(_on_round_started)
	state.round_ended.connect(_on_round_ended)
	state.match_ended.connect(_on_match_ended)
	state.powerup_collected.connect(_on_powerup_collected)
	state.sudden_death_started.connect(func() -> void: _flash("SUDDEN DEATH!", 1.5, Color("#FF5252")))
	_build()


func _label(size: int, color := Color.WHITE) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", maxi(18, size))
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", 5)
	return l


func _build() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = UiKit.theme()
	add_child(_root)

	# Sudden death ekran kenarı kırmızı nabız şeritleri (başlangıçta gizli)
	var edge_defs := [
		[Control.PRESET_TOP_WIDE, Vector2(0, 10)],
		[Control.PRESET_BOTTOM_WIDE, Vector2(0, 10)],
		[Control.PRESET_LEFT_WIDE, Vector2(10, 0)],
		[Control.PRESET_RIGHT_WIDE, Vector2(10, 0)],
	]
	for ed in edge_defs:
		var r := ColorRect.new()
		r.set_anchors_preset(ed[0])
		r.custom_minimum_size = ed[1]
		if ed[0] == Control.PRESET_TOP_WIDE:
			r.offset_bottom = 10
		elif ed[0] == Control.PRESET_BOTTOM_WIDE:
			r.offset_top = -10
		elif ed[0] == Control.PRESET_LEFT_WIDE:
			r.offset_right = 10
		else:
			r.offset_left = -10
		r.color = Color(0.95, 0.20, 0.18, 0.0)
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_root.add_child(r)
		_sd_edges.append(r)

	# Üst orta süre hapı
	_time_pill = PanelContainer.new()
	_time_pill.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_time_pill.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_time_pill.position.y = 10
	_time_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_time_pill.add_theme_stylebox_override("panel",
		UiKit.box_style(Color(0.07, 0.09, 0.15, 0.86), Color(1, 1, 1, 0.16), 2, 14, 20, 6, 8))
	_root.add_child(_time_pill)

	_time = _label(28)
	_time.theme_type_variation = &"RetroLabel"
	_time.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_time_pill.add_child(_time)

	# Büyük animasyonlu geri sayım & tur bildirimi
	_center = _label(104, Color("#FFD54F"))
	_center.set_anchors_preset(Control.PRESET_CENTER)
	_center.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_center.grow_vertical = Control.GROW_DIRECTION_BOTH
	_center.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_center.add_theme_constant_override("outline_size", 10)
	_root.add_child(_center)

	_sub = _label(26, Color(0.92, 0.96, 1.0))
	_sub.set_anchors_preset(Control.PRESET_CENTER)
	_sub.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_sub.grow_vertical = Control.GROW_DIRECTION_BOTH
	_sub.position.y = 92
	_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_root.add_child(_sub)

	# Perk bildirimi: sağ kenar, üst kartların altında (dokunmatik düğmeler altta kalır)
	_tips_box = VBoxContainer.new()
	_tips_box.name = "PerkTips"
	_tips_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tips_box.anchor_left = 1.0
	_tips_box.anchor_right = 1.0
	_tips_box.anchor_top = 0.22
	_tips_box.anchor_bottom = 0.22
	_tips_box.offset_left = -360
	_tips_box.offset_right = -14
	_tips_box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_tips_box.add_theme_constant_override("separation", 8)
	if UiKit.is_touch_layout(self):
		# Dokunmatikte sağ üstte duraklat düğmesi (y 150–210) var: kartlar onun altından başlar
		_tips_box.anchor_top = 0.0
		_tips_box.anchor_bottom = 0.0
		_tips_box.offset_top = 226.0
		_tips_box.offset_bottom = 226.0
	_root.add_child(_tips_box)

	# 4 köşe oyuncu kartları: P1 sol üst, P2 sağ alt, P3 sağ üst, P4 sol alt
	var corners := [
		[Control.PRESET_TOP_LEFT, Vector2(14, 10)],
		[Control.PRESET_BOTTOM_RIGHT, Vector2(-14, -14)],
		[Control.PRESET_TOP_RIGHT, Vector2(-14, 10)],
		[Control.PRESET_BOTTOM_LEFT, Vector2(14, -14)],
	]
	for p: PlayerState in _state.players():
		var col_accent: Color = Assets.PLAYER_COLORS.get(ArenaView.PLAYER_MODELS[p.id], Color.WHITE)
		var panel := PanelContainer.new()
		panel.theme = UiKit.theme()
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.set_anchors_preset(corners[p.id][0])
		panel.position += corners[p.id][1]
		if p.id == 1 or p.id == 2:
			panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		if p.id == 1 or p.id == 3:
			panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
		panel.add_theme_stylebox_override("panel",
			UiKit.box_style(Color(0.08, 0.10, 0.16, 0.86), col_accent * Color(1, 1, 1, 0.85), 2, 12, 10, 8, 6))

		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 4)
		panel.add_child(box)

		# Üst satır: portre (+ elenme çarpı katmanı) + yıldızlar
		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 8)
		box.add_child(top)

		var portrait_wrap := Control.new()
		portrait_wrap.custom_minimum_size = Vector2(38, 38)
		top.add_child(portrait_wrap)

		var badge := UiKit.badge(p.id, 38)
		if badge:
			badge.set_anchors_preset(Control.PRESET_FULL_RECT)
			portrait_wrap.add_child(badge)

		var elim_x := Label.new()
		elim_x.text = "✕"
		elim_x.set_anchors_preset(Control.PRESET_FULL_RECT)
		elim_x.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		elim_x.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		elim_x.add_theme_font_size_override("font_size", 32)
		elim_x.add_theme_color_override("font_color", Color("#FF5252"))
		elim_x.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.95))
		elim_x.add_theme_constant_override("outline_size", 6)
		elim_x.visible = false
		portrait_wrap.add_child(elim_x)

		var stars := HBoxContainer.new()
		stars.add_theme_constant_override("separation", 3)
		stars.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		top.add_child(stars)

		# Alt satır: 3 stat ikon (range, batch, cache) + aktif efekt ikonları
		var stats := HBoxContainer.new()
		stats.add_theme_constant_override("separation", 6)
		box.add_child(stats)

		_root.add_child(panel)
		_panels.append({
			"stars": stars, "stats": stats, "elim_x": elim_x, "was_alive": true,
			"sig": "", "panel": panel, "id": p.id
		})


## Dokunmatik modda alt köşedeki kartlar (P2, P4) joystick/bomba düğmesiyle çakışmasın diye üst şeride taşınır.
func set_touch_layout(on: bool) -> void:
	_touch_layout = on
	_apply_touch_layout()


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
			# Değer değişmediyse atama yapma: her kare anchor/position yazmak kapsayıcıyı her karede yeniden yerleştiriyordu (T-61)
			if panel.anchor_left != ref.anchor_left or panel.anchor_right != ref.anchor_right \
					or panel.anchor_top != ref.anchor_top or panel.anchor_bottom != ref.anchor_bottom:
				panel.anchor_left = ref.anchor_left
				panel.anchor_right = ref.anchor_right
				panel.anchor_top = ref.anchor_top
				panel.anchor_bottom = ref.anchor_bottom
			var x: float = ref.position.x + ref.size.x + 8 if not pair[2] else ref.position.x - panel.size.x - 8
			var want := Vector2(x, ref.position.y)
			if panel.position != want:
				panel.position = want
		elif _touch_saved.has(pair[0]):
			var sv: Array = _touch_saved[pair[0]]
			panel.anchor_left = sv[0]; panel.anchor_top = sv[1]; panel.anchor_right = sv[2]; panel.anchor_bottom = sv[3]
			panel.position = sv[4]
			_touch_saved.erase(pair[0])


func _stat(parent: Control, kind: String, text: String) -> void:
	var ic := UiKit.icon(kind, 24)
	if ic:
		parent.add_child(ic)
		if text != "":
			var l := _label(18)
			l.text = text
			parent.add_child(l)
	else:
		var l := _label(18)
		l.text = "%s %s" % [kind.substr(0, 2).to_upper(), text]
		parent.add_child(l)


func _refresh_panel(p: PlayerState) -> void:
	var d: Dictionary = _panels[p.id]
	var sig := "%d|%d|%d|%d|%s|%s" % [p.wins, p.stats["range"], p.stats["max_bombs"], roundi(float(p.stats["speed"]) * 10.0),
		p.alive, _effect_sig(p)]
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
			r.custom_minimum_size = Vector2(24, 24)
			r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			d["stars"].add_child(r)
		else:
			var l := _label(18)
			l.text = "*" if i < p.wins else "-"
			d["stars"].add_child(l)

	# Elenme grileşme + çarpı animasyonu
	var panel: PanelContainer = d["panel"]
	var elim_x: Label = d["elim_x"]
	if not p.alive and d["was_alive"]:
		d["was_alive"] = false
		elim_x.visible = true
		panel.modulate = Color(0.58, 0.60, 0.68, 0.56)
		if not Settings.reduced_fx and panel.is_inside_tree():
			elim_x.pivot_offset = Vector2(19, 19)
			elim_x.scale = Vector2(2.0, 2.0)
			var tw := elim_x.create_tween()
			tw.tween_property(elim_x, "scale", Vector2.ONE, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	elif p.alive and not d["was_alive"]:
		d["was_alive"] = true
		elim_x.visible = false
		panel.modulate = Color.WHITE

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


## Kendi aldığın perkin ne işe yaradığı (Ayarlar > Görüntü > Güçlendirme açıklamaları ile kapatılır).
func show_perk_tip(kind: String, player_id: int) -> PanelContainer:
	if _tips_box == null or not Settings.perk_tips or not local_ids.has(player_id):
		return null
	var info := PerkInfo.get_info(kind)
	if str(info.get("short", "")).is_empty():
		return null
	var bad := bool(info["bad"])
	var accent: Color = Color("#FF5252") if bad else Assets.PLAYER_COLORS.get(ArenaView.PLAYER_MODELS[player_id], Color.WHITE)
	var card := PanelContainer.new()
	card.name = "Tip_" + kind
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_theme_stylebox_override("panel", UiKit.box_style(Color(0.07, 0.09, 0.15, 0.90), accent, 2, 12, 12, 8, 6))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(row)
	var ic := UiKit.icon(kind, 40)
	if ic:
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(ic)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(v)
	var title := _label(19, accent.lightened(0.25))
	title.text = ("P%d · " % (player_id + 1) if local_ids.size() > 1 else "") + str(info["name"])
	v.add_child(title)
	var body := Label.new()
	body.text = str(info["short"])
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.custom_minimum_size = Vector2(250, 0)
	body.add_theme_font_size_override("font_size", 17)
	body.add_theme_color_override("font_color", Color(0.92, 0.95, 1.0))
	v.add_child(body)
	_tips_box.add_child(card)
	while _tips_box.get_child_count() > TIP_MAX:
		var old := _tips_box.get_child(0)
		_tips_box.remove_child(old)
		old.queue_free()
	if card.is_inside_tree():
		var tw := card.create_tween()
		if not Settings.reduced_fx:
			card.modulate.a = 0.0
			tw.tween_property(card, "modulate:a", 1.0, 0.15)
		tw.tween_interval(TIP_SECONDS)
		tw.tween_property(card, "modulate:a", 0.0, 0.4)
		tw.tween_callback(card.queue_free)
	return card


func _on_powerup_collected(_cell: Vector2i, kind: String, player_id: int) -> void:
	show_perk_tip(kind, player_id)
	if player_id < 0 or player_id >= _panels.size() or _root == null:
		return
	var ic := UiKit.icon(kind, 38)
	if ic == null:
		return
	var panel: PanelContainer = _panels[player_id]["panel"]
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ic.position = panel.global_position + Vector2(panel.size.x * 0.5 - 19.0, -6.0)
	ic.pivot_offset = Vector2(19, 19)
	_root.add_child(ic)
	if Settings.reduced_fx:
		var tw_r := ic.create_tween()
		tw_r.tween_property(ic, "modulate:a", 0.0, 0.45)
		tw_r.tween_callback(ic.queue_free)
		return
	ic.scale = Vector2(0.4, 0.4)
	var tw := ic.create_tween().set_parallel(true)
	tw.tween_property(ic, "scale", Vector2(1.35, 1.35), 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(ic, "position:y", ic.position.y - 34.0, 0.60).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(ic, "modulate:a", 0.0, 0.35).set_delay(0.28)
	tw.chain().tween_callback(ic.queue_free)


var _last_time_sec := -1
var _last_sd := false
var _last_edge_a := -1.0


func _process(delta: float) -> void:
	if _state == null:
		return
	_pulse_t += delta
	var t := int(ceil(_state.time_left() - 1e-4))
	if t != _last_time_sec:   # metin/tema her karede yazılırsa Label yeniden boyutlanır (T-61)
		_last_time_sec = t
		_time.text = "%d:%02d" % [t / 60, t % 60]
	var sd := _state.is_sudden_death()
	if sd != _last_sd:
		_last_sd = sd
		_time.add_theme_color_override("font_color", Color("#FF5252") if sd else Color.WHITE)

	# Sudden death kenar kırmızı nabzı
	var edge_a := 0.0
	if sd:
		edge_a = 0.42 if Settings.reduced_fx else (0.28 + 0.36 * (0.5 + 0.5 * sin(_pulse_t * 6.5)))
	if not is_equal_approx(edge_a, _last_edge_a):
		_last_edge_a = edge_a
		for r in _sd_edges:
			r.color.a = edge_a

	for p: PlayerState in _state.players():
		_refresh_panel(p)
	if _touch_layout:
		_apply_touch_layout()
	if _center_hide_at > 0.0 and Time.get_ticks_msec() / 1000.0 >= _center_hide_at:
		_center.text = ""
		_center_hide_at = 0.0


func _pop_center() -> void:
	if Settings.reduced_fx or not _center.is_inside_tree():
		return
	_center.pivot_offset = _center.size * 0.5
	_center.scale = Vector2(1.55, 1.55)
	var tw := _center.create_tween()
	tw.tween_property(_center, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _flash(text: String, seconds: float, color := Color("#FFD54F")) -> void:
	_center.text = text
	_center.add_theme_color_override("font_color", color)
	_center_hide_at = Time.get_ticks_msec() / 1000.0 + seconds
	_pop_center()


func _on_round_started(round_index: int) -> void:
	_sub.text = "Tur %d" % round_index


func _on_countdown(seconds_left: int) -> void:
	if seconds_left > 0:
		_center.text = str(seconds_left)
		_center.add_theme_color_override("font_color", Color("#FFD54F"))
		_center_hide_at = 0.0
		_pop_center()
	else:
		_flash("BAŞLA!", 0.85, Color("#63D47F"))
		_sub.text = ""


func _on_round_ended(winner_id: int) -> void:
	_center.text = "Berabere!" if winner_id < 0 else "%s turu aldı!" % PLAYER_NAMES[winner_id]
	_center.add_theme_color_override("font_color", Color.WHITE)
	_center_hide_at = 0.0
	_pop_center()


func _on_match_ended(winner_id: int) -> void:
	_center.text = ""
	_sub.text = ""
