## Maç trafiği soyutlaması (T-71/T-73): CommandSource.Online yalnız bununla konuşur.
##  - Relay: bugünkü yol — NetClient + Cloudflare DO (kareyi DO kesinleştirir).
##  - Host:  P2P ev sahibi — HostAuthority yerelde; kendi girdisi beklemeden kesinleşir, misafirlere NetLink ile yayılır.
##  - Guest: P2P misafir — ev sahibine tek NetLink.
## Gelen mesajlar kuyrukta bekler ve poll() içinde yayılır: CommandSource kurulmadan (sahne yüklenirken) gelen
## hiçbir kare kaybolmaz (T-70'teki "sayaç 3'te donar" hatasının P2P karşılığı).
## P2P bağlantı mesajları (NetLink, JSON):
##   misafir → ev sahibi: {t:"in", f, c} girdi; {t:"h", f, h} senkron özeti (f = özetin sim karesi)
##   ev sahibi → misafir: {t:"fr", f, c}; {t:"left", slot, from_f}; {t:"abort", reason, slot?}
##   iki yön (P2PMesh): {t:"p", ts} / {t:"po", ts} ping — kanal bunları yok sayar.
class_name MatchChannel
extends RefCounted

signal frame_received(frame: int, commands: Array)
signal catchup_received(from_frame: int, frames: Array, events: Array)
signal player_left(slot: int, from_frame: int)
## P2P maç sürdürülemez: reason = "host_left" | "desync" | "guest_lost"
signal match_aborted(reason: String)
## Ev sahibi geç girdi bildirdiğinde misafirin gönderim karesini anında hizalaması için
signal host_frame_hint(frame: int)

var _inbox: Array = []


func kind() -> String:
	return "base"


func send_input(_frame: int, _cmds: Array, _state_hash := "") -> void:
	pass


func poll() -> void:
	_pump()
	_flush()


func close() -> void:
	pass


func _pump() -> void:
	pass


func _queue(msg: Dictionary) -> void:
	_inbox.append(msg)


func _flush() -> void:
	while not _inbox.is_empty():
		var msg: Dictionary = _inbox.pop_front()
		match str(msg.get("t", "")):
			"fr":
				frame_received.emit(int(msg.get("f", 0)), msg.get("c", []))
			"catchup":
				catchup_received.emit(int(msg.get("from_f", 0)), msg.get("frames", []), msg.get("events", []))
			"left":
				player_left.emit(int(msg.get("slot", -1)), int(msg.get("from_f", 0)))
			"abort":
				match_aborted.emit(str(msg.get("reason", "")))


# ======================================================================== Relay (DO)

class Relay extends MatchChannel:
	var client: NetClient

	func _init(p_client: NetClient) -> void:
		client = p_client
		# Sahne yüklenirken NetClient'ın biriktirdikleri (T-70) — sırayla
		for msg: Dictionary in client.take_match_backlog():
			_queue(msg)
		client.frame_received.connect(_on_fr)
		client.catchup_received.connect(_on_catchup)
		client.player_left.connect(_on_left)

	func kind() -> String:
		return "relay"

	func send_input(frame: int, cmds: Array, state_hash := "") -> void:
		if is_instance_valid(client):
			client.send_input(frame, cmds, state_hash)

	func _on_fr(f: int, c: Array) -> void:
		_queue({"t": "fr", "f": f, "c": c})

	func _on_catchup(from_f: int, frames: Array, events: Array) -> void:
		_queue({"t": "catchup", "from_f": from_f, "frames": frames, "events": events})

	func _on_left(slot: int, from_f: int) -> void:
		_queue({"t": "left", "slot": slot, "from_f": from_f})

	func close() -> void:
		if not is_instance_valid(client):
			return
		if client.frame_received.is_connected(_on_fr):
			client.frame_received.disconnect(_on_fr)
		if client.catchup_received.is_connected(_on_catchup):
			client.catchup_received.disconnect(_on_catchup)
		if client.player_left.is_connected(_on_left):
			client.player_left.disconnect(_on_left)


# ======================================================================== Host (P2P otorite)

class Host extends MatchChannel:
	## Kopan misafirin dönmesi için süre (girdileri bu sürede boş sayılır); dolarsa bota devredilir. T-80
	var guest_grace_ms := 30000
	## Yeniden bağlanan misafire tek mesajda en çok bu kadar kare (DataChannel mesaj boyutu)
	const CATCHUP_CHUNK := 250
	## Sayfa yenileyen misafir maçın başından yetişebilsin: 10 dk geçmiş (tpf=1'de 36000 kare, ~2 MB)
	const HISTORY_SECONDS := 600.0
	## Sırasız kanal yedekliliği: her `fb` paketi son bu kadar kareyi taşır (1-3 paket kaybında 0 bekleme)
	const REDUNDANT_FRAMES_TPF1 := 4
	const REDUNDANT_FRAMES_TPF3 := 2
	const NEED_DIRECT_MAX := 16

	var authority: HostAuthority
	var host_slot: int = 0
	var links: Dictionary = {}       # misafir slot -> NetLink
	var stats := {"frames": 0, "late": 0, "accepted": 0, "rejoins": 0}
	var _lost_at: Dictionary = {}    # misafir slot -> kopma anı (ms)
	var _aborted := false
	## Yetişme parçaları: her _pump'ta misafir başına 1 parça (hepsi birden giderse WebRTC alma tamponu taşar). v1.2
	var _catchup_q: Dictionary = {}  # misafir slot -> Array[Dictionary]
	var _recent_frames: Array = []   # [[f, c], ...]
	var _seen_in: Dictionary = {}    # misafir slot -> {frame: true}
	var _last_guest_move: Dictionary = {}   # misafir slot -> [mx, my] (tek paket kaybında karakter fren yapmasın)
	var _miss_streak: Dictionary = {}       # misafir slot -> art arda eksik kare sayısı
	var _salvaged_for: Dictionary = {}      # misafir slot -> geç girdiden kurtarılmış hedef kare
	var _last_sync_hint_ms: Dictionary = {} # misafir slot -> son sync ipucu zamanı (ms)
	const MAX_HOLD_MISS_FRAMES := 3
	const SYNC_HINT_COOLDOWN_MS := 150

	func _init(start_msg: Dictionary, p_links: Dictionary) -> void:
		host_slot = int(start_msg.get("host_slot", 0))
		var humans: Array = []
		for entry: Dictionary in start_msg.get("slots", []):
			if str(entry.get("kind", "human")) == "human":
				humans.append(int(entry.get("slot", 0)))
		authority = HostAuthority.new(humans, host_slot, int(start_msg.get("ticks_per_frame", 3)),
			int(start_msg.get("start_frame", 0)), HISTORY_SECONDS)
		for slot in p_links.keys():
			var sl := int(slot)
			var link: NetLink = p_links[slot]
			if sl != host_slot and authority.has_human(sl) and link.is_open():
				_bind(sl, link)
		# Maç başında bağlantısı olmayan insan misafir: hemen bota devredilir (herkes aynı karede)
		for sl: int in humans:
			if sl != host_slot and not links.has(sl):
				_drop_guest(sl)

	func kind() -> String:
		return "host"

	func _bind(slot: int, link: NetLink) -> void:
		links[slot] = link
		link.message.connect(_on_link_msg.bind(slot))
		link.closed.connect(_on_link_closed.bind(slot))

	func _unbind(slot: int) -> void:
		var link: NetLink = links.get(slot)
		links.erase(slot)
		_catchup_q.erase(slot)
		if link == null:
			return
		if link.message.is_connected(_on_link_msg):
			link.message.disconnect(_on_link_msg)
		if link.closed.is_connected(_on_link_closed):
			link.closed.disconnect(_on_link_closed)

	## Maç sürerken misafirle yeni bağlantı açıldı (P2PMesh): kopmuşsa geri al. Misafir `hello{from_f}` ile
	## hangi kareden itibaren eksiği olduğunu söyler, ona `catchup` gider.
	func attach_guest(slot: int, link: NetLink) -> void:
		if _aborted or slot == host_slot:
			return
		if not authority.has_human(slot):
			link.send({"t": "abort", "reason": "too_late"})   # süre doldu, slot bota geçti
			return
		if links.get(slot) == link:
			return
		_unbind(slot)
		_bind(slot, link)
		_lost_at.erase(slot)

	## Ev sahibinin kendi paketi: hedef kare yok sayılır; sıradaki kareye yazılır ve kare hemen kesinleşir.
	## Tempo = ev sahibinin fizik tick'i (her ticks_per_frame tick'te bir kare).
	func send_input(frame: int, cmds: Array, state_hash := "") -> void:
		if _aborted:
			return
		if state_hash != "":
			_check_hash(authority.submit_hash(host_slot, frame, state_hash))
			return
		var cur_f := authority.next_frame()
		# Tekil Wi-Fi paket kaybında misafir karakteri zınk diye durmasın (ağırlaşma hissi):
		# En fazla MAX_HOLD_MISS_FRAMES kare boyunca yalnız son yön devam ettirilir (bomba/eylem asla tekrarlanmaz).
		for sl_var in authority.active_human_slots():
			var sl := int(sl_var)
			if sl == host_slot or _lost_at.has(sl):
				continue
			if authority.has_input(sl, cur_f):
				_miss_streak[sl] = 0
			else:
				var streak := int(_miss_streak.get(sl, 0)) + 1
				_miss_streak[sl] = streak
				if streak <= MAX_HOLD_MISS_FRAMES and _last_guest_move.has(sl):
					var mv: Array = _last_guest_move[sl]
					if int(mv[0]) != 0 or int(mv[1]) != 0:
						var hold: Array = []
						for _ti in authority.ticks_per_frame:
							hold.append([int(mv[0]), int(mv[1]), 0, 0])
						authority.submit_input(sl, cur_f, hold)
		authority.submit_input(host_slot, cur_f, cmds)
		var fr := authority.finalize_next_frame()
		stats["frames"] = int(stats["frames"]) + 1
		var f_num := int(fr["f"])
		var f_cmds: Array = fr["c"]
		var keep := REDUNDANT_FRAMES_TPF1 if authority.ticks_per_frame == 1 else REDUNDANT_FRAMES_TPF3
		_recent_frames.append([f_num, f_cmds])
		while _recent_frames.size() > keep:
			_recent_frames.pop_front()
		_broadcast_unreliable({"t": "fb", "b": _recent_frames.duplicate()})
		_queue({"t": "fr", "f": f_num, "c": f_cmds})
		_flush()   # yerel motor aynı tick'te koşsun (0 ağ gecikmesi)

	func _pump() -> void:
		for link: NetLink in links.values():
			link.poll()
		for sl in _catchup_q.keys():
			var q: Array = _catchup_q[sl]
			var lk: NetLink = links.get(sl)
			if lk == null or q.is_empty():
				_catchup_q.erase(sl)
				continue
			lk.send(q.pop_front())
		if _lost_at.is_empty():
			return
		var now := Time.get_ticks_msec()
		for sl in _lost_at.keys():
			if now - int(_lost_at[sl]) > guest_grace_ms:
				_lost_at.erase(sl)
				_drop_guest(int(sl))

	func _on_link_msg(msg: Dictionary, slot: int) -> void:
		if _aborted:
			return
		match str(msg.get("t", "")):
			"in":
				_submit_guest_input(slot, int(msg.get("f", -1)), msg.get("c", null))
			"ib":
				for item: Variant in msg.get("b", []):
					if item is Array and (item as Array).size() >= 2:
						_submit_guest_input(slot, int((item as Array)[0]), (item as Array)[1])
			"h":
				_check_hash(authority.submit_hash(slot, int(msg.get("f", -1)), str(msg.get("h", ""))))
			"need":
				_send_needed(slot, int(msg.get("from_f", 0)))
			"hello":
				_send_catchup(slot, int(msg.get("from_f", 0)))

	func _submit_guest_input(slot: int, frame: int, raw_cmds: Variant) -> void:
		if frame < 0:
			return
		if not _seen_in.has(slot):
			_seen_in[slot] = {}
		var seen: Dictionary = _seen_in[slot]
		if seen.has(frame):
			return
		seen[frame] = true
		if seen.size() > 64:
			var cutoff := authority.next_frame() - 32
			for k in seen.keys():
				if int(k) < cutoff:
					seen.erase(k)
		var valid := authority.validate_frame_cmds(raw_cmds)
		if not valid.is_empty():
			var last_t: Array = valid[valid.size() - 1]
			_last_guest_move[slot] = [int(last_t[0]), int(last_t[1])]
		var r := authority.submit_input(slot, frame, raw_cmds)
		if bool(r["accepted"]):
			stats["accepted"] = int(stats["accepted"]) + 1
			if int(_salvaged_for.get(slot, -1)) == frame:
				_salvaged_for.erase(slot)
		elif bool(r["late"]):
			stats["late"] = int(stats["late"]) + 1
			# 1-3 kare gecikmiş girdi çöpe gitmesin (özellikle bomba/dönüş basışları kaybolmasın):
			# sıradaki kesinleşecek karede henüz girdi yoksa oraya kurtar ve misafire hizalama ipucu yolla.
			var cur_f := authority.next_frame()
			if not valid.is_empty() and frame >= cur_f - 3 and not authority.has_input(slot, cur_f):
				authority.submit_input(slot, cur_f, valid)
				_salvaged_for[slot] = cur_f
			var now := Time.get_ticks_msec()
			if now - int(_last_sync_hint_ms.get(slot, 0)) >= SYNC_HINT_COOLDOWN_MS:
				_last_sync_hint_ms[slot] = now
				var lk: NetLink = links.get(slot)
				if lk != null:
					lk.send_unreliable({"t": "sync", "f": cur_f})

	func _send_needed(slot: int, from_f: int) -> void:
		var link: NetLink = links.get(slot)
		if link == null:
			return
		var cu := authority.get_catchup(-1, maxi(0, from_f))
		if not bool(cu.get("ok", false)):
			link.send({"t": "abort", "reason": "too_late"})
			return
		var frames: Array = cu["frames"]
		if frames.is_empty():
			return
		if frames.size() <= NEED_DIRECT_MAX:
			var bundle: Array = []
			for fr: Dictionary in frames:
				bundle.append([int(fr["f"]), fr["c"]])
			link.send({"t": "fb", "b": bundle})
			return
		_send_catchup(slot, from_f)

	func _send_catchup(slot: int, from_f: int) -> void:
		var link: NetLink = links.get(slot)
		if link == null:
			return
		var cu := authority.get_catchup(-1, maxi(0, from_f))
		if not bool(cu.get("ok", false)):
			link.send({"t": "abort", "reason": "too_late"})
			return
		stats["rejoins"] = int(stats["rejoins"]) + 1
		var frames: Array = cu["frames"]
		var start := int(cu["from_f"])
		var q: Array = []
		var i := 0
		while true:
			var part := frames.slice(i, i + CATCHUP_CHUNK)
			var last := i + CATCHUP_CHUNK >= frames.size()
			q.append({"t": "catchup", "from_f": start + i, "frames": part, "events": cu["events"] if last else [],
				"last": last})
			i += CATCHUP_CHUNK
			if last:
				break
		link.send(q.pop_front())   # ilk parça hemen, kalanlar _pump'ta birer birer (yeni hello eski kuyruğu değiştirir)
		_catchup_q[slot] = q

	func _on_link_closed(_reason: String, slot: int) -> void:
		if links.has(slot):
			_unbind(slot)
			_lost_at[slot] = Time.get_ticks_msec()   # süre içinde dönerse attach_guest ile devam

	func _drop_guest(slot: int) -> void:
		if not authority.has_human(slot):
			return
		var from_f := authority.remove_human_slot(slot)
		var msg := {"t": "left", "slot": slot, "from_f": from_f}
		_broadcast(msg)
		_queue(msg)

	func _check_hash(bad_slot: int) -> void:
		if bad_slot < 0:
			return
		_aborted = true
		_broadcast({"t": "abort", "reason": "desync", "slot": bad_slot})
		_queue({"t": "abort", "reason": "desync"})

	func _broadcast(msg: Dictionary) -> void:
		for link: NetLink in links.values():
			link.send(msg)

	func _broadcast_unreliable(msg: Dictionary) -> void:
		if links.is_empty():
			return
		# 4 oyunculu maçta 3 misafir için JSON serileştirmeyi 3 kez değil 1 kez yap
		var raw := JSON.stringify(msg).to_utf8_buffer()
		for link: NetLink in links.values():
			link.send_raw_unreliable(raw, msg)

	func late_ratio() -> float:
		var total := int(stats["late"]) + int(stats["accepted"])
		return 0.0 if total == 0 else float(stats["late"]) / float(total)

	func lost_slots() -> Array:
		return _lost_at.keys()

	func close() -> void:
		for slot in links.keys():
			_unbind(int(slot))
		_lost_at.clear()


# ======================================================================== Guest (P2P misafir)

class Guest extends MatchChannel:
	## Ev sahibinden bu kadar süre kare gelmezse maç biter (sekme arka planda / makine uyudu). T-77
	var host_timeout_ms := 30000
	## Bağlantı koptuktan / yeni kurulmadan bu kadar süre içinde yeni bağlantı gelmezse maç biter. T-80
	var relink_timeout_ms := 30000
	const REDUNDANT_INPUTS := 3
	const GAP_NEED_DELAY_MS := 25
	const NEED_COOLDOWN_MS := 50
	var link: NetLink = null
	var host_slot := 0
	var _last_fr_ms := -1
	var _next_need_f := 0           # kesintisiz alınan karelerden sonraki ilk eksik kare (hello/need buradan ister)
	var _max_fr_f := -1             # canlı "fr"/"fb" ile gelen en büyük kare
	var _waiting_since_ms := -1     # bağlantı yok / yetişme bekleniyor
	var _hello_at_ms := -1
	var _catching_up := false
	var _ended := false
	var _recent_inputs: Array = []  # [[f, c], ...]
	var _got_frames: Dictionary = {}
	var _gap_since_ms := -1
	var _last_need_ms := -1
	## Testler için sanal saat ({"ms": int}); boşsa gerçek saat
	var clock: Dictionary = {}

	func _now() -> int:
		return int(clock["ms"]) if clock.has("ms") else Time.get_ticks_msec()

	## p_link null olabilir (sayfa yenilendi, bağlantı henüz kurulmadı): P2PMesh attach() ile verir.
	func _init(p_link: NetLink, p_host_slot := 0) -> void:
		host_slot = p_host_slot
		_waiting_since_ms = _now()
		if p_link != null and p_link.is_open():
			attach(p_link, false)

	func kind() -> String:
		return "guest"

	## Ev sahibine (yeni) bağlantı. rejoin=true: eksik kareleri iste (hello).
	func attach(p_link: NetLink, rejoin := true) -> void:
		if _ended or p_link == link:
			return
		_detach()
		link = p_link
		link.message.connect(_on_msg)
		link.closed.connect(_on_closed)
		_waiting_since_ms = -1
		if rejoin:
			_catching_up = true
			_recent_inputs.clear()
			_got_frames.clear()
			_gap_since_ms = -1
			_last_need_ms = -1
			_send_hello()

	func _detach() -> void:
		if link == null:
			return
		if link.message.is_connected(_on_msg):
			link.message.disconnect(_on_msg)
		if link.closed.is_connected(_on_closed):
			link.closed.disconnect(_on_closed)
		link = null

	func _send_hello() -> void:
		_hello_at_ms = _now()
		if link != null:
			link.send({"t": "hello", "from_f": _next_need_f})

	func is_reconnecting() -> bool:
		return link == null or _catching_up

	func send_input(frame: int, cmds: Array, state_hash := "") -> void:
		if link == null or _catching_up:
			return
		if state_hash != "":
			link.send({"t": "h", "f": frame, "h": state_hash})
			return
		if not _recent_inputs.is_empty() and int((_recent_inputs[_recent_inputs.size() - 1] as Array)[0]) == frame:
			_recent_inputs[_recent_inputs.size() - 1] = [frame, cmds]
		else:
			_recent_inputs.append([frame, cmds])
			while _recent_inputs.size() > REDUNDANT_INPUTS:
				_recent_inputs.pop_front()
		link.send_unreliable({"t": "ib", "b": _recent_inputs.duplicate()})

	func _pump() -> void:
		if link != null:
			link.poll()
		if _ended:
			return
		var now := _now()
		if link == null:
			if _waiting_since_ms >= 0 and now - _waiting_since_ms > relink_timeout_ms:
				_end("host_left")
			return
		if _catching_up and now - _hello_at_ms > 1000:
			_send_hello()   # hello ya da catchup kaybolduysa (bağlantı yeni açıldı) tekrar iste
		if not _catching_up and _gap_since_ms >= 0 and now - _gap_since_ms >= GAP_NEED_DELAY_MS \
				and (_last_need_ms < 0 or now - _last_need_ms >= NEED_COOLDOWN_MS):
			_last_need_ms = now
			link.send({"t": "need", "from_f": _next_need_f})
		if not _catching_up and host_silent_ms() > host_timeout_ms:
			_end("host_left")

	## Son kareden beri geçen süre (ms); henüz kare gelmediyse 0. HUD "Ev sahibi bekleniyor" için.
	func host_silent_ms() -> int:
		if link == null and _waiting_since_ms >= 0:
			return _now() - _waiting_since_ms
		return 0 if _last_fr_ms < 0 else _now() - _last_fr_ms

	## Lobi bilgisi (P2PMesh): ev sahibi lobiden ayrıldıysa beklemeden bitir.
	func check_host(lobby: Dictionary) -> void:
		for p: Dictionary in lobby.get("players", []):
			if int(p.get("slot", -1)) == host_slot:
				if not bool(p.get("connected", true)) and link == null:
					_end("host_left")
				return
		if link == null:
			_end("host_left")

	func _handle_frame(f: int, c: Variant) -> void:
		if not (c is Array):
			return
		_last_fr_ms = _now()
		_max_fr_f = maxi(_max_fr_f, f)
		if not _catching_up:
			if f < _next_need_f or _got_frames.has(f):
				return
			if f == _next_need_f:
				_next_need_f += 1
				while _got_frames.has(_next_need_f):
					_got_frames.erase(_next_need_f)
					_next_need_f += 1
				if _got_frames.is_empty():
					_gap_since_ms = -1
			else:
				_got_frames[f] = true
				if _gap_since_ms < 0:
					_gap_since_ms = _now()
		_queue({"t": "fr", "f": f, "c": c})

	func _on_msg(msg: Dictionary) -> void:
		match str(msg.get("t", "")):
			"fb":
				for item: Variant in msg.get("b", []):
					if item is Array and (item as Array).size() >= 2:
						_handle_frame(int((item as Array)[0]), (item as Array)[1])
			"fr":
				_handle_frame(int(msg.get("f", 0)), msg.get("c", []))
			"catchup":
				var frames: Array = msg.get("frames", [])
				var from_f := int(msg.get("from_f", 0))
				_last_fr_ms = _now()
				if from_f <= _next_need_f:
					_next_need_f = maxi(_next_need_f, from_f + frames.size())
					_hello_at_ms = _now()   # ilerleme var: 1 sn'lik yeniden isteme sayacı baştan
				elif _catching_up and _now() - _hello_at_ms > 300:
					_send_hello()   # parça kayboldu (boşluk): kesintisiz son kareden yeniden iste
				if bool(msg.get("last", true)) and from_f <= _next_need_f:
					# yetişme bitti; yetişme sırasında gelen canlı kareler de artık kesintisiz
					_catching_up = false
					_next_need_f = maxi(_next_need_f, _max_fr_f + 1)
					_got_frames.clear()
					_gap_since_ms = -1
				_queue(msg)
			"left":
				_queue(msg)
			"sync":
				host_frame_hint.emit(int(msg.get("f", 0)))
			"abort":
				_ended = true
				_queue(msg)

	func _on_closed(_reason: String) -> void:
		_detach()
		_waiting_since_ms = _now()   # P2PMesh yeni bağlantı kurarsa attach() ile devam

	func _end(reason: String) -> void:
		if _ended:
			return
		_ended = true
		_queue({"t": "abort", "reason": reason})

	func close() -> void:
		_detach()
