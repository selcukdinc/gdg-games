## Ses akışı (autoload). Anahtarlar docs/AUDIO.md'dedir; dosya yoksa sessiz geçilir.
## Tarayıcı ilk etkileşimden önce ses başlatmaz; ilk girişte `unlock()` çağrılır.
## Maç sesleri `bind_state()` ile GameState sinyallerine bağlanır; menü sesleri `ui_*()` ile çalınır.
## Bus düzeni (default_bus_layout.tres): Master / Music / SFX (Limiter) / UI.
extends Node

const DIR := "res://assets/audio/"
const SFX_VOICES := 12
const MAX_EXPLOSIONS_PER_FRAME := 3
const ACTION_PERKS := ["push", "firewall", "deploy"]
const NET_EVENTS := {
	"join": "sfx_net_join",
	"leave": "sfx_net_leave",
	"ready": "sfx_net_ready",
	"start": "sfx_net_start",
	"lost": "sfx_net_lost",
	"back": "sfx_net_back",
}

var unlocked: bool = false

var _cache: Dictionary = {}
var _voices: Array[AudioStreamPlayer] = []
var _next_voice := 0
var _music: AudioStreamPlayer
var _music_tension: AudioStreamPlayer
var _music_key := ""
var _tension_target := 0.0
var _tension_level := 0.0
var _bound_state: GameState = null
var _listener_ids: Array = []
var _fuse: AudioStreamPlayer
var _live_bombs := 0
var _explosion_frame := -1
var _explosions_this_frame := 0
var _last_sfx_key := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS   # duraklatmada menü sesleri çalmaya devam etsin
	for i in SFX_VOICES:
		var p := AudioStreamPlayer.new()
		p.bus = _safe_bus(&"SFX")
		add_child(p)
		_voices.append(p)
	_music = AudioStreamPlayer.new()
	_music.bus = _safe_bus(&"Music")
	add_child(_music)
	_music_tension = AudioStreamPlayer.new()
	_music_tension.bus = _safe_bus(&"Music")
	_music_tension.volume_db = -80.0
	add_child(_music_tension)
	_fuse = AudioStreamPlayer.new()
	_fuse.bus = _safe_bus(&"SFX")
	_fuse.stream = _stream("sfx_fuse", true)
	add_child(_fuse)
	apply_volumes()


func _safe_bus(bus_name: StringName) -> StringName:
	return bus_name if AudioServer.get_bus_index(bus_name) >= 0 else &"Master"


func _input(event: InputEvent) -> void:
	if unlocked:
		return
	if event is InputEventScreenTouch and event.pressed:
		unlock()
		return
	if event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton:
		if event.is_pressed():
			unlock()


func unlock() -> void:
	if unlocked:
		return
	unlocked = true
	AudioServer.set_bus_mute(0, false)
	apply_volumes()
	if _live_bombs > 0 and _fuse and _fuse.stream != null and not _fuse.playing:
		_update_fuse_volume()
		_fuse.play()


## Ayarlar değişince çağrılır (menüdeki kaydırıcılar -> Master / Music / SFX / UI bus'ları)
func apply_volumes() -> void:
	_set_bus_linear(&"Master", Settings.master_volume, 0.0)
	_set_bus_linear(&"Music", Settings.music_volume, -4.0)
	_set_bus_linear(&"SFX", Settings.sfx_volume, 0.0)
	_set_bus_linear(&"UI", Settings.sfx_volume, 0.0)
	if _music:
		_music.volume_db = 0.0 if AudioServer.get_bus_index(&"Music") >= 0 else _music_db()
	_update_fuse_volume()


func _set_bus_linear(bus_name: StringName, linear: float, offset_db: float) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx < 0:
		return
	var clamped := clampf(linear, 0.0, 1.5)
	AudioServer.set_bus_mute(idx, clamped <= 0.0005)
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(clamped, 0.0001)) + offset_db)


func _sfx_db(offset := 0.0) -> float:
	if AudioServer.get_bus_index(&"SFX") >= 0:
		return offset
	return linear_to_db(maxf(Settings.sfx_volume, 0.0001)) + offset


func _music_db() -> float:
	return linear_to_db(maxf(Settings.music_volume, 0.0001)) - 4.0


func _update_fuse_volume() -> void:
	if _fuse == null:
		return
	# Aktif bomba sayısı arttıkça global fitil döngüsü yumuşakça yükselir (1: -10 dB .. 4+: -3 dB)
	var extra_db := clampf(float(maxi(_live_bombs, 1) - 1) * 2.3, 0.0, 7.0)
	_fuse.volume_db = _sfx_db(-10.0 + extra_db)


func _stream(key: String, loop := false) -> AudioStream:
	var id := key + ("#loop" if loop else "")
	if _cache.has(id):
		return _cache[id]
	var path := DIR + key + ".ogg"
	var s: AudioStream = null
	var t0 := Time.get_ticks_usec()
	if ResourceLoader.exists(path):
		s = load(path) as AudioStream
		if s is AudioStreamOggVorbis:
			s = s.duplicate()
			s.loop = loop
	PerfProbe.span("audio_load:" + id, t0)
	_cache[id] = s
	return s


# ---------------------------------------------------------------- çalma

## Kalıcı ısındırma (T-32c / T-55): tüm sfx akışlarını -80 dB'de bir kez çalar. Ogg akışının ilk çalınışı
## web'de 100 ms+ takılma yaratıyordu; geri sayım sırasında bedeli ödenir. `unlocked` gerektirmez.
const WARM_SFX := [
	"sfx_bomb_place", "sfx_countdown", "sfx_crate_break", "sfx_eliminate", "sfx_emoji_pop",
	"sfx_explosion_a", "sfx_explosion_b", "sfx_fuse", "sfx_go", "sfx_kick", "sfx_match_win",
	"sfx_net_back", "sfx_net_join", "sfx_net_leave", "sfx_net_lost", "sfx_net_ready", "sfx_net_start",
	"sfx_powerup_action", "sfx_powerup_bad", "sfx_powerup_collect", "sfx_powerup_spawn",
	"sfx_round_win", "sfx_server_drop", "sfx_shield", "sfx_sudden_death_warn",
	"sfx_ui_back", "sfx_ui_move", "sfx_ui_select",
]


func _is_ui_key(key: String) -> bool:
	return key.begins_with("sfx_ui_") or key.begins_with("sfx_net_") or key == "sfx_emoji_pop"


func prewarm() -> void:
	for key in WARM_SFX:
		var s := _stream(key)
		if s == null:
			continue
		var p := AudioStreamPlayer.new()
		p.stream = s
		p.volume_db = -80.0
		p.bus = _safe_bus(&"UI" if _is_ui_key(key) else &"SFX")
		add_child(p)
		p.play()
		p.finished.connect(p.queue_free)


func sfx(key: String, volume_offset_db := 0.0, pitch_scale := 1.0, bus := "SFX") -> void:
	if not unlocked:
		return
	var s := _stream(key)
	if s == null:
		return
	PerfProbe.mark("sfx:" + key)
	_last_sfx_key = key
	var target_bus: StringName = StringName(bus)
	if target_bus == &"SFX" and _is_ui_key(key):
		target_bus = &"UI"
	var p := _voices[_next_voice]
	_next_voice = (_next_voice + 1) % SFX_VOICES
	p.bus = _safe_bus(target_bus)
	p.stream = s
	p.pitch_scale = clampf(pitch_scale, 0.5, 2.0)
	p.volume_db = _sfx_db(volume_offset_db)
	p.play()


func music(key: String) -> void:
	var resolved := key
	if not ResourceLoader.exists(DIR + resolved + ".ogg"):
		resolved = "mus_match"
	if resolved == _music_key and _music.playing:
		return
	_music_key = resolved
	var s := _stream(resolved, true)
	if s == null:
		_music.stop()
		_music_tension.stop()
		return
	_music.stream = s
	_music.bus = _safe_bus(&"Music")
	_music.volume_db = 0.0 if AudioServer.get_bus_index(&"Music") >= 0 else _music_db()
	# Dinamik gerilim katmanı (varsa senkron başlatılır, varsayılan sessiz)
	var t_stream := _stream(resolved + "_tension", true)
	_tension_level = 0.0
	_tension_target = 0.0
	if t_stream != null:
		_music_tension.stream = t_stream
		_music_tension.bus = _safe_bus(&"Music")
		_music_tension.volume_db = -80.0
	else:
		_music_tension.stop()
		_music_tension.stream = null
	if unlocked:
		_music.play()
		if _music_tension.stream != null:
			_music_tension.play()


func stop_music() -> void:
	_music_key = ""
	_tension_target = 0.0
	_tension_level = 0.0
	_music.stop()
	_music_tension.stop()


func set_tension(active: bool) -> void:
	_tension_target = 1.0 if active else 0.0


func current_music() -> String:
	return _music_key


func _process(delta: float) -> void:
	# unlock'tan önce istenen müzik, ilk etkileşimde başlasın
	if unlocked and _music_key != "" and not _music.playing and _music.stream != null:
		_music.play()
		if _music_tension.stream != null:
			_music_tension.play()
	if _music_tension != null and _music_tension.stream != null and _music_tension.playing:
		_tension_level = move_toward(_tension_level, _tension_target, delta * 0.8)
		var base := 0.0 if AudioServer.get_bus_index(&"Music") >= 0 else _music_db()
		_music_tension.volume_db = -80.0 if _tension_level <= 0.01 else (base + linear_to_db(_tension_level) - 2.0)


func ui_move() -> void:
	sfx("sfx_ui_move", 0.0, randf_range(0.98, 1.03), "UI")


func ui_select() -> void:
	sfx("sfx_ui_select", 0.0, 1.0, "UI")


func ui_back() -> void:
	sfx("sfx_ui_back", 0.0, 1.0, "UI")


func ui_emoji() -> void:
	sfx("sfx_emoji_pop", 0.0, randf_range(0.94, 1.06), "UI")


## Çevrimiçi lobi / bağlantı olayları (Net-İstemci çağırır).
## kind: "join" | "leave" | "ready" | "start" | "lost" | "back"; bilinmeyen kind sessizce yoksayılır.
func net_event(kind: String) -> void:
	if not NET_EVENTS.has(kind):
		return
	sfx(NET_EVENTS[kind], 0.0, 1.0, "UI")


# ---------------------------------------------------------------- maç sinyalleri

func bind_state(state: GameState, local_listener_ids: Array = []) -> void:
	_bound_state = state
	_listener_ids = local_listener_ids.duplicate()
	_live_bombs = 0
	_explosion_frame = -1
	_explosions_this_frame = 0
	_fuse.stop()
	state.round_started.connect(_on_round_started)
	state.countdown_tick.connect(_on_countdown)
	state.round_ended.connect(_on_round_ended)
	state.match_ended.connect(_on_match_ended)
	state.player_eliminated.connect(_on_player_eliminated)
	state.bomb_placed.connect(_on_bomb_placed)
	state.bomb_kicked.connect(func(_i: int, _d: Vector2i) -> void: sfx("sfx_kick", 0.0, randf_range(0.95, 1.05)))
	state.explosion_started.connect(_on_explosion)
	state.crate_destroyed.connect(_on_crate_destroyed)
	state.powerup_spawned.connect(func(_c: Vector2i, _k: String) -> void: sfx("sfx_powerup_spawn", -2.5))
	state.powerup_collected.connect(_on_powerup_collected)
	state.shield_consumed.connect(func(_i: int) -> void: sfx("sfx_shield"))
	state.sudden_death_started.connect(_on_sudden_death_started)
	state.server_dropped.connect(func(_c: Vector2i) -> void: sfx("sfx_server_drop", -1.5, randf_range(0.96, 1.04)))
	state.tile_leak_warn.connect(func(_cells: Array) -> void: sfx("sfx_countdown", -5.0, 0.72))
	state.tile_leak_open.connect(func(_cells: Array) -> void: sfx("sfx_powerup_bad", -3.5, 0.85))
	state.ddos_warn.connect(_on_ddos_warn)


## Maç sahnesinden çıkarken: fitil sesi kalmasın
func unbind_state() -> void:
	_bound_state = null
	_listener_ids.clear()
	_live_bombs = 0
	_tension_target = 0.0
	_fuse.stop()


## Elektrik Kesintisi: mesafe + aradaki kutu/duvar engeline göre ses zayıflaması (dB, pitch çarpanı).
## Çoklu ekran (LAN/Online) tek dinleyici bakışında kutular kırıldıkça uzak patlamalar daha net duyulur.
func _acoustic_mod(source_cell: Vector2i) -> Dictionary:
	if _bound_state == null or not _bound_state.config.has_mod("blackout") or _listener_ids.size() != 1:
		return {"db": 0.0, "pitch": 1.0, "audible": true}
	var lid := int(_listener_ids[0])
	if lid < 0 or lid >= _bound_state.players().size():
		return {"db": 0.0, "pitch": 1.0, "audible": true}
	var lp: PlayerState = _bound_state.players()[lid]
	if not lp.alive:
		return {"db": 0.0, "pitch": 1.0, "audible": true}
	var from := lp.cell()
	var dist := Vector2(from).distance_to(Vector2(source_cell))
	var blockers := _count_los_blockers(from, source_cell)
	var atten_db := -(maxf(0.0, dist - 2.0) * 2.6 + float(blockers) * 5.8)
	var pitch_mul := clampf(1.0 - float(blockers) * 0.05, 0.74, 1.0)
	return {"db": atten_db, "pitch": pitch_mul, "audible": atten_db > -28.0}


## Bresenham grid ışını: dinleyici ile kaynak arasındaki kırılmamış kutu/duvar/sunucu sayısı.
func _count_los_blockers(a: Vector2i, b: Vector2i) -> int:
	if _bound_state == null or a == b:
		return 0
	var x0 := a.x
	var y0 := a.y
	var x1 := b.x
	var y1 := b.y
	var dx := absi(x1 - x0)
	var dy := -absi(y1 - y0)
	var sx := 1 if x0 < x1 else -1
	var sy := 1 if y0 < y1 else -1
	var err := dx + dy
	var blockers := 0
	while true:
		if (x0 != a.x or y0 != a.y) and (x0 != b.x or y0 != b.y):
			var t := _bound_state.tile_at(Vector2i(x0, y0))
			if t == GameState.Tile.WALL or t == GameState.Tile.CRATE or t == GameState.Tile.SERVER:
				blockers += 1
		if x0 == x1 and y0 == y1:
			break
		var e2 := 2 * err
		if e2 >= dy:
			err += dy
			x0 += sx
		if e2 <= dx:
			err += dx
			y0 += sy
	return blockers


func _on_round_started(_round: int) -> void:
	_live_bombs = 0
	_fuse.stop()
	set_tension(false)
	if _bound_state != null:
		if _bound_state.config.has_mod("blackout"):
			music("mus_blackout")
			return
		if _bound_state.config.arena == "arn_winter":
			music("mus_winter")
			return
	music("mus_match")


func _on_ddos_warn(_cells: Array) -> void:
	set_tension(true)
	sfx("sfx_sudden_death_warn", -4.0, 1.25)


func _on_player_eliminated(_id: int, cell: Vector2i, _by: int) -> void:
	var ac := _acoustic_mod(cell)
	if bool(ac["audible"]):
		sfx("sfx_eliminate", float(ac["db"]) * 0.6, float(ac["pitch"]))
	if _bound_state != null and _bound_state.players().size() >= 3:
		var alive := 0
		for p: PlayerState in _bound_state.players():
			if p.alive:
				alive += 1
		if alive <= 2:
			set_tension(true)


func _on_crate_destroyed(cell: Vector2i) -> void:
	var ac := _acoustic_mod(cell)
	if bool(ac["audible"]):
		sfx("sfx_crate_break", -2.0 + float(ac["db"]), randf_range(0.94, 1.06) * float(ac["pitch"]))


func _on_sudden_death_started() -> void:
	sfx("sfx_sudden_death_warn", 1.0)
	music("mus_sudden_death")


func _on_countdown(seconds_left: int) -> void:
	if seconds_left <= 0:
		sfx("sfx_go", 1.5)
	else:
		# 3 -> 0.96, 2 -> 1.00, 1 -> 1.05 hafif perde yükselmesi
		var pitch := 1.0 + clampf(float(2 - seconds_left) * 0.045, -0.08, 0.08)
		sfx("sfx_countdown", 1.0, pitch)


func _on_round_ended(winner_id: int) -> void:
	_fuse.stop()
	_live_bombs = 0
	if winner_id >= 0:
		sfx("sfx_round_win")


func _on_match_ended(_winner_id: int) -> void:
	sfx("sfx_match_win")


func _on_bomb_placed(_id: int, cell: Vector2i, _owner: int, _fuse_time: float) -> void:
	var ac := _acoustic_mod(cell)
	if bool(ac["audible"]):
		sfx("sfx_bomb_place", float(ac["db"]), randf_range(0.95, 1.05) * float(ac["pitch"]))
	_live_bombs += 1
	_update_fuse_volume()
	if not _fuse.playing and unlocked and _fuse.stream != null:
		_fuse.play()


func _on_explosion(_id: int, center: Vector2i, _cells: Array) -> void:
	_live_bombs = maxi(0, _live_bombs - 1)
	if _live_bombs == 0:
		_fuse.stop()
	else:
		_update_fuse_volume()

	var ac := _acoustic_mod(center)
	if not bool(ac["audible"]):
		return

	# Aynı karede en fazla 3 patlama sesi + rastgele perde ±%8 (zincirde clipping önleme)
	var frame := Engine.get_process_frames()
	if frame != _explosion_frame:
		_explosion_frame = frame
		_explosions_this_frame = 0
	if _explosions_this_frame >= MAX_EXPLOSIONS_PER_FRAME:
		return
	_explosions_this_frame += 1
	var key := "sfx_explosion_a" if randf() < 0.5 else "sfx_explosion_b"
	sfx(key, -1.5 + float(ac["db"]), randf_range(0.92, 1.08) * float(ac["pitch"]))


func powerup_sfx_key(kind: String) -> String:
	if kind == "hotfix":
		return "sfx_powerup_bad"
	if kind in ACTION_PERKS:
		return "sfx_powerup_action"
	return "sfx_powerup_collect"


func _on_powerup_collected(_cell: Vector2i, kind: String, _player: int) -> void:
	sfx(powerup_sfx_key(kind))
