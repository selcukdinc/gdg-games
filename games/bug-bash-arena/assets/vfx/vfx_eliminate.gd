## Tek seferlik efekt: elenme "ghost" — oyuncunun yarı saydam rengi yukarı süzülür ve kaybolur.
## ASSET_SPEC §6: play(ctx) -> queue_free(). Moodboard 03 sağ alt referansı.
extends Node3D

const TEX_GLOW := preload("res://assets/vfx/tex/spr_glow.png")

var _ghost: Node3D
var _time := 0.0
var _reduced := false


func play(ctx: Dictionary) -> void:
	var center: Vector3 = ctx.get("center", Vector3.ZERO)
	var col: Color = ctx.get("color", Color("#4285F4"))
	_reduced = bool(ctx.get("reduced", false))
	position = center

	var ghost_col := col.lerp(Color("#E8F0FE"), 0.45)
	ghost_col.a = 0.78

	_ghost = Node3D.new()
	_ghost.position.y = 0.25
	add_child(_ghost)

	var body_mat := StandardMaterial3D.new()
	body_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	body_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	body_mat.albedo_color = ghost_col

	# Stilize yuvarlatılmış chibi hayalet başı
	var head := MeshInstance3D.new()
	var hbox := BoxMesh.new()
	hbox.size = Vector3(0.50, 0.40, 0.42)
	hbox.material = body_mat
	head.mesh = hbox
	head.position.y = 0.56
	_ghost.add_child(head)

	# İki parlak beyaz göz
	var eye_mat := StandardMaterial3D.new()
	eye_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	eye_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	eye_mat.albedo_color = Color(1.0, 1.0, 1.0, 0.95)
	var eye_mesh := SphereMesh.new()
	eye_mesh.radius = 0.055
	eye_mesh.height = 0.11
	eye_mesh.radial_segments = 8
	eye_mesh.rings = 4
	eye_mesh.material = eye_mat
	for ex in [-0.11, 0.11]:
		var eye := MeshInstance3D.new()
		eye.mesh = eye_mesh
		eye.position = Vector3(ex, 0.57, 0.22)
		_ghost.add_child(eye)

	# Gövde + hayalet kuyruğu (kapsül/koni)
	var torso := MeshInstance3D.new()
	var tmesh := CylinderMesh.new()
	tmesh.top_radius = 0.20
	tmesh.bottom_radius = 0.26
	tmesh.height = 0.38
	tmesh.radial_segments = 10
	tmesh.material = body_mat
	torso.mesh = tmesh
	torso.position.y = 0.22
	_ghost.add_child(torso)

	# Yukarı süzülme + yumuşak solma animasyonu
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(_ghost, "position:y", 2.9, 1.30).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(_ghost, "scale", Vector3.ONE * 1.15, 0.65)
	tw.tween_property(body_mat, "albedo_color:a", 0.0, 0.65).set_delay(0.65)
	tw.tween_property(eye_mat, "albedo_color:a", 0.0, 0.55).set_delay(0.65)

	# Parıltı izi
	var trail := CPUParticles3D.new()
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
	trail.mesh = smesh

	var g := Gradient.new()
	g.set_color(0, ghost_col)
	g.set_color(1, Color(ghost_col.r, ghost_col.g, ghost_col.b, 0.0))
	trail.color_ramp = g
	trail.emitting = true
	add_child(trail)

	get_tree().create_timer(1.42).timeout.connect(queue_free)


func _process(delta: float) -> void:
	if _ghost == null or _reduced:
		return
	_time += delta * 6.5
	_ghost.position.x = sin(_time) * 0.16
	_ghost.rotation.z = cos(_time) * 0.12
