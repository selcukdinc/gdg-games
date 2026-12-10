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
## 3B çözünürlük ölçeği: 0 = Otomatik (T-61: %100 başlar, FPS düşerse kendiliğinden iner), 1.0 / 0.85 / 0.75 sabit.
## T-43b'deki "dokunmatikte %85" varsayılanı bilinear büyütme yüzünden görüntüyü bulandırıyordu (T-61); artık Otomatik.
const RENDER_SCALES := [0.0, 1.0, 0.85, 0.75]
const QUALITY_VERSION := 2
var render_scale: float = 0.0
var _mobile_defaults_done := false
var touch_opacity: float = 0.85
var touch_left_handed: bool = false
## v1.2: maçta kendi aldığın güçlendirmenin ne işe yaradığını ekranın kenarında yaz
var perk_tips: bool = true
## v2.1: yerel tarayıcı profili (oyuncu adı) ve kullanıcının kaydettiği lobi presetleri
var player_name: String = ""
var saved_presets: Array = []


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
	perk_tips = bool(cfg.get_value("ui", "perk_tips", perk_tips))
	player_name = str(cfg.get_value("profile", "player_name", player_name))
	var presets_raw := str(cfg.get_value("profile", "saved_presets", ""))
	if not presets_raw.is_empty():
		var parsed: Variant = JSON.parse_string(presets_raw)
		if parsed is Array:
			saved_presets = parsed
	render_scale = float(cfg.get_value("fx", "render_scale", render_scale))
	_mobile_defaults_done = bool(cfg.get_value("meta", "mobile_defaults", false))
	# T-61 göçü: eski dokunmatik varsayılanı (%85) kalıcı kalmasın, Otomatik'e dön
	if int(cfg.get_value("meta", "quality_version", 1)) < QUALITY_VERSION:
		if is_equal_approx(render_scale, 0.85):
			render_scale = 0.0
			if reduced_fx and DisplayServer.is_touchscreen_available():
				reduced_fx = false   # T-43b'nin otomatik "az efekt"i patlamayı cılız/donuk gösteriyordu; erişilebilirlik için elle açılabilir
		save_settings()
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
	cfg.set_value("meta", "quality_version", QUALITY_VERSION)
	cfg.set_value("touch", "size", touch_size)
	cfg.set_value("touch", "opacity", touch_opacity)
	cfg.set_value("touch", "left_handed", touch_left_handed)
	cfg.set_value("ui", "perk_tips", perk_tips)
	cfg.set_value("profile", "player_name", player_name)
	cfg.set_value("profile", "saved_presets", JSON.stringify(saved_presets))
	cfg.save(PATH)


func save_preset(preset: Dictionary) -> void:
	var pname := str(preset.get("name", "")).strip_edges().substr(0, 20)
	if pname.is_empty():
		return
	var entry := {
		"name": pname,
		"arena": str(preset.get("arena", "hackathon")),
		"max_players": clampi(int(preset.get("max_players", 4)), 2, 4),
		"fill_bots": bool(preset.get("fill_bots", true)),
		"modifiers": (preset.get("modifiers", {}) as Dictionary).duplicate(),
	}
	for i in saved_presets.size():
		if str((saved_presets[i] as Dictionary).get("name", "")).to_lower() == pname.to_lower():
			saved_presets[i] = entry
			save_settings()
			return
	saved_presets.append(entry)
	while saved_presets.size() > 8:
		saved_presets.pop_front()
	save_settings()


func delete_preset(preset_name: String) -> void:
	for i in range(saved_presets.size() - 1, -1, -1):
		if str((saved_presets[i] as Dictionary).get("name", "")) == preset_name:
			saved_presets.remove_at(i)
	save_settings()


## Dokunmatik cihazda ilk açılış (bir kez): kalite Otomatik, efektler tam (T-61; eskiden az efekt + %85 idi).
func _apply_mobile_defaults() -> void:
	if _mobile_defaults_done:
		return
	_mobile_defaults_done = true
	if DisplayServer.is_touchscreen_available():
		render_scale = 0.0   # Otomatik; efektler tam (T-61: otomatik "az efekt" patlamayı bozuyordu)
	save_settings()


func render_scale_index() -> int:
	var best := 0
	for i in RENDER_SCALES.size():
		if absf(RENDER_SCALES[i] - render_scale) < absf(RENDER_SCALES[best] - render_scale):
			best = i
	return best
