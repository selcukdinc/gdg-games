## WebRTC DataChannel NetLink (T-75). Yalnız tarayıcıda (web şablonunda module_webrtc_enabled=yes).
## WebRTC sınıflarına ClassDB ile erişilir: modülsüz şablonda bu betik yine derlenir, is_supported() false döner.
## Teklifi her zaman ev sahibi yapar (glare yok).
## İki kanal: "ctl" (id 1, sıralı + güvenilir: catchup/need/hash/left/abort) ve
## "lk_u" (id 2, sırasız + maxRetransmits=0: kare/girdi paketleri ve ping — head-of-line blocking yok).
class_name RtcLink
extends NetLink

signal sig_out(kind: String, data: String)

const DEFAULT_ICE := [{"urls": ["stun:stun.cloudflare.com:3478", "stun:stun.l.google.com:19302"]}]
# WebRTCPeerConnection.ConnectionState / WebRTCDataChannel.ChannelState (modülsüz derlemede sabit adları yok)
const PC_FAILED := 4
const PC_CLOSED := 5
const CH_OPEN := 1
const CH_CLOSED := 3
## TURN üzerinden (özellikle TCP/TLS 443) kurulum daha uzun sürebilir
const CONNECT_TIMEOUT_MS := 15000
## LAN (yalnız host/mDNS adayları): aynı yerel ağda <500 ms'de kurulur; 4 sn içinde olmazsa sonraki taşımaya geçilir
const LAN_CONNECT_TIMEOUT_MS := 4000

var offerer := false
var lan_only := false
var _pc: Object = null
var _ch: Object = null
var _ch_fast: Object = null
var _open := false
var _closed := false
var _started_ms := 0


static func is_supported() -> bool:
	return OS.has_feature("web") and ClassDB.class_exists("WebRTCPeerConnection") \
		and ClassDB.can_instantiate("WebRTCPeerConnection")


func kind() -> String:
	return "lan" if lan_only else "rtc"


## Yalnız yerel ağ (host / mDNS) ICE adayı mı? (srflx / prflx / relay adayları LAN modunda elenir.)
static func is_host_candidate(cand: String) -> bool:
	var s := cand.strip_edges()
	if s.is_empty():
		return true   # end-of-candidates
	return s.find(" typ host") >= 0


## relay_only: yalnız TURN adayları (iceTransportPolicy "relay"); ?net=turn tanı/test bayrağı.
## p_lan_only: STUN/TURN kapalı (iceServers: []) ve yalnız host ICE adayları kabul edilir.
func start(p_offerer: bool, ice_servers: Array = DEFAULT_ICE, relay_only := false, p_lan_only := false) -> bool:
	offerer = p_offerer
	lan_only = p_lan_only
	_started_ms = Time.get_ticks_msec()
	_pc = ClassDB.instantiate("WebRTCPeerConnection")
	if _pc == null:
		return false
	var cfg := {"iceServers": [] if lan_only else ice_servers}
	if relay_only and not lan_only:
		cfg["iceTransportPolicy"] = "relay"
	if int(_pc.call("initialize", cfg)) != OK:
		return false
	_pc.connect("session_description_created", _on_sdp)
	_pc.connect("ice_candidate_created", _on_ice)
	_ch = _pc.call("create_data_channel", "lk", {"negotiated": true, "id": 1})
	if _ch == null:
		return false
	_ch_fast = _pc.call("create_data_channel", "lk_u", {"negotiated": true, "id": 2, "ordered": false, "maxRetransmits": 0})
	if offerer:
		_pc.call("create_offer")
	return true


func _on_sdp(type: String, sdp: String) -> void:
	if _pc == null:
		return
	_pc.call("set_local_description", type, sdp)
	sig_out.emit(type, sdp)


func _on_ice(media: String, index: int, cand: String) -> void:
	if lan_only and not is_host_candidate(cand):
		return
	sig_out.emit("ice", JSON.stringify({"m": media, "i": index, "c": cand}))


func apply_sig(kind_: String, data: String) -> void:
	if _pc == null or _closed:
		return
	match kind_:
		"offer", "answer":
			# Gelen offer için Godot kendiliğinden answer üretir (session_description_created).
			_pc.call("set_remote_description", kind_, data)
		"ice":
			var v: Variant = JSON.parse_string(data)
			if v is Dictionary:
				var d: Dictionary = v
				var cand := str(d.get("c", ""))
				if lan_only and not is_host_candidate(cand):
					return
				_pc.call("add_ice_candidate", str(d.get("m", "")), int(d.get("i", 0)), cand)
		"bye":
			close()


func is_open() -> bool:
	return _open


func poll() -> void:
	if _pc == null or _closed:
		return
	_pc.call("poll")
	var pc_state := int(_pc.call("get_connection_state"))
	if pc_state == PC_FAILED or pc_state == PC_CLOSED:
		_finish("failed" if pc_state == PC_FAILED else "closed")
		return
	if _ch == null:
		return
	var ch_state := int(_ch.call("get_ready_state"))
	if ch_state == CH_OPEN and not _open:
		_open = true
		opened.emit()
	elif ch_state == CH_CLOSED and _open:
		_finish("channel_closed")
		return
	var timeout_ms := LAN_CONNECT_TIMEOUT_MS if lan_only else CONNECT_TIMEOUT_MS
	if not _open and Time.get_ticks_msec() - _started_ms > timeout_ms:
		_finish("timeout")
		return
	_drain_channel(_ch)
	if _ch_fast != null and int(_ch_fast.call("get_ready_state")) == CH_OPEN:
		_drain_channel(_ch_fast)


func _drain_channel(ch: Object) -> void:
	while _open and ch != null and int(ch.call("get_available_packet_count")) > 0:
		var pkt: PackedByteArray = ch.call("get_packet")
		var msg := NetLink._decode(pkt.get_string_from_utf8())
		if not msg.is_empty():
			message.emit(msg)


func send(msg: Dictionary) -> void:
	if _open and _ch != null:
		_ch.call("put_packet", JSON.stringify(msg).to_utf8_buffer())


func send_unreliable(msg: Dictionary) -> void:
	if _open and _ch_fast != null and int(_ch_fast.call("get_ready_state")) == CH_OPEN:
		_ch_fast.call("put_packet", JSON.stringify(msg).to_utf8_buffer())
		return
	send(msg)


func send_raw_unreliable(bytes: PackedByteArray, fallback_msg: Dictionary) -> void:
	if _open and _ch_fast != null and int(_ch_fast.call("get_ready_state")) == CH_OPEN:
		_ch_fast.call("put_packet", bytes)
		return
	if _open and _ch != null:
		_ch.call("put_packet", bytes)
		return
	send(fallback_msg)


func close() -> void:
	if _closed:
		return
	sig_out.emit("bye", "")
	_finish("closed")


func _finish(reason: String) -> void:
	if _closed:
		return
	_closed = true
	_open = false
	if _ch_fast != null:
		_ch_fast.call("close")
	if _ch != null:
		_ch.call("close")
	if _pc != null:
		_pc.call("close")
	_ch_fast = null
	_ch = null
	_pc = null
	closed.emit(reason)
