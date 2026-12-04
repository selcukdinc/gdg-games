## Sahne geçişleri arasında (online.tscn <-> match.tscn) aktif çevrimiçi oturumu taşır.
## Autoload gerektirmez; NetClient'ı SceneTree.root altına bağlayarak WS bağlantısını korur.
class_name OnlineSession
extends RefCounted

static var active: bool = false
static var client: NetClient = null
## P2P bağlantı ağı (T-75): istemciyle birlikte yaşar, maçlar arasında bağlantıları korur.
static var mesh: P2PMesh = null
## Aktif maçın trafik kanalı (relay / P2P host / P2P guest); maç başında `start` ile kurulur.
static var match_channel: MatchChannel = null
static var start_msg: Dictionary = {}
## Aktif maçın kilit adımlı motoru (yalnız tanı/ölçüm: window.__netStats)
static var engine: LockstepEngine = null
static var return_to_room: bool = false
static var status_notice: String = ""


static func ensure_client(tree: SceneTree) -> NetClient:
	if is_instance_valid(client):
		return client
	client = NetClient.new()
	client.name = "OnlineNetClient"
	tree.root.add_child(client)
	mesh = P2PMesh.new()
	mesh.name = "OnlineP2PMesh"
	# P2P varsayılan; bağlanamazsa maç kendiliğinden relay ile başlar. Karşılaştırma için ?net=relay zorlar.
	mesh.enabled = true
	if OS.has_feature("web"):
		mesh.enabled = not bool(JavaScriptBridge.eval("location.search.indexOf('net=relay') >= 0", true))
		mesh.relay_only = bool(JavaScriptBridge.eval("location.search.indexOf('net=turn') >= 0", true))
	tree.root.add_child(mesh)
	mesh.setup(client)
	mesh.link_opened.connect(func(sl: int, link: NetLink) -> void:
		if match_channel != null and active:
			mesh.route_to_channel(sl, link, match_channel))
	return client


static func begin_match(p_client: NetClient, p_start_msg: Dictionary) -> void:
	client = p_client
	start_msg = p_start_msg
	if match_channel != null:
		match_channel.close()
	# Kanal sahne değişmeden kurulur: yükleme sırasında gelen kareler kanalın kuyruğunda bekler.
	match_channel = mesh.make_channel(p_start_msg) if is_instance_valid(mesh) else MatchChannel.Relay.new(p_client)
	active = true
	return_to_room = false
	status_notice = ""


static func end_match_to_room(notice := "") -> void:
	active = false
	engine = null
	if match_channel != null:
		match_channel.close()
	match_channel = null
	start_msg = {}
	return_to_room = is_instance_valid(client) and client.is_ws_open()
	status_notice = notice


static func clear_all() -> void:
	active = false
	engine = null
	start_msg = {}
	return_to_room = false
	status_notice = ""
	if match_channel != null:
		match_channel.close()
	match_channel = null
	if is_instance_valid(mesh):
		mesh.close_all()
		mesh.queue_free()
	mesh = null
	if is_instance_valid(client):
		client.disconnect_ws(true)
		client.queue_free()
	client = null
