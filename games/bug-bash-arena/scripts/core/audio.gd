## Ses akışı (autoload). Tarayıcı ilk etkileşimden önce ses başlatmaz; ilk girişte `unlock()` çağrılır.
## T-02: iskelet. Gerçek müzik/sfx T-25'te.
extends Node

var unlocked: bool = false


func _input(event: InputEvent) -> void:
	if unlocked:
		return
	if event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton:
		if event.is_pressed():
			unlock()


func unlock() -> void:
	unlocked = true
	AudioServer.set_bus_mute(0, false)
	AudioServer.set_bus_volume_db(0, linear_to_db(Settings.master_volume))
