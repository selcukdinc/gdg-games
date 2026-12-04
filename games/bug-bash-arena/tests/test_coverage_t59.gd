extends GutTest
## T-59 test kapsamı: çevrimiçi tam maç (iki istemci + FakeServer), uyarlamalı input_delay, sonuç ekranı,
## ayar kalıcılığı, perk düşme oranı (3 tohum). Oyun kodu değiştirilmez.

var _nodes: Array = []


func after_each() -> void:
	get_tree().paused = false
	OnlineSession.clear_all()
	InputRouter.reset_default_assignments()
	for n in _nodes:
		if is_instance_valid(n):
			n.free()
	_nodes.clear()


func _add(n: Node) -> Node:
	add_child(n)
	_nodes.append(n)
	return n


# ---------------------------------------------------------------- çevrimiçi harness

## İki istemci + FakeServer; lobi kurulur, ev sahibi başlatır. input_delay start mesajında ezilir.
func _online_pair(delay: int) -> Dictionary:
	var srv := FakeServer.new()
	var host := _add(NetClient.new()) as NetClient
	host.fake_server = srv
	host.client_id = "t59-host"
	host.set_player_name("EvSahibi")
	var guest := _add(NetClient.new()) as NetClient
	guest.fake_server = srv
	guest.client_id = "t59-guest"
	guest.set_player_name("Misafir")
	var box := {"created": {}, "start": {}, "errors": []}
	host.lobby_created.connect(func(info: Dictionary) -> void: box["created"] = info)
	host.create_lobby({"name": "T59", "visibility": "public", "listed": true, "max_players": 4, "arena": "hackathon", "fill_bots": true})
	var lid := str((box["created"] as Dictionary)["id"])
	host.connect_lobby(lid, "", "", str((box["created"] as Dictionary)["host_key"]))
	guest.connect_lobby(lid)
	host.server_error.connect(func(code: String, _m: String) -> void: (box["errors"] as Array).append(code))
	guest.server_error.connect(func(code: String, _m: String) -> void: (box["errors"] as Array).append(code))
	return {"srv": srv, "host": host, "guest": guest, "lid": lid, "box": box, "delay": delay}


## Maçı başlatır, iki LockstepEngine kurar, başlangıç paketlerini yollar.
func _start_online(ctx: Dictionary) -> Array:
	var host: NetClient = ctx["host"]
	var guest: NetClient = ctx["guest"]
	var box: Dictionary = ctx["box"]
	var got := {"n": 0}
	var starts: Array = []
	host.match_started.connect(func(s: Dictionary) -> void: starts.append(s.duplicate(true)); got["n"] += 1)
	host.send_start()
	var start_msg: Dictionary = starts[starts.size() - 1]
	start_msg["input_delay"] = int(ctx["delay"])
	var engines: Array = []
	var clients := [host, guest]
	for i in 2:
		var eng := LockstepEngine.new()
		eng.setup_from_start(start_msg, i)
		eng.start_round()
		engines.append(eng)
		var c: NetClient = clients[i]
		c.frame_received.connect(eng.push_frame)
		for pkt: Dictionary in eng.initial_input_packets():
			c.send_input(int(pkt["f"]), pkt["c"], str(pkt["h"]))
	box["start"] = start_msg
	return engines


## 60 Hz sim: her tick'te yerel komutlar kaydedilir ve gönderilir, her 3 tick'te sunucu kare yayınlar.
## stop: Callable(engines)->bool. Dönüş: {"ticks", "checkpoints", "first_packet_frame"}
func _drive(ctx: Dictionary, engines: Array, max_ticks: int, stop: Callable) -> Dictionary:
	var srv: FakeServer = ctx["srv"]
	var clients := [ctx["host"], ctx["guest"]]
	var rng := RandomNumberGenerator.new()
	rng.seed = 5959
	var dirs := [[0, 0], [1, 0], [-1, 0], [0, 1], [0, -1]]
	var checkpoints := 0
	var first_frame := -1
	var last_cmp := -1
	var t := 0
	while t < max_ticks:
		for i in 2:
			var cmd := PlayerCommand.new()
			var d: Array = dirs[rng.randi_range(0, 4)]
			cmd.move = Vector2i(d[0], d[1])
			cmd.place_bomb = rng.randf() < 0.04
			var pkt: Dictionary = (engines[i] as LockstepEngine).record_local_tick(cmd)
			if not pkt.is_empty():
				if first_frame < 0:
					first_frame = int(pkt["f"])
				(clients[i] as NetClient).send_input(int(pkt["f"]), pkt["c"], str(pkt["h"]))
		if t % 3 == 2:
			srv.tick_frame(str(ctx["lid"]))
		for i in 2:
			(engines[i] as LockstepEngine).step_tick()
			var hp: Dictionary = (engines[i] as LockstepEngine).take_hash_packet()
			if not hp.is_empty():
				(clients[i] as NetClient).send_input(int(hp["f"]), hp["c"], str(hp["h"]))
		var a: LockstepEngine = engines[0]
		var b: LockstepEngine = engines[1]
		if a.last_hash_frame() > last_cmp and a.last_hash_frame() == b.last_hash_frame():
			last_cmp = a.last_hash_frame()
			checkpoints += 1
			assert_eq(a.last_hash(), b.last_hash(), "60 karede bir özet eşit (kare %d)" % last_cmp)
		t += 1
		if stop.call(engines):
			break
	return {"ticks": t, "checkpoints": checkpoints, "first_packet_frame": first_frame}


func test_online_full_match_two_clients_hashes_equal_then_new_room_match() -> void:
	var ctx := _online_pair(2)
	var engines := _start_online(ctx)
	var rounds := {"n": 0}
	(engines[0] as LockstepEngine).state.round_ended.connect(func(_w: int) -> void: rounds["n"] += 1)
	var res := _drive(ctx, engines, 90000, func(e: Array) -> bool:
		return (e[0] as LockstepEngine).state.phase() == GameState.Phase.MATCH_OVER)
	var a: LockstepEngine = engines[0]
	var b: LockstepEngine = engines[1]
	assert_eq(a.state.phase(), GameState.Phase.MATCH_OVER, "maç sınır içinde bitti (%d tick)" % res["ticks"])
	assert_eq(b.state.phase(), GameState.Phase.MATCH_OVER, "ikinci istemci de aynı anda")
	assert_gte(int(rounds["n"]), 3, "en az 3 tur oynandı")
	assert_eq(a.state.match_winner(), b.state.match_winner(), "iki istemcide aynı şampiyon")
	assert_gt(int(res["checkpoints"]), 5, "çok sayıda özet kontrol noktası")
	assert_false((ctx["box"]["errors"] as Array).has("desync"), "sunucu desync bildirmedi")
	assert_eq(LockstepEngine.compute_state_hash(a.state), LockstepEngine.compute_state_hash(b.state))

	# Maç sonu → yeniden oda: lobi 'waiting'e döner, yeniden başlatma yeni tohumla çalışır
	var srv: FakeServer = ctx["srv"]
	var lid := str(ctx["lid"])
	var old_seed := int((ctx["box"]["start"] as Dictionary)["seed"])
	srv.finish_match_to_lobby(lid)
	assert_eq(str(srv.lobbies[lid]["state"]), "waiting")
	var starts: Array = []
	(ctx["host"] as NetClient).match_started.connect(func(s: Dictionary) -> void: starts.append(s))
	(ctx["host"] as NetClient).send_start()
	assert_eq(starts.size(), 1, "oda yeniden başlatıldı")
	assert_ne(int((starts[0] as Dictionary)["seed"]), old_seed, "yeni maç yeni tohum")
	assert_eq(str(srv.lobbies[lid]["state"]), "playing")


func test_adaptive_input_delay_4_and_5_stays_in_sync() -> void:
	for delay in [4, 5]:
		var ctx := _online_pair(delay)
		var engines := _start_online(ctx)
		var res := _drive(ctx, engines, 1500, func(_e: Array) -> bool: return false)
		var a: LockstepEngine = engines[0]
		var b: LockstepEngine = engines[1]
		assert_eq(int(res["first_packet_frame"]), delay, "ilk gerçek paket kare = input_delay (%d)" % delay)
		assert_lte(a.stall_ticks, 2, "gecikme %d: başlangıç dışında takılma yok" % delay)
		assert_lte(b.stall_ticks, 2)
		assert_gt(int(res["checkpoints"]), 5)
		assert_eq(LockstepEngine.compute_state_hash(a.state), LockstepEngine.compute_state_hash(b.state))
		assert_eq(a.current_frame, b.current_frame)
		assert_false((ctx["box"]["errors"] as Array).has("desync"), "gecikme %d: desync yok" % delay)
		for n in _nodes:
			if is_instance_valid(n):
				n.free()
		_nodes.clear()
		OnlineSession.clear_all()


# ---------------------------------------------------------------- MatchOverlay sonuç ekranı

func test_match_overlay_result_screen_winner_stats_and_buttons() -> void:
	MatchSetup.preset_vs_bots()
	var scene := load("res://scenes/match.tscn") as PackedScene
	var v := _add(scene.instantiate()) as ArenaView
	await wait_physics_frames(2)
	# istatistikleri sinyallerle besle
	for i in 3:
		v.state.crate_destroyed.emit(Vector2i(2 + i, 2))
	v.state.player_eliminated.emit(1, Vector2i(3, 3), 0)
	v.state.powerup_collected.emit(Vector2i(2, 2), "range", 0)
	v.state.powerup_collected.emit(Vector2i(2, 3), "batch", 0)
	v.state.match_ended.emit(2)
	await wait_physics_frames(2)
	assert_eq(v.overlay.panel_kind(), "match")
	var labels: Array = []
	for l: Label in v.overlay.find_children("*", "Label", true, false):
		labels.append(l.text)
	var champ := ""
	for t: String in labels:
		if t.begins_with("Şampiyon:"):
			champ = t
	assert_ne(champ, "", "şampiyon başlığı var")
	assert_true(champ.contains(v.overlay.COLOR_NAMES[2]), "kazanan oyuncu 3'ün rengi: %s" % champ)
	for expected in ["Kırılan Kutu", "Eleme", "Toplanan Perk"]:
		assert_has(labels, expected)
	assert_has(labels, "3", "kırılan kutu sayısı")
	assert_has(labels, "1", "eleme sayısı")
	assert_has(labels, "2", "toplanan perk sayısı")
	var texts: Array = []
	for b: Button in v.overlay.find_children("*", "Button", true, false):
		texts.append(b.text)
	assert_eq(texts.size(), 2)
	assert_has(texts, "Tekrar oyna")
	assert_has(texts, "Ana menü")


# ---------------------------------------------------------------- Ayarlar kalıcılığı

func test_settings_save_load_roundtrip() -> void:
	var old := {
		"fx": Settings.reduced_fx, "m": Settings.master_volume, "s": Settings.sfx_volume, "mu": Settings.music_volume,
		"rs": Settings.render_scale, "ts": Settings.touch_size, "to": Settings.touch_opacity, "tl": Settings.touch_left_handed,
	}
	Settings.reduced_fx = true
	Settings.master_volume = 0.4
	Settings.sfx_volume = 0.3
	Settings.music_volume = 0.2
	Settings.render_scale = 0.75
	Settings.touch_size = 2
	Settings.touch_opacity = 0.5
	Settings.touch_left_handed = true
	Settings.save_settings()
	# bozup yeniden yükle
	Settings.reduced_fx = false
	Settings.master_volume = 1.0
	Settings.sfx_volume = 1.0
	Settings.music_volume = 1.0
	Settings.render_scale = 1.0
	Settings.touch_size = 0
	Settings.touch_opacity = 1.0
	Settings.touch_left_handed = false
	Settings.load_settings()
	assert_true(Settings.reduced_fx)
	assert_almost_eq(Settings.master_volume, 0.4, 0.001)
	assert_almost_eq(Settings.sfx_volume, 0.3, 0.001)
	assert_almost_eq(Settings.music_volume, 0.2, 0.001)
	assert_almost_eq(Settings.render_scale, 0.75, 0.001)
	assert_eq(Settings.touch_size, 2)
	assert_almost_eq(Settings.touch_opacity, 0.5, 0.001)
	assert_true(Settings.touch_left_handed)
	# geçersiz değerler kenetlenir
	Settings.touch_size = 9
	Settings.touch_opacity = 7.0
	Settings.save_settings()
	Settings.load_settings()
	assert_eq(Settings.touch_size, 2, "boyut 0..2'ye kenetlenir")
	assert_lte(Settings.touch_opacity, 1.0)
	# eski kullanıcı ayarları geri
	Settings.reduced_fx = old["fx"]
	Settings.master_volume = old["m"]
	Settings.sfx_volume = old["s"]
	Settings.music_volume = old["mu"]
	Settings.render_scale = old["rs"]
	Settings.touch_size = old["ts"]
	Settings.touch_opacity = old["to"]
	Settings.touch_left_handed = old["tl"]
	Settings.save_settings()


# ---------------------------------------------------------------- Perk düşme oranı (3 tohum)

func test_perk_drop_rate_and_action_weight_across_seeds() -> void:
	for seed_val in [7, 1234, 98765]:
		var cfg := MatchConfig.new()
		cfg.player_count = 2
		cfg.seed = seed_val
		var gs := GameState.new(cfg)
		gs.start_round()
		gs.skip_countdown()
		var n := 3000
		var spawned := 0
		var counts := {}
		var cell := Vector2i(3, 3)
		for i in n:
			gs._powerups.clear()
			gs._maybe_drop_powerup(cell)
			if gs._powerups.has(cell):
				spawned += 1
				var k: String = gs._powerups[cell]
				counts[k] = int(counts.get(k, 0)) + 1
		assert_between(float(spawned) / n, 0.41, 0.49, "tohum %d: düşme oranı ~%%45" % seed_val)
		var action := int(counts.get("range", 0)) + int(counts.get("batch", 0)) + int(counts.get("push", 0)) + int(counts.get("deploy", 0))
		assert_gt(float(action) / spawned, 0.65, "tohum %d: aksiyon perkleri ≥ %%65" % seed_val)
		assert_gt(int(counts.get("deploy", 0)), int(counts.get("hotfix", 0)), "tohum %d" % seed_val)
