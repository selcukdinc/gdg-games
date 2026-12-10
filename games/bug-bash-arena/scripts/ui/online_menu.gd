## Çevrimiçi lobi tarayıcı, lobi oluşturma, parola/davet ile katılma ekranı (UiKit + tema).
## Sözleşme: docs/NETWORK.md §2, §3. Açılışta ?join=&invite= varsa doğrudan katılma ekranına gider.
class_name OnlineMenu
extends Control

const VISIBILITY_OPTIONS := ["Herkese açık", "Parolalı", "Özel (yalnız davet)"]
const MAX_PLAYER_OPTIONS := ["2 oyuncu", "3 oyuncu", "4 oyuncu"]
const ARENA_NET_KEYS := ["hackathon", "campus", "winter", "core"]
const ARENA_LABELS := ["Hackathon Masası", "Kampüs Lab", "Yılbaşı Diyarı", "Magma Çekirdeği"]
const BUILTIN_PRESETS := [
	{"name": "Klasik", "arena": "hackathon", "max_players": 4, "fill_bots": true,
		"modifiers": {"blackout": false, "memory_leak": false, "ddos_storm": false, "sudden_death": true, "overclock": false, "loot_fiesta": false}},
	{"name": "Yılbaşı Kaosu", "arena": "winter", "max_players": 4, "fill_bots": true,
		"modifiers": {"blackout": false, "memory_leak": false, "ddos_storm": true, "sudden_death": true, "overclock": false, "loot_fiesta": true}},
	{"name": "Karanlık Lab", "arena": "campus", "max_players": 4, "fill_bots": true,
		"modifiers": {"blackout": true, "memory_leak": true, "ddos_storm": false, "sudden_death": true, "overclock": false, "loot_fiesta": false}},
	{"name": "Magma Fırtınası", "arena": "core", "max_players": 4, "fill_bots": true,
		"modifiers": {"blackout": false, "memory_leak": true, "ddos_storm": true, "sudden_death": true, "overclock": true, "loot_fiesta": false, "adventure": false, "layout": "plaza"}},
	{"name": "Karanlık Zindan", "arena": "campus", "max_players": 4, "fill_bots": true,
		"modifiers": {"blackout": true, "memory_leak": false, "ddos_storm": false, "sudden_death": true, "overclock": false, "loot_fiesta": false, "adventure": true, "layout": "dungeon_corridors", "adv_events": true, "adv_terminals": true, "adv_king_mech": true, "adv_rogue_bug": true, "adv_short_circuit": true}},
]

var _client: NetClient
var _content: Control
var _screen := ""
var _back: Callable = Callable()
var _status_lbl: Label
var _list_box: VBoxContainer
var _name_edit: LineEdit
var _pending_join: Dictionary = {}   # {"join": id, "invite": code}
var _pending_lobby_id: String = ""
## T-69: dokunmatik / telefon yerleşimi (büyük hedefler ≥ 48 dp); masaüstünde false.
var touch := false
## Testler için: URL'den gelmiş gibi ?join=&invite= parametresi enjekte edilebilir.
var initial_join_params: Dictionary = {}


func _ready() -> void:
	theme = UiKit.theme()
	touch = UiKit.is_touch_layout(self)
	if touch:
		var before := get_window().content_scale_factor
		if not is_equal_approx(UiKit.apply_dp_scale(self), before):
			await get_tree().process_frame   # mantıksal viewport yeni ölçeğe otursun
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.06, 0.09)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	_content = Control.new()
	_content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_content)

	_client = OnlineSession.ensure_client(get_tree())
	_client.lobbies_listed.connect(_on_lobbies_listed)
	_client.lobby_created.connect(_on_lobby_created)
	_client.http_error.connect(_on_http_error)
	_client.welcome_received.connect(_on_welcome_received)
	_client.server_error.connect(_on_server_error)
	_client.ws_reconnecting.connect(_on_ws_reconnecting)
	_client.ws_disconnected.connect(_on_ws_disconnected)

	if OnlineSession.return_to_room and _client.is_ws_open() and not _client.current_lobby.is_empty():
		var notice := OnlineSession.status_notice
		OnlineSession.return_to_room = false
		OnlineSession.status_notice = ""
		_open_room(_client.current_lobby, notice)
		return

	_pending_join = initial_join_params if not initial_join_params.is_empty() else NetProtocol.get_web_join_params()
	if not _pending_join.is_empty():
		_join_direct_screen(str(_pending_join["join"]), str(_pending_join.get("invite", "")), true)
	else:
		_browser_screen()


func current_screen() -> String:
	return _screen


func _vp_size() -> Vector2:
	var vp := get_viewport_rect().size
	return vp if vp.x > 0.0 and vp.y > 0.0 else Vector2(1280.0, 720.0)


func _col_width(max_w := 660.0) -> float:
	var vp := _vp_size()
	if touch:
		return clampf(vp.x - 40.0, 260.0, maxf(max_w, 820.0))
	return clampf(vp.x - 64.0, 260.0, max_w)


## Dokunmatikte ≥ 48 dp, masaüstünde verilen yükseklik.
func _h(desktop_h: float) -> float:
	return maxf(48.0, desktop_h + 4.0) if touch else desktop_h


func _fs(desktop_size: int) -> int:
	return desktop_size + 1 if touch else desktop_size


func _big_button(label: String, on_press: Callable, desktop_h := 44.0, primary := false) -> Button:
	var b := UiKit.button(label, on_press, primary)
	b.custom_minimum_size = Vector2(0, _h(desktop_h))
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.clip_text = true
	b.add_theme_font_size_override("font_size", 17 if touch else 19)
	if touch:
		b.add_theme_stylebox_override("normal", UiKit.box_style(
			UiKit.ACCENT if primary else Color(0.15, 0.18, 0.26, 0.96),
			Color(0.55, 0.78, 1.0, 0.85) if primary else Color(0.32, 0.38, 0.52, 0.75),
			2, 16, 10, 8))
	return b


func _exit_tree_scale() -> void:
	if touch:
		UiKit.reset_dp_scale(self)


func _form_label(txt: String, min_w := 110.0) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", _fs(18))
	l.add_theme_color_override("font_color", Color(0.85, 0.88, 0.95))
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.custom_minimum_size = Vector2(min_w * (1.15 if touch else 1.0), _h(38))
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return l


func _line_edit(placeholder: String, initial := "", max_len := 0, secret := false, prompt_label := "", kind := "text") -> LineEdit:
	var e := LineEdit.new()
	e.placeholder_text = placeholder
	e.text = initial
	if max_len > 0:
		e.max_length = max_len
	e.secret = secret
	e.custom_minimum_size = Vector2(0, _h(40))
	e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	e.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if touch:
		e.add_theme_font_size_override("font_size", 22)
		# v1.2: web'de dokununca gerçek HTML giriş kutusu (Godot'un web sanal klavyesi silince yeniden yazdırmıyordu)
		if not TextPrompt.attach(e, prompt_label if not prompt_label.is_empty() else placeholder, kind):
			e.virtual_keyboard_enabled = true
			e.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_PASSWORD if secret else LineEdit.KEYBOARD_TYPE_DEFAULT
			e.clear_button_enabled = not secret
			UiKit.keep_visible_on_focus(e)
	return e


func _style_check(c: CheckButton) -> void:
	if touch:
		c.custom_minimum_size = Vector2(0, 48)
		c.add_theme_font_size_override("font_size", 17)
		c.clip_text = true
		c.add_theme_stylebox_override("normal", UiKit.box_style(Color(0.15, 0.18, 0.26, 0.96), Color(0.32, 0.38, 0.52, 0.75), 2, 12, 12, 8))


func _clear(screen: String, back: Callable) -> void:
	_screen = screen
	_back = back
	_status_lbl = null
	_list_box = null
	for c in _content.get_children():
		_content.remove_child(c)
		c.queue_free()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and _back.is_valid():
		Audio.ui_back()
		_back.call()
		get_viewport().set_input_as_handled()


func _to_main_menu() -> void:
	OnlineSession.clear_all()
	get_tree().change_scene_to_file("res://scenes/menu.tscn")


func _ensure_valid_name() -> bool:
	var raw := _name_edit.text if is_instance_valid(_name_edit) else _client.player_name
	var clean := _client.set_player_name(raw)
	if not NetProtocol.is_valid_name(clean):
		_set_status("Oyuncu adı 2–16 karakter olmalıdır.")
		return false
	return true


func _set_status(msg: String) -> void:
	if is_instance_valid(_status_lbl):
		_status_lbl.text = msg


# ---------------------------------------------------------------- lobi listesi

func _browser_screen(notice := "") -> void:
	_clear("browser", _to_main_menu)
	var w := _col_width(680.0)
	var compact := _vp_size().x < 600.0
	var short := touch and _vp_size().y < 520.0   # yatay telefon: her şey tek ekrana sığsın
	var col := UiKit.column(_content, w)
	col.add_theme_constant_override("separation", 8 if short else 10)
	col.add_child(UiKit.title("Çevrimiçi Lobiler", 26 if short else (30 if compact else (34 if touch else 40))))

	var name_val := _client.player_name if not _client.player_name.is_empty() else "Oyuncu"
	var av_holder := CenterContainer.new()
	var clear_av_btn := UiKit.button("Kaldır", func() -> void: pass)
	clear_av_btn.pressed.connect(func() -> void:
		AvatarStore.clear_local_avatar()
		_refresh_menu_avatar(av_holder, clear_av_btn))
	clear_av_btn.add_theme_font_size_override("font_size", 16)
	var pick_av_btn := UiKit.button("Fotoğraf" if touch else "Fotoğraf Seç", func() -> void:
		AvatarStore.pick_avatar(self, func(_bytes: PackedByteArray) -> void:
			_refresh_menu_avatar(av_holder, clear_av_btn)
			_set_status("Profil fotoğrafı kaydedildi."),
			func(err_msg: String) -> void: _set_status(err_msg)))
	pick_av_btn.add_theme_font_size_override("font_size", 16)
	_name_edit = _line_edit("Oyuncu adı (2-16 karakter)", name_val, NetProtocol.MAX_NAME_LEN, false, "Oyuncu adın (2–16 karakter)")
	_name_edit.text_changed.connect(func(t: String) -> void: _client.set_player_name(t))

	if touch:
		# Tek satır: [fotoğraf] [ad alanı] [Fotoğraf] [Kaldır]. Dar ekranda taşmasın diye sıkı dolgu.
		var name_row := HBoxContainer.new()
		name_row.name = "NameRow"
		name_row.add_theme_constant_override("separation", 6)
		col.add_child(name_row)
		av_holder.custom_minimum_size = Vector2(44, 44)
		name_row.add_child(av_holder)
		_name_edit.custom_minimum_size = Vector2(80, 48)
		name_row.add_child(_name_edit)
		pick_av_btn.custom_minimum_size = Vector2(88, 48)
		pick_av_btn.size_flags_horizontal = Control.SIZE_SHRINK_END
		pick_av_btn.add_theme_stylebox_override("normal", UiKit.box_style(Color(0.15, 0.18, 0.26, 0.96), Color(0.32, 0.38, 0.52, 0.75), 2, 12, 10, 8))
		name_row.add_child(pick_av_btn)
		clear_av_btn.custom_minimum_size = Vector2(72, 48)
		clear_av_btn.size_flags_horizontal = Control.SIZE_SHRINK_END
		clear_av_btn.add_theme_stylebox_override("normal", UiKit.box_style(Color(0.15, 0.18, 0.26, 0.96), Color(0.32, 0.38, 0.52, 0.75), 2, 12, 10, 8))
		name_row.add_child(clear_av_btn)
	else:
		var form := GridContainer.new()
		form.columns = 2
		form.add_theme_constant_override("h_separation", 10)
		form.add_theme_constant_override("v_separation", 8)
		col.add_child(form)
		form.add_child(_form_label("Adın:", 62.0))
		form.add_child(_name_edit)
		# Profil fotoğrafı satırı (lobiye girmeden önce seç/kaldır + diğerlerini gizle)
		var avatar_row := HBoxContainer.new()
		avatar_row.add_theme_constant_override("separation", 8)
		col.add_child(avatar_row)
		av_holder.custom_minimum_size = Vector2(38, 38)
		avatar_row.add_child(av_holder)
		pick_av_btn.custom_minimum_size = Vector2(138, 36)
		avatar_row.add_child(pick_av_btn)
		clear_av_btn.custom_minimum_size = Vector2(84, 36)
		avatar_row.add_child(clear_av_btn)
		var hide_av_chk := CheckButton.new()
		hide_av_chk.text = "Diğerlerini gizle" if compact else "Diğer oyuncuların fotoğraflarını gizle"
		hide_av_chk.button_pressed = AvatarStore.hide_other_avatars()
		hide_av_chk.add_theme_font_size_override("font_size", 14 if compact else 15)
		hide_av_chk.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hide_av_chk.focus_entered.connect(Audio.ui_move)
		hide_av_chk.toggled.connect(func(on: bool) -> void:
			AvatarStore.set_hide_other_avatars(on))
		avatar_row.add_child(hide_av_chk)
	_refresh_menu_avatar(av_holder, clear_av_btn)

	var top_btns := GridContainer.new()
	top_btns.columns = 1 if (compact and not touch) else 3
	top_btns.add_theme_constant_override("h_separation", 6 if touch else 8)
	top_btns.add_theme_constant_override("v_separation", 6 if touch else 8)
	col.add_child(top_btns)
	for pair in [["Yenile", _refresh_lobbies], ["Lobi Kur" if touch else "Lobi Oluştur", _create_screen], ["Kodla Katıl", func() -> void: _join_direct_screen("", "")]]:
		var b := _big_button(pair[0], pair[1], 42.0, touch and pair[0] == "Lobi Kur")
		if short:
			b.custom_minimum_size.y = 48
		top_btns.add_child(b)

	_list_box = VBoxContainer.new()
	_list_box.name = "LobbyList"
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override("separation", 8 if touch else 6)
	if touch:
		col.add_child(_list_box)   # dokunmatikte iç içe kaydırma olmasın: liste dış sayfa kaydırmasında
	else:
		var scroll := ScrollContainer.new()
		scroll.name = "LobbyScroll"
		scroll.custom_minimum_size = Vector2(w, 190.0 if compact else 210.0)
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		col.add_child(scroll)
		scroll.add_child(_list_box)

	_status_lbl = UiKit.text(notice, _fs(18), Color(1.0, 0.72, 0.45))
	_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_status_lbl)

	var back_btn := UiKit.button("Ana Menü", _to_main_menu)
	back_btn.custom_minimum_size = Vector2(minf(260.0, w), 52.0 if short else _h(44))
	back_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	if touch:
		back_btn.add_theme_font_size_override("font_size", _fs(17))
	col.add_child(back_btn)
	_refresh_lobbies()
	if not touch:
		UiKit.focus_first(_content)


func _refresh_menu_avatar(holder: Control, clear_btn: Button) -> void:
	for c in holder.get_children():
		c.queue_free()
	var tex := AvatarStore.local_avatar_texture()
	holder.add_child(AvatarStore.avatar_or_badge(0, tex, 36, true))
	clear_btn.visible = tex != null


func _refresh_lobbies() -> void:
	_set_status("Lobiler yükleniyor...")
	_client.fetch_lobbies()


func _on_lobbies_listed(lobbies: Array) -> void:
	if _screen != "browser" or not is_instance_valid(_list_box):
		return
	for c in _list_box.get_children():
		c.queue_free()
	if lobbies.is_empty():
		_list_box.add_child(UiKit.text("Şu an açık lobi yok. Yeni bir lobi oluşturabilirsin!", _fs(18), Color(0.65, 0.7, 0.8)))
		_set_status("")
		return
	_set_status("")
	for lob: Dictionary in lobbies:
		var locked := bool(lob.get("has_password", false)) or str(lob.get("visibility", "public")) == "private"
		var is_lan := bool(lob.get("lan_only", false))
		var tags := ""
		if is_lan:
			tags += "[LAN] "
		if locked:
			tags += "[Kilitli] "
		var state_txt := "Oyunda" if str(lob.get("state", "waiting")) == "playing" else "Bekliyor"
		var label := "%s%s  (%d/%d) · %s" % [
			tags,
			str(lob.get("name", "Lobi")),
			int(lob.get("players", 0)),
			int(lob.get("max_players", 4)),
			state_txt,
		]
		var btn := UiKit.button(label, func() -> void:
			if not _ensure_valid_name():
				return
			var lid := str(lob.get("id", ""))
			if locked:
				_password_screen(lid, str(lob.get("name", "Lobi")))
			else:
				_set_status("Bağlanılıyor...")
				_client.connect_lobby(lid))
		btn.custom_minimum_size = Vector2(0, 58 if touch else 44)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT if touch else HORIZONTAL_ALIGNMENT_CENTER
		btn.add_theme_font_size_override("font_size", 21 if touch else 18)
		btn.disabled = str(lob.get("state", "waiting")) == "playing" or int(lob.get("players", 0)) >= int(lob.get("max_players", 4))
		_list_box.add_child(btn)
	if not touch and get_viewport() != null and get_viewport().gui_get_focus_owner() == null:
		UiKit.focus_first(_content)


# ---------------------------------------------------------------- lobi oluştur

func _create_screen() -> void:
	_clear("create", _browser_screen)
	var w := _col_width(640.0)
	var compact := _vp_size().x < 600.0
	var col := UiKit.column(_content, w)
	col.add_theme_constant_override("separation", 12 if touch else 8)
	var title := UiKit.title("Lobi Kur" if touch else "Lobi Oluştur", 30 if compact else 38)
	col.add_child(title)

	var form := GridContainer.new()
	form.columns = 2
	form.add_theme_constant_override("h_separation", 10)
	form.add_theme_constant_override("v_separation", 8)
	col.add_child(form)

	form.add_child(_form_label("Lobi adı:", 92.0))
	var lobby_name := _line_edit("Lobi adı (en fazla 24 karakter)",
		(_client.player_name if not _client.player_name.is_empty() else "GDG") + " Odası",
		NetProtocol.MAX_LOBBY_NAME_LEN, false, "Lobi adı")
	form.add_child(lobby_name)

	var pw_lbl := _form_label("Parola:", 92.0)
	pw_lbl.visible = false
	form.add_child(pw_lbl)
	var pw_edit := _line_edit("Lobi parolası", "", 0, true, "Lobi parolası")
	pw_edit.visible = false
	form.add_child(pw_edit)

	var vis_row := UiKit.CycleRow.new("Gizlilik", VISIBILITY_OPTIONS, 0)
	vis_row.custom_minimum_size = Vector2(0, _h(44))
	vis_row.add_theme_font_size_override("font_size", _fs(19))
	col.add_child(vis_row)

	var listed_chk := CheckButton.new()
	listed_chk.text = "Lobi listesinde görünsün"
	listed_chk.button_pressed = true
	listed_chk.focus_entered.connect(Audio.ui_move)
	_style_check(listed_chk)
	col.add_child(listed_chk)

	vis_row.changed.connect(func(idx: int) -> void:
		pw_lbl.visible = (idx == 1)
		pw_edit.visible = (idx == 1)
		if idx == 2:
			listed_chk.button_pressed = false)

	var max_row := UiKit.CycleRow.new("Oyuncu sayısı", MAX_PLAYER_OPTIONS, 2)
	max_row.custom_minimum_size = Vector2(0, _h(44))
	max_row.add_theme_font_size_override("font_size", _fs(19))
	col.add_child(max_row)

	var arena_row := UiKit.CycleRow.new("Tema", ARENA_LABELS, 0)
	arena_row.custom_minimum_size = Vector2(0, _h(44))
	arena_row.add_theme_font_size_override("font_size", _fs(19))
	col.add_child(arena_row)

	var online_mods := MatchSetup.default_modifiers()
	var game_mode_row := UiKit.CycleRow.new("Oyun Türü", ["Klasik Arena", "Macera Modu (Zindan)"], 0)
	game_mode_row.custom_minimum_size = Vector2(0, _h(44))
	game_mode_row.add_theme_font_size_override("font_size", _fs(19))
	col.add_child(game_mode_row)

	var layout_row := UiKit.CycleRow.new("Harita Şekli", MatchSetup.NORMAL_LAYOUTS.values(), 0)
	layout_row.custom_minimum_size = Vector2(0, _h(44))
	layout_row.add_theme_font_size_override("font_size", _fs(19))
	layout_row.changed.connect(func(idx: int) -> void:
		var d := MatchSetup.ADVENTURE_LAYOUTS if bool(online_mods.get("adventure", false)) else MatchSetup.NORMAL_LAYOUTS
		var ks: Array = d.keys()
		online_mods["layout"] = str(ks[clampi(idx, 0, ks.size() - 1)]))
	col.add_child(layout_row)

	var bots_chk := CheckButton.new()
	bots_chk.text = "Boş slotları botlarla doldur"
	bots_chk.button_pressed = true
	bots_chk.focus_entered.connect(Audio.ui_move)
	_style_check(bots_chk)
	col.add_child(bots_chk)

	var lan_only_chk := CheckButton.new()
	lan_only_chk.name = "LanOnlyCheck"
	lan_only_chk.text = "Yalnız aynı ağda (LAN) görünsün"
	lan_only_chk.button_pressed = false
	lan_only_chk.focus_entered.connect(Audio.ui_move)
	_style_check(lan_only_chk)
	col.add_child(lan_only_chk)

	var transport_box := TransportPriorityBox.new()
	transport_box.name = "TransportPriorityBox"
	transport_box.setup(NetProtocol.DEFAULT_TRANSPORT_ORDER, touch, compact)
	col.add_child(transport_box)

	var mod_lbl := UiKit.text("Oyun Modları (kombinlenebilir)", _fs(15), Color(0.78, 0.84, 0.92))
	col.add_child(mod_lbl)
	var mod_grid := GridContainer.new()
	mod_grid.columns = 2
	mod_grid.add_theme_constant_override("h_separation", 8)
	mod_grid.add_theme_constant_override("v_separation", 4)
	col.add_child(mod_grid)
	var mod_checks: Dictionary = {}
	for mod_key: String in MatchSetup.MODIFIER_ORDER:
		var meta: Dictionary = MatchSetup.MODIFIER_META[mod_key]
		var chk := CheckButton.new()
		chk.text = str(meta["name"])
		chk.tooltip_text = str(meta["short"])
		chk.button_pressed = bool(online_mods[mod_key])
		chk.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		chk.add_theme_font_size_override("font_size", _fs(14))
		_style_check(chk)
		chk.toggled.connect(func(on: bool) -> void: online_mods[mod_key] = on)
		mod_grid.add_child(chk)
		mod_checks[mod_key] = chk

	var adv_ev_box := VBoxContainer.new()
	adv_ev_box.visible = false
	adv_ev_box.add_theme_constant_override("separation", 4)
	col.add_child(adv_ev_box)
	var adv_master := CheckButton.new()
	adv_master.text = "Macera Olayları (Genel Aç/Kapa)"
	adv_master.button_pressed = true
	adv_master.add_theme_font_size_override("font_size", _fs(14))
	_style_check(adv_master)
	adv_ev_box.add_child(adv_master)
	var adv_sub_grid := GridContainer.new()
	adv_sub_grid.columns = 2
	adv_sub_grid.add_theme_constant_override("h_separation", 8)
	adv_sub_grid.add_theme_constant_override("v_separation", 4)
	adv_ev_box.add_child(adv_sub_grid)
	adv_master.toggled.connect(func(on: bool) -> void:
		online_mods["adv_events"] = on
		adv_sub_grid.visible = on)
	var adv_event_checks: Dictionary = {}
	for ek: String in MatchSetup.ADV_EVENT_ORDER:
		var emeta: Dictionary = MatchSetup.ADV_EVENT_META[ek]
		var echk := CheckButton.new()
		echk.text = str(emeta["name"])
		echk.tooltip_text = str(emeta["short"])
		echk.button_pressed = true
		echk.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		echk.add_theme_font_size_override("font_size", _fs(13))
		_style_check(echk)
		echk.toggled.connect(func(on: bool) -> void: online_mods[ek] = on)
		adv_sub_grid.add_child(echk)
		adv_event_checks[ek] = echk

	game_mode_row.changed.connect(func(idx: int) -> void:
		var is_adv := (idx == 1)
		online_mods["adventure"] = is_adv
		adv_ev_box.visible = is_adv
		var nd := MatchSetup.ADVENTURE_LAYOUTS if is_adv else MatchSetup.NORMAL_LAYOUTS
		var nks: Array = nd.keys()
		online_mods["layout"] = str(nks[0])
		layout_row.set_options(nd.values(), 0)
		if is_adv:
			online_mods["blackout"] = true
			if mod_checks.has("blackout"):
				(mod_checks["blackout"] as CheckButton).button_pressed = true)

	var apply_preset := func(p: Dictionary) -> void:
		var a_idx := ARENA_NET_KEYS.find(str(p.get("arena", "hackathon")))
		if a_idx >= 0:
			arena_row.set_options(ARENA_LABELS, a_idx)
		var mp_idx := clampi(int(p.get("max_players", 4)) - 2, 0, MAX_PLAYER_OPTIONS.size() - 1)
		max_row.set_options(MAX_PLAYER_OPTIONS, mp_idx)
		bots_chk.button_pressed = bool(p.get("fill_bots", true))
		var pm: Dictionary = p.get("modifiers", {})
		var is_adv := bool(pm.get("adventure", false))
		online_mods["adventure"] = is_adv
		game_mode_row.set_options(["Klasik Arena", "Macera Modu (Zindan)"], 1 if is_adv else 0)
		adv_ev_box.visible = is_adv
		var nd := MatchSetup.ADVENTURE_LAYOUTS if is_adv else MatchSetup.NORMAL_LAYOUTS
		var nks: Array = nd.keys()
		var lay := str(pm.get("layout", nks[0]))
		online_mods["layout"] = lay if nks.has(lay) else str(nks[0])
		layout_row.set_options(nd.values(), maxi(0, nks.find(online_mods["layout"])))
		for mk: String in MatchSetup.MODIFIER_ORDER:
			var val := bool(pm.get(mk, mk == "sudden_death"))
			online_mods[mk] = val
			if mod_checks.has(mk):
				(mod_checks[mk] as CheckButton).button_pressed = val
		online_mods["adv_events"] = bool(pm.get("adv_events", true))
		adv_master.button_pressed = bool(online_mods["adv_events"])
		adv_sub_grid.visible = adv_master.button_pressed
		for ek: String in MatchSetup.ADV_EVENT_ORDER:
			var ev := bool(pm.get(ek, true))
			online_mods[ek] = ev
			if adv_event_checks.has(ek):
				(adv_event_checks[ek] as CheckButton).button_pressed = ev
		_set_status("Preset uygulandı: " + str(p.get("name", "")))

	# Hazır Presetler (tek tıkla harita + mod kombinasyonu)
	var preset_lbl := UiKit.text("Hazır Presetler", _fs(15), Color(0.78, 0.84, 0.92))
	col.add_child(preset_lbl)
	col.move_child(preset_lbl, form.get_index())
	var preset_grid := GridContainer.new()
	preset_grid.columns = 2 if (compact or touch) else 4
	preset_grid.add_theme_constant_override("h_separation", 6)
	preset_grid.add_theme_constant_override("v_separation", 6)
	col.add_child(preset_grid)
	col.move_child(preset_grid, preset_lbl.get_index() + 1)
	for bp: Dictionary in BUILTIN_PRESETS:
		var pbtn := UiKit.small_button(str(bp["name"]), func() -> void: apply_preset.call(bp), 80, _h(36))
		pbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pbtn.add_theme_font_size_override("font_size", _fs(14))
		preset_grid.add_child(pbtn)

	# Kullanıcının tarayıcıya kaydettiği özel presetler
	var custom_box := VBoxContainer.new()
	custom_box.add_theme_constant_override("separation", 6)
	col.add_child(custom_box)
	var custom_list := HFlowContainer.new()
	custom_list.add_theme_constant_override("h_separation", 6)
	custom_list.add_theme_constant_override("v_separation", 6)
	custom_box.add_child(custom_list)
	var rebuild_custom_presets: Callable
	rebuild_custom_presets = func() -> void:
		for ch in custom_list.get_children():
			ch.queue_free()
		for sp: Dictionary in Settings.saved_presets:
			var sname := str(sp.get("name", "Preset"))
			var chip := HBoxContainer.new()
			chip.add_theme_constant_override("separation", 2)
			var lb := UiKit.small_button(sname, func() -> void: apply_preset.call(sp), 64, _h(32))
			lb.add_theme_font_size_override("font_size", _fs(13))
			var db := UiKit.small_button("x", func() -> void:
				Settings.delete_preset(sname)
				rebuild_custom_presets.call()
				_set_status("Preset silindi: " + sname), 30, _h(32))
			db.add_theme_font_size_override("font_size", _fs(13))
			chip.add_child(lb)
			chip.add_child(db)
			custom_list.add_child(chip)
	rebuild_custom_presets.call()

	var save_row := HBoxContainer.new()
	save_row.add_theme_constant_override("separation", 6)
	custom_box.add_child(save_row)
	var preset_name_edit := _line_edit("Özel preset adı (ör. Akşam Maçı)", "", 20, false, "Preset adı")
	preset_name_edit.custom_minimum_size = Vector2(0, _h(36))
	preset_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save_row.add_child(preset_name_edit)
	var save_preset_btn := UiKit.small_button("Preset Kaydet", func() -> void:
		var pname := preset_name_edit.text.strip_edges()
		if pname.is_empty():
			pname = ARENA_LABELS[arena_row.index].split(" ")[0] + " Özel"
		Settings.save_preset({
			"name": pname,
			"arena": ARENA_NET_KEYS[arena_row.index],
			"max_players": max_row.index + 2,
			"fill_bots": bots_chk.button_pressed,
			"modifiers": online_mods.duplicate(),
		})
		preset_name_edit.text = ""
		rebuild_custom_presets.call()
		_set_status("Tarayıcıya kaydedildi: " + pname), 116, _h(36))
	save_preset_btn.add_theme_font_size_override("font_size", _fs(14))
	save_row.add_child(save_preset_btn)

	_status_lbl = UiKit.text("", _fs(18), Color(1.0, 0.65, 0.45))
	_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_status_lbl)

	var create_btn := UiKit.button("Lobi Kur ve Gir" if touch else "Oluştur ve Gir", func() -> void:
		if not NetProtocol.is_valid_name(_client.player_name):
			_client.set_player_name("Oyuncu")
		if vis_row.index == 1 and pw_edit.text.strip_edges().is_empty():
			_set_status("Parolalı lobi için parola girin.")
			return
		var vis := "public" if vis_row.index == 0 else "private"
		_set_status("Lobi oluşturuluyor...")
		_client.create_lobby({
			"name": lobby_name.text,
			"visibility": vis,
			"password": pw_edit.text if vis_row.index == 1 else "",
			"listed": listed_chk.button_pressed,
			"max_players": max_row.index + 2,
			"arena": ARENA_NET_KEYS[arena_row.index],
			"fill_bots": bots_chk.button_pressed,
			"lan_only": lan_only_chk.button_pressed,
			"transport_order": transport_box.get_order(),
			"modifiers": online_mods,
		}))
	create_btn.custom_minimum_size = Vector2(0, _h(46))
	create_btn.add_theme_font_size_override("font_size", _fs(21))
	col.add_child(create_btn)

	var back_btn := UiKit.button("Geri", _browser_screen)
	back_btn.custom_minimum_size = Vector2(0, _h(44))
	back_btn.add_theme_font_size_override("font_size", _fs(19))
	col.add_child(back_btn)
	if touch:
		# v1.2.1: yatay telefonda form kaydırılır; "Lobi Kur ve Gir" / "Geri" başlığın hemen altında hep görünür.
		var actions := HBoxContainer.new()
		actions.name = "CreateActions"
		actions.add_theme_constant_override("separation", 10)
		col.add_child(actions)
		col.move_child(actions, title.get_index() + 1)
		for b: Button in [back_btn, create_btn]:
			col.remove_child(b)
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			actions.add_child(b)
		col.move_child(_status_lbl, actions.get_index() + 1)
	UiKit.focus_first(_content)


# ---------------------------------------------------------------- parola / davet ile katıl

func _password_screen(lobby_id: String, lobby_name: String, notice := "") -> void:
	_clear("password", _browser_screen)
	_pending_lobby_id = lobby_id
	var w := _col_width(540.0)
	var col := UiKit.column(_content, w)
	col.add_child(UiKit.title("Parola Gerekli", 36))
	col.add_child(UiKit.text("Lobi: " + lobby_name, _fs(20)))
	var pw_edit := _line_edit("Parola", "", 0, true, "Lobi parolası")
	col.add_child(pw_edit)
	_status_lbl = UiKit.text(notice, _fs(18), Color(1.0, 0.65, 0.45))
	_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_status_lbl)
	var join_btn := UiKit.button("Katıl", func() -> void:
		if not _ensure_valid_name():
			return
		_set_status("Bağlanılıyor...")
		_client.connect_lobby(lobby_id, pw_edit.text))
	join_btn.custom_minimum_size = Vector2(0, _h(46))
	join_btn.add_theme_font_size_override("font_size", _fs(21))
	col.add_child(join_btn)
	var back_btn := UiKit.button("Lobilere dön", _browser_screen)
	back_btn.custom_minimum_size = Vector2(0, _h(44))
	back_btn.add_theme_font_size_override("font_size", _fs(19))
	col.add_child(back_btn)
	UiKit.focus_first(_content)


func _join_direct_screen(lobby_id: String, invite_code: String, from_invite_url := false) -> void:
	_clear("join_direct", _browser_screen)
	_pending_lobby_id = lobby_id
	var w := _col_width(580.0)
	var col := UiKit.column(_content, w)
	col.add_theme_constant_override("separation", 10)
	col.add_child(UiKit.title("Davet ile Katıl" if from_invite_url else "Lobiye Katıl", 36))

	var form := GridContainer.new()
	form.columns = 2
	form.add_theme_constant_override("h_separation", 10)
	form.add_theme_constant_override("v_separation", 8)
	col.add_child(form)

	form.add_child(_form_label("Adın:", 96.0))
	_name_edit = _line_edit("Oyuncu adın (2-16 karakter)",
		_client.player_name if not _client.player_name.is_empty() else "Oyuncu",
		NetProtocol.MAX_NAME_LEN, false, "Oyuncu adın (2–16 karakter)")
	form.add_child(_name_edit)

	var id_edit: LineEdit = null
	var inv_edit: LineEdit = null
	var pw_edit: LineEdit = null
	if from_invite_url:
		form.add_child(_form_label("Lobi:", 96.0))
		var lid_lbl := _form_label(lobby_id, 180.0)
		lid_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		form.add_child(lid_lbl)
	else:
		form.add_child(_form_label("Kod / Link:", 96.0))
		id_edit = _line_edit("Lobi ID veya davet linki", lobby_id, 0, false, "Lobi kodu ya da davet linki", "url")
		if touch and id_edit.virtual_keyboard_enabled:
			id_edit.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_URL
		form.add_child(id_edit)

		form.add_child(_form_label("Davet:", 96.0))
		inv_edit = _line_edit("Davet kodu (varsa)", invite_code, 0, false, "Davet kodu (varsa)")
		form.add_child(inv_edit)

		form.add_child(_form_label("Parola:", 96.0))
		pw_edit = _line_edit("Parola (varsa)", "", 0, true, "Lobi parolası (varsa)")
		form.add_child(pw_edit)

	_status_lbl = UiKit.text("", _fs(18), Color(1.0, 0.65, 0.45))
	_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_status_lbl)

	var join_btn := UiKit.button("Katıl", func() -> void:
		if not _ensure_valid_name():
			return
		var lid := lobby_id
		var inv := invite_code
		var pw := ""
		if not from_invite_url and is_instance_valid(id_edit):
			var parsed := NetProtocol.parse_invite_input(id_edit.text)
			lid = str(parsed["join"])
			inv = inv_edit.text.strip_edges() if is_instance_valid(inv_edit) and not inv_edit.text.strip_edges().is_empty() else str(parsed["invite"])
			pw = pw_edit.text if is_instance_valid(pw_edit) else ""
		if lid.is_empty():
			_set_status("Lobi ID veya davet linki gerekli.")
			return
		_pending_lobby_id = lid
		_set_status("Bağlanılıyor...")
		_client.connect_lobby(lid, pw, inv))
	join_btn.custom_minimum_size = Vector2(0, _h(46))
	join_btn.add_theme_font_size_override("font_size", _fs(21))
	col.add_child(join_btn)

	var back_btn := UiKit.button("Lobilere dön", _browser_screen)
	back_btn.custom_minimum_size = Vector2(0, _h(44))
	back_btn.add_theme_font_size_override("font_size", _fs(19))
	col.add_child(back_btn)
	UiKit.focus_first(_content)


# ---------------------------------------------------------------- bekleme odası

func _open_room(lobby: Dictionary, notice := "") -> void:
	_clear("room", Callable())
	var room := OnlineRoom.new()
	_content.add_child(room)
	room.setup(_client, lobby, notice)
	room.left_room.connect(func(msg: String) -> void:
		if msg == "__version__":
			_version_screen()
		else:
			_browser_screen(msg))


func _version_screen() -> void:
	_clear("version", _to_main_menu)
	var w := _col_width(540.0)
	var col := UiKit.column(_content, w)
	col.add_theme_constant_override("separation", 12)
	col.add_child(UiKit.title("Yeni Sürüm Çıktı", 36))
	var msg_l := UiKit.text("Oyunun yeni sürümü çıktı — sayfayı yenile.", 22)
	msg_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(msg_l)
	var reload_btn := UiKit.button("Yenile", func() -> void: NetProtocol.reload_game(get_tree()))
	reload_btn.custom_minimum_size = Vector2(0, 48)
	col.add_child(reload_btn)
	var back_btn := UiKit.button("Ana Menü", _to_main_menu)
	back_btn.custom_minimum_size = Vector2(0, 44)
	col.add_child(back_btn)
	UiKit.focus_first(_content)


# ---------------------------------------------------------------- ağ geri çağrıları

func _on_lobby_created(info: Dictionary) -> void:
	var lid := str(info.get("id", ""))
	var hkey := str(info.get("host_key", ""))
	if lid.is_empty():
		_set_status("Lobi oluşturulamadı.")
		return
	_set_status("Odaya bağlanılıyor...")
	_client.connect_lobby(lid, "", str(info.get("invite_code", "")), hkey)


func _on_welcome_received(_you: Dictionary, lobby: Dictionary) -> void:
	if _screen != "room":
		_open_room(lobby)


func _on_http_error(_code: int, msg: String) -> void:
	_set_status(msg)


func _on_server_error(code: String, msg: String) -> void:
	if code == "version":
		_version_screen()
		return
	if _screen == "room":
		return
	if code == "bad_password":
		if _screen == "join_direct" and not _pending_lobby_id.is_empty():
			_password_screen(_pending_lobby_id, _pending_lobby_id, "Bu lobi parolalı. Parolayı girin.")
		else:
			_set_status("Parola veya davet kodu hatalı.")
	elif code == "full":
		_set_status("Lobi dolu veya maç başladı.")
	elif code == "not_found":
		_set_status("Lobi bulunamadı.")
	elif code == "desync":
		_set_status("Senkron bozuldu.")
	else:
		_set_status(msg)


func _on_ws_reconnecting(attempt: int, max_attempts: int) -> void:
	if _screen == "room":
		return
	_set_status("Yeniden bağlanılıyor (%d/%d)..." % [attempt, max_attempts])


func _on_ws_disconnected(code: int, reason: String) -> void:
	if code == 4010:
		_version_screen()
		return
	if _screen == "room" or _screen == "version":
		return
	# Sunucu hatası zaten anlaşılır Türkçe mesaj yazdıysa üstüne yazma
	if is_instance_valid(_status_lbl) and not _status_lbl.text.is_empty() and _status_lbl.text != "Bağlanılıyor...":
		return
	if not reason.is_empty():
		_set_status("Bağlantı kesildi: " + reason)


func _exit_tree() -> void:
	_exit_tree_scale()
	if is_instance_valid(_client):
		if _client.lobbies_listed.is_connected(_on_lobbies_listed):
			_client.lobbies_listed.disconnect(_on_lobbies_listed)
		if _client.lobby_created.is_connected(_on_lobby_created):
			_client.lobby_created.disconnect(_on_lobby_created)
		if _client.http_error.is_connected(_on_http_error):
			_client.http_error.disconnect(_on_http_error)
		if _client.welcome_received.is_connected(_on_welcome_received):
			_client.welcome_received.disconnect(_on_welcome_received)
		if _client.server_error.is_connected(_on_server_error):
			_client.server_error.disconnect(_on_server_error)
		if _client.ws_reconnecting.is_connected(_on_ws_reconnecting):
			_client.ws_reconnecting.disconnect(_on_ws_reconnecting)
		if _client.ws_disconnected.is_connected(_on_ws_disconnected):
			_client.ws_disconnected.disconnect(_on_ws_disconnected)
