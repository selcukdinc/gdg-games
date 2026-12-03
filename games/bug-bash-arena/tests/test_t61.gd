## T-61: mobil performans/netlik — otomatik çözünürlük, ayar göçü, patlama, bot kararlarının korunması.
extends GutTest


func test_auto_quality_steps_down_after_two_low_windows() -> void:
	assert_eq(AutoQuality.next_index(0, 60.0, 0), 0, "hızlıysa değişmez")
	assert_eq(AutoQuality.next_index(0, 30.0, 1), 0, "tek düşük pencere yetmez")
	assert_eq(AutoQuality.next_index(0, 30.0, 2), 1, "iki düşük pencere: bir basamak in")
	assert_eq(AutoQuality.next_index(AutoQuality.STEPS.size() - 1, 10.0, 5), AutoQuality.STEPS.size() - 1, "taban")


func test_auto_quality_never_raises() -> void:
	for i in AutoQuality.STEPS.size():
		assert_gte(AutoQuality.next_index(i, 120.0, 0), i)


func test_auto_quality_starts_at_full_resolution() -> void:
	var aq := AutoQuality.new()
	assert_eq(aq.current_scale(), 1.0)
	aq.free()


func test_render_scale_options_include_auto() -> void:
	assert_eq(Settings.RENDER_SCALES[0], 0.0, "ilk seçenek Otomatik")
	assert_eq(Settings.render_scale_index() >= 0, true)


func test_explosion_reduced_variant_keeps_flame_animation() -> void:
	var src := FileAccess.get_file_as_string("res://assets/vfx/vfx_explosion.gd")
	assert_false(src.contains("var fspeed := 0.0 if reduced"), "azaltılmış patlamada alev donuk olmamalı")


func test_hard_bots_deterministic_with_escape_cache() -> void:
	# Kaçış alanı önbelleği gizli global durum bırakmamalı: aynı tohum ve duruma sahip iki bot takımı aynı komutları üretir
	# (eski koda karşı birebir eşitlik bot_sim A/B ile T-61.done.md'de doğrulandı)
	var cfg := MatchConfig.new()
	cfg.player_count = 4
	cfg.seed = 4242
	var a := GameState.new(cfg)
	var b := GameState.new(cfg)
	a.start_round()
	b.start_round()
	var bots_a: Array = []
	var bots_b: Array = []
	for i in 4:
		bots_a.append(BotBrain.new(i, BotBrain.Level.HARD, 99 + i))
		bots_b.append(BotBrain.new(i, BotBrain.Level.HARD, 99 + i))
	for t in 900:
		var ca: Array = []
		var cb: Array = []
		for i in 4:
			ca.append(bots_a[i].command(a))
			cb.append(bots_b[i].command(b))
		for i in 4:
			assert_eq(ca[i].move, cb[i].move, "tick %d slot %d" % [t, i])
			assert_eq(ca[i].place_bomb, cb[i].place_bomb)
		a.step(GameState.TICK, ca)
		b.step(GameState.TICK, cb)
