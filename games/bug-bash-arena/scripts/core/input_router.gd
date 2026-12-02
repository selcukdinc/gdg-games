## Slot ↔ cihaz eşlemesi ve PlayerCommand üretimi (autoload). Sözleşme: docs/CODE_CONTRACT.md §3, §7
## T-02: yalnızca InputMap'i kodla kurar. Slot/gamepad mantığı T-25'te genişler.
extends Node

# Slot 0: WASD + Boşluk · Slot 1: ok tuşları + Enter · Slot 2/3: gamepad
const KEYMAP := {
	0: {"up": KEY_W, "down": KEY_S, "left": KEY_A, "right": KEY_D, "bomb": KEY_SPACE, "action": KEY_E},
	1: {"up": KEY_UP, "down": KEY_DOWN, "left": KEY_LEFT, "right": KEY_RIGHT, "bomb": KEY_ENTER, "action": KEY_SHIFT},
}


func _ready() -> void:
	_setup_input_map()


func _setup_input_map() -> void:
	for slot in 4:
		for dir in ["up", "down", "left", "right", "bomb", "action"]:
			var action := "p%d_%s" % [slot, dir]
			if not InputMap.has_action(action):
				InputMap.add_action(action, 0.3)
			if KEYMAP.has(slot):
				var ev := InputEventKey.new()
				ev.physical_keycode = KEYMAP[slot][dir]
				InputMap.action_add_event(action, ev)
		# Gamepad: slot numarası = cihaz numarası (2 ve 3 için; 0/1 de gamepad ile oynanabilir)
		_add_pad(slot, "up", JOY_AXIS_LEFT_Y, -1.0)
		_add_pad(slot, "down", JOY_AXIS_LEFT_Y, 1.0)
		_add_pad(slot, "left", JOY_AXIS_LEFT_X, -1.0)
		_add_pad(slot, "right", JOY_AXIS_LEFT_X, 1.0)
		_add_button(slot, "bomb", JOY_BUTTON_A)
		_add_button(slot, "action", JOY_BUTTON_B)


func _add_pad(slot: int, dir: String, axis: JoyAxis, value: float) -> void:
	var ev := InputEventJoypadMotion.new()
	ev.device = slot
	ev.axis = axis
	ev.axis_value = value
	InputMap.action_add_event("p%d_%s" % [slot, dir], ev)


func _add_button(slot: int, dir: String, button: JoyButton) -> void:
	var ev := InputEventJoypadButton.new()
	ev.device = slot
	ev.button_index = button
	InputMap.action_add_event("p%d_%s" % [slot, dir], ev)
