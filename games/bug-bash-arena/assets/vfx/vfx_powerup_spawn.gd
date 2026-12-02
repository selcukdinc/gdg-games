## Tek seferlik efekt: güçlendirme doğuşunda dönen halka parlaması + yıldız kıvılcımları.
## ASSET_SPEC §6: play(ctx) -> queue_free().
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


func play(ctx: Dictionary) -> void:
	var center: Vector3 = ctx.get("center", Vector3.ZERO)
	var kind: String = str(ctx.get("kind", "range"))
	var reduced: bool = bool(ctx.get("reduced", false))
	var col: Color = KIND_COLORS.get(kind, Color("#4285F4"))
	position = center

	# Yükselen ve dönen halka
	var ring := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(1.0, 1.0)
	var rmat := StandardMaterial3D.new()
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if not reduced else BaseMaterial3D.BLEND_MODE_MIX
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	rmat.albedo_texture = TEX_RING
	rmat.albedo_color = col
	qm.material = rmat
	ring.mesh = qm
	ring.rotation_degrees.x = -90.0
	ring.position.y = 0.08
	ring.scale = Vector3.ONE * 0.25
	add_child(ring)

	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(ring, "scale", Vector3.ONE * 1.35, 0.50).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(ring, "position:y", 0.55, 0.50)
	tw.tween_property(ring, "rotation_degrees:y", 180.0, 0.50)
	tw.tween_property(rmat, "albedo_color:a", 0.0, 0.50)

	# Yükselen kıvılcımlar
	var sparks := CPUParticles3D.new()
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

	var smesh := QuadMesh.new()
	smesh.size = Vector2(1.0, 1.0)
	var smat := StandardMaterial3D.new()
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	smat.albedo_texture = TEX_GLOW
	smat.vertex_color_use_as_albedo = true
	smesh.material = smat
	sparks.mesh = smesh

	var g := Gradient.new()
	g.set_color(0, Color("#FFFFFF"))
	g.add_point(0.4, col)
	g.set_color(1, Color(col.r, col.g, col.b, 0.0))
	sparks.color_ramp = g
	sparks.emitting = true
	add_child(sparks)

	get_tree().create_timer(0.70).timeout.connect(queue_free)
