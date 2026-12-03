## Slot ↔ cihaz eşlemesi ve PlayerCommand üretimi (autoload). Sözleşme: docs/CODE_CONTRACT.md §3, §7
## Klavye: P1 WASD + Boşluk + E · P2 oklar + Enter + Sağ Shift. Gamepad'ler: sol çubuk/D-pad, A = bomba, B = eylem.
## InputMap tamamen kodla kurulur (project.godot'ta eylem yok).
extends Node

const DIRS := ["up", "down", "left", "right"]
const DIR_VECTORS := {
	"up": Vector2i(0, -1), "down": Vector2i(0, 1), "left": Vector2i(-1, 0), "right": Vector2i(1, 0),
}
const KEYMAP := {
	0: {"up": KEY_W, "down": KEY_S, "left": KEY_A, "right": KEY_D, "bomb": KEY_SPACE, "action": KEY_E},
	1: {"up": KEY_UP, "down": KEY_DOWN, "left": KEY_LEFT, "right": KEY_RIGHT, "bomb": KEY_ENTER, "action": KEY_SHIFT},
}

## slot -> gamepad cihaz numarası (-1: yok). Varsayılan: bağlı ilk gamepad'ler slot 2, 3'e.
## T-25 menüsü set_pad() ile istediği slota atayabilir.
var pad_for_slot: Dictionary = {0: -1, 1: -1, 2: -1, 3: -1}

var _held_order: Dictionary = {}   # slot -> Array[String] (basılma sırası; sonuncu = son basılan)
var _bomb_latch: Dictionary = {}
var _action_latch: Dictionary = {}


func _ready() -> void:
	for slot in 4:
		_held_order[slot] = []
		_bomb_latch[slot] = false
		_action_latch[slot] = false
	_auto_assign_pads()
	_rebuild_input_map()
	Input.joy_connection_changed.connect(func(_d: int, _c: bool) -> void:
		_auto_assign_pads()
		_rebuild_input_map())


func set_pad(slot: int, device: int) -> void:
	pad_for_slot[slot] = device
	_rebuild_input_map()


func action_name(slot: int, what: String) -> String:
	return "p%d_%s" % [slot, what]


func _auto_assign_pads() -> void:
	var pads := Input.get_connected_joypads()
	for slot in [0, 1]:
		if pad_for_slot[slot] != -1 and not pads.has(pad_for_slot[slot]):
			pad_for_slot[slot] = -1
	var free: Array = []
	for d in pads:
		if not pad_for_slot.values().has(d):
			free.append(d)
	for slot in [2, 3]:
		if (pad_for_slot[slot] == -1 or not pads.has(pad_for_slot[slot])) and free.size() > 0:
			pad_for_slot[slot] = free.pop_front()
		elif not pads.has(pad_for_slot[slot]):
			pad_for_slot[slot] = -1


func _rebuild_input_map() -> void:
	for slot in 4:
		for what in DIRS + ["bomb", "action"]:
			var a := action_name(slot, what)
			if InputMap.has_action(a):
				InputMap.action_erase_events(a)
			else:
				InputMap.add_action(a, 0.4)
			if KEYMAP.has(slot):
				var ev := InputEventKey.new()
				ev.device = -1
				ev.physical_keycode = KEYMAP[slot][what]
				if slot == 1 and what == "action":
					ev.location = KEY_LOCATION_RIGHT   # yalnızca Sağ Shift
				InputMap.action_add_event(a, ev)
		var dev: int = pad_for_slot[slot]
		if dev < 0:
			continue
		_add_axis(slot, "up", JOY_AXIS_LEFT_Y, -1.0, dev)
		_add_axis(slot, "down", JOY_AXIS_LEFT_Y, 1.0, dev)
		_add_axis(slot, "left", JOY_AXIS_LEFT_X, -1.0, dev)
		_add_axis(slot, "right", JOY_AXIS_LEFT_X, 1.0, dev)
		_add_button(slot, "up", JOY_BUTTON_DPAD_UP, dev)
		_add_button(slot, "down", JOY_BUTTON_DPAD_DOWN, dev)
		_add_button(slot, "left", JOY_BUTTON_DPAD_LEFT, dev)
		_add_button(slot, "right", JOY_BUTTON_DPAD_RIGHT, dev)
		_add_button(slot, "bomb", JOY_BUTTON_A, dev)
		_add_button(slot, "action", JOY_BUTTON_B, dev)


func _add_axis(slot: int, what: String, axis: JoyAxis, value: float, dev: int) -> void:
	var ev := InputEventJoypadMotion.new()
	ev.device = dev
	ev.axis = axis
	ev.axis_value = value
	InputMap.action_add_event(action_name(slot, what), ev)


func _add_button(slot: int, what: String, button: JoyButton, dev: int) -> void:
	var ev := InputEventJoypadButton.new()
	ev.device = dev
	ev.button_index = button
	InputMap.action_add_event(action_name(slot, what), ev)


func _input(event: InputEvent) -> void:
	# Kenar tetiklemeli tuşlar: kare atlansa bile kaybolmaz; poll() tüketir.
	if not (event is InputEventKey or event is InputEventJoypadButton):
		return
	for slot in 4:
		if event.is_action_pressed(action_name(slot, "bomb"), false):
			_bomb_latch[slot] = true
		if event.is_action_pressed(action_name(slot, "action"), false):
			_action_latch[slot] = true


## Bu slotun bu tick'teki komutunu üretir. Her sim tick'inde bir kez çağrılmalı.
func poll(slot: int) -> PlayerCommand:
	var order: Array = _held_order[slot]
	for what in DIRS:
		var pressed := Input.is_action_pressed(action_name(slot, what))
		if pressed and not order.has(what):
			order.append(what)
		elif not pressed and order.has(what):
			order.erase(what)
	var cmd := PlayerCommand.new()
	if order.size() > 0:
		# Son basılan yön kazanır → çapraz giriş tek eksene iner
		cmd.move = DIR_VECTORS[order[order.size() - 1]]
	cmd.place_bomb = _bomb_latch[slot]
	cmd.action = _action_latch[slot]
	_bomb_latch[slot] = false
	_action_latch[slot] = false
	return cmd


## Dokunmatik kontrol (TouchControls) için kenar tetiklemeli bomba/eylem: klavye/gamepad latch'iyle aynı yol.
func touch_edge(slot: int, what: String) -> void:
	if what == "bomb":
		_bomb_latch[slot] = true
	elif what == "action":
		_action_latch[slot] = true


func clear_latches() -> void:
	for slot in 4:
		_bomb_latch[slot] = false
		_action_latch[slot] = false
		_held_order[slot].clear()


## Menüler için: herhangi bir slotun herhangi bir tuşu basıldı mı
func any_slot_pressed() -> bool:
	for slot in 4:
		for what in DIRS + ["bomb", "action"]:
			if Input.is_action_pressed(action_name(slot, what)):
				return true
	return false
