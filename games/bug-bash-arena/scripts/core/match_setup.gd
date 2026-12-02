## Menüden maça taşınan seçimler (statik; autoload değil, sahne değişse de kalır).
## 4 slot: Kapalı / Klavye 1 / Klavye 2 / Gamepad / Bot (Kolay-Orta-Zor). Aktif slotlar sırayla oyuncu 0..n-1 olur.
class_name MatchSetup
extends RefCounted

enum Kind { OFF, KEYBOARD1, KEYBOARD2, PAD, BOT }

const ARENAS := {"arn_hackathon": "Hackathon Masası", "arn_lab": "Kampüs Lab"}
const LEVEL_NAMES := ["Kolay", "Orta", "Zor"]

## Her eleman: {"kind": Kind, "level": 0..2 (bot), "device": gamepad cihaz no (-1: katılım bekliyor)}
static var slots: Array = []
static var arena: String = "arn_hackathon"


static func slot(kind: int, level := 1, device := -1) -> Dictionary:
	return {"kind": kind, "level": level, "device": device}


static func preset_vs_bots() -> void:
	slots = [slot(Kind.KEYBOARD1), slot(Kind.BOT, 1), slot(Kind.BOT, 1), slot(Kind.BOT, 1)]


static func preset_local() -> void:
	slots = [slot(Kind.KEYBOARD1), slot(Kind.KEYBOARD2), slot(Kind.OFF), slot(Kind.OFF)]


static func ensure() -> void:
	if slots.size() != 4:
		preset_vs_bots()


## Maça girecek oyuncular (sıra = oyuncu kimliği). PAD ama cihaz yoksa sayılmaz.
static func active() -> Array:
	ensure()
	var out: Array = []
	for i in 4:
		var s: Dictionary = slots[i]
		if s["kind"] == Kind.OFF or (s["kind"] == Kind.PAD and s["device"] < 0):
			continue
		out.append(s)
	return out


static func valid() -> bool:
	return active().size() >= 2


## Aktif oyuncular için InputRouter girişini kurar; oyuncu -> InputRouter slotu eşlemesini döndürür.
## Klavye 1 = slot 0, Klavye 2 = slot 1, gamepad'ler = slot 2, 3.
static func bind_inputs() -> Dictionary:
	var map: Dictionary = {}
	var pad_slot := 2
	var pid := 0
	for s: Dictionary in active():
		match s["kind"]:
			Kind.KEYBOARD1:
				map[pid] = 0
			Kind.KEYBOARD2:
				map[pid] = 1
			Kind.PAD:
				InputRouter.set_pad(pad_slot, s["device"])
				map[pid] = pad_slot
				pad_slot += 1
		pid += 1
	return map


static func label(s: Dictionary) -> String:
	match s["kind"]:
		Kind.OFF: return "Kapalı"
		Kind.KEYBOARD1: return "Klavye 1 (WASD)"
		Kind.KEYBOARD2: return "Klavye 2 (Oklar)"
		Kind.PAD:
			return "Gamepad %d" % (s["device"] + 1) if s["device"] >= 0 else "Gamepad: A'ya bas, katıl"
		Kind.BOT: return "Bot · " + LEVEL_NAMES[s["level"]]
	return "?"
