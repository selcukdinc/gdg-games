## Kullanıcı ayarları (autoload). Sözleşme: docs/CODE_CONTRACT.md §7
extends Node

const PATH := "user://settings.cfg"

var reduced_fx: bool = false
var master_volume: float = 1.0
var sfx_volume: float = 1.0
var music_volume: float = 0.7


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


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("fx", "reduced", reduced_fx)
	cfg.set_value("audio", "master", master_volume)
	cfg.set_value("audio", "sfx", sfx_volume)
	cfg.set_value("audio", "music", music_volume)
	cfg.save(PATH)
