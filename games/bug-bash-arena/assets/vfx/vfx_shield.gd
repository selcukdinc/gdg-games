## Sürekli efekt: Firewall kalkanı — oyuncuyu saran yarı saydam altıgen/fasetli Fresnel kabuk.
## ASSET_SPEC §6: play(ctx), stop() -> queue_free(). Compatibility (WebGL 2) uyumlu.
extends Node3D

const SHADER := preload("res://assets/vfx/shield_fresnel.gdshader")

var _shell: MeshInstance3D
var _mat: ShaderMaterial
var _stopping := false
var _reduced := false


func play(ctx: Dictionary) -> void:
	var col: Color = ctx.get("color", Color("#4285F4"))
	_reduced = bool(ctx.get("reduced", false))

	_shell = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.64
	sm.height = 1.28
	sm.radial_segments = 8
	sm.rings = 4
	_shell.mesh = sm
	_shell.position.y = 0.56

	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_mat.set_shader_parameter("shield_color", col.lerp(Color("#8AB4F8"), 0.35))
	_mat.set_shader_parameter("rim_power", 2.2)
	_mat.set_shader_parameter("alpha_mult", 0.65 if _reduced else 0.90)
	_mat.set_shader_parameter("pulse_speed", 0.0 if _reduced else 3.2)
	_shell.material_override = _mat
	add_child(_shell)

	_shell.scale = Vector3.ONE * 0.2
	var tw := create_tween()
	tw.tween_property(_shell, "scale", Vector3.ONE, 0.20).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _process(delta: float) -> void:
	if _shell and not _stopping and not _reduced:
		_shell.rotate_y(delta * 0.85)


func stop() -> void:
	if _stopping:
		return
	_stopping = true
	if _shell == null:
		queue_free()
		return
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(_shell, "scale", Vector3.ONE * 1.35, 0.20)
	tw.tween_method(func(v: float):
		if _mat:
			_mat.set_shader_parameter("alpha_mult", v)
	, 0.85, 0.0, 0.20)
	tw.chain().tween_callback(queue_free)
