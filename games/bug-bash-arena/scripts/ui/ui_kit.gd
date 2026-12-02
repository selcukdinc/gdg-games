## Menü yardımcıları: tema (Neon'un assets/ui/ui_theme.tres varsa o, yoksa koddan), odak sesleri,
## klavye + gamepad ile gezilebilen satır türleri.
class_name UiKit
extends RefCounted

const THEME_PATH := "res://assets/ui/ui_theme.tres"
const ACCENT := Color("#4285F4")
const BG := Color(0.07, 0.08, 0.11, 0.92)

const BADGES := ["badge_p1_blue", "badge_p2_red", "badge_p3_yellow", "badge_p4_green"]

static var _theme: Theme


static func tex(path: String) -> Texture2D:
	return load(path) as Texture2D if ResourceLoader.exists(path) else null


## Renk körü dostu aksesuarlı oyuncu rozeti (yoksa null)
static func badge(player_id: int, size := 40) -> TextureRect:
	var t := tex("res://assets/ui/%s.png" % BADGES[player_id])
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
		return title(fallback_text, 72)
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
		_theme = load(THEME_PATH) as Theme
	if _theme == null:
		_theme = _build_theme()
	return _theme


static func _box(color: Color, border := Color(0, 0, 0, 0), bw := 0) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = color
	b.set_corner_radius_all(10)
	b.set_border_width_all(bw)
	b.border_color = border
	b.content_margin_left = 22
	b.content_margin_right = 22
	b.content_margin_top = 10
	b.content_margin_bottom = 10
	return b


static func _build_theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 26
	for cls in ["Button", "CheckButton"]:
		t.set_stylebox("normal", cls, _box(Color(0.16, 0.18, 0.24)))
		t.set_stylebox("hover", cls, _box(Color(0.2, 0.23, 0.31)))
		t.set_stylebox("pressed", cls, _box(ACCENT))
		t.set_stylebox("focus", cls, _box(Color(0.2, 0.23, 0.31), Color("#7ee0ff"), 3))
		t.set_stylebox("disabled", cls, _box(Color(0.12, 0.13, 0.17)))
		t.set_color("font_color", cls, Color(0.92, 0.94, 1.0))
		t.set_color("font_disabled_color", cls, Color(0.45, 0.47, 0.55))
		t.set_color("font_focus_color", cls, Color.WHITE)
	t.set_stylebox("panel", "PanelContainer", _box(BG, Color(1, 1, 1, 0.08), 1))
	t.set_color("font_color", "Label", Color(0.92, 0.94, 1.0))
	var slider := StyleBoxFlat.new()
	slider.bg_color = Color(0.25, 0.28, 0.36)
	slider.set_corner_radius_all(6)
	slider.content_margin_top = 6
	slider.content_margin_bottom = 6
	t.set_stylebox("slider", "HSlider", slider)
	var fill := slider.duplicate() as StyleBoxFlat
	fill.bg_color = ACCENT
	t.set_stylebox("grabber_area", "HSlider", fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", fill)
	return t


## Retro (Press Start 2P) başlık: yazı tipinde Türkçe harfler olmayabilir; yalnızca ASCII metinlerde kullan.
static func retro(text: String, size := 28) -> Label:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = &"RetroLabel"
	l.add_theme_font_size_override("font_size", size)
	return l


static func title(text: String, size := 64) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Color("#7ee0ff"))
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("outline_size", 8)
	return l


static func text(t: String, size := 24, color := Color(0.85, 0.88, 0.95)) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


## Odak/seçim sesleri bağlı düğme
static func button(label: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = label
	b.custom_minimum_size = Vector2(420, 58)
	b.focus_entered.connect(Audio.ui_move)
	b.pressed.connect(func() -> void:
		Audio.ui_select()
		on_press.call())
	return b


## Dikey menü kutusu (ortada); ilk odaklanabilir çocuğa odak verir
static func column(parent: Control, width := 520) -> VBoxContainer:
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	parent.add_child(center)
	var panel := PanelContainer.new()
	center.add_child(panel)
	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(width, 0)
	v.add_theme_constant_override("separation", 14)
	panel.add_child(v)
	return v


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
		custom_minimum_size = Vector2(520, 58)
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
		text = "%s:  <  %s  >" % [caption, str(options[index]) if not options.is_empty() else "-"]

	func _gui_input(event: InputEvent) -> void:
		if event.is_action_pressed("ui_left"):
			step(-1)
			accept_event()
		elif event.is_action_pressed("ui_right"):
			step(1)
			accept_event()


## Sol/sağ ile değer değiştiren kaydırıcı satırı (0..1)
class SliderRow extends HBoxContainer:
	signal changed(value: float)
	var slider: HSlider
	var _label: Label

	func _init(cap: String, value: float) -> void:
		custom_minimum_size = Vector2(520, 58)
		add_theme_constant_override("separation", 16)
		_label = Label.new()
		_label.text = cap
		_label.custom_minimum_size = Vector2(190, 0)
		_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		add_child(_label)
		slider = HSlider.new()
		slider.min_value = 0.0
		slider.max_value = 1.0
		slider.step = 0.1
		slider.value = value
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		slider.focus_mode = Control.FOCUS_ALL
		slider.focus_entered.connect(Audio.ui_move)
		slider.value_changed.connect(func(v: float) -> void:
			Audio.ui_move()
			changed.emit(v))
		add_child(slider)
