## Tek seferlik efekt: + şeklinde ateş çizgisi/alev billboard'ları, pofuduk duman ve kısa flaş.
## ASSET_SPEC §6: play(ctx) -> queue_free(). Performans: efekt başına <= 200 partikül.
extends Node3D

const TEX_FLAME := preload("res://assets/vfx/tex/spr_flame.png")
const TEX_GLOW := preload("res://assets/vfx/tex/spr_glow.png")
const MAX_ACTIVE_LIGHTS := 2

static var _active_lights := 0


func play(ctx: Dictionary) -> void:
	var cells: Array = ctx.get("cells", [])
	var center: Vector3 = ctx.get("center", Vector3.ZERO)
	var reduced: bool = bool(ctx.get("reduced", false))
	if cells.is_empty():
		cells = [center]

	# Paylaşımlı alev materyali (Compatibility: unshaded + additive)
	var flame_mat := StandardMaterial3D.new()
	flame_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flame_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if not reduced else BaseMaterial3D.BLEND_MODE_MIX
	flame_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flame_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	flame_mat.albedo_texture = TEX_FLAME
	flame_mat.albedo_color = Color("#FFCA28") if reduced else Color("#FFFFFF")

	var beam_mat := StandardMaterial3D.new()
	beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam_mat.albedo_color = Color(1.0, 0.55, 0.08, 0.85)

	var flame_quad := QuadMesh.new()
	flame_quad.size = Vector2(1.05, 1.05)
	flame_quad.material = flame_mat

	var beam_box := BoxMesh.new()
	beam_box.size = Vector3(0.86, 0.28, 0.86)
	beam_box.material = beam_mat

	var anim_nodes: Array[Node3D] = []
	for p_var in cells:
		var p: Vector3 = p_var
		var holder := Node3D.new()
		holder.position = p + Vector3(0.0, 0.36, 0.0)
		holder.scale = Vector3.ONE * 0.2
		add_child(holder)

		var beam := MeshInstance3D.new()
		beam.mesh = beam_box
		holder.add_child(beam)

		var fb := MeshInstance3D.new()
		fb.mesh = flame_quad
		fb.position.y = 0.14
		holder.add_child(fb)

		anim_nodes.append(holder)

	# Alev ölçek animasyonu (hızlı açılış -> kısa bekleme -> sönüş)
	var tw := create_tween()
	tw.set_parallel(true)
	for n in anim_nodes:
		tw.tween_property(n, "scale", Vector3.ONE * (0.95 if reduced else 1.12), 0.06).set_trans(Tween.TRANS_BACK)
	tw.chain().set_parallel(true)
	for n in anim_nodes:
		tw.tween_property(n, "scale", Vector3.ONE * 0.02, 0.26).set_delay(0.18).set_trans(Tween.TRANS_QUAD)
	tw.chain().tween_callback(func():
		for n in anim_nodes:
			if is_instance_valid(n):
				n.visible = false
	)

	# Kısa çekirdek ışık parlaması + gölgesiz OmniLight3D (en fazla 2 eşzamanlı, <= 0.15 sn; reduced'da kapalı)
	if not reduced:
		if _active_lights < MAX_ACTIVE_LIGHTS:
			_active_lights += 1
			var flash := OmniLight3D.new()
			flash.position = center + Vector3(0.0, 0.8, 0.0)
			flash.light_color = Color("#FFAE38")
			flash.light_energy = 2.6
			flash.omni_range = 5.5
			flash.shadow_enabled = false
			add_child(flash)
			var ltw := create_tween()
			ltw.tween_property(flash, "light_energy", 0.0, 0.14)
			ltw.tween_callback(func():
				_active_lights = maxi(0, _active_lights - 1)
				if is_instance_valid(flash):
					flash.queue_free()
			)

		var core := MeshInstance3D.new()
		var cq := QuadMesh.new()
		cq.size = Vector2(2.1, 2.1)
		var cmat := StandardMaterial3D.new()
		cmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		cmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		cmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		cmat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		cmat.albedo_texture = TEX_GLOW
		cmat.albedo_color = Color("#FFF7D6")
		cq.material = cmat
		core.mesh = cq
		core.position = center + Vector3(0.0, 0.55, 0.0)
		add_child(core)
		var ctw := create_tween()
		ctw.tween_property(core, "scale", Vector3.ONE * 1.4, 0.06)
		ctw.tween_property(core, "scale", Vector3.ONE * 0.01, 0.12)
		ctw.tween_callback(core.queue_free)

	# Pofuduk stilize duman bulutu (CPUParticles3D, toplam bütçe <= 48 normal / <= 18 reduced)
	var max_total := 18 if reduced else 48
	var sample_step := maxi(1, int(ceil(float(cells.size()) / 8.0)))
	var smoke_pts: Array[Vector3] = []
	for i in range(0, cells.size(), sample_step):
		smoke_pts.append(cells[i])
	var per_pt := maxi(2, int(max_total / maxi(1, smoke_pts.size())))

	var smoke_mesh := SphereMesh.new()
	smoke_mesh.radius = 0.24
	smoke_mesh.height = 0.48
	smoke_mesh.radial_segments = 8
	smoke_mesh.rings = 4
	var smat := StandardMaterial3D.new()
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.roughness = 0.95
	smat.vertex_color_use_as_albedo = true
	smoke_mesh.material = smat

	var sgrad := Gradient.new()
	sgrad.set_color(0, Color(0.95, 0.85, 0.72, 0.85))
	sgrad.add_point(0.35, Color(0.84, 0.86, 0.88, 0.70))
	sgrad.set_color(1, Color(0.55, 0.58, 0.62, 0.0))

	var scurve := Curve.new()
	scurve.add_point(Vector2(0.0, 0.45))
	scurve.add_point(Vector2(0.45, 1.15))
	scurve.add_point(Vector2(1.0, 0.35))

	for sp in smoke_pts:
		var smoke := CPUParticles3D.new()
		smoke.position = sp + Vector3(0.0, 0.3, 0.0)
		smoke.one_shot = true
		smoke.explosiveness = 0.85
		smoke.amount = per_pt
		smoke.lifetime = 0.95
		smoke.randomness = 0.25
		smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		smoke.emission_sphere_radius = 0.25
		smoke.direction = Vector3(0.0, 1.0, 0.0)
		smoke.spread = 55.0
		smoke.initial_velocity_min = 0.8
		smoke.initial_velocity_max = 1.9
		smoke.gravity = Vector3(0.0, 0.4, 0.0)
		smoke.damping_min = 1.2
		smoke.damping_max = 1.8
		smoke.mesh = smoke_mesh
		smoke.color_ramp = sgrad
		smoke.scale_amount_curve = scurve
		smoke.emitting = true
		add_child(smoke)

	get_tree().create_timer(1.25).timeout.connect(queue_free)
