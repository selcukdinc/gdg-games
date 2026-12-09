extends GutTest
## Tarayıcı-Doğal LAN + Sıralı Bağlantı Önceliği (LAN / P2P / Cloudflare) birim testleri.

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


func test_rtc_link_host_candidate_filter() -> void:
	assert_true(RtcLink.is_host_candidate("candidate:1 1 udp 2122260223 192.168.1.42 54321 typ host generation 0"))
	assert_true(RtcLink.is_host_candidate("candidate:2 1 udp 2122260223 a1b2c3d4.local 54321 typ host generation 0"))
	assert_true(RtcLink.is_host_candidate(""), "end-of-candidates kabul edilir")
	assert_false(RtcLink.is_host_candidate("candidate:3 1 udp 1686052607 203.0.113.5 54321 typ srflx raddr 192.168.1.42 rport 54321"))
	assert_false(RtcLink.is_host_candidate("candidate:4 1 udp 41885439 198.51.100.2 54321 typ relay raddr 203.0.113.5 rport 54321"))
	assert_false(RtcLink.is_host_candidate("candidate:5 1 udp 1853824767 203.0.113.5 54321 typ prflx"))


func test_transport_order_normalization_and_formatting() -> void:
	assert_eq(NetProtocol.normalize_transport_order(["p2p", "lan"]), ["p2p", "lan"])
	assert_eq(NetProtocol.normalize_transport_order(["lan", "lan", "invalid"]), ["lan"])
	assert_eq(NetProtocol.normalize_transport_order([]), ["lan", "p2p", "relay"])
	assert_eq(NetProtocol.format_transport_order(["lan", "p2p", "relay"]), "LAN → P2P → Cloudflare")
	assert_eq(NetProtocol.format_transport_order(["p2p"]), "P2P")


func test_lan_only_lobby_visible_only_on_same_network() -> void:
	var srv := FakeServer.new()
	var host := _add(NetClient.new()) as NetClient
	host.fake_server = srv
	host.fake_ip_hash = "wifi-home-1"
	host.client_id = "lan-h"
	host.set_player_name("EvSahibi")

	var same_net := _add(NetClient.new()) as NetClient
	same_net.fake_server = srv
	same_net.fake_ip_hash = "wifi-home-1"
	same_net.client_id = "lan-g1"
	same_net.set_player_name("AyniAg")

	var other_net := _add(NetClient.new()) as NetClient
	other_net.fake_server = srv
	other_net.fake_ip_hash = "cellular-4g-9"
	other_net.client_id = "lan-g2"
	other_net.set_player_name("FarkliAg")

	host.create_lobby({
		"name": "Ev WiFi Odasi",
		"visibility": "public",
		"listed": true,
		"max_players": 4,
		"arena": "hackathon",
		"fill_bots": true,
		"lan_only": true,
		"transport_order": ["lan"],
	})
	host.create_lobby({
		"name": "Genel Oda",
		"visibility": "public",
		"listed": true,
		"max_players": 4,
		"arena": "hackathon",
		"fill_bots": true,
		"lan_only": false,
		"transport_order": ["lan", "p2p", "relay"],
	})

	var res := {"same": [], "other": []}
	same_net.lobbies_listed.connect(func(l: Array) -> void: res["same"] = l)
	other_net.lobbies_listed.connect(func(l: Array) -> void: res["other"] = l)
	same_net.fetch_lobbies()
	other_net.fetch_lobbies()

	var same_list: Array = res["same"]
	var other_list: Array = res["other"]
	assert_eq(same_list.size(), 2, "aynı ağdaki cihaz LAN + genel lobiyi görür")
	assert_eq(other_list.size(), 1, "farklı ağdaki cihaz yalnız genel lobiyi görür")
	assert_eq(str((other_list[0] as Dictionary)["name"]), "Genel Oda")


func test_mesh_tries_lan_first_then_falls_back_to_p2p_on_failure() -> void:
	var srv := FakeServer.new()
	var host := _add(NetClient.new()) as NetClient
	host.fake_server = srv
	host.client_id = "seq-h"
	host.set_player_name("EvSahibi")
	var guest := _add(NetClient.new()) as NetClient
	guest.fake_server = srv
	guest.client_id = "seq-g"
	guest.set_player_name("Misafir")

	var hmesh := _add(P2PMesh.new()) as P2PMesh
	var gmesh := _add(P2PMesh.new()) as P2PMesh
	var clock := {"ms": 0}
	var attempts: Array = []
	var pending: Dictionary = {}

	hmesh.link_factory = func(remote_slot: int, _offerer: bool, mode: String) -> NetLink:
		attempts.append(mode)
		var pr := LoopbackLink.pair(clock, 0)
		pending[remote_slot] = pr[1]
		var prefix := P2PMesh.LAN_OFFER_PREFIX if mode == "lan" else ""
		host.send_sig(remote_slot, "offer", prefix + "loop")
		return pr[0]
	gmesh.link_factory = func(_remote_slot: int, _offerer: bool, _mode: String) -> NetLink:
		return pending.get(guest.my_slot)

	hmesh.setup(host)
	gmesh.setup(guest)

	var box := {"created": {}}
	host.lobby_created.connect(func(info: Dictionary) -> void: box["created"] = info)
	host.create_lobby({
		"name": "Seq",
		"visibility": "public",
		"listed": true,
		"max_players": 2,
		"arena": "hackathon",
		"fill_bots": false,
		"transport_order": ["lan", "p2p", "relay"],
	})
	var created: Dictionary = box["created"]
	var lid := str(created["id"])
	host.connect_lobby(lid, "", "", str(created["host_key"]))
	guest.connect_lobby(lid)

	assert_eq(attempts, ["lan"], "ilk deneme LAN olmalı")
	assert_eq(hmesh.link_mode(1), "lan")
	assert_eq(gmesh.link_mode(0), "lan")

	# LAN bağlantısı koptu/başarısız oldu → beklemeden P2P'ye geçmeli
	(hmesh.links[1] as NetLink).close()
	hmesh.poll()
	assert_eq(attempts, ["lan", "p2p"], "LAN düşünce hemen P2P denenmeli")
	assert_eq(hmesh.link_mode(1), "p2p")
	assert_eq(gmesh.link_mode(0), "p2p")

	# Ping örnekleri toplanınca resolve_start_transport "p2p" seçmeli
	for _i in 5:
		await wait_seconds(0.21)
		hmesh.poll()
		gmesh.poll()
		hmesh.poll()
	var dec := hmesh.resolve_start_transport(host.current_lobby)
	assert_true(bool(dec["ok"]))
	assert_eq(str(dec["mode"]), "p2p")


func test_p2p_only_blocks_start_without_relay_fallback() -> void:
	var srv := FakeServer.new()
	var host := _add(NetClient.new()) as NetClient
	host.fake_server = srv
	host.client_id = "strict-h"
	host.set_player_name("EvSahibi")
	var guest := _add(NetClient.new()) as NetClient
	guest.fake_server = srv
	guest.client_id = "strict-g"
	guest.set_player_name("Misafir")

	# link_factory yok → headless'ta WebRTC desteklenmiyor → P2P kurulamaz
	var hmesh := _add(P2PMesh.new()) as P2PMesh
	hmesh.setup(host)

	var box := {"created": {}}
	host.lobby_created.connect(func(info: Dictionary) -> void: box["created"] = info)
	host.create_lobby({
		"name": "YalnizP2P",
		"visibility": "public",
		"listed": true,
		"max_players": 2,
		"arena": "hackathon",
		"fill_bots": false,
		"transport_order": ["p2p"],
	})
	var created: Dictionary = box["created"]
	var lid := str(created["id"])
	host.connect_lobby(lid, "", "", str(created["host_key"]))
	guest.connect_lobby(lid)

	var dec := hmesh.resolve_start_transport(host.current_lobby)
	assert_false(bool(dec["ok"]), "Yalnız P2P modunda bağlantı yoksa maç başlamamalı")

	# Sunucu da relay başlatma isteğini reddetmeli
	var errs: Array = []
	host.server_error.connect(func(code: String, _msg: String) -> void: errs.append(code))
	host.send_start()
	assert_eq(errs, ["bad_msg"], "Sunucu relay kapalı lobide relay start'ı reddetmeli")

	# conn_status da blocked dönmeli
	var st := OnlineRoom.conn_status(hmesh, host, host.current_lobby)
	assert_eq(str(st["kind"]), "blocked")


func test_relay_only_creates_no_webrtc_links() -> void:
	var srv := FakeServer.new()
	var host := _add(NetClient.new()) as NetClient
	host.fake_server = srv
	host.client_id = "rel-h"
	host.set_player_name("EvSahibi")
	var guest := _add(NetClient.new()) as NetClient
	guest.fake_server = srv
	guest.client_id = "rel-g"
	guest.set_player_name("Misafir")

	var hmesh := _add(P2PMesh.new()) as P2PMesh
	var called := {"n": 0}
	hmesh.link_factory = func(_sl: int, _off: bool, _m: String) -> NetLink:
		called["n"] = int(called["n"]) + 1
		return LoopbackLink.pair({"ms": 0}, 0)[0]
	hmesh.setup(host)

	var box := {"created": {}}
	host.lobby_created.connect(func(info: Dictionary) -> void: box["created"] = info)
	host.create_lobby({
		"name": "YalnizRelay",
		"visibility": "public",
		"listed": true,
		"max_players": 2,
		"arena": "hackathon",
		"fill_bots": false,
		"transport_order": ["relay"],
	})
	var created: Dictionary = box["created"]
	var lid := str(created["id"])
	host.connect_lobby(lid, "", "", str(created["host_key"]))
	guest.connect_lobby(lid)

	assert_eq(int(called["n"]), 0, "Yalnız Cloudflare modunda WebRTC bağlantısı açılmamalı")
	var dec := hmesh.resolve_start_transport(host.current_lobby)
	assert_true(bool(dec["ok"]))
	assert_eq(str(dec["mode"]), "relay")


func test_lan_params_and_channel_creation() -> void:
	assert_eq(P2PMesh.choose_lan_params(2.0), {"tpf": 1, "d": 2}, "2 ms LAN: 2 tick güvenli gecikme (PC+mobil faz farkı)")
	assert_eq(P2PMesh.choose_lan_params(8.0), {"tpf": 1, "d": 2}, "8 ms LAN: 2 tick güvenli gecikme")
	assert_eq(P2PMesh.choose_lan_params(15.0), {"tpf": 1, "d": 3}, "15 ms LAN: 3 tick güvenli gecikme")

	var srv := FakeServer.new()
	var host := _add(NetClient.new()) as NetClient
	host.fake_server = srv
	host.client_id = "lanm-h"
	host.set_player_name("EvSahibi")
	var hmesh := _add(P2PMesh.new()) as P2PMesh
	hmesh.setup(host)
	host.is_host = true
	host.my_slot = 0
	var ch := hmesh.make_channel({"mode": "lan", "host_slot": 0, "ticks_per_frame": 1, "slots": [{"slot": 0, "kind": "human"}]})
	assert_eq(ch.kind(), "host", "LAN modu ev sahibi kanalı üretmeli")


func test_transport_priority_box_controls() -> void:
	var box := _add(TransportPriorityBox.new()) as TransportPriorityBox
	box.setup(["lan", "p2p", "relay"], false, false)
	assert_eq(box.get_order(), ["lan", "p2p", "relay"])

	var emitted: Array = []
	box.order_changed.connect(func(o: Array) -> void: emitted.append(o))

	# P2P'yi yukarı taşı → [p2p, lan, relay]
	box._move_item(1, -1)
	assert_eq(box.get_order(), ["p2p", "lan", "relay"])
	# Cloudflare'i kapat → [p2p, lan]
	box._toggle_item(2)
	assert_eq(box.get_order(), ["p2p", "lan"])
	# LAN'ı kapat → [p2p]
	box._toggle_item(1)
	assert_eq(box.get_order(), ["p2p"])
	# Son kalan P2P kapatılamamalı
	box._toggle_item(0)
	assert_eq(box.get_order(), ["p2p"], "En az bir taşıma açık kalmalı")
	assert_eq(emitted.size(), 3)
	await wait_process_frames(1)
