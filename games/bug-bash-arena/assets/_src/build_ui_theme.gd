extends SceneTree

const UI_DIR := "res://assets/ui/"
const OUT_SHOT := "/Volumes/KIOXIA/Projects/gdg-games-tasks/T-23-ui-theme.png"


func _initialize() -> void:
	call_deferred("_run")


func _make_9slice(tex: Texture2D, m_lr: float, m_tb: float, pad_lr: float, pad_tb: float) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = tex
	sb.texture_margin_left = m_lr
	sb.texture_margin_right = m_lr
	sb.texture_margin_top = m_tb
	sb.texture_margin_bottom = m_tb
	sb.content_margin_left = pad_lr
	sb.content_margin_right = pad_lr
	sb.content_margin_top = pad_tb
	sb.content_margin_bottom = pad_tb
	return sb


func _make_flat(bg: Color, border: Color, bw: int, rad: int, pad_lr := 14.0, pad_tb := 8.0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.border_width_left = bw
	sb.border_width_right = bw
	sb.border_width_top = bw
	sb.border_width_bottom = bw
	sb.corner_radius_top_left = rad
	sb.corner_radius_top_right = rad
	sb.corner_radius_bottom_left = rad
	sb.corner_radius_bottom_right = rad
	sb.content_margin_left = pad_lr
	sb.content_margin_right = pad_lr
	sb.content_margin_top = pad_tb
	sb.content_margin_bottom = pad_tb
	return sb


func _run() -> void:
	var f_regular: Font = load(UI_DIR + "fonts/Roboto-Regular.ttf")
	var f_bold: Font = load(UI_DIR + "fonts/Roboto-Bold.ttf")
	var f_retro: Font = load(UI_DIR + "fonts/PressStart2P-Regular.ttf")

	var tex_panel_dk: Texture2D = load(UI_DIR + "panel_dark.png")
	var tex_panel_lt: Texture2D = load(UI_DIR + "panel_light.png")
	var tex_btn_n: Texture2D = load(UI_DIR + "btn_normal.png")
	var tex_btn_h: Texture2D = load(UI_DIR + "btn_hover.png")
	var tex_btn_p: Texture2D = load(UI_DIR + "btn_pressed.png")
	var tex_btn_f: Texture2D = load(UI_DIR + "btn_focus.png")

	var theme := Theme.new()
	theme.default_font = f_regular
	theme.default_font_size = 16

	# ── Panel & PanelContainer ──
	var sb_panel_dk := _make_9slice(tex_panel_dk, 16, 16, 18, 16)
	var sb_panel_lt := _make_9slice(tex_panel_lt, 16, 16, 18, 16)
	theme.set_stylebox("panel", "Panel", sb_panel_dk)
	theme.set_stylebox("panel", "PanelContainer", sb_panel_dk)
	theme.set_type_variation("LightPanel", "PanelContainer")
	theme.set_stylebox("panel", "LightPanel", sb_panel_lt)

	# ── Label & RetroLabel ──
	theme.set_color("font_color", "Label", Color("#F1F3F4"))
	theme.set_font("font", "Label", f_regular)
	theme.set_font_size("font_size", "Label", 16)

	theme.set_type_variation("RetroLabel", "Label")
	theme.set_font("font", "RetroLabel", f_retro)
	theme.set_font_size("font_size", "RetroLabel", 16)
	theme.set_color("font_color", "RetroLabel", Color("#F9AB00"))

	# ── Button ──
	var sb_btn_n := _make_9slice(tex_btn_n, 22, 16, 22, 10)
	var sb_btn_h := _make_9slice(tex_btn_h, 22, 16, 22, 10)
	var sb_btn_p := _make_9slice(tex_btn_p, 22, 16, 22, 10)
	var sb_btn_f := _make_9slice(tex_btn_f, 22, 16, 22, 10)
	var sb_btn_d := _make_flat(Color("#3C4043"), Color("#5F6368"), 2, 22, 22, 10)

	theme.set_stylebox("normal", "Button", sb_btn_n)
	theme.set_stylebox("hover", "Button", sb_btn_h)
	theme.set_stylebox("pressed", "Button", sb_btn_p)
	theme.set_stylebox("focus", "Button", sb_btn_f)
	theme.set_stylebox("disabled", "Button", sb_btn_d)
	theme.set_font("font", "Button", f_bold)
	theme.set_font_size("font_size", "Button", 16)
	theme.set_color("font_color", "Button", Color("#FFFFFF"))
	theme.set_color("font_hover_color", "Button", Color("#FFFFFF"))
	theme.set_color("font_pressed_color", "Button", Color("#E8F0FE"))
	theme.set_color("font_focus_color", "Button", Color("#FFFFFF"))
	theme.set_color("font_disabled_color", "Button", Color("#9AA0A6"))

	# ── OptionButton & PopupMenu ──
	var sb_opt_n := _make_flat(Color("#242B3D"), Color("#3D4761"), 2, 12, 14, 9)
	var sb_opt_h := _make_flat(Color("#2D354A"), Color("#4285F4"), 2, 12, 14, 9)
	var sb_opt_f := _make_flat(Color("#242B3D"), Color("#F9AB00"), 3, 12, 14, 9)
	theme.set_stylebox("normal", "OptionButton", sb_opt_n)
	theme.set_stylebox("hover", "OptionButton", sb_opt_h)
	theme.set_stylebox("pressed", "OptionButton", sb_opt_h)
	theme.set_stylebox("focus", "OptionButton", sb_opt_f)
	theme.set_font("font", "OptionButton", f_bold)
	theme.set_color("font_color", "OptionButton", Color("#F1F3F4"))
	theme.set_color("font_hover_color", "OptionButton", Color("#FFFFFF"))
	theme.set_color("font_focus_color", "OptionButton", Color("#FFFFFF"))

	var sb_pop := _make_flat(Color("#1E2433"), Color("#3D4761"), 2, 10, 6, 6)
	var sb_pop_h := _make_flat(Color("#4285F4"), Color("#4285F4"), 0, 6, 10, 6)
	theme.set_stylebox("panel", "PopupMenu", sb_pop)
	theme.set_stylebox("hover", "PopupMenu", sb_pop_h)
	theme.set_color("font_color", "PopupMenu", Color("#F1F3F4"))
	theme.set_color("font_hover_color", "PopupMenu", Color("#FFFFFF"))

	# ── CheckBox ──
	var sb_cb_n := _make_flat(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 8, 8, 6)
	var sb_cb_h := _make_flat(Color(0.26, 0.52, 0.96, 0.14), Color("#4285F4"), 1, 8, 8, 6)
	var sb_cb_f := _make_flat(Color(0.98, 0.67, 0.0, 0.14), Color("#F9AB00"), 3, 8, 8, 6)
	theme.set_stylebox("normal", "CheckBox", sb_cb_n)
	theme.set_stylebox("hover", "CheckBox", sb_cb_h)
	theme.set_stylebox("pressed", "CheckBox", sb_cb_h)
	theme.set_stylebox("hover_pressed", "CheckBox", sb_cb_h)
	theme.set_stylebox("focus", "CheckBox", sb_cb_f)
	theme.set_font("font", "CheckBox", f_regular)
	theme.set_color("font_color", "CheckBox", Color("#F1F3F4"))
	theme.set_color("font_hover_color", "CheckBox", Color("#FFFFFF"))
	theme.set_color("font_pressed_color", "CheckBox", Color("#74A8FF"))
	theme.set_color("font_focus_color", "CheckBox", Color("#FFD14D"))

	# ── HSlider ──
	var sb_sl_bg := _make_flat(Color("#2E364A"), Color("#3D4761"), 1, 6, 0, 5)
	var sb_sl_fill := _make_flat(Color("#4285F4"), Color("#4285F4"), 0, 6, 0, 5)
	var sb_sl_hi := _make_flat(Color("#F9AB00"), Color("#F9AB00"), 0, 6, 0, 5)
	theme.set_stylebox("slider", "HSlider", sb_sl_bg)
	theme.set_stylebox("grabber_area", "HSlider", sb_sl_fill)
	theme.set_stylebox("grabber_area_highlight", "HSlider", sb_sl_hi)

	var save_path := UI_DIR + "ui_theme.tres"
	var err := ResourceSaver.save(theme, save_path)
	if err != OK:
		printerr("FAIL: Could not save ui_theme.tres, err=", err)
		quit(1)
		return
	print("SAVED: ", save_path)

	# ── Render live showcase of every themed Control + Turkish glyphs ──
	var bg := ColorRect.new()
	bg.color = Color("#141926")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)

	var margin := MarginContainer.new()
	margin.theme = theme
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 48)
	margin.add_theme_constant_override("margin_right", 48)
	margin.add_theme_constant_override("margin_top", 28)
	margin.add_theme_constant_override("margin_bottom", 28)
	root.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 18)
	margin.add_child(vbox)

	# Logo
	var logo := TextureRect.new()
	logo.texture = load(UI_DIR + "logo_merge_conflict.png")
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.custom_minimum_size = Vector2(0, 145)
	vbox.add_child(logo)

	# Main Panel showcasing controls
	var panel := PanelContainer.new()
	vbox.add_child(panel)

	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 14)
	panel.add_child(pv)

	var retro_lbl := Label.new()
	retro_lbl.theme_type_variation = &"RetroLabel"
	retro_lbl.text = "TUR 1 / 3  ·  ĞÜŞİÖÇ ğüşıöç"
	retro_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pv.add_child(retro_lbl)

	var body_lbl := Label.new()
	body_lbl.text = "GDG on Campus Selçuk — Türkçe karakter ve kontrol testi: ğüşıöç ĞÜŞİÖÇ İı"
	body_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pv.add_child(body_lbl)

	# Badges + Stars row
	var brow := HBoxContainer.new()
	brow.alignment = BoxContainer.ALIGNMENT_CENTER
	brow.add_theme_constant_override("separation", 18)
	pv.add_child(brow)
	for bname in ["badge_p1_blue.png", "badge_p2_red.png", "badge_p3_yellow.png", "badge_p4_green.png"]:
		var tr := TextureRect.new()
		tr.texture = load(UI_DIR + bname)
		tr.custom_minimum_size = Vector2(56, 56)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		brow.add_child(tr)
	for sname in ["star_filled.png", "star_filled.png", "star_empty.png"]:
		var st := TextureRect.new()
		st.texture = load(UI_DIR + sname)
		st.custom_minimum_size = Vector2(40, 40)
		st.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		st.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		brow.add_child(st)

	# Interactive controls row
	var crow := HBoxContainer.new()
	crow.alignment = BoxContainer.ALIGNMENT_CENTER
	crow.add_theme_constant_override("separation", 16)
	pv.add_child(crow)

	var btn1 := Button.new()
	btn1.text = "Oyuna Başla"
	crow.add_child(btn1)

	var btn2 := Button.new()
	btn2.text = "Klavye Odağı (Focus)"
	crow.add_child(btn2)

	var opt := OptionButton.new()
	opt.add_item("Hackathon Masası")
	opt.add_item("Kampüs Lab (Gece)")
	crow.add_child(opt)

	var cb := CheckBox.new()
	cb.text = "Az efekt modu"
	cb.button_pressed = true
	crow.add_child(cb)

	var sl := HSlider.new()
	sl.custom_minimum_size = Vector2(200, 28)
	sl.value = 68.0
	crow.add_child(sl)

	btn2.grab_focus()

	for _i in range(6):
		await process_frame
	var img := root.get_texture().get_image()
	img.save_png(OUT_SHOT)
	print("SAVED UI SHOWCASE: ", OUT_SHOT)
	quit(0)
