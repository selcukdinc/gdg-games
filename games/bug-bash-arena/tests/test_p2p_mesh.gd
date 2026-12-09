extends GutTest
## T-75/T-76: P2PMesh — bekleme odasında bağlantı kurma (sig ile tetiklenen loopback), ping, P2P/relay kararı,
## start{mode:p2p} ve kanal üretimi. Gerçek WebRTC yerine LoopbackLink; sinyalleşme yolu (NetClient → FakeServer) gerçek.

var _nodes: Array = []


func after_each() -> void:
	OnlineSession.clear_all()
	for n in _nodes:
		if is_instance_valid(n):
			n.free()
	_nodes.clear()


func _add(n: Node) -> Node:
	add_child(n)
	_nodes.append(n)
	return n


func _setup(with_links := true) -> Dictionary:
	var srv := FakeServer.new()
	var host := _add(NetClient.new()) as NetClient
	host.fake_server = srv
	host.client_id = "m-host"
	host.set_player_name("EvSahibi")
	var guest := _add(NetClient.new()) as NetClient
	guest.fake_server = srv
	guest.client_id = "m-guest"
	guest.set_player_name("Misafir")
	var hmesh := _add(P2PMesh.new()) as P2PMesh
	var gmesh := _add(P2PMesh.new()) as P2PMesh
	var clock := {"ms": 0}
	var pending: Dictionary = {}   # misafir ucu, "offer" gelince misafir mesh'i alır
	if with_links:
		hmesh.link_factory = func(remote_slot: int, _offerer: bool) -> NetLink:
			var pr := LoopbackLink.pair(clock, 0)
			pending[remote_slot] = pr[1]
			host.send_sig(remote_slot, "offer", "loop")   # gerçek akıştaki gibi teklif sig ile gider
			return pr[0]
		gmesh.link_factory = func(_remote_slot: int, _offerer: bool) -> NetLink:
			return pending.get(guest.my_slot)
	hmesh.setup(host)
	gmesh.setup(guest)
	var box := {"created": {}}
	host.lobby_created.connect(func(info: Dictionary) -> void: box["created"] = info)
	host.create_lobby({"name": "Mesh", "visibility": "public", "listed": true, "max_players": 3, "arena": "hackathon", "fill_bots": true})
	var lid := str((box["created"] as Dictionary)["id"])
	host.connect_lobby(lid, "", "", str((box["created"] as Dictionary)["host_key"]))
	guest.connect_lobby(lid)
	return {"srv": srv, "host": host, "guest": guest, "hmesh": hmesh, "gmesh": gmesh, "lid": lid}


func test_links_form_via_sig_and_ping_makes_p2p_ready() -> void:
	var ctx := _setup()
	var host: NetClient = ctx["host"]
	var hmesh: P2PMesh = ctx["hmesh"]
	var gmesh: P2PMesh = ctx["gmesh"]
	assert_true(hmesh.links.has(1), "ev sahibi misafire bağlantı açtı")
	assert_true(gmesh.links.has(0), "misafir teklif sig'iyle ev sahibine bağlandı")
	assert_false(hmesh.ready_for_p2p(host.current_lobby), "henüz RTT örneği yok")
	for _i in 5:
		await wait_seconds(0.21)
		hmesh.poll()
		gmesh.poll()
		hmesh.poll()
	assert_true(hmesh.link_ready(1), "≥3 RTT örneği")
	assert_true(hmesh.ready_for_p2p(host.current_lobby))
	assert_lt(hmesh.rtt_ms(1), 50.0)


func test_p2p_start_builds_host_and_guest_channels() -> void:
	var ctx := _setup()
	var host: NetClient = ctx["host"]
	var guest: NetClient = ctx["guest"]
	var hmesh: P2PMesh = ctx["hmesh"]
	var gmesh: P2PMesh = ctx["gmesh"]
	var starts := {}
	host.match_started.connect(func(s: Dictionary) -> void: starts["h"] = s)
	guest.match_started.connect(func(s: Dictionary) -> void: starts["g"] = s)
	host.send_start_p2p(1, 3)
	assert_eq(str((starts["g"] as Dictionary).get("mode")), "p2p")
	assert_eq(int((starts["g"] as Dictionary)["ticks_per_frame"]), 1)
	assert_eq(int((starts["g"] as Dictionary)["host_slot"]), 0)
	var hch := hmesh.make_channel(starts["h"])
	var gch := gmesh.make_channel(starts["g"])
	assert_eq(hch.kind(), "host")
	assert_eq(gch.kind(), "guest")
	# Ev sahibinin bir karesi misafire ulaşır
	var got: Array = []
	gch.frame_received.connect(func(f: int, _c: Array) -> void: got.append(f))
	hch.send_input(0, [[0, 0, 0, 0]], "")
	gch.poll()
	assert_eq(got, [0])
	assert_eq((ctx["srv"] as FakeServer).tick_frame(str(ctx["lid"])), {}, "P2P maçta sunucu kare üretmez")


func test_unsupported_platform_falls_back_to_relay() -> void:
	var ctx := _setup(false)   # link_factory yok + headless (web değil) → RtcLink desteklenmez
	var host: NetClient = ctx["host"]
	var hmesh: P2PMesh = ctx["hmesh"]
	assert_false(hmesh.is_supported())
	assert_true(hmesh.links.is_empty())
	assert_false(hmesh.ready_for_p2p(host.current_lobby))
	assert_eq(hmesh.make_channel({"mode": "relay"}).kind(), "relay")


func test_choose_params() -> void:
	assert_eq(P2PMesh.choose_params(8.0), {"tpf": 1, "d": 2}, "LAN: 2 tick = 33 ms")
	assert_eq(P2PMesh.choose_params(40.0), {"tpf": 1, "d": 4}, "40 ms RTT: 4 tick = 67 ms")
	assert_eq(P2PMesh.choose_params(90.0), {"tpf": 1, "d": 7}, "90 ms RTT: tpf=1 korunur")
	assert_eq(P2PMesh.choose_params(140.0), {"tpf": 3, "d": 4}, ">100 ms RTT: tpf=3")
	assert_eq(P2PMesh.choose_params(400.0), {"tpf": 3, "d": 8})
