## Menüden maça taşınan seçimler (statik; autoload değil, sahne değişse de kalır).
## 4 slot: Kapalı / Klavye 1 / Klavye 2 / Gamepad / Bot (Kolay-Orta-Zor). Aktif slotlar sırayla oyuncu 0..n-1 olur.
class_name MatchSetup
extends RefCounted

enum Kind { OFF, KEYBOARD1, KEYBOARD2, PAD, BOT, TOUCH2 }

const ARENAS := {"arn_hackathon": "Hackathon Masası", "arn_lab": "Kampüs Lab"}
const LEVEL_NAMES := ["Kolay", "Orta", "Zor"]

## Her eleman: {"kind": Kind, "level": 0..2 (bot), "device": gamepad cihaz no (-1: katılım bekliyor)}
static var slots: Array = []
static var arena: String = "arn_hackathon"


static func slot(kind: int, level := 1, device := -1) -> Dictionary:
	return {"kind": kind, "level": level, "device": device}


## Dokunmatik cihaz (ya da ilk dokunuş görüldü): slot 1 "Dokunmatik" diye gösterilir, yerel varsayılan 1 insan + 3 Orta bot.
static var touch_seen := false


## Tablet: dokunmatik ve CSS kısa kenarı ≥ 600 (web: screen.*, masaüstü testi: pencere ≥ 700). Testler `force_tablet` ile ezer (-1: otomatik).
static var force_tablet := -1


static func tablet_mode() -> bool:
	if force_tablet >= 0:
		return force_tablet == 1
	if not touch_mode():
		return false
	if OS.has_feature("web"):
		return float(JavaScriptBridge.eval("Math.min(screen.width, screen.height)", true)) >= 600.0
	var ws := DisplayServer.window_get_size()
	return mini(ws.x, ws.y) >= 700


static func has_touch2() -> bool:
	for s: Dictionary in active():
		if s["kind"] == Kind.TOUCH2:
			return true
	return false


static func touch_mode() -> bool:
	return touch_seen or DisplayServer.is_touchscreen_available()


static func preset_vs_bots() -> void:
	slots = [slot(Kind.KEYBOARD1), slot(Kind.BOT, 1), slot(Kind.BOT, 1), slot(Kind.BOT, 1)]


static func preset_local() -> void:
	if touch_mode():
		preset_vs_bots()
		return
	var pads := InputRouter.connected_gamepads()
	if pads.size() >= 2:
		slots = [slot(Kind.PAD, 1, int(pads[0])), slot(Kind.PAD, 1, int(pads[1])), slot(Kind.OFF), slot(Kind.OFF)]
	else:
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
## Klavye 1 = slot 0, Klavye 2 = slot 1; gamepad'ler boş slotlara (klavye yoksa P1/P2 doğrudan slot 0/1'e) atanır.
static func bind_inputs() -> Dictionary:
	var act := active()
	var uses_kb1 := false
	var uses_kb2 := false
	for s: Dictionary in act:
		if s["kind"] == Kind.KEYBOARD1:
			uses_kb1 = true
		elif s["kind"] == Kind.KEYBOARD2 or s["kind"] == Kind.TOUCH2:
			uses_kb2 = true   # Dokunmatik 2 de InputRouter slot 1'i kullanır
	InputRouter.reset_default_assignments()
	var pad_slots: Array = []
	if not uses_kb1 and not uses_kb2:
		pad_slots = [0, 1, 2, 3]
	else:
		pad_slots = [2, 3]
		if not uses_kb1:
			pad_slots.append(0)
		if not uses_kb2:
			pad_slots.append(1)
	var map: Dictionary = {}
	var pad_idx := 0
	var pid := 0
	for s: Dictionary in act:
		match s["kind"]:
			Kind.KEYBOARD1:
				InputRouter.assign_slot(0, InputRouter.DeviceKind.KEYBOARD1)
				map[pid] = 0
			Kind.KEYBOARD2:
				InputRouter.assign_slot(1, InputRouter.DeviceKind.KEYBOARD2)
				map[pid] = 1
			Kind.TOUCH2:
				InputRouter.assign_slot(1, InputRouter.DeviceKind.TOUCH)
				map[pid] = 1
			Kind.PAD:
				if pad_idx < pad_slots.size():
					var target_slot: int = pad_slots[pad_idx]
					var pad_kind := InputRouter.DeviceKind.GAMEPAD1 if pad_idx == 0 else InputRouter.DeviceKind.GAMEPAD2
					if target_slot < 2:
						InputRouter.assign_slot(target_slot, pad_kind, int(s["device"]))
					else:
						InputRouter.set_pad(target_slot, int(s["device"]))
					map[pid] = target_slot
					pad_idx += 1
		pid += 1
	return map


static func label(s: Dictionary) -> String:
	match s["kind"]:
		Kind.OFF: return "Kapalı"
		Kind.KEYBOARD1: return "Dokunmatik" if touch_mode() else "Klavye 1 (WASD)"
		Kind.KEYBOARD2: return "Klavye 2 (Oklar)"
		Kind.PAD:
			return "Gamepad %d" % (s["device"] + 1) if s["device"] >= 0 else "Gamepad: A'ya bas, katıl"
		Kind.TOUCH2: return "Dokunmatik 2"
		Kind.BOT: return "Bot · " + LEVEL_NAMES[s["level"]]
	return "?"
