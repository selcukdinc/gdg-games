## P2P ev sahibi otoritesi (T-72): server/src/frame.ts FrameBuffer'ın GDScript portu.
## Ev sahibinin tarayıcısında koşar: insan girdilerini toplar, kareyi kesinleştirir, geçmişi ve `left` olaylarını tutar.
## Saf RefCounted — soket, Node veya zaman bağımlılığı yok (tempoyu çağıran belirler).
## Farklar (frame.ts'e göre): komut doğrulaması ticks_per_frame'e göre; senkron özetinde referans ev sahibidir
## (uyuşmazlıkta sapan slot bilinir).
class_name HostAuthority
extends RefCounted

const MAX_PLAYERS := 4
const HASH_KEEP_FRAMES := 600

var ticks_per_frame: int = 3
var max_future_frames: int = 30
var max_history: int = 600
var host_slot: int = 0

var _next_frame: int = 0
var _human_slots: Dictionary = {}     # slot -> true
var _pending: Dictionary = {}         # frame -> {slot: cmds}
var _history: Array = []              # [{f, c}] (eskiden yeniye)
var _left_events: Array = []          # [{t:"left", slot, from_f}]
var _host_hashes: Dictionary = {}     # frame -> String (referans)
var _guest_hashes: Dictionary = {}    # frame -> {slot: String} (ev sahibininki gelmeden önce)


func _init(human_slots: Array, p_host_slot := 0, p_ticks_per_frame := 3, start_frame := 0, history_seconds := 30.0) -> void:
	for s in human_slots:
		_human_slots[int(s)] = true
	host_slot = p_host_slot
	ticks_per_frame = maxi(1, p_ticks_per_frame)
	_next_frame = start_frame
	var frames_per_sec := 60.0 / float(ticks_per_frame)
	max_history = int(history_seconds * frames_per_sec)
	max_future_frames = int(1.5 * frames_per_sec)   # ~1,5 sn ileriye kadar girdi kabul


func next_frame() -> int:
	return _next_frame


func active_human_slots() -> Array:
	var out := _human_slots.keys()
	out.sort()
	return out


func has_human(slot: int) -> bool:
	return _human_slots.has(slot)


func has_input(slot: int, frame: int) -> bool:
	return _pending.has(frame) and (_pending[frame] as Dictionary).has(slot)


func oldest_buffered_frame() -> int:
	return int((_history[0] as Dictionary)["f"]) if not _history.is_empty() else -1


# ---------------------------------------------------------------- doğrulama (frame.ts validateFrameCmds)

static func validate_tick_cmd(raw: Variant) -> bool:
	if not (raw is Array) or (raw as Array).size() != 4:
		return false
	var a: Array = raw
	for v in a:
		if not (v is int or v is float) or float(v) != floor(float(v)):
			return false
	var mx := int(a[0])
	var my := int(a[1])
	if mx < -1 or mx > 1 or my < -1 or my > 1 or (mx != 0 and my != 0):
		return false
	return int(a[2]) in [0, 1] and int(a[3]) in [0, 1]


func validate_frame_cmds(raw: Variant) -> Array:
	## Geçerliyse int'e normalize edilmiş kopya, değilse [] döner.
	if not (raw is Array) or (raw as Array).size() != ticks_per_frame:
		return []
	var out: Array = []
	for t in raw:
		if not validate_tick_cmd(t):
			return []
		out.append([int(t[0]), int(t[1]), int(t[2]), int(t[3])])
	return out


# ---------------------------------------------------------------- girdi

## Dönüş: {accepted, late, desync_slot} (desync_slot -1 = yok)
func submit_input(slot: int, frame: int, raw_cmds: Variant) -> Dictionary:
	var res := {"accepted": false, "late": false}
	if not _human_slots.has(slot) or frame < 0:
		return res
	if frame < _next_frame:
		res["late"] = true
		return res
	if frame > _next_frame + max_future_frames:
		return res
	var cmds := validate_frame_cmds(raw_cmds)
	if cmds.is_empty():
		return res
	if not _pending.has(frame):
		_pending[frame] = {}
	(_pending[frame] as Dictionary)[slot] = cmds
	res["accepted"] = true
	return res


## Senkron özeti. Ev sahibininki referanstır; misafirinki ona karşı denetlenir. Dönüş: sapan slot ya da -1.
func submit_hash(slot: int, frame: int, h: String) -> int:
	if h.is_empty() or frame < 0:
		return -1
	if slot == host_slot:
		_host_hashes[frame] = h
		var waiting: Dictionary = _guest_hashes.get(frame, {})
		_guest_hashes.erase(frame)
		for s in waiting.keys():
			if str(waiting[s]) != h:
				return int(s)
		return -1
	if _host_hashes.has(frame):
		return slot if str(_host_hashes[frame]) != h else -1
	if not _guest_hashes.has(frame):
		_guest_hashes[frame] = {}
	(_guest_hashes[frame] as Dictionary)[slot] = h
	return -1


# ---------------------------------------------------------------- kesinleştirme

func finalize_next_frame() -> Dictionary:
	var f := _next_frame
	var slot_map: Dictionary = _pending.get(f, {})
	_pending.erase(f)
	var c: Array = []
	for slot in MAX_PLAYERS:
		c.append(slot_map.get(slot, null) if _human_slots.has(slot) else null)
	var finalized := {"f": f, "c": c}
	_history.append(finalized)
	while _history.size() > max_history:
		_history.pop_front()
	var prune_before := f - HASH_KEEP_FRAMES
	for k in _host_hashes.keys():
		if int(k) < prune_before:
			_host_hashes.erase(k)
	for k in _guest_hashes.keys():
		if int(k) < prune_before:
			_guest_hashes.erase(k)
	_next_frame += 1
	return finalized


func remove_human_slot(slot: int) -> int:
	_human_slots.erase(slot)
	var from_f := _next_frame
	_left_events.append({"t": "left", "slot": slot, "from_f": from_f})
	return from_f


## frame.ts getCatchup ile aynı anlam. Dönüş: {ok:true, from_f, frames, events} | {ok:false, code:"too_late"}
func get_catchup(disconnected_at_frame: int = -1, requested_from_frame: int = -1) -> Dictionary:
	if _history.is_empty():
		if (disconnected_at_frame >= 0 and disconnected_at_frame < _next_frame) \
				or (requested_from_frame >= 0 and requested_from_frame < _next_frame):
			return {"ok": false, "code": "too_late"}
		return {"ok": true, "from_f": _next_frame, "frames": [], "events": _events_from(_next_frame)}
	var oldest := oldest_buffered_frame()
	if disconnected_at_frame >= 0 and disconnected_at_frame < oldest:
		return {"ok": false, "code": "too_late"}
	var from_f: int
	if requested_from_frame >= 0:
		if requested_from_frame < oldest:
			return {"ok": false, "code": "too_late"}
		from_f = mini(requested_from_frame, _next_frame)
	elif oldest == 0:
		from_f = 0
	else:
		from_f = disconnected_at_frame if disconnected_at_frame >= 0 else oldest
	var start_idx := maxi(0, from_f - oldest)
	return {"ok": true, "from_f": from_f, "frames": _history.slice(start_idx), "events": _events_from(from_f)}


func _events_from(from_f: int) -> Array:
	var out: Array = []
	for ev: Dictionary in _left_events:
		if int(ev["from_f"]) >= from_f:
			out.append(ev)
	return out
