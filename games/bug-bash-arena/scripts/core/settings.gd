## Kullanıcı ayarları (autoload). Sözleşme: docs/CODE_CONTRACT.md §7
extends Node

const PATH := "user://settings.cfg"

var reduced_fx: bool = false
var master_volume: float = 1.0
var sfx_volume: float = 1.0
var music_volume: float = 0.7
## Dokunmatik kontrol (T-43): boyut 0=S 1=M 2=L, opaklık 0.3–1.0, solak modu (joystick sağda, düğmeler solda)
signal touch_changed
var touch_size: int = 1
var touch_opacity: float = 0.85
var touch_left_handed: bool = false


func _ready() -> void:
	load_settings()


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return
	reduced_fx = cfg.get_value("fx", "reduced", reduced_fx)
	master_volume = cfg.get_value("audio", "master", master_volume)
	sfx_volume = cfg.get_value("audio", "sfx", sfx_volume)
	music_volume = cfg.get_value("audio", "music", music_volume)
	touch_size = clampi(int(cfg.get_value("touch", "size", touch_size)), 0, 2)
	touch_opacity = clampf(float(cfg.get_value("touch", "opacity", touch_opacity)), 0.3, 1.0)
	touch_left_handed = bool(cfg.get_value("touch", "left_handed", touch_left_handed))


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("fx", "reduced", reduced_fx)
	cfg.set_value("audio", "master", master_volume)
	cfg.set_value("audio", "sfx", sfx_volume)
	cfg.set_value("audio", "music", music_volume)
	cfg.set_value("touch", "size", touch_size)
	cfg.set_value("touch", "opacity", touch_opacity)
	cfg.set_value("touch", "left_handed", touch_left_handed)
	cfg.save(PATH)
