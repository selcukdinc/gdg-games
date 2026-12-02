## Ses akışı (autoload). Anahtarlar docs/AUDIO.md'dedir; dosya yoksa sessiz geçilir.
## Tarayıcı ilk etkileşimden önce ses başlatmaz; ilk girişte `unlock()` çağrılır.
## Maç sesleri `bind_state()` ile GameState sinyallerine bağlanır; menü sesleri `ui_*()` ile çalınır.
extends Node

const DIR := "res://assets/audio/"
const SFX_VOICES := 10

var unlocked: bool = false

var _cache: Dictionary = {}
var _voices: Array[AudioStreamPlayer] = []
var _next_voice := 0
var _music: AudioStreamPlayer
var _music_key := ""
var _fuse: AudioStreamPlayer
var _live_bombs := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS   # duraklatmada menü sesleri çalmaya devam etsin
	for i in SFX_VOICES:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_voices.append(p)
	_music = AudioStreamPlayer.new()
	add_child(_music)
	_fuse = AudioStreamPlayer.new()
	_fuse.stream = _stream("sfx_fuse", true)
	add_child(_fuse)
	apply_volumes()


func _input(event: InputEvent) -> void:
	if unlocked:
		return
	if event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton:
		if event.is_pressed():
			unlock()


func unlock() -> void:
	unlocked = true
	AudioServer.set_bus_mute(0, false)
	apply_volumes()


## Ayarlar değişince çağrılır (menüdeki kaydırıcılar)
func apply_volumes() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(Settings.master_volume, 0.0001)))
	if _music:
		_music.volume_db = _music_db()
	if _fuse:
		_fuse.volume_db = _sfx_db(-8.0)


func _sfx_db(offset := 0.0) -> float:
	return linear_to_db(maxf(Settings.sfx_volume, 0.0001)) + offset


func _music_db() -> float:
	return linear_to_db(maxf(Settings.music_volume, 0.0001)) - 4.0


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

## Kalıcı ısındırma (T-32c): tüm sfx akışlarını -80 dB'de bir kez çalar. Ogg akışının ilk çalınışı (çözücü/oynatıcı
## kurulumu) web'de 100 ms+ takılma yaratıyordu; geri sayım sırasında bedeli ödenir. `unlocked` gerektirmez.
const WARM_SFX := [
	"sfx_bomb_place", "sfx_crate_break", "sfx_eliminate", "sfx_explosion_a", "sfx_explosion_b", "sfx_go", "sfx_kick",
	"sfx_match_win", "sfx_powerup_bad", "sfx_powerup_spawn", "sfx_round_win", "sfx_server_drop", "sfx_shield",
]


func prewarm() -> void:
	for key in WARM_SFX:
		var s := _stream(key)
		if s == null:
			continue
		var p := AudioStreamPlayer.new()
		p.stream = s
		p.volume_db = -80.0
		add_child(p)
		p.play()
		p.finished.connect(p.queue_free)


func sfx(key: String, volume_offset_db := 0.0) -> void:
	if not unlocked:
		return
	var s := _stream(key)
	if s == null:
		return
	PerfProbe.mark("sfx:" + key)
	var p := _voices[_next_voice]
	_next_voice = (_next_voice + 1) % SFX_VOICES
	p.stream = s
	p.volume_db = _sfx_db(volume_offset_db)
	p.play()


func music(key: String) -> void:
	if key == _music_key and _music.playing:
		return
	_music_key = key
	var s := _stream(key, true)
	if s == null:
		_music.stop()
		return
	_music.stream = s
	_music.volume_db = _music_db()
	if unlocked:
		_music.play()


func stop_music() -> void:
	_music_key = ""
	_music.stop()


func current_music() -> String:
	return _music_key


func _process(_delta: float) -> void:
	# unlock'tan önce istenen müzik, ilk etkileşimde başlasın
	if unlocked and _music_key != "" and not _music.playing and _music.stream != null:
		_music.play()


func ui_move() -> void:
	sfx("sfx_ui_move", 6.0)


func ui_select() -> void:
	sfx("sfx_ui_select")


func ui_back() -> void:
	sfx("sfx_ui_back")


# ---------------------------------------------------------------- maç sinyalleri

func bind_state(state: GameState) -> void:
	_live_bombs = 0
	_fuse.stop()
	state.round_started.connect(_on_round_started)
	state.countdown_tick.connect(_on_countdown)
	state.round_ended.connect(_on_round_ended)
	state.match_ended.connect(_on_match_ended)
	state.player_eliminated.connect(func(_i: int, _c: Vector2i, _b: int) -> void: sfx("sfx_eliminate"))
	state.bomb_placed.connect(_on_bomb_placed)
	state.bomb_kicked.connect(func(_i: int, _d: Vector2i) -> void: sfx("sfx_kick"))
	state.explosion_started.connect(_on_explosion)
	state.crate_destroyed.connect(func(_c: Vector2i) -> void: sfx("sfx_crate_break", -4.0))
	state.powerup_spawned.connect(func(_c: Vector2i, _k: String) -> void: sfx("sfx_powerup_spawn", -3.0))
	state.powerup_collected.connect(_on_powerup_collected)
	state.shield_consumed.connect(func(_i: int) -> void: sfx("sfx_shield"))
	state.sudden_death_started.connect(func() -> void: music("mus_sudden_death"))
	state.server_dropped.connect(func(_c: Vector2i) -> void: sfx("sfx_server_drop", -2.0))


## Maç sahnesinden çıkarken: fitil sesi kalmasın
func unbind_state() -> void:
	_live_bombs = 0
	_fuse.stop()


func _on_round_started(_round: int) -> void:
	_live_bombs = 0
	_fuse.stop()
	music("mus_match")


func _on_countdown(seconds_left: int) -> void:
	sfx("sfx_go" if seconds_left <= 0 else "sfx_countdown", 4.0)


func _on_round_ended(winner_id: int) -> void:
	_fuse.stop()
	_live_bombs = 0
	if winner_id >= 0:
		sfx("sfx_round_win")


func _on_match_ended(_winner_id: int) -> void:
	sfx("sfx_match_win")


func _on_bomb_placed(_id: int, _cell: Vector2i, _owner: int, _fuse_time: float) -> void:
	sfx("sfx_bomb_place")
	_live_bombs += 1
	if not _fuse.playing and unlocked:
		_fuse.play()


func _on_explosion(_id: int, _center: Vector2i, _cells: Array) -> void:
	sfx("sfx_explosion_a" if randf() < 0.5 else "sfx_explosion_b", -2.0)
	_live_bombs = maxi(0, _live_bombs - 1)
	if _live_bombs == 0:
		_fuse.stop()


func _on_powerup_collected(_cell: Vector2i, kind: String, _player: int) -> void:
	sfx("sfx_powerup_bad" if kind == "hotfix" else "sfx_powerup_collect")
