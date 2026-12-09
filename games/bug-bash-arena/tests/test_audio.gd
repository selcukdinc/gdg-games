## Ses sistemi birim testleri (T-55b): varlık yükleme, bus/limiter, patlama sınırı, perk tonları,
## çevrimiçi net_event API'si ve mobil dokunma kilit açma davranışı.
extends GutTest

var _prev_unlocked: bool = false


func before_each() -> void:
	_prev_unlocked = Audio.unlocked
	Audio.unbind_state()
	Audio.stop_music()
	Audio._last_sfx_key = ""


func after_each() -> void:
	Audio.unbind_state()
	Audio.stop_music()
	Audio.unlocked = _prev_unlocked


func test_all_sfx_and_music_keys_load() -> void:
	for key in Audio.WARM_SFX:
		var s: AudioStream = Audio._stream(key, key == "sfx_fuse")
		assert_not_null(s, "SFX yüklenemedi: " + key)
		assert_true(s is AudioStreamOggVorbis, "OggVorbis değil: " + key)
		assert_gt(s.get_length(), 0.05, "Boş akış: " + key)

	for mkey in [
		"mus_menu", "mus_match", "mus_match_tension",
		"mus_winter", "mus_winter_tension",
		"mus_blackout", "mus_blackout_tension",
		"mus_sudden_death",
	]:
		var ms: AudioStream = Audio._stream(mkey, true)
		assert_not_null(ms, "Müzik yüklenemedi: " + mkey)
		assert_true(ms is AudioStreamOggVorbis, "OggVorbis değil: " + mkey)
		assert_gt(ms.get_length(), 10.0, "Müzik çok kısa: " + mkey)


func test_bus_layout_and_limiters() -> void:
	var names: Array[String] = []
	for i in AudioServer.bus_count:
		names.append(AudioServer.get_bus_name(i))
	assert_eq(names, ["Master", "Music", "SFX", "UI"])

	var master_idx := AudioServer.get_bus_index(&"Master")
	assert_gte(AudioServer.get_bus_effect_count(master_idx), 1)
	assert_true(AudioServer.get_bus_effect(master_idx, 0) is AudioEffectHardLimiter)

	var sfx_idx := AudioServer.get_bus_index(&"SFX")
	assert_gte(AudioServer.get_bus_effect_count(sfx_idx), 1)
	assert_true(AudioServer.get_bus_effect(sfx_idx, 0) is AudioEffectHardLimiter)


func test_explosion_cap_three_per_frame() -> void:
	Audio.unlocked = true
	var g := GameState.new(MatchConfig.new())
	Audio.bind_state(g)
	var before_voice: int = Audio._next_voice

	for i in 6:
		g.explosion_started.emit(i, Vector2i(1, 1), [Vector2i(1, 1)])

	assert_eq(Audio._explosions_this_frame, 3)
	var advanced := (Audio._next_voice - before_voice + Audio.SFX_VOICES) % Audio.SFX_VOICES
	assert_eq(advanced, 3, "Aynı karede en fazla 3 patlama sesi çalınmalı")


func test_perk_categories_map_to_expected_sfx() -> void:
	Audio.unlocked = true
	var g := GameState.new(MatchConfig.new())
	Audio.bind_state(g)

	for stat_perk in ["range", "batch", "cache"]:
		g.powerup_collected.emit(Vector2i(2, 2), stat_perk, 0)
		assert_eq(Audio._last_sfx_key, "sfx_powerup_collect", "İstatistik perki: " + stat_perk)

	for action_perk in ["push", "firewall", "deploy"]:
		g.powerup_collected.emit(Vector2i(2, 2), action_perk, 0)
		assert_eq(Audio._last_sfx_key, "sfx_powerup_action", "Aksiyon perki: " + action_perk)

	g.powerup_collected.emit(Vector2i(2, 2), "hotfix", 0)
	assert_eq(Audio._last_sfx_key, "sfx_powerup_bad", "Kötü perk: hotfix")


func test_net_event_known_and_unknown_kinds() -> void:
	Audio.unlocked = true
	var expected := {
		"join": "sfx_net_join",
		"leave": "sfx_net_leave",
		"ready": "sfx_net_ready",
		"start": "sfx_net_start",
		"lost": "sfx_net_lost",
		"back": "sfx_net_back",
	}
	for kind in expected:
		Audio.net_event(kind)
		assert_eq(Audio._last_sfx_key, expected[kind], "net_event: " + kind)

	var voice_before: int = Audio._next_voice
	var last_before: String = Audio._last_sfx_key
	Audio.net_event("")
	Audio.net_event("unknown_xyz")
	assert_eq(Audio._next_voice, voice_before, "Bilinmeyen kind ses çalmamalı")
	assert_eq(Audio._last_sfx_key, last_before, "Bilinmeyen kind son anahtarı değiştirmemeli")


func test_silent_before_unlock_and_touch_unlocks_once() -> void:
	Audio.unlocked = false
	var voice_before: int = Audio._next_voice

	Audio.sfx("sfx_bomb_place")
	Audio.net_event("join")
	Audio.ui_emoji()
	assert_eq(Audio._next_voice, voice_before, "Unlock öncesi hiçbir ses çalmamalı")
	assert_eq(Audio._last_sfx_key, "", "Unlock öncesi _last_sfx_key boş kalmalı")

	Audio.prewarm()
	assert_false(Audio.unlocked, "prewarm() sesi açmamalı")

	# Bırakma dokunuşu sesi açmaz
	var release_touch := InputEventScreenTouch.new()
	release_touch.pressed = false
	Audio._input(release_touch)
	assert_false(Audio.unlocked, "ScreenTouch release sesi açmamalı")

	# İlk basma dokunuşu sesi açar
	var press_touch := InputEventScreenTouch.new()
	press_touch.pressed = true
	Audio._input(press_touch)
	assert_true(Audio.unlocked, "İlk ScreenTouch sesi açmalı")

	# İkinci unlock çağrısı idempotent olmalı (hata vermeden tek seferlik)
	Audio.unlock()
	assert_true(Audio.unlocked)
	Audio.ui_emoji()
	assert_eq(Audio._last_sfx_key, "sfx_emoji_pop")
