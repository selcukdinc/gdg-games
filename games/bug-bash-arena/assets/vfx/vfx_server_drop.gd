## Tek seferlik efekt (T-21d): sudden death sunucu kasası inişinde toz halkası.
## Paylaşılan statik önbellek + prewarm(). ASSET_SPEC §6: play(ctx) -> queue_free().
extends Node3D

const TEX_RING := preload("res://assets/vfx/tex/spr_ring.png")

static var _initialized := false
static var _ring_quad: QuadMesh
static var _dust_mesh: SphereMesh
static var _dust_grad: Gradient


static func _ensure_cache() -> void:
	if _initialized:
		return
	_initialized = true

	_ring_quad = QuadMesh.new()
	_ring_quad.size = Vector2(1.0, 1.0)
	var rmat := StandardMaterial3D.new()
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	rmat.albedo_texture = TEX_RING
	rmat.albedo_color = Color(0.76, 0.78, 0.82, 0.72)
	_ring_quad.material = rmat

	_dust_mesh = SphereMesh.new()
	_dust_mesh.radius = 0.14
	_dust_mesh.height = 0.28
	_dust_mesh.radial_segments = 6
	_dust_mesh.rings = 4
	var dmat := StandardMaterial3D.new()
	dmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dmat.vertex_color_use_as_albedo = true
	_dust_mesh.material = dmat

	_dust_grad = Gradient.new()
	_dust_grad.set_color(0, Color(0.82, 0.84, 0.87, 0.78))
	_dust_grad.set_color(1, Color(0.60, 0.63, 0.68, 0.0))


static func prewarm(parent: Node3D) -> void:
	_ensure_cache()
	if parent == null or not parent.is_inside_tree():
		return
	var holder := Node3D.new()
	holder.position = Vector3(0.0, 0.5, 0.0)
	holder.scale = Vector3.ONE * 0.001
	parent.add_child(holder)

	var mr := MeshInstance3D.new()
	mr.mesh = _ring_quad
	holder.add_child(mr)

	var dp := CPUParticles3D.new()
	dp.one_shot = true
	dp.amount = 1
	dp.lifetime = 0.05
	dp.mesh = _dust_mesh
	dp.color_ramp = _dust_grad
	dp.emitting = true
	holder.add_child(dp)

	parent.get_tree().create_timer(0.08).timeout.connect(holder.queue_free)


func play(ctx: Dictionary) -> void:
	_ensure_cache()
	var center: Vector3 = ctx.get("center", Vector3.ZERO)
	var reduced: bool = bool(ctx.get("reduced", false))
	position = center

	var ring := MeshInstance3D.new()
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.mesh = _ring_quad
	ring.rotation_degrees.x = -90.0
	ring.position.y = 0.05
	ring.scale = Vector3.ONE * 0.45
	add_child(ring)

	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(ring, "scale", Vector3.ONE * 1.9, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(ring, "transparency", 1.0, 0.45)

	var dust := CPUParticles3D.new()
	dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dust.position.y = 0.14
	dust.one_shot = true
	dust.explosiveness = 0.92
	dust.amount = 5 if reduced else 14
	dust.lifetime = 0.65
	dust.randomness = 0.25
	dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	dust.emission_ring_radius = 0.42
	dust.emission_ring_height = 0.06
	dust.direction = Vector3(0.0, 0.35, 0.0)
	dust.spread = 85.0
	dust.initial_velocity_min = 1.4
	dust.initial_velocity_max = 2.6
	dust.gravity = Vector3(0.0, -0.5, 0.0)
	dust.damping_min = 2.2
	dust.damping_max = 3.2
	dust.mesh = _dust_mesh
	dust.color_ramp = _dust_grad
	dust.emitting = true
	add_child(dust)

	get_tree().create_timer(0.80).timeout.connect(queue_free)
