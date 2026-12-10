## Çevrimiçi bekleme odası UI (UiKit + tema). Sözleşme: docs/NETWORK.md §4, §6, §7.
## Oyuncular, renkli ping (≤80 yeşil ≤160 sarı üstü kırmızı), hazır, ev sahibi başlat/at, davet linki kopyala, emoji.
## 1280×720 masaüstü ve 390×844 dikey mobil ekranlara sığacak şekilde ortalanmış duyarlı düzen.
class_name OnlineRoom
extends Control

signal left_room(notice: String)

const SLOT_COLORS := [Color("#4285F4"), Color("#EA4335"), Color("#FBBC04"), Color("#34A853")]
const MAX_PANEL_WIDTH := 740.0
const ROW_HEIGHT := 44.0

var _client: NetClient
var _lobby: Dictionary = {}
var _ready_on := false
var _panel: PanelContainer
var _col: VBoxContainer
var _title_lbl: Label
var _meta_lbl: Label
var _conn_lbl: Label        # v1.2: bağlantı türü (LAN / P2P / Cloudflare) herkese açıkça
var _conn_next_ms := 0
var _conn_sig := ""
var _transport_toggle_btn: Button
var _transport_box: TransportPriorityBox
var _transport_open := false
var _mods_toggle_btn: Button
var _mods_panel: VBoxContainer
var _mods_open := false
var _mod_checks: Dictionary = {}
var _arena_btns: Dictionary = {}
var _syncing_mods_ui := false
var _status_lbl: Label
var _players_box: VBoxContainer
var _emoji_grid: GridContainer
var _actions_box: GridContainer
var _ready_btn: Button
var _start_btn: Button
var _copy_btn: Button
var _avatar_btn: Button
var _leave_btn: Button
var _slot_emoji_labels: Dictionary = {}   # slot -> {label: Label, hide_at: float}
var _compact := false
var _touch := false         # T-69: dokunmatik düzen (≥ 48 dp hedefler)
var _split := false         # dokunmatik yatay: sol oyuncular, sağ emoji + eylemler
var _cols: HBoxContainer
var _right: VBoxContainer
var _emoji_center: CenterContainer
var _bottom_row: HBoxContainer
var _scroll: ScrollContainer
var _known_slots: Array = []
var _was_reconnecting := false


func setup(client: NetClient, initial_lobby: Dictionary, notice := "") -> void:
	_client = client
	_lobby = initial_lobby
	theme = UiKit.theme()
	_touch = UiKit.is_touch_layout(self)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_build()
	if not notice.is_empty():
		_status_lbl.text = notice
	_known_slots = _extract_slots(_lobby)
	_net_sfx("join")
	_refresh()
	if get_viewport() != null:
		get_viewport().size_changed.connect(_on_viewport_resized)
	_client.lobby_updated.connect(_on_lobby_updated)
	_client.emoji_received.connect(_on_emoji_received)
	_client.avatar_received.connect(_on_avatar_received)
	_client.match_started.connect(_on_match_started)
	_client.ws_connected.connect(_on_reconnected)
	_client.ws_reconnecting.connect(_on_reconnecting)
	_client.ws_disconnected.connect(_on_disconnected)
	_client.server_error.connect(_on_server_error)
	_client.match_ended_net.connect(_on_net_ended)


func _vp_size() -> Vector2:
	var vp := get_viewport_rect().size
	return vp if vp.x > 0.0 and vp.y > 0.0 else Vector2(1280.0, 720.0)


func _make_label(txt: String, size: int, color := Color(0.9, 0.92, 0.98), wrap := false) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wrap else TextServer.AUTOWRAP_OFF
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return l


func _build() -> void:
	_scroll = ScrollContainer.new()
	_scroll.name = "RoomScroll"
	_scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	add_child(_scroll)

	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.add_child(center)

	var margin := MarginContainer.new()
	var m := 8 if _touch else 12
	margin.add_theme_constant_override("margin_left", m)
	margin.add_theme_constant_override("margin_right", m)
	margin.add_theme_constant_override("margin_top", m)
	margin.add_theme_constant_override("margin_bottom", 16 if _touch else 12)
	center.add_child(margin)

	_panel = PanelContainer.new()
	_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if _touch:
		_panel.add_theme_stylebox_override("panel", UiKit.box_style(UiKit.BG_PANEL, Color(1, 1, 1, 0.14), 1, 14, 12, 10, 10))
	margin.add_child(_panel)

	_cols = HBoxContainer.new()
	_cols.add_theme_constant_override("separation", 12 if _touch else 18)
	_panel.add_child(_cols)
	_col = VBoxContainer.new()
	_col.add_theme_constant_override("separation", 6 if _touch else 8)
	_cols.add_child(_col)
	_right = VBoxContainer.new()
	_right.add_theme_constant_override("separation", 6 if _touch else 10)
	_right.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_right.visible = false
	_cols.add_child(_right)

	_title_lbl = UiKit.title("Bekleme Odası", 34)
	_title_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
	_title_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_col.add_child(_title_lbl)

	_meta_lbl = _make_label("", 16, Color(0.65, 0.72, 0.84), true)
	_meta_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_col.add_child(_meta_lbl)

	_conn_lbl = _make_label("", 16, Color(0.75, 0.82, 0.95), true)
	_conn_lbl.name = "ConnLabel"
	_conn_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_col.add_child(_conn_lbl)

	_transport_toggle_btn = UiKit.button("Bağlantı Önceliği", _toggle_transport_editor)
	_transport_toggle_btn.name = "TransportToggleBtn"
	_transport_toggle_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_transport_toggle_btn.visible = false
	_col.add_child(_transport_toggle_btn)

	_transport_box = TransportPriorityBox.new()
	_transport_box.name = "RoomTransportPriorityBox"
	_transport_box.setup(P2PMesh.lobby_transport_order(_lobby), _touch, _compact)
	_transport_box.visible = false
	_transport_box.order_changed.connect(_on_transport_order_changed)
	_col.add_child(_transport_box)

	# v2.0 Ev sahibi için canlı Harita & Oyun Modları düzenleyici
	_mods_toggle_btn = UiKit.button("Harita & Modları Düzenle [v]", func() -> void:
		_mods_open = not _mods_open
		_refresh())
	_mods_toggle_btn.visible = false
	_mods_toggle_btn.custom_minimum_size = Vector2(0, 48 if _touch else 38)
	_col.add_child(_mods_toggle_btn)

	_mods_panel = VBoxContainer.new()
	_mods_panel.visible = false
	_mods_panel.add_theme_constant_override("separation", 6)
	_col.add_child(_mods_panel)

	var arena_row := HBoxContainer.new()
	arena_row.add_theme_constant_override("separation", 6)
	_mods_panel.add_child(arena_row)
	for local_a: String in MatchSetup.ARENAS.keys():
		var net_a := NetProtocol.local_arena_to_net(local_a)
		var ab := UiKit.small_button(str(MatchSetup.ARENAS[local_a]), func() -> void:
			_client.send_settings({"arena": net_a}), 70, 48 if _touch else 34)
		ab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		arena_row.add_child(ab)
		_arena_btns[net_a] = ab

	var mgrid := GridContainer.new()
	mgrid.columns = 2
	mgrid.add_theme_constant_override("h_separation", 8)
	mgrid.add_theme_constant_override("v_separation", 4)
	_mods_panel.add_child(mgrid)
	var send_all_mods := func() -> void:
		if _syncing_mods_ui:
			return
		var cur_m: Dictionary = _lobby.get("modifiers", MatchSetup.default_modifiers())
		var patch_mods := MatchSetup.default_modifiers()
		for k in patch_mods.keys():
			if cur_m.has(k):
				patch_mods[k] = cur_m[k]
		for mk: String in MatchSetup.MODIFIER_ORDER:
			if _mod_checks.has(mk):
				patch_mods[mk] = (_mod_checks[mk] as CheckButton).button_pressed
		if _mod_checks.has("adventure"):
			patch_mods["adventure"] = (_mod_checks["adventure"] as CheckButton).button_pressed
		if _mod_checks.has("adv_events"):
			patch_mods["adv_events"] = (_mod_checks["adv_events"] as CheckButton).button_pressed
		for ek: String in MatchSetup.ADV_EVENT_ORDER:
			if _mod_checks.has(ek):
				patch_mods[ek] = (_mod_checks[ek] as CheckButton).button_pressed
		_client.send_settings({"modifiers": patch_mods})

	var adv_chk := CheckButton.new()
	adv_chk.text = "Macera Modu (Zindan)"
	adv_chk.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	adv_chk.add_theme_font_size_override("font_size", 14)
	adv_chk.toggled.connect(func(on: bool) -> void:
		if _syncing_mods_ui:
			return
		if on and _mod_checks.has("blackout"):
			_syncing_mods_ui = true
			(_mod_checks["blackout"] as CheckButton).button_pressed = true
			_syncing_mods_ui = false
		send_all_mods.call())
	mgrid.add_child(adv_chk)
	_mod_checks["adventure"] = adv_chk

	var adv_ev_chk := CheckButton.new()
	adv_ev_chk.text = "Macera Olayları"
	adv_ev_chk.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	adv_ev_chk.add_theme_font_size_override("font_size", 14)
	adv_ev_chk.toggled.connect(func(_on: bool) -> void: send_all_mods.call())
	mgrid.add_child(adv_ev_chk)
	_mod_checks["adv_events"] = adv_ev_chk

	for mod_key: String in MatchSetup.MODIFIER_ORDER:
		var meta: Dictionary = MatchSetup.MODIFIER_META[mod_key]
		var chk := CheckButton.new()
		chk.text = str(meta["name"])
		chk.tooltip_text = str(meta["short"])
		chk.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		chk.add_theme_font_size_override("font_size", 14)
		chk.toggled.connect(func(_on: bool) -> void: send_all_mods.call())
		mgrid.add_child(chk)
		_mod_checks[mod_key] = chk
	for ek: String in MatchSetup.ADV_EVENT_ORDER:
		var emeta: Dictionary = MatchSetup.ADV_EVENT_META[ek]
		var echk := CheckButton.new()
		echk.text = str(emeta["name"])
		echk.tooltip_text = str(emeta["short"])
		echk.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		echk.add_theme_font_size_override("font_size", 13)
		echk.toggled.connect(func(_on: bool) -> void: send_all_mods.call())
		mgrid.add_child(echk)
		_mod_checks[ek] = echk

	_players_box = VBoxContainer.new()
	_players_box.add_theme_constant_override("separation", 6)
	_col.add_child(_players_box)

	# Bekleme odasında hızlı emoji şeridi (6 adet)
	var emoji_center := CenterContainer.new()
	_emoji_center = emoji_center
	_col.add_child(emoji_center)
	_emoji_grid = GridContainer.new()
	_emoji_grid.columns = 6
	_emoji_grid.add_theme_constant_override("h_separation", 6)
	_emoji_grid.add_theme_constant_override("v_separation", 6)
	emoji_center.add_child(_emoji_grid)
	for i in mini(6, NetProtocol.EMOJIS.size()):
		var e: Dictionary = NetProtocol.EMOJIS[i]
		var k := str(e["k"])
		var eb := Button.new()
		eb.custom_minimum_size = Vector2(56, 56 if _touch else 38)
		var tex := UiKit.tex("res://assets/ui/emoji/%s.png" % k)
		if tex:
			eb.icon = tex
			eb.expand_icon = true
			eb.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
			eb.tooltip_text = str(e["label"])
		else:
			eb.text = str(e["label"])
			eb.add_theme_font_size_override("font_size", 13)
		eb.focus_entered.connect(Audio.ui_move)
		eb.pressed.connect(func() -> void: _client.send_emoji(k))
		_emoji_grid.add_child(eb)

	_status_lbl = _make_label("", 16, Color(1.0, 0.72, 0.45), true)
	_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_lbl.custom_minimum_size = Vector2(0, 20)
	_col.add_child(_status_lbl)

	_actions_box = GridContainer.new()
	_actions_box.columns = 3
	_actions_box.add_theme_constant_override("h_separation", 8)
	_actions_box.add_theme_constant_override("v_separation", 8)
	_actions_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_col.add_child(_actions_box)

	_ready_btn = UiKit.button("Hazır", _toggle_ready)
	_ready_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ready_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_actions_box.add_child(_ready_btn)

	_copy_btn = UiKit.button("Davet Linki", _copy_invite)
	_copy_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_copy_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_actions_box.add_child(_copy_btn)

	_start_btn = UiKit.button("Maçı Başlat", _start_match, true)
	_start_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_start_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_actions_box.add_child(_start_btn)

	_bottom_row = HBoxContainer.new()
	_bottom_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_bottom_row.add_theme_constant_override("separation", 8 if _touch else 10)
	_col.add_child(_bottom_row)

	_avatar_btn = UiKit.button("Fotoğraf", _pick_room_avatar)
	_avatar_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_bottom_row.add_child(_avatar_btn)

	_leave_btn = UiKit.button("Odadan Ayrıl", _leave)
	_leave_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_leave_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_bottom_row.add_child(_leave_btn)

	_apply_responsive()


func _apply_responsive() -> void:
	if _col == null:
		return
	var vp := _vp_size()
	_compact = vp.x < 600.0
	_split = _touch and vp.x >= 680.0 and vp.y < 600.0
	var panel_margin := 40.0 if _touch else (48.0 if _compact else 72.0)
	if _panel != null and (_touch or _compact):
		_panel.add_theme_stylebox_override("panel", UiKit.box_style(UiKit.BG_PANEL, Color(1, 1, 1, 0.14), 1, 14, 12, 10, 10))
	var inner_w := clampf(vp.x - panel_margin, 260.0, MAX_PANEL_WIDTH - 48.0)
	if _touch:
		inner_w = clampf(vp.x - panel_margin, 260.0, (vp.x * 0.54 - 24.0) if _split else 820.0)
	_col.custom_minimum_size = Vector2(inner_w, 0)
	_place_parts()
	_title_lbl.add_theme_font_size_override("font_size", 24 if _compact else 34)
	_meta_lbl.add_theme_font_size_override("font_size", 13 if _compact else 16)
	_emoji_grid.columns = 3 if _compact else 6
	for eb in _emoji_grid.get_children():
		if eb is Button:
			(eb as Button).custom_minimum_size = Vector2(88 if _compact else 56, 36 if _compact else 38)
	_actions_box.columns = 1 if (_compact or _split) else 3
	var btn_h := 40.0 if _compact else 44.0
	var btn_font := 17 if _compact else 19
	if _touch:
		btn_h = 48.0 if _split else 52.0
		btn_font = 17 if (_split or _compact) else 19
		_emoji_grid.columns = 6 if (not _compact and not _split) else (3 if _split else 6)
		var side := 48.0 if _split else (48.0 if _compact else 52.0)
		for eb in _emoji_grid.get_children():
			if eb is Button:
				(eb as Button).custom_minimum_size = Vector2(side, side)
		_title_lbl.add_theme_font_size_override("font_size", 22 if (_compact or _split) else 28)
		_meta_lbl.add_theme_font_size_override("font_size", 14 if (_compact or _split) else 16)
		_conn_lbl.add_theme_font_size_override("font_size", 14 if (_compact or _split) else 16)
		_status_lbl.add_theme_font_size_override("font_size", 15 if (_compact or _split) else 17)
		_status_lbl.custom_minimum_size = Vector2(0, 20)
		_actions_box.columns = 1 if _compact else (1 if _split else 3)
	for b: Button in [_ready_btn, _copy_btn, _start_btn]:
		b.custom_minimum_size = Vector2(0, btn_h)
		b.add_theme_font_size_override("font_size", btn_font)
		b.clip_text = true
		if _touch:
			b.add_theme_stylebox_override("normal", UiKit.box_style(
				UiKit.ACCENT if b == _start_btn else Color(0.15, 0.18, 0.26, 0.96),
				Color(0.55, 0.78, 1.0, 0.85) if b == _start_btn else Color(0.32, 0.38, 0.52, 0.75),
				2, 14, 12, 8))
	_avatar_btn.custom_minimum_size = Vector2(minf(110.0, inner_w * 0.40), btn_h if _touch else (40.0 if _compact else 42.0))
	_avatar_btn.add_theme_font_size_override("font_size", btn_font)
	_avatar_btn.clip_text = true
	_leave_btn.custom_minimum_size = Vector2(minf(180.0 if (_touch or _compact) else 240.0, inner_w * (0.52 if (_touch or _compact) else 1.0)), btn_h if _touch else (40.0 if _compact else 42.0))
	_leave_btn.add_theme_font_size_override("font_size", btn_font)
	_leave_btn.clip_text = true
	_leave_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL if _touch else Control.SIZE_SHRINK_CENTER
	_avatar_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL if _touch else Control.SIZE_SHRINK_CENTER
	if _touch:
		for b: Button in [_avatar_btn, _leave_btn]:
			b.add_theme_stylebox_override("normal", UiKit.box_style(Color(0.15, 0.18, 0.26, 0.96), Color(0.32, 0.38, 0.52, 0.75), 2, 14, 10, 8))
	_copy_btn.text = "Davet Linkini Paylaş" if _touch else "Davet Linki"
	if _transport_toggle_btn != null:
		_transport_toggle_btn.custom_minimum_size = Vector2(0, 48.0 if _touch else (32.0 if _compact else 34.0))
		_transport_toggle_btn.add_theme_font_size_override("font_size", 15 if _touch else (13 if _compact else 14))
		if _touch:
			_transport_toggle_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_transport_toggle_btn.add_theme_stylebox_override("normal", UiKit.box_style(Color(0.14, 0.17, 0.25, 0.96), Color(0.32, 0.38, 0.52, 0.75), 2, 12, 10, 6))
	if _transport_box != null:
		_transport_box.set_layout_mode(_touch, _compact)


## Yatay dokunmatikte emoji/durum/eylemleri sağ sütuna, aksi halde tek sütuna yerleştirir.
func _place_parts() -> void:
	var target: Control = _right if _split else _col
	_right.visible = _split
	# panel kenarı (~40) + sütun arası (12) + sol sütun (%54) ekrana sığsın
	_right.custom_minimum_size = Vector2(maxf(200.0, _vp_size().x * 0.42 - 36.0) if _split else 0.0, 0)
	for n: Control in [_emoji_center, _status_lbl, _actions_box, _bottom_row]:
		if n != null and n.get_parent() != target:
			n.get_parent().remove_child(n)
			target.add_child(n)


func _on_viewport_resized() -> void:
	_apply_responsive()
	_refresh()


func _refresh() -> void:
	if _lobby.is_empty():
		return
	_apply_responsive()
	_title_lbl.text = str(_lobby.get("name", "Bekleme Odası"))
	var arena_local := NetProtocol.net_arena_to_local(str(_lobby.get("arena", "hackathon")))
	var arena_label := str(MatchSetup.ARENAS.get(arena_local, arena_local))
	var vis_txt := "Özel" if str(_lobby.get("visibility", "public")) == "private" else "Herkese açık"
	if bool(_lobby.get("lan_only", false)):
		vis_txt += " · Yalnız LAN"
	var bot_txt := "Bot: Açık" if bool(_lobby.get("fill_bots", true)) else "Bot: Kapalı"
	var order := P2PMesh.lobby_transport_order(_lobby)
	var mods_dict: Dictionary = _lobby.get("modifiers", {}) if _lobby.get("modifiers", {}) is Dictionary else {}
	var mods_txt := MatchSetup.format_active_modifiers(mods_dict)
	_meta_lbl.text = "%s · %s · %s · %d kişi · %s · %s" % [
		arena_label,
		mods_txt,
		vis_txt,
		int(_lobby.get("max_players", 4)),
		bot_txt,
		NetProtocol.format_transport_order(order),
	]
	if _transport_toggle_btn != null:
		_transport_toggle_btn.visible = _client.is_host
		_transport_toggle_btn.text = ("Bağlantı Önceliğini Gizle [^]" if _transport_open else "Bağlantı Önceliğini Düzenle [v]")
	if _transport_box != null:
		_transport_box.visible = _client.is_host and _transport_open
		if _transport_box.get_order() != order:
			_transport_box.set_order(order, false)
	if _mods_toggle_btn != null:
		_mods_toggle_btn.visible = _client.is_host
		_mods_toggle_btn.text = ("Harita & Modları Gizle [^]" if _mods_open else "Harita & Modları Düzenle [v]")
	if _mods_panel != null:
		_mods_panel.visible = _client.is_host and _mods_open
		_syncing_mods_ui = true
		var adv_now := bool(mods_dict.get("adventure", false))
		if _mod_checks.has("adventure"):
			(_mod_checks["adventure"] as CheckButton).button_pressed = adv_now
		if _mod_checks.has("adv_events"):
			var ev_btn := _mod_checks["adv_events"] as CheckButton
			ev_btn.button_pressed = bool(mods_dict.get("adv_events", true))
			ev_btn.visible = adv_now
		for mk: String in MatchSetup.MODIFIER_ORDER:
			if _mod_checks.has(mk):
				(_mod_checks[mk] as CheckButton).button_pressed = bool(mods_dict.get(mk, mk == "sudden_death"))
		for ek: String in MatchSetup.ADV_EVENT_ORDER:
			if _mod_checks.has(ek):
				var eb := _mod_checks[ek] as CheckButton
				eb.button_pressed = bool(mods_dict.get(ek, true))
				eb.visible = adv_now and bool(mods_dict.get("adv_events", true))
		_syncing_mods_ui = false

	for c in _players_box.get_children():
		_players_box.remove_child(c)
		c.queue_free()
	_slot_emoji_labels.clear()

	var players: Array = _lobby.get("players", [])
	var max_p := int(_lobby.get("max_players", 4))
	var by_slot := {}
	for p: Dictionary in players:
		by_slot[int(p.get("slot", 0))] = p

	var name_font := 15 if _compact else 19
	var meta_font := 13 if _compact else 16
	var row_h := ROW_HEIGHT
	if _touch:
		name_font = 16 if (_compact or _split) else 19
		meta_font = 13 if (_compact or _split) else 15
		row_h = 48.0 if _split else 52.0

	for s in max_p:
		var row := HBoxContainer.new()
		row.custom_minimum_size = Vector2(0, row_h)
		row.add_theme_constant_override("separation", 6 if (_compact or _touch) else 10)
		_players_box.add_child(row)

		var av_tex: Texture2D = _client.avatars.get(s) if by_slot.has(s) else null
		var is_me := s == _client.my_slot
		if _touch:
			# v1.2: fotoğraf varsa fotoğraf, yoksa renk rozeti (tek kutu; boş çerçeve yer kaplamasın)
			var tbadge := AvatarStore.avatar_or_badge(s, av_tex, 36 if (_split or _compact) else 40, is_me)
			tbadge.name = "AvatarSlot%d" % s
			tbadge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(tbadge)
		else:
			var badge := AvatarStore.avatar_or_badge(s, av_tex, 26 if _compact else 30, is_me)
			row.add_child(badge)

		if by_slot.has(s):
			var p: Dictionary = by_slot[s]
			var pname := str(p.get("name", "Oyuncu"))
			if bool(p.get("host", false)):
				pname += " [Ev]" if (_compact or _touch) else " [Ev Sahibi]"
			if s == _client.my_slot:
				pname = "(Sen) " + pname if _touch else pname + " (Sen)"
			var name_l := _make_label(pname, name_font, SLOT_COLORS[s % SLOT_COLORS.size()], false)
			name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			name_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			name_l.custom_minimum_size = Vector2(64, 0)
			name_l.clip_text = true
			name_l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			row.add_child(name_l)

			var ready_on := bool(p.get("ready", false))
			var ready_l := _make_label("Hazır" if ready_on else "Bekliyor", meta_font,
				Color("#34A853") if ready_on else Color(0.65, 0.7, 0.8), false)
			ready_l.custom_minimum_size = Vector2(54 if (_touch or _compact) else 78, 0)
			ready_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			ready_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(ready_l)

			var ms := int(p.get("ping_ms", 0))
			var ping_txt := "%dms" % ms if _touch else "%d ms" % ms
			var mesh := OnlineSession.mesh
			var psl := int(p.get("slot", -1))
			if is_instance_valid(mesh) and psl != _client.my_slot and mesh.link_ready(psl):
				ms = roundi(mesh.rtt_ms(psl))
				var lmode := mesh.link_mode(psl)
				if _touch:
					ping_txt = ("LAN %dms" if lmode == "lan" else "P2P %dms") % ms
				else:
					ping_txt = ("LAN %d ms" if lmode == "lan" else "P2P %d ms") % ms   # ev sahibi ↔ misafir doğrudan bağlantı
			var ping_l := _make_label(ping_txt, meta_font, NetProtocol.ping_color(ms), false)
			ping_l.custom_minimum_size = Vector2(64 if _touch else (50 if _compact else 68), 0)
			ping_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			ping_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(ping_l)

			var em_l := _make_label("", meta_font, Color("#7ee0ff"), false)
			em_l.custom_minimum_size = Vector2(0 if (_compact or _touch) else 64, 0)
			em_l.visible = not (_compact or _touch)   # dar ekranda yalnız emoji gelince görünür
			em_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(em_l)
			_slot_emoji_labels[s] = {"label": em_l, "hide_at": 0.0}

			if _client.is_host and s != _client.my_slot:
				var kick_btn := Button.new()
				kick_btn.text = "At"
				kick_btn.custom_minimum_size = Vector2(48, 48) if _touch else Vector2(44 if _compact else 52, 32)
				kick_btn.size_flags_horizontal = Control.SIZE_SHRINK_END
				kick_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				kick_btn.add_theme_font_size_override("font_size", 16 if _touch else 14)
				if _touch:
					kick_btn.add_theme_stylebox_override("normal", UiKit.box_style(Color(0.28, 0.14, 0.16, 0.96), Color(0.7, 0.3, 0.3, 0.8), 1, 10, 8, 6))
				kick_btn.focus_entered.connect(Audio.ui_move)
				kick_btn.pressed.connect(func() -> void: _client.send_kick(s))
				row.add_child(kick_btn)
		else:
			var empty_txt := "Bot slotu" if bool(_lobby.get("fill_bots", true)) else "Boş slot"
			var empty_l := _make_label(empty_txt, name_font - 1, Color(0.5, 0.55, 0.65), false)
			empty_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			empty_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(empty_l)

	_update_conn(true)
	var can_start := _client.is_host and (players.size() >= 2 or (players.size() >= 1 and bool(_lobby.get("fill_bots", true))))
	_start_btn.visible = _client.is_host
	_start_btn.disabled = not can_start
	_copy_btn.visible = _lobby.has("invite_url") and not str(_lobby.get("invite_url", "")).is_empty()
	_ready_btn.text = "Hazır Değil" if _ready_on else "Hazır"
	if get_viewport() != null and get_viewport().gui_get_focus_owner() == null:
		UiKit.focus_first(self)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		Audio.ui_back()
		_leave()


## Bağlantı satırı: maçın P2P (ev sahibine doğrudan) mı sunucu üzerinden mi oynanacağı. 0,5 sn'de bir güncellenir.
func _update_conn(force := false) -> void:
	if _conn_lbl == null or _client == null:
		return
	var now_ms := Time.get_ticks_msec()
	if not force and now_ms < _conn_next_ms:
		return
	_conn_next_ms = now_ms + 500
	var info := conn_status(OnlineSession.mesh, _client, _lobby)
	_conn_lbl.text = str(info["text"])
	var kind_changed := str(info["kind"]) != _conn_sig
	_conn_sig = str(info["kind"])
	var col := Color(0.75, 0.82, 0.95)
	match str(info["kind"]):
		"lan": col = Color("#4DD0E1")
		"p2p": col = Color("#63D47F")
		"pending": col = Color("#FFD54F")
		"blocked": col = Color("#EA4335")
		"relay": col = Color(0.75, 0.82, 0.95)
	_conn_lbl.add_theme_color_override("font_color", col)
	# Bağlantı türü değişince satırlardaki "P2P n ms" de güncellensin
	if kind_changed and not force:
		_refresh()


## {text, kind}: kind = "p2p" (doğrudan hazır), "pending" (kuruluyor), "relay" (sunucu üzerinden), "solo" (misafir yok)
## "doğrudan" ya da TURN aktarması (tarayıcı getStats; web dışında "doğrudan").
static func _route_word() -> String:
	return "TURN aktarmalı" if str(OnlineHud.rtc_route().get("type", "")) == "relay" else "doğrudan"


static func conn_status(mesh: P2PMesh, client: NetClient, lobby: Dictionary) -> Dictionary:
	var order := P2PMesh.lobby_transport_order(lobby)
	var direct := P2PMesh.direct_transports(lobby)
	var has_relay := order.has("relay")
	if direct.is_empty():
		return {"text": "Bağlantı: Cloudflare sunucu üzerinden (yalnız sunucu modu)", "kind": "relay"}
	if not is_instance_valid(mesh) or not mesh.enabled or not mesh.is_supported():
		if has_relay:
			return {"text": "Bağlantı: Cloudflare sunucu üzerinden (LAN/P2P bu tarayıcıda kapalı)", "kind": "relay"}
		return {"text": "Bağlantı: LAN/P2P bu tarayıcıda desteklenmiyor (Cloudflare yedeği kapalı)", "kind": "blocked"}
	var host_slot := mesh.host_slot_of(lobby)
	var guests: Array = []
	for p: Dictionary in lobby.get("players", []):
		var sl := int(p.get("slot", -1))
		if sl != host_slot and bool(p.get("connected", true)):
			guests.append(sl)
	var first_label := str(NetProtocol.TRANSPORT_LABELS.get(str(direct[0]), str(direct[0])))
	if client.is_host:
		if guests.is_empty():
			return {"text": "Bağlantı: arkadaşın katılınca %s önceliğiyle kurulacak (%s)" % [first_label, NetProtocol.format_transport_order(order)], "kind": "solo"}
		var ready := 0
		var all_lan := true
		var worst := 0.0
		for sl: int in guests:
			if mesh.link_ready(sl):
				ready += 1
				worst = maxf(worst, mesh.rtt_ms(sl))
				if mesh.link_mode(sl) != "lan":
					all_lan = false
			else:
				all_lan = false
		if ready == guests.size():
			if all_lan and order.has("lan"):
				return {"text": "Bağlantı: LAN (Yerel Ağ) · %d ms  (ev sahibisin: maçta bu sekme açık ve önde kalmalı)" % roundi(worst), "kind": "lan"}
			if order.has("p2p"):
				return {"text": "Bağlantı: P2P %s · %d ms  (ev sahibisin: maçta bu sekme açık ve önde kalmalı)" % [_route_word(), roundi(worst)], "kind": "p2p"}
			# Yalnız LAN açık ama bağlantı LAN değilse bekleniyor say
		var fallback_hint := "olmazsa sıradaki denenir (%s)" % NetProtocol.format_transport_order(order) if order.size() > 1 else "yedek kapalı — bağlanmadan maç başlamaz"
		return {"text": "Bağlantı: %s kuruluyor (%d/%d)… %s" % [first_label, ready, guests.size(), fallback_hint], "kind": "pending"}
	if host_slot < 0:
		return {"text": "Bağlantı: Cloudflare sunucu üzerinden", "kind": "relay"}
	if mesh.link_ready(host_slot):
		if mesh.link_mode(host_slot) == "lan":
			return {"text": "Bağlantı: ev sahibine LAN (Yerel Ağ) · %d ms" % roundi(mesh.rtt_ms(host_slot)), "kind": "lan"}
		return {"text": "Bağlantı: ev sahibine P2P %s · %d ms" % [_route_word(), roundi(mesh.rtt_ms(host_slot))], "kind": "p2p"}
	var g_hint := "olmazsa Cloudflare sunucu üzerinden oynanır" if has_relay else "yedek sunucu kapalı"
	return {"text": "Bağlantı: ev sahibine %s kuruluyor… %s" % [first_label, g_hint], "kind": "pending"}


func _process(_delta: float) -> void:
	_update_conn()
	var now := Time.get_ticks_msec() / 1000.0
	for s in _slot_emoji_labels.keys():
		var info: Dictionary = _slot_emoji_labels[s]
		if float(info["hide_at"]) > 0.0 and now >= float(info["hide_at"]):
			var l: Label = info["label"]
			if is_instance_valid(l):
				l.text = ""
				if _compact or _touch:
					l.visible = false
			info["hide_at"] = 0.0


func _toggle_ready() -> void:
	_ready_on = not _ready_on
	_client.send_ready(_ready_on)
	_net_sfx("ready")
	_ready_btn.text = "Hazır Değil" if _ready_on else "Hazır"


func _toggle_transport_editor() -> void:
	_transport_open = not _transport_open
	_refresh()


func _on_transport_order_changed(order: Array) -> void:
	if not _client.is_host:
		return
	_client.send_settings({"transport_order": order})
	_status_lbl.text = "Bağlantı önceliği güncellendi: " + NetProtocol.format_transport_order(order)


func _start_match() -> void:
	var mesh := OnlineSession.mesh
	var decision: Dictionary
	if is_instance_valid(mesh):
		decision = mesh.resolve_start_transport(_lobby)
	else:
		var order := P2PMesh.lobby_transport_order(_lobby)
		if order.has("relay"):
			decision = {"ok": true, "mode": "relay"}
		else:
			decision = {"ok": false, "reason": "Seçili bağlantı modu (%s) hazır değil ve Cloudflare yedeği kapalı." % NetProtocol.format_transport_order(order)}
	if not bool(decision.get("ok", false)):
		Audio.ui_back()
		_status_lbl.text = str(decision.get("reason", "Bağlantı hazır değil."))
		return
	var mode := str(decision.get("mode", "relay"))
	if mode == "lan":
		_status_lbl.text = "Maç başlatılıyor (LAN — Yerel Ağ). Ev sahibisin: maç boyunca bu sekme önde ve açık kalmalı."
		_client.send_start_p2p(int(decision["tpf"]), int(decision["d"]), "lan")
		return
	if mode == "p2p":
		_status_lbl.text = "Maç başlatılıyor (P2P). Ev sahibisin: maç boyunca bu sekme önde ve açık kalmalı."
		_client.send_start_p2p(int(decision["tpf"]), int(decision["d"]), "p2p")
		return
	_status_lbl.text = "Maç başlatılıyor (Cloudflare Sunucu)..."
	_client.send_start()


func _copy_invite() -> void:
	var url := str(_lobby.get("invite_url", ""))
	if url.is_empty():
		return
	TextPrompt.share_link(url, func(r: String) -> void:
		if not is_instance_valid(_status_lbl):
			return
		var msgs := {"shared": "Davet linki paylaşıldı.", "copied": "Davet linki kopyalandı! Arkadaşına gönder.", "cancel": ""}
		_status_lbl.text = str(msgs.get(r, "Linki kutudan kopyalayıp gönder.")))


func _pick_room_avatar() -> void:
	AvatarStore.pick_avatar(self, func(bytes: PackedByteArray) -> void:
		if is_instance_valid(_client):
			_client.send_avatar(Marshalls.raw_to_base64(bytes))
			_status_lbl.text = "Profil fotoğrafı güncellendi.",
		func(err_msg: String) -> void:
			if is_instance_valid(_status_lbl):
				_status_lbl.text = err_msg)


func _on_avatar_received(_slot: int, _tex: Texture2D) -> void:
	_refresh()


func _leave() -> void:
	_net_sfx("leave")
	_client.disconnect_ws(true)
	left_room.emit("")


func _net_sfx(kind: String) -> void:
	if Audio.has_method("net_event"):
		Audio.call("net_event", kind)


func _emoji_sfx() -> void:
	if Audio.has_method("ui_emoji"):
		Audio.call("ui_emoji")


func _extract_slots(lobby: Dictionary) -> Array:
	var out: Array = []
	for p: Dictionary in lobby.get("players", []):
		out.append(int(p.get("slot", -1)))
	return out


func _on_lobby_updated(lobby: Dictionary) -> void:
	var next_slots := _extract_slots(lobby)
	for s in next_slots:
		if not _known_slots.has(s):
			_net_sfx("join")
			break
	for s in _known_slots:
		if not next_slots.has(s):
			_net_sfx("leave")
			break
	_known_slots = next_slots
	_lobby = lobby
	_refresh()


func _on_emoji_received(slot: int, key: String) -> void:
	_emoji_sfx()
	if _slot_emoji_labels.has(slot):
		var info: Dictionary = _slot_emoji_labels[slot]
		var l: Label = info["label"]
		if is_instance_valid(l):
			l.text = NetProtocol.emoji_label(key)
			l.visible = true
		info["hide_at"] = Time.get_ticks_msec() / 1000.0 + 1.5


func _on_match_started(start_msg: Dictionary) -> void:
	_net_sfx("start")
	OnlineSession.begin_match(_client, start_msg)
	get_tree().change_scene_to_file("res://scenes/match.tscn")


func _on_reconnecting(attempt: int, max_attempts: int) -> void:
	if attempt == 1:
		_net_sfx("lost")
	_was_reconnecting = true
	if is_instance_valid(_status_lbl):
		_status_lbl.text = "Bağlantı koptu, yeniden bağlanılıyor (%d/%d)..." % [attempt, max_attempts]


func _on_reconnected() -> void:
	if _was_reconnecting:
		_was_reconnecting = false
		_net_sfx("back")
	if is_instance_valid(_status_lbl):
		_status_lbl.text = "Yeniden bağlandı."


func _on_disconnected(code: int, reason: String) -> void:
	if code == 4010:
		left_room.emit("__version__")
		return
	if not _was_reconnecting:
		_net_sfx("lost")
	_was_reconnecting = false
	var msg := "Bağlantı koptu."
	if not reason.is_empty():
		msg += " " + reason
	left_room.emit(msg)


func _on_server_error(code: String, msg: String) -> void:
	if code == "version":
		left_room.emit("__version__")
	elif code == "desync":
		_status_lbl.text = "Senkron bozuldu."
	else:
		_status_lbl.text = msg


func _on_net_ended(reason: String) -> void:
	var msg := "Ev sahibi tarafından odadan çıkarıldın." if reason == "kicked" else ("Oda kapandı: " + reason)
	left_room.emit(msg)


func _exit_tree() -> void:
	if get_viewport() != null and get_viewport().size_changed.is_connected(_on_viewport_resized):
		get_viewport().size_changed.disconnect(_on_viewport_resized)
	if is_instance_valid(_client):
		if _client.lobby_updated.is_connected(_on_lobby_updated):
			_client.lobby_updated.disconnect(_on_lobby_updated)
		if _client.emoji_received.is_connected(_on_emoji_received):
			_client.emoji_received.disconnect(_on_emoji_received)
		if _client.avatar_received.is_connected(_on_avatar_received):
			_client.avatar_received.disconnect(_on_avatar_received)
		if _client.match_started.is_connected(_on_match_started):
			_client.match_started.disconnect(_on_match_started)
		if _client.ws_connected.is_connected(_on_reconnected):
			_client.ws_connected.disconnect(_on_reconnected)
		if _client.ws_reconnecting.is_connected(_on_reconnecting):
			_client.ws_reconnecting.disconnect(_on_reconnecting)
		if _client.ws_disconnected.is_connected(_on_disconnected):
			_client.ws_disconnected.disconnect(_on_disconnected)
		if _client.server_error.is_connected(_on_server_error):
			_client.server_error.disconnect(_on_server_error)
		if _client.match_ended_net.is_connected(_on_net_ended):
			_client.match_ended_net.disconnect(_on_net_ended)
