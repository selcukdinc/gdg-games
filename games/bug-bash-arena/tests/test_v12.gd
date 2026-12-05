extends GutTest
## v1.2: perk açıklaması (yalnız yerel oyuncuya, ayarla kapanır), Nasıl Oynanır sekmesi, bağlantı durumu metni.

var _nodes: Array = []
var _old_tips := true


func before_each() -> void:
	_old_tips = Settings.perk_tips


func after_each() -> void:
	Settings.perk_tips = _old_tips
	for n in _nodes:
		if is_instance_valid(n):
			n.free()
	_nodes.clear()


func _hud(local_ids: Array) -> Hud:
	var cfg := MatchConfig.new()
	cfg.player_count = 4
	var st := GameState.new(cfg)
	var h := Hud.new()
	h.local_ids = local_ids
	add_child(h)
	_nodes.append(h)
	h.setup(st)
	return h


func test_every_perk_has_text_and_icon() -> void:
	assert_eq(PerkInfo.ORDER, GameState.POWERUPS, "tüm güçlendirmeler açıklanmalı")
	for k: String in PerkInfo.ORDER:
		var info := PerkInfo.get_info(k)
		assert_false(str(info["short"]).is_empty(), k)
		assert_false(str(info["long"]).is_empty(), k)
		assert_true(ResourceLoader.exists(PerkInfo.icon_path(k)), k + " simgesi")
	assert_true(bool(PerkInfo.get_info("hotfix")["bad"]))


func test_perk_tip_only_for_local_player() -> void:
	Settings.perk_tips = true
	var h := _hud([1])
	assert_null(h.show_perk_tip("range", 0), "başkasının (bot/rakip) perki yazılmaz")
	var card := h.show_perk_tip("deploy", 1)
	assert_not_null(card, "kendi perkin yazılır")
	var texts := []
	for l in card.find_children("*", "Label", true, false):
		texts.append((l as Label).text)
	assert_true(" ".join(texts).contains("Eylem"), " ".join(texts))


func test_perk_tip_can_be_disabled() -> void:
	Settings.perk_tips = false
	var h := _hud([0])
	assert_null(h.show_perk_tip("range", 0))


func test_perk_tips_are_capped() -> void:
	Settings.perk_tips = true
	var h := _hud([0])
	for k in ["range", "batch", "cache", "push", "firewall"]:
		h.show_perk_tip(k, 0)
	assert_eq(h.find_child("PerkTips", true, false).get_child_count(), Hud.TIP_MAX)


func test_settings_has_how_to_play_with_all_perks() -> void:
	var m = (load("res://scenes/menu.tscn") as PackedScene).instantiate()
	add_child(m)
	_nodes.append(m)
	await wait_physics_frames(2)
	m._settings_screen(3)
	await wait_physics_frames(2)
	var help: Control = m.find_child("HowToPlay", true, false)
	assert_not_null(help)
	assert_true(help.is_visible_in_tree(), "sekme 3 açılınca görünür")
	for k: String in PerkInfo.ORDER:
		assert_not_null(help.find_child("Perk_" + k, true, false), k)
	assert_not_null(m.find_child("PerkTipsToggle", true, false), "perk açıklaması ayarı")


func test_conn_status_texts() -> void:
	var cli := NetClient.new()
	var mesh := P2PMesh.new()
	mesh.link_factory = func(_s: int, _o: bool) -> NetLink: return null
	_nodes.append(cli)
	_nodes.append(mesh)
	cli.is_host = true
	cli.my_slot = 0
	var lobby := {"players": [{"slot": 0, "host": true}]}
	assert_eq(OnlineRoom.conn_status(mesh, cli, lobby)["kind"], "solo")
	lobby["players"].append({"slot": 1, "connected": true})
	assert_eq(OnlineRoom.conn_status(mesh, cli, lobby)["kind"], "pending")
	mesh.enabled = false
	assert_eq(OnlineRoom.conn_status(mesh, cli, lobby)["kind"], "relay")
