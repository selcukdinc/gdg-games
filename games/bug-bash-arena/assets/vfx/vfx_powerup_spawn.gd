## Tek seferlik efekt (T-21d): güçlendirme doğuşunda dönen halka parlaması + kıvılcımlar.
## Paylaşılan statik önbellek (renk başına materyal/gradient) + prewarm(). ASSET_SPEC §6.
extends Node3D

const TEX_RING := preload("res://assets/vfx/tex/spr_ring.png")
const TEX_GLOW := preload("res://assets/vfx/tex/spr_glow.png")

const KIND_COLORS := {
	"range": Color("#4285F4"),
	"batch": Color("#34A853"),
	"cache": Color("#F9AB00"),
	"push": Color("#4285F4"),
	"firewall": Color("#34A853"),
	"deploy": Color("#FF6D00"),
	"hotfix": Color("#EA4335"),
}

static var _initialized := false
static var _ring_quad: QuadMesh
static var _spark_quad: QuadMesh
static var _ring_mats: Dictionary = {}
static var _spark_grads: Dictionary = {}


static func _ensure_cache() -> void:
	if _initialized:
		return
	_initialized = true

	_ring_quad = QuadMesh.new()
	_ring_quad.size = Vector2(1.0, 1.0)

	_spark_quad = QuadMesh.new()
	_spark_quad.size = Vector2(1.0, 1.0)
	var smat := StandardMaterial3D.new()
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	smat.albedo_texture = TEX_GLOW
	smat.vertex_color_use_as_albedo = true
	_spark_quad.material = smat


static func _get_ring_mat(col: Color, reduced: bool) -> StandardMaterial3D:
	var key := "%s_%d" % [col.to_html(false), 1 if reduced else 0]
	if not _ring_mats.has(key):
		var rmat := StandardMaterial3D.new()
		rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		rmat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX if reduced else BaseMaterial3D.BLEND_MODE_ADD
		rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rmat.cull_mode = BaseMaterial3D.CULL_DISABLED
		rmat.albedo_texture = TEX_RING
		rmat.albedo_color = col
		_ring_mats[key] = rmat
	return _ring_mats[key]


static func _get_spark_grad(col: Color) -> Gradient:
	var key := col.to_html(false)
	if not _spark_grads.has(key):
		var g := Gradient.new()
		g.set_color(0, Color("#FFFFFF"))
		g.add_point(0.4, col)
		g.set_color(1, Color(col.r, col.g, col.b, 0.0))
		_spark_grads[key] = g
	return _spark_grads[key]


static func prewarm(parent: Node3D) -> void:
	_ensure_cache()
	if parent == null or not parent.is_inside_tree():
		return
	var holder := Node3D.new()
	holder.position = Vector3(0.0, 0.5, 0.0)
	holder.scale = Vector3.ONE * 0.001
	parent.add_child(holder)

	for red_flag in [false, true]:
		var mr := MeshInstance3D.new()
		mr.mesh = _ring_quad
		mr.material_override = _get_ring_mat(Color("#4285F4"), red_flag)
		holder.add_child(mr)

	var sp := CPUParticles3D.new()
	sp.one_shot = true
	sp.amount = 1
	sp.lifetime = 0.05
	sp.mesh = _spark_quad
	sp.color_ramp = _get_spark_grad(Color("#4285F4"))
	sp.emitting = true
	holder.add_child(sp)

	parent.get_tree().create_timer(0.08).timeout.connect(holder.queue_free)


func play(ctx: Dictionary) -> void:
	_ensure_cache()
	var center: Vector3 = ctx.get("center", Vector3.ZERO)
	var kind: String = str(ctx.get("kind", "range"))
	var reduced: bool = bool(ctx.get("reduced", false))
	var col: Color = KIND_COLORS.get(kind, Color("#4285F4"))
	position = center

	var ring := MeshInstance3D.new()
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.mesh = _ring_quad
	ring.material_override = _get_ring_mat(col, reduced)
	ring.rotation_degrees.x = -90.0
	ring.position.y = 0.08
	ring.scale = Vector3.ONE * 0.25
	add_child(ring)

	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(ring, "scale", Vector3.ONE * 1.35, 0.50).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(ring, "position:y", 0.55, 0.50)
	tw.tween_property(ring, "rotation_degrees:y", 180.0, 0.50)
	tw.tween_property(ring, "transparency", 1.0, 0.50)

	var sparks := CPUParticles3D.new()
	sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sparks.position.y = 0.25
	sparks.one_shot = true
	sparks.explosiveness = 0.8
	sparks.amount = 4 if reduced else 12
	sparks.lifetime = 0.55
	sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	sparks.emission_ring_radius = 0.35
	sparks.emission_ring_height = 0.05
	sparks.direction = Vector3(0.0, 1.0, 0.0)
	sparks.spread = 30.0
	sparks.initial_velocity_min = 1.0
	sparks.initial_velocity_max = 2.0
	sparks.gravity = Vector3.ZERO
	sparks.scale_amount_min = 0.08
	sparks.scale_amount_max = 0.16
	sparks.mesh = _spark_quad
	sparks.color_ramp = _get_spark_grad(col)
	sparks.emitting = true
	add_child(sparks)

	get_tree().create_timer(0.70).timeout.connect(queue_free)
