## Bellek içi NetLink çifti (T-73 testleri): sabit gecikme + paylaşılan sanal saat; mesajlar JSON'a çevrilerek
## (gerçek kablo gibi) iletilir. Kullanım: var pair := LoopbackLink.pair(clock, 20); clock["ms"] += 16; link.poll()
class_name LoopbackLink
extends NetLink

var peer: LoopbackLink
var clock: Dictionary          # {"ms": int} — iki uç paylaşır
var latency_ms: int = 0
var _inbox: Array = []         # [[teslim_ms, json]]
var _open := false
var _open_emitted := false
## Testler: true dönerse giden mesaj düşer (ör. dolu WebRTC tamponu). func(msg: Dictionary) -> bool
var drop_if: Callable


static func pair(p_clock: Dictionary, p_latency_ms := 0) -> Array:
	var a := LoopbackLink.new()
	var b := LoopbackLink.new()
	for l: LoopbackLink in [a, b]:
		l.clock = p_clock
		l.latency_ms = p_latency_ms
		l._open = true
	a.peer = b
	b.peer = a
	return [a, b]


func kind() -> String:
	return "loop"


func is_open() -> bool:
	return _open


func send(msg: Dictionary) -> void:
	if not _open or peer == null or not peer._open:
		return
	if drop_if.is_valid() and bool(drop_if.call(msg)):
		return
	peer._inbox.append([int(clock["ms"]) + latency_ms, JSON.stringify(msg)])


func poll() -> void:
	if _open and not _open_emitted:
		_open_emitted = true
		opened.emit()
	var now := int(clock["ms"])
	while not _inbox.is_empty() and int(_inbox[0][0]) <= now:
		var item: Array = _inbox.pop_front()
		var msg := NetLink._decode(str(item[1]))
		if not msg.is_empty():
			message.emit(msg)


func close() -> void:
	if not _open:
		return
	_open = false
	closed.emit("closed")
	if peer != null and peer._open:
		peer._open = false
		peer.closed.emit("peer_closed")
