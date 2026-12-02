## Tek seferlik efekt (T-21d): elenme "ghost" — yarı saydam siluet yukarı süzülür ve kaybolur.
## Paylaşılan statik önbellek (renk başına materyal/gradient) + prewarm(). ASSET_SPEC §6.
extends Node3D

const TEX_GLOW := preload("res://assets/vfx/tex/spr_glow.png")

static var _initialized := false
static var _head_mesh: BoxMesh
static var _torso_mesh: CylinderMesh
static var _eye_mesh: SphereMesh
static var _trail_quad: QuadMesh
static var _body_mats: Dictionary = {}
static var _trail_grads: Dictionary = {}

var _ghost: Node3D
var _time := 0.0
var _reduced := false


static func _ensure_cache() -> void:
	if _initialized:
		return
	_initialized = true

	_head_mesh = BoxMesh.new()
	_head_mesh.size = Vector3(0.50, 0.40, 0.42)

	_torso_mesh = CylinderMesh.new()
	_torso_mesh.top_radius = 0.20
	_torso_mesh.bottom_radius = 0.26
	_torso_mesh.height = 0.38
	_torso_mesh.radial_segments = 10

	_eye_mesh = SphereMesh.new()
	_eye_mesh.radius = 0.055
	_eye_mesh.height = 0.11
	_eye_mesh.radial_segments = 8
	_eye_mesh.rings = 4
	var eye_mat := StandardMaterial3D.new()
	eye_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	eye_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	eye_mat.albedo_color = Color(1.0, 1.0, 1.0, 0.95)
	_eye_mesh.material = eye_mat

	_trail_quad = QuadMesh.new()
	_trail_quad.size = Vector2(1.0, 1.0)
	var smat := StandardMaterial3D.new()
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	smat.albedo_texture = TEX_GLOW
	smat.vertex_color_use_as_albedo = true
	_trail_quad.material = smat


static func _get_body_mat(ghost_col: Color) -> StandardMaterial3D:
	var key := ghost_col.to_html(false)
	if not _body_mats.has(key):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = ghost_col
		_body_mats[key] = m
	return _body_mats[key]


static func _get_trail_grad(ghost_col: Color) -> Gradient:
	var key := ghost_col.to_html(false)
	if not _trail_grads.has(key):
		var g := Gradient.new()
		g.set_color(0, ghost_col)
		g.set_color(1, Color(ghost_col.r, ghost_col.g, ghost_col.b, 0.0))
		_trail_grads[key] = g
	return _trail_grads[key]


static func prewarm(parent: Node3D) -> void:
	_ensure_cache()
	if parent == null or not parent.is_inside_tree():
		return
	var holder := Node3D.new()
	holder.position = Vector3(0.0, 0.5, 0.0)
	holder.scale = Vector3.ONE * 0.001
	parent.add_child(holder)

	var gc := Color("#4285F4").lerp(Color("#E8F0FE"), 0.45)
	gc.a = 0.78
	var bm := _get_body_mat(gc)
	for mesh in [_head_mesh, _torso_mesh]:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = bm
		holder.add_child(mi)
	var me := MeshInstance3D.new()
	me.mesh = _eye_mesh
	holder.add_child(me)

	var tr := CPUParticles3D.new()
	tr.one_shot = true
	tr.amount = 1
	tr.lifetime = 0.05
	tr.mesh = _trail_quad
	tr.color_ramp = _get_trail_grad(gc)
	tr.emitting = true
	holder.add_child(tr)

	parent.get_tree().create_timer(0.08).timeout.connect(holder.queue_free)


func play(ctx: Dictionary) -> void:
	_ensure_cache()
	var center: Vector3 = ctx.get("center", Vector3.ZERO)
	var col: Color = ctx.get("color", Color("#4285F4"))
	_reduced = bool(ctx.get("reduced", false))
	position = center

	var ghost_col := col.lerp(Color("#E8F0FE"), 0.45)
	ghost_col.a = 0.78
	var body_mat := _get_body_mat(ghost_col)

	_ghost = Node3D.new()
	_ghost.position.y = 0.25
	add_child(_ghost)

	var fade_meshes: Array[MeshInstance3D] = []

	var head := MeshInstance3D.new()
	head.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	head.mesh = _head_mesh
	head.material_override = body_mat
	head.position.y = 0.56
	_ghost.add_child(head)
	fade_meshes.append(head)

	for ex in [-0.11, 0.11]:
		var eye := MeshInstance3D.new()
		eye.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		eye.mesh = _eye_mesh
		eye.position = Vector3(ex, 0.57, 0.22)
		_ghost.add_child(eye)
		fade_meshes.append(eye)

	var torso := MeshInstance3D.new()
	torso.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	torso.mesh = _torso_mesh
	torso.material_override = body_mat
	torso.position.y = 0.22
	_ghost.add_child(torso)
	fade_meshes.append(torso)

	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(_ghost, "position:y", 2.9, 1.30).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(_ghost, "scale", Vector3.ONE * 1.15, 0.65)
	for fm in fade_meshes:
		tw.tween_property(fm, "transparency", 1.0, 0.62).set_delay(0.65)

	var trail := CPUParticles3D.new()
	trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	trail.position.y = 0.45
	trail.one_shot = true
	trail.explosiveness = 0.35
	trail.amount = 5 if _reduced else 14
	trail.lifetime = 0.95
	trail.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	trail.emission_sphere_radius = 0.28
	trail.direction = Vector3(0.0, 1.0, 0.0)
	trail.spread = 35.0
	trail.initial_velocity_min = 0.8
	trail.initial_velocity_max = 1.8
	trail.gravity = Vector3.ZERO
	trail.scale_amount_min = 0.08
	trail.scale_amount_max = 0.16
	trail.mesh = _trail_quad
	trail.color_ramp = _get_trail_grad(ghost_col)
	trail.emitting = true
	add_child(trail)

	get_tree().create_timer(1.42).timeout.connect(queue_free)


func _process(delta: float) -> void:
	if _ghost == null or _reduced:
		return
	_time += delta * 6.5
	_ghost.position.x = sin(_time) * 0.16
	_ghost.rotation.z = cos(_time) * 0.12
