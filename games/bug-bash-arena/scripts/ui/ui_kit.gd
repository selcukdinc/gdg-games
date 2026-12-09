## Menü ve HUD yardımcıları: GDG 4 renkli modern tema, odak/basma animasyonları,
## yumuşak ekran geçişleri, sürüm etiketi ve klavye/gamepad/dokunmatik uyumlu satırlar.
class_name UiKit
extends RefCounted

const THEME_PATH := "res://assets/ui/ui_theme.tres"
const ACCENT := Color("#4285F4")
const FOCUS_RING := Color("#F9AB00")
const BG_PANEL := Color(0.08, 0.10, 0.16, 0.90)
const BG_CARD := Color(0.11, 0.14, 0.21, 0.92)

const GDG_COLORS := [
	Color("#4285F4"),
	Color("#EA4335"),
	Color("#F9AB00"),
	Color("#34A853"),
]
const BADGES := ["badge_p1_blue", "badge_p2_red", "badge_p3_yellow", "badge_p4_green"]

static var _theme: Theme


static func version_text() -> String:
	var v := str(ProjectSettings.get_setting("application/config/version", "1.3.0"))
	return v if v.begins_with("v") else "v" + v


static func viewport_size(node: Node) -> Vector2:
	if node and node.is_inside_tree() and node.get_viewport():
		var s := node.get_viewport().get_visible_rect().size
		if s.x > 0.0 and s.y > 0.0:
			return s
	return Vector2(1280, 720)


static func is_portrait(node: Node) -> bool:
	var s := viewport_size(node)
	return s.y > s.x


static func is_compact(node: Node) -> bool:
	var s := viewport_size(node)
	return s.x < 720.0 or s.y < 520.0


## Dokunmatik / telefon-tablet yerleşimi (T-69): dokunmatik ekran ya da kısa (yatay telefon) pencere.
## Masaüstü (fare+klavye, geniş pencere) false döner ve yerleşim değişmez.
static func is_touch_layout(node: Node) -> bool:
	if DisplayServer.get_name() == "headless":
		return force_touch_layout == 1
	if force_touch_layout >= 0:
		return force_touch_layout == 1
	return MatchSetup.touch_mode()


## Testler/ekran görüntüleri için: -1 otomatik, 0 kapalı, 1 açık.
static var force_touch_layout := -1

const MIN_TOUCH := 48.0   ## en küçük dokunma hedefi (dp = CSS px)
const MIN_LOGICAL_H := 400.0   ## dokunmatik ölçekte menülerin sığacağı en küçük mantıksal yükseklik
const AVATAR_SLOT_SIZE := 64.0   ## T-68 profil fotoğrafı için ayrılan kare (96×96 kaynak)


## canvas_items+expand yüzünden 915×412 telefonda 720 mantıksal px ≈ 382 CSS px olur (her şey ~0,53×).
## Dokunmatik düzende pencere ölçek faktörünü mantıksal px ≈ CSS px olacak şekilde yükseltir.
## Dönen değer uygulanan faktördür; çıkışta reset_dp_scale çağrılmalıdır.
static func apply_dp_scale(node: Node, max_factor := 2.2) -> float:
	var win := node.get_window() if node and node.is_inside_tree() else null
	if win == null or not is_touch_layout(node) or DisplayServer.get_name() == "headless":
		return 1.0
	var base := win.content_scale_factor
	var logical := node.get_viewport().get_visible_rect().size
	var phys := Vector2(win.size)
	if logical.x <= 0.0 or phys.x <= 0.0:
		return 1.0
	var dpr := maxf(1.0, DisplayServer.screen_get_scale())
	var cur_scale := phys.x / logical.x          # fiziksel px / mantıksal px (mevcut faktör dahil)
	var f := clampf(base * dpr / cur_scale, 1.0, max_factor)
	# v1.2.1: yatay telefonda tarayıcı çubukları yüksekliği ~280 CSS px'e indiriyor; menüler en az MIN_LOGICAL_H
	# mantıksal yükseklik görsün diye büyütme sınırlanır (alttaki düğmeler ekran dışında kalıyordu).
	f = minf(f, maxf(1.0, logical.y / MIN_LOGICAL_H))
	if absf(f - 1.0) < 0.05:
		return base
	win.content_scale_factor = base * f
	return win.content_scale_factor


static func reset_dp_scale(node: Node) -> void:
	var win := node.get_window() if node and node.is_inside_tree() else null
	if win:
		win.content_scale_factor = 1.0


## Klavye açılınca (tuval küçülür) odaktaki alanı kaydırılabilir üst kapsayıcıda görünür tut.
static func keep_visible_on_focus(edit: Control) -> void:
	edit.focus_entered.connect(func() -> void: _reveal(edit))
	edit.resized.connect(func() -> void:
		if edit.has_focus():
			_reveal(edit))
	if edit.is_inside_tree():
		_hook_viewport(edit)
	else:
		edit.tree_entered.connect(func() -> void: _hook_viewport(edit), CONNECT_ONE_SHOT)


static func _hook_viewport(edit: Control) -> void:
	var vp := edit.get_viewport()
	if vp == null:
		return
	vp.size_changed.connect(func() -> void:
		if is_instance_valid(edit) and edit.has_focus():
			_reveal(edit))


static func _reveal(edit: Control) -> void:
	if not is_instance_valid(edit) or not edit.is_inside_tree():
		return
	var scroll: ScrollContainer = null
	var n := edit.get_parent()
	while n:
		if n is ScrollContainer:
			scroll = n
			break
		n = n.get_parent()
	if scroll == null:
		return
	await edit.get_tree().process_frame
	if is_instance_valid(edit) and is_instance_valid(scroll):
		scroll.ensure_control_visible(edit)
		# Klavye animasyonu sürerken bir kez daha
		await edit.get_tree().create_timer(0.3).timeout
		if is_instance_valid(edit) and is_instance_valid(scroll) and edit.has_focus():
			scroll.ensure_control_visible(edit)


## T-68 profil fotoğrafı için ayrılmış kare yuva (şimdilik boş çerçeve; resim set_avatar ile gelir).
static func avatar_slot(size := AVATAR_SLOT_SIZE) -> PanelContainer:
	var p := PanelContainer.new()
	p.name = "AvatarSlot"
	p.custom_minimum_size = Vector2(size, size)
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.add_theme_stylebox_override("panel", box_style(Color(0.10, 0.13, 0.20, 0.9), Color(1, 1, 1, 0.22), 2, int(size * 0.2), 0, 0))
	var tr := TextureRect.new()
	tr.name = "AvatarImage"
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(tr)
	return p


static func set_avatar(slot_node: Control, tex: Texture2D) -> void:
	var tr := slot_node.get_node_or_null("AvatarImage") as TextureRect
	if tr:
		tr.texture = tex


static func fit_width(node: Node, ideal: float, margin := 56.0) -> float:
	var s := viewport_size(node)
	return clampf(ideal, 260.0, maxf(260.0, s.x - margin))


static func tex(path: String) -> Texture2D:
	return load(path) as Texture2D if ResourceLoader.exists(path) else null


## Renk körü dostu aksesuarlı oyuncu rozeti (yoksa null)
static func badge(player_id: int, size := 40) -> TextureRect:
	var idx := clampi(player_id, 0, BADGES.size() - 1)
	var t := tex("res://assets/ui/%s.png" % BADGES[idx])
	if t == null:
		return null
	var r := TextureRect.new()
	r.texture = t
	r.custom_minimum_size = Vector2(size, size)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	return r


static func icon(kind: String, size := 28) -> TextureRect:
	var t := tex("res://assets/ui/icons/ico_%s.png" % kind)
	if t == null:
		return null
	var r := TextureRect.new()
	r.texture = t
	r.custom_minimum_size = Vector2(size, size)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	return r


## Ana menü logosu: görsel varsa TextureRect (oran korunur), yoksa yazı
static func logo(fallback_text: String, height := 150) -> Control:
	var t := tex("res://assets/ui/logo_merge_conflict.png")
	if t == null:
		return title(fallback_text, 64)
	var r := TextureRect.new()
	r.texture = t
	r.custom_minimum_size = Vector2(0, height)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	return r


static func theme() -> Theme:
	if _theme:
		return _theme
	if ResourceLoader.exists(THEME_PATH):
		var loaded := load(THEME_PATH) as Theme
		if loaded:
			_theme = loaded.duplicate() as Theme
	if _theme == null:
		_theme = Theme.new()
	_polish_theme(_theme)
	return _theme


static func box_style(color: Color, border := Color(0, 0, 0, 0), bw := 0, radius := 12,
		pad_x := 20, pad_y := 10, shadow := 0) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = color
	b.set_corner_radius_all(radius)
	b.set_border_width_all(bw)
	b.border_color = border
	b.content_margin_left = pad_x
	b.content_margin_right = pad_x
	b.content_margin_top = pad_y
	b.content_margin_bottom = pad_y
	if shadow > 0:
		b.shadow_size = shadow
		b.shadow_color = Color(0, 0, 0, 0.35)
		b.shadow_offset = Vector2(0, 4)
	return b


static func _polish_theme(t: Theme) -> void:
	t.default_font_size = 22
	for cls in ["Button", "CheckButton"]:
		t.set_stylebox("normal", cls, box_style(Color(0.15, 0.18, 0.26, 0.96), Color(0.32, 0.38, 0.52, 0.75), 2, 14, 22, 12))
		t.set_stylebox("hover", cls, box_style(Color(0.21, 0.26, 0.37, 0.98), Color(0.45, 0.62, 0.95, 0.95), 2, 14, 22, 12))
		t.set_stylebox("pressed", cls, box_style(ACCENT, Color(0.8, 0.9, 1.0, 0.9), 2, 14, 22, 12))
		t.set_stylebox("focus", cls, box_style(Color(0.20, 0.25, 0.36, 0.98), FOCUS_RING, 3, 14, 22, 12))
		t.set_stylebox("disabled", cls, box_style(Color(0.10, 0.12, 0.17, 0.75), Color(0.22, 0.25, 0.32, 0.5), 1, 14, 22, 12))
		t.set_color("font_color", cls, Color(0.95, 0.97, 1.0))
		t.set_color("font_hover_color", cls, Color.WHITE)
		t.set_color("font_pressed_color", cls, Color.WHITE)
		t.set_color("font_disabled_color", cls, Color(0.50, 0.53, 0.62))
		t.set_color("font_focus_color", cls, Color.WHITE)
	t.set_stylebox("panel", "PanelContainer", box_style(BG_PANEL, Color(1, 1, 1, 0.14), 1, 18, 24, 20, 14))
	t.set_color("font_color", "Label", Color(0.94, 0.96, 1.0))
	var slider := StyleBoxFlat.new()
	slider.bg_color = Color(0.22, 0.26, 0.36)
	slider.set_corner_radius_all(6)
	slider.content_margin_top = 7
	slider.content_margin_bottom = 7
	t.set_stylebox("slider", "HSlider", slider)
	var fill := slider.duplicate() as StyleBoxFlat
	fill.bg_color = ACCENT
	t.set_stylebox("grabber_area", "HSlider", fill)
	var fill_hi := slider.duplicate() as StyleBoxFlat
	fill_hi.bg_color = Color("#74A8FF")
	t.set_stylebox("grabber_area_highlight", "HSlider", fill_hi)


## GDG 4 renkli ince vurgu şeridi
static func gdg_bar(height := 5) -> HBoxContainer:
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 4)
	bar.custom_minimum_size = Vector2(0, height)
	for col in GDG_COLORS:
		var seg := ColorRect.new()
		seg.color = col
		seg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		seg.custom_minimum_size = Vector2(0, height)
		bar.add_child(seg)
	return bar


## Retro (Press Start 2P) başlık: yalnızca ASCII metinlerde kullan.
static func retro(text: String, size := 28) -> Label:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = &"RetroLabel"
	l.add_theme_font_size_override("font_size", size)
	return l


static func title(text: String, size := 48) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Color.WHITE)
	l.add_theme_color_override("font_outline_color", Color(0.05, 0.08, 0.14, 0.9))
	l.add_theme_constant_override("outline_size", 6)
	return l


static func text(t: String, size := 20, color := Color(0.86, 0.90, 0.97)) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", maxi(18, size))
	l.add_theme_color_override("font_color", color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


## Hover / odak / basma ölçek mikro-animasyonu (Az efekt veya headless'ta atlanır)
static func wire_motion(btn: BaseButton) -> void:
	btn.resized.connect(func() -> void: btn.pivot_offset = btn.size * 0.5)
	btn.mouse_entered.connect(func() -> void: _scale_to(btn, 1.025))
	btn.mouse_exited.connect(func() -> void:
		if not btn.has_focus():
			_scale_to(btn, 1.0))
	btn.focus_entered.connect(func() -> void: _scale_to(btn, 1.025))
	btn.focus_exited.connect(func() -> void: _scale_to(btn, 1.0))
	btn.button_down.connect(func() -> void: _scale_to(btn, 0.97))
	btn.button_up.connect(func() -> void: _scale_to(btn, 1.025 if btn.has_focus() else 1.0))


static func _scale_to(ctl: Control, s: float) -> void:
	if Settings.reduced_fx or not is_instance_valid(ctl) or not ctl.is_inside_tree():
		return
	ctl.pivot_offset = ctl.size * 0.5
	var tw := ctl.create_tween()
	tw.tween_property(ctl, "scale", Vector2(s, s), 0.09).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


## Yumuşak 0.25 sn ekran giriş geçişi (fade + hafif kayma)
static func fade_in(ctl: Control, offset_y := 14.0, dur := 0.25) -> void:
	if Settings.reduced_fx or not is_instance_valid(ctl) or not ctl.is_inside_tree():
		ctl.modulate.a = 1.0
		return
	var base_y := ctl.position.y
	ctl.modulate.a = 0.0
	ctl.position.y = base_y + offset_y
	var tw := ctl.create_tween().set_parallel(true)
	tw.tween_property(ctl, "modulate:a", 1.0, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(ctl, "position:y", base_y, dur).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


## Odak/seçim sesleri + mikro-animasyon bağlı düğme (primary=true: GDG Mavi ana aksiyon)
static func button(label: String, on_press: Callable, primary := false) -> Button:
	var b := Button.new()
	b.text = label
	b.custom_minimum_size = Vector2(220, 50)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", 21)
	if primary:
		b.add_theme_stylebox_override("normal", box_style(ACCENT, Color(0.55, 0.78, 1.0, 0.85), 2, 25, 24, 10, 8))
		b.add_theme_stylebox_override("hover", box_style(Color("#5A97F7"), Color.WHITE, 2, 25, 24, 10, 10))
		b.add_theme_stylebox_override("pressed", box_style(Color("#2B6CE0"), Color.WHITE, 2, 25, 24, 10, 4))
		b.add_theme_stylebox_override("focus", box_style(Color("#5A97F7"), FOCUS_RING, 3, 25, 24, 10, 10))
		b.add_theme_stylebox_override("disabled", box_style(Color(0.18, 0.22, 0.30, 0.8), Color(0.3, 0.35, 0.45, 0.5), 1, 25, 24, 10))
	b.focus_entered.connect(Audio.ui_move)
	b.pressed.connect(func() -> void:
		Audio.ui_select()
		on_press.call())
	wire_motion(b)
	return b


## Küçük kare/yuvarlak yardımcı düğme (< > okları, sekme vb., ≥ 48 px dokunmatik dostu)
static func small_button(label: String, on_press: Callable, min_w := 50, min_h := 50) -> Button:
	var b := Button.new()
	b.text = label
	b.custom_minimum_size = Vector2(min_w, min_h)
	b.add_theme_font_size_override("font_size", 20)
	b.add_theme_stylebox_override("normal", box_style(Color(0.18, 0.22, 0.32, 0.96), Color(0.36, 0.44, 0.60, 0.8), 2, 12, 12, 8))
	b.add_theme_stylebox_override("hover", box_style(Color(0.24, 0.30, 0.44, 1.0), Color("#74A8FF"), 2, 12, 12, 8))
	b.add_theme_stylebox_override("pressed", box_style(ACCENT, Color.WHITE, 2, 12, 12, 8))
	b.add_theme_stylebox_override("focus", box_style(Color(0.24, 0.30, 0.44, 1.0), FOCUS_RING, 3, 12, 12, 8))
	b.focus_entered.connect(Audio.ui_move)
	b.pressed.connect(func() -> void:
		Audio.ui_select()
		on_press.call())
	wire_motion(b)
	return b


## Dikey menü kutusu (ortada, kaydırılabilir, üstte GDG 4 renkli şeritli buzlu cam panel)
static func column(parent: Control, width := 520) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	parent.add_child(scroll)

	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(center)

	var touch := is_touch_layout(parent)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 8 if touch else 14)
	margin.add_theme_constant_override("margin_right", 8 if touch else 14)
	margin.add_theme_constant_override("margin_top", 8 if touch else 12)
	margin.add_theme_constant_override("margin_bottom", 20 if touch else 46)
	center.add_child(margin)

	var panel := PanelContainer.new()
	if touch:
		panel.add_theme_stylebox_override("panel", box_style(BG_PANEL, Color(1, 1, 1, 0.14), 1, 14, 14, 12, 10))
	margin.add_child(panel)
	var v := VBoxContainer.new()
	var target_w: float = maxf(float(width), 960.0) if is_portrait(parent) else float(width)
	var w := fit_width(parent, target_w, 40.0 if touch else 64.0)
	v.custom_minimum_size = Vector2(w, 0)
	v.add_theme_constant_override("separation", 16 if is_portrait(parent) else 10)
	panel.add_child(v)
	v.add_child(gdg_bar(6 if is_portrait(parent) else 5))
	return v


## Çevrimiçi lobi / form ekranları için etiket + kontrol satırı (T-54b yardımcısı)
static func form_row(label_text: String, ctl: Control, label_w := 160) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.custom_minimum_size = Vector2(0, 48)
	row.add_theme_constant_override("separation", 12)
	var l := text(label_text, 19, Color(0.84, 0.89, 0.97))
	l.custom_minimum_size = Vector2(label_w, 0)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(l)
	ctl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if ctl.custom_minimum_size.y < 48.0:
		ctl.custom_minimum_size.y = 48.0
	row.add_child(ctl)
	return row


## Çevrimiçi lobi / bekleme odası için oyuncu satırı (T-54b yardımcısı: portre, ad, durum, ping ms)
static func player_row(slot: int, name_text: String, status_text := "", ping_ms := -1) -> PanelContainer:
	var idx := clampi(slot, 0, GDG_COLORS.size() - 1)
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.custom_minimum_size = Vector2(0, 56)
	card.add_theme_stylebox_override("panel",
		box_style(BG_CARD, GDG_COLORS[idx] * Color(1, 1, 1, 0.78), 2, 12, 12, 8))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	card.add_child(row)
	var b := badge(idx, 38)
	if b:
		row.add_child(b)
	var nm := text(name_text, 19, GDG_COLORS[idx].lightened(0.22))
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nm.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(nm)
	if status_text != "":
		var st := text(status_text, 18, Color(0.76, 0.82, 0.92))
		st.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(st)
	if ping_ms >= 0:
		var pcol := Color("#34A853") if ping_ms <= 80 else (Color("#F9AB00") if ping_ms <= 160 else Color("#EA4335"))
		var pl := text("%d ms" % ping_ms, 18, pcol)
		pl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(pl)
	return card


static func _grab(ctl: Control) -> void:
	if is_instance_valid(ctl) and ctl.is_inside_tree():
		ctl.grab_focus()


static func focus_first(root: Node) -> void:
	for c in root.find_children("*", "Control", true, false):
		var ctl := c as Control
		if ctl.focus_mode == Control.FOCUS_ALL and ctl.is_visible_in_tree() and not (ctl is BaseButton and (ctl as BaseButton).disabled):
			_grab.call_deferred(ctl)
			return


## Sol/sağ ile seçenek değiştiren, Enter/A ile ileri alan satır
class CycleRow extends Button:
	signal changed(index: int)
	var caption := ""
	var options: Array = []
	var index := 0

	func _init(cap: String, opts: Array, start := 0) -> void:
		caption = cap
		options = opts
		index = start
		custom_minimum_size = Vector2(220, 50)
		add_theme_font_size_override("font_size", 19)
		focus_entered.connect(Audio.ui_move)
		pressed.connect(func() -> void: step(1))
		_refresh()

	func set_options(opts: Array, idx: int) -> void:
		options = opts
		index = clampi(idx, 0, maxi(0, opts.size() - 1))
		_refresh()

	func step(d: int) -> void:
		if options.is_empty():
			return
		index = posmod(index + d, options.size())
		Audio.ui_select()
		_refresh()
		changed.emit(index)

	func _refresh() -> void:
		var val := str(options[index]) if not options.is_empty() else "-"
		text = val if caption == "" else "%s:  %s" % [caption, val]

	func _gui_input(event: InputEvent) -> void:
		if event.is_action_pressed("ui_left"):
			step(-1)
			accept_event()
		elif event.is_action_pressed("ui_right"):
			step(1)
			accept_event()


## Sol/sağ ile değer değiştiren kaydırıcı satırı (0..1, yüzde göstergeli)
class SliderRow extends HBoxContainer:
	signal changed(value: float)
	var slider: HSlider
	var _label: Label
	var _pct: Label

	func _init(cap: String, value: float) -> void:
		custom_minimum_size = Vector2(0, 52)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		add_theme_constant_override("separation", 12)
		_label = Label.new()
		_label.text = cap
		_label.add_theme_font_size_override("font_size", 19)
		_label.custom_minimum_size = Vector2(130, 0)
		_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		add_child(_label)
		slider = HSlider.new()
		slider.min_value = 0.0
		slider.max_value = 1.0
		slider.step = 0.1
		slider.value = value
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		slider.custom_minimum_size = Vector2(0, 32)
		slider.focus_mode = Control.FOCUS_ALL
		slider.focus_entered.connect(Audio.ui_move)
		add_child(slider)
		_pct = Label.new()
		_pct.add_theme_font_size_override("font_size", 19)
		_pct.add_theme_color_override("font_color", Color("#74A8FF"))
		_pct.custom_minimum_size = Vector2(58, 0)
		_pct.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_pct.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_pct.text = "%d%%" % roundi(value * 100.0)
		add_child(_pct)
		slider.value_changed.connect(func(v: float) -> void:
			_pct.text = "%d%%" % roundi(v * 100.0)
			Audio.ui_move()
			changed.emit(v))
