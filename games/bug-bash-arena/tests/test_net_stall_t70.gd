extends GutTest
## T-70 (Faz 0): çevrimiçi maçta geri sayımın "3"te donması.
## Kök neden: sunucu `start` ile birlikte `fr` yayınlamaya başlar; istemci maç sahnesini yüklerken dinleyici yoktur,
## kare 0.. kaybolur ve LockstepEngine kare 0'ı sonsuza dek bekler. Ek: yerel girdi hedefi sunucunun gerisinde kalır
## (tüm girdiler geç sayılıp atılır) ve senkron özeti yanlış kareyle etiketlenip sahte desync üretebilir.

var _nodes: Array = []


func after_each() -> void:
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


func _pair() -> Dictionary:
	var srv := FakeServer.new()
	var host := _add(NetClient.new()) as NetClient
	host.fake_server = srv
	host.client_id = "t70-host"
	host.set_player_name("EvSahibi")
	var guest := _add(NetClient.new()) as NetClient
	guest.fake_server = srv
	guest.client_id = "t70-guest"
	guest.set_player_name("Misafir")
	var box := {"created": {}, "starts": [], "errors": []}
	host.lobby_created.connect(func(info: Dictionary) -> void: box["created"] = info)
	host.create_lobby({"name": "T70", "visibility": "public", "listed": true, "max_players": 2, "arena": "hackathon", "fill_bots": false})
	var lid := str((box["created"] as Dictionary)["id"])
	host.connect_lobby(lid, "", "", str((box["created"] as Dictionary)["host_key"]))
	guest.connect_lobby(lid)
	host.server_error.connect(func(code: String, _m: String) -> void: (box["errors"] as Array).append(code))
	guest.server_error.connect(func(code: String, _m: String) -> void: (box["errors"] as Array).append(code))
	return {"srv": srv, "host": host, "guest": guest, "lid": lid, "box": box}


func test_frames_before_match_scene_are_buffered_and_drained() -> void:
	var ctx := _pair()
	var host: NetClient = ctx["host"]
	var guest: NetClient = ctx["guest"]
	var srv: FakeServer = ctx["srv"]
	var box: Dictionary = ctx["box"]
	# online_room gibi: yalnız start'ı dinleyen bir tüketici
	guest.match_started.connect(func(s: Dictionary) -> void: (box["starts"] as Array).append(s.duplicate(true)))
	host.send_start()
	assert_eq((box["starts"] as Array).size(), 1, "start alındı")
	# Sahne yüklenirken sunucu 10 kare yayınlar; dinleyen yok
	for _i in 10:
		srv.tick_frame(str(ctx["lid"]))

	var start_msg: Dictionary = (box["starts"] as Array)[0]
	var src := CommandSource.Online.new(guest, start_msg, 0)
	var eng := src.engine
	eng.start_round()
	assert_eq(eng.buffered_frame_count(), 10, "kaçırılan 10 kare tampondan motora aktarıldı")
	assert_false(eng.is_stalled(), "kare 0 hazır; sim beklemez")
	var ticks := 0
	for _i in 30:
		ticks += eng.step_tick()
	assert_eq(ticks, 30, "30 tick koştu (önceden 0: geri sayım 3'te donardı)")
	assert_eq(guest.take_match_backlog().size(), 0, "dinleyici bağlıyken tampon dolmaz")
	srv.tick_frame(str(ctx["lid"]))
	assert_eq(guest.take_match_backlog().size(), 0)
	src.cleanup()


func test_input_target_catches_up_to_server_frame() -> void:
	var eng := LockstepEngine.new()
	eng.setup_from_start({"seed": 7, "arena": "hackathon", "input_delay": 3,
		"slots": [{"slot": 0, "kind": "human"}, {"slot": 1, "kind": "human"}]}, 1)
	# Sim takılıyken sunucu kare 40'a gelmiş
	for f in range(0, 41):
		eng.push_frame(f, [null, null])
	eng.record_local_tick(PlayerCommand.new())
	eng.record_local_tick(PlayerCommand.new())
	var pkt := eng.record_local_tick(PlayerCommand.new())
	assert_eq(int(pkt["f"]), 43, "hedef = son sunucu karesi + input_delay (önceden 3: geç sayılıp atılırdı)")
	for _i in 3:
		pkt = eng.record_local_tick(PlayerCommand.new())
	assert_eq(int(pkt["f"]), 44, "sonraki paket tekdüze artar")


func test_hash_packet_tagged_with_sim_frame_no_false_desync() -> void:
	var ctx := _pair()
	var host: NetClient = ctx["host"]
	var guest: NetClient = ctx["guest"]
	var srv: FakeServer = ctx["srv"]
	var box: Dictionary = ctx["box"]
	var starts: Array = []
	host.match_started.connect(func(s: Dictionary) -> void: starts.append(s.duplicate(true)))
	host.send_start()
	var start_msg: Dictionary = starts[0]
	var clients := [host, guest]
	var engines: Array = []
	for i in 2:
		var eng := LockstepEngine.new()
		eng.setup_from_start(start_msg, i)
		eng.start_round()
		(clients[i] as NetClient).frame_received.connect(eng.push_frame)
		engines.append(eng)
	# Misafir 25 kare geç "yükleniyor": bu sürede girdi göndermez ve sim koşmaz (kareler tamponda bekler)
	var hash_frames: Array = []
	for t in 60 * 3 * 2 + 25 * 3:
		for i in 2:
			if i == 1 and t < 25 * 3:
				continue
			var eng: LockstepEngine = engines[i]
			var pkt := eng.record_local_tick(PlayerCommand.new())
			if not pkt.is_empty():
				(clients[i] as NetClient).send_input(int(pkt["f"]), pkt["c"], "")
		if t % 3 == 2:
			srv.tick_frame(str(ctx["lid"]))
		for i in 2:
			if i == 1 and t < 25 * 3:
				continue
			var eng: LockstepEngine = engines[i]
			eng.step_tick()
			var hp := eng.take_hash_packet()
			if not hp.is_empty():
				assert_eq(int(hp["f"]), eng.last_hash_frame(), "özet paketi kendi sim karesiyle etiketli")
				hash_frames.append(int(hp["f"]))
				(clients[i] as NetClient).send_input(int(hp["f"]), hp["c"], str(hp["h"]))
	assert_true(hash_frames.has(60), "kare 60 özeti iki istemciden de gitti")
	assert_eq((box["errors"] as Array).count("desync"), 0, "sahte desync yok")


# ---- T-71: WebRTC el sıkışması aktarımı (sig) — FakeServer, gerçek sunucunun kuralıyla

func test_sig_relay_host_guest_only() -> void:
	var ctx := _pair()
	var host: NetClient = ctx["host"]
	var guest: NetClient = ctx["guest"]
	var box: Dictionary = ctx["box"]
	var got_host: Array = []
	var got_guest: Array = []
	host.sig_received.connect(func(f: int, k: String, d: String) -> void: got_host.append([f, k, d]))
	guest.sig_received.connect(func(f: int, k: String, d: String) -> void: got_guest.append([f, k, d]))
	assert_true(host.send_sig(guest.my_slot, "offer", "v=0 sdp"))
	assert_eq(got_guest, [[host.my_slot, "offer", "v=0 sdp"]], "ev sahibinin teklifi misafire gitti")
	assert_true(guest.send_sig(host.my_slot, "answer", "v=0 ans"))
	assert_eq(got_host, [[guest.my_slot, "answer", "v=0 ans"]], "misafirin yanıtı ev sahibine gitti")
	assert_false(host.send_sig(guest.my_slot, "hack", ""), "bilinmeyen tür istemcide reddedilir")
	guest.send_sig(guest.my_slot, "ice", "{}")
	assert_true((box["errors"] as Array).has("bad_msg"), "kendine sig reddedilir")
