## Tek seferlik efekt: bug kutusu parçalanması (6-10 tahta parça + 4-8 piksel böcek).
## ASSET_SPEC §6: play(ctx) -> queue_free().
extends Node3D

const TEX_BUG := preload("res://assets/vfx/tex/spr_bug_pixel.png")


func play(ctx: Dictionary) -> void:
	var center: Vector3 = ctx.get("center", Vector3.ZERO)
	var reduced: bool = bool(ctx.get("reduced", false))
	position = center + Vector3(0.0, 0.45, 0.0)

	# 1) Tahta/kutu parçaları (8 normal, 3 reduced)
	var chunks := CPUParticles3D.new()
	chunks.one_shot = true
	chunks.explosiveness = 0.95
	chunks.amount = 3 if reduced else 8
	chunks.lifetime = 0.72
	chunks.randomness = 0.2
	chunks.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	chunks.emission_box_extents = Vector3(0.3, 0.3, 0.3)
	chunks.direction = Vector3(0.0, 1.0, 0.0)
	chunks.spread = 70.0
	chunks.initial_velocity_min = 2.6
	chunks.initial_velocity_max = 4.5
	chunks.gravity = Vector3(0.0, -11.0, 0.0)
	chunks.angular_velocity_min = -280.0
	chunks.angular_velocity_max = 280.0
	chunks.scale_amount_min = 0.7
	chunks.scale_amount_max = 1.2

	var cmesh := BoxMesh.new()
	cmesh.size = Vector3(0.18, 0.14, 0.16)
	var cmat := StandardMaterial3D.new()
	cmat.albedo_color = Color("#C99A6B")
	cmat.roughness = 0.88
	cmesh.material = cmat
	chunks.mesh = cmesh
	chunks.emitting = true
	add_child(chunks)

	# 2) Saçılan yeşil/mavi piksel böcek sprite'ları (6 normal, 2 reduced)
	var bugs := CPUParticles3D.new()
	bugs.one_shot = true
	bugs.explosiveness = 0.9
	bugs.amount = 2 if reduced else 6
	bugs.lifetime = 0.85
	bugs.randomness = 0.25
	bugs.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	bugs.emission_sphere_radius = 0.22
	bugs.direction = Vector3(0.0, 1.0, 0.0)
	bugs.spread = 80.0
	bugs.initial_velocity_min = 2.0
	bugs.initial_velocity_max = 3.8
	bugs.gravity = Vector3(0.0, -6.5, 0.0)
	bugs.scale_amount_min = 0.22
	bugs.scale_amount_max = 0.32

	var bmesh := QuadMesh.new()
	bmesh.size = Vector2(1.0, 1.0)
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
	bgrad.add_point(0.7, Color(1.0, 1.0, 1.0, 1.0))
	bgrad.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	bugs.color_ramp = bgrad
	bugs.emitting = true
	add_child(bugs)

	get_tree().create_timer(0.95).timeout.connect(queue_free)
