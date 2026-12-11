## Çevrimiçi maç HUD katmanı: oyuncu ping'leri, emoji gönderme (1-8 + dokunmatik ızgara),
## karakter üstü emoji balonu (1.5 sn yükselip söner), yeniden bağlanma, bağlantı kopma ve desync mesajları.
## hud.gd'ye dokunmadan çalışır; yalnız çevrimiçi maçta ArenaView tarafından eklenir.
class_name OnlineHud
extends CanvasLayer

const BUBBLE_DURATION := 1.5
const EMOJI_COOLDOWN := 1.0
const SLOT_COLORS := [Color("#4285F4"), Color("#EA4335"), Color("#FBBC04"), Color("#34A853")]
## TouchControls duraklat düğmesi: (vp.x - 76, 150), boyut 60×60. Emoji düğmesi hemen solunda durur.
const EMOJI_BTN_SIZE := Vector2(48.0, 46.0)
const EMOJI_BTN_SIZE_MOBILE := Vector2(56.0, 52.0)
## v1.2.1: emoji düğmesi süre hapının sağında (sağ kenardaki perk açıklamalarıyla çakışmasın)
const TIMER_HALF_W := 78.0

var _client: NetClient
var _view: ArenaView
var _state: GameState
var _root: Control
var _ping_bar: HBoxContainer
var _ping_labels: Dictionary = {}   # slot -> Label
var _emoji_btn: Button
var _emoji_grid: PanelContainer
var _bubble_layer: Control
var _bubbles: Array = []            # {node: Control, slot: int, age: float}
var _reconnect_banner: PanelContainer
var _reconnect_lbl: Label
var _modal: Control
var _last_emoji_sent := -10.0
var _names_by_slot: Dictionary = {}
var _was_reconnecting := false
var _rematch_voters: Array = []
var _my_rematch := false
var _rematch_lbl: Label = null
var _rematch_btn: Button = null
var _restart_btn: Button = null


func setup(view: ArenaView, state: GameState, client: NetClient, start_msg: Dictionary) -> void:
	_view = view
	_state = state
	_client = client
	layer = 25
	process_mode = Node.PROCESS_MODE_ALWAYS
	for entry: Dictionary in start_msg.get("slots", []):
		_names_by_slot[int(entry.get("slot", 0))] = str(entry.get("name", "P%d" % (int(entry.get("slot", 0)) + 1)))
	_build()
	if is_instance_valid(_view) and _view.command_source is CommandSource.Online:
		var touch := _view.get_node_or_null("Touch")
		if touch != null and touch.has_method("set_slot"):
			touch.call("set_slot", (_view.command_source as CommandSource.Online).local_input_slot)
	_refresh_pings(client.current_lobby)
	if get_viewport() != null:
		get_viewport().size_changed.connect(_layout)
	client.lobby_updated.connect(_on_lobby_updated)
	client.emoji_received.connect(_on_emoji_received)
	client.player_left.connect(_on_player_left)
	client.ws_connected.connect(_on_reconnected)
	client.ws_reconnecting.connect(_on_reconnecting)
	client.ws_disconnected.connect(_on_disconnected)
	client.server_error.connect(_on_server_error)
	client.match_ended_net.connect(_on_net_ended)
	client.rematch_updated.connect(_on_rematch_updated)
	client.match_started.connect(_on_rematch_started)
	state.match_ended.connect(_on_local_match_ended)
	if OnlineSession.match_channel != null:
		OnlineSession.match_channel.match_aborted.connect(_on_p2p_aborted)
		OnlineSession.match_channel.player_left.connect(_on_player_left)


func _build() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = UiKit.theme()
	add_child(_root)

	_bubble_layer = Control.new()
	_bubble_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bubble_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_bubble_layer)

	# Üst orta altında her oyuncunun ping şeridi
	var bar_panel := PanelContainer.new()
	bar_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	bar_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	bar_panel.position.y = 48
	bar_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(bar_panel)

	_ping_bar = HBoxContainer.new()
	_ping_bar.add_theme_constant_override("separation", 14)
	_ping_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_panel.add_child(_ping_bar)

	# v1.2 / LAN: maçın bağlantı türü (LAN / P2P / Cloudflare Sunucu) şeridin başında
	var ch := OnlineSession.match_channel
	var start_mode := str(OnlineSession.start_msg.get("mode", "relay"))
	var is_lan := start_mode == "lan" and ch != null and ch.kind() in ["host", "guest"]
	var p2p := (not is_lan) and ch != null and ch.kind() in ["host", "guest"]
	var mode_l := Label.new()
	mode_l.name = "NetMode"
	if is_lan:
		mode_l.text = "LAN"
		mode_l.tooltip_text = "Yerel ağ (LAN) doğrudan bağlantı"
		mode_l.add_theme_color_override("font_color", Color("#4DD0E1"))
	elif p2p:
		mode_l.text = "P2P"
		mode_l.tooltip_text = "Ev sahibine doğrudan bağlantı"
		mode_l.add_theme_color_override("font_color", Color("#63D47F"))
	else:
		mode_l.text = "Sunucu"
		mode_l.tooltip_text = "Cloudflare sunucusu üzerinden"
		mode_l.add_theme_color_override("font_color", Color(0.72, 0.80, 0.95))
	mode_l.add_theme_font_size_override("font_size", 16)
	mode_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ping_bar.add_child(mode_l)
	_mode_lbl = mode_l

	for p: PlayerState in _state.players():
		var item := HBoxContainer.new()
		item.add_theme_constant_override("separation", 5)
		item.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var av := AvatarStore.avatar_or_badge(p.id, _client.avatars.get(p.id), 22, p.id == _client.my_slot)
		av.mouse_filter = Control.MOUSE_FILTER_IGNORE
		item.add_child(av)
		var l := Label.new()
		l.add_theme_font_size_override("font_size", 16)
		var pname: String = _names_by_slot.get(p.id, "P%d" % (p.id + 1))
		l.text = "%s: -- ms" % pname
		l.add_theme_color_override("font_color", SLOT_COLORS[p.id % SLOT_COLORS.size()])
		item.add_child(l)
		_ping_bar.add_child(item)
		_ping_labels[p.id] = l

	# Sağ üstte emoji düğmesi (TouchControls duraklat düğmesinin hemen solunda, çakışmaz)
	_emoji_btn = Button.new()
	_emoji_btn.name = "EmojiButton"
	_emoji_btn.tooltip_text = "Emoji gönder"
	_emoji_btn.icon = _emoji_texture("dash_happy")
	_emoji_btn.expand_icon = true
	_emoji_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_emoji_btn.focus_mode = Control.FOCUS_NONE
	var pill := UiKit.box_style(Color(0.07, 0.09, 0.15, 0.86), Color(1, 1, 1, 0.16), 2, 14, 6, 6, 6)
	var pill_hover := UiKit.box_style(Color(0.13, 0.16, 0.26, 0.92), Color(1, 1, 1, 0.30), 2, 14, 6, 6, 6)
	for st in ["normal", "focus"]:
		_emoji_btn.add_theme_stylebox_override(st, pill)
	for st in ["hover", "pressed"]:
		_emoji_btn.add_theme_stylebox_override(st, pill_hover)
	_emoji_btn.custom_minimum_size = EMOJI_BTN_SIZE
	_emoji_btn.size = EMOJI_BTN_SIZE
	_emoji_btn.pressed.connect(_toggle_emoji_grid)
	_root.add_child(_emoji_btn)

	_emoji_grid = PanelContainer.new()
	_emoji_grid.visible = false
	_root.add_child(_emoji_grid)

	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	_emoji_grid.add_child(grid)

	for i in NetProtocol.EMOJIS.size():
		var e: Dictionary = NetProtocol.EMOJIS[i]
		var k := str(e["k"])
		var b := Button.new()
		b.custom_minimum_size = Vector2(64, 50)
		var tex := _emoji_texture(k)
		if tex:
			b.icon = tex
			b.expand_icon = true
			b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
			b.tooltip_text = str(e["label"])
		else:
			b.text = str(e["label"])
			b.add_theme_font_size_override("font_size", 13)
		b.pressed.connect(func() -> void:
			_send_emoji(k)
			_emoji_grid.visible = false)
		grid.add_child(b)

	# Yeniden bağlanma üst şeridi (3 deneme süresince)
	_reconnect_banner = PanelContainer.new()
	_reconnect_banner.visible = false
	_reconnect_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_reconnect_banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_reconnect_banner.position.y = 92
	_reconnect_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_reconnect_banner)
	_reconnect_lbl = Label.new()
	_reconnect_lbl.add_theme_font_size_override("font_size", 18)
	_reconnect_lbl.add_theme_color_override("font_color", Color("#FBBC04"))
	_reconnect_banner.add_child(_reconnect_lbl)

	_layout()


func _is_mobile_hud() -> bool:
	var vp := get_viewport().get_visible_rect().size if get_viewport() != null else Vector2(1280.0, 720.0)
	if DisplayServer.is_touchscreen_available() or OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios"):
		return true
	return vp.y >= 780.0 or (vp.x / maxf(vp.y, 1.0)) >= 1.95


func _layout() -> void:
	if _emoji_btn == null:
		return
	var vp := get_viewport().get_visible_rect().size if get_viewport() != null else Vector2(1280.0, 720.0)
	if vp.x <= 0.0:
		vp = Vector2(1280.0, 720.0)
	var mobile := _is_mobile_hud()
	var btn_sz := EMOJI_BTN_SIZE_MOBILE if mobile else EMOJI_BTN_SIZE
	_emoji_btn.custom_minimum_size = btn_sz
	_emoji_btn.size = btn_sz
	_emoji_btn.position = Vector2(vp.x * 0.5 + TIMER_HALF_W, 8.0)
	var cell_sz := Vector2(84, 68) if mobile else Vector2(64, 50)
	for child in _emoji_grid.get_children():
		if child is GridContainer:
			for b in child.get_children():
				if b is Button:
					(b as Button).custom_minimum_size = cell_sz
	var grid_w := 390.0 if mobile else 310.0
	var gx := _emoji_btn.position.x + btn_sz.x - grid_w
	_emoji_grid.position = Vector2(clampf(gx, 8.0, maxf(8.0, vp.x - grid_w - 8.0)), _emoji_btn.position.y + btn_sz.y + 52.0)
	for l in _ping_labels.values():
		if is_instance_valid(l):
			(l as Label).add_theme_font_size_override("font_size", 22 if mobile else 16)


func emoji_button_rect() -> Rect2:
	return Rect2(_emoji_btn.position, _emoji_btn.size) if _emoji_btn else Rect2()


func _emoji_texture(key: String) -> Texture2D:
	return UiKit.tex("res://assets/ui/emoji/%s.png" % key)


func _toggle_emoji_grid() -> void:
	_emoji_grid.visible = not _emoji_grid.visible


func _send_emoji(key: String) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if now - _last_emoji_sent < EMOJI_COOLDOWN:
		return
	_last_emoji_sent = now
	if is_instance_valid(_client):
		_client.send_emoji(key)


func _unhandled_input(event: InputEvent) -> void:
	if _modal != null:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var kc: int = event.keycode
		if kc >= KEY_1 and kc <= KEY_8:
			var idx := kc - KEY_1
			if idx < NetProtocol.EMOJIS.size():
				_send_emoji(str(NetProtocol.EMOJIS[idx]["k"]))
				get_viewport().set_input_as_handled()


var _ping_refresh_t := 0.0
var _mode_lbl: Label


## P2P bağlantının gerçek yolu (tarayıcı getStats): doğrudan (yerel/NAT) ya da Cloudflare TURN aktarması.
static func rtc_route() -> Dictionary:
	if not OS.has_feature("web"):
		return {}
	var raw = JavaScriptBridge.eval("window.gdgRtcRoute ? JSON.stringify(window.gdgRtcRoute()) : ''", true)
	if raw == null or str(raw).is_empty():
		return {}
	var d = JSON.parse_string(str(raw))
	return d if d is Dictionary else {}


func _refresh_route() -> void:
	if _mode_lbl == null or not _mode_lbl.text.begins_with("P2P"):
		return
	var r := rtc_route()
	var typ := str(r.get("type", ""))
	if typ == "relay":
		_mode_lbl.text = "P2P (TURN)"
		_mode_lbl.tooltip_text = "Doğrudan yol kurulamadı; trafik Cloudflare TURN aktarıcısından geçiyor"
	elif typ != "":
		_mode_lbl.text = "P2P"
		_mode_lbl.tooltip_text = "Ev sahibine doğrudan bağlantı (%s)" % typ


func _process(delta: float) -> void:
	_update_host_wait()
	_ping_refresh_t += delta
	if _ping_refresh_t >= 1.0 and _client != null:
		_ping_refresh_t = 0.0
		_refresh_pings(_client.current_lobby)
		_refresh_route()
	var alive_bubbles: Array = []
	for b: Dictionary in _bubbles:
		b["age"] = float(b["age"]) + delta
		var age: float = b["age"]
		var node: Control = b["node"]
		if age >= BUBBLE_DURATION or not is_instance_valid(node):
			if is_instance_valid(node):
				node.queue_free()
			continue
		var slot: int = int(b["slot"])
		var visible_in_dark := true
		if is_instance_valid(_view) and _view.has_method("is_player_visible_in_view"):
			visible_in_dark = bool(_view.call("is_player_visible_in_view", slot))
		node.visible = visible_in_dark
		var screen_pos := _player_screen_pos(slot)
		var t := age / BUBBLE_DURATION
		node.position = screen_pos + Vector2(-node.size.x * 0.5, -56.0 - 48.0 * t)
		node.modulate.a = clampf(1.0 - maxf(0.0, (t - 0.6) / 0.4), 0.0, 1.0)
		alive_bubbles.append(b)
	_bubbles = alive_bubbles


func _player_screen_pos(slot: int) -> Vector2:
	if is_instance_valid(_view) and is_instance_valid(_view.camera) and _state != null:
		var players := _state.players()
		if slot >= 0 and slot < players.size():
			var p: PlayerState = players[slot]
			var world_pos := _state.to_world(p.pos) + Vector3(0, 1.8, 0)
			return _view.camera.unproject_position(world_pos)
	return get_viewport().get_visible_rect().size * 0.5


func _net_sfx(kind: String) -> void:
	if Audio.has_method("net_event"):
		Audio.call("net_event", kind)


func _on_player_left(_slot: int, _from_frame: int) -> void:
	_net_sfx("leave")


func _on_emoji_received(slot: int, key: String) -> void:
	if Audio.has_method("ui_emoji"):
		Audio.call("ui_emoji")
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tex := _emoji_texture(key)
	if tex:
		var r := TextureRect.new()
		r.texture = tex
		r.custom_minimum_size = Vector2(56, 56)
		r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_child(r)
	else:
		var l := Label.new()
		l.text = NetProtocol.emoji_label(key)
		l.add_theme_font_size_override("font_size", 20)
		l.add_theme_color_override("font_color", Color("#7ee0ff"))
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_child(l)
	_bubble_layer.add_child(panel)
	var pos := _player_screen_pos(slot)
	panel.position = pos + Vector2(-32, -56)
	_bubbles.append({"node": panel, "slot": slot, "age": 0.0})


func _on_lobby_updated(lobby: Dictionary) -> void:
	_refresh_pings(lobby)


func _refresh_pings(lobby: Dictionary) -> void:
	if lobby.is_empty():
		return
	var by_slot := {}
	for p: Dictionary in lobby.get("players", []):
		by_slot[int(p.get("slot", -1))] = p
	for slot in _ping_labels.keys():
		var l: Label = _ping_labels[slot]
		if by_slot.has(slot):
			var info: Dictionary = by_slot[slot]
			var ms := int(info.get("ping_ms", 0))
			var pname := str(info.get("name", _names_by_slot.get(slot, "P%d" % (int(slot) + 1))))
			# v2.0: LAN/P2P'de önce tarayıcı WebRTC ICE gerçek hat RTT'sini (currentRoundTripTime) kullan;
			# yoksa P2PMesh ping'ine düş (Godot kare döngüsü gecikmesi eklenmiş yedek).
			var mesh := OnlineSession.mesh
			var wire_rtt := 0
			if _client != null and int(slot) != _client.my_slot and OnlineSession.match_channel != null \
					and OnlineSession.match_channel.kind() in ["host", "guest"]:
				var rt := rtc_route()
				wire_rtt = int(rt.get("rtt", 0))
			if wire_rtt > 0:
				ms = wire_rtt
			else:
				var p2p_rtt := mesh.rtt_ms(int(slot)) if mesh != null and _client != null and int(slot) != _client.my_slot else 0.0
				if p2p_rtt > 0.0:
					ms = int(round(p2p_rtt))
			if _client != null and int(slot) == _client.my_slot:
				l.text = "%s (sen)" % pname
				l.add_theme_color_override("font_color", SLOT_COLORS[int(slot) % SLOT_COLORS.size()])
				continue
			l.text = "%s · %d ms" % [pname, ms]
			l.add_theme_color_override("font_color", NetProtocol.ping_color(ms))
		else:
			var pname := str(_names_by_slot.get(slot, "Bot %d" % (int(slot) + 1)))
			l.text = "%s · BOT" % pname
			l.add_theme_color_override("font_color", Color(0.65, 0.7, 0.8))


func _on_reconnecting(attempt: int, max_attempts: int) -> void:
	if attempt == 1:
		_net_sfx("lost")
	_was_reconnecting = true
	if is_instance_valid(_reconnect_banner):
		_reconnect_lbl.text = "Bağlantı koptu, yeniden bağlanılıyor (%d/%d)..." % [attempt, max_attempts]
		_reconnect_banner.visible = true


func _on_reconnected() -> void:
	if _was_reconnecting:
		_was_reconnecting = false
		_net_sfx("back")
	if is_instance_valid(_reconnect_banner):
		_reconnect_banner.visible = false


func _on_disconnected(code: int, reason: String) -> void:
	if code == 4010:
		_show_version_modal()
		return
	var ch := OnlineSession.match_channel
	if ch != null and ch.kind() in ["host", "guest"]:
		# P2P maç: kareler sunucudan geçmez; lobi bağlantısı koptu diye maç bitmez (bekleme odasına dönüş kapalı olur)
		_was_reconnecting = false
		if is_instance_valid(_reconnect_banner):
			_reconnect_banner.visible = false
		return
	if not _was_reconnecting:
		_net_sfx("lost")
	_was_reconnecting = false
	if is_instance_valid(_reconnect_banner):
		_reconnect_banner.visible = false
	var msg := "Sunucu bağlantısı koptu."
	if not reason.is_empty():
		msg += "\n" + reason
	_show_modal("Bağlantı Koptu", msg, false)


func _on_server_error(code: String, msg: String) -> void:
	if code == "version":
		_show_version_modal()
	elif code == "desync":
		_show_modal("Senkron Bozuldu", "Oyuncular arasında durum uyuşmazlığı tespit edildi.\nBekleme odasına dönebilirsiniz.", true)
	elif code == "rate":
		_show_modal("Bağlantı Kesildi", "Çok fazla mesaj gönderildi.", false)
	else:
		_show_modal("Sunucu Hatası", msg, is_instance_valid(_client) and _client.is_ws_open())


var _host_wait_lbl: Label


## P2P misafir: ev sahibinden 1,5 sn kare gelmezse (sekmesi arka planda olabilir) bekleme yazısı. T-77
func _update_host_wait() -> void:
	var ch := OnlineSession.match_channel
	var silent := 0
	if ch is MatchChannel.Guest and _modal == null:
		silent = (ch as MatchChannel.Guest).host_silent_ms()
	if silent < 1500:
		if is_instance_valid(_host_wait_lbl):
			_host_wait_lbl.visible = false
		return
	if not is_instance_valid(_host_wait_lbl):
		_host_wait_lbl = UiKit.text("", 24)
		_host_wait_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_host_wait_lbl.set_anchors_preset(Control.PRESET_CENTER_TOP)
		_host_wait_lbl.position.y = 96
		_root.add_child(_host_wait_lbl)
	var g := ch as MatchChannel.Guest
	_host_wait_lbl.text = ("Ev sahibine yeniden bağlanılıyor… (%d sn)" if g.is_reconnecting() else "Ev sahibi bekleniyor… (%d sn)") % int(silent / 1000.0)
	_host_wait_lbl.visible = true


## P2P maç sürdürülemez (T-73): ev sahibi bağlantısı koptu ya da durum sapması.
func _on_p2p_aborted(reason: String) -> void:
	if _modal != null:
		return
	var room_ok := is_instance_valid(_client) and _client.is_ws_open()
	match reason:
		"desync":
			_on_server_error("desync", "")
		"host_left":
			_net_sfx("lost")
			_show_modal("Ev Sahibi Ayrıldı", "Ev sahibiyle doğrudan bağlantı koptu.\nBekleme odasına dönüp yeni maç başlatabilirsiniz.", room_ok)
		_:
			_show_modal("Bağlantı Koptu", "Maç sürdürülemiyor.", room_ok)


func _show_version_modal() -> void:
	if _modal != null:
		_modal.queue_free()
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.7)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dim)
	_modal = dim
	var col := UiKit.column(dim, 540)
	col.add_child(UiKit.title("Yeni Sürüm Çıktı", 40))
	var t := UiKit.text("Oyunun yeni sürümü çıktı — sayfayı yenile.", 22)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(t)
	col.add_child(UiKit.button("Yenile", func() -> void: NetProtocol.reload_game(get_tree())))
	col.add_child(UiKit.button("Ana menü", func() -> void:
		OnlineSession.clear_all()
		get_tree().paused = false
		Audio.unbind_state()
		get_tree().change_scene_to_file("res://scenes/menu.tscn")))
	UiKit.focus_first(dim)


func _on_net_ended(reason: String) -> void:
	var msg := "Maç sona erdi."
	if reason == "kicked":
		msg = "Ev sahibi tarafından odadan çıkarıldın."
	elif not reason.is_empty():
		msg = "Oturum kapandı: " + reason
	_show_modal("Oturum Bitti", msg, false)


func _on_local_match_ended(winner_id: int) -> void:
	var wname := str(_names_by_slot.get(winner_id, "P%d" % (winner_id + 1)))
	var can_room := is_instance_valid(_client) and _client.is_ws_open()
	if _modal != null:
		_modal.queue_free()
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.65)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dim)
	_modal = dim
	var col := UiKit.column(dim, 540)
	col.add_child(UiKit.title("Maç Bitti!", 42))
	var hero := CenterContainer.new()
	var w_tex: Texture2D = _client.avatars.get(winner_id) if is_instance_valid(_client) else null
	hero.add_child(AvatarStore.avatar_or_badge(winner_id, w_tex, 64, is_instance_valid(_client) and winner_id == _client.my_slot))
	col.add_child(hero)
	var t := UiKit.text("%s maçı kazandı!" % wname, 22)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(t)
	var board := VBoxContainer.new()
	board.add_theme_constant_override("separation", 6)
	col.add_child(board)
	for p: PlayerState in _state.players():
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var p_tex: Texture2D = _client.avatars.get(p.id) if is_instance_valid(_client) else null
		row.add_child(AvatarStore.avatar_or_badge(p.id, p_tex, 28, is_instance_valid(_client) and p.id == _client.my_slot))
		var nm := Label.new()
		nm.text = str(_names_by_slot.get(p.id, "P%d" % (p.id + 1)))
		nm.add_theme_font_size_override("font_size", 18)
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(nm)
		var sc := Label.new()
		sc.text = "%d / %d" % [p.wins, _state.config.wins_to_match]
		sc.add_theme_font_size_override("font_size", 18)
		row.add_child(sc)
		board.add_child(row)
	_rematch_voters = []
	_my_rematch = false
	_rematch_lbl = null
	_rematch_btn = null
	_restart_btn = null
	if can_room:
		var rm_lbl := UiKit.text("", 17)
		rm_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		rm_lbl.add_theme_color_override("font_color", Color("#8AB4F8"))
		col.add_child(rm_lbl)
		_rematch_lbl = rm_lbl
		_update_rematch_ui()

		if _client.is_host:
			var rbtn := UiKit.button("Yeniden Başlat", _on_host_restart_pressed, true)
			col.add_child(rbtn)
			_restart_btn = rbtn
		else:
			var gbtn := UiKit.button("Tekrar Oyna İste", _on_guest_rematch_pressed, true)
			col.add_child(gbtn)
			_rematch_btn = gbtn

		col.add_child(UiKit.button("Bekleme odasına dön", func() -> void:
			OnlineSession.end_match_to_room("Maç Bitti!")
			get_tree().paused = false
			Audio.unbind_state()
			get_tree().change_scene_to_file("res://scenes/online.tscn")))
	col.add_child(UiKit.button("Ana menü", func() -> void:
		OnlineSession.clear_all()
		get_tree().paused = false
		Audio.unbind_state()
		get_tree().change_scene_to_file("res://scenes/menu.tscn")))
	UiKit.focus_first(dim)


func _on_guest_rematch_pressed() -> void:
	if not is_instance_valid(_client) or not _client.is_ws_open():
		return
	_my_rematch = not _my_rematch
	_client.send_rematch(_my_rematch)
	if is_instance_valid(_rematch_btn):
		_rematch_btn.text = "İsteği İptal Et" if _my_rematch else "Tekrar Oyna İste"


func _on_host_restart_pressed() -> void:
	if not is_instance_valid(_client) or not _client.is_ws_open() or not _client.is_host:
		return
	var lobby := _client.current_lobby
	var mesh := OnlineSession.mesh
	var decision: Dictionary
	if is_instance_valid(mesh):
		decision = mesh.resolve_start_transport(lobby)
	else:
		var order := P2PMesh.lobby_transport_order(lobby)
		if order.has("relay"):
			decision = {"ok": true, "mode": "relay"}
		else:
			decision = {"ok": false, "reason": "Bağlantı hazır değil."}
	if not bool(decision.get("ok", false)):
		if is_instance_valid(_rematch_lbl):
			_rematch_lbl.text = str(decision.get("reason", "Bağlantı hazır değil."))
		return
	if is_instance_valid(_restart_btn):
		_restart_btn.disabled = true
		_restart_btn.text = "Başlatılıyor..."
	var mode := str(decision.get("mode", "relay"))
	if mode == "lan" or mode == "p2p":
		_client.send_start_p2p(int(decision["tpf"]), int(decision["d"]), mode)
	else:
		_client.send_start()


func _on_rematch_updated(voters: Array) -> void:
	_rematch_voters = voters.duplicate()
	if is_instance_valid(_client):
		_my_rematch = _rematch_voters.has(_client.my_slot)
	_update_rematch_ui()


func _update_rematch_ui() -> void:
	if not is_instance_valid(_rematch_lbl) or not is_instance_valid(_client):
		return
	var players: Array = _client.current_lobby.get("players", [])
	var guest_total := 0
	for p: Dictionary in players:
		if bool(p.get("connected", true)) and not bool(p.get("host", false)):
			guest_total += 1
	var names: PackedStringArray = []
	for s_var: Variant in _rematch_voters:
		var sl := int(s_var)
		names.append(str(_names_by_slot.get(sl, "P%d" % (sl + 1))))
	if _client.is_host:
		if guest_total == 0:
			_rematch_lbl.text = "Tekrar oynamak için Yeniden Başlat'a bas."
		elif names.is_empty():
			_rematch_lbl.text = "Tekrar Oyna İstekleri: 0 / %d (İstediğin zaman başlatabilirsin)" % guest_total
		else:
			_rematch_lbl.text = "Tekrar Oyna İstekleri (%d/%d): %s" % [names.size(), guest_total, ", ".join(names)]
	else:
		if names.is_empty():
			_rematch_lbl.text = "Ev sahibinin yeniden başlatması bekleniyor..."
		else:
			_rematch_lbl.text = "Tekrar oyna isteyenler: %s" % ", ".join(names)
	if is_instance_valid(_rematch_btn):
		_rematch_btn.text = "İsteği İptal Et" if _my_rematch else "Tekrar Oyna İste"


func _on_rematch_started(start_msg: Dictionary) -> void:
	if not is_instance_valid(_client):
		return
	OnlineSession.begin_match(_client, start_msg)
	get_tree().paused = false
	Audio.unbind_state()
	get_tree().change_scene_to_file("res://scenes/match.tscn")


func _show_modal(title: String, body: String, can_return_room: bool) -> void:
	if _modal != null:
		_modal.queue_free()
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.65)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dim)
	_modal = dim
	var col := UiKit.column(dim, 540)
	col.add_child(UiKit.title(title, 44))
	var t := UiKit.text(body, 22)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(t)
	if can_return_room:
		col.add_child(UiKit.button("Bekleme odasına dön", func() -> void:
			OnlineSession.end_match_to_room(title)
			get_tree().paused = false
			Audio.unbind_state()
			get_tree().change_scene_to_file("res://scenes/online.tscn")))
	col.add_child(UiKit.button("Ana menü", func() -> void:
		OnlineSession.clear_all()
		get_tree().paused = false
		Audio.unbind_state()
		get_tree().change_scene_to_file("res://scenes/menu.tscn")))
	UiKit.focus_first(dim)


func _exit_tree() -> void:
	if get_viewport() != null and get_viewport().size_changed.is_connected(_layout):
		get_viewport().size_changed.disconnect(_layout)
	if is_instance_valid(_client):
		if _client.lobby_updated.is_connected(_on_lobby_updated):
			_client.lobby_updated.disconnect(_on_lobby_updated)
		if _client.emoji_received.is_connected(_on_emoji_received):
			_client.emoji_received.disconnect(_on_emoji_received)
		if _client.player_left.is_connected(_on_player_left):
			_client.player_left.disconnect(_on_player_left)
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
		if _client.rematch_updated.is_connected(_on_rematch_updated):
			_client.rematch_updated.disconnect(_on_rematch_updated)
		if _client.match_started.is_connected(_on_rematch_started):
			_client.match_started.disconnect(_on_rematch_started)
