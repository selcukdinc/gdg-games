extends GutTest
## T-69: dokunmatik çevrimiçi panel — ≥ 48 dp hedefler, avatar yuvası (T-68), masaüstü değişmez.

const MIN_H := 48.0
var _nodes: Array = []


func after_each() -> void:
	UiKit.force_touch_layout = -1
	OnlineSession.clear_all()
	for n in _nodes:
		if is_instance_valid(n):
			n.free()
	_nodes.clear()


func _add(n: Node) -> Node:
	add_child(n)
	_nodes.append(n)
	return n


func _client_with_server() -> Array:
	var srv := FakeServer.new()
	var cli := OnlineSession.ensure_client(get_tree())
	cli.fake_server = srv
	cli.client_id = "touch-uuid"
	cli.set_player_name("Dokunmatik")
	return [srv, cli]


func _small_targets(root: Node) -> Array:
	var bad: Array = []
	for c in root.find_children("*", "Control", true, false):
		var ctl := c as Control
		if not ctl.is_visible_in_tree():
			continue
		if ctl is Button or ctl is LineEdit:
			if ctl is Button and (ctl as Button).text.is_empty() and (ctl as Button).icon != null:
				continue
			if ctl.custom_minimum_size.y < MIN_H:
				bad.append("%s '%s' h=%s" % [ctl.get_class(), ctl.get("text"), ctl.custom_minimum_size.y])
	return bad


func test_touch_browser_and_forms_have_large_targets() -> void:
	UiKit.force_touch_layout = 1
	_client_with_server()
	var menu := _add(OnlineMenu.new()) as OnlineMenu
	await wait_process_frames(3)
	assert_true(menu.touch)
	assert_eq(menu.current_screen(), "browser")
	assert_eq(_small_targets(menu), [], "lobi listesi")
	assert_not_null(menu.find_child("NameRow", true, false), "v1.2: ad + fotoğraf tek satırda")
	var has_make := false
	for b in menu.find_children("*", "Button", true, false):
		if (b as Button).text == "Lobi Kur":
			has_make = true
	assert_true(has_make, "dokunmatikte 'Lobi Kur' düğmesi")

	menu._create_screen()
	await wait_process_frames(2)
	assert_eq(_small_targets(menu), [], "lobi kur formu")
	menu._join_direct_screen("", "")
	await wait_process_frames(2)
	assert_eq(_small_targets(menu), [], "kodla katıl formu")
	for e in menu.find_children("*", "LineEdit", true, false):
		assert_true((e as LineEdit).virtual_keyboard_enabled)
	menu._password_screen("lob_1", "Deneme")
	await wait_process_frames(2)
	assert_eq(_small_targets(menu), [], "parola ekranı")
	var pw: LineEdit = menu.find_children("*", "LineEdit", true, false)[0]
	assert_eq(pw.virtual_keyboard_type, LineEdit.KEYBOARD_TYPE_PASSWORD)


func test_touch_room_large_targets_and_avatar_slots() -> void:
	UiKit.force_touch_layout = 1
	var pair := _client_with_server()
	var srv: FakeServer = pair[0]
	var cli: NetClient = pair[1]
	var info := srv.create_lobby({"name": "Dokunmatik Oda", "visibility": "public", "listed": true,
		"max_players": 4, "arena": "hackathon", "fill_bots": true})
	var menu := _add(OnlineMenu.new()) as OnlineMenu
	await wait_process_frames(3)
	cli.connect_lobby(str(info["id"]), "", "", str(info["host_key"]))
	await wait_process_frames(3)
	assert_eq(menu.current_screen(), "room")
	var room := menu.find_children("*", "OnlineRoom", true, false)[0] as OnlineRoom
	assert_not_null(room.find_child("RoomScroll", true, false), "bekleme odası telefonda kaydırılabilir olmalı")
	assert_eq(_small_targets(room), [], "bekleme odası")
	# Ev sahibi bağlantı önceliği düzenleyiciyi açtığında da hedefler ≥ 48 dp kalmalı
	room._toggle_transport_editor()
	await wait_process_frames(2)
	assert_eq(_small_targets(room), [], "bekleme odası (bağlantı önceliği açık)")
	assert_true(room.find_children("AvatarSlot*", "Control", true, false).size() >= 4, "her slotta fotoğraf ya da rozet")
	var conn := room.find_child("ConnLabel", true, false) as Label
	assert_not_null(conn, "v1.2: bağlantı türü satırı")
	assert_true(conn.text.begins_with("Bağlantı:"), conn.text)
	var copy_ok := false
	for b in room.find_children("*", "Button", true, false):
		if (b as Button).text == "Davet Linkini Paylaş":
			copy_ok = true
	assert_true(copy_ok or not room._copy_btn.visible)


func test_desktop_layout_unchanged() -> void:
	UiKit.force_touch_layout = 0
	_client_with_server()
	var menu := _add(OnlineMenu.new()) as OnlineMenu
	await wait_process_frames(3)
	assert_false(menu.touch)
	assert_null(menu.find_child("AvatarSlot", true, false), "masaüstünde avatar yuvası yok")
	var labels: Array = []
	for b in menu.find_children("*", "Button", true, false):
		labels.append((b as Button).text)
	assert_true(labels.has("Lobi Oluştur"))
