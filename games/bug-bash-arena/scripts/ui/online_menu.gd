## Çevrimiçi lobi tarayıcı, lobi oluşturma, parola/davet ile katılma ekranı (UiKit + tema).
## Sözleşme: docs/NETWORK.md §2, §3. Açılışta ?join=&invite= varsa doğrudan katılma ekranına gider.
class_name OnlineMenu
extends Control

const VISIBILITY_OPTIONS := ["Herkese açık", "Parolalı", "Özel (yalnız davet)"]
const MAX_PLAYER_OPTIONS := ["2 oyuncu", "3 oyuncu", "4 oyuncu"]
const ARENA_NET_KEYS := ["hackathon", "campus"]
const ARENA_LABELS := ["Hackathon Masası", "Kampüs Lab"]

var _client: NetClient
var _content: Control
var _screen := ""
var _back: Callable = Callable()
var _status_lbl: Label
var _list_box: VBoxContainer
var _name_edit: LineEdit
var _pending_join: Dictionary = {}   # {"join": id, "invite": code}
var _pending_lobby_id: String = ""
## Testler için: URL'den gelmiş gibi ?join=&invite= parametresi enjekte edilebilir.
var initial_join_params: Dictionary = {}


func _ready() -> void:
	theme = UiKit.theme()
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
	return clampf(vp.x - 64.0, 260.0, max_w)


func _form_label(txt: String, min_w := 110.0) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", 18)
	l.add_theme_color_override("font_color", Color(0.85, 0.88, 0.95))
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.custom_minimum_size = Vector2(min_w, 38)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return l


func _line_edit(placeholder: String, initial := "", max_len := 0, secret := false) -> LineEdit:
	var e := LineEdit.new()
	e.placeholder_text = placeholder
	e.text = initial
	if max_len > 0:
		e.max_length = max_len
	e.secret = secret
	e.custom_minimum_size = Vector2(0, 40)
	e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	e.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return e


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
	var col := UiKit.column(_content, w)
	col.add_theme_constant_override("separation", 10)
	col.add_child(UiKit.title("Çevrimiçi Lobiler", 30 if compact else 40))

	var form := GridContainer.new()
	form.columns = 2
	form.add_theme_constant_override("h_separation", 10)
	form.add_theme_constant_override("v_separation", 8)
	col.add_child(form)
	form.add_child(_form_label("Adın:", 62.0))
	_name_edit = _line_edit("Oyuncu adı (2-16 karakter)",
		_client.player_name if not _client.player_name.is_empty() else "Oyuncu",
		NetProtocol.MAX_NAME_LEN)
	_name_edit.text_changed.connect(func(t: String) -> void: _client.set_player_name(t))
	form.add_child(_name_edit)

	# Profil fotoğrafı satırı (lobiye girmeden önce seç/kaldır + diğerlerini gizle)
	var avatar_row := HBoxContainer.new()
	avatar_row.add_theme_constant_override("separation", 8)
	col.add_child(avatar_row)
	var av_holder := CenterContainer.new()
	av_holder.custom_minimum_size = Vector2(38, 38)
	avatar_row.add_child(av_holder)
	var clear_av_btn := UiKit.button("Kaldır", func() -> void: pass)
	clear_av_btn.pressed.connect(func() -> void:
		AvatarStore.clear_local_avatar()
		_refresh_menu_avatar(av_holder, clear_av_btn))
	clear_av_btn.custom_minimum_size = Vector2(84, 36)
	clear_av_btn.add_theme_font_size_override("font_size", 15)
	var pick_av_btn := UiKit.button("Fotoğraf Seç", func() -> void:
		AvatarStore.pick_avatar(self, func(_bytes: PackedByteArray) -> void:
			_refresh_menu_avatar(av_holder, clear_av_btn)
			_set_status("Profil fotoğrafı kaydedildi."),
			func(err_msg: String) -> void: _set_status(err_msg)))
	pick_av_btn.custom_minimum_size = Vector2(138, 36)
	pick_av_btn.add_theme_font_size_override("font_size", 15)
	avatar_row.add_child(pick_av_btn)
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
	top_btns.columns = 1 if compact else 3
	top_btns.add_theme_constant_override("h_separation", 8)
	top_btns.add_theme_constant_override("v_separation", 8)
	col.add_child(top_btns)
	for pair in [["Yenile", _refresh_lobbies], ["Lobi Oluştur", _create_screen], ["Kodla Katıl", func() -> void: _join_direct_screen("", "")]]:
		var b := UiKit.button(pair[0], pair[1])
		b.custom_minimum_size = Vector2(0, 42)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 18)
		top_btns.add_child(b)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(w, 190 if compact else 210)
	col.add_child(scroll)
	_list_box = VBoxContainer.new()
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override("separation", 6)
	scroll.add_child(_list_box)

	_status_lbl = UiKit.text(notice, 18, Color(1.0, 0.72, 0.45))
	_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_status_lbl)

	var back_btn := UiKit.button("Ana Menü", _to_main_menu)
	back_btn.custom_minimum_size = Vector2(minf(260.0, w), 44)
	back_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(back_btn)
	_refresh_lobbies()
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
		_list_box.add_child(UiKit.text("Şu an açık lobi yok. Yeni bir lobi oluşturabilirsin!", 18, Color(0.65, 0.7, 0.8)))
		_set_status("")
		return
	_set_status("")
	for lob: Dictionary in lobbies:
		var locked := bool(lob.get("has_password", false)) or str(lob.get("visibility", "public")) == "private"
		var lock_txt := "[Kilitli] " if locked else ""
		var state_txt := "Oyunda" if str(lob.get("state", "waiting")) == "playing" else "Bekliyor"
		var label := "%s%s  (%d/%d) · %s" % [
			lock_txt,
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
		btn.custom_minimum_size = Vector2(0, 44)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		btn.add_theme_font_size_override("font_size", 18)
		btn.disabled = str(lob.get("state", "waiting")) == "playing" or int(lob.get("players", 0)) >= int(lob.get("max_players", 4))
		_list_box.add_child(btn)
	if get_viewport() != null and get_viewport().gui_get_focus_owner() == null:
		UiKit.focus_first(_content)


# ---------------------------------------------------------------- lobi oluştur

func _create_screen() -> void:
	_clear("create", _browser_screen)
	var w := _col_width(640.0)
	var compact := _vp_size().x < 600.0
	var col := UiKit.column(_content, w)
	col.add_theme_constant_override("separation", 8)
	col.add_child(UiKit.title("Lobi Oluştur", 30 if compact else 38))

	var form := GridContainer.new()
	form.columns = 2
	form.add_theme_constant_override("h_separation", 10)
	form.add_theme_constant_override("v_separation", 8)
	col.add_child(form)

	form.add_child(_form_label("Lobi adı:", 92.0))
	var lobby_name := _line_edit("Lobi adı (en fazla 24 karakter)",
		(_client.player_name if not _client.player_name.is_empty() else "GDG") + " Odası",
		NetProtocol.MAX_LOBBY_NAME_LEN)
	form.add_child(lobby_name)

	var pw_lbl := _form_label("Parola:", 92.0)
	pw_lbl.visible = false
	form.add_child(pw_lbl)
	var pw_edit := _line_edit("Lobi parolası", "", 0, true)
	pw_edit.visible = false
	form.add_child(pw_edit)

	var vis_row := UiKit.CycleRow.new("Gizlilik", VISIBILITY_OPTIONS, 0)
	vis_row.custom_minimum_size = Vector2(0, 44)
	col.add_child(vis_row)

	var listed_chk := CheckButton.new()
	listed_chk.text = "Lobi listesinde görünsün"
	listed_chk.button_pressed = true
	listed_chk.focus_entered.connect(Audio.ui_move)
	col.add_child(listed_chk)

	vis_row.changed.connect(func(idx: int) -> void:
		pw_lbl.visible = (idx == 1)
		pw_edit.visible = (idx == 1)
		if idx == 2:
			listed_chk.button_pressed = false)

	var max_row := UiKit.CycleRow.new("Oyuncu sayısı", MAX_PLAYER_OPTIONS, 2)
	max_row.custom_minimum_size = Vector2(0, 44)
	col.add_child(max_row)

	var arena_row := UiKit.CycleRow.new("Arena", ARENA_LABELS, 0)
	arena_row.custom_minimum_size = Vector2(0, 44)
	col.add_child(arena_row)

	var bots_chk := CheckButton.new()
	bots_chk.text = "Boş slotları botlarla doldur"
	bots_chk.button_pressed = true
	bots_chk.focus_entered.connect(Audio.ui_move)
	col.add_child(bots_chk)

	_status_lbl = UiKit.text("", 18, Color(1.0, 0.65, 0.45))
	_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_status_lbl)

	var create_btn := UiKit.button("Oluştur ve Gir", func() -> void:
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
		}))
	create_btn.custom_minimum_size = Vector2(0, 46)
	col.add_child(create_btn)

	var back_btn := UiKit.button("Geri", _browser_screen)
	back_btn.custom_minimum_size = Vector2(0, 44)
	col.add_child(back_btn)
	UiKit.focus_first(_content)


# ---------------------------------------------------------------- parola / davet ile katıl

func _password_screen(lobby_id: String, lobby_name: String, notice := "") -> void:
	_clear("password", _browser_screen)
	_pending_lobby_id = lobby_id
	var w := _col_width(540.0)
	var col := UiKit.column(_content, w)
	col.add_child(UiKit.title("Parola Gerekli", 36))
	col.add_child(UiKit.text("Lobi: " + lobby_name, 20))
	var pw_edit := _line_edit("Parola", "", 0, true)
	col.add_child(pw_edit)
	_status_lbl = UiKit.text(notice, 18, Color(1.0, 0.65, 0.45))
	_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_status_lbl)
	var join_btn := UiKit.button("Katıl", func() -> void:
		if not _ensure_valid_name():
			return
		_set_status("Bağlanılıyor...")
		_client.connect_lobby(lobby_id, pw_edit.text))
	join_btn.custom_minimum_size = Vector2(0, 46)
	col.add_child(join_btn)
	var back_btn := UiKit.button("Lobilere dön", _browser_screen)
	back_btn.custom_minimum_size = Vector2(0, 44)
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
		NetProtocol.MAX_NAME_LEN)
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
		id_edit = _line_edit("Lobi ID veya davet linki", lobby_id)
		form.add_child(id_edit)

		form.add_child(_form_label("Davet:", 96.0))
		inv_edit = _line_edit("Davet kodu (varsa)", invite_code)
		form.add_child(inv_edit)

		form.add_child(_form_label("Parola:", 96.0))
		pw_edit = _line_edit("Parola (varsa)", "", 0, true)
		form.add_child(pw_edit)

	_status_lbl = UiKit.text("", 18, Color(1.0, 0.65, 0.45))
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
	join_btn.custom_minimum_size = Vector2(0, 46)
	col.add_child(join_btn)

	var back_btn := UiKit.button("Lobilere dön", _browser_screen)
	back_btn.custom_minimum_size = Vector2(0, 44)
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
