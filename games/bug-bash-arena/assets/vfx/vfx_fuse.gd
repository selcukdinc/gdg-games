## Sürekli efekt: commit bombası fitil ucunda kıvılcım partikülleri + yumuşak additive parlama.
## ASSET_SPEC §6: play(ctx), stop(). Compatibility (WebGL 2) uyumlu.
extends Node3D

const TEX_GLOW := preload("res://assets/vfx/tex/spr_glow.png")

var _sparks: CPUParticles3D
var _glow: MeshInstance3D
var _reduced := false
var _time := 0.0
var _stopping := false


func play(ctx: Dictionary) -> void:
	_reduced = bool(ctx.get("reduced", false))

	_sparks = CPUParticles3D.new()
	_sparks.amount = 6 if _reduced else 18
	_sparks.lifetime = 0.28
	_sparks.preprocess = 0.05
	_sparks.explosiveness = 0.0
	_sparks.randomness = 0.35
	_sparks.local_coords = false
	_sparks.direction = Vector3(0.0, 1.0, 0.0)
	_sparks.spread = 75.0
	_sparks.initial_velocity_min = 1.2
	_sparks.initial_velocity_max = 2.6
	_sparks.gravity = Vector3(0.0, -5.5, 0.0)
	_sparks.scale_amount_min = 0.05
	_sparks.scale_amount_max = 0.11

	var grad := Gradient.new()
	grad.set_color(0, Color("#FFF7D6"))
	grad.add_point(0.45, Color("#FFCA28"))
	grad.set_color(1, Color(1.0, 0.42, 0.0, 0.0))
	_sparks.color_ramp = grad

	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = TEX_GLOW
	quad.material = mat
	_sparks.mesh = quad
	_sparks.emitting = true
	add_child(_sparks)

	if not _reduced:
		_glow = MeshInstance3D.new()
		var gm := QuadMesh.new()
		gm.size = Vector2(0.16, 0.16)
		var gmat := StandardMaterial3D.new()
		gmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		gmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		gmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		gmat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		gmat.albedo_color = Color(1.0, 0.79, 0.16, 0.75)
		gmat.albedo_texture = TEX_GLOW
		gm.material = gmat
		_glow.mesh = gm
		add_child(_glow)


func _process(delta: float) -> void:
	if _stopping or _glow == null:
		return
	_time += delta * 20.0
	var s := 0.85 + 0.25 * sin(_time)
	_glow.scale = Vector3.ONE * s


func stop() -> void:
	if _stopping:
		return
	_stopping = true
	if _sparks:
		_sparks.emitting = false
	if _glow:
		_glow.visible = false
	get_tree().create_timer(0.32).timeout.connect(queue_free)
