## docs/NETWORK.md sunucu tarafının bellekte çalışan taklidi (yalnız testler için).
## Saf RefCounted — soket veya Workers gerektirmez.
class_name FakeServer
extends RefCounted

const VERSION := "1.1.0-fake"

var lobbies: Dictionary = {}        # id -> Dictionary (lobi durumu)
var accept_connections: bool = true # testlerde geçici ağ kesintisi simülasyonu için
var avatar_rate_limit_ms: int = 10000
## T-81: sunucunun TURN kimliği (lobby_room.ts sendIceServers gibi welcome'dan sonra `ice`); boşsa gönderilmez
var ice_servers: Array = []
var _next_id := 1
var _next_seed := 100001


func health() -> Dictionary:
	return {"ok": true, "version": VERSION}


func list_lobbies(requester_ip_hash := "local") -> Dictionary:
	var out: Array = []
	for lob: Dictionary in lobbies.values():
		if not bool(lob["listed"]):
			continue
		if bool(lob.get("lan_only", false)) and str(lob.get("creator_ip_hash", "")) != requester_ip_hash:
			continue
		out.append(_public_summary(lob))
	return {"lobbies": out}


func get_lobby(lobby_id: String) -> Dictionary:
	if not lobbies.has(lobby_id):
		return {"error": "not_found", "code": 404}
	return _public_summary(lobbies[lobby_id])


func create_lobby(req: Dictionary, creator_ip_hash := "local") -> Dictionary:
	var id := "lob_%04d" % _next_id
	_next_id += 1
	var invite_code := ("inv_%d_%d" % [id.hash(), randi()]).sha256_text().substr(0, 10)
	var host_key := ("hk_%d_%d" % [id.hash(), randi()]).sha256_text().substr(0, 16)
	var vis := str(req.get("visibility", "public"))
	if vis != "public" and vis != "private":
		vis = "public"
	var raw_pw := str(req.get("password", ""))
	var pw_hash := raw_pw.sha256_text() if not raw_pw.is_empty() else ""
	var max_p := clampi(int(req.get("max_players", 4)), 2, 4)
	var arena := str(req.get("arena", "hackathon"))
	if not arena in ["hackathon", "campus", "winter", "core"]:
		arena = "hackathon"
	var name_str := NetProtocol.sanitize_name(str(req.get("name", "GDG Lobi")), NetProtocol.MAX_LOBBY_NAME_LEN)
	if name_str.is_empty():
		name_str = "GDG Lobi"

	var invite_url := "https://games.selcukdinc.dev/games/bug-bash-arena/?join=%s&invite=%s" % [id, invite_code]
	lobbies[id] = {
		"id": id,
		"name": name_str,
		"visibility": vis,
		"listed": bool(req.get("listed", true)),
		"password_hash": pw_hash,
		"invite_code": invite_code,
		"invite_url": invite_url,
		"host_key": host_key,
		"max_players": max_p,
		"arena": arena,
		"fill_bots": bool(req.get("fill_bots", true)),
		"lan_only": bool(req.get("lan_only", false)),
		"creator_ip_hash": creator_ip_hash,
		"transport_order": NetProtocol.normalize_transport_order(req.get("transport_order", NetProtocol.DEFAULT_TRANSPORT_ORDER)),
		"modifiers": (req["modifiers"] as Dictionary).duplicate() if req.get("modifiers") is Dictionary else MatchSetup.default_modifiers(),
		"rematch_voters": [],
		"v": str(req.get("v", "")),
		"state": "waiting",
		"clients": {},        # client_id -> {slot, name, ready, host, ping_ms, connected, send: Callable}
		"avatars": {},        # slot -> base64 string (NETWORK §6a)
		"frame": 0,
		"inputs": {},         # frame -> {slot -> Array}
		"hashes": {},         # frame -> {slot -> String}
		"ping_seq": 0,
		"match_slots": [],
	}
	return {
		"id": id,
		"invite_code": invite_code,
		"invite_url": invite_url,
		"host_key": host_key,
	}


## İstemciyi WS olarak lobiye bağlar. Başarısızsa {"ok": false, "code": ..., "msg": ...} döner.
func connect_client(lobby_id: String, params: Dictionary, on_msg: Callable) -> Dictionary:
	if not accept_connections:
		return {"ok": false, "code": "network", "msg": "Sunucuya ulaşılamadı."}
	if not lobbies.has(lobby_id):
		return _reject(on_msg, "not_found", "Lobi bulunamadı.")
	var lob: Dictionary = lobbies[lobby_id]
	var lob_v := str(lob.get("v", ""))
	var cli_v := str(params.get("v", ""))
	if not lob_v.is_empty() and cli_v != lob_v:
		return _reject(on_msg, "version", "Oyunun yeni sürümü çıktı — sayfayı yenile.")
	var cid := str(params.get("client_id", "")).strip_edges()
	var pname := NetProtocol.sanitize_name(str(params.get("name", "")))
	if cid.is_empty() or not NetProtocol.is_valid_name(pname):
		return _reject(on_msg, "bad_msg", "Geçersiz kimlik veya oyuncu adı.")

	var is_host_key := str(params.get("host_key", "")) == str(lob["host_key"])
	if str(lob["visibility"]) == "private" and not is_host_key:
		var invite := str(params.get("invite", ""))
		var pw := str(params.get("password", ""))
		var invite_ok := invite != "" and invite == str(lob["invite_code"])
		var pw_ok := str(lob["password_hash"]) != "" and pw.sha256_text() == str(lob["password_hash"])
		if not invite_ok and not pw_ok:
			return _reject(on_msg, "bad_password", "Parola veya davet kodu hatalı.")

	var clients: Dictionary = lob["clients"]
	var is_rejoin := clients.has(cid)
	if not is_rejoin and str(lob["state"]) != "waiting":
		return _reject(on_msg, "full", "Maç zaten başladı.")

	var slot: int = int(clients[cid]["slot"]) if is_rejoin else _free_slot(lob)
	if slot < 0:
		return _reject(on_msg, "full", "Lobi dolu.")

	var make_host: bool = is_host_key or (bool(clients[cid]["host"]) if is_rejoin else not _has_host(lob))
	clients[cid] = {
		"client_id": cid,
		"slot": slot,
		"name": pname,
		"ready": bool(clients[cid]["ready"]) if is_rejoin else false,
		"host": make_host,
		"ping_ms": 24,
		"connected": true,
		"last_avatar_ms": -100000,
		"send": on_msg,
	}

	var welcome := {
		"t": "welcome",
		"you": {"client_id": cid, "slot": slot, "host": make_host},
		"lobby": _lobby_state_for(lob, make_host),
	}
	on_msg.call(JSON.stringify(welcome))
	if not ice_servers.is_empty():
		on_msg.call(JSON.stringify({"t": "ice", "servers": ice_servers}))
	# NETWORK §6a: welcome hemen ardından mevcut avatarları tek tek gönder
	for av_slot in (lob["avatars"] as Dictionary).keys():
		on_msg.call(JSON.stringify({"t": "avatar", "slot": int(av_slot), "data": str(lob["avatars"][av_slot])}))
	_broadcast_lobby(lob)
	return {"ok": true, "slot": slot, "host": make_host}


func receive_from_client(lobby_id: String, client_id: String, raw: String) -> void:
	if not lobbies.has(lobby_id):
		return
	var lob: Dictionary = lobbies[lobby_id]
	var clients: Dictionary = lob["clients"]
	if not clients.has(client_id):
		return
	var cli: Dictionary = clients[client_id]
	var msg := NetProtocol.decode_msg(raw)
	if msg.is_empty():
		_send_one(cli, {"t": "err", "code": "bad_msg", "msg": "Geçersiz mesaj."})
		return

	var t := str(msg["t"])
	match t:
		"pong":
			cli["ping_ms"] = 18
		"ready":
			cli["ready"] = bool(msg.get("on", false))
			_broadcast_lobby(lob)
		"settings":
			if not bool(cli["host"]):
				_send_one(cli, {"t": "err", "code": "not_host", "msg": "Yalnız ev sahibi ayar değiştirebilir."})
				return
			if msg.has("arena"):
				lob["arena"] = str(msg["arena"])
			if msg.has("max_players"):
				lob["max_players"] = clampi(int(msg["max_players"]), 2, 4)
			if msg.has("fill_bots"):
				lob["fill_bots"] = bool(msg["fill_bots"])
			if msg.has("visibility"):
				lob["visibility"] = str(msg["visibility"])
			if msg.has("listed"):
				lob["listed"] = bool(msg["listed"])
			if msg.has("password"):
				var pw := str(msg["password"])
				lob["password_hash"] = pw.sha256_text() if not pw.is_empty() else ""
			if msg.has("lan_only"):
				lob["lan_only"] = bool(msg["lan_only"])
			if msg.has("transport_order"):
				lob["transport_order"] = NetProtocol.normalize_transport_order(msg["transport_order"])
			if msg.has("modifiers") and msg["modifiers"] is Dictionary:
				var m := MatchSetup.default_modifiers()
				for k in m.keys():
					if (msg["modifiers"] as Dictionary).has(k):
						if k == "layout":
							m[k] = str((msg["modifiers"] as Dictionary)[k])
						else:
							m[k] = bool((msg["modifiers"] as Dictionary)[k])
				lob["modifiers"] = m
			_broadcast_lobby(lob)
		"rematch":
			var slot_i := int(cli["slot"])
			var voters: Array = lob.get("rematch_voters", [])
			var want := bool(msg.get("want", not voters.has(slot_i)))
			if want and not voters.has(slot_i):
				voters.append(slot_i)
			elif not want:
				voters.erase(slot_i)
			voters.sort()
			lob["rematch_voters"] = voters
			_broadcast(lob, {"t": "rematch", "voters": voters.duplicate()})
		"kick":
			if not bool(cli["host"]):
				_send_one(cli, {"t": "err", "code": "not_host", "msg": "Yalnız ev sahibi oyuncu atabilir."})
				return
			var target_slot := int(msg.get("slot", -1))
			for other_id in clients.keys():
				var other: Dictionary = clients[other_id]
				if int(other["slot"]) == target_slot and other_id != client_id:
					_send_one(other, {"t": "end", "reason": "kicked"})
					clients.erase(other_id)
					_broadcast_lobby(lob)
					break
		"start":
			if not bool(cli["host"]):
				_send_one(cli, {"t": "err", "code": "not_host", "msg": "Yalnız ev sahibi başlatabilir."})
				return
			var req_mode := str(msg.get("mode", "relay"))
			if req_mode != "lan" and req_mode != "p2p":
				req_mode = "relay"
			var allowed_order: Array = lob.get("transport_order", NetProtocol.DEFAULT_TRANSPORT_ORDER)
			if not allowed_order.has(req_mode):
				_send_one(cli, {"t": "err", "code": "bad_msg", "msg": "Seçilen bağlantı modu (%s) bu lobide etkin değil." % req_mode})
				return
			var human_count := clients.size()
			if human_count < 2 and not bool(lob["fill_bots"]):
				_send_one(cli, {"t": "err", "code": "bad_msg", "msg": "En az 2 oyuncu gerekli."})
				return
			_start_match(lob, msg, int(cli["slot"]))
		"in":
			if str(lob["state"]) != "playing":
				return
			var f := int(msg.get("f", -1))
			# Gerçek sunucu gibi (frame.ts submitInput): özet geç kare için de karşılaştırılır, komut atılır.
			if msg.has("h") and str(msg["h"]) != "" and f >= 0:
				_check_hash(lob, f, int(cli["slot"]), str(msg["h"]))
			if f < int(lob["frame"]):
				return
			if not lob["inputs"].has(f):
				lob["inputs"][f] = {}
			lob["inputs"][f][int(cli["slot"])] = msg.get("c", null)
		"sig":
			# Gerçek sunucu gibi (lobby_room.ts): yalnız ev sahibi <-> misafir, içerik opak.
			var to_slot := int(msg.get("to", -1))
			var kind := str(msg.get("k", ""))
			if not NetProtocol.SIG_KINDS.has(kind):
				_send_one(cli, {"t": "err", "code": "bad_msg", "msg": "Geçersiz sig türü"})
				return
			for other: Dictionary in clients.values():
				if int(other["slot"]) == to_slot and int(other["slot"]) != int(cli["slot"]) \
						and bool(other["host"]) != bool(cli["host"]):
					_send_one(other, {"t": "sig", "from": int(cli["slot"]), "k": kind, "d": str(msg.get("d", ""))})
					return
			_send_one(cli, {"t": "err", "code": "bad_msg", "msg": "sig hedefi geçersiz"})
		"emoji":
			var k := str(msg.get("k", ""))
			if not NetProtocol.is_valid_emoji_format(k):
				_send_one(cli, {"t": "err", "code": "bad_msg", "msg": "Geçersiz emoji."})
				return
			_broadcast(lob, {"t": "emoji", "slot": int(cli["slot"]), "k": k})
		"avatar":
			_handle_avatar(lob, cli, raw, msg)
		"bye":
			disconnect_client(lobby_id, client_id)
		_:
			_send_one(cli, {"t": "err", "code": "bad_msg", "msg": "Bilinmeyen mesaj türü."})


func disconnect_client(lobby_id: String, client_id: String) -> void:
	if not lobbies.has(lobby_id):
		return
	var lob: Dictionary = lobbies[lobby_id]
	var clients: Dictionary = lob["clients"]
	if not clients.has(client_id):
		return
	var cli: Dictionary = clients[client_id]
	var slot := int(cli["slot"])
	var was_host := bool(cli["host"])
	clients.erase(client_id)
	(lob["avatars"] as Dictionary).erase(slot)
	if was_host and not clients.is_empty():
		var first_key: String = clients.keys()[0]
		clients[first_key]["host"] = true
	if str(lob["state"]) == "playing":
		_broadcast(lob, {"t": "left", "slot": slot, "from_f": int(lob["frame"])})
	else:
		_broadcast_lobby(lob)


## Sunucunun 50 ms'lik kare kesinleştirmesini tetikler (testlerde doğrudan çağrılır).
func tick_frame(lobby_id: String) -> Dictionary:
	if not lobbies.has(lobby_id):
		return {}
	var lob: Dictionary = lobbies[lobby_id]
	if str(lob["state"]) != "playing" or bool(lob.get("p2p", false)):
		return {}
	var f := int(lob["frame"])
	var slot_inputs: Dictionary = lob["inputs"].get(f, {})
	lob["inputs"].erase(f)
	var c: Array = []
	var count := maxi(int(lob["match_slots"].size()), int(lob["max_players"]))
	for s in count:
		c.append(slot_inputs.get(s, null))
	var fr := {"t": "fr", "f": f, "c": c}
	lob["frame"] = f + 1
	_broadcast(lob, fr)
	return fr


func send_ping(lobby_id: String) -> void:
	if not lobbies.has(lobby_id):
		return
	var lob: Dictionary = lobbies[lobby_id]
	lob["ping_seq"] = int(lob["ping_seq"]) + 1
	_broadcast(lob, {"t": "ping", "n": int(lob["ping_seq"])})


func finish_match_to_lobby(lobby_id: String) -> void:
	if not lobbies.has(lobby_id):
		return
	var lob: Dictionary = lobbies[lobby_id]
	lob["state"] = "waiting"
	lob["inputs"].clear()
	lob["hashes"].clear()
	_broadcast_lobby(lob)


# ---------------------------------------------------------------- iç yardımcılar

func _handle_avatar(lob: Dictionary, cli: Dictionary, raw: String, msg: Dictionary) -> void:
	if str(lob["state"]) != "waiting":
		_send_one(cli, {"t": "err", "code": "bad_msg", "msg": "Maç sırasında fotoğraf değiştirilemez."})
		return
	if raw.to_utf8_buffer().size() > 16896:
		_send_one(cli, {"t": "err", "code": "bad_msg", "msg": "Fotoğraf boyutu sınırı aşıldı."})
		return
	var now_ms := Time.get_ticks_msec()
	if avatar_rate_limit_ms > 0 and now_ms - int(cli.get("last_avatar_ms", -100000)) < avatar_rate_limit_ms:
		_send_one(cli, {"t": "err", "code": "rate", "msg": "Fotoğraf 10 sn'de bir değiştirilebilir."})
		return
	if not msg.has("data") or not (msg["data"] is String):
		_send_one(cli, {"t": "err", "code": "bad_msg", "msg": "Geçersiz avatar verisi."})
		return
	var data: String = msg["data"]
	var slot := int(cli["slot"])
	if data.is_empty():
		cli["last_avatar_ms"] = now_ms
		(lob["avatars"] as Dictionary).erase(slot)
		_broadcast(lob, {"t": "avatar", "slot": slot, "data": ""})
		return
	var decoded := Marshalls.base64_to_raw(data)
	if not AvatarStore.is_valid_avatar_bytes(decoded, AvatarStore.MAX_BYTES):
		_send_one(cli, {"t": "err", "code": "bad_msg", "msg": "Geçersiz görüntü biçimi veya boyutu."})
		return
	cli["last_avatar_ms"] = now_ms
	lob["avatars"][slot] = data
	_broadcast(lob, {"t": "avatar", "slot": slot, "data": data})


func _start_match(lob: Dictionary, req: Dictionary = {}, host_slot := 0) -> void:
	var clients: Dictionary = lob["clients"]
	var max_p := int(lob["max_players"])
	var by_slot: Dictionary = {}
	for cli: Dictionary in clients.values():
		by_slot[int(cli["slot"])] = cli
	var slots: Array = []
	for s in max_p:
		if by_slot.has(s):
			var c: Dictionary = by_slot[s]
			slots.append({
				"slot": s,
				"kind": "human",
				"client_id": c["client_id"],
				"name": c["name"],
			})
		elif bool(lob["fill_bots"]):
			slots.append({
				"slot": s,
				"kind": "bot",
				"name": "Bot %d" % (s + 1),
				"level": 1,
			})
	lob["state"] = "playing"
	lob["frame"] = 0
	lob["inputs"].clear()
	lob["hashes"].clear()
	lob["rematch_voters"] = []
	lob["match_slots"] = slots
	var seed_val := _next_seed
	_next_seed += 17
	var start_msg := {
		"t": "start",
		"seed": seed_val,
		"arena": lob["arena"],
		"modifiers": lob.get("modifiers", MatchSetup.default_modifiers()),
		"slots": slots,
		"tick_rate": 60,
		"ticks_per_frame": 3,
		"input_delay": 3,
		"start_frame": 0,
	}
	# Gerçek sunucu gibi (limits.ts parseDirectStart): geçerli LAN/P2P isteğinde kare zamanlayıcısı yok, ev sahibi kesinleştirir.
	var tpf_req := int(req.get("tpf", 0))
	var d_req := int(req.get("d", 0))
	var mode_req := str(req.get("mode", ""))
	if (mode_req == "p2p" or mode_req == "lan") and tpf_req in [1, 3] and d_req >= 1 and d_req <= 12:
		start_msg["mode"] = mode_req
		start_msg["host_slot"] = host_slot
		start_msg["ticks_per_frame"] = tpf_req
		start_msg["input_delay"] = d_req
		lob["p2p"] = true
	else:
		lob["p2p"] = false
	_broadcast(lob, start_msg)


func _check_hash(lob: Dictionary, frame: int, slot: int, h: String) -> void:
	if not lob["hashes"].has(frame):
		lob["hashes"][frame] = {}
	var map: Dictionary = lob["hashes"][frame]
	for other_slot in map.keys():
		if str(map[other_slot]) != h:
			_broadcast(lob, {"t": "err", "code": "desync", "msg": "Senkron bozuldu."})
			lob["state"] = "waiting"
			return
	map[slot] = h


func _free_slot(lob: Dictionary) -> int:
	var used := {}
	for c: Dictionary in lob["clients"].values():
		used[int(c["slot"])] = true
	for s in int(lob["max_players"]):
		if not used.has(s):
			return s
	return -1


func _has_host(lob: Dictionary) -> bool:
	for c: Dictionary in lob["clients"].values():
		if bool(c["host"]):
			return true
	return false


func _public_summary(lob: Dictionary) -> Dictionary:
	return {
		"id": lob["id"],
		"name": lob["name"],
		"visibility": lob["visibility"],
		"has_password": not str(lob["password_hash"]).is_empty(),
		"players": (lob["clients"] as Dictionary).size(),
		"max_players": lob["max_players"],
		"state": lob["state"],
		"arena": lob["arena"],
		"lan_only": bool(lob.get("lan_only", false)),
		"transport_order": (lob.get("transport_order", NetProtocol.DEFAULT_TRANSPORT_ORDER) as Array).duplicate(),
	}


func _lobby_state_for(lob: Dictionary, include_invite: bool) -> Dictionary:
	var players: Array = []
	for c: Dictionary in lob["clients"].values():
		players.append({
			"slot": c["slot"],
			"name": c["name"],
			"ping_ms": c["ping_ms"],
			"ready": c["ready"],
			"host": c["host"],
			"connected": c["connected"],
		})
	players.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["slot"]) < int(b["slot"]))
	var out := {
		"id": lob["id"],
		"name": lob["name"],
		"visibility": lob["visibility"],
		"listed": lob["listed"],
		"has_password": not str(lob["password_hash"]).is_empty(),
		"max_players": lob["max_players"],
		"arena": lob["arena"],
		"fill_bots": lob["fill_bots"],
		"lan_only": bool(lob.get("lan_only", false)),
		"transport_order": (lob.get("transport_order", NetProtocol.DEFAULT_TRANSPORT_ORDER) as Array).duplicate(),
		"modifiers": lob.get("modifiers", MatchSetup.default_modifiers()),
		"state": lob["state"],
		"players": players,
	}
	if include_invite:
		out["invite_url"] = lob["invite_url"]
	return out


func _broadcast_lobby(lob: Dictionary) -> void:
	for cli: Dictionary in lob["clients"].values():
		var st := _lobby_state_for(lob, bool(cli["host"]))
		st["t"] = "lobby"
		_send_one(cli, st)


func _broadcast(lob: Dictionary, data: Dictionary) -> void:
	var txt := JSON.stringify(data)
	for cli: Dictionary in lob["clients"].values():
		if cli["send"] is Callable and (cli["send"] as Callable).is_valid():
			(cli["send"] as Callable).call(txt)


func _send_one(cli: Dictionary, data: Dictionary) -> void:
	if cli["send"] is Callable and (cli["send"] as Callable).is_valid():
		(cli["send"] as Callable).call(JSON.stringify(data))


func _reject(on_msg: Callable, code: String, msg: String) -> Dictionary:
	if on_msg.is_valid():
		on_msg.call(JSON.stringify({"t": "err", "code": code, "msg": msg}))
	return {"ok": false, "code": code, "msg": msg}
