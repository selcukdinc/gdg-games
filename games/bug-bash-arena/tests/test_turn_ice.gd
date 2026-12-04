extends GutTest
## T-81: TURN — sunucunun `ice{servers}` mesajı istemcide doğrulanır ve P2PMesh'in RtcLink yapılandırmasına girer.

const CF := [
	{"urls": ["stun:stun.cloudflare.com:3478"]},
	{"urls": ["turn:turn.cloudflare.com:3478?transport=udp", "turns:turn.cloudflare.com:443?transport=tcp"],
		"username": "u", "credential": "c"},
]

var _nodes: Array = []


func after_each() -> void:
	for n in _nodes:
		if is_instance_valid(n):
			n.free()
	_nodes.clear()


func test_sanitize_ice_servers() -> void:
	assert_eq(NetProtocol.sanitize_ice_servers(CF), CF)
	assert_eq(NetProtocol.sanitize_ice_servers([{"urls": "stun:a:1"}]), [{"urls": ["stun:a:1"]}], "tek metin url")
	assert_eq(NetProtocol.sanitize_ice_servers([{"urls": ["turn:a:1"]}]), [], "kimliksiz TURN atılır")
	assert_eq(NetProtocol.sanitize_ice_servers([{"urls": ["javascript:x", 5, "http://a"]}]), [])
	assert_eq(NetProtocol.sanitize_ice_servers([{"urls": ["stun:a:1"], "iceTransportPolicy": "relay", "x": 1}]),
		[{"urls": ["stun:a:1"]}], "bilinmeyen alan atılır")
	assert_eq(NetProtocol.sanitize_ice_servers("çöp"), [])
	var many: Array = []
	for i in 10:
		many.append({"urls": ["stun:s%d:1" % i]})
	assert_eq(NetProtocol.sanitize_ice_servers(many).size(), NetProtocol.MAX_ICE_SERVERS)


func _join(srv: FakeServer, cid: String) -> NetClient:
	var c := NetClient.new()
	add_child(c)
	_nodes.append(c)
	c.fake_server = srv
	c.client_id = cid
	c.set_player_name(cid)
	return c


func test_client_receives_ice_after_welcome_and_mesh_uses_it() -> void:
	var srv := FakeServer.new()
	srv.ice_servers = CF
	var host := _join(srv, "t-host")
	var got: Array = []
	host.ice_servers_received.connect(func(s: Array) -> void: got.append(s))
	var box := {}
	host.lobby_created.connect(func(info: Dictionary) -> void: box["i"] = info)
	host.create_lobby({"name": "Turn", "visibility": "public", "listed": true, "max_players": 2, "arena": "hackathon", "fill_bots": true})
	host.connect_lobby(str(box["i"]["id"]), "", "", str(box["i"]["host_key"]))
	assert_eq(got.size(), 1)
	assert_eq(host.ice_servers, CF)
	var mesh := P2PMesh.new()
	add_child(mesh)
	_nodes.append(mesh)
	mesh.setup(host)
	assert_true(mesh.has_turn())
	var cfg := mesh.ice_config()
	assert_eq(cfg.slice(0, 2), CF, "sunucunun listesi önce")
	assert_eq(cfg.size(), 3, "+ yedek STUN")


func test_no_turn_falls_back_to_default_stun() -> void:
	var srv := FakeServer.new()
	var c := _join(srv, "t-solo")
	var box := {}
	c.lobby_created.connect(func(info: Dictionary) -> void: box["i"] = info)
	c.create_lobby({"name": "NoTurn", "visibility": "public", "listed": true, "max_players": 2, "arena": "hackathon", "fill_bots": true})
	c.connect_lobby(str(box["i"]["id"]), "", "", str(box["i"]["host_key"]))
	assert_eq(c.ice_servers, [])
	var mesh := P2PMesh.new()
	add_child(mesh)
	_nodes.append(mesh)
	mesh.setup(c)
	assert_false(mesh.has_turn())
	assert_eq(mesh.ice_config(), RtcLink.DEFAULT_ICE)
