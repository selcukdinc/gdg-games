## Tek seferlik efekt: sudden death sunucu kasası yere çarpınca yayılan toz halkası.
## ASSET_SPEC §6: play(ctx) -> queue_free().
extends Node3D

const TEX_RING := preload("res://assets/vfx/tex/spr_ring.png")


func play(ctx: Dictionary) -> void:
	var center: Vector3 = ctx.get("center", Vector3.ZERO)
	var reduced: bool = bool(ctx.get("reduced", false))
	position = center

	# Yerde genişleyen toz halkası
	var ring := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(1.0, 1.0)
	var rmat := StandardMaterial3D.new()
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	rmat.albedo_texture = TEX_RING
	rmat.albedo_color = Color(0.76, 0.78, 0.82, 0.72)
	qm.material = rmat
	ring.mesh = qm
	ring.rotation_degrees.x = -90.0
	ring.position.y = 0.05
	ring.scale = Vector3.ONE * 0.45
	add_child(ring)

	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(ring, "scale", Vector3.ONE * 1.9, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(rmat, "albedo_color:a", 0.0, 0.45)

	# Dışa yayılan mat toz küreleri
	var dust := CPUParticles3D.new()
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

	var dmesh := SphereMesh.new()
	dmesh.radius = 0.14
	dmesh.height = 0.28
	dmesh.radial_segments = 6
	dmesh.rings = 4
	var dmat := StandardMaterial3D.new()
	dmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dmat.roughness = 0.95
	dmat.vertex_color_use_as_albedo = true
	dmesh.material = dmat
	dust.mesh = dmesh

	var g := Gradient.new()
	g.set_color(0, Color(0.82, 0.84, 0.87, 0.78))
	g.set_color(1, Color(0.60, 0.63, 0.68, 0.0))
	dust.color_ramp = g
	dust.emitting = true
	add_child(dust)

	get_tree().create_timer(0.80).timeout.connect(queue_free)
