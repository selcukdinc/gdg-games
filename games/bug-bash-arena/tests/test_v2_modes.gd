extends GutTest
## v2.0 Modüler Oyun Modları testleri: Bellek Sızıntısı, DDoS Fırtınası, Overclock, Kaos Kutuları,
## Sudden Death kapatma ve Elektrik Kesintisi akustik ses yalıtımı.

const T := GameState.TICK
const W := GameState.W


func _make_mod(mods: Dictionary, clear_crates := true) -> GameState:
	var cfg := MatchConfig.new()
	cfg.player_count = 2
	cfg.seed = 42
	cfg.sudden_orient = 0
	for k in mods.keys():
		cfg.modifiers[k] = mods[k]
	var g := GameState.new(cfg)
	g.start_round()
	g.skip_countdown()
	if clear_crates:
		for y in GameState.H:
			for x in GameState.W:
				if g.tile_at(Vector2i(x, y)) == GameState.Tile.CRATE:
					g._tiles[y * W + x] = GameState.Tile.EMPTY
	return g


func test_overclock_starts_with_boosted_stats() -> void:
	var g := _make_mod({"overclock": true})
	var p: PlayerState = g.players()[0]
	assert_gt(float(p.stats["speed"]), GameState.BASE_SPEED)
	assert_eq(int(p.stats["range"]), 2)
	assert_eq(int(p.stats["max_bombs"]), 2)


func test_sudden_death_modifier_can_be_disabled() -> void:
	var g := _make_mod({"sudden_death": false})
	g._time_left = 10.0
	for _i in 120:
		g.step(T, [])
	assert_false(g.is_sudden_death(), "sudden_death=false iken duvar daralması başlamamalı")


func test_memory_leak_warns_opens_eliminates_and_closes() -> void:
	var cfg := MatchConfig.new()
	cfg.player_count = 3
	cfg.seed = 42
	cfg.sudden_orient = 0
	cfg.modifiers["memory_leak"] = true
	var g := GameState.new(cfg)
	g.start_round()
	g.skip_countdown()
	for y in GameState.H:
		for x in GameState.W:
			if g.tile_at(Vector2i(x, y)) == GameState.Tile.CRATE:
				g._tiles[y * W + x] = GameState.Tile.EMPTY
	watch_signals(g)
	# İlk dalga ~3.5 sn'de uyarır, 1.8 sn sonra açılır
	for _i in 60 * 6:
		g.step(T, [])
	assert_signal_emitted(g, "tile_leak_warn")
	assert_signal_emitted(g, "tile_leak_open")
	assert_gt(g.leak_open_cells().size(), 0)
	# Açık bir boşluk hücresine giren oyuncu Firewall olsa bile düşer (3 oyuncu olduğu için tur devam eder)
	var pit: Vector2i = g.leak_open_cells()[0]
	var p1: PlayerState = g.players()[1]
	p1.effects["firewall"] = true
	p1.pos = Vector2(pit)
	g.step(T, [])
	assert_false(p1.alive, "Bellek Sızıntısı çukuruna düşen oyuncu elenmeli")
	# 3 sn sonra çukur kapanmalı
	for _i in 60 * 4:
		g.step(T, [])
	assert_signal_emitted(g, "tile_leak_close")


func test_ddos_storm_triggers_when_crates_low_and_drops_bombs() -> void:
	var g := _make_mod({"ddos_storm": true}, true)
	watch_signals(g)
	for _i in 60 * 3:
		g.step(T, [])
	assert_true(g.is_ddos_active(), "kutular azalınca DDoS Fırtınası devreye girmeli")
	assert_signal_emitted(g, "ddos_warn")
	assert_signal_emitted(g, "ddos_bomb_dropped")
	assert_gt(g.bombs().size(), 0, "gökten düşen aktif bombalar oluşmalı")


func test_blackout_acoustic_occlusion_changes_with_crates() -> void:
	var g := _make_mod({"blackout": true}, true)
	g.players()[0].pos = Vector2(1, 1)
	Audio.bind_state(g, [0])
	# Açık koridor: (1,1) -> (9,1) arasında engel yok
	var clear_ac: Dictionary = Audio._acoustic_mod(Vector2i(9, 1))
	# Araya 3 kutu koy: ses ciddi biçimde zayıflamalı
	g._tiles[1 * W + 3] = GameState.Tile.CRATE
	g._tiles[1 * W + 5] = GameState.Tile.CRATE
	g._tiles[1 * W + 7] = GameState.Tile.CRATE
	var blocked_ac: Dictionary = Audio._acoustic_mod(Vector2i(9, 1))
	assert_lt(float(blocked_ac["db"]), float(clear_ac["db"]) - 10.0, "kutular sesi yalıtmalı")
	assert_false(bool(blocked_ac["audible"]), "uzak + 3 kutu arkasındaki patlama neredeyse duyulmamalı")
	Audio.unbind_state()
