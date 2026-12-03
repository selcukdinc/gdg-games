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
## 3B çözünürlük ölçeği (T-43b): 1.0 / 0.85 / 0.75. Dokunmatik cihazda ilk açılışta 0.85 + reduced_fx.
const RENDER_SCALES := [1.0, 0.85, 0.75]
var render_scale: float = 1.0
var _mobile_defaults_done := false
var touch_opacity: float = 0.85
var touch_left_handed: bool = false


func _ready() -> void:
	load_settings()


func load_settings() -> void:
	var cfg := ConfigFile.new()
	var loaded := cfg.load(PATH) == OK
	if not loaded:
		_apply_mobile_defaults()
		return
	reduced_fx = cfg.get_value("fx", "reduced", reduced_fx)
	master_volume = cfg.get_value("audio", "master", master_volume)
	sfx_volume = cfg.get_value("audio", "sfx", sfx_volume)
	music_volume = cfg.get_value("audio", "music", music_volume)
	touch_size = clampi(int(cfg.get_value("touch", "size", touch_size)), 0, 2)
	touch_opacity = clampf(float(cfg.get_value("touch", "opacity", touch_opacity)), 0.3, 1.0)
	touch_left_handed = bool(cfg.get_value("touch", "left_handed", touch_left_handed))
	render_scale = float(cfg.get_value("fx", "render_scale", render_scale))
	_mobile_defaults_done = bool(cfg.get_value("meta", "mobile_defaults", false))
	if not _mobile_defaults_done:
		_apply_mobile_defaults()


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("fx", "reduced", reduced_fx)
	cfg.set_value("audio", "master", master_volume)
	cfg.set_value("audio", "sfx", sfx_volume)
	cfg.set_value("audio", "music", music_volume)
	cfg.set_value("fx", "render_scale", render_scale)
	cfg.set_value("meta", "mobile_defaults", _mobile_defaults_done)
	cfg.set_value("touch", "size", touch_size)
	cfg.set_value("touch", "opacity", touch_opacity)
	cfg.set_value("touch", "left_handed", touch_left_handed)
	cfg.save(PATH)


## Dokunmatik cihazda ilk açılış: az efekt + 0.85 ölçek. Kullanıcı sonradan değiştirirse kalıcıdır (bir kez uygulanır).
func _apply_mobile_defaults() -> void:
	if _mobile_defaults_done:
		return
	_mobile_defaults_done = true
	if DisplayServer.is_touchscreen_available():
		reduced_fx = true
		render_scale = 0.85
	save_settings()


func render_scale_index() -> int:
	var best := 0
	for i in RENDER_SCALES.size():
		if absf(RENDER_SCALES[i] - render_scale) < absf(RENDER_SCALES[best] - render_scale):
			best = i
	return best
