extends GutTest
## T-68: AvatarStore birim testleri (merkez kare kırpma, 96×96 küçültme, ≤12 KB kodlama,
## magic byte doğrulama, user:// kalıcılığı ve gizleme ayarı).

const TEST_AVATAR_PATH := "user://test_avatar_t68.bin"
const TEST_PREFS_PATH := "user://test_online_prefs_t68.cfg"


func after_each() -> void:
	AvatarStore.clear_local_avatar(TEST_AVATAR_PATH)
	AvatarStore.set_hide_other_avatars(false, TEST_PREFS_PATH)
	if FileAccess.file_exists(TEST_PREFS_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PREFS_PATH))


func test_center_crop_resize_96x96_and_under_12kb() -> void:
	# 240×120 görsel: sol ve sağ kenarlar kırmızı, merkez 120×120 kare mavi
	var img := Image.create(240, 120, false, Image.FORMAT_RGBA8)
	img.fill(Color(1, 0, 0, 1))
	for y in 120:
		for x in range(60, 180):
			img.set_pixel(x, y, Color(0, 0, 1, 1))

	var bytes := AvatarStore.process_image(img)
	assert_gt(bytes.size(), 0, "kodlanmış baytlar boş olmamalı")
	assert_lte(bytes.size(), AvatarStore.MAX_BYTES, "avatar ≤ 12 KB olmalı")
	var mime := AvatarStore.detect_mime(bytes)
	assert_true(mime == "image/webp" or mime == "image/jpeg", "biçim WebP veya JPEG olmalı: %s" % mime)

	var tex := AvatarStore.decode_bytes(bytes)
	assert_not_null(tex, "kodlanan avatar tekrar çözülebilmeli")
	var out_img := tex.get_image()
	assert_eq(out_img.get_width(), 96)
	assert_eq(out_img.get_height(), 96)
	# Merkez kırpıldığı için köşeler bile mavi olmalı (kırmızı kenarlar kırpıldı)
	var c := out_img.get_pixel(48, 48)
	assert_gt(c.b, 0.7, "merkez kare korunmalı")
	assert_lt(c.r, 0.3, "kenarlar kırpılmış olmalı")


func test_noisy_image_compresses_within_12kb() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 686868
	var img := Image.create(200, 200, false, Image.FORMAT_RGBA8)
	for y in 200:
		for x in 200:
			img.set_pixel(x, y, Color(rng.randf(), rng.randf(), rng.randf(), 1.0))
	var bytes := AvatarStore.process_image(img)
	assert_gt(bytes.size(), 0)
	assert_lte(bytes.size(), AvatarStore.MAX_BYTES, "yüksek entropili görsel bile kalite düşürerek ≤ 12 KB sığmalı")


func test_invalid_magic_bytes_rejected() -> void:
	var bad := "not an image payload at all!!".to_utf8_buffer()
	assert_eq(AvatarStore.detect_mime(bad), "")
	assert_false(AvatarStore.is_valid_avatar_bytes(bad))
	assert_null(AvatarStore.decode_bytes(bad))
	assert_null(AvatarStore.decode_base64(Marshalls.raw_to_base64(bad)))


func test_persistence_and_hide_others_setting() -> void:
	var img := Image.create(96, 96, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.2, 0.8, 0.3, 1.0))
	var bytes := AvatarStore.process_image(img)
	assert_true(AvatarStore.save_local_avatar(bytes, TEST_AVATAR_PATH))
	var loaded := AvatarStore.load_local_avatar(TEST_AVATAR_PATH)
	assert_eq(loaded, bytes, "user:// içinde saklanan avatar birebir okunmalı")
	assert_not_null(AvatarStore.local_avatar_texture(TEST_AVATAR_PATH))

	var tex := AvatarStore.decode_bytes(bytes)
	AvatarStore.set_hide_other_avatars(true, TEST_PREFS_PATH)
	assert_true(AvatarStore.hide_other_avatars(TEST_PREFS_PATH))
	# Kendi avatarı gizli ayarda bile görünür
	var self_ctl := AvatarStore.avatar_or_badge(0, tex, 32, true)
	assert_true(self_ctl is TextureRect and (self_ctl as TextureRect).texture == tex)
	self_ctl.free()
	# Başkasının avatarı gizli ayarda rozete düşer
	var other_ctl := AvatarStore.avatar_or_badge(1, tex, 32, false)
	assert_true(other_ctl is TextureRect and (other_ctl as TextureRect).texture != tex)
	other_ctl.free()


func test_fake_server_avatar_broadcast_late_join_remove_and_rate_limit() -> void:
	var srv := FakeServer.new()
	var info := srv.create_lobby({
		"name": "Avatar Odası",
		"visibility": "public",
		"listed": true,
		"max_players": 4,
		"arena": "hackathon",
		"fill_bots": true,
	})
	var lid := str(info["id"])

	var host := NetClient.new()
	host.fake_server = srv
	host.client_id = "av-host-1"
	host.set_player_name("EvSahibi")
	add_child(host)
	host.connect_lobby(lid, "", "", str(info["host_key"]))

	# Ev sahibi geçerli 96×96 avatar gönderir
	var img_h := Image.create(96, 96, false, Image.FORMAT_RGBA8)
	img_h.fill(Color(0.26, 0.52, 0.96, 1.0))
	var b64_h := Marshalls.raw_to_base64(AvatarStore.process_image(img_h))
	host.send_avatar(b64_h)
	assert_true(host.avatars.has(0), "ev sahibi kendi avatarını almalı")

	# Sonradan katılan misafir welcome hemen ardından ev sahibinin avatarını almalı
	var guest := NetClient.new()
	guest.fake_server = srv
	guest.client_id = "av-guest-2"
	guest.set_player_name("Misafir")
	var err_box := {"code": ""}
	guest.server_error.connect(func(c: String, _m: String) -> void: err_box["code"] = c)
	add_child(guest)
	guest.connect_lobby(lid)
	assert_true(guest.avatars.has(0), "sonradan katılan misafir mevcut ev sahibi avatarını almalı")

	# Bozuk magic byte -> err: bad_msg
	guest.send_raw(NetProtocol.msg_avatar(Marshalls.raw_to_base64("not an image".to_utf8_buffer())))
	assert_eq(str(err_box["code"]), "bad_msg")
	assert_false(host.avatars.has(1))

	# Geçerli misafir avatarı -> her iki tarafta görünür
	var img_g := Image.create(96, 96, false, Image.FORMAT_RGBA8)
	img_g.fill(Color(0.92, 0.26, 0.21, 1.0))
	var b64_g := Marshalls.raw_to_base64(AvatarStore.process_image(img_g))
	guest.send_avatar(b64_g)
	assert_true(host.avatars.has(1), "ev sahibi misafirin avatarını almalı")
	assert_true(guest.avatars.has(1), "misafir kendi avatarını almalı")

	# 10 sn içinde ikinci değişiklik -> err: rate ama bağlantı açık kalır
	err_box["code"] = ""
	guest.send_avatar(b64_g)
	assert_eq(str(err_box["code"]), "rate", "10 sn hız sınırı uygulanmalı")
	assert_true(guest.is_ws_open(), "avatar hız sınırında bağlantı kapanmamalı")

	# Hız sınırı kalkınca data: "" ile avatar kaldırılır
	srv.avatar_rate_limit_ms = 0
	guest.send_avatar("")
	assert_false(host.avatars.has(1), "kaldırılan avatar diğer taraftan silinmeli")
	assert_false(guest.avatars.has(1))

	# Maç sürerken avatar reddedilir
	host.send_start()
	err_box["code"] = ""
	guest.send_avatar(b64_g)
	assert_eq(str(err_box["code"]), "bad_msg", "maç sırasında avatar değişikliği reddedilmeli")

	host.free()
	guest.free()


func test_peek_dims_reads_png_header_and_rejects_oversized_before_decode() -> void:
	var small := Image.create(96, 96, false, Image.FORMAT_RGBA8)
	var png_small := small.save_png_to_buffer()
	assert_eq(AvatarStore.peek_dims(png_small), Vector2i(96, 96))
	assert_not_null(AvatarStore.decode_bytes(png_small), "96x96 PNG kabul edilmeli")
	# 300x10: küçük dosya ama sınır dışı boyut — decode'a girmeden reddedilmeli
	var wide := Image.create(300, 10, false, Image.FORMAT_RGBA8)
	var png_wide := wide.save_png_to_buffer()
	assert_eq(AvatarStore.peek_dims(png_wide), Vector2i(300, 10))
	assert_null(AvatarStore.decode_bytes(png_wide), "256 px üstü PNG reddedilmeli")


func test_peek_dims_unknown_for_garbage() -> void:
	var junk := PackedByteArray([1, 2, 3, 4, 5, 6, 7, 8, 9, 10])
	assert_eq(AvatarStore.peek_dims(junk), Vector2i(-1, -1))


## Slim web şablonunda Image.create() yok (statik çağrı çözülemez → betik derlenmez, tüm AvatarStore çağrıları null döner).
func test_no_image_create_in_web_incompatible_scripts() -> void:
	for path in ["res://scripts/net/avatar_store.gd"]:
		var src := FileAccess.get_file_as_string(path)
		assert_false(src.contains("Image.create("), "%s Image.create() kullanmamalı (create_empty)" % path)
