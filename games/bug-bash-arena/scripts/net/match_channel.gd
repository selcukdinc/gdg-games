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
	var authority: HostAuthority
	var host_slot: int = 0
	var links: Dictionary = {}       # misafir slot -> NetLink
	var stats := {"frames": 0, "late": 0, "accepted": 0}
	var _aborted := false

	func _init(start_msg: Dictionary, p_links: Dictionary) -> void:
		host_slot = int(start_msg.get("host_slot", 0))
		var humans: Array = []
		for entry: Dictionary in start_msg.get("slots", []):
			if str(entry.get("kind", "human")) == "human":
				humans.append(int(entry.get("slot", 0)))
		authority = HostAuthority.new(humans, host_slot, int(start_msg.get("ticks_per_frame", 3)),
			int(start_msg.get("start_frame", 0)))
		for slot in p_links.keys():
			var sl := int(slot)
			if sl == host_slot or not authority.has_human(sl):
				continue
			var link: NetLink = p_links[slot]
			links[sl] = link
			link.message.connect(_on_link_msg.bind(sl))
			link.closed.connect(_on_link_closed.bind(sl))
		# Maç başında bağlantısı olmayan insan misafir: hemen bota devredilir (herkes aynı karede)
		for sl: int in humans:
			if sl != host_slot and not links.has(sl):
				_drop_guest(sl)

	func kind() -> String:
		return "host"

	## Ev sahibinin kendi paketi: hedef kare yok sayılır; sıradaki kareye yazılır ve kare hemen kesinleşir.
	## Tempo = ev sahibinin fizik tick'i (her ticks_per_frame tick'te bir kare).
	func send_input(frame: int, cmds: Array, state_hash := "") -> void:
		if _aborted:
			return
		if state_hash != "":
			_check_hash(authority.submit_hash(host_slot, frame, state_hash))
			return
		authority.submit_input(host_slot, authority.next_frame(), cmds)
		var fr := authority.finalize_next_frame()
		stats["frames"] = int(stats["frames"]) + 1
		var msg := {"t": "fr", "f": int(fr["f"]), "c": fr["c"]}
		_broadcast(msg)
		_queue(msg)
		_flush()   # yerel motor aynı tick'te koşsun (0 ağ gecikmesi)

	func _pump() -> void:
		for link: NetLink in links.values():
			link.poll()

	func _on_link_msg(msg: Dictionary, slot: int) -> void:
		if _aborted:
			return
		match str(msg.get("t", "")):
			"in":
				var r := authority.submit_input(slot, int(msg.get("f", -1)), msg.get("c", null))
				if bool(r["accepted"]):
					stats["accepted"] = int(stats["accepted"]) + 1
				elif bool(r["late"]):
					stats["late"] = int(stats["late"]) + 1
			"h":
				_check_hash(authority.submit_hash(slot, int(msg.get("f", -1)), str(msg.get("h", ""))))

	func _on_link_closed(_reason: String, slot: int) -> void:
		if links.has(slot):
			links.erase(slot)
			_drop_guest(slot)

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

	func late_ratio() -> float:
		var total := int(stats["late"]) + int(stats["accepted"])
		return 0.0 if total == 0 else float(stats["late"]) / float(total)

	func close() -> void:
		for slot in links.keys():
			var link: NetLink = links[slot]
			if link.message.is_connected(_on_link_msg):
				link.message.disconnect(_on_link_msg)
			if link.closed.is_connected(_on_link_closed):
				link.closed.disconnect(_on_link_closed)
		links.clear()


# ======================================================================== Guest (P2P misafir)

class Guest extends MatchChannel:
	## Ev sahibinden bu kadar süre kare gelmezse maç biter (sekme arka planda / makine uyudu). T-77
	var host_timeout_ms := 30000
	var link: NetLink
	var _last_fr_ms := -1
	var _timed_out := false

	func _init(p_link: NetLink) -> void:
		link = p_link
		link.message.connect(_on_msg)
		link.closed.connect(_on_closed)
		if not link.is_open():
			_queue({"t": "abort", "reason": "host_left"})

	func kind() -> String:
		return "guest"

	func send_input(frame: int, cmds: Array, state_hash := "") -> void:
		if state_hash != "":
			link.send({"t": "h", "f": frame, "h": state_hash})
		else:
			link.send({"t": "in", "f": frame, "c": cmds})

	func _pump() -> void:
		link.poll()
		if not _timed_out and host_silent_ms() > host_timeout_ms:
			_timed_out = true
			_queue({"t": "abort", "reason": "host_left"})

	## Son kareden beri geçen süre (ms); henüz kare gelmediyse 0. HUD "Ev sahibi bekleniyor" için.
	func host_silent_ms() -> int:
		return 0 if _last_fr_ms < 0 else Time.get_ticks_msec() - _last_fr_ms

	func _on_msg(msg: Dictionary) -> void:
		match str(msg.get("t", "")):
			"fr":
				_last_fr_ms = Time.get_ticks_msec()
				_queue(msg)
			"left", "abort":
				_queue(msg)

	func _on_closed(_reason: String) -> void:
		_queue({"t": "abort", "reason": "host_left"})

	func close() -> void:
		if link.message.is_connected(_on_msg):
			link.message.disconnect(_on_msg)
		if link.closed.is_connected(_on_closed):
			link.closed.disconnect(_on_closed)
