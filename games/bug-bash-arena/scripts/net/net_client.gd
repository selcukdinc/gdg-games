## Çevrimiçi istemci: HTTPRequest (lobi listeleme/oluşturma) + WebSocketPeer (oda/maç).
## Sözleşme: docs/NETWORK.md §3, §4. Test için fake_server enjekte edilebilir.
class_name NetClient
extends Node

signal lobbies_listed(lobbies: Array)
signal lobby_created(info: Dictionary)
signal lobby_fetched(info: Dictionary)
signal http_error(code: int, msg: String)

signal ws_connected()
signal ws_reconnecting(attempt: int, max_attempts: int)
signal ws_disconnected(code: int, reason: String)
signal welcome_received(you: Dictionary, lobby: Dictionary)
signal lobby_updated(lobby: Dictionary)
signal match_started(start_msg: Dictionary)
signal frame_received(frame: int, commands: Array)
signal catchup_received(from_frame: int, frames: Array, events: Array)
signal emoji_received(slot: int, key: String)
signal avatar_received(slot: int, tex: Texture2D)
signal player_left(slot: int, from_frame: int)
signal match_ended_net(reason: String)
signal rematch_updated(voters: Array)
signal server_error(code: String, msg: String)
## WebRTC el sıkışması (T-71): ev sahibi <-> misafir; k = offer|answer|ice|bye, d = opak metin (SDP / ICE JSON)
signal sig_received(from_slot: int, kind: String, data: String)
## T-81: sunucu TURN kimliği yolladı (welcome'dan hemen sonra; TURN yapılandırılmamışsa hiç gelmez)
signal ice_servers_received(servers: Array)

var base_url: String = ""
var client_id: String = ""
var player_name: String = ""
var my_slot: int = -1
var is_host: bool = false
var host_key: String = ""
var current_lobby_id: String = ""
var current_lobby: Dictionary = {}
## Aktif odadaki oyuncu profil fotoğrafları (slot -> ImageTexture)
var avatars: Dictionary = {}
## Sunucudan gelen ICE sunucuları (TURN dahil, süreli). Boşsa RtcLink varsayılan STUN'u kullanır.
var ice_servers: Array = []
## Boşsa NetProtocol.build_id() kullanılır; testlerde sürüm uyuşmazlığı simülasyonu için ezilebilir.
var client_version: String = ""

## Testlerde gerçek soket yerine bellekteki FakeServer kullanılır.
var fake_server: FakeServer = null
## Testlerde aynı/farklı yerel ağ (ip_hash) simülasyonu için FakeServer'a gönderilen ağ kimliği.
var fake_ip_hash: String = "local"

## Beklenmedik kopmada yeniden bağlanma ayarları (3 deneme, artan aralık).
const MAX_RECONNECT_ATTEMPTS := 3
var reconnect_delays: Array = [1.0, 2.0, 4.0]

var _ws: WebSocketPeer
var _ws_was_open := false
var _fake_connected := false
var _last_connect_opts: Dictionary = {}
var _manual_close := false
var _fatal_server_err := false
var _reconnect_attempt := 0
var _reconnect_timer := -1.0
var _last_disconnect_code := 0
var _last_disconnect_reason := ""
## Maç başında `start` ile maç sahnesinin hazır olması arasında gelen `fr`/`left`/`catchup` mesajları.
## Sahne yüklenirken dinleyici yoktur; bunlar atılırsa kare 0 hiç gelmez ve sim sonsuza dek durur (sayaç 3'te kalır).
var _match_backlog: Array = []
const MAX_MATCH_BACKLOG := 1200   # 60 sn @ 20 kare/sn; güvenlik sınırı


func _ready() -> void:
	if base_url.is_empty():
		base_url = NetProtocol.default_base_url()
	if client_id.is_empty():
		client_id = NetProtocol.load_or_create_client_id()
	if player_name.is_empty():
		var saved := Settings.player_name if Settings != null else ""
		player_name = saved if not saved.is_empty() else NetProtocol.load_player_name()


func ensure_identity() -> void:
	if base_url.is_empty():
		base_url = NetProtocol.default_base_url()
	if client_id.is_empty():
		client_id = NetProtocol.load_or_create_client_id()


func set_player_name(raw: String) -> String:
	var clean := NetProtocol.sanitize_name(raw)
	player_name = clean
	if NetProtocol.is_valid_name(clean):
		NetProtocol.save_player_name(clean)
		if Settings != null:
			Settings.player_name = clean
			Settings.save_settings()
	return clean


func effective_build_id() -> String:
	return client_version if not client_version.is_empty() else NetProtocol.build_id()


func is_ws_open() -> bool:
	if fake_server != null:
		return _fake_connected
	return _ws != null and _ws.get_ready_state() == WebSocketPeer.STATE_OPEN


# ---------------------------------------------------------------- HTTP

func fetch_lobbies() -> void:
	ensure_identity()
	if fake_server != null:
		var res := fake_server.list_lobbies(fake_ip_hash)
		lobbies_listed.emit(res.get("lobbies", []))
		return
	_http_json(HTTPClient.METHOD_GET, base_url + "/api/lobbies", {}, func(code: int, data: Dictionary) -> void:
		if code >= 200 and code < 300:
			lobbies_listed.emit(data.get("lobbies", []))
		else:
			http_error.emit(code, str(data.get("msg", "Lobi listesi alınamadı (%d)." % code))))


func fetch_lobby(lobby_id: String) -> void:
	ensure_identity()
	if fake_server != null:
		var res := fake_server.get_lobby(lobby_id)
		if res.has("error"):
			http_error.emit(404, "Lobi bulunamadı.")
		else:
			lobby_fetched.emit(res)
		return
	_http_json(HTTPClient.METHOD_GET, base_url + "/api/lobbies/" + lobby_id.uri_encode(), {}, func(code: int, data: Dictionary) -> void:
		if code >= 200 and code < 300:
			lobby_fetched.emit(data)
		else:
			http_error.emit(code, str(data.get("msg", "Lobi bulunamadı (%d)." % code))))


func create_lobby(opts: Dictionary) -> void:
	ensure_identity()
	var body := {
		"name": NetProtocol.sanitize_name(str(opts.get("name", "GDG Lobi")), NetProtocol.MAX_LOBBY_NAME_LEN),
		"visibility": str(opts.get("visibility", "public")),
		"listed": bool(opts.get("listed", true)),
		"max_players": clampi(int(opts.get("max_players", 4)), 2, 4),
		"arena": NetProtocol.local_arena_to_net(str(opts.get("arena", "hackathon"))),
		"fill_bots": bool(opts.get("fill_bots", true)),
		"lan_only": bool(opts.get("lan_only", false)),
		"transport_order": NetProtocol.normalize_transport_order(opts.get("transport_order", NetProtocol.DEFAULT_TRANSPORT_ORDER)),
		"v": effective_build_id(),
	}
	if opts.has("modifiers") and opts["modifiers"] is Dictionary:
		body["modifiers"] = opts["modifiers"]
	var pw := str(opts.get("password", ""))
	if not pw.is_empty():
		body["password"] = pw

	if fake_server != null:
		var res := fake_server.create_lobby(body, fake_ip_hash)
		host_key = str(res.get("host_key", ""))
		lobby_created.emit(res)
		return

	_http_json(HTTPClient.METHOD_POST, base_url + "/api/lobbies", body, func(code: int, data: Dictionary) -> void:
		if code >= 200 and code < 300 and data.has("id"):
			host_key = str(data.get("host_key", ""))
			lobby_created.emit(data)
		else:
			http_error.emit(code, str(data.get("msg", "Lobi oluşturulamadı (%d)." % code))))


func _http_json(method: int, url: String, payload: Dictionary, on_done: Callable) -> void:
	var req := HTTPRequest.new()
	req.accept_gzip = false   # web: tarayıcı zaten açıyor; Godot ikinci kez açmaya çalışınca StreamPeerGZIP hatası
	req.timeout = 12.0
	add_child(req)
	req.request_completed.connect(func(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
		req.queue_free()
		if result != HTTPRequest.RESULT_SUCCESS:
			http_error.emit(0, "Sunucuya ulaşılamadı.")
			return
		var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
		var data: Dictionary = parsed if parsed is Dictionary else {}
		on_done.call(response_code, data))
	var headers := PackedStringArray(["Accept: application/json"])
	var body_str := ""
	if method == HTTPClient.METHOD_POST:
		headers.append("Content-Type: application/json")
		body_str = JSON.stringify(payload)
	var err := req.request(url, headers, method, body_str)
	if err != OK:
		req.queue_free()
		http_error.emit(0, "İstek başlatılamadı.")


# ---------------------------------------------------------------- WebSocket

func connect_lobby(lobby_id: String, password := "", invite := "", p_host_key := "") -> void:
	ensure_identity()
	disconnect_ws(false)
	_manual_close = false
	_fatal_server_err = false
	_reconnect_attempt = 0
	_reconnect_timer = -1.0
	avatars.clear()
	current_lobby_id = lobby_id
	if p_host_key != "":
		host_key = p_host_key
	_last_connect_opts = {
		"lobby_id": lobby_id,
		"password": password,
		"invite": invite,
		"host_key": p_host_key,
	}
	_open_ws_attempt()


func _open_ws_attempt() -> void:
	var lobby_id := str(_last_connect_opts.get("lobby_id", current_lobby_id))
	var params := {
		"client_id": client_id,
		"name": NetProtocol.sanitize_name(player_name),
		"password": str(_last_connect_opts.get("password", "")),
		"invite": str(_last_connect_opts.get("invite", "")),
		"host_key": str(_last_connect_opts.get("host_key", "")),
		"v": effective_build_id(),
		# v1.2: maça dönüşte hangi kareden itibaren eksik var (relay). Yeni sayfa 0'dan kurar; aynı sayfadaki kopma kendi karesinden.
		"from_f": str(OnlineSession.engine.current_frame) if (OnlineSession.active and OnlineSession.engine != null) else "0",
	}

	if fake_server != null:
		var res := fake_server.connect_client(lobby_id, params, _on_raw_message)
		if bool(res.get("ok", false)):
			_fake_connected = true
			_reconnect_attempt = 0
			_reconnect_timer = -1.0
			ws_connected.emit()
		else:
			_fake_connected = false
			var code_str := str(res.get("code", ""))
			var msg := str(res.get("msg", "Bağlantı reddedildi."))
			if code_str in ["bad_password", "not_found", "full", "bad_msg", "version"]:
				_fatal_server_err = true
				ws_disconnected.emit(4010 if code_str == "version" else 4003, msg)
			else:
				_handle_unexpected_close(1006, msg)
		return

	_ws = WebSocketPeer.new()
	# v1.2: maça dönüşte tüm maçın kareleri parça parça gelir (12 dk ≈ 1 MB); 64 KB varsayılan tampon taşıyordu
	_ws.inbound_buffer_size = 4 * 1024 * 1024
	_ws.max_queued_packets = 8192
	_ws_was_open = false
	var ws_url := "%s/api/lobbies/%s/ws%s" % [
		NetProtocol.http_to_ws_url(base_url),
		lobby_id.uri_encode(),
		NetProtocol.build_ws_query(params),
	]
	var err := _ws.connect_to_url(ws_url)
	if err != OK:
		_ws = null
		_handle_unexpected_close(0, "WebSocket bağlantısı başlatılamadı.")


## Testler için: aktif FakeServer bağlantısının beklenmedik şekilde koptuğunu simüle eder.
func simulate_connection_drop(code := 1006, reason := "Ağ kesildi.") -> void:
	if fake_server != null and _fake_connected:
		_fake_connected = false
		_handle_unexpected_close(code, reason)


func is_reconnecting() -> bool:
	return _reconnect_attempt > 0 and _reconnect_timer >= 0.0


func _handle_unexpected_close(code: int, reason: String) -> void:
	_last_disconnect_code = code
	_last_disconnect_reason = reason
	var can_retry := not _manual_close and not _fatal_server_err and not _last_connect_opts.is_empty() and code != 4008 and code != 4009 and code != 4010
	if can_retry and _reconnect_attempt < MAX_RECONNECT_ATTEMPTS:
		_reconnect_attempt += 1
		var delay_idx := mini(_reconnect_attempt - 1, reconnect_delays.size() - 1)
		_reconnect_timer = float(reconnect_delays[delay_idx]) if delay_idx >= 0 else 1.0
		ws_reconnecting.emit(_reconnect_attempt, MAX_RECONNECT_ATTEMPTS)
		return
	_reconnect_attempt = 0
	_reconnect_timer = -1.0
	ws_disconnected.emit(code, reason)


func disconnect_ws(send_bye := true) -> void:
	_manual_close = true
	_reconnect_attempt = 0
	_reconnect_timer = -1.0
	if fake_server != null:
		if _fake_connected:
			if send_bye:
				fake_server.receive_from_client(current_lobby_id, client_id, NetProtocol.msg_bye())
			else:
				fake_server.disconnect_client(current_lobby_id, client_id)
			_fake_connected = false
		return
	if _ws != null:
		if send_bye and _ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
			_ws.send_text(NetProtocol.msg_bye())
		_ws.close()
		_ws = null
		_ws_was_open = false


func send_raw(json_str: String) -> void:
	if fake_server != null:
		if _fake_connected:
			fake_server.receive_from_client(current_lobby_id, client_id, json_str)
		return
	if _ws != null and _ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_ws.send_text(json_str)


func send_ready(on: bool) -> void:
	send_raw(NetProtocol.msg_ready(on))


func send_settings(patch: Dictionary) -> void:
	send_raw(NetProtocol.msg_settings(patch))


func send_kick(slot: int) -> void:
	send_raw(NetProtocol.msg_kick(slot))


func send_start() -> void:
	send_raw(NetProtocol.msg_start())


func send_start_p2p(tpf: int, d: int, mode := "p2p") -> void:
	send_raw(NetProtocol.msg_start_p2p(tpf, d, mode))


func send_rematch(want: bool) -> void:
	send_raw(NetProtocol.msg_rematch(want))


func send_input(frame: int, cmds_encoded: Array, state_hash := "") -> void:
	send_raw(NetProtocol.msg_in(frame, cmds_encoded, state_hash))


func send_sig(to_slot: int, kind: String, data: String) -> bool:
	if not NetProtocol.SIG_KINDS.has(kind) or data.length() > NetProtocol.MAX_SIG_DATA_LEN:
		return false
	send_raw(NetProtocol.msg_sig(to_slot, kind, data))
	return true


func send_emoji(key: String) -> void:
	if NetProtocol.is_allowed_emoji(key):
		send_raw(NetProtocol.msg_emoji(key))


func send_avatar(b64: String) -> void:
	if b64.is_empty():
		send_raw(NetProtocol.msg_avatar(""))
		return
	if b64.length() <= 16500:
		send_raw(NetProtocol.msg_avatar(b64))


func send_local_avatar_if_saved(path := AvatarStore.LOCAL_PATH) -> void:
	var b64 := AvatarStore.local_avatar_base64(path)
	if not b64.is_empty():
		send_avatar(b64)


func _process(delta: float) -> void:
	if _reconnect_timer >= 0.0:
		_reconnect_timer -= delta
		if _reconnect_timer <= 0.0:
			_reconnect_timer = -1.0
			_open_ws_attempt()
		return
	if _ws == null:
		return
	_ws.poll()
	var st := _ws.get_ready_state()
	if st == WebSocketPeer.STATE_OPEN:
		if not _ws_was_open:
			_ws_was_open = true
			# Listeden (parolasız, davetsiz) katılımda sunucu kimlik mesajı bekler; yollanmazsa 3 sn sonra
			# "Parola veya davet kodu hatalı" ile kapatıyordu. Kimlik sorguda geldiyse sunucu bunu yok sayar.
			_ws.send_text(NetProtocol.msg_auth(str(_last_connect_opts.get("password", "")),
				str(_last_connect_opts.get("invite", "")), str(_last_connect_opts.get("host_key", ""))))
			_reconnect_attempt = 0
			ws_connected.emit()
		while _ws.get_available_packet_count() > 0:
			var pkt := _ws.get_packet()
			_on_raw_message(pkt.get_string_from_utf8())
	elif st == WebSocketPeer.STATE_CLOSED:
		var code := _ws.get_close_code()
		var reason := _ws.get_close_reason()
		_ws = null
		_ws_was_open = false
		_handle_unexpected_close(code, reason)


func _on_raw_message(raw: String) -> void:
	var msg := NetProtocol.decode_msg(raw)
	if msg.is_empty():
		return
	var t := str(msg["t"])
	match t:
		"ping":
			send_raw(NetProtocol.msg_pong(int(msg.get("n", 0))))
		"welcome":
			var you: Dictionary = msg.get("you", {})
			my_slot = int(you.get("slot", -1))
			is_host = bool(you.get("host", false))
			current_lobby = NetProtocol.extract_lobby_state(msg)
			avatars.clear()
			welcome_received.emit(you, current_lobby)
			if str(current_lobby.get("state", "waiting")) == "waiting":
				send_local_avatar_if_saved()
		"lobby":
			current_lobby = NetProtocol.extract_lobby_state(msg)
			_sync_host_from_lobby()
			_prune_disconnected_avatars()
			lobby_updated.emit(current_lobby)
		"start":
			_match_backlog.clear()
			match_started.emit(msg)
		"fr":
			if frame_received.get_connections().is_empty():
				_backlog_push(msg)
			frame_received.emit(int(msg.get("f", 0)), msg.get("c", []))
		"catchup":
			if catchup_received.get_connections().is_empty():
				_backlog_push(msg)
			catchup_received.emit(int(msg.get("from_f", 0)), msg.get("frames", []), msg.get("events", []))
		"emoji":
			var k := str(msg.get("k", ""))
			if NetProtocol.is_allowed_emoji(k):
				emoji_received.emit(int(msg.get("slot", -1)), k)
		"avatar":
			var sl := int(msg.get("slot", -1))
			var data := str(msg.get("data", ""))
			if data.is_empty():
				avatars.erase(sl)
				avatar_received.emit(sl, null)
			else:
				var tex := AvatarStore.decode_base64(data)
				if tex != null:
					avatars[sl] = tex
					avatar_received.emit(sl, tex)
		"ice":
			var servers := NetProtocol.sanitize_ice_servers(msg.get("servers", []))
			if not servers.is_empty():
				ice_servers = servers
				ice_servers_received.emit(servers)
		"sig":
			var kind := str(msg.get("k", ""))
			if NetProtocol.SIG_KINDS.has(kind):
				sig_received.emit(int(msg.get("from", -1)), kind, str(msg.get("d", "")))
		"left":
			if player_left.get_connections().is_empty():
				_backlog_push(msg)
			player_left.emit(int(msg.get("slot", -1)), int(msg.get("from_f", 0)))
		"end":
			_match_backlog.clear()
			_fatal_server_err = true
			match_ended_net.emit(str(msg.get("reason", "")))
		"rematch":
			var v: Variant = msg.get("voters", [])
			rematch_updated.emit(v if v is Array else [])
		"err":
			var err_code := str(msg.get("code", "err"))
			if err_code in ["bad_password", "not_found", "full", "version"]:
				_fatal_server_err = true
			server_error.emit(err_code, str(msg.get("msg", "Sunucu hatası.")))


func _backlog_push(msg: Dictionary) -> void:
	if _match_backlog.size() < MAX_MATCH_BACKLOG:
		_match_backlog.append(msg)


## Maç sahnesi kurulurken çağrılır: dinleyici yokken biriken maç mesajlarını (geliş sırasıyla) verir ve tamponu boşaltır.
func take_match_backlog() -> Array:
	var out := _match_backlog
	_match_backlog = []
	return out


func _prune_disconnected_avatars() -> void:
	if str(current_lobby.get("state", "waiting")) != "waiting":
		return
	var present := {}
	for p: Dictionary in current_lobby.get("players", []):
		present[int(p.get("slot", -1))] = true
	for sl in avatars.keys():
		if not present.has(sl):
			avatars.erase(sl)


func _sync_host_from_lobby() -> void:
	for p: Dictionary in current_lobby.get("players", []):
		if int(p.get("slot", -1)) == my_slot:
			is_host = bool(p.get("host", false))
			break


func _exit_tree() -> void:
	disconnect_ws(true)
