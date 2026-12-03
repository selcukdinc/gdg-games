## Sahne geçişleri arasında (online.tscn <-> match.tscn) aktif çevrimiçi oturumu taşır.
## Autoload gerektirmez; NetClient'ı SceneTree.root altına bağlayarak WS bağlantısını korur.
class_name OnlineSession
extends RefCounted

static var active: bool = false
static var client: NetClient = null
static var start_msg: Dictionary = {}
static var return_to_room: bool = false
static var status_notice: String = ""


static func ensure_client(tree: SceneTree) -> NetClient:
	if is_instance_valid(client):
		return client
	client = NetClient.new()
	client.name = "OnlineNetClient"
	tree.root.add_child(client)
	return client


static func begin_match(p_client: NetClient, p_start_msg: Dictionary) -> void:
	client = p_client
	start_msg = p_start_msg
	active = true
	return_to_room = false
	status_notice = ""


static func end_match_to_room(notice := "") -> void:
	active = false
	start_msg = {}
	return_to_room = is_instance_valid(client) and client.is_ws_open()
	status_notice = notice


static func clear_all() -> void:
	active = false
	start_msg = {}
	return_to_room = false
	status_notice = ""
	if is_instance_valid(client):
		client.disconnect_ws(true)
		client.queue_free()
	client = null
