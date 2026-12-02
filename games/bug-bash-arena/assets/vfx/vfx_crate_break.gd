## Tek seferlik efekt (T-21d): bug kutusu parçalanması (tahta parçaları + küçük piksel böcekler).
## Paylaşılan statik önbellek + prewarm(). ASSET_SPEC §6: play(ctx) -> queue_free().
extends Node3D

const TEX_BUG := preload("res://assets/vfx/tex/spr_bug_pixel.png")

static var _initialized := false
static var _chunk_mesh: BoxMesh
static var _bug_mesh: QuadMesh
static var _bug_grad: Gradient


static func _ensure_cache() -> void:
	if _initialized:
		return
	_initialized = true

	_chunk_mesh = BoxMesh.new()
	_chunk_mesh.size = Vector3(0.18, 0.13, 0.15)
	var cmat := StandardMaterial3D.new()
	cmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cmat.albedo_color = Color("#B88654")
	_chunk_mesh.material = cmat

	_bug_mesh = QuadMesh.new()
	_bug_mesh.size = Vector2(0.24, 0.24)
	var bmat := StandardMaterial3D.new()
	bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bmat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	bmat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	bmat.albedo_texture = TEX_BUG
	bmat.vertex_color_use_as_albedo = true
	_bug_mesh.material = bmat

	_bug_grad = Gradient.new()
	_bug_grad.set_color(0, Color(1.0, 1.0, 1.0, 1.0))
	_bug_grad.add_point(0.60, Color(1.0, 1.0, 1.0, 1.0))
	_bug_grad.set_color(1, Color(1.0, 1.0, 1.0, 0.0))


static func prewarm(parent: Node3D) -> void:
	_ensure_cache()
	if parent == null or not parent.is_inside_tree():
		return
	var holder := Node3D.new()
	holder.position = Vector3(0.0, 0.5, 0.0)
	holder.scale = Vector3.ONE * 0.001
	parent.add_child(holder)

	for m in [_chunk_mesh, _bug_mesh]:
		var p := CPUParticles3D.new()
		p.one_shot = true
		p.amount = 1
		p.lifetime = 0.05
		p.mesh = m
		p.emitting = true
		holder.add_child(p)

	parent.get_tree().create_timer(0.08).timeout.connect(holder.queue_free)


func play(ctx: Dictionary) -> void:
	_ensure_cache()
	var center: Vector3 = ctx.get("center", Vector3.ZERO)
	var reduced: bool = bool(ctx.get("reduced", false))
	position = center + Vector3(0.0, 0.45, 0.0)

	var chunks := CPUParticles3D.new()
	chunks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	chunks.one_shot = true
	chunks.explosiveness = 0.95
	chunks.amount = 3 if reduced else 8
	chunks.lifetime = 0.70
	chunks.randomness = 0.2
	chunks.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	chunks.emission_box_extents = Vector3(0.28, 0.28, 0.28)
	chunks.direction = Vector3(0.0, 1.0, 0.0)
	chunks.spread = 70.0
	chunks.initial_velocity_min = 2.5
	chunks.initial_velocity_max = 4.2
	chunks.gravity = Vector3(0.0, -11.0, 0.0)
	chunks.angular_velocity_min = -280.0
	chunks.angular_velocity_max = 280.0
	chunks.scale_amount_min = 0.7
	chunks.scale_amount_max = 1.15
	chunks.mesh = _chunk_mesh
	chunks.emitting = true
	add_child(chunks)

	var bugs := CPUParticles3D.new()
	bugs.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bugs.one_shot = true
	bugs.explosiveness = 0.92
	bugs.amount = 2 if reduced else 6
	bugs.lifetime = 0.60
	bugs.randomness = 0.2
	bugs.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	bugs.emission_sphere_radius = 0.20
	bugs.direction = Vector3(0.0, 1.0, 0.0)
	bugs.spread = 78.0
	bugs.initial_velocity_min = 1.8
	bugs.initial_velocity_max = 3.2
	bugs.gravity = Vector3(0.0, -6.0, 0.0)
	bugs.scale_amount_min = 0.85
	bugs.scale_amount_max = 1.05
	bugs.mesh = _bug_mesh
	bugs.color_ramp = _bug_grad
	bugs.emitting = true
	add_child(bugs)

	get_tree().create_timer(0.82).timeout.connect(queue_free)
