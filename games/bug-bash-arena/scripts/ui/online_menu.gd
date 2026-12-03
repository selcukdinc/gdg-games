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


func _ready() -> void:
	theme = UiKit.theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.06, 0.09)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	_content = Control.new()
	_content.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_content)

	_client = OnlineSession.ensure_client(get_tree())
	_client.lobbies_listed.connect(_on_lobbies_listed)
	_client.lobby_created.connect(_on_lobby_created)
	_client.http_error.connect(_on_http_error)
	_client.welcome_received.connect(_on_welcome_received)
	_client.server_error.connect(_on_server_error)
	_client.ws_disconnected.connect(_on_ws_disconnected)

	if OnlineSession.return_to_room and _client.is_ws_open() and not _client.current_lobby.is_empty():
		var notice := OnlineSession.status_notice
		OnlineSession.return_to_room = false
		OnlineSession.status_notice = ""
		_open_room(_client.current_lobby, notice)
		return

	_pending_join = NetProtocol.get_web_join_params()
	if not _pending_join.is_empty():
		_join_direct_screen(str(_pending_join["join"]), str(_pending_join.get("invite", "")))
	else:
		_browser_screen()


func current_screen() -> String:
	return _screen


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
	var col := UiKit.column(_content, 680)
	col.add_child(UiKit.title("Çevrimiçi Lobiler", 44))

	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 10)
	col.add_child(name_row)
	name_row.add_child(UiKit.text("Adın:", 22))
	_name_edit = LineEdit.new()
	_name_edit.placeholder_text = "Oyuncu adı (2-16 karakter)"
	_name_edit.max_length = NetProtocol.MAX_NAME_LEN
	_name_edit.text = _client.player_name if not _client.player_name.is_empty() else "Oyuncu"
	_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_edit.text_changed.connect(func(t: String) -> void: _client.set_player_name(t))
	name_row.add_child(_name_edit)

	var top_btns := HBoxContainer.new()
	top_btns.alignment = BoxContainer.ALIGNMENT_CENTER
	top_btns.add_theme_constant_override("separation", 10)
	col.add_child(top_btns)
	var refresh_b := UiKit.button("Yenile", _refresh_lobbies)
	refresh_b.custom_minimum_size = Vector2(180, 48)
	top_btns.add_child(refresh_b)
	var create_b := UiKit.button("Lobi Oluştur", _create_screen)
	create_b.custom_minimum_size = Vector2(210, 48)
	top_btns.add_child(create_b)
	var code_b := UiKit.button("Kodla Katıl", func() -> void: _join_direct_screen("", ""))
	code_b.custom_minimum_size = Vector2(190, 48)
	top_btns.add_child(code_b)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(640, 220)
	col.add_child(scroll)
	_list_box = VBoxContainer.new()
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override("separation", 8)
	scroll.add_child(_list_box)

	_status_lbl = UiKit.text(notice, 20, Color(1.0, 0.72, 0.45))
	_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_status_lbl)

	col.add_child(UiKit.button("Ana Menü", _to_main_menu))
	_refresh_lobbies()
	UiKit.focus_first(_content)


func _refresh_lobbies() -> void:
	_set_status("Lobiler yükleniyor...")
	_client.fetch_lobbies()


func _on_lobbies_listed(lobbies: Array) -> void:
	if _screen != "browser" or not is_instance_valid(_list_box):
		return
	for c in _list_box.get_children():
		c.queue_free()
	if lobbies.is_empty():
		_list_box.add_child(UiKit.text("Şu an açık lobi yok. Yeni bir lobi oluşturabilirsin!", 20, Color(0.65, 0.7, 0.8)))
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
		btn.custom_minimum_size = Vector2(600, 48)
		btn.disabled = str(lob.get("state", "waiting")) == "playing" or int(lob.get("players", 0)) >= int(lob.get("max_players", 4))
		_list_box.add_child(btn)


# ---------------------------------------------------------------- lobi oluştur

func _create_screen() -> void:
	_clear("create", _browser_screen)
	var col := UiKit.column(_content, 640)
	col.add_child(UiKit.title("Lobi Oluştur", 44))

	var lobby_name := LineEdit.new()
	lobby_name.placeholder_text = "Lobi adı (en fazla 24 karakter)"
	lobby_name.max_length = NetProtocol.MAX_LOBBY_NAME_LEN
	lobby_name.text = (_client.player_name if not _client.player_name.is_empty() else "GDG") + " Odası"
	col.add_child(lobby_name)

	var vis_row := UiKit.CycleRow.new("Gizlilik", VISIBILITY_OPTIONS, 0)
	col.add_child(vis_row)

	var pw_edit := LineEdit.new()
	pw_edit.placeholder_text = "Lobi parolası"
	pw_edit.secret = true
	pw_edit.visible = false
	col.add_child(pw_edit)

	var listed_chk := CheckButton.new()
	listed_chk.text = "Lobi listesinde görünsün"
	listed_chk.button_pressed = true
	col.add_child(listed_chk)

	vis_row.changed.connect(func(idx: int) -> void:
		pw_edit.visible = (idx == 1)
		if idx == 2:
			listed_chk.button_pressed = false)

	var max_row := UiKit.CycleRow.new("Oyuncu sayısı", MAX_PLAYER_OPTIONS, 2)
	col.add_child(max_row)

	var arena_row := UiKit.CycleRow.new("Arena", ARENA_LABELS, 0)
	col.add_child(arena_row)

	var bots_chk := CheckButton.new()
	bots_chk.text = "Boş slotları botlarla doldur"
	bots_chk.button_pressed = true
	col.add_child(bots_chk)

	_status_lbl = UiKit.text("", 20, Color(1.0, 0.65, 0.45))
	_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_status_lbl)

	col.add_child(UiKit.button("Oluştur ve Gir", func() -> void:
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
		})))
	col.add_child(UiKit.button("Geri", _browser_screen))
	UiKit.focus_first(_content)


# ---------------------------------------------------------------- parola / davet ile katıl

func _password_screen(lobby_id: String, lobby_name: String) -> void:
	_clear("password", _browser_screen)
	var col := UiKit.column(_content, 540)
	col.add_child(UiKit.title("Parola Gerekli", 42))
	col.add_child(UiKit.text("Lobi: " + lobby_name, 22))
	var pw_edit := LineEdit.new()
	pw_edit.placeholder_text = "Parola"
	pw_edit.secret = true
	col.add_child(pw_edit)
	_status_lbl = UiKit.text("", 20, Color(1.0, 0.65, 0.45))
	_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_status_lbl)
	col.add_child(UiKit.button("Katıl", func() -> void:
		_set_status("Bağlanılıyor...")
		_client.connect_lobby(lobby_id, pw_edit.text)))
	col.add_child(UiKit.button("Geri", _browser_screen))
	UiKit.focus_first(_content)


func _join_direct_screen(lobby_id: String, invite_code: String) -> void:
	_clear("join_direct", _browser_screen)
	var col := UiKit.column(_content, 580)
	col.add_child(UiKit.title("Lobiye Katıl", 44))

	_name_edit = LineEdit.new()
	_name_edit.placeholder_text = "Oyuncu adın (2-16 karakter)"
	_name_edit.max_length = NetProtocol.MAX_NAME_LEN
	_name_edit.text = _client.player_name if not _client.player_name.is_empty() else "Oyuncu"
	col.add_child(_name_edit)

	var id_edit := LineEdit.new()
	id_edit.placeholder_text = "Lobi ID"
	id_edit.text = lobby_id
	col.add_child(id_edit)

	var inv_edit := LineEdit.new()
	inv_edit.placeholder_text = "Davet kodu (varsa)"
	inv_edit.text = invite_code
	col.add_child(inv_edit)

	var pw_edit := LineEdit.new()
	pw_edit.placeholder_text = "Parola (varsa)"
	pw_edit.secret = true
	col.add_child(pw_edit)

	_status_lbl = UiKit.text("", 20, Color(1.0, 0.65, 0.45))
	_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_status_lbl)

	col.add_child(UiKit.button("Katıl", func() -> void:
		if not _ensure_valid_name():
			return
		var lid := id_edit.text.strip_edges()
		if lid.is_empty():
			_set_status("Lobi ID gerekli.")
			return
		_set_status("Bağlanılıyor...")
		_client.connect_lobby(lid, pw_edit.text, inv_edit.text.strip_edges())))
	col.add_child(UiKit.button("Lobi Listesi", _browser_screen))
	UiKit.focus_first(_content)


# ---------------------------------------------------------------- bekleme odası

func _open_room(lobby: Dictionary, notice := "") -> void:
	_clear("room", Callable())
	var room := OnlineRoom.new()
	_content.add_child(room)
	room.setup(_client, lobby, notice)
	room.left_room.connect(func(msg: String) -> void:
		_browser_screen(msg))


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
	_open_room(lobby)


func _on_http_error(_code: int, msg: String) -> void:
	_set_status(msg)


func _on_server_error(code: String, msg: String) -> void:
	if _screen == "room":
		return
	if code == "bad_password":
		_set_status("Parola veya davet kodu hatalı.")
	elif code == "full":
		_set_status("Lobi dolu veya maç başladı.")
	elif code == "not_found":
		_set_status("Lobi bulunamadı.")
	elif code == "desync":
		_set_status("Senkron bozuldu.")
	else:
		_set_status(msg)


func _on_ws_disconnected(_code: int, reason: String) -> void:
	if _screen == "room":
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
		if _client.ws_disconnected.is_connected(_on_ws_disconnected):
			_client.ws_disconnected.disconnect(_on_ws_disconnected)
