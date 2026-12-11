## P2P bağlantı soyutlaması (T-71): ev sahibi ile bir misafir arasındaki tek kanal.
## Uygulamalar: RtcLink (tarayıcı WebRTC DataChannel), LoopbackLink (testler, bellek içi).
## Mesajlar JSON sözlükleridir (kablo üzerinde metin; sayılar float olarak döner, alıcı int()'ler).
class_name NetLink
extends RefCounted

signal opened()
signal closed(reason: String)
signal message(msg: Dictionary)


func kind() -> String:
	return "base"


func poll() -> void:
	pass


func is_open() -> bool:
	return false


func send(_msg: Dictionary) -> void:
	pass


## Sırasız/güvenilirsiz hızlı kanal (WebRTC maxRetransmits=0). Desteklemeyen bağlantılar send()'e düşer.
func send_unreliable(msg: Dictionary) -> void:
	send(msg)


## Önceden UTF-8 JSON'a serileştirilmiş paketi sırasız kanaldan gönderir (4 oyunculu yayında tek serileştirme).
func send_raw_unreliable(bytes: PackedByteArray, fallback_msg: Dictionary) -> void:
	send_unreliable(fallback_msg)


func close() -> void:
	pass


## Sinyalleşme (yalnız RtcLink kullanır): uzaktaki uçtan gelen offer/answer/ice/bye.
func apply_sig(_kind: String, _data: String) -> void:
	pass


static func _decode(raw: String) -> Dictionary:
	var v: Variant = JSON.parse_string(raw)
	if v is Dictionary and (v as Dictionary).has("t"):
		return v
	return {}
