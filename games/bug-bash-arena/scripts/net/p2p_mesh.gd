## P2P bağlantı ağı (T-75): bekleme odasında ev sahibi ↔ her misafir için bir NetLink kurar (yıldız topoloji),
## 5 Hz ping ile RTT ölçer ve maç başlatırken P2P mi relay mi kararını verir. Sinyalleşme NetClient `sig` ile (DO aktarır).
## Ev sahibi teklif eder; misafir yalnız ev sahibinden gelen `offer` ile bağlantı açar.
## Bağlantılar maçlar arasında açık kalır; maç trafiği MatchChannel.Host/Guest üzerinden aynı bağlantılardan akar.
class_name P2PMesh
extends Node

signal links_changed()
## Bağlantı açıldı (maç sürerken de): OnlineSession bunu etkin MatchChannel'a iletir (yeniden bağlanma, T-80).
signal link_opened(remote_slot: int, link: NetLink)

const PING_INTERVAL_MS := 200
const RTT_WINDOW := 20
const MIN_RTT_SAMPLES := 3
## P2P'de tpf=1 (60 kare/sn) seçmek için en yüksek RTT p95 sınırı (sırasız kanal + yedeklilikle 100 ms'ye kadar akıcı)
const TPF1_MAX_RTT_MS := 100.0
## LAN teklif sinyali öneki: misafir gelen offer'ın LAN (iceServers: [], yalnız host ICE) olduğunu buradan anlar.
const LAN_OFFER_PREFIX := "@lan:"

var client: NetClient
## Testlerde LoopbackLink üretmek için: func(remote_slot: int, offerer: bool[, mode: String]) -> NetLink. Boşsa RtcLink (yalnız web).
var link_factory: Callable
## Kapalıysa her maç relay (ör. ?net=relay bayrağı ya da desteklenmeyen platform).
var enabled := true
## ?net=turn: yalnız TURN (tanı/test). Sunucu TURN vermezse bağlantı kurulamaz → relay.
var relay_only := false

var links: Dictionary = {}          # uzak slot -> NetLink
var _link_modes: Dictionary = {}    # uzak slot -> "lan" | "p2p"
var _attempt_idx: Dictionary = {}   # uzak slot -> direct_transports dizini (sıralı öncelik)
var _active_order: Array = []       # son bilinen lobi transport_order listesi
var _rtt: Dictionary = {}           # uzak slot -> Array[float]
var _retry_at: Dictionary = {}      # uzak slot -> en erken yeniden deneme (ms); başarısız bağlantı spam'i önlenir
var _fails: Dictionary = {}         # uzak slot -> art arda başarısızlık
var _last_ping_ms := 0
var _ping_n := 0
## Tanı (window.__netStats.diag): sig sayıları ve son kopma nedeni
var diag := {"sig_out": 0, "sig_in": 0, "created": 0, "last_fail": "", "fails": 0}


func setup(p_client: NetClient) -> void:
	client = p_client
	client.sig_received.connect(_on_sig)
	client.lobby_updated.connect(_on_lobby)
	client.welcome_received.connect(func(_you: Dictionary, lobby: Dictionary) -> void: _on_lobby(lobby))


func is_supported() -> bool:
	return link_factory.is_valid() or RtcLink.is_supported()


func _process(_delta: float) -> void:
	poll()
	_export_stats()


var _last_stats_ms := 0


## Tanı ve ölçüm (T-79): web'de 0,5 sn'de bir window.__netStats (tools/p2p_smoke.py okur). İçerik yalnız sayılar.
func _export_stats() -> void:
	if not OS.has_feature("web") or client == null:
		return
	var now := Time.get_ticks_msec()
	# Maç sırasında senkron JavaScriptBridge.eval mikro-takılmasını önle: ?perf/?netstats yoksa 2 sn'de bir
	var interval := 500 if (not OnlineSession.active or PerfProbe.exp("netstats") or PerfProbe.exp("perf")) else 2000
	if now - _last_stats_ms < interval:
		return
	_last_stats_ms = now
	var link_info := {}
	for sl in links.keys():
		var l: NetLink = links[sl]
		link_info[str(sl)] = {"open": l.is_open(), "mode": link_mode(int(sl)), "rtt": rtt_ms(int(sl)), "p95": rtt_p95_ms(int(sl))}
	var st := {"slot": client.my_slot, "host": client.is_host, "supported": is_supported(), "links": link_info,
		"transport_order": lobby_transport_order(client.current_lobby),
		"channel": "", "frame": -1, "stall": 0, "late": -1.0,
		"invite_url": str(client.current_lobby.get("invite_url", "")), "diag": diag,
		"turn": has_turn(), "relay_only": relay_only}   # yalnız ev sahibinde dolu (arayüzdeki kopyala linki)
	var ch := OnlineSession.match_channel
	if ch != null:
		st["channel"] = ch.kind()
		if ch is MatchChannel.Host:
			st["late"] = (ch as MatchChannel.Host).late_ratio()
	var eng := OnlineSession.engine
	if OnlineSession.active and eng != null:
		st["frame"] = eng.current_frame
		st["stall"] = eng.stall_ticks
		st["tpf"] = eng.ticks_per_frame
		st["d"] = eng.input_delay
	JavaScriptBridge.eval("window.__netStats = %s;" % JSON.stringify(st), true)


## Bağlantıları ilerletir ve ping yollar. MatchChannel da kendi poll'unda bağlantıları ilerletir; ikisi zararsızdır.
func poll() -> void:
	for link: NetLink in links.values():
		link.poll()
	_retry_pending_links()
	var now := Time.get_ticks_msec()
	if now - _last_ping_ms >= PING_INTERVAL_MS:
		_last_ping_ms = now
		_ping_n += 1
		for link: NetLink in links.values():
			if link.is_open():
				link.send_unreliable({"t": "p", "ts": now})


func _retry_pending_links() -> void:
	if not enabled or not is_supported() or client == null or not client.is_host or client.current_lobby.is_empty():
		return
	var direct := direct_transports(client.current_lobby)
	if direct.is_empty():
		return
	var now := Time.get_ticks_msec()
	for p: Dictionary in client.current_lobby.get("players", []):
		var sl := int(p.get("slot", -1))
		if sl == client.my_slot or not bool(p.get("connected", true)):
			continue
		if not links.has(sl) and now >= int(_retry_at.get(sl, 0)):
			var idx := int(_attempt_idx.get(sl, 0)) % direct.size()
			_create(sl, true, str(direct[idx]))


# ---------------------------------------------------------------- lobi → bağlantılar

static func lobby_transport_order(lobby: Dictionary) -> Array:
	return NetProtocol.normalize_transport_order(lobby.get("transport_order", NetProtocol.DEFAULT_TRANSPORT_ORDER))


static func direct_transports(lobby: Dictionary) -> Array:
	var out: Array = []
	for m in lobby_transport_order(lobby):
		var s := str(m)
		if s == "lan" or s == "p2p":
			out.append(s)
	return out


func link_mode(remote_slot: int) -> String:
	return str(_link_modes.get(remote_slot, ""))


func current_attempt_mode(remote_slot: int, lobby: Dictionary) -> String:
	if _link_modes.has(remote_slot):
		return str(_link_modes[remote_slot])
	var direct := direct_transports(lobby)
	if direct.is_empty():
		return ""
	return str(direct[int(_attempt_idx.get(remote_slot, 0)) % direct.size()])


func host_slot_of(lobby: Dictionary) -> int:
	for p: Dictionary in lobby.get("players", []):
		if bool(p.get("host", false)):
			return int(p.get("slot", -1))
	return -1


func _on_lobby(lobby: Dictionary) -> void:
	var order := lobby_transport_order(lobby)
	if order != _active_order:
		_active_order = order.duplicate()
		_attempt_idx.clear()
		_fails.clear()
		_retry_at.clear()
		close_all()
	var direct := direct_transports(lobby)
	if not enabled or not is_supported() or direct.is_empty() or client == null or client.my_slot < 0:
		close_all()
		return
	var host_slot := host_slot_of(lobby)
	var present: Dictionary = {}    # lobide kaydı olan (bağlı olmasa da: maç içinde dönebilir)
	var connected: Dictionary = {}
	if client.is_host:
		for p: Dictionary in lobby.get("players", []):
			var sl := int(p.get("slot", -1))
			if sl != client.my_slot:
				present[sl] = true
				if bool(p.get("connected", true)):
					connected[sl] = true
	elif host_slot >= 0:
		present[host_slot] = true   # misafir: yalnız ev sahibine (bağlantıyı ev sahibi açar)
	for sl in links.keys():
		if not present.has(sl):
			_drop(int(sl))
	for sl in _attempt_idx.keys():
		if not present.has(sl):
			_attempt_idx.erase(sl)
			_fails.erase(sl)
			_retry_at.erase(sl)
	if client.is_host:
		var now := Time.get_ticks_msec()
		for sl in connected.keys():
			if not links.has(sl) and now >= int(_retry_at.get(sl, 0)):
				var idx := int(_attempt_idx.get(sl, 0)) % direct.size()
				_create(int(sl), true, str(direct[idx]))
	var ch := OnlineSession.match_channel
	if ch is MatchChannel.Guest:
		(ch as MatchChannel.Guest).check_host(lobby)


func _create(remote_slot: int, offerer: bool, mode := "p2p") -> NetLink:
	var link: NetLink
	var is_lan := (mode == "lan")
	if link_factory.is_valid():
		if link_factory.get_argument_count() >= 3:
			link = link_factory.call(remote_slot, offerer, mode)
		else:
			link = link_factory.call(remote_slot, offerer)
	else:
		var rtc := RtcLink.new()
		rtc.sig_out.connect(func(k: String, d: String) -> void:
			if is_instance_valid(client):
				diag["sig_out"] = int(diag["sig_out"]) + 1
				var out_d := (LAN_OFFER_PREFIX + d) if (is_lan and k == "offer") else d
				client.send_sig(remote_slot, k, out_d))
		if not rtc.start(offerer, [] if is_lan else ice_config(), relay_only and not is_lan, is_lan):
			return null
		link = rtc
	if link == null:
		return null
	links[remote_slot] = link
	_link_modes[remote_slot] = mode
	diag["created"] = int(diag["created"]) + 1
	_rtt[remote_slot] = []
	link.message.connect(_on_link_msg.bind(remote_slot))
	link.closed.connect(_on_link_closed.bind(remote_slot))
	link.opened.connect(func() -> void:
		_fails.erase(remote_slot)
		links_changed.emit()
		link_opened.emit(remote_slot, link))
	links_changed.emit()
	return link


## Sunucunun ICE listesi (TURN dahil) varsa o, yoksa varsayılan STUN. Google STUN yedek olarak eklenir.
func ice_config() -> Array:
	if client == null or client.ice_servers.is_empty():
		return RtcLink.DEFAULT_ICE
	var out := client.ice_servers.duplicate(true)
	out.append({"urls": ["stun:stun.l.google.com:19302"]})
	return out


func has_turn() -> bool:
	if client == null:
		return false
	for s: Dictionary in client.ice_servers:
		for u: String in s.get("urls", []):
			if u.begins_with("turn"):
				return true
	return false


func _drop(remote_slot: int) -> void:
	var link: NetLink = links.get(remote_slot)
	links.erase(remote_slot)
	_link_modes.erase(remote_slot)
	_rtt.erase(remote_slot)
	if link != null:
		link.close()
	links_changed.emit()


func close_all() -> void:
	for sl in links.keys():
		_drop(int(sl))


func _on_sig(from_slot: int, kind: String, data: String) -> void:
	diag["sig_in"] = int(diag["sig_in"]) + 1
	if not enabled or not is_supported():
		return
	var payload := data
	var mode := "p2p"
	if kind == "offer" and payload.begins_with(LAN_OFFER_PREFIX):
		mode = "lan"
		payload = payload.substr(LAN_OFFER_PREFIX.length())
	if not links.has(from_slot):
		# Misafir: ev sahibinin yeni teklifi → yeni bağlantı. (Ev sahibi gelen teklifi kabul etmez.)
		if kind != "offer" or client.is_host:
			return
		if _create(from_slot, false, mode) == null:
			return
	elif kind == "offer" and not client.is_host:
		# Ev sahibi yeniden teklif etti (ör. sayfa yeniledi veya sıradaki taşımaya geçti): eskisini kapat, baştan kur
		_drop(from_slot)
		if _create(from_slot, false, mode) == null:
			return
	(links[from_slot] as NetLink).apply_sig(kind, payload)


func _on_link_msg(msg: Dictionary, remote_slot: int) -> void:
	match str(msg.get("t", "")):
		"p":
			(links[remote_slot] as NetLink).send_unreliable({"t": "po", "ts": msg.get("ts", 0)})
		"po":
			var rtt := float(Time.get_ticks_msec() - int(msg.get("ts", 0)))
			var arr: Array = _rtt.get(remote_slot, [])
			arr.append(rtt)
			while arr.size() > RTT_WINDOW:
				arr.pop_front()
			_rtt[remote_slot] = arr


func _on_link_closed(reason: String, remote_slot: int) -> void:
	diag["last_fail"] = reason
	diag["fails"] = int(diag["fails"]) + 1
	if links.has(remote_slot):
		links.erase(remote_slot)
		_link_modes.erase(remote_slot)
		_rtt.erase(remote_slot)
		if client != null and client.is_host:
			var direct := direct_transports(client.current_lobby)
			var cur_idx := int(_attempt_idx.get(remote_slot, 0))
			if direct.size() > 1 and cur_idx + 1 < direct.size():
				# Sıradaki doğrudan taşımaya (ör. LAN -> P2P) beklemeden geç
				_attempt_idx[remote_slot] = cur_idx + 1
				_retry_at[remote_slot] = Time.get_ticks_msec()
			else:
				_attempt_idx[remote_slot] = 0
				# Ev sahibi tekrar dener: 2, 4, 8 … en çok 30 sn sonra
				var n := int(_fails.get(remote_slot, 0)) + 1
				_fails[remote_slot] = n
				_retry_at[remote_slot] = Time.get_ticks_msec() + mini(30000, 1000 * (1 << mini(n, 5)))
		links_changed.emit()


# ---------------------------------------------------------------- ölçüm ve karar

func rtt_ms(remote_slot: int) -> float:
	var arr: Array = _rtt.get(remote_slot, [])
	if arr.is_empty():
		return -1.0
	var s := arr.duplicate()
	s.sort()
	return float(s[s.size() / 2])


func rtt_p95_ms(remote_slot: int) -> float:
	var arr: Array = _rtt.get(remote_slot, [])
	if arr.is_empty():
		return -1.0
	var s := arr.duplicate()
	s.sort()
	return float(s[mini(s.size() - 1, int(ceil(s.size() * 0.95)) - 1)])


func link_ready(remote_slot: int) -> bool:
	var link: NetLink = links.get(remote_slot)
	return link != null and link.is_open() and (_rtt.get(remote_slot, []) as Array).size() >= MIN_RTT_SAMPLES


## Ev sahibi: tüm bağlı insan misafirler belirtilen doğrudan moda hazır mı?
func ready_for_lan(lobby: Dictionary) -> bool:
	if not enabled or not is_supported() or client == null or not client.is_host:
		return false
	var any_guest := false
	for p: Dictionary in lobby.get("players", []):
		var sl := int(p.get("slot", -1))
		if sl == client.my_slot or not bool(p.get("connected", true)):
			continue
		any_guest = true
		if not link_ready(sl) or link_mode(sl) != "lan":
			return false
	return any_guest


## Ev sahibi: tüm bağlı insan misafirler P2P'ye (veya LAN dahil doğrudan WebRTC'ye) hazır mı?
func ready_for_p2p(lobby: Dictionary) -> bool:
	if not enabled or not is_supported() or client == null or not client.is_host:
		return false
	var any_guest := false
	for p: Dictionary in lobby.get("players", []):
		var sl := int(p.get("slot", -1))
		if sl == client.my_slot or not bool(p.get("connected", true)):
			continue
		any_guest = true
		if not link_ready(sl):
			return false
	return any_guest


## Lobi bağlantı öncelik sırasına göre maç başlatma kararı verir.
## Dönüş: {ok: true, mode: "lan"|"p2p"|"relay", tpf?, d?} | {ok: false, reason: String}
func resolve_start_transport(lobby: Dictionary) -> Dictionary:
	var order := lobby_transport_order(lobby)
	var guests: Array = []
	for p: Dictionary in lobby.get("players", []):
		var sl := int(p.get("slot", -1))
		if client != null and sl == client.my_slot:
			continue
		if bool(p.get("connected", true)):
			guests.append(sl)
	# Yalnız ev sahibi + botlar: ağ bağlantısı gerekmez; relay açıksa relay, değilse ilk mod.
	if guests.is_empty():
		if order.has("relay"):
			return {"ok": true, "mode": "relay"}
		var first := str(order[0])
		if first == "lan":
			return {"ok": true, "mode": "lan", "tpf": 1, "d": 1}
		return {"ok": true, "mode": "p2p", "tpf": 1, "d": 2}
	for m in order:
		var mode := str(m)
		if mode == "lan":
			if ready_for_lan(lobby):
				var lprm := choose_lan_params(max_guest_rtt_p95(lobby))
				return {"ok": true, "mode": "lan", "tpf": int(lprm["tpf"]), "d": int(lprm["d"])}
		elif mode == "p2p":
			if ready_for_p2p(lobby):
				var pprm := choose_params(max_guest_rtt_p95(lobby))
				return {"ok": true, "mode": "p2p", "tpf": int(pprm["tpf"]), "d": int(pprm["d"])}
		elif mode == "relay":
			return {"ok": true, "mode": "relay"}
	if not is_supported() or not enabled:
		return {"ok": false, "reason": "Bu tarayıcıda doğrudan bağlantı (LAN/P2P) desteklenmiyor ve Cloudflare sunucu yedeği kapalı."}
	var names := NetProtocol.format_transport_order(order)
	return {"ok": false, "reason": "Seçili bağlantı (%s) henüz hazır değil ve Cloudflare yedeği kapalı." % names}


## LAN için akıcı ve düşük yük parametreleri: tpf=2 (30 Hz ağ karesi, 60 Hz tam simülasyon)
## mobil Wi-Fi/hotspot paket fırtınasını yarıya indirir; d=2 (66 ms) geç girdi düşmesini önler.
static func choose_lan_delay(rtt_p95: float) -> int:
	if rtt_p95 <= 45.0:
		return 2
	return choose_delay_for_tpf(rtt_p95, 2)


static func choose_lan_params(max_rtt_p95: float) -> Dictionary:
	return {"tpf": 2, "d": choose_lan_delay(max_rtt_p95)}


## {tpf, d}: en yüksek misafir RTT p95'ine göre. tpf=2 (30 Hz ağ) <=65 ms RTT'de mobil/masaüstü en akıcı denge.
static func choose_params(max_rtt_p95: float) -> Dictionary:
	var tpf := 2 if max_rtt_p95 <= 65.0 else 3
	return {"tpf": tpf, "d": choose_delay_for_tpf(max_rtt_p95, tpf)}


## Aktif tpf için en düşük güvenli girdi gecikmesi (p95 zaten jitter'ı içerir).
static func choose_delay_for_tpf(rtt_p95: float, tpf: int) -> int:
	if tpf <= 1:
		return clampi(int(ceil((rtt_p95 + 16.667 + 4.0) / 16.667)), 2, 12)
	var frame_ms := 16.667 * float(tpf)
	return clampi(int(ceil((rtt_p95 + frame_ms + 10.0) / frame_ms)), 2, 8)


func max_guest_rtt_p95(lobby: Dictionary) -> float:
	var worst := 0.0
	for p: Dictionary in lobby.get("players", []):
		var sl := int(p.get("slot", -1))
		if sl != client.my_slot and links.has(sl):
			worst = maxf(worst, rtt_p95_ms(sl))
	return worst


## Maç başladığında kanal üretir. start.mode != "p2p" ve != "lan" → relay.
func make_channel(start_msg: Dictionary) -> MatchChannel:
	var mode := str(start_msg.get("mode", "relay"))
	if mode != "p2p" and mode != "lan":
		return MatchChannel.Relay.new(client)
	if client.is_host or client.my_slot == int(start_msg.get("host_slot", -1)):
		return MatchChannel.Host.new(start_msg, links.duplicate())
	var host_slot := int(start_msg.get("host_slot", 0))
	var link: NetLink = links.get(host_slot)
	if link != null and not link.is_open():
		link = null
	# Bağlantı yoksa (sayfa yenilendi, maça yeniden katılım): kanal bekler, açılınca attach + eksik kareler
	var gch := MatchChannel.Guest.new(link, host_slot)
	if link == null:
		gch.relink_timeout_ms = 30000
	return gch


## Maç sürerken açılan bağlantıyı etkin kanala ver (yeniden bağlanma). OnlineSession bağlar.
func route_to_channel(remote_slot: int, link: NetLink, ch: MatchChannel) -> void:
	if ch is MatchChannel.Host:
		(ch as MatchChannel.Host).attach_guest(remote_slot, link)
	elif ch is MatchChannel.Guest and remote_slot == (ch as MatchChannel.Guest).host_slot:
		(ch as MatchChannel.Guest).attach(link)
