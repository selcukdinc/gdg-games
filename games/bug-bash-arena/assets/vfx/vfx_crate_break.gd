## Tek seferlik efekt (T-21b revizyonu): bug kutusu parçalanması.
## 8 tahta parça (blk_bug tonu) + 6 küçük piksel böcek (hücrenin ~%25'i, 0.6 sn'de söner).
## ASSET_SPEC §6: play(ctx) -> queue_free().
extends Node3D

const TEX_BUG := preload("res://assets/vfx/tex/spr_bug_pixel.png")


func play(ctx: Dictionary) -> void:
	var center: Vector3 = ctx.get("center", Vector3.ZERO)
	var reduced: bool = bool(ctx.get("reduced", false))
	position = center + Vector3(0.0, 0.45, 0.0)

	# 1) Tahta/kutu parçaları (blk_bug dokusunun sıcak tahta tonu #B88654)
	var chunks := CPUParticles3D.new()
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

	var cmesh := BoxMesh.new()
	cmesh.size = Vector3(0.18, 0.13, 0.15)
	var cmat := StandardMaterial3D.new()
	cmat.albedo_color = Color("#B88654")
	cmat.roughness = 0.88
	cmesh.material = cmat
	chunks.mesh = cmesh
	chunks.emitting = true
	add_child(chunks)

	# 2) Küçük piksel böcekler (hücrenin ~%25'i = 0.24 m, 0.60 sn'de söner)
	var bugs := CPUParticles3D.new()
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

	var bmesh := QuadMesh.new()
	bmesh.size = Vector2(0.24, 0.24)
	var bmat := StandardMaterial3D.new()
	bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bmat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	bmat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	bmat.albedo_texture = TEX_BUG
	bmat.vertex_color_use_as_albedo = true
	bmesh.material = bmat
	bugs.mesh = bmesh

	var bgrad := Gradient.new()
	bgrad.set_color(0, Color(1.0, 1.0, 1.0, 1.0))
	bgrad.add_point(0.60, Color(1.0, 1.0, 1.0, 1.0))
	bgrad.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	bugs.color_ramp = bgrad
	bugs.emitting = true
	add_child(bugs)

	get_tree().create_timer(0.82).timeout.connect(queue_free)
