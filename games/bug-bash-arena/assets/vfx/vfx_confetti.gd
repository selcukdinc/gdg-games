## Tek seferlik efekt (T-21d): 4 GDG renginde tur sonu konfetisi.
## Paylaşılan statik önbellek + prewarm(). ASSET_SPEC §6: play(ctx) -> queue_free().
extends Node3D

const GDG_COLORS := [
	Color("#4285F4"),
	Color("#EA4335"),
	Color("#F9AB00"),
	Color("#34A853"),
]

static var _initialized := false
static var _quads: Array[QuadMesh] = []


static func _ensure_cache() -> void:
	if _initialized:
		return
	_initialized = true
	_quads.clear()
	for col in GDG_COLORS:
		var qm := QuadMesh.new()
		qm.size = Vector2(0.16, 0.24)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = col
		qm.material = mat
		_quads.append(qm)


static func prewarm(parent: Node3D) -> void:
	_ensure_cache()
	if parent == null or not parent.is_inside_tree():
		return
	var holder := Node3D.new()
	holder.position = Vector3(0.0, 0.5, 0.0)
	holder.scale = Vector3.ONE * 0.001
	parent.add_child(holder)

	var p := CPUParticles3D.new()
	p.one_shot = true
	p.amount = 1
	p.lifetime = 0.05
	p.mesh = _quads[0]
	p.emitting = true
	holder.add_child(p)

	parent.get_tree().create_timer(0.08).timeout.connect(holder.queue_free)


func play(ctx: Dictionary) -> void:
	_ensure_cache()
	var center: Vector3 = ctx.get("center", Vector3(0.0, 4.0, 0.0))
	var reduced: bool = bool(ctx.get("reduced", false))
	position = Vector3(center.x, maxf(center.y, 4.4), center.z)

	var per_color := 8 if reduced else 22
	for qm in _quads:
		var p := CPUParticles3D.new()
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p.one_shot = true
		p.explosiveness = 0.65
		p.amount = per_color
		p.lifetime = 2.35
		p.randomness = 0.35
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		p.emission_box_extents = Vector3(5.2, 0.4, 3.4)
		p.direction = Vector3(0.0, -1.0, 0.0)
		p.spread = 40.0
		p.initial_velocity_min = 0.6
		p.initial_velocity_max = 1.8
		p.gravity = Vector3(0.0, -2.4, 0.0)
		p.damping_min = 0.6
		p.damping_max = 1.2
		p.angular_velocity_min = -320.0
		p.angular_velocity_max = 320.0
		p.scale_amount_min = 0.8
		p.scale_amount_max = 1.3
		p.mesh = qm
		p.emitting = true
		add_child(p)

	get_tree().create_timer(2.65).timeout.connect(queue_free)
