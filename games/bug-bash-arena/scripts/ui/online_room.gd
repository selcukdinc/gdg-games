## Çevrimiçi bekleme odası UI (UiKit + tema). Sözleşme: docs/NETWORK.md §4, §6, §7.
## Oyuncular, renkli ping (≤80 yeşil ≤160 sarı üstü kırmızı), hazır, ev sahibi başlat/at, davet linki kopyala, emoji.
class_name OnlineRoom
extends Control

signal left_room(notice: String)

const SLOT_COLORS := [Color("#4285F4"), Color("#EA4335"), Color("#FBBC04"), Color("#34A853")]

var _client: NetClient
var _lobby: Dictionary = {}
var _ready_on := false
var _title_lbl: Label
var _meta_lbl: Label
var _status_lbl: Label
var _players_box: VBoxContainer
var _ready_btn: Button
var _start_btn: Button
var _copy_btn: Button
var _slot_emoji_labels: Dictionary = {}   # slot -> {label: Label, hide_at: float}


func setup(client: NetClient, initial_lobby: Dictionary, notice := "") -> void:
	_client = client
	_lobby = initial_lobby
	theme = UiKit.theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build()
	if not notice.is_empty():
		_status_lbl.text = notice
	_refresh()
	_client.lobby_updated.connect(_on_lobby_updated)
	_client.emoji_received.connect(_on_emoji_received)
	_client.match_started.connect(_on_match_started)
	_client.ws_disconnected.connect(_on_disconnected)
	_client.server_error.connect(_on_server_error)
	_client.match_ended_net.connect(_on_net_ended)


func _build() -> void:
	var col := UiKit.column(self, 680)
	_title_lbl = UiKit.title("Bekleme Odası", 44)
	col.add_child(_title_lbl)

	_meta_lbl = UiKit.text("", 20, Color(0.65, 0.72, 0.84))
	_meta_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_meta_lbl)

	_players_box = VBoxContainer.new()
	_players_box.add_theme_constant_override("separation", 8)
	col.add_child(_players_box)

	# Bekleme odasında hızlı emoji şeridi
	var emoji_row := HBoxContainer.new()
	emoji_row.alignment = BoxContainer.ALIGNMENT_CENTER
	emoji_row.add_theme_constant_override("separation", 6)
	col.add_child(emoji_row)
	for i in mini(6, NetProtocol.EMOJIS.size()):
		var e: Dictionary = NetProtocol.EMOJIS[i]
		var k := str(e["k"])
		var eb := Button.new()
		eb.custom_minimum_size = Vector2(88, 40)
		var tex := UiKit.tex("res://assets/ui/emoji/%s.png" % k)
		if tex:
			eb.icon = tex
			eb.expand_icon = true
			eb.tooltip_text = str(e["label"])
		else:
			eb.text = str(e["label"])
			eb.add_theme_font_size_override("font_size", 14)
		eb.pressed.connect(func() -> void: _client.send_emoji(k))
		emoji_row.add_child(eb)

	_status_lbl = UiKit.text("", 20, Color(1.0, 0.72, 0.45))
	_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_status_lbl)

	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override("separation", 12)
	col.add_child(actions)

	_ready_btn = UiKit.button("Hazır", _toggle_ready)
	_ready_btn.custom_minimum_size = Vector2(200, 52)
	actions.add_child(_ready_btn)

	_copy_btn = UiKit.button("Davet linkini kopyala", _copy_invite)
	_copy_btn.custom_minimum_size = Vector2(250, 52)
	actions.add_child(_copy_btn)

	_start_btn = UiKit.button("Maçı Başlat", _start_match)
	_start_btn.custom_minimum_size = Vector2(200, 52)
	actions.add_child(_start_btn)

	var leave_btn := UiKit.button("Odadan Ayrıl", _leave)
	leave_btn.custom_minimum_size = Vector2(260, 48)
	col.add_child(leave_btn)


func _refresh() -> void:
	if _lobby.is_empty():
		return
	_title_lbl.text = str(_lobby.get("name", "Bekleme Odası"))
	var arena_local := NetProtocol.net_arena_to_local(str(_lobby.get("arena", "hackathon")))
	var arena_label := str(MatchSetup.ARENAS.get(arena_local, arena_local))
	var vis_txt := "Özel" if str(_lobby.get("visibility", "public")) == "private" else "Herkese açık"
	var bot_txt := "Bot doldur: Açık" if bool(_lobby.get("fill_bots", true)) else "Bot doldur: Kapalı"
	_meta_lbl.text = "%s · %s · En fazla %d oyuncu · %s" % [arena_label, vis_txt, int(_lobby.get("max_players", 4)), bot_txt]

	for c in _players_box.get_children():
		c.queue_free()
	_slot_emoji_labels.clear()

	var players: Array = _lobby.get("players", [])
	var max_p := int(_lobby.get("max_players", 4))
	var by_slot := {}
	for p: Dictionary in players:
		by_slot[int(p.get("slot", 0))] = p

	for s in max_p:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		_players_box.add_child(row)

		var badge := UiKit.badge(s, 32)
		if badge:
			row.add_child(badge)

		if by_slot.has(s):
			var p: Dictionary = by_slot[s]
			var pname := str(p.get("name", "Oyuncu"))
			if bool(p.get("host", false)):
				pname += " [Ev Sahibi]"
			if s == _client.my_slot:
				pname += " (Sen)"
			var name_l := UiKit.text(pname, 22, SLOT_COLORS[s % SLOT_COLORS.size()])
			name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(name_l)

			var ready_l := UiKit.text("Hazır" if bool(p.get("ready", false)) else "Bekliyor", 18,
				Color("#34A853") if bool(p.get("ready", false)) else Color(0.65, 0.7, 0.8))
			row.add_child(ready_l)

			var ms := int(p.get("ping_ms", 0))
			var ping_l := UiKit.text("%d ms" % ms, 18, NetProtocol.ping_color(ms))
			ping_l.custom_minimum_size = Vector2(76, 0)
			ping_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			row.add_child(ping_l)

			var em_l := UiKit.text("", 18, Color("#7ee0ff"))
			em_l.custom_minimum_size = Vector2(72, 0)
			row.add_child(em_l)
			_slot_emoji_labels[s] = {"label": em_l, "hide_at": 0.0}

			if _client.is_host and s != _client.my_slot:
				var kick_btn := Button.new()
				kick_btn.text = "At"
				kick_btn.custom_minimum_size = Vector2(56, 36)
				kick_btn.pressed.connect(func() -> void: _client.send_kick(s))
				row.add_child(kick_btn)
		else:
			var empty_txt := "Bot slotu" if bool(_lobby.get("fill_bots", true)) else "Boş slot"
			var empty_l := UiKit.text(empty_txt, 20, Color(0.5, 0.55, 0.65))
			empty_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(empty_l)

	var can_start := _client.is_host and (players.size() >= 2 or (players.size() >= 1 and bool(_lobby.get("fill_bots", true))))
	_start_btn.visible = _client.is_host
	_start_btn.disabled = not can_start
	_copy_btn.visible = _lobby.has("invite_url") and not str(_lobby.get("invite_url", "")).is_empty()
	_ready_btn.text = "Hazır Değil" if _ready_on else "Hazır"


func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	for s in _slot_emoji_labels.keys():
		var info: Dictionary = _slot_emoji_labels[s]
		if float(info["hide_at"]) > 0.0 and now >= float(info["hide_at"]):
			var l: Label = info["label"]
			if is_instance_valid(l):
				l.text = ""
			info["hide_at"] = 0.0


func _toggle_ready() -> void:
	_ready_on = not _ready_on
	_client.send_ready(_ready_on)
	_ready_btn.text = "Hazır Değil" if _ready_on else "Hazır"


func _start_match() -> void:
	_status_lbl.text = "Maç başlatılıyor..."
	_client.send_start()


func _copy_invite() -> void:
	var url := str(_lobby.get("invite_url", ""))
	if url.is_empty():
		return
	if OS.has_feature("web"):
		var escaped := url.replace("\\", "\\\\").replace("'", "\\'")
		JavaScriptBridge.eval("if (navigator.clipboard) navigator.clipboard.writeText('%s');" % escaped, true)
	else:
		DisplayServer.clipboard_set(url)
	_status_lbl.text = "Davet linki kopyalandı!"


func _leave() -> void:
	_client.disconnect_ws(true)
	left_room.emit("")


func _on_lobby_updated(lobby: Dictionary) -> void:
	_lobby = lobby
	_refresh()


func _on_emoji_received(slot: int, key: String) -> void:
	if _slot_emoji_labels.has(slot):
		var info: Dictionary = _slot_emoji_labels[slot]
		var l: Label = info["label"]
		if is_instance_valid(l):
			l.text = NetProtocol.emoji_label(key)
		info["hide_at"] = Time.get_ticks_msec() / 1000.0 + 1.5


func _on_match_started(start_msg: Dictionary) -> void:
	OnlineSession.begin_match(_client, start_msg)
	get_tree().change_scene_to_file("res://scenes/match.tscn")


func _on_disconnected(_code: int, reason: String) -> void:
	var msg := "Bağlantı koptu."
	if not reason.is_empty():
		msg += " " + reason
	left_room.emit(msg)


func _on_server_error(code: String, msg: String) -> void:
	if code == "desync":
		_status_lbl.text = "Senkron bozuldu."
	else:
		_status_lbl.text = msg


func _on_net_ended(reason: String) -> void:
	var msg := "Ev sahibi tarafından odadan çıkarıldın." if reason == "kicked" else ("Oda kapandı: " + reason)
	left_room.emit(msg)


func _exit_tree() -> void:
	if is_instance_valid(_client):
		if _client.lobby_updated.is_connected(_on_lobby_updated):
			_client.lobby_updated.disconnect(_on_lobby_updated)
		if _client.emoji_received.is_connected(_on_emoji_received):
			_client.emoji_received.disconnect(_on_emoji_received)
		if _client.match_started.is_connected(_on_match_started):
			_client.match_started.disconnect(_on_match_started)
		if _client.ws_disconnected.is_connected(_on_disconnected):
			_client.ws_disconnected.disconnect(_on_disconnected)
		if _client.server_error.is_connected(_on_server_error):
			_client.server_error.disconnect(_on_server_error)
		if _client.match_ended_net.is_connected(_on_net_ended):
			_client.match_ended_net.disconnect(_on_net_ended)
