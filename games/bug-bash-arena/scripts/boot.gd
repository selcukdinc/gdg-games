## Geçici açılış sahnesi (T-02): dönen küp + "Başlamak için tıkla".
extends Node3D

@onready var cube: MeshInstance3D = $Cube
@onready var label: Label = $UI/Prompt


func _ready() -> void:
	label.text = "Başlamak için tıkla"


func _process(delta: float) -> void:
	cube.rotate_y(delta * 1.2)
	cube.rotate_x(delta * 0.6)


func _unhandled_input(event: InputEvent) -> void:
	if (event is InputEventMouseButton or event is InputEventKey) and event.pressed:
		label.text = "Hazır! (T-02 denemesi) " + str(Engine.get_frames_per_second()) + " FPS"
