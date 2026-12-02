## Tek seferlik efekt: 4 GDG renginde tur sonu konfetisi (ekranın üst yarısından süzülür).
## ASSET_SPEC §6: play(ctx) -> queue_free(). Toplam <= 88 normal / <= 32 reduced.
extends Node3D

const GDG_COLORS := [
	Color("#4285F4"),
	Color("#EA4335"),
	Color("#F9AB00"),
	Color("#34A853"),
]


func play(ctx: Dictionary) -> void:
	var center: Vector3 = ctx.get("center", Vector3(0.0, 4.0, 0.0))
	var reduced: bool = bool(ctx.get("reduced", false))
	position = Vector3(center.x, maxf(center.y, 4.4), center.z)

	var per_color := 8 if reduced else 22
	for col in GDG_COLORS:
		var p := CPUParticles3D.new()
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

		var qm := QuadMesh.new()
		qm.size = Vector2(0.16, 0.24)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = col
		qm.material = mat
		p.mesh = qm
		p.emitting = true
		add_child(p)

	get_tree().create_timer(2.65).timeout.connect(queue_free)
