## Çevrimiçi profil fotoğrafı yardımcısı (T-68):
## Dosya seçici (web'de JavaScriptBridge <input type=file>, masaüstünde FileDialog),
## merkez kare kırpma, 96×96 küçültme, WebP/JPEG ≤ 12 KB sıkıştırma, user:// kalıcılığı ve gizleme ayarı.
class_name AvatarStore
extends RefCounted

const AVATAR_SIZE := 96
const MAX_BYTES := 12 * 1024        # 12288 bayt
const MAX_DECODE_BYTES := 16 * 1024 # sunucudan gelen en fazla ham boyut
const LOCAL_PATH := "user://avatar.bin"
const PREFS_PATH := "user://online_prefs.cfg"

const MAX_DIM := 256                # sunucu ile aynı üst sınır (MAX_AVATAR_DIM)
const WEBP_QUALITIES := [0.82, 0.72, 0.60, 0.48, 0.36, 0.24, 0.14]
const JPEG_QUALITIES := [0.82, 0.70, 0.55, 0.40, 0.25, 0.15]

## Web dosya seçici geri çağrısının GC ile toplanmaması için statik referans
static var _web_cb: Variant = null
static var _hide_others_loaded := false
static var _hide_others := false


# ---------------------------------------------------------------- tercih ("diğerlerini gizle")

static func hide_other_avatars(path := PREFS_PATH) -> bool:
	if not _hide_others_loaded:
		_hide_others_loaded = true
		var cfg := ConfigFile.new()
		if cfg.load(path) == OK:
			_hide_others = bool(cfg.get_value("online", "hide_other_avatars", false))
	return _hide_others


static func set_hide_other_avatars(on: bool, path := PREFS_PATH) -> void:
	_hide_others_loaded = true
	_hide_others = on
	var cfg := ConfigFile.new()
	cfg.load(path)
	cfg.set_value("online", "hide_other_avatars", on)
	cfg.save(path)


# ---------------------------------------------------------------- MIME / magic byte doğrulama

static func detect_mime(bytes: PackedByteArray) -> String:
	if bytes.size() < 12:
		return ""
	# WebP: RIFF....WEBP
	if bytes[0] == 0x52 and bytes[1] == 0x49 and bytes[2] == 0x46 and bytes[3] == 0x46 \
			and bytes[8] == 0x57 and bytes[9] == 0x45 and bytes[10] == 0x42 and bytes[11] == 0x50:
		return "image/webp"
	# JPEG: FF D8 FF
	if bytes[0] == 0xFF and bytes[1] == 0xD8 and bytes[2] == 0xFF:
		return "image/jpeg"
	# PNG: 89 50 4E 47 0D 0A 1A 0A
	if bytes[0] == 0x89 and bytes[1] == 0x50 and bytes[2] == 0x4E and bytes[3] == 0x47 \
			and bytes[4] == 0x0D and bytes[5] == 0x0A and bytes[6] == 0x1A and bytes[7] == 0x0A:
		return "image/png"
	return ""


static func is_valid_avatar_bytes(bytes: PackedByteArray, max_bytes := MAX_BYTES) -> bool:
	if bytes.is_empty() or bytes.size() > max_bytes:
		return false
	return detect_mime(bytes) != ""


# ---------------------------------------------------------------- kırpma + 96×96 + ≤12 KB kodlama

## Verilen görseli merkezden kare kırpar, 96×96'ya küçültür, WebP (veya JPEG) olarak ≤ 12 KB kodlar.
static func process_image(src: Image) -> PackedByteArray:
	if src == null or src.is_empty():
		return PackedByteArray()
	var img := src.duplicate() as Image
	if img.is_compressed():
		img.decompress()
	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)

	var w := img.get_width()
	var h := img.get_height()
	if w <= 0 or h <= 0:
		return PackedByteArray()

	var side := mini(w, h)
	var x0 := (w - side) / 2
	var y0 := (h - side) / 2
	var sq := img.get_region(Rect2i(x0, y0, side, side))
	if side != AVATAR_SIZE:
		sq.resize(AVATAR_SIZE, AVATAR_SIZE, Image.INTERPOLATE_LANCZOS)

	# Önce kayıplı WebP dene (daha küçük ve şeffaflık destekler)
	for q: float in WEBP_QUALITIES:
		var buf := sq.save_webp_to_buffer(true, q)
		if buf.size() > 0 and buf.size() <= MAX_BYTES:
			return buf

	# Yedek: JPEG (koyu arka plan üzerine RGB8)
	# Not: slim web şablonunda statik create çözülmüyor; create_empty() her yerde var.
	var rgb := Image.create_empty(AVATAR_SIZE, AVATAR_SIZE, false, Image.FORMAT_RGB8)
	rgb.fill(Color(0.08, 0.10, 0.15))
	rgb.blend_rect(sq, Rect2i(0, 0, AVATAR_SIZE, AVATAR_SIZE), Vector2i.ZERO)
	for q: float in JPEG_QUALITIES:
		var buf := rgb.save_jpg_to_buffer(q)
		if buf.size() > 0 and buf.size() <= MAX_BYTES:
			return buf

	return PackedByteArray()


## Ham dosya baytlarını (PNG/JPEG/WebP) okuyup 96×96 ≤ 12 KB avatara dönüştürür.
static func process_file_bytes(raw: PackedByteArray) -> PackedByteArray:
	var mime := detect_mime(raw)
	if mime.is_empty():
		return PackedByteArray()
	var img := Image.new()
	var err := ERR_FILE_UNRECOGNIZED
	match mime:
		"image/webp":
			err = img.load_webp_from_buffer(raw)
		"image/jpeg":
			err = img.load_jpg_from_buffer(raw)
		"image/png":
			err = img.load_png_from_buffer(raw)
	if err != OK:
		return PackedByteArray()
	return process_image(img)


static func load_from_file(path: String) -> PackedByteArray:
	if not FileAccess.file_exists(path):
		return PackedByteArray()
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return PackedByteArray()
	var raw := f.get_buffer(f.get_length())
	f.close()
	return process_file_bytes(raw)


## Sunucudan veya yerel dosyadan gelen baytları güvenli şekilde ImageTexture'a çözer.
## Başlıktan genişlik/yükseklik okur (PNG / JPEG / WebP). Bilinmiyor/bozuksa (-1, -1).
static func peek_dims(bytes: PackedByteArray) -> Vector2i:
	var unknown := Vector2i(-1, -1)
	var n := bytes.size()
	match detect_mime(bytes):
		"image/png":
			if n < 24:
				return unknown
			var w := (bytes[16] << 24) | (bytes[17] << 16) | (bytes[18] << 8) | bytes[19]
			var h := (bytes[20] << 24) | (bytes[21] << 16) | (bytes[22] << 8) | bytes[23]
			return Vector2i(w, h)
		"image/webp":
			if n < 30:
				return unknown
			var fourcc := bytes.slice(12, 16).get_string_from_ascii()
			if fourcc == "VP8X":
				var cw := 1 + (bytes[24] | (bytes[25] << 8) | (bytes[26] << 16))
				var ch := 1 + (bytes[27] | (bytes[28] << 8) | (bytes[29] << 16))
				return Vector2i(cw, ch)
			if fourcc == "VP8 ":
				var vw := (bytes[26] | (bytes[27] << 8)) & 0x3fff
				var vh := (bytes[28] | (bytes[29] << 8)) & 0x3fff
				return Vector2i(vw, vh)
			if fourcc == "VP8L" and bytes[20] == 0x2f:
				var b1 := bytes[21]
				var b2 := bytes[22]
				var b3 := bytes[23]
				var b4 := bytes[24]
				var lw := (b1 | ((b2 & 0x3f) << 8)) + 1
				var lh := (((b2 >> 6) | (b3 << 2) | ((b4 & 0x0f) << 10))) + 1
				return Vector2i(lw, lh)
			return unknown
		"image/jpeg":
			var i := 2
			while i + 9 < n:
				if bytes[i] != 0xFF:
					return unknown
				var m := bytes[i + 1]
				if m == 0xFF:
					i += 1
					continue
				if m >= 0xC0 and m <= 0xCF and m != 0xC4 and m != 0xC8 and m != 0xCC:
					var jh := (bytes[i + 5] << 8) | bytes[i + 6]
					var jw := (bytes[i + 7] << 8) | bytes[i + 8]
					return Vector2i(jw, jh)
				var seg := (bytes[i + 2] << 8) | bytes[i + 3]
				i += 2 + seg
			return unknown
	return unknown


static func decode_bytes(bytes: PackedByteArray) -> ImageTexture:
	if not is_valid_avatar_bytes(bytes, MAX_DECODE_BYTES):
		return null
	# Savunma derinliği: decode'dan ÖNCE başlıktaki boyutu oku (decompression bomb: küçük dosya, dev piksel).
	var hdr := peek_dims(bytes)
	if hdr.x <= 0 or hdr.y <= 0 or hdr.x > MAX_DIM or hdr.y > MAX_DIM:
		return null
	var img := Image.new()
	var err := ERR_FILE_UNRECOGNIZED
	match detect_mime(bytes):
		"image/webp":
			err = img.load_webp_from_buffer(bytes)
		"image/jpeg":
			err = img.load_jpg_from_buffer(bytes)
		"image/png":
			err = img.load_png_from_buffer(bytes)
	if err != OK or img.is_empty():
		return null
	if img.get_width() > MAX_DIM or img.get_height() > MAX_DIM:
		return null
	return ImageTexture.create_from_image(img)


static func decode_base64(b64: String) -> ImageTexture:
	var s := b64.strip_edges()
	if s.is_empty() or s.length() > 24000:
		return null
	var bytes := Marshalls.base64_to_raw(s)
	return decode_bytes(bytes)


# ---------------------------------------------------------------- user:// kalıcılığı

static func save_local_avatar(bytes: PackedByteArray, path := LOCAL_PATH) -> bool:
	if not is_valid_avatar_bytes(bytes, MAX_BYTES):
		return false
	var wf := FileAccess.open(path, FileAccess.WRITE)
	if wf == null:
		return false
	wf.store_buffer(bytes)
	wf.close()
	return true


static func load_local_avatar(path := LOCAL_PATH) -> PackedByteArray:
	if not FileAccess.file_exists(path):
		return PackedByteArray()
	var rf := FileAccess.open(path, FileAccess.READ)
	if rf == null:
		return PackedByteArray()
	var bytes := rf.get_buffer(rf.get_length())
	rf.close()
	return bytes if is_valid_avatar_bytes(bytes, MAX_BYTES) else PackedByteArray()


static func clear_local_avatar(path := LOCAL_PATH) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


static func local_avatar_base64(path := LOCAL_PATH) -> String:
	var bytes := load_local_avatar(path)
	return Marshalls.raw_to_base64(bytes) if not bytes.is_empty() else ""


static func local_avatar_texture(path := LOCAL_PATH) -> ImageTexture:
	var bytes := load_local_avatar(path)
	return decode_bytes(bytes) if not bytes.is_empty() else null


# ---------------------------------------------------------------- dosya seçici (Web + Masaüstü)

## Kullanıcıdan profil fotoğrafı seçmesini ister; seçilip 96×96 ≤12 KB işlenince on_picked(bytes) çağrılır.
static func pick_avatar(parent: Node, on_picked: Callable, on_error := Callable()) -> void:
	if OS.has_feature("web"):
		_pick_avatar_web(on_picked, on_error)
		return
	var dlg := FileDialog.new()
	dlg.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	dlg.access = FileDialog.ACCESS_FILESYSTEM
	dlg.title = "Profil Fotoğrafı Seç"
	dlg.filters = PackedStringArray(["*.png, *.jpg, *.jpeg, *.webp ; Görseller"])
	dlg.file_selected.connect(func(path: String) -> void:
		dlg.queue_free()
		var bytes := load_from_file(path)
		if bytes.is_empty():
			if on_error.is_valid():
				on_error.call("Görsel okunamadı veya 12 KB sınırına küçültülemedi.")
			return
		save_local_avatar(bytes)
		if on_picked.is_valid():
			on_picked.call(bytes))
	dlg.canceled.connect(func() -> void: dlg.queue_free())
	parent.add_child(dlg)
	dlg.popup_centered_ratio(0.65)


static func _pick_avatar_web(on_picked: Callable, on_error: Callable) -> void:
	_web_cb = JavaScriptBridge.create_callback(func(args: Array) -> void:
		if args.is_empty():
			return
		var b64 := str(args[0])
		if b64.is_empty() or b64.begins_with("ERR:"):
			if on_error.is_valid():
				on_error.call("Fotoğraf işlenemedi.")
			return
		var bytes := Marshalls.base64_to_raw(b64)
		if not is_valid_avatar_bytes(bytes, MAX_BYTES):
			# Tarayıcı farklı biçim döndürdüyse Godot tarafında yeniden işle
			bytes = process_file_bytes(bytes)
		if not is_valid_avatar_bytes(bytes, MAX_BYTES):
			if on_error.is_valid():
				on_error.call("Fotoğraf 12 KB sınırına sığmadı.")
			return
		save_local_avatar(bytes)
		if on_picked.is_valid():
			on_picked.call(bytes))
	var win := JavaScriptBridge.get_interface("window")
	if win == null:
		if on_error.is_valid():
			on_error.call("Tarayıcı dosya seçici kullanılamıyor.")
		return
	win.__gdgAvatarCb = _web_cb
	var js := """
(function() {
  var inp = document.createElement('input');
  inp.type = 'file';
  inp.accept = 'image/*';
  inp.onchange = function(ev) {
    var file = ev.target.files && ev.target.files[0];
    if (!file) return;
    var url = URL.createObjectURL(file);
    var img = new Image();
    img.onload = function() {
      URL.revokeObjectURL(url);
      var side = Math.min(img.width, img.height);
      var sx = Math.floor((img.width - side) / 2);
      var sy = Math.floor((img.height - side) / 2);
      var c = document.createElement('canvas');
      c.width = 96; c.height = 96;
      var ctx = c.getContext('2d');
      ctx.fillStyle = '#141926';
      ctx.fillRect(0, 0, 96, 96);
      ctx.drawImage(img, sx, sy, side, side, 0, 0, 96, 96);
      var formats = ['image/webp', 'image/jpeg'];
      var qs = [0.82, 0.70, 0.56, 0.42, 0.28, 0.16];
      var out = '';
      for (var fi = 0; fi < formats.length && !out; fi++) {
        for (var qi = 0; qi < qs.length; qi++) {
          var du = c.toDataURL(formats[fi], qs[qi]);
          var comma = du.indexOf(',');
          if (comma < 0) continue;
          var b64 = du.slice(comma + 1);
          var approxBytes = Math.floor(b64.length * 3 / 4);
          if (approxBytes > 0 && approxBytes <= 12288) {
            out = b64;
            break;
          }
        }
      }
      if (window.__gdgAvatarCb) window.__gdgAvatarCb(out || 'ERR:size');
    };
    img.onerror = function() {
      URL.revokeObjectURL(url);
      if (window.__gdgAvatarCb) window.__gdgAvatarCb('ERR:load');
    };
    img.src = url;
  };
  inp.click();
})();
"""
	JavaScriptBridge.eval(js, true)


# ---------------------------------------------------------------- UI rozeti yardımcısı

## Oyuncu fotoğrafı varsa (ve gizli değilse) onu, yoksa karakter rozetini (UiKit.badge) döndürür.
static func avatar_or_badge(slot: int, tex: Texture2D, size := 32, is_self := false) -> Control:
	if tex != null and (is_self or not hide_other_avatars()):
		var r := TextureRect.new()
		r.texture = tex
		r.custom_minimum_size = Vector2(size, size)
		r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		return r
	var b := UiKit.badge(slot % 4, size)
	if b != null:
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		return b
	var sp := Control.new()
	sp.custom_minimum_size = Vector2(size, size)
	return sp
