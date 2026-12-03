## Açılış ekranı: "Başlamak için tıkla / bir tuşa bas". Tarayıcı ses kilidi bu ilk girişle açılır.
extends Node3D

@onready var cube: MeshInstance3D = $Cube
@onready var label: Label = $UI/Prompt
var _go := false


func _ready() -> void:
	label.text = "Başlamak için tıkla / bir tuşa bas"
	var title := Label.new()
	title.text = "MERGE CONFLICT"
	title.set_anchors_preset(Control.PRESET_CENTER_TOP)
	title.grow_horizontal = Control.GROW_DIRECTION_BOTH
	title.position.y = 60
	title.add_theme_font_size_override("font_size", 72)
	title.add_theme_color_override("font_color", Color("#7ee0ff"))
	title.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	title.add_theme_constant_override("outline_size", 8)
	$UI.add_child(title)


func _process(delta: float) -> void:
	cube.rotate_y(delta * 1.2)
	cube.rotate_x(delta * 0.6)
	label.modulate.a = 0.6 + 0.4 * sin(Time.get_ticks_msec() / 300.0)


func _input(event: InputEvent) -> void:
	if _go:
		return
	var pressed: bool = (event is InputEventMouseButton or event is InputEventKey or event is InputEventJoypadButton) and event.is_pressed()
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
