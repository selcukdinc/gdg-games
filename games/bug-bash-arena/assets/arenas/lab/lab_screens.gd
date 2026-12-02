## Kampüs Lab arka plan ekranları ve sunucu LED'leri için hafif dekor animasyonu.
## Yalnızca arn_lab dekoru içindir; oyun durumuna erişmez.
extends Node3D

var _t := 0.0
var _screen_mats: Array[StandardMaterial3D] = []
var _led_mats: Array[StandardMaterial3D] = []


func _ready() -> void:
	for s_name in ["ScreenA", "ScreenB", "ScreenC"]:
		var mi := find_child(s_name, true, false) as MeshInstance3D
		if mi and mi.mesh:
			for surf_idx in range(mi.mesh.get_surface_count()):
				var mat := mi.get_active_material(surf_idx)
				if mat is StandardMaterial3D and mat.emission_enabled:
					var dup := mat.duplicate() as StandardMaterial3D
					mi.set_surface_override_material(surf_idx, dup)
					_screen_mats.append(dup)

	var leds := find_child("ServerLEDs", true, false) as MeshInstance3D
	if leds and leds.mesh:
		for surf_idx in range(leds.mesh.get_surface_count()):
			var mat := leds.get_active_material(surf_idx)
			if mat is StandardMaterial3D and mat.emission_enabled:
				var dup := mat.duplicate() as StandardMaterial3D
				leds.set_surface_override_material(surf_idx, dup)
				_led_mats.append(dup)


func _process(delta: float) -> void:
	_t += delta
	for i in range(_screen_mats.size()):
		var pulse := 0.70 + 0.45 * (0.5 + 0.5 * sin(_t * (1.8 + float(i) * 0.45) + float(i) * 1.3))
		_screen_mats[i].emission_energy_multiplier = pulse

	for i in range(_led_mats.size()):
		var blink := 1.0 if fmod(_t * (2.2 + float(i) * 0.9) + float(i) * 0.7, 1.0) > 0.35 else 0.25
		_led_mats[i].emission_energy_multiplier = 1.2 * blink
