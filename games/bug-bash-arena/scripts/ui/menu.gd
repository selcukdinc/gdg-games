## Ana menü sahnesi: canlı dönen 3D arena arka planı, animasyonlu logo, GDG 4 renk vurgulu
## ekranlar, 2x2 kartlı lobi (< > düğmeli), sekmeli ayarlar ve sürüm etiketi.
## Tamamı klavye (ok/Enter/Esc), gamepad (D-pad, A, B), fare ve dokunmatikle gezilir.
extends Control

const TOUCH2_OPTION := "Dokunmatik 2"
const SLOT_OPTIONS := ["Kapalı", "Klavye 1 (WASD)", "Klavye 2 (Oklar)", "Gamepad", "Bot · Kolay", "Bot · Orta", "Bot · Zor"]
const SLOT_NAMES := ["Mavi", "Kırmızı", "Sarı", "Yeşil"]
const CHAR_MODELS := ["chr_blue", "chr_red", "chr_yellow", "chr_green"]
const TOUCH_SIZES := ["Küçük", "Orta (Önerilen)", "Büyük"]
const DEV_URL := "https://github.com/selcukdinc"
const ANTIGRAVITY_URL := "https://antigravity.google"
const CLAUDE_URL := "https://claude.ai"

var _content: Control
var _footer: Control
var _back: Callable = Callable()
var _slot_rows: Array = []
var _slot_tags: Array = []
var _start_btn: Button
var _slot_hint: Label
var _screen := ""
var _bg_cam: Camera3D
var _orbit_angle := 0.35


func _ready() -> void:
	theme = UiKit.theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build_background()
	_content = Control.new()
	_content.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_content)
	_build_footer()
	MatchSetup.ensure()
	Audio.music("mus_menu")
	_main_screen()


func _build_background() -> void:
	var fallback := ColorRect.new()
	fallback.color = Color(0.06, 0.08, 0.13)
	fallback.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(fallback)

	# Gerçek 3D dönen arena arka planı (headless GUT testlerinde atlanır)
	if DisplayServer.get_name() != "headless":
		var is_mobile := DisplayServer.is_touchscreen_available() or UiKit.viewport_size(self).x < 960.0
		var svc := SubViewportContainer.new()
		svc.set_anchors_preset(Control.PRESET_FULL_RECT)
		svc.stretch = true
		svc.stretch_shrink = 2 if is_mobile else 1
		svc.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(svc)

		var vp := SubViewport.new()
		vp.own_world_3d = true
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		vp.msaa_3d = Viewport.MSAA_DISABLED if is_mobile else Viewport.MSAA_2X
		svc.add_child(vp)

		var arena := Assets.arena("arn_hackathon")
		vp.add_child(arena)

		# Yumuşak ön dolgu ışığı: karakterler ve masa canlı/renkli okunsun
		var fill := DirectionalLight3D.new()
		fill.light_color = Color("#FFF4E0")
		fill.light_energy = 0.42
		fill.shadow_enabled = false
		fill.rotation_degrees = Vector3(-32.0, 22.0, 0.0)
		vp.add_child(fill)

		# 4 karakter menü kartının iki yanında ön planda canlı görünür
		var spots := [
			Vector3(-4.7, 0.0, 2.5),
			Vector3(4.7, 0.0, 2.5),
			Vector3(-4.9, 0.0, -1.5),
			Vector3(4.9, 0.0, -1.5),
		]
		for i in 4:
			var ch := Assets.model(CHAR_MODELS[i])
			ch.position = spots[i]
			ch.scale = Vector3.ONE * 1.55
			ch.look_at_from_position(spots[i], Vector3(0.0, 0.0, 5.5), Vector3.UP)
			ch.rotate_y(PI)
			vp.add_child(ch)
			var ap := ch.get_node_or_null("AnimationPlayer") as AnimationPlayer
			if ap and ap.has_animation("idle"):
				ap.get_animation("idle").loop_mode = Animation.LOOP_LINEAR
				ap.play("idle")

		_bg_cam = Camera3D.new()
		_bg_cam.fov = 44.0
		_bg_cam.current = true
		vp.add_child(_bg_cam)
		_update_orbit_camera()

	# Hafif sıcak-koyu perde (arenayı karartmadan UI kontrastını korur)
	var scrim := ColorRect.new()
	scrim.color = Color(0.05, 0.07, 0.12, 0.18)
	scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(scrim)


func _update_orbit_camera() -> void:
	if _bg_cam == null or not is_instance_valid(_bg_cam):
		return
	var r := 12.6
	var cx := sin(_orbit_angle) * r
	var cz := cos(_orbit_angle) * r
	_bg_cam.look_at_from_position(Vector3(cx, 7.2, cz), Vector3(0.0, 0.55, 0.4), Vector3.UP)


func _build_footer() -> void:
	_footer = Control.new()
	_footer.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_footer.custom_minimum_size = Vector2(0, 48)
	_footer.offset_top = -48
	_footer.offset_bottom = -8
	_footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_footer)

	var left_pill := PanelContainer.new()
	left_pill.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	left_pill.offset_left = 12
	left_pill.offset_bottom = -4
	left_pill.grow_vertical = Control.GROW_DIRECTION_BEGIN
	left_pill.add_theme_stylebox_override("panel", UiKit.box_style(Color(0.07, 0.09, 0.14, 0.82), Color(1, 1, 1, 0.14), 1, 10, 10, 5))
	var narrow := UiKit.viewport_size(self).x < 520.0
	var note := UiKit.text("GDG on Campus" if narrow else "GDG on Campus topluluk projesi", 18, Color(0.84, 0.89, 0.97))
	note.autowrap_mode = TextServer.AUTOWRAP_OFF
	left_pill.add_child(note)
	_footer.add_child(left_pill)

	var ver_pill := PanelContainer.new()
	ver_pill.name = "VersionBadge"
	ver_pill.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	ver_pill.offset_right = -12
	ver_pill.offset_bottom = -4
	ver_pill.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	ver_pill.grow_vertical = Control.GROW_DIRECTION_BEGIN
	ver_pill.add_theme_stylebox_override("panel", UiKit.box_style(Color(0.07, 0.09, 0.14, 0.88), UiKit.ACCENT, 2, 10, 12, 5))
	var ver := UiKit.text(UiKit.version_text(), 18, Color("#8AB4F8"))
	ver.autowrap_mode = TextServer.AUTOWRAP_OFF
	ver_pill.add_child(ver)
	_footer.add_child(ver_pill)


func current_screen() -> String:
	return _screen


func _clear(screen: String, back: Callable) -> void:
	_screen = screen
	_back = back
	_slot_rows = []
	_slot_tags = []
	for c in _content.get_children():
		_content.remove_child(c)   # hemen çıkar: odak eski düğmelere gitmesin
		c.queue_free()
	if _footer:
		_footer.visible = (screen == "main")


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and _back.is_valid():
		Audio.ui_back()
		_back.call()
		get_viewport().set_input_as_handled()


func _focus() -> void:
	UiKit.focus_first(_content)


func _header(col: Control, text: String, sub := "") -> void:
	col.add_child(UiKit.title(text, 40))
	if sub != "":
		var s := UiKit.text(sub, 18, Color(0.72, 0.78, 0.88))
		s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col.add_child(s)


const GUIDE_MODES := [
	{"key": "mode_adventure", "title": "Macera Modu (Prosedürel Zindan)", "badge": "v3.0 Yeni · 21×17 Zindan + 4 Olay", "color": Color("#FFD54F"),
		"desc": "Her maçta farklı prosedürel zindan (Koridor Zindanı, Odalı Labirent, Mağara) ve yakın takip kamerası! Gizli Terminaller (E), Arena Kralı Aracı (radar + uzak bomba fırlatma), Gezgin Rogue Bug ve Kısa Devre Kapıları ayrı ayrı açılıp kapatılabilir."},
	{"key": "mode_blackout", "title": "Elektrik Kesintisi", "badge": "Kısıtlı Görüş + Akustik Ses", "color": Color("#42A5F5"),
		"desc": "Arena zifiri karanlığa gömülür; çoklu ekranda (LAN/Online) yalnızca kendi fenerinin aydınlattığı alanı görürsün. Uzak patlamalar görünmez; kutular varken boğuk, kutular kırıldıkça net duyulur!"},
	{"key": "mode_memory_leak", "title": "Bellek Sızıntısı", "badge": "Çöken Zemin", "color": Color("#EA4335"),
		"desc": "Rastgele kareler önce kırmızı yanıp sönerek uyarır, ardından kısa süreliğine boşluğa/lava/buza açılır. Üzerinde kalan veya basan oyuncu kalkanı olsa bile düşerek elenir!"},
	{"key": "mode_ddos_storm", "title": "DDoS Fırtınası", "badge": "Bomba Yağmuru", "color": Color("#F9AB00"),
		"desc": "Kutuların yarısından fazlası patladığında duvar daralmasından önce gökten uyarı halkalarıyla rastgele aktif bombalar yağar — kaosu ve zincir patlamaları zirveye taşır."},
	{"key": "mode_sudden_death", "title": "Duvar Daralması", "badge": "Sudden Death", "color": Color("#FF7043"),
		"desc": "Turun son 30 saniyesinde ağır sunucu kasaları dıştan içe sarmal olarak iner ve arenayı daraltır. Lobi ayarından istenirse kapatılabilir."},
	{"key": "mode_overclock", "title": "Overclock", "badge": "Hızlı Başlangıç", "color": Color("#00E5FF"),
		"desc": "Tüm oyuncular maça ekstra hız, 2 bomba kapasitesi ve 2 menzil ile başlar — ilk saniyeden itibaren yüksek tempolu mücadele!"},
	{"key": "mode_loot_fiesta", "title": "Kaos Kutuları", "badge": "%80 Güçlendirme", "color": Color("#AB47BC"),
		"desc": "Kırılan neredeyse her kutudan güçlendirme düşer (Menzil, Çoklu Bomba, Hız, Tekme, Firewall Kalkanı, Uzaktan Patlatma, Ters Kontrol)."},
	{"key": "feature_combat", "title": "Harita Şekilleri, Kutu Koruması & Kalkanlar", "badge": "Temel Mekanik · 5 Şekil", "color": Color("#34A853"),
		"desc": "Her tema 5 farklı harita şekliyle oynanabilir (Klasik, Merkez Meydan, Labirent, Dört Ada, Rastgele). Kırılan kutu patlamayı emer ve arkasındaki oyuncuyu korur."},
]


## 12 karelik yatay WebP animasyon şeridini oyun içi menüde akıcı GIF gibi oynatır.
class AnimatedStripRect extends TextureRect:
	var _atlas: AtlasTexture
	var _frames: int = 12
	var _fw: float = 260.0
	var _fh: float = 160.0
	var _fps: float = 8.0
	var _t: float = 0.0
	var _idx: int = 0

	func setup(path: String, frames := 12, fps := 8.0) -> void:
		_frames = maxi(1, frames)
		_fps = fps
		var base := UiKit.tex(path)
		if base == null:
			return
		var sz := base.get_size()
		_fw = sz.x / float(_frames)
		_fh = sz.y
		_atlas = AtlasTexture.new()
		_atlas.atlas = base
		_atlas.region = Rect2(0.0, 0.0, _fw, _fh)
		texture = _atlas
		expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED

	func _process(delta: float) -> void:
		if _atlas == null or Settings.reduced_fx:
			return
		_t += delta
		var nxt := int(_t * _fps) % _frames
		if nxt != _idx:
			_idx = nxt
			_atlas.region = Rect2(float(_idx) * _fw, 0.0, _fw, _fh)


# ---------------------------------------------------------------- ana menü

func _main_screen() -> void:
	_clear("main", Callable())
	var compact := UiKit.is_compact(self)
	var col := UiKit.column(_content, 470)

	var logo_h := 88 if compact else 102
	var logo_node := UiKit.logo("MERGE CONFLICT", logo_h)
	col.add_child(logo_node)
	if not Settings.reduced_fx and DisplayServer.get_name() != "headless":
		logo_node.scale = Vector2(0.88, 0.88)
		logo_node.modulate.a = 0.0
		var tw := logo_node.create_tween().set_parallel(true)
		tw.tween_property(logo_node, "scale", Vector2.ONE, 0.30).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(logo_node, "modulate:a", 1.0, 0.24)
	var sub := UiKit.text("v3.0 · Macera Modu · Prosedürel Haritalar · 4 Maskot", 14 if compact else 15, Color(0.78, 0.85, 0.95))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(sub)

	# 1. Satır: Ana eylem düğmeleri (yan yana 2 dengeli buton)
	var play_row := HBoxContainer.new()
	play_row.add_theme_constant_override("separation", 10)
	col.add_child(play_row)
	var play_btn := UiKit.button("Oyna", _mode_screen, true)
	play_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	play_btn.custom_minimum_size = Vector2(0, 48)
	play_btn.add_theme_font_size_override("font_size", 18 if compact else 20)
	var online_btn := UiKit.button("Çevrimiçi / LAN", func() -> void: get_tree().change_scene_to_file("res://scenes/online.tscn"), true)
	online_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	online_btn.custom_minimum_size = Vector2(0, 48)
	online_btn.add_theme_font_size_override("font_size", 18 if compact else 20)
	play_row.add_child(play_btn)
	play_row.add_child(online_btn)

	# 2. Satır: Doğrudan Ana Menüden Animasyonlu Modlar & Nasıl Oynanır Rehberi
	var guide_btn := UiKit.button("Nasıl Oynanır · Modlar & Güçlendirmeler", func() -> void: _guide_screen(0))
	guide_btn.custom_minimum_size = Vector2(0, 44)
	guide_btn.add_theme_font_size_override("font_size", 15 if compact else 17)
	col.add_child(guide_btn)

	# 3. Satır: Kompakt 3'lü yardımcı düğmeler
	var util_row := HBoxContainer.new()
	util_row.add_theme_constant_override("separation", 8)
	col.add_child(util_row)
	for pair in [["Ayarlar", _settings_screen], ["Kontroller", _controls_screen], ["Hakkında", _about_screen]]:
		var ub := UiKit.button(str(pair[0]), pair[1])
		ub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ub.custom_minimum_size = Vector2(0, 42)
		ub.add_theme_font_size_override("font_size", 14 if compact else 16)
		util_row.add_child(ub)

	UiKit.fade_in(_content)
	_focus()


# ---------------------------------------------------------------- animasyonlu rehber (ana menüden)

func _guide_screen(tab := 0) -> void:
	_clear("guide", _main_screen)
	var col := UiKit.column(_content, 680)
	_header(col, "Nasıl Oynanır & Modlar", "Animasyonlu mod önizlemeleri, tüm güçlendirmeler ve kontroller")

	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	col.add_child(tabs)
	var panels: Array[Control] = []

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size = Vector2(0, clampf(UiKit.viewport_size(self).y - 250.0, 220.0, 460.0))
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)

	var host := VBoxContainer.new()
	host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(host)

	# Sekme 0: Animasyonlu Oyun Modları
	var tab_modes := VBoxContainer.new()
	tab_modes.add_theme_constant_override("separation", 10)
	for m: Dictionary in GUIDE_MODES:
		tab_modes.add_child(_guide_mode_card(m))
	host.add_child(tab_modes)
	panels.append(tab_modes)

	# Sekme 1: Tüm Güçlendirmeler (Perks)
	var tab_perks := VBoxContainer.new()
	tab_perks.add_theme_constant_override("separation", 8)
	for kind: String in PerkInfo.ORDER:
		tab_perks.add_child(_perk_row(kind))
	host.add_child(tab_perks)
	panels.append(tab_perks)

	# Sekme 2: Kontroller
	var tab_ctrl := VBoxContainer.new()
	tab_ctrl.add_theme_constant_override("separation", 8)
	for row_pair in [
		["Oyuncu 1 (Klavye)", "WASD (hareket) · Boşluk (bomba) · E (Deploy / Terminal Hack / Mech Bomba Fırlat)"],
		["Oyuncu 2 (Klavye)", "Ok tuşları (hareket) · Enter (bomba) · Sağ Shift (Aksiyon / Terminal / Mech)"],
		["Gamepad (P1–P4)", "Sol çubuk / D-Pad (hareket) · A (bomba) · B (Aksiyon / Terminal / Mech)"],
		["Telefon / Tablet", "Sol joystick (hareket) · Sağda Bomba & Aksiyon düğmeleri"],
	]:
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", UiKit.box_style(Color(0.09, 0.11, 0.18, 0.9), Color(1, 1, 1, 0.14), 1, 10, 12, 8))
		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 2)
		card.add_child(cv)
		cv.add_child(UiKit.text(str(row_pair[0]), 18, Color("#8AB4F8")))
		cv.add_child(UiKit.text(str(row_pair[1]), 16, Color(0.86, 0.90, 0.96)))
		tab_ctrl.add_child(card)
	host.add_child(tab_ctrl)
	panels.append(tab_ctrl)

	var tab_btns: Array[Button] = []
	var select_tab := func(idx: int) -> void:
		for i in panels.size():
			panels[i].visible = (i == idx)
			if i < tab_btns.size():
				tab_btns[i].modulate = Color(1.0, 1.0, 1.0) if i == idx else Color(0.70, 0.76, 0.86)

	for pair in [[0, "Modlar (Animasyonlu)"], [1, "Güçlendirmeler"], [2, "Kontroller"]]:
		var idx: int = pair[0]
		var tb := UiKit.button(str(pair[1]), func() -> void: select_tab.call(idx), idx == tab)
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.custom_minimum_size = Vector2(0, 44)
		tb.add_theme_font_size_override("font_size", 16)
		tabs.add_child(tb)
		tab_btns.append(tb)

	select_tab.call(clampi(tab, 0, panels.size() - 1))
	col.add_child(UiKit.button("Geri", _main_screen))
	UiKit.fade_in(_content)
	_focus()


func _guide_mode_card(m: Dictionary) -> PanelContainer:
	var accent: Color = m["color"]
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UiKit.box_style(Color(0.08, 0.10, 0.16, 0.94), accent, 2, 12, 12, 10))
	var compact := UiKit.is_compact(self)
	var box: BoxContainer = VBoxContainer.new() if compact else HBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	card.add_child(box)

	var anim := AnimatedStripRect.new()
	anim.setup("res://assets/ui/modes/%s.webp" % str(m["key"]), 12, 8.0)
	anim.custom_minimum_size = Vector2(210, 130) if not compact else Vector2(0, 150)
	anim.size_flags_horizontal = Control.SIZE_EXPAND_FILL if compact else Control.SIZE_SHRINK_CENTER
	anim.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.add_child(anim)

	var tv := VBoxContainer.new()
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.add_theme_constant_override("separation", 4)
	box.add_child(tv)
	tv.add_child(UiKit.text(str(m["badge"]).to_upper(), 13, accent.lightened(0.25)))
	tv.add_child(UiKit.text(str(m["title"]), 20, Color.WHITE))
	tv.add_child(UiKit.text(str(m["desc"]), 16, Color(0.84, 0.88, 0.96)))
	return card


# ---------------------------------------------------------------- mod

func _mode_screen() -> void:
	_clear("mode", _main_screen)
	var col := UiKit.column(_content, 520)
	_header(col, "Oyun Modu", "Tek başına botlara karşı ya da aynı ekranda arkadaşlarınla oyna")
	col.add_child(UiKit.button("Botlara karşı (1 oyuncu + 3 bot)", func() -> void:
		MatchSetup.preset_vs_bots()
		_slots_screen(), true))
	col.add_child(UiKit.button("Yerel çok oyunculu (2–4 oyuncu)", func() -> void:
		MatchSetup.preset_local()
		_slots_screen()))
	col.add_child(UiKit.button("Geri", _main_screen))
	UiKit.fade_in(_content)
	_focus()


# ---------------------------------------------------------------- slotlar (lobi)

func _device_tag(s: Dictionary) -> String:
	match s["kind"]:
		MatchSetup.Kind.OFF: return "Kapalı"
		MatchSetup.Kind.KEYBOARD1: return "Dokunmatik" if MatchSetup.touch_mode() else "Klavye · WASD"
		MatchSetup.Kind.KEYBOARD2: return "Klavye · Oklar"
		MatchSetup.Kind.TOUCH2: return "Dokunmatik 2"
		MatchSetup.Kind.PAD:
			return "Gamepad #%d" % (int(s["device"]) + 1) if int(s["device"]) >= 0 else "Gamepad · A'ya bas"
		_:
			var lv: String = ["Kolay", "Orta", "Zor"][clampi(int(s["level"]), 0, 2)]
			return "Bot · %s" % lv


func _slots_screen() -> void:
	_clear("slots", _mode_screen)
	var portrait := UiKit.is_portrait(self)
	var col := UiKit.column(_content, 980 if portrait else 860)
	_header(col, "Yerel Lobi", "Kartlardaki < > düğmeleriyle seç · Gamepad için A'ya bas")

	var grid := GridContainer.new()
	grid.columns = 1 if portrait else 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 10)
	col.add_child(grid)

	for i in 4:
		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel", UiKit.box_style(
			UiKit.BG_CARD, UiKit.GDG_COLORS[i] * Color(1, 1, 1, 0.75), 2, 14, 14, 10))
		grid.add_child(card)

		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 8)
		card.add_child(cv)

		# Üst satır: portre + renk adı + cihaz etiketi
		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 10)
		cv.add_child(top)
		var badge := UiKit.badge(i, 48)
		if badge:
			top.add_child(badge)
		var title_col := VBoxContainer.new()
		title_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title_col.add_theme_constant_override("separation", 2)
		top.add_child(title_col)
		var nm := UiKit.text("Oyuncu %d · %s" % [i + 1, SLOT_NAMES[i]], 19, UiKit.GDG_COLORS[i].lightened(0.2))
		title_col.add_child(nm)
		var tag := UiKit.text("", 18, Color(0.76, 0.82, 0.92))
		title_col.add_child(tag)
		_slot_tags.append(tag)

		# Alt satır: <  [CycleRow]  > (≥ 48 px dokunmatik dostu)
		var ctrl := HBoxContainer.new()
		ctrl.add_theme_constant_override("separation", 8)
		cv.add_child(ctrl)

		var row := UiKit.CycleRow.new("", _row_labels(i), 0)
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.custom_minimum_size = Vector2(150, 50)
		row.changed.connect(_on_slot_changed.bind(i))

		var prev_btn := UiKit.small_button("<", func() -> void: row.step(-1), 48, 50)
		var next_btn := UiKit.small_button(">", func() -> void: row.step(1), 48, 50)
		ctrl.add_child(prev_btn)
		ctrl.add_child(row)
		ctrl.add_child(next_btn)
		_slot_rows.append(row)

	# Arena Teması (< Tema >)
	var arena_keys: Array = MatchSetup.ARENAS.keys()
	var arena_bar := HBoxContainer.new()
	arena_bar.add_theme_constant_override("separation", 8)
	col.add_child(arena_bar)
	var arena_row := UiKit.CycleRow.new("Tema", MatchSetup.ARENAS.values(), maxi(0, arena_keys.find(MatchSetup.arena)))
	arena_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	arena_row.custom_minimum_size = Vector2(160, 46)
	arena_row.changed.connect(func(idx: int) -> void: MatchSetup.arena = arena_keys[idx])
	arena_bar.add_child(UiKit.small_button("<", func() -> void: arena_row.step(-1), 48, 46))
	arena_bar.add_child(arena_row)
	arena_bar.add_child(UiKit.small_button(">", func() -> void: arena_row.step(1), 48, 46))

	# v3.0 Oyun Türü (Klasik Arena vs Macera Modu) & Harita Şekli (temadan bağımsız!)
	var adv_on := bool(MatchSetup.modifiers.get("adventure", false))
	var mode_bar := HBoxContainer.new()
	mode_bar.add_theme_constant_override("separation", 8)
	col.add_child(mode_bar)
	var mode_row := UiKit.CycleRow.new("Oyun Türü", ["Klasik Arena", "Macera Modu (Zindan)"], 1 if adv_on else 0)
	mode_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mode_row.custom_minimum_size = Vector2(160, 46)
	mode_bar.add_child(UiKit.small_button("<", func() -> void: mode_row.step(-1), 48, 46))
	mode_bar.add_child(mode_row)
	mode_bar.add_child(UiKit.small_button(">", func() -> void: mode_row.step(1), 48, 46))

	var lay_bar := HBoxContainer.new()
	lay_bar.add_theme_constant_override("separation", 8)
	col.add_child(lay_bar)
	var lay_dict := MatchSetup.ADVENTURE_LAYOUTS if adv_on else MatchSetup.NORMAL_LAYOUTS
	var lay_keys: Array = lay_dict.keys()
	var cur_lay := str(MatchSetup.modifiers.get("layout", "dungeon_corridors" if adv_on else "classic"))
	var lay_row := UiKit.CycleRow.new("Harita Şekli", lay_dict.values(), maxi(0, lay_keys.find(cur_lay)))
	lay_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lay_row.custom_minimum_size = Vector2(160, 46)
	lay_row.changed.connect(func(idx: int) -> void:
		var d := MatchSetup.ADVENTURE_LAYOUTS if bool(MatchSetup.modifiers.get("adventure", false)) else MatchSetup.NORMAL_LAYOUTS
		var ks: Array = d.keys()
		MatchSetup.modifiers["layout"] = str(ks[clampi(idx, 0, ks.size() - 1)]))
	lay_bar.add_child(UiKit.small_button("<", func() -> void: lay_row.step(-1), 48, 46))
	lay_bar.add_child(lay_row)
	lay_bar.add_child(UiKit.small_button(">", func() -> void: lay_row.step(1), 48, 46))

	# v2.0 + v3.0 Kombinlenebilir oyun modları
	var mod_lbl := UiKit.text("Oyun Modları (kombinlenebilir)", 15, Color(0.78, 0.84, 0.92))
	mod_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(mod_lbl)
	var mod_grid := GridContainer.new()
	mod_grid.columns = 2
	mod_grid.add_theme_constant_override("h_separation", 8)
	mod_grid.add_theme_constant_override("v_separation", 6)
	col.add_child(mod_grid)
	var mod_checks_local: Dictionary = {}
	for mod_key: String in MatchSetup.MODIFIER_ORDER:
		var meta: Dictionary = MatchSetup.MODIFIER_META[mod_key]
		var chk := CheckButton.new()
		chk.text = str(meta["name"])
		chk.tooltip_text = str(meta["short"])
		chk.button_pressed = bool(MatchSetup.modifiers.get(mod_key, mod_key == "sudden_death"))
		chk.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		chk.add_theme_font_size_override("font_size", 14)
		chk.toggled.connect(func(on: bool) -> void:
			Audio.ui_select()
			MatchSetup.modifiers[mod_key] = on)
		mod_grid.add_child(chk)
		mod_checks_local[mod_key] = chk

	# Macera Olayları (genel aç/kapa + 4 alt olay aç/kapa)
	var adv_ev_box := VBoxContainer.new()
	adv_ev_box.visible = adv_on
	adv_ev_box.add_theme_constant_override("separation", 4)
	col.add_child(adv_ev_box)
	var adv_master := CheckButton.new()
	adv_master.text = "Macera Olayları (Genel Aç/Kapa)"
	adv_master.button_pressed = bool(MatchSetup.modifiers.get("adv_events", true))
	adv_master.add_theme_font_size_override("font_size", 15)
	adv_ev_box.add_child(adv_master)
	var adv_sub_grid := GridContainer.new()
	adv_sub_grid.columns = 2
	adv_sub_grid.visible = adv_master.button_pressed
	adv_sub_grid.add_theme_constant_override("h_separation", 8)
	adv_sub_grid.add_theme_constant_override("v_separation", 4)
	adv_ev_box.add_child(adv_sub_grid)
	adv_master.toggled.connect(func(on: bool) -> void:
		Audio.ui_select()
		MatchSetup.modifiers["adv_events"] = on
		adv_sub_grid.visible = on)
	for ek: String in MatchSetup.ADV_EVENT_ORDER:
		var emeta: Dictionary = MatchSetup.ADV_EVENT_META[ek]
		var echk := CheckButton.new()
		echk.text = str(emeta["name"])
		echk.tooltip_text = str(emeta["short"])
		echk.button_pressed = bool(MatchSetup.modifiers.get(ek, true))
		echk.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		echk.add_theme_font_size_override("font_size", 13)
		echk.toggled.connect(func(on: bool) -> void:
			Audio.ui_select()
			MatchSetup.modifiers[ek] = on)
		adv_sub_grid.add_child(echk)

	mode_row.changed.connect(func(idx: int) -> void:
		var is_adv := (idx == 1)
		MatchSetup.modifiers["adventure"] = is_adv
		adv_ev_box.visible = is_adv
		var nd := MatchSetup.ADVENTURE_LAYOUTS if is_adv else MatchSetup.NORMAL_LAYOUTS
		var nks: Array = nd.keys()
		MatchSetup.modifiers["layout"] = str(nks[0])
		lay_row.set_options(nd.values(), 0)
		if is_adv:
			# Macera modunda Elektrik Kesintisi önerilen varsayılan olarak açılır (isteğe bağlı kapatılabilir)
			MatchSetup.modifiers["blackout"] = true
			if mod_checks_local.has("blackout"):
				(mod_checks_local["blackout"] as CheckButton).button_pressed = true)

	_slot_hint = UiKit.text("", 18, Color(1.0, 0.62, 0.42))
	_slot_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_slot_hint)

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 10)
	col.add_child(actions)
	var back_btn := UiKit.button("Geri", _mode_screen)
	back_btn.custom_minimum_size = Vector2(110, 52)
	back_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_start_btn = UiKit.button("Maçı Başlat", _start_match, true)
	_start_btn.custom_minimum_size = Vector2(170, 52)
	_start_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(back_btn)
	actions.add_child(_start_btn)

	_sync_rows()
	UiKit.fade_in(_content)
	_focus()


func _option_index(s: Dictionary) -> int:
	match s["kind"]:
		MatchSetup.Kind.OFF: return 0
		MatchSetup.Kind.KEYBOARD1: return 1
		MatchSetup.Kind.KEYBOARD2: return 2
		MatchSetup.Kind.PAD: return 3
		MatchSetup.Kind.TOUCH2: return 7
		_: return 4 + int(s["level"])


func _on_slot_changed(idx: int, slot: int) -> void:
	var kind: int = [MatchSetup.Kind.OFF, MatchSetup.Kind.KEYBOARD1, MatchSetup.Kind.KEYBOARD2, MatchSetup.Kind.PAD,
		MatchSetup.Kind.BOT, MatchSetup.Kind.BOT, MatchSetup.Kind.BOT, MatchSetup.Kind.TOUCH2][idx]
	var level := maxi(0, idx - 4)
	# Klavye tek slotta olabilir: başka slottaysa oradan alınır
	if kind == MatchSetup.Kind.KEYBOARD1 or kind == MatchSetup.Kind.KEYBOARD2 or kind == MatchSetup.Kind.TOUCH2:
		for j in 4:
			if j != slot and MatchSetup.slots[j]["kind"] == kind:
				MatchSetup.slots[j] = MatchSetup.slot(MatchSetup.Kind.OFF)
	MatchSetup.slots[slot] = MatchSetup.slot(kind, level, -1)
	_sync_rows()


func _row_labels(i: int) -> Array:
	var labels := SLOT_OPTIONS.duplicate()
	if MatchSetup.touch_mode():
		labels[1] = "Dokunmatik"
	if MatchSetup.tablet_mode() or MatchSetup.slots[i]["kind"] == MatchSetup.Kind.TOUCH2:
		labels.append(TOUCH2_OPTION)
	var s: Dictionary = MatchSetup.slots[i]
	if s["kind"] == MatchSetup.Kind.PAD:
		labels[3] = MatchSetup.label(s)
	return labels


func _sync_rows() -> void:
	for i in _slot_rows.size():
		_slot_rows[i].set_options(_row_labels(i), _option_index(MatchSetup.slots[i]))
		if i < _slot_tags.size():
			(_slot_tags[i] as Label).text = _device_tag(MatchSetup.slots[i])
	var n := MatchSetup.active().size()
	_start_btn.disabled = n < 2
	_slot_hint.text = "" if n >= 2 else "Başlamak için en az 2 oyuncu gerekli"


func _process(delta: float) -> void:
	if _bg_cam != null and not Settings.reduced_fx:
		_orbit_angle += delta * 0.14
		_update_orbit_camera()
	if _screen != "slots":
		return
	# Çıkarılan gamepad'in slotu yeniden katılım bekler
	var pads := Input.get_connected_joypads()
	var dirty := false
	for i in 4:
		var s: Dictionary = MatchSetup.slots[i]
		if s["kind"] == MatchSetup.Kind.PAD and s["device"] >= 0 and not pads.has(s["device"]):
			s["device"] = -1
			dirty = true
	if dirty:
		_sync_rows()


func _input(event: InputEvent) -> void:
	if _screen != "slots":
		return
	if event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_A:
		if join_pad(event.device):
			get_viewport().set_input_as_handled()


## Gamepad katılımı: katılım bekleyen ilk gamepad slotuna atar (zaten katılmış cihazlar yok sayılır)
func join_pad(device: int) -> bool:
	for s: Dictionary in MatchSetup.slots:
		if s["kind"] == MatchSetup.Kind.PAD and s["device"] == device:
			return false
	for i in 4:
		var s: Dictionary = MatchSetup.slots[i]
		if s["kind"] == MatchSetup.Kind.PAD and s["device"] < 0:
			s["device"] = device
			Audio.ui_select()
			_sync_rows()
			return true
	return false


func _start_match() -> void:
	if not MatchSetup.valid():
		return
	get_tree().change_scene_to_file("res://scenes/match.tscn")


# ---------------------------------------------------------------- sekmeli ayarlar

## tab: 0 Ses, 1 Görüntü, 2 Kontroller, 3 Nasıl Oynanır
func _settings_screen(tab := 0) -> void:
	_clear("settings", _main_screen)
	var col := UiKit.column(_content, 680)
	_header(col, "Ayarlar")

	var tabs_bar := HBoxContainer.new()
	tabs_bar.add_theme_constant_override("separation", 10)
	col.add_child(tabs_bar)

	var body := PanelContainer.new()
	body.add_theme_stylebox_override("panel", UiKit.box_style(UiKit.BG_CARD, Color(1, 1, 1, 0.10), 1, 14, 18, 16))
	body.custom_minimum_size = Vector2(0, 210)
	col.add_child(body)

	var tab_audio := VBoxContainer.new()
	tab_audio.add_theme_constant_override("separation", 14)
	var tab_video := VBoxContainer.new()
	tab_video.add_theme_constant_override("separation", 14)
	var tab_ctrl := VBoxContainer.new()
	tab_ctrl.add_theme_constant_override("separation", 10)
	var tab_help := _how_to_play_box()

	var stack := VBoxContainer.new()
	body.add_child(stack)
	stack.add_child(tab_audio)
	stack.add_child(tab_video)
	stack.add_child(tab_ctrl)
	stack.add_child(tab_help)

	# Sekme 1: Ses (2 HSlider — GUT test_settings_change_saved_values ile tam uyumlu)
	var music := UiKit.SliderRow.new("Müzik", Settings.music_volume)
	music.changed.connect(func(v: float) -> void:
		Settings.music_volume = v
		Settings.save_settings()
		Audio.apply_volumes())
	tab_audio.add_child(music)

	var sfx := UiKit.SliderRow.new("Ses efektleri", Settings.sfx_volume)
	sfx.changed.connect(func(v: float) -> void:
		Settings.sfx_volume = v
		Settings.save_settings()
		Audio.apply_volumes())
	tab_audio.add_child(sfx)

	# Sekme 2: Görüntü & Erişilebilirlik (masaüstünde taşmayan 2 sütunlu kompakt düzen)
	var narrow_set := UiKit.is_compact(self)
	var video_grid := GridContainer.new()
	video_grid.columns = 1 if narrow_set else 2
	video_grid.add_theme_constant_override("h_separation", 14)
	video_grid.add_theme_constant_override("v_separation", 8)
	tab_video.add_child(video_grid)

	var fx := CheckButton.new()
	fx.text = "Az efekt (sarsıntı/flaş azalt)"
	fx.custom_minimum_size = Vector2(0, 40)
	fx.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fx.add_theme_font_size_override("font_size", 16)
	fx.button_pressed = Settings.reduced_fx
	fx.focus_entered.connect(Audio.ui_move)
	fx.toggled.connect(func(on: bool) -> void:
		Audio.ui_select()
		Settings.reduced_fx = on
		Settings.save_settings())
	video_grid.add_child(fx)

	var tips := CheckButton.new()
	tips.name = "PerkTipsToggle"
	tips.text = "Güçlendirme ipuçlarını göster"
	tips.custom_minimum_size = Vector2(0, 40)
	tips.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tips.add_theme_font_size_override("font_size", 16)
	tips.button_pressed = Settings.perk_tips
	tips.focus_entered.connect(Audio.ui_move)
	tips.toggled.connect(func(on: bool) -> void:
		Audio.ui_select()
		Settings.perk_tips = on
		Settings.save_settings())
	video_grid.add_child(tips)

	var hide_av := CheckButton.new()
	hide_av.text = "Diğer oyuncu fotoğraflarını gizle"
	hide_av.custom_minimum_size = Vector2(0, 40)
	hide_av.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hide_av.add_theme_font_size_override("font_size", 16)
	hide_av.button_pressed = AvatarStore.hide_other_avatars()
	hide_av.focus_entered.connect(Audio.ui_move)
	hide_av.toggled.connect(func(on: bool) -> void:
		Audio.ui_select()
		AvatarStore.set_hide_other_avatars(on))
	video_grid.add_child(hide_av)

	var scale_row := UiKit.CycleRow.new("3B çözünürlük", ["Otomatik", "%100 (en net)", "%85", "%75 (en hızlı)"], Settings.render_scale_index())
	scale_row.custom_minimum_size = Vector2(0, 40)
	scale_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scale_row.add_theme_font_size_override("font_size", 16)
	scale_row.changed.connect(func(idx: int) -> void:
		Settings.render_scale = Settings.RENDER_SCALES[idx]
		Settings.save_settings())
	video_grid.add_child(scale_row)

	var touch_row := UiKit.CycleRow.new("Dokunmatik boyut", TOUCH_SIZES, Settings.touch_size)
	touch_row.custom_minimum_size = Vector2(0, 40)
	touch_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	touch_row.add_theme_font_size_override("font_size", 16)
	touch_row.changed.connect(func(idx: int) -> void:
		Settings.touch_size = idx
		Settings.save_settings()
		Settings.touch_changed.emit())
	video_grid.add_child(touch_row)

	var touch_hand := UiKit.CycleRow.new("Dokunmatik el", ["Sağ el (çubuk solda)", "Sol el (çubuk sağda)"], 1 if Settings.touch_left_handed else 0)
	touch_hand.custom_minimum_size = Vector2(0, 40)
	touch_hand.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	touch_hand.add_theme_font_size_override("font_size", 16)
	touch_hand.changed.connect(func(idx: int) -> void:
		Settings.touch_left_handed = idx == 1
		Settings.save_settings()
		Settings.touch_changed.emit())
	video_grid.add_child(touch_hand)

	var touch_op := UiKit.SliderRow.new("Dokunmatik opaklık", Settings.touch_opacity)
	touch_op.changed.connect(func(v: float) -> void:
		Settings.touch_opacity = clampf(v, 0.3, 1.0)
		Settings.save_settings()
		Settings.touch_changed.emit())
	touch_op.slider.custom_minimum_size.y = 36
	tab_video.add_child(touch_op)
	tab_video.add_child(UiKit.text("Dil: Türkçe · Sürüm: " + UiKit.version_text(), 15, Color(0.68, 0.74, 0.85)))

	# Sekme 3: Kontroller özeti
	tab_ctrl.add_child(UiKit.text(
		"Klavye 1:  W A S D hareket · Boşluk bomba · E eylem\n" +
		"Klavye 2:  Ok tuşları hareket · Enter bomba · Sağ Shift eylem\n" +
		"Gamepad:  Sol çubuk / D-pad hareket · A bomba · B eylem\n" +
		"Dokunmatik:  Sol sanal çubuk · Sağ bomba / eylem düğmeleri", 19))

	var panels := [tab_audio, tab_video, tab_ctrl, tab_help]
	var tab_btns: Array[Button] = []
	var select_tab := func(idx: int) -> void:
		for i in panels.size():
			panels[i].visible = (i == idx)
			if i < tab_btns.size():
				var active := (i == idx)
				tab_btns[i].add_theme_stylebox_override("normal",
					UiKit.box_style(UiKit.ACCENT if active else Color(0.16, 0.20, 0.28, 0.95),
						Color.WHITE if active else Color(0.32, 0.38, 0.52, 0.7), 2, 12, 18, 10))

	for pair in [[0, "Ses"], [1, "Görüntü"], [2, "Kontroller"], [3, "Nasıl Oynanır"]]:
		var b := UiKit.small_button(pair[1], func() -> void: select_tab.call(pair[0]), 90, 48)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tabs_bar.add_child(b)
		tab_btns.append(b)

	select_tab.call(clampi(tab, 0, panels.size() - 1))
	col.add_child(UiKit.button("Geri", _main_screen))
	UiKit.fade_in(_content)
	_focus()


## Ayarlar > Nasıl Oynanır: amaç, bomba, kutular, sudden death, tüm güçlendirmeler (görselleriyle) ve çevrimiçi.
func _how_to_play_box() -> VBoxContainer:
	var v := VBoxContainer.new()
	v.name = "HowToPlay"
	v.add_theme_constant_override("separation", 10)
	var sec := func(title: String, color: Color, body: String) -> void:
		v.add_child(UiKit.text(title, 21, color.lightened(0.2)))
		v.add_child(UiKit.text(body, 18))
	sec.call("Amaç", UiKit.GDG_COLORS[0],
		"Bomba koy, bug kutularını kır, rakiplerini patlat. Turda son ayakta kalan turu alır; %d tur kazanan maçı kazanır. Her tur %d dakika sürer." \
		% [MatchConfig.new().wins_to_match, roundi(MatchConfig.new().round_seconds / 60.0)])
	sec.call("Bomba", UiKit.GDG_COLORS[1],
		"Bomba %s saniye sonra + şeklinde patlar. Patlama kutuda durur, değdiği diğer bombaları da patlatır (zincir). Kendi bomban seni de eler: koyduktan sonra köşeye kaç!" \
		% ("%.1f" % MatchConfig.new().fuse_seconds).replace(".", ","))
	sec.call("Kutular ve güçlendirmeler", UiKit.GDG_COLORS[2],
		"Kırılan kutudan bazen güçlendirme (perk) çıkar. Üzerine yürüyerek alırsın. Patlama yerdeki güçlendirmeyi yakar.")
	sec.call("Sudden death", Color("#FF5252"),
		"Turun son %d saniyesinde arena dışarıdan içeriye sunucu kutularıyla dolar. Altında kalan elenir; ortaya doğru kaç." \
		% roundi(MatchConfig.new().sudden_death_at))
	sec.call("Oyun Modları (Kombinlenebilir)", UiKit.GDG_COLORS[0],
		"• Elektrik Kesintisi: Arena karanlığa gömülür; çoklu ekranda yalnız kendi fenerini görürsün. Uzak patlamalar kutular varken boğuk gelir, kutular kırıldıkça ses açılır.\n" +
		"• Bellek Sızıntısı: Kırmızı yanıp sönen kareler kısa süreliğine boşluğa/lava/buza açılır; düşen elenir.\n" +
		"• DDoS Fırtınası: Kutular azalınca duvar daralmasından önce gökten rastgele aktif bombalar yağar.\n" +
		"• Overclock / Kaos Kutuları: Hızlı başlangıç (+hız/menzil/bomba) ve %80 güçlendirme düşme oranı.")
	v.add_child(UiKit.text("Güçlendirmeler", 21, UiKit.GDG_COLORS[3].lightened(0.2)))
	for kind: String in PerkInfo.ORDER:
		v.add_child(_perk_row(kind))
	sec.call("Çevrimiçi", UiKit.GDG_COLORS[0],
		"Çevrimiçi > Lobi Kur ile oda aç, \"Davet Linki\" (telefonda \"Davet Linkini Paylaş\") ile linki arkadaşına gönder. Odada \"Bağlantı: P2P doğrudan\" yazıyorsa maç ev sahibinin cihazı üzerinden en düşük gecikmeyle oynanır; P2P kurulamazsa oyun kendiliğinden sunucu üzerinden oynanır. Ev sahibi maç boyunca oyun sekmesini açık ve önde tutmalı.")
	return v


func _perk_row(kind: String) -> PanelContainer:
	var info := PerkInfo.get_info(kind)
	var bad := bool(info["bad"])
	var card := PanelContainer.new()
	card.name = "Perk_" + kind
	card.add_theme_stylebox_override("panel", UiKit.box_style(Color(0.09, 0.11, 0.18, 0.9),
		Color("#FF5252") if bad else Color(1, 1, 1, 0.14), 1, 12, 12, 8))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	card.add_child(row)
	var t := UiKit.tex(PerkInfo.icon_path(kind))
	if t:
		var r := TextureRect.new()
		r.texture = t
		r.custom_minimum_size = Vector2(52, 52)
		r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(r)
	var tv := VBoxContainer.new()
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.add_theme_constant_override("separation", 2)
	row.add_child(tv)
	tv.add_child(UiKit.text(str(info["name"]), 19, Color("#FF8A80") if bad else Color("#FFD54F")))
	tv.add_child(UiKit.text(str(info["long"]), 18))
	return card


func _touch_icon_item(path: String, label: String) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 4)
	var t := UiKit.tex(path)
	if t:
		var r := TextureRect.new()
		r.texture = t
		r.custom_minimum_size = Vector2(48, 48)
		r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		v.add_child(r)
	var l := UiKit.text(label, 18, Color(0.84, 0.89, 0.97))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(l)
	return v


func _controls_screen() -> void:
	_clear("controls", _main_screen)
	var portrait := UiKit.is_portrait(self)
	var col := UiKit.column(_content, 980 if portrait else 820)
	_header(col, "Kontroller")

	var grid := GridContainer.new()
	grid.columns = 1 if portrait else 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 10)
	col.add_child(grid)

	# 1. Klavye (2 düzen)
	var kb_card := PanelContainer.new()
	kb_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	kb_card.add_theme_stylebox_override("panel", UiKit.box_style(UiKit.BG_CARD, UiKit.GDG_COLORS[0] * Color(1, 1, 1, 0.75), 2, 14, 14, 12))
	var kb_v := VBoxContainer.new()
	kb_v.add_theme_constant_override("separation", 6)
	kb_card.add_child(kb_v)
	kb_v.add_child(UiKit.text("Klavye (2 Düzen)", 20, UiKit.GDG_COLORS[0].lightened(0.25)))
	kb_v.add_child(UiKit.text("Oyuncu 1: W A S D · Boşluk (bomba) · E (eylem)", 18))
	kb_v.add_child(UiKit.text("Oyuncu 2: Oklar · Enter (bomba) · Sağ Shift (eylem)", 18))
	grid.add_child(kb_card)

	# 2. 2 Gamepad + Çevrimiçi Emoji kısayolları
	var pad_card := PanelContainer.new()
	pad_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pad_card.add_theme_stylebox_override("panel", UiKit.box_style(UiKit.BG_CARD, UiKit.GDG_COLORS[3] * Color(1, 1, 1, 0.75), 2, 14, 14, 12))
	var pad_v := VBoxContainer.new()
	pad_v.add_theme_constant_override("separation", 6)
	pad_card.add_child(pad_v)
	pad_v.add_child(UiKit.text("2 Gamepad & Kısayollar", 20, UiKit.GDG_COLORS[3].lightened(0.25)))
	pad_v.add_child(UiKit.text("Gamepad 1–2: Sol Çubuk / D-pad · A (bomba) · B (eylem)", 18))
	pad_v.add_child(UiKit.text("Çevrimiçi Emoji: 1 – 8 tuşları · Duraklat: Esc / Start", 18, Color("#FFD54F")))
	grid.add_child(pad_card)

	# 3. Dokunmatik görselleri (assets/ui/touch ikonlarıyla)
	var touch_card := PanelContainer.new()
	touch_card.add_theme_stylebox_override("panel", UiKit.box_style(UiKit.BG_CARD, UiKit.GDG_COLORS[2] * Color(1, 1, 1, 0.75), 2, 14, 14, 10))
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 8)
	touch_card.add_child(tv)
	tv.add_child(UiKit.text("Dokunmatik (Mobil)", 19, UiKit.GDG_COLORS[2].lightened(0.2)))
	var icons := HBoxContainer.new()
	icons.add_theme_constant_override("separation", 12)
	icons.add_child(_touch_icon_item("res://assets/ui/touch/joy_base.png", "Hareket"))
	icons.add_child(_touch_icon_item("res://assets/ui/touch/btn_bomb.png", "Bomba"))
	icons.add_child(_touch_icon_item("res://assets/ui/touch/btn_action.png", "Eylem"))
	icons.add_child(_touch_icon_item("res://assets/ui/touch/btn_pause.png", "Duraklat"))
	tv.add_child(icons)
	col.add_child(touch_card)

	col.add_child(UiKit.button("Geri", _main_screen))
	UiKit.fade_in(_content)
	_focus()


func _about_screen() -> void:
	_clear("about", _main_screen)
	var col := UiKit.column(_content, 740)
	_header(col, "Hakkında", "Merge Conflict " + UiKit.version_text())
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UiKit.box_style(UiKit.BG_CARD, Color(1, 1, 1, 0.12), 1, 14, 20, 16))
	card.add_child(UiKit.text(
		"Merge Conflict, GDG on Campus Selçuk University topluluğu için geliştirilen 3D bomba arenası oyunudur.\n\n" +
		"Bug kutularını kır, güçlendirmeleri topla, rakiplerini patlat! Son ayakta kalan turu alır; 3 tur kazanan şampiyon olur.\n\n" +
		"Godot 4 (WebGL 2 Compatibility) ile üretildi. Kaynak ve lisanslar CREDITS.md dosyasında listelenir.", 20))
	col.add_child(card)
	col.add_child(_developer_card())
	col.add_child(UiKit.button("Geri", _main_screen))
	col.add_child(_tool_logos_row())
	UiKit.fade_in(_content)
	_focus()


func _developer_card() -> PanelContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UiKit.box_style(UiKit.BG_CARD, Color(1, 1, 1, 0.12), 1, 14, 20, 16))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	var avatar := TextureRect.new()
	avatar.texture = UiKit.tex("res://assets/ui/about/dev_avatar.webp")
	avatar.custom_minimum_size = Vector2(96, 96)
	avatar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	avatar.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	avatar.tooltip_text = "Selçuk Dinç"
	row.add_child(avatar)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 8)
	info.add_child(UiKit.text("Geliştirici: Selçuk Dinç", 20))
	info.add_child(UiKit.button("github.com/selcukdinc", _open_url.bind(DEV_URL)))
	row.add_child(info)
	card.add_child(row)
	return card


## Araç teşekkürü: sağ altta, yazısız, tek renk küçük logolar. Tıklanınca resmi sayfa açılır.
func _tool_logos_row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation", 14)
	row.add_child(_tool_logo("res://assets/ui/about/logo_antigravity.svg", "Antigravity", ANTIGRAVITY_URL))
	row.add_child(_tool_logo("res://assets/ui/about/logo_claude.svg", "Claude", CLAUDE_URL))
	return row


func _tool_logo(path: String, label: String, url: String) -> TextureButton:
	var b := TextureButton.new()
	b.texture_normal = UiKit.tex(path)
	b.ignore_texture_size = true
	b.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	b.custom_minimum_size = Vector2(20, 20)
	b.modulate = Color(1, 1, 1, 0.7)
	b.tooltip_text = "%s logosu — resmi sayfaya git" % label
	b.pressed.connect(_open_url.bind(url))
	return b


func _open_url(url: String) -> void:
	OS.shell_open(url)
