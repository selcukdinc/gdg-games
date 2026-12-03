## Telefon/tablet için ekran üstü gamepad (T-43 v0). Slot 0'ı (P1) sürer; InputRouter ile aynı yoldan:
## yön = InputMap eylemleri (action_press/release), bomba/eylem = InputRouter.touch_edge (kenar tetikli).
## Görünür olduğu an: dokunmatik ekran varsa ya da ilk dokunuşta. Klavye/gamepad girişi gelince gizlenir.
class_name TouchControls
extends CanvasLayer

enum Zone { FULL, LEFT, RIGHT }   # LEFT/RIGHT: tablet 2 oyuncu (her kontrol kendi yarısında)
var _slot: int = 0
var _zone: int = Zone.FULL
var _has_pause := true
var _sticky := false   # 2 oyuncuda klavye/gamepad girişi katmanı gizlemez
const DIR := "res://assets/ui/touch/"
const SIZE_SCALES := [0.8, 1.0, 1.25]   # Ayarlar: Küçük / Orta / Büyük
const BASE_JOY := 180.0
const BASE_KNOB := 84.0
const BASE_BOMB := 140.0
const BASE_ACTION := 104.0
const BASE_PAUSE := 60.0
var JOY_SIZE := BASE_JOY
var KNOB_SIZE := BASE_KNOB
var BOMB_SIZE := BASE_BOMB
var ACTION_SIZE := BASE_ACTION
var PAUSE_SIZE := BASE_PAUSE
const DEADZONE := 0.25        # joystick yarıçapına oranla: harekete geçiş
const DEADZONE_HOLD := 0.15   # hareket başladıktan sonra bu kadar küçük sapmada bile yön korunur (titreşim/kesilme olmasın)
const AXIS_SWITCH := 1.25     # yön histerezisi: yeni eksen mevcut eksenden bu kat baskın olmadan geçilmez
const DIAG_ENTER := 0.7       # ikinci eksen/ana eksen oranı bunu aşınca çapraz giriş (dönüş niyeti)
const DIAG_HOLD := 0.5

var _overlay: Node
var _hud: Node
var _root: Control
var _joy: TextureRect
var _knob: TextureRect
var _bomb: TextureRect
var _action: TextureRect
var _pause: TextureRect
var _tex := {}
var _joy_touch := -1
var _joy_origin := Vector2.ZERO
var _dir := ""
var _aux_dir := ""
var _btn_touch := {}   # dokunuş index -> "bomb" | "action"
var _active := false


func set_slot(slot: int) -> void:
	_set_dir("")
	_slot = clampi(slot, 0, 3)


## Tablet 2 oyuncu: yarım ekran bölgesi + slot; Duraklat yalnız has_pause olan kontrolde
func configure_split(zone: int, slot: int, has_pause: bool) -> void:
	_zone = zone
	_has_pause = has_pause
	_sticky = true
	set_slot(slot)
	_tint_for_slot()
	if _pause:
		_pause.visible = has_pause
	_set_active(true)
	_layout()


## İki dokunmatik oyuncuda kimin kontrolü olduğu belli olsun: çubuk ve bomba düğmesi oyuncu rengine tonlanır
func _tint_for_slot() -> void:
	var key: String = ["chr_blue", "chr_red", "chr_yellow", "chr_green"][clampi(_slot, 0, 3)]
	var c: Color = Assets.PLAYER_COLORS.get(key, Color.WHITE).lerp(Color.WHITE, 0.25)
	for r: TextureRect in [_joy, _knob, _bomb]:
		if r:
			r.self_modulate = c


func _zone_rect() -> Rect2:
	var vp := _vp()
	match _zone:
		Zone.LEFT: return Rect2(0, 0, vp.x * 0.5, vp.y)
		Zone.RIGHT: return Rect2(vp.x * 0.5, 0, vp.x * 0.5, vp.y)
	return Rect2(Vector2.ZERO, vp)


func get_slot() -> int:
	return _slot


func setup(overlay: Node, hud: Node) -> void:
	_overlay = overlay
	_hud = hud
	if _active and _hud and _hud.has_method("set_touch_layout"):
		_hud.call_deferred("set_touch_layout", true)


func _ready() -> void:
	layer = 20
	for k in ["joy_base", "joy_knob", "btn_bomb", "btn_bomb_pressed", "btn_action", "btn_action_pressed", "btn_pause"]:
		var path: String = DIR + k + ".png"
		_tex[k] = load(path) if ResourceLoader.exists(path) else null
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_joy = _rect("joy_base", JOY_SIZE)
	_knob = _rect("joy_knob", KNOB_SIZE)
	_bomb = _rect("btn_bomb", BOMB_SIZE)
	_action = _rect("btn_action", ACTION_SIZE)
	_pause = _rect("btn_pause", PAUSE_SIZE)
	get_viewport().size_changed.connect(_layout)
	Settings.touch_changed.connect(apply_settings)
	apply_settings()
	_root.visible = false   # _set_active(false) erken döner; varsayılan görünürlük masaüstünde sızıyordu
	_set_active(DisplayServer.is_touchscreen_available())


## Ayarlar'daki boyut/opaklık/solak değerlerini uygular.
func apply_settings() -> void:
	var k: float = SIZE_SCALES[clampi(Settings.touch_size, 0, 2)]
	JOY_SIZE = BASE_JOY * k
	KNOB_SIZE = BASE_KNOB * k
	BOMB_SIZE = BASE_BOMB * k
	ACTION_SIZE = BASE_ACTION * k
	PAUSE_SIZE = BASE_PAUSE
	if _joy == null:
		return
	for pair in [[_joy, JOY_SIZE], [_knob, KNOB_SIZE], [_bomb, BOMB_SIZE], [_action, ACTION_SIZE], [_pause, PAUSE_SIZE]]:
		var r: TextureRect = pair[0]
		r.size = Vector2(pair[1], pair[1])
		r.modulate.a = Settings.touch_opacity
		for c in r.get_children():
			if c is ColorRect:
				c.size = r.size
	_layout()


## Sol/sağ takası (solak modu): joystick bölgesi ve düğmeler yer değiştirir
func _joy_on_left() -> bool:
	# sağ bölgedeki oyuncunun çubuğu dış kenarda (sağda), düğmeleri ortaya yakın
	return (not Settings.touch_left_handed) != (_zone == Zone.RIGHT)


func _in_joy_zone(x: float) -> bool:
	var r := _zone_rect()
	return r.position.x <= x and x <= r.end.x and (x < r.get_center().x) == _joy_on_left()


func _rect(key: String, size: float) -> TextureRect:
	var r := TextureRect.new()
	r.texture = _tex.get(key)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.size = Vector2(size, size)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.modulate.a = 0.85
	if r.texture == null:   # greybox: yarı saydam kare
		var c := ColorRect.new()
		c.color = Color(1, 1, 1, 0.25)
		c.size = r.size
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		r.add_child(c)
	_root.add_child(r)
	return r


func _vp() -> Vector2:
	return get_viewport().get_visible_rect().size


func _layout() -> void:
	var vp := _vp()
	if _bomb == null:
		return
	var r := _zone_rect()
	if _joy_on_left():
		_bomb.position = Vector2(r.end.x - BOMB_SIZE - 36, vp.y - BOMB_SIZE - 36)
		_action.position = _bomb.position + Vector2(-ACTION_SIZE - 18, -ACTION_SIZE * 0.55)
	else:
		_bomb.position = Vector2(r.position.x + 36, vp.y - BOMB_SIZE - 36)
		_action.position = _bomb.position + Vector2(BOMB_SIZE + 18, -ACTION_SIZE * 0.55)
	_pause.position = Vector2(vp.x - PAUSE_SIZE - 16, 150)
	if _joy_touch == -1:
		var cx := r.position.x + 36 + JOY_SIZE * 0.5 if _joy_on_left() else r.end.x - 36 - JOY_SIZE * 0.5
		_place_joy(Vector2(cx, vp.y - 36 - JOY_SIZE * 0.5))


func _place_joy(center: Vector2) -> void:
	_joy.position = center - Vector2(JOY_SIZE, JOY_SIZE) * 0.5
	_knob.position = center - Vector2(KNOB_SIZE, KNOB_SIZE) * 0.5


func _set_active(on: bool) -> void:
	if on == _active:
		return
	_active = on
	if on:
		MatchSetup.touch_seen = true
	_root.visible = on
	if _hud and _hud.has_method("set_touch_layout"):
		_hud.call("set_touch_layout", on)
	if not on:
		_release_all()


func _hit(r: Control, pos: Vector2, pad := 14.0) -> bool:
	return Rect2(r.position, r.size).grow(pad).has_point(pos)


func _owns_press(pos: Vector2) -> bool:
	return (_has_pause and _hit(_pause, pos)) or _zone_rect().has_point(pos)


func _input(event: InputEvent) -> void:
	var split := _zone != Zone.FULL
	if event is InputEventScreenTouch:
		_set_active(true)
		if not split:
			_on_touch(event)
			get_viewport().set_input_as_handled()
		else:
			# her dokunuş yalnız sahibi kontrole gider (indeksler iki kontrol arasında karışmaz)
			var mine: bool = _owns_press(event.position) if event.pressed else (event.index == _joy_touch or _btn_touch.has(event.index))
			if mine:
				_on_touch(event)
				get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		if event.index == _joy_touch:
			_drag(event.position)
			get_viewport().set_input_as_handled()
		elif not split:
			get_viewport().set_input_as_handled()
	elif _active and not _sticky and ((event is InputEventKey and event.pressed) or (event is InputEventJoypadButton and event.pressed)):
		_set_active(false)


func _on_touch(e: InputEventScreenTouch) -> void:
	if e.pressed:
		if _has_pause and _hit(_pause, e.position):
			if _overlay and _overlay.has_method("pause"):
				_release_all()
				_overlay.call("pause")
		elif _hit(_bomb, e.position):
			_btn_touch[e.index] = "bomb"
			_bomb.texture = _tex.get("btn_bomb_pressed", _bomb.texture)
			InputRouter.touch_edge(_slot, "bomb")
		elif _hit(_action, e.position):
			_btn_touch[e.index] = "action"
			_action.texture = _tex.get("btn_action_pressed", _action.texture)
			InputRouter.touch_edge(_slot, "action")
		elif _in_joy_zone(e.position.x) and _joy_touch == -1 and _zone_rect().has_point(e.position):
			_joy_touch = e.index
			_joy_origin = e.position
			_place_joy(e.position)
	else:
		if e.index == _joy_touch:
			_joy_touch = -1
			_set_dir("")
			_layout()
		elif _btn_touch.has(e.index):
			var what: String = _btn_touch[e.index]
			_btn_touch.erase(e.index)
			if what == "bomb":
				_bomb.texture = _tex.get("btn_bomb", _bomb.texture)
			else:
				_action.texture = _tex.get("btn_action", _action.texture)


func _drag(pos: Vector2) -> void:
	var radius := JOY_SIZE * 0.5
	var raw := pos - _joy_origin
	# Dinamik merkez: parmak yarıçapın dışına çıkarsa merkez parmağı izler (ters yöne dönüş anında olur)
	if raw.length() > radius:
		_joy_origin += raw - raw.limit_length(radius)
		_joy.position = _joy_origin - Vector2(JOY_SIZE, JOY_SIZE) * 0.5
		raw = pos - _joy_origin
	var v := raw.limit_length(radius)
	_knob.position = _joy_origin + v - Vector2(KNOB_SIZE, KNOB_SIZE) * 0.5
	var r := map_direction(v / radius, _dir, _aux_dir)
	_aux_dir = r["aux"]
	_set_dir(r["dir"])
	InputRouter.set_touch_aux(_slot, _aux_vec())


## Saf yön eşlemesi (test edilir). v: joystick sapması (yarıçap = 1), cur/cur_aux: şu anki yönler.
## Ölü bölge + histerezis: mevcut eksen, yenisi AXIS_SWITCH kat baskın olmadıkça korunur; ikinci eksen yalnız belirgin çaprazda.
static func map_direction(v: Vector2, cur: String, cur_aux: String) -> Dictionary:
	var dz := DEADZONE_HOLD if cur != "" else DEADZONE
	if v.length() < dz:
		return {"dir": "", "aux": ""}
	var ax := absf(v.x)
	var ay := absf(v.y)
	var horiz_now := cur == "left" or cur == "right"
	var vert_now := cur == "up" or cur == "down"
	var horiz: bool
	if horiz_now:
		horiz = ay <= ax * AXIS_SWITCH
	elif vert_now:
		horiz = ax > ay * AXIS_SWITCH
	else:
		horiz = ax > ay
	var major := ax if horiz else ay
	var minor := ay if horiz else ax
	var dir := ("right" if v.x > 0.0 else "left") if horiz else ("down" if v.y > 0.0 else "up")
	var aux := ""
	var ratio := minor / maxf(major, 0.0001)
	if ratio >= (DIAG_HOLD if cur_aux != "" else DIAG_ENTER):
		aux = ("down" if v.y > 0.0 else "up") if horiz else ("right" if v.x > 0.0 else "left")
	return {"dir": dir, "aux": aux}


func _aux_vec() -> Vector2i:
	match _aux_dir:
		"left": return Vector2i(-1, 0)
		"right": return Vector2i(1, 0)
		"up": return Vector2i(0, -1)
		"down": return Vector2i(0, 1)
	return Vector2i.ZERO


func _set_dir(d: String) -> void:
	if d == "":
		_aux_dir = ""
		InputRouter.set_touch_aux(_slot, Vector2i.ZERO)
	if d == _dir:
		return
	if _dir != "":
		Input.action_release(InputRouter.action_name(_slot, _dir))
	_dir = d
	if _dir != "":
		Input.action_press(InputRouter.action_name(_slot, _dir))


func _release_all() -> void:
	_set_dir("")
	_joy_touch = -1
	_btn_touch.clear()
	if _bomb:
		_bomb.texture = _tex.get("btn_bomb", _bomb.texture)
		_action.texture = _tex.get("btn_action", _action.texture)
		_layout()


func _exit_tree() -> void:
	_set_dir("")
