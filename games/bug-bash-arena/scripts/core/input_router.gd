## Slot ↔ cihaz eşlemesi ve PlayerCommand üretimi (autoload). Sözleşme: docs/CODE_CONTRACT.md §3, §7
## Klavye: P1 WASD + Boşluk + E · P2 oklar + Enter + Sağ Shift. Gamepad'ler: sol çubuk/D-pad, A = bomba, B = eylem.
## Cihaz atama API'si (T-54): Klavye 1 / Klavye 2 / Gamepad 1 / Gamepad 2 / Dokunmatik / Bot.
## InputMap tamamen kodla kurulur (project.godot'ta eylem yok).
extends Node

signal devices_changed()

enum DeviceKind { NONE, KEYBOARD1, KEYBOARD2, GAMEPAD1, GAMEPAD2, TOUCH, BOT }

const DIRS := ["up", "down", "left", "right"]
const DIR_VECTORS := {
	"up": Vector2i(0, -1), "down": Vector2i(0, 1), "left": Vector2i(-1, 0), "right": Vector2i(1, 0),
}
const KEYMAP := {
	0: {"up": KEY_W, "down": KEY_S, "left": KEY_A, "right": KEY_D, "bomb": KEY_SPACE, "action": KEY_E},
	1: {"up": KEY_UP, "down": KEY_DOWN, "left": KEY_LEFT, "right": KEY_RIGHT, "bomb": KEY_ENTER, "action": KEY_SHIFT},
}

## slot -> cihaz türü (DeviceKind)
var slot_devices: Dictionary = {
	0: DeviceKind.KEYBOARD1,
	1: DeviceKind.KEYBOARD2,
	2: DeviceKind.NONE,
	3: DeviceKind.NONE,
}
## slot -> gamepad cihaz numarası (-1: yok).
var pad_for_slot: Dictionary = {0: -1, 1: -1, 2: -1, 3: -1}

var _alt_keys_slot := -1           # çevrimiçi yerel oyuncu: Klavye 1'in yanında oklar+Enter+Sağ Shift de bağlı
var _explicit_pad: Dictionary = {0: -1, 1: -1, 2: -1, 3: -1}
var _mock_pads: Variant = null     # testler için bağlı gamepad listesi taklidi (Array veya null)
var _held_order: Dictionary = {}   # slot -> Array[String] (basılma sırası; sonuncu = son basılan)
var _bomb_latch: Dictionary = {}
var _touch_aux: Dictionary = {}   # slot -> Vector2i: dokunmatik joystick'in ikinci (dik) ekseni; yalnızca çapraz girişte (T-66)
var _action_latch: Dictionary = {}


func _ready() -> void:
	for slot in 4:
		_held_order[slot] = []
		_bomb_latch[slot] = false
		_touch_aux[slot] = Vector2i.ZERO
		_action_latch[slot] = false
	_auto_assign_pads()
	_rebuild_input_map()
	Input.joy_connection_changed.connect(_on_joy_connection_changed)


func connected_gamepads() -> Array:
	if _mock_pads is Array:
		return (_mock_pads as Array).duplicate()
	return Input.get_connected_joypads()


func gamepad_device_for_index(pad_index: int) -> int:
	var pads := connected_gamepads()
	if pad_index >= 0 and pad_index < pads.size():
		return int(pads[pad_index])
	return -1


## Testler için bağlı gamepad listesini simüle eder (null = gerçek Input).
func set_mock_gamepads(pads: Variant) -> void:
	_mock_pads = pads
	_on_joy_connection_changed(-1, true)


func available_device_options() -> Array:
	return [
		DeviceKind.NONE,
		DeviceKind.KEYBOARD1,
		DeviceKind.KEYBOARD2,
		DeviceKind.GAMEPAD1,
		DeviceKind.GAMEPAD2,
		DeviceKind.TOUCH,
		DeviceKind.BOT,
	]


func device_label(kind: int) -> String:
	match kind:
		DeviceKind.NONE: return "Kapalı"
		DeviceKind.KEYBOARD1: return "Klavye 1 (WASD)"
		DeviceKind.KEYBOARD2: return "Klavye 2 (Oklar)"
		DeviceKind.GAMEPAD1:
			return "Gamepad 1" if gamepad_device_for_index(0) >= 0 else "Gamepad 1 (bağlı değil)"
		DeviceKind.GAMEPAD2:
			return "Gamepad 2" if gamepad_device_for_index(1) >= 0 else "Gamepad 2 (bağlı değil)"
		DeviceKind.TOUCH: return "Dokunmatik"
		DeviceKind.BOT: return "Bot"
	return "?"


func get_slot_device(slot: int) -> int:
	return int(slot_devices.get(slot, DeviceKind.NONE))


## Bir slota cihaz türü atar. Aynı özel cihaz (Klavye 1/2, Gamepad 1/2) başka slottaysa oradan boşaltılır.
func assign_slot(slot: int, kind: int, device_id := -1) -> void:
	if slot < 0 or slot >= 4:
		return
	_alt_keys_slot = -1
	if kind in [DeviceKind.KEYBOARD1, DeviceKind.KEYBOARD2, DeviceKind.GAMEPAD1, DeviceKind.GAMEPAD2]:
		for other in 4:
			if other != slot and int(slot_devices.get(other, DeviceKind.NONE)) == kind:
				slot_devices[other] = DeviceKind.NONE
				pad_for_slot[other] = -1
				_explicit_pad[other] = -1
	slot_devices[slot] = kind
	match kind:
		DeviceKind.GAMEPAD1:
			_explicit_pad[slot] = device_id
			pad_for_slot[slot] = device_id if device_id >= 0 else gamepad_device_for_index(0)
		DeviceKind.GAMEPAD2:
			_explicit_pad[slot] = device_id
			pad_for_slot[slot] = device_id if device_id >= 0 else gamepad_device_for_index(1)
		_:
			_explicit_pad[slot] = -1
			pad_for_slot[slot] = -1
	_rebuild_input_map()
	devices_changed.emit()


## Geriye dönük uyumlu gamepad ataması: belirli slota doğrudan cihaz numarası bağlar.
func set_pad(slot: int, device: int) -> void:
	if slot < 0 or slot >= 4:
		return
	_explicit_pad[slot] = device
	pad_for_slot[slot] = device
	_rebuild_input_map()
	devices_changed.emit()


func reset_default_assignments() -> void:
	_alt_keys_slot = -1
	slot_devices = {
		0: DeviceKind.KEYBOARD1,
		1: DeviceKind.KEYBOARD2,
		2: DeviceKind.NONE,
		3: DeviceKind.NONE,
	}
	for s in 4:
		pad_for_slot[s] = -1
		_explicit_pad[s] = -1
	_auto_assign_pads()
	_rebuild_input_map()
	devices_changed.emit()


## Çevrimiçi maçta tek yerel oyuncu: seçili girdi slotuna Klavye 1 + varsa ilk gamepad'i bağlar.
func setup_online_local(input_slot := 0) -> void:
	var target := clampi(input_slot, 0, 3)
	_alt_keys_slot = target
	for s in 4:
		slot_devices[s] = DeviceKind.NONE
		pad_for_slot[s] = -1
		_explicit_pad[s] = -1
	slot_devices[target] = DeviceKind.KEYBOARD1
	pad_for_slot[target] = gamepad_device_for_index(0)
	_rebuild_input_map()
	devices_changed.emit()


func action_name(slot: int, what: String) -> String:
	return "p%d_%s" % [slot, what]


func _on_joy_connection_changed(_device: int, _connected: bool) -> void:
	_auto_assign_pads()
	_rebuild_input_map()
	devices_changed.emit()


func _auto_assign_pads() -> void:
	var pads := connected_gamepads()
	# Önce açıkça GAMEPAD1 / GAMEPAD2 atanmış slotları bağlı cihazlarla eşle
	for slot in 4:
		var kind := int(slot_devices.get(slot, DeviceKind.NONE))
		if kind == DeviceKind.GAMEPAD1:
			if int(_explicit_pad[slot]) >= 0:
				pad_for_slot[slot] = int(_explicit_pad[slot])
			else:
				pad_for_slot[slot] = int(pads[0]) if pads.size() > 0 else -1
		elif kind == DeviceKind.GAMEPAD2:
			if int(_explicit_pad[slot]) >= 0:
				pad_for_slot[slot] = int(_explicit_pad[slot])
			else:
				pad_for_slot[slot] = int(pads[1]) if pads.size() > 1 else -1
		elif int(_explicit_pad[slot]) >= 0:
			pad_for_slot[slot] = int(_explicit_pad[slot])
		elif pad_for_slot[slot] != -1 and not pads.has(pad_for_slot[slot]):
			pad_for_slot[slot] = -1

	# Kalan boş gamepad'leri varsayılan olarak boş slotlara (2, 3) ata
	var free: Array = []
	for d in pads:
		if not pad_for_slot.values().has(d):
			free.append(d)
	for slot in [2, 3]:
		var kind := int(slot_devices.get(slot, DeviceKind.NONE))
		if kind != DeviceKind.NONE:
			continue
		if (pad_for_slot[slot] == -1 or not pads.has(pad_for_slot[slot])) and free.size() > 0:
			pad_for_slot[slot] = free.pop_front()
		elif pad_for_slot[slot] != -1 and not pads.has(pad_for_slot[slot]) and int(_explicit_pad[slot]) < 0:
			pad_for_slot[slot] = -1


func _rebuild_input_map() -> void:
	for slot in 4:
		var kind := int(slot_devices.get(slot, DeviceKind.NONE))
		var keymap_idx := -1
		if kind == DeviceKind.KEYBOARD1:
			keymap_idx = 0
		elif kind == DeviceKind.KEYBOARD2:
			keymap_idx = 1
		for what in DIRS + ["bomb", "action"]:
			var a := action_name(slot, what)
			if InputMap.has_action(a):
				InputMap.action_erase_events(a)
			else:
				InputMap.add_action(a, 0.4)
			if keymap_idx >= 0:
				var ev := InputEventKey.new()
				ev.device = -1
				ev.physical_keycode = KEYMAP[keymap_idx][what]
				if keymap_idx == 1 and what == "action":
					ev.location = KEY_LOCATION_RIGHT   # yalnızca Sağ Shift
				InputMap.action_add_event(a, ev)
				if slot == _alt_keys_slot and keymap_idx == 0:
					var alt := InputEventKey.new()
					alt.device = -1
					alt.physical_keycode = KEYMAP[1][what]
					if what == "action":
						alt.location = KEY_LOCATION_RIGHT
					InputMap.action_add_event(a, alt)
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
		# Dokunmatik çapraz giriş: dik ikinci eksen eklenir; GameState "dönmek istenen" ekseni seçer
		var aux: Vector2i = _touch_aux.get(slot, Vector2i.ZERO)
		if aux != Vector2i.ZERO and (aux.x == 0) != (cmd.move.x == 0):
			cmd.move += aux
	cmd.place_bomb = _bomb_latch[slot]
	cmd.action = _action_latch[slot]
	_bomb_latch[slot] = false
	_action_latch[slot] = false
	return cmd


## Dokunmatik kontrol (TouchControls) için kenar tetiklemeli bomba/eylem: klavye/gamepad latch'iyle aynı yol.
func set_touch_aux(slot: int, v: Vector2i) -> void:
	_touch_aux[slot] = v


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
		_touch_aux[slot] = Vector2i.ZERO


## Menüler için: herhangi bir slotun herhangi bir tuşu basıldı mı
func any_slot_pressed() -> bool:
	for slot in 4:
		for what in DIRS + ["bomb", "action"]:
			if Input.is_action_pressed(action_name(slot, what)):
				return true
	return false
