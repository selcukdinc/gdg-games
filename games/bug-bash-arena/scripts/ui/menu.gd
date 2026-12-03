## Ana menü sahnesi: Ana menü → Mod → Slot ekranı → maç. Ayarlar, Kontroller, Hakkında.
## Tamamı klavye (ok/Enter/Esc), gamepad (D-pad, A, B) ve fareyle gezilir; ekranlar kodla kurulur.
extends Control

const SLOT_OPTIONS := ["Kapalı", "Klavye 1 (WASD)", "Klavye 2 (Oklar)", "Gamepad", "Bot · Kolay", "Bot · Orta", "Bot · Zor"]
const SLOT_NAMES := ["Mavi", "Kırmızı", "Sarı", "Yeşil"]

var _content: Control
var _back: Callable = Callable()
var _slot_rows: Array = []
var _start_btn: Button
var _slot_hint: Label
var _screen := ""


func _ready() -> void:
	theme = UiKit.theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.06, 0.09)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	_content = Control.new()
	_content.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_content)
	MatchSetup.ensure()
	Audio.music("mus_menu")
	_main_screen()


func current_screen() -> String:
	return _screen


func _clear(screen: String, back: Callable) -> void:
	_screen = screen
	_back = back
	_slot_rows = []
	for c in _content.get_children():
		_content.remove_child(c)   # hemen çıkar: odak eski düğmelere gitmesin
		c.queue_free()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and _back.is_valid():
		Audio.ui_back()
		_back.call()
		get_viewport().set_input_as_handled()


func _focus() -> void:
	UiKit.focus_first(_content)


func _header(col: Control, text: String, sub := "") -> void:
	col.add_child(UiKit.title(text, 52))
	if sub != "":
		var s := UiKit.text(sub, 22, Color(0.6, 0.65, 0.75))
		s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col.add_child(s)


# ---------------------------------------------------------------- ana menü

func _main_screen() -> void:
	_clear("main", Callable())
	var col := UiKit.column(_content)
	col.add_child(UiKit.logo("MERGE CONFLICT"))
	var sub := UiKit.text("GDG Games · bomba arenası", 22, Color(0.6, 0.65, 0.75))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(sub)
	col.add_child(UiKit.button("Oyna", _mode_screen))
	col.add_child(UiKit.button("Çevrimiçi", func() -> void: get_tree().change_scene_to_file("res://scenes/online.tscn")))
	col.add_child(UiKit.button("Ayarlar", _settings_screen))
	col.add_child(UiKit.button("Kontroller", _controls_screen))
	col.add_child(UiKit.button("Hakkında", _about_screen))
	_focus()


# ---------------------------------------------------------------- mod

func _mode_screen() -> void:
	_clear("mode", _main_screen)
	var col := UiKit.column(_content)
	_header(col, "Oyun modu")
	col.add_child(UiKit.button("Botlara karşı (1 oyuncu + 3 bot)", func() -> void:
		MatchSetup.preset_vs_bots()
		_slots_screen()))
	col.add_child(UiKit.button("Yerel çok oyunculu", func() -> void:
		MatchSetup.preset_local()
		_slots_screen()))
	col.add_child(UiKit.button("Geri", _main_screen))
	_focus()


# ---------------------------------------------------------------- slotlar

func _slots_screen() -> void:
	_clear("slots", _mode_screen)
	var col := UiKit.column(_content, 620)
	_header(col, "Oyuncular", "Sol/sağ ile değiştir · Gamepad seçiliyken düğmeye A'ya bas")
	for i in 4:
		var row := UiKit.CycleRow.new("Slot %d · %s" % [i + 1, SLOT_NAMES[i]], SLOT_OPTIONS, 0)
		row.custom_minimum_size = Vector2(560, 58)
		row.changed.connect(_on_slot_changed.bind(i))
		var holder := HBoxContainer.new()
		holder.add_theme_constant_override("separation", 10)
		var badge := UiKit.badge(i, 48)
		if badge:
			holder.add_child(badge)
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		holder.add_child(row)
		col.add_child(holder)
		_slot_rows.append(row)
	var arena_keys: Array = MatchSetup.ARENAS.keys()
	var arena_row := UiKit.CycleRow.new("Arena", MatchSetup.ARENAS.values(), maxi(0, arena_keys.find(MatchSetup.arena)))
	arena_row.custom_minimum_size = Vector2(620, 58)
	arena_row.changed.connect(func(idx: int) -> void: MatchSetup.arena = arena_keys[idx])
	col.add_child(arena_row)
	_slot_hint = UiKit.text("", 20, Color(1, 0.6, 0.4))
	_slot_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_slot_hint)
	_start_btn = UiKit.button("Başla", _start_match)
	col.add_child(_start_btn)
	col.add_child(UiKit.button("Geri", _mode_screen))
	_sync_rows()
	_focus()


func _option_index(s: Dictionary) -> int:
	match s["kind"]:
		MatchSetup.Kind.OFF: return 0
		MatchSetup.Kind.KEYBOARD1: return 1
		MatchSetup.Kind.KEYBOARD2: return 2
		MatchSetup.Kind.PAD: return 3
		_: return 4 + int(s["level"])


func _on_slot_changed(idx: int, slot: int) -> void:
	var kind: int = [MatchSetup.Kind.OFF, MatchSetup.Kind.KEYBOARD1, MatchSetup.Kind.KEYBOARD2, MatchSetup.Kind.PAD,
		MatchSetup.Kind.BOT, MatchSetup.Kind.BOT, MatchSetup.Kind.BOT][idx]
	var level := maxi(0, idx - 4)
	# Klavye tek slotta olabilir: başka slottaysa oradan alınır
	if kind == MatchSetup.Kind.KEYBOARD1 or kind == MatchSetup.Kind.KEYBOARD2:
		for j in 4:
			if j != slot and MatchSetup.slots[j]["kind"] == kind:
				MatchSetup.slots[j] = MatchSetup.slot(MatchSetup.Kind.OFF)
	MatchSetup.slots[slot] = MatchSetup.slot(kind, level, -1)
	_sync_rows()


func _row_labels(i: int) -> Array:
	var labels := SLOT_OPTIONS.duplicate()
	var s: Dictionary = MatchSetup.slots[i]
	if s["kind"] == MatchSetup.Kind.PAD:
		labels[3] = MatchSetup.label(s)
	return labels


func _sync_rows() -> void:
	for i in _slot_rows.size():
		_slot_rows[i].set_options(_row_labels(i), _option_index(MatchSetup.slots[i]))
	var n := MatchSetup.active().size()
	_start_btn.disabled = n < 2
	_slot_hint.text = "" if n >= 2 else "En az 2 oyuncu gerekli"


func _process(_delta: float) -> void:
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


# ---------------------------------------------------------------- ayarlar / kontroller / hakkında

func _settings_screen() -> void:
	_clear("settings", _main_screen)
	var col := UiKit.column(_content, 620)
	_header(col, "Ayarlar")
	var music := UiKit.SliderRow.new("Müzik", Settings.music_volume)
	music.changed.connect(func(v: float) -> void:
		Settings.music_volume = v
		Settings.save_settings()
		Audio.apply_volumes())
	col.add_child(music)
	var sfx := UiKit.SliderRow.new("Ses efektleri", Settings.sfx_volume)
	sfx.changed.connect(func(v: float) -> void:
		Settings.sfx_volume = v
		Settings.save_settings()
		Audio.apply_volumes())
	col.add_child(sfx)
	var fx := CheckButton.new()
	fx.text = "Az efekt (ekran sarsıntısı, parçacık)"
	fx.button_pressed = Settings.reduced_fx
	fx.focus_entered.connect(Audio.ui_move)
	fx.toggled.connect(func(on: bool) -> void:
		Audio.ui_select()
		Settings.reduced_fx = on
		Settings.save_settings())
	col.add_child(fx)
	col.add_child(UiKit.text("Dil: Türkçe", 20, Color(0.6, 0.65, 0.75)))
	col.add_child(UiKit.button("Geri", _main_screen))
	_focus()


func _controls_screen() -> void:
	_clear("controls", _main_screen)
	var col := UiKit.column(_content, 760)
	_header(col, "Kontroller")
	col.add_child(UiKit.text(
		"Klavye 1:  W A S D hareket · Boşluk bomba · E eylem\n" +
		"Klavye 2:  Oklar hareket · Enter bomba · Sağ Shift eylem\n" +
		"Gamepad:  Sol çubuk / D-pad hareket · A bomba · B eylem\n" +
		"Duraklat:  Esc veya Start", 24))
	col.add_child(UiKit.text(
		"Eylem: Deploy ile koyduğun bombaları patlatır.\n" +
		"Güçlendirmeler: Range, Batch, Cache, Push (bombayı tekmele), Firewall (kalkan), Deploy, Hotfix (ters kontrol).", 20,
		Color(0.65, 0.7, 0.8)))
	col.add_child(UiKit.button("Geri", _main_screen))
	_focus()


func _about_screen() -> void:
	_clear("about", _main_screen)
	var col := UiKit.column(_content, 760)
	_header(col, "Hakkında")
	col.add_child(UiKit.text(
		"Merge Conflict, GDG Games vitrininin bomba arenası oyunudur.\n" +
		"Kutuları (bug) kır, rakipleri patlat, son ayakta kalan turu alır; 3 tur alan maçı kazanır.\n" +
		"Godot 4 ile yapıldı. Ses ve görsel kaynaklar CREDITS.md dosyasında listelenir.", 24))
	col.add_child(UiKit.button("Geri", _main_screen))
	_focus()
