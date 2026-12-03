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
