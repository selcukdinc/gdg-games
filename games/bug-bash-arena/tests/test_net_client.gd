extends GutTest
## T-54: Çevrimiçi protokol, lockstep kare tamponu, determinizm (4 oyuncu, 2 bot, 2000 tick),
## FakeServer ile lobi akışı ve 2 gamepad atama testleri.

var _nodes: Array = []


func after_each() -> void:
	InputRouter.set_mock_gamepads(null)
	InputRouter.reset_default_assignments()
	OnlineSession.clear_all()
	for n in _nodes:
		if is_instance_valid(n):
			n.free()
	_nodes.clear()


func _add(n: Node) -> Node:
	add_child(n)
	_nodes.append(n)
	return n


# ---- 1. Protokol kodlama / çözme

func test_protocol_command_encode_decode_roundtrip() -> void:
	var cmd := PlayerCommand.new()
	cmd.move = Vector2i(1, 0)
	cmd.place_bomb = true
	cmd.action = false
	var enc := NetProtocol.encode_command(cmd)
	assert_eq(enc, [1, 0, 1, 0])
	var dec := NetProtocol.decode_command(enc)
	assert_eq(dec.move, Vector2i(1, 0))
	assert_true(dec.place_bomb)
	assert_false(dec.action)

	# Çapraz giriş tek eksene indirgenir
	var diag := PlayerCommand.new()
	diag.move = Vector2i(1, -1)
	var enc_diag := NetProtocol.encode_command(diag)
	assert_eq(enc_diag[1], 0, "çapraz giriş tek eksene iner")

	# null giriş boş komut olur
	var empty := NetProtocol.decode_command(null)
	assert_eq(empty.move, Vector2i.ZERO)
	assert_false(empty.place_bomb)
	assert_false(empty.action)


func test_protocol_messages_and_helpers() -> void:
	var m_in := NetProtocol.decode_msg(NetProtocol.msg_in(12, [[1, 0, 0, 0], [0, 0, 1, 0], [0, -1, 0, 1]], "deadbeef"))
	assert_eq(m_in["t"], "in")
	assert_eq(int(m_in["f"]), 12)
	assert_eq(m_in["h"], "deadbeef")
	assert_eq((m_in["c"] as Array).size(), 3)

	var m_pong := NetProtocol.decode_msg(NetProtocol.msg_pong(7))
	assert_eq(m_pong["t"], "pong")
	assert_eq(int(m_pong["n"]), 7)

	var m_kick := NetProtocol.decode_msg(NetProtocol.msg_kick(2))
	assert_eq(m_kick["t"], "kick")
	assert_eq(int(m_kick["slot"]), 2)

	assert_eq(NetProtocol.decode_msg("not json"), {})
	assert_eq(NetProtocol.decode_msg("{}"), {})

	# URL sorgu ve arena dönüşümü
	var q := NetProtocol.parse_query_string("?join=lob_0001&invite=abc123")
	assert_eq(q["join"], "lob_0001")
	assert_eq(q["invite"], "abc123")
	assert_eq(NetProtocol.net_arena_to_local("hackathon"), "arn_hackathon")
	assert_eq(NetProtocol.net_arena_to_local("campus"), "arn_lab")
	assert_eq(NetProtocol.local_arena_to_net("arn_lab"), "campus")

	# Ad temizleme ve ping renkleri
	assert_eq(NetProtocol.sanitize_name("  GDG\nTest\t "), "GDGTest")
	assert_true(NetProtocol.is_valid_name("Selcuk"))
	assert_false(NetProtocol.is_valid_name("A"))
	assert_eq(NetProtocol.ping_color(45), Color("#34A853"))
	assert_eq(NetProtocol.ping_color(120), Color("#FBBC04"))
	assert_eq(NetProtocol.ping_color(220), Color("#EA4335"))


# ---- 2. Kare tamponu ve geç gelen kare

func test_lockstep_buffer_stall_and_late_frame_drop() -> void:
	var eng := LockstepEngine.new()
	var start_msg := {
		"seed": 4242,
		"arena": "hackathon",
		"slots": [
			{"slot": 0, "kind": "human", "name": "P1"},
			{"slot": 1, "kind": "bot", "name": "Bot 2", "level": 1},
		],
		"tick_rate": 60,
		"ticks_per_frame": 3,
		"input_delay": 2,
		"start_frame": 0,
	}
	eng.setup_from_start(start_msg, 0)
	eng.start_round()

	# Kare 0 gelmeden simülasyon ilerlemez (bekler)
	assert_true(eng.is_stalled())
	assert_eq(eng.step_tick(), 0)
	assert_eq(eng.stall_ticks, 1)

	# Sırasız gelen kare 1 tamponda tutulur, kare 0 olmadan koşulmaz
	assert_true(eng.push_frame(1, [null, null]))
	assert_eq(eng.buffered_frame_count(), 1)
	assert_eq(eng.step_tick(), 0)

	# Kare 0 gelince 3 tick koşulur ve current_frame 1 olur
	assert_true(eng.push_frame(0, [[[1, 0, 0, 0], [1, 0, 0, 0], [1, 0, 0, 0]], null]))
	assert_eq(eng.step_tick(), 1)
	assert_eq(eng.step_tick(), 1)
	assert_eq(eng.step_tick(), 1)
	assert_eq(eng.current_frame, 1)

	# Geç gelen kare 0 tekrar gelirse atılır
	assert_false(eng.push_frame(0, [null, null]))
	assert_eq(eng.dropped_late_frames, 1)

	# Yerel giriş 3 tick biriktirip start_frame + input_delay = 2 için paket üretir
	assert_eq(eng.record_local_tick(PlayerCommand.new()), {})
	assert_eq(eng.record_local_tick(PlayerCommand.new()), {})
	var pkt := eng.record_local_tick(PlayerCommand.new())
	assert_eq(int(pkt["f"]), 2)
	assert_eq((pkt["c"] as Array).size(), 3)


# ---- 3. Determinizm: 2 ayrı GameState + aynı fr dizisi (4 oyuncu, 2 bot, 2000 tick)

func test_lockstep_determinism_four_players_two_bots_2000_ticks() -> void:
	var start_msg := {
		"seed": 987654,
		"arena": "campus",
		"slots": [
			{"slot": 0, "kind": "human", "name": "Alice"},
			{"slot": 1, "kind": "human", "name": "Bob"},
			{"slot": 2, "kind": "bot", "name": "Bot 3", "level": 1},
			{"slot": 3, "kind": "bot", "name": "Bot 4", "level": 2},
		],
		"tick_rate": 60,
		"ticks_per_frame": 3,
		"input_delay": 2,
		"start_frame": 0,
	}
	var eng_a := LockstepEngine.new()
	var eng_b := LockstepEngine.new()
	eng_a.setup_from_start(start_msg, 0)
	eng_b.setup_from_start(start_msg, 1)
	eng_a.start_round()
	eng_b.start_round()

	var input_rng := RandomNumberGenerator.new()
	input_rng.seed = 20261203
	var dirs := [[0, 0], [1, 0], [-1, 0], [0, 1], [0, -1]]
	var total_frames := 667   # 667 * 3 = 2001 tick (>= 2000 tick)

	for f in total_frames:
		var c0: Array = []
		var c1: Array = []
		for _t in 3:
			var d0: Array = dirs[input_rng.randi_range(0, dirs.size() - 1)]
			var d1: Array = dirs[input_rng.randi_range(0, dirs.size() - 1)]
			c0.append([d0[0], d0[1], 1 if input_rng.randf() < 0.05 else 0, 1 if input_rng.randf() < 0.02 else 0])
			c1.append([d1[0], d1[1], 1 if input_rng.randf() < 0.05 else 0, 1 if input_rng.randf() < 0.02 else 0])
		var fr_slots := [c0, c1, null, null]
		assert_true(eng_a.apply_frame_sync(f, fr_slots))
		assert_true(eng_b.apply_frame_sync(f, fr_slots))
		if (f + 1) % NetProtocol.HASH_INTERVAL_FRAMES == 0:
			assert_eq(eng_a.last_hash(), eng_b.last_hash(), "60 kare kontrol noktasında özet eşit (f=%d)" % f)

	assert_gte(eng_a.total_ticks_run, 2000)
	assert_eq(eng_a.total_ticks_run, eng_b.total_ticks_run)
	var final_a := LockstepEngine.compute_state_hash(eng_a.state)
	var final_b := LockstepEngine.compute_state_hash(eng_b.state)
	assert_eq(final_a, final_b, "2000+ tick sonunda iki ayrı GameState aynı özete ulaşmalı")


# ---- 4. FakeServer ile lobi akışı (oluştur, parola reddi, katıl, başlat, emoji, desync)

func test_fake_server_lobby_flow_create_reject_join_start() -> void:
	var srv := FakeServer.new()
	var host := _add(NetClient.new()) as NetClient
	host.fake_server = srv
	host.client_id = "host-uuid-1111"
	host.set_player_name("EvSahibi")

	var guest := _add(NetClient.new()) as NetClient
	guest.fake_server = srv
	guest.client_id = "guest-uuid-2222"
	guest.set_player_name("Misafir")

	var box := {
		"created": {},
		"listed": [],
		"host_welcome": false,
		"guest_err_code": "",
		"guest_welcome": false,
		"got_emoji": {},
		"host_start": {},
		"guest_start": {},
		"frames_got": [],
	}
	host.lobby_created.connect(func(info: Dictionary) -> void: box["created"] = info)
	host.create_lobby({
		"name": "GDG Gecesi",
		"visibility": "private",
		"password": "sifre",
		"listed": true,
		"max_players": 4,
		"arena": "hackathon",
		"fill_bots": true,
	})
	var created: Dictionary = box["created"]
	assert_true(created.has("id"))
	var lid := str(created["id"])

	# Listede görünmeli ve kilitli olmalı
	host.lobbies_listed.connect(func(l: Array) -> void: box["listed"] = l)
	host.fetch_lobbies()
	var listed: Array = box["listed"]
	assert_eq(listed.size(), 1)
	assert_true(bool(listed[0]["has_password"]))

	# Ev sahibi host_key ile girer
	host.welcome_received.connect(func(_y: Dictionary, _l: Dictionary) -> void: box["host_welcome"] = true)
	host.connect_lobby(lid, "", "", str(created["host_key"]))
	assert_true(bool(box["host_welcome"]))
	assert_true(host.is_host)
	assert_eq(host.my_slot, 0)

	# Misafir yanlış parolayla reddedilir
	guest.server_error.connect(func(code: String, _m: String) -> void: box["guest_err_code"] = code)
	guest.connect_lobby(lid, "yanlis")
	assert_eq(str(box["guest_err_code"]), "bad_password")
	assert_false(guest.is_ws_open())

	# Misafir doğru parolayla katılır
	guest.welcome_received.connect(func(_y: Dictionary, _l: Dictionary) -> void: box["guest_welcome"] = true)
	guest.connect_lobby(lid, "sifre")
	assert_true(bool(box["guest_welcome"]))
	assert_false(guest.is_host)
	assert_eq(guest.my_slot, 1)

	# Emoji yayını
	guest.emoji_received.connect(func(sl: int, k: String) -> void: box["got_emoji"] = {"slot": sl, "k": k})
	host.send_emoji("gg")
	assert_eq(box["got_emoji"], {"slot": 0, "k": "gg"})

	# Ev sahibi başlatır -> iki taraf da start alır
	host.match_started.connect(func(s: Dictionary) -> void: box["host_start"] = s)
	guest.match_started.connect(func(s: Dictionary) -> void: box["guest_start"] = s)
	host.send_start()
	var host_start: Dictionary = box["host_start"]
	var guest_start: Dictionary = box["guest_start"]
	assert_false(host_start.is_empty())
	assert_eq(int(host_start["seed"]), int(guest_start["seed"]))
	assert_eq((host_start["slots"] as Array).size(), 4, "2 insan + 2 bot")

	# Kare kesinleştirme ve desync tespiti
	host.frame_received.connect(func(f: int, _c: Array) -> void: (box["frames_got"] as Array).append(f))
	host.send_input(0, [[1, 0, 0, 0], [0, 0, 0, 0], [0, 0, 0, 0]], "aaaa1111")
	guest.send_input(0, [[0, 1, 0, 0], [0, 0, 0, 0], [0, 0, 0, 0]], "bbbb2222")
	assert_eq(str(box["guest_err_code"]), "desync", "farklı özet desync hatası üretmeli")

	# Temiz başlatma sonrası kare yayını
	host.send_start()
	srv.tick_frame(lid)
	assert_eq(box["frames_got"], [0])


# ---- 5. 2 gamepad atama (P1 ve P2) ve hotplug

func test_two_gamepads_assigned_to_p1_and_p2_and_hotplug() -> void:
	InputRouter.set_mock_gamepads([0, 1])
	MatchSetup.preset_local()
	var active := MatchSetup.active()
	assert_eq(active.size(), 2)
	assert_eq(active[0]["kind"], MatchSetup.Kind.PAD)
	assert_eq(active[1]["kind"], MatchSetup.Kind.PAD)
	assert_eq(int(active[0]["device"]), 0)
	assert_eq(int(active[1]["device"]), 1)

	var map := MatchSetup.bind_inputs()
	assert_eq(map, {0: 0, 1: 1}, "iki gamepad doğrudan P1 (slot 0) ve P2 (slot 1)'e atanır")
	assert_eq(InputRouter.pad_for_slot[0], 0)
	assert_eq(InputRouter.pad_for_slot[1], 1)

	# InputMap olayları slot 0 ve 1'e doğru cihazla bağlandı mı
	for slot in [0, 1]:
		var found := false
		for ev in InputMap.action_get_events(InputRouter.action_name(slot, "bomb")):
			if ev is InputEventJoypadButton and ev.device == slot:
				found = true
		assert_true(found, "slot %d gamepad A düğmesi bağlı" % slot)

	# Cihaz atama API'si + hotplug (2. gamepad çıkarılınca güncelle)
	var counter := {"n": 0}
	var cb := func() -> void: counter["n"] = int(counter["n"]) + 1
	InputRouter.devices_changed.connect(cb)
	InputRouter.assign_slot(0, InputRouter.DeviceKind.GAMEPAD1)
	InputRouter.assign_slot(1, InputRouter.DeviceKind.GAMEPAD2)
	assert_eq(InputRouter.pad_for_slot[0], 0)
	assert_eq(InputRouter.pad_for_slot[1], 1)

	InputRouter.set_mock_gamepads([0])
	assert_eq(InputRouter.pad_for_slot[0], 0)
	assert_eq(InputRouter.pad_for_slot[1], -1, "çıkarılan gamepad 2 temizlenir")
	assert_gt(int(counter["n"]), 0)

	InputRouter.set_mock_gamepads([0, 3])
	assert_eq(InputRouter.pad_for_slot[1], 3, "yeniden takılan 2. gamepad otomatik bağlanır")
	InputRouter.devices_changed.disconnect(cb)


# ---- 6. T-54b: Oda düzeni (1280×720 ve 390×844) + mobil emoji konumu

func _make_four_player_lobby() -> Dictionary:
	return {
		"id": "lob_layout",
		"name": "GDG Hackathon Odası",
		"visibility": "public",
		"listed": true,
		"has_password": false,
		"max_players": 4,
		"arena": "hackathon",
		"fill_bots": true,
		"state": "waiting",
		"invite_url": "https://games.selcukdinc.dev/games/bug-bash-arena/?join=lob_layout&invite=abc123",
		"players": [
			{"slot": 0, "name": "Selcuk", "ping_ms": 42, "ready": true, "host": true, "connected": true},
			{"slot": 1, "name": "Talha", "ping_ms": 118, "ready": false, "host": false, "connected": true},
			{"slot": 2, "name": "Ada", "ping_ms": 185, "ready": true, "host": false, "connected": true},
			{"slot": 3, "name": "Kerem", "ping_ms": 64, "ready": false, "host": false, "connected": true},
		],
	}


func test_online_room_layout_fits_desktop_and_mobile() -> void:
	var cli := _add(NetClient.new()) as NetClient
	cli.my_slot = 0
	cli.is_host = true
	var lobby := _make_four_player_lobby()

	for vp_size: Vector2i in [Vector2i(1280, 720), Vector2i(390, 844)]:
		var svp := _add(SubViewport.new()) as SubViewport
		svp.size = vp_size
		svp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		var room := OnlineRoom.new()
		svp.add_child(room)
		room.setup(cli, lobby)
		await wait_process_frames(3)

		var panel: PanelContainer = room._panel
		var panel_rect := Rect2(panel.global_position, panel.size)
		if vp_size.x >= 1200:
			assert_lte(panel_rect.size.x, 760.0, "masaüstü panel genişliği ≤ 760")
		var center_x := panel_rect.position.x + panel_rect.size.x * 0.5
		assert_almost_eq(center_x, float(vp_size.x) * 0.5, 16.0, "panel yatay ortalı (%s)" % str(vp_size))

		var vp_rect := Rect2(Vector2.ZERO, Vector2(vp_size))
		var buttons := room.find_children("*", "Button", true, false)
		assert_gt(buttons.size(), 8, "oda düğmeleri mevcut")
		for b_node in buttons:
			var b := b_node as Button
			if not b.is_visible_in_tree():
				continue
			var r := Rect2(b.global_position, b.size)
			assert_true(vp_rect.encloses(r), "düğme '%s' viewport (%s) içinde: %s" % [b.text, str(vp_size), str(r)])
			if b.text == "At":
				assert_lte(r.size.y, 44.0, "At düğmesi dikey uzamamalı")

		for l_node in room.find_children("*", "Label", true, false):
			var l := l_node as Label
			if l.text == "Bekliyor" or l.text == "Hazır":
				assert_eq(l.autowrap_mode, TextServer.AUTOWRAP_OFF, "durum etiketi kırılmamalı")
				assert_lte(l.size.y, 38.0, "durum etiketi tek satır olmalı")

		svp.free()
		_nodes.erase(svp)


func test_online_hud_emoji_button_does_not_overlap_touch_pause() -> void:
	var srv := FakeServer.new()
	var cli := _add(NetClient.new()) as NetClient
	cli.fake_server = srv
	cli.client_id = "hud-test-uuid"
	cli.set_player_name("Tester")
	var cfg := MatchConfig.new()
	cfg.player_count = 2
	var gs := GameState.new(cfg)
	gs.start_round()
	var hud := _add(OnlineHud.new()) as OnlineHud
	hud.setup(null, gs, cli, {"slots": [{"slot": 0, "name": "P1"}, {"slot": 1, "name": "P2"}]})
	await wait_process_frames(2)

	var vp := hud.get_viewport().get_visible_rect().size
	var pause_rect := Rect2(vp.x - TouchControls.BASE_PAUSE - 16.0, 150.0, TouchControls.BASE_PAUSE, TouchControls.BASE_PAUSE)
	var emoji_rect := hud.emoji_button_rect()
	assert_false(emoji_rect.intersects(pause_rect), "emoji düğmesi TouchControls duraklat düğmesiyle çakışmamalı")
	assert_lt(emoji_rect.position.y, 60.0, "v1.2.1: emoji düğmesi üstte, süre hapının yanında")
	assert_gt(emoji_rect.position.x, vp.x * 0.5, "süre hapının sağında")


# ---- 7. T-54b: FakeServer ile 3 kez yeniden bağlanma

func test_net_client_reconnects_then_fails_after_three_attempts() -> void:
	var srv := FakeServer.new()
	var cli := _add(NetClient.new()) as NetClient
	cli.fake_server = srv
	cli.client_id = "reconn-uuid-9999"
	cli.set_player_name("Reconnecter")
	cli.reconnect_delays = [0.02, 0.03, 0.04]

	var info := srv.create_lobby({"name": "Reconn Oda", "visibility": "public", "listed": true, "max_players": 4, "arena": "hackathon", "fill_bots": true})
	var lid := str(info["id"])

	var events := {"reconnecting": [], "connected": 0, "disconnected": 0}
	cli.ws_reconnecting.connect(func(a: int, m: int) -> void: (events["reconnecting"] as Array).append([a, m]))
	cli.ws_connected.connect(func() -> void: events["connected"] = int(events["connected"]) + 1)
	cli.ws_disconnected.connect(func(_c: int, _r: String) -> void: events["disconnected"] = int(events["disconnected"]) + 1)

	cli.connect_lobby(lid, "", "", str(info["host_key"]))
	assert_true(cli.is_ws_open())
	assert_eq(int(events["connected"]), 1)

	# 1) Geçici kopma: 1. deneme başarısız, sonra sunucu açılır ve 2. denemede aynı client_id ile bağlanır
	srv.accept_connections = false
	cli.simulate_connection_drop(1006, "Geçici kopma")
	assert_eq((events["reconnecting"] as Array).size(), 1)
	assert_eq(int(events["disconnected"]), 0)
	await wait_seconds(0.03)
	assert_eq((events["reconnecting"] as Array).size(), 2)
	srv.accept_connections = true
	await wait_seconds(0.05)
	assert_true(cli.is_ws_open(), "2. denemede yeniden bağlanmalı")
	assert_eq(cli.client_id, "reconn-uuid-9999")
	assert_eq(int(events["disconnected"]), 0)

	# 2) Kalıcı kopma: 3 denemenin hepsi başarısız -> ws_disconnected yayılır
	(events["reconnecting"] as Array).clear()
	srv.accept_connections = false
	cli.simulate_connection_drop(1006, "Sunucu kapalı")
	await wait_seconds(0.15)
	assert_eq((events["reconnecting"] as Array).size(), 3, "tam 3 kez yeniden bağlanma denenmeli")
	assert_eq(int(events["disconnected"]), 1, "3 deneme başarısızsa ws_disconnected yayılmalı")
	assert_false(cli.is_ws_open())


func test_lockstep_catchup_matches_continuous_client() -> void:
	var start_msg := {
		"seed": 555777,
		"arena": "hackathon",
		"slots": [
			{"slot": 0, "kind": "human", "name": "P1"},
			{"slot": 1, "kind": "bot", "name": "Bot 2", "level": 1},
		],
		"tick_rate": 60,
		"ticks_per_frame": 3,
		"input_delay": 2,
		"start_frame": 0,
	}
	var continuous := LockstepEngine.new()
	var rejoined := LockstepEngine.new()
	continuous.setup_from_start(start_msg, 0)
	rejoined.setup_from_start(start_msg, 0)
	continuous.start_round()
	rejoined.start_round()

	var catchup_frames: Array = []
	for f in 40:
		var c := [[[1, 0, 0, 0], [0, 0, 0, 0], [0, 1, 0, 0]], null] if f % 2 == 0 else [null, null]
		continuous.apply_frame_sync(f, c)
		if f < 10:
			rejoined.apply_frame_sync(f, c)
		else:
			catchup_frames.append({"f": f, "c": c})

	var applied := rejoined.apply_catchup(10, catchup_frames)
	assert_eq(applied, 30, "30 kaçırılan kare catchup ile uygulanmalı")
	assert_eq(rejoined.current_frame, continuous.current_frame)
	assert_eq(LockstepEngine.compute_state_hash(rejoined.state), LockstepEngine.compute_state_hash(continuous.state),
		"catchup sonrası durum özeti kesintisiz istemciyle birebir aynı olmalı")


# ---- 8. T-54c: Misafir slot 2 girdi (klavye + dokunmatik + gamepad), odak/ui_cancel, davet akışı

func test_online_guest_slot_2_sends_touch_and_keyboard_input_in_message() -> void:
	InputRouter.set_mock_gamepads([5])
	var srv := FakeServer.new()
	var info := srv.create_lobby({"name": "Girdi Testi", "visibility": "public", "listed": true, "max_players": 4, "arena": "hackathon", "fill_bots": true})
	var lid := str(info["id"])

	var host := _add(NetClient.new()) as NetClient
	host.fake_server = srv
	host.client_id = "host-in-0"
	host.set_player_name("Host")
	host.connect_lobby(lid, "", "", str(info["host_key"]))

	var p1 := _add(NetClient.new()) as NetClient
	p1.fake_server = srv
	p1.client_id = "guest-in-1"
	p1.set_player_name("Misafir1")
	p1.connect_lobby(lid)

	var guest := _add(NetClient.new()) as NetClient
	guest.fake_server = srv
	guest.client_id = "guest-in-2"
	guest.set_player_name("Misafir2")
	var start_box := {"msg": {}}
	guest.match_started.connect(func(m: Dictionary) -> void: start_box["msg"] = m)
	guest.connect_lobby(lid)
	assert_eq(guest.my_slot, 2, "üçüncü oyuncu slot 2 olmalı")

	host.send_start()
	assert_false((start_box["msg"] as Dictionary).is_empty())

	var src := CommandSource.Online.new(guest, start_box["msg"], 0)
	src.engine.start_round()
	assert_eq(src.local_player_slot, 2)
	assert_eq(src.local_input_slot, 0)
	assert_eq(InputRouter.pad_for_slot[0], 5, "çevrimiçi yerel slota bağlı gamepad 1 atanmalı")

	var touch := _add(TouchControls.new()) as TouchControls
	touch.set_slot(src.local_input_slot)
	assert_eq(touch.get_slot(), 0)

	# Slot 2 misafir için klavye yön + dokunmatik bomba girdisi üret
	InputRouter.clear_latches()
	Input.action_press(InputRouter.action_name(touch.get_slot(), "left"))
	InputRouter.touch_edge(touch.get_slot(), "bomb")
	for _i in 3:
		src.step(GameState.TICK)
	Input.action_release(InputRouter.action_name(touch.get_slot(), "left"))

	# FakeServer'da hedef kare (input_delay = 3) için slot 2'nin `in` girdisi gelmiş olmalı
	var inputs: Dictionary = srv.lobbies[lid]["inputs"]
	assert_true(inputs.has(NetProtocol.DEFAULT_INPUT_DELAY), "hedef kare için `in` mesajı gönderilmeli")
	assert_true((inputs[NetProtocol.DEFAULT_INPUT_DELAY] as Dictionary).has(2), "misafir slot 2 girdisi kaydedilmeli")
	var slot2_cmds: Array = inputs[NetProtocol.DEFAULT_INPUT_DELAY][2]
	var decoded := NetProtocol.decode_command(slot2_cmds[0])
	assert_eq(decoded.move, Vector2i(-1, 0), "sol yön `in` mesajına girmeli")
	assert_true(decoded.place_bomb, "dokunmatik bomba `in` mesajına girmeli")
	assert_false(decoded.action)
	src.cleanup()


func test_online_screens_focus_and_ui_cancel_navigation() -> void:
	var srv := FakeServer.new()
	var cli := OnlineSession.ensure_client(get_tree())
	cli.fake_server = srv
	cli.client_id = "nav-uuid-1"
	cli.set_player_name("Gezgin")

	var menu := _add((load("res://scenes/online.tscn") as PackedScene).instantiate()) as OnlineMenu
	await wait_process_frames(3)
	assert_eq(menu.current_screen(), "browser")
	assert_not_null(get_viewport().gui_get_focus_owner(), "lobi listesinde ilk odak olmalı")

	menu._create_screen()
	await wait_process_frames(3)
	assert_eq(menu.current_screen(), "create")
	assert_not_null(get_viewport().gui_get_focus_owner(), "lobi oluştur ekranında ilk odak olmalı")

	# ui_cancel -> lobi listesine dön
	var cancel_ev := InputEventAction.new()
	cancel_ev.action = "ui_cancel"
	cancel_ev.pressed = true
	menu._unhandled_input(cancel_ev)
	await wait_process_frames(2)
	assert_eq(menu.current_screen(), "browser", "ui_cancel ile geri dönülmeli")

	# Lobiye gir -> oda odaklanmalı ve ui_cancel odadan çıkarıp browser'a dönmeli
	var info := srv.create_lobby({"name": "Odak Odası", "visibility": "public", "listed": true, "max_players": 4, "arena": "hackathon", "fill_bots": true})
	cli.connect_lobby(str(info["id"]), "", "", str(info["host_key"]))
	await wait_process_frames(3)
	assert_eq(menu.current_screen(), "room")
	assert_not_null(get_viewport().gui_get_focus_owner(), "odada ilk odak olmalı")

	var room := menu.find_children("*", "OnlineRoom", true, false)[0] as OnlineRoom
	room._unhandled_input(cancel_ev)
	await wait_process_frames(2)
	assert_eq(menu.current_screen(), "browser", "odada ui_cancel lobi listesine döndürmeli")


func test_invite_link_flow_direct_password_and_errors() -> void:
	# Tam davet URL ayrıştırma
	var p_url := NetProtocol.parse_invite_input("https://games.selcukdinc.dev/games/bug-bash-arena/?join=lob_0007&invite=abc999")
	assert_eq(p_url, {"join": "lob_0007", "invite": "abc999"})
	var p_id := NetProtocol.parse_invite_input("lob_0042")
	assert_eq(p_id, {"join": "lob_0042", "invite": ""})

	var srv := FakeServer.new()
	var priv := srv.create_lobby({
		"name": "Özel Davet Odası",
		"visibility": "private",
		"password": "gizli",
		"listed": false,
		"max_players": 4,
		"arena": "hackathon",
		"fill_bots": true,
	})
	var lid := str(priv["id"])
	var inv := str(priv["invite_code"])

	var cli := OnlineSession.ensure_client(get_tree())
	cli.fake_server = srv
	cli.client_id = "inv-guest-1"
	cli.set_player_name("Davetli")

	# 1) ?join=&invite= ile doğrudan katılma ekranı -> Katıl -> oda
	var menu := OnlineMenu.new()
	menu.initial_join_params = {"join": lid, "invite": inv}
	_add(menu)
	await wait_process_frames(3)
	assert_eq(menu.current_screen(), "join_direct")
	var join_btn: Button = null
	for b in menu.find_children("*", "Button", true, false):
		if (b as Button).text == "Katıl":
			join_btn = b as Button
			break
	assert_not_null(join_btn)
	join_btn.pressed.emit()
	await wait_process_frames(2)
	assert_eq(menu.current_screen(), "room", "geçerli davet koduyla doğrudan odaya girmeli")
	cli.disconnect_ws(true)

	# 2) Parolalı lobiye davetsiz ?join= ile gelince parola ekranına geçmeli
	menu._join_direct_screen(lid, "", true)
	await wait_process_frames(2)
	for b in menu.find_children("*", "Button", true, false):
		if (b as Button).text == "Katıl":
			(b as Button).pressed.emit()
			break
	await wait_process_frames(2)
	assert_eq(menu.current_screen(), "password", "parolalı lobide parola ekranına geçmeli")

	# 3) Olmayan lobi -> anlaşılır Türkçe hata + "Lobilere dön" düğmesi
	menu._join_direct_screen("lob_yok_999", "", true)
	await wait_process_frames(2)
	var has_back := false
	for b in menu.find_children("*", "Button", true, false):
		if (b as Button).text == "Lobilere dön":
			has_back = true
		if (b as Button).text == "Katıl":
			(b as Button).pressed.emit()
	await wait_process_frames(2)
	assert_true(has_back, "Lobilere dön düğmesi görünmeli")
	assert_eq(menu._status_lbl.text, "Lobi bulunamadı.")


# ---- 9. T-54d: Sürüm el sıkışması (build_id + err version -> yenile ekranı)

func test_build_id_is_deterministic_and_includes_version() -> void:
	var b1 := NetProtocol.build_id()
	var b2 := NetProtocol.build_id()
	assert_eq(b1, b2, "build_id çağrılar arasında kararlı olmalı")
	var app_ver := str(ProjectSettings.get_setting("application/config/version", "0.0.0"))
	assert_true(b1.begins_with(app_ver + "-"), "build_id proje sürümüyle başlamalı: %s" % b1)
	assert_eq(b1.length(), app_ver.length() + 1 + 8, "sürüm + '-' + 8 hane hex FNV-1a")


func test_version_mismatch_shows_reload_screen_without_retry() -> void:
	var srv := FakeServer.new()
	var info := srv.create_lobby({
		"name": "Yeni Sürüm Odası",
		"visibility": "public",
		"listed": true,
		"max_players": 4,
		"arena": "hackathon",
		"fill_bots": true,
		"v": "9.9.9-deadbeef",
	})
	var lid := str(info["id"])

	var cli := OnlineSession.ensure_client(get_tree())
	cli.fake_server = srv
	cli.client_id = "old-client-uuid"
	cli.set_player_name("EskiIstemci")
	cli.client_version = NetProtocol.build_id()
	var retry_box := {"n": 0}
	cli.ws_reconnecting.connect(func(_a: int, _m: int) -> void: retry_box["n"] = int(retry_box["n"]) + 1)

	var menu := _add((load("res://scenes/online.tscn") as PackedScene).instantiate()) as OnlineMenu
	await wait_process_frames(3)
	cli.connect_lobby(lid)
	await wait_process_frames(2)

	assert_eq(menu.current_screen(), "version", "sürüm uyuşmazlığında yenile ekranı açılmalı")
	assert_eq(int(retry_box["n"]), 0, "sürüm uyuşmazlığında yeniden bağlanma denenmemeli")
	var has_reload := false
	var has_msg := false
	for b in menu.find_children("*", "Button", true, false):
		if (b as Button).text == "Yenile":
			has_reload = true
	for l in menu.find_children("*", "Label", true, false):
		if (l as Label).text.find("sayfayı yenile") >= 0:
			has_msg = true
	assert_true(has_reload, "Yenile düğmesi görünmeli")
	assert_true(has_msg, "sürüm uyarısı metni görünmeli")


func test_lockstep_catchup_applies_left_events_at_exact_from_f() -> void:
	var start_msg := {
		"seed": 314159,
		"arena": "hackathon",
		"slots": [
			{"slot": 0, "kind": "human", "name": "P1"},
			{"slot": 1, "kind": "human", "name": "P2"},
			{"slot": 2, "kind": "bot", "name": "Bot 3", "level": 1},
		],
		"tick_rate": 60,
		"ticks_per_frame": 3,
		"input_delay": 2,
		"start_frame": 0,
	}
	var continuous := LockstepEngine.new()
	var rejoined := LockstepEngine.new()
	continuous.setup_from_start(start_msg, 0)
	rejoined.setup_from_start(start_msg, 0)
	continuous.start_round()
	rejoined.start_round()

	var catchup_frames: Array = []
	for f in 50:
		if f == 15:
			continuous.schedule_player_left(1, 15)
		var c := [[[1, 0, 0, 0], [0, 0, 0, 0], [0, 1, 0, 0]], null, null] if f % 3 == 0 else [null, null, null]
		continuous.apply_frame_sync(f, c)
		if f < 10:
			rejoined.apply_frame_sync(f, c)
		else:
			catchup_frames.append({"f": f, "c": c})

	var events := [{"t": "left", "slot": 1, "from_f": 15}]
	var applied := rejoined.apply_catchup(10, catchup_frames, events)
	assert_eq(applied, 40)
	assert_true(rejoined.bots.has(1), "slot 1 from_f=15 karesinde bota devredilmiş olmalı")
	assert_eq(LockstepEngine.compute_state_hash(rejoined.state), LockstepEngine.compute_state_hash(continuous.state),
		"left olaylı catchup sonrası durum özeti kesintisiz istemciyle birebir eşit olmalı")
