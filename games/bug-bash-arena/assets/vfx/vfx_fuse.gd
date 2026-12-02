## Sürekli efekt (T-21d): commit bombası fitil ucunda kıvılcım partikülleri.
## Paylaşılan statik önbellek + prewarm(). ASSET_SPEC §6: play(ctx), stop().
extends Node3D

const TEX_GLOW := preload("res://assets/vfx/tex/spr_glow.png")

static var _initialized := false
static var _spark_quad: QuadMesh
static var _spark_grad: Gradient
static var _glow_quad: QuadMesh

var _sparks: CPUParticles3D
var _glow: MeshInstance3D
var _reduced := false
var _time := 0.0
var _stopping := false


static func _ensure_cache() -> void:
	if _initialized:
		return
	_initialized = true

	_spark_grad = Gradient.new()
	_spark_grad.set_color(0, Color("#FFF7D6"))
	_spark_grad.add_point(0.45, Color("#FFCA28"))
	_spark_grad.set_color(1, Color(1.0, 0.42, 0.0, 0.0))

	_spark_quad = QuadMesh.new()
	_spark_quad.size = Vector2(1.0, 1.0)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = TEX_GLOW
	_spark_quad.material = mat

	_glow_quad = QuadMesh.new()
	_glow_quad.size = Vector2(0.11, 0.11)
	var gmat := StandardMaterial3D.new()
	gmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gmat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	gmat.albedo_color = Color(1.0, 0.72, 0.12, 0.85)
	gmat.albedo_texture = TEX_GLOW
	_glow_quad.material = gmat


static func prewarm(parent: Node3D) -> void:
	_ensure_cache()
	if parent == null or not parent.is_inside_tree():
		return
	var holder := Node3D.new()
	holder.position = Vector3(0.0, 0.5, 0.0)
	holder.scale = Vector3.ONE * 0.001
	parent.add_child(holder)

	var mg := MeshInstance3D.new()
	mg.mesh = _glow_quad
	holder.add_child(mg)

	var sp := CPUParticles3D.new()
	sp.one_shot = true
	sp.amount = 1
	sp.lifetime = 0.05
	sp.mesh = _spark_quad
	sp.color_ramp = _spark_grad
	sp.emitting = true
	holder.add_child(sp)

	parent.get_tree().create_timer(0.08).timeout.connect(holder.queue_free)


func play(ctx: Dictionary) -> void:
	_ensure_cache()
	_reduced = bool(ctx.get("reduced", false))

	_sparks = CPUParticles3D.new()
	_sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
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
	_sparks.scale_amount_min = 0.035
	_sparks.scale_amount_max = 0.065
	_sparks.color_ramp = _spark_grad
	_sparks.mesh = _spark_quad
	_sparks.emitting = true
	add_child(_sparks)

	if not _reduced:
		_glow = MeshInstance3D.new()
		_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_glow.mesh = _glow_quad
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
