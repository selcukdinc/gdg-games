## Açılış ekranı: "Başlamak için dokun / tıkla / bir tuşa bas".
## Tarayıcı ses kilidi ilk girişle açılır. Ortada rastgele seçilen oyun 3B modelleri (karakterler,
## bomba, perkler) döner ve bekleme sürerse her 4 saniyede sırayla değişir (T-65).
extends Node3D

const CYCLE_INTERVAL := 4.0
const TARGET_MODEL_SIZE := 1.55

const SHOWCASE_ITEMS := [
	{"key": "chr_blue", "label": "Dash"},
	{"key": "chr_green", "label": "Android"},
	{"key": "chr_red", "label": "GDG Kırmızı"},
	{"key": "chr_yellow", "label": "GDG Sarı"},
	{"key": "bmb_commit", "label": "Commit Bombası"},
	{"key": "pwr_range", "label": "Menzil +1"},
	{"key": "pwr_batch", "label": "Çoklu Bomba"},
	{"key": "pwr_cache", "label": "Önbellek Hızı"},
	{"key": "pwr_push", "label": "Bomba İtme (Push)"},
	{"key": "pwr_firewall", "label": "Firewall Kalkanı"},
	{"key": "pwr_deploy", "label": "Uzaktan Patlatma"},
	{"key": "pwr_hotfix", "label": "Hotfix (Ters Kontrol!)"},
]

@onready var turntable: Node3D = $Turntable
@onready var label: Label = $UI/Prompt

var _go := false
var _order: Array[Dictionary] = []
var _index := 0
var _elapsed := 0.0
var _cycle_timer := 0.0
var _current_model: Node3D = null
var _caption: Label = null
var _tween: Tween = null


func _ready() -> void:
	label.text = "Başlamak için dokun / tıkla / bir tuşa bas"
	_build_ui()
	_init_order()
	_show_current_model(false)


func _build_ui() -> void:
	var title := Label.new()
	title.name = "Title"
	title.text = "MERGE CONFLICT"
	title.set_anchors_preset(Control.PRESET_TOP_WIDE)
	title.offset_top = 34
	title.offset_bottom = 118
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 64)
	title.add_theme_color_override("font_color", Color("#7ee0ff"))
	title.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	title.add_theme_constant_override("outline_size", 8)
	$UI.add_child(title)

	_caption = Label.new()
	_caption.name = "ModelCaption"
	_caption.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_caption.offset_top = -124
	_caption.offset_bottom = -82
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.add_theme_font_size_override("font_size", 22)
	_caption.add_theme_color_override("font_color", Color(0.84, 0.90, 0.98, 0.9))
	_caption.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	_caption.add_theme_constant_override("outline_size", 4)
	$UI.add_child(_caption)


func _init_order() -> void:
	_order.clear()
	for item in SHOWCASE_ITEMS:
		_order.append(item)
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for i in range(_order.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp := _order[i]
		_order[i] = _order[j]
		_order[j] = tmp
	_index = 0


func _show_current_model(animate: bool) -> void:
	if _order.is_empty():
		return
	var item := _order[_index]
	var key: String = item["key"]
	var text_label: String = item["label"]

	if _tween and _tween.is_valid():
		_tween.kill()

	if _current_model and is_instance_valid(_current_model):
		_current_model.queue_free()
		_current_model = null

	var holder := Node3D.new()
	holder.name = "Model_" + key
	var inst := Assets.model(key)
	holder.add_child(inst)
	_normalize_model(inst)
	turntable.add_child(holder)
	_current_model = holder

	if _caption:
		_caption.text = text_label

	if animate:
		holder.scale = Vector3.ONE * 0.01
		_tween = create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
		_tween.tween_property(holder, "scale", Vector3.ONE, 0.32)


func _normalize_model(root: Node3D) -> void:
	var bounds := _merged_aabb(root)
	if bounds.size.length_squared() < 0.0001:
		return
	var max_dim := maxf(bounds.size.x, maxf(bounds.size.y, bounds.size.z))
	var s := TARGET_MODEL_SIZE / maxf(max_dim, 0.01)
	root.scale = Vector3.ONE * s
	var center := bounds.position + bounds.size * 0.5
	root.position = -center * s


func _merged_aabb(node: Node3D) -> AABB:
	var has := false
	var acc := AABB()
	var stack: Array = [[node, Transform3D.IDENTITY]]
	while not stack.is_empty():
		var pair: Array = stack.pop_back()
		var cur: Node = pair[0]
		var xf: Transform3D = pair[1]
		if cur is MeshInstance3D and cur.mesh != null:
			var local_box: AABB = cur.mesh.get_aabb()
			var world_box := xf * local_box
			if not has:
				acc = world_box
				has = true
			else:
				acc = acc.merge(world_box)
		for child in cur.get_children():
			if child is Node3D:
				stack.append([child, xf * child.transform])
			else:
				stack.append([child, xf])
	return acc


func _process(delta: float) -> void:
	_elapsed += delta
	_cycle_timer += delta
	turntable.rotation.y = _elapsed * 1.15
	turntable.position.y = -0.05 + sin(_elapsed * 2.2) * 0.08
	label.modulate.a = 0.6 + 0.4 * sin(_elapsed * 3.3)

	if _cycle_timer >= CYCLE_INTERVAL and not _go:
		_cycle_timer -= CYCLE_INTERVAL
		_index = (_index + 1) % _order.size()
		_show_current_model(true)


func _input(event: InputEvent) -> void:
	if _go:
		return
	var pressed := false
	if event is InputEventScreenTouch:
		pressed = event.pressed
	elif event is InputEventMouseButton or event is InputEventKey or event is InputEventJoypadButton:
		pressed = event.is_pressed()
		if event is InputEventKey and event.echo:
			pressed = false
	if pressed:
		_go = true
		Audio.unlock()
		Audio.ui_select()
		if not NetProtocol.get_web_join_params().is_empty():
			get_tree().change_scene_to_file("res://scenes/online.tscn")
		else:
			get_tree().change_scene_to_file("res://scenes/menu.tscn")
