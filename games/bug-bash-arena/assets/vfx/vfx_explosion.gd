## Tek seferlik efekt (T-21c okunurluk ayarı):
## - Hücrenin ~%70 genişliğinde (~0.7 m) opak çekirdekli, yumuşak kenarlı akan alev şeritleri (0.50 sn)
## - Her ateş hücresinde kısa ömürlü alev pufu (0.50 sn, y=0.25..0.48 m)
## - En parlak merkez hücre + < 0.10 sn kompakt beyaz çekirdek flaşı
## - Koyu duman bulutu (1.0 sn). ASSET_SPEC §6: play(ctx) -> queue_free().
extends Node3D

const TEX_STREAK := preload("res://assets/vfx/tex/spr_flame_streak.png")
const TEX_GLOW := preload("res://assets/vfx/tex/spr_glow.png")
const SHADER_RIBBON := preload("res://assets/vfx/flame_ribbon.gdshader")
const MAX_ACTIVE_LIGHTS := 2

static var _active_lights := 0


func play(ctx: Dictionary) -> void:
	var cells: Array = ctx.get("cells", [])
	var center: Vector3 = ctx.get("center", Vector3.ZERO)
	var reduced: bool = bool(ctx.get("reduced", false))
	if cells.is_empty():
		cells = [center]

	# 1) 4 yön kolunun uzunluğunu (+X, -X, +Z, -Z) ctx.cells'ten hesapla
	var arm_dirs := [
		Vector3(1, 0, 0),
		Vector3(-1, 0, 0),
		Vector3(0, 0, 1),
		Vector3(0, 0, -1),
	]
	var arm_lens := [0.0, 0.0, 0.0, 0.0]
	for p_var in cells:
		var d: Vector3 = p_var - center
		if d.x > 0.25 and absf(d.z) < 0.45:
			arm_lens[0] = maxf(arm_lens[0], d.x)
		elif d.x < -0.25 and absf(d.z) < 0.45:
			arm_lens[1] = maxf(arm_lens[1], -d.x)
		elif d.z > 0.25 and absf(d.x) < 0.45:
			arm_lens[2] = maxf(arm_lens[2], d.z)
		elif d.z < -0.25 and absf(d.x) < 0.45:
			arm_lens[3] = maxf(arm_lens[3], -d.z)

	# 2) Opak çekirdekli ~0.7 m genişliğinde akan alev şeritleri (0.50 sn)
	var ribbon_mat := ShaderMaterial.new()
	ribbon_mat.shader = SHADER_RIBBON
	ribbon_mat.set_shader_parameter("flame_tex", TEX_STREAK)
	ribbon_mat.set_shader_parameter("flow_speed", 0.0 if reduced else 2.8)
	ribbon_mat.set_shader_parameter("dissolve", 0.0)
	ribbon_mat.set_shader_parameter("intensity", 1.15 if reduced else 1.35)

	var arm_pivots: Array[Node3D] = []
	for i in range(4):
		var dist: float = arm_lens[i]
		if dist <= 0.05:
			continue
		var total_len := dist + 0.56
		var dir: Vector3 = arm_dirs[i]
		var pivot := Node3D.new()
		pivot.position = center + Vector3(0.0, 0.34, 0.0)
		pivot.rotation.y = atan2(-dir.z, dir.x)
		pivot.scale = Vector3(0.15, 0.9, 0.9)
		add_child(pivot)

		# Yatay (~0.70 m opak genişlik) + dikey çapraz şerit
		var q_horiz := QuadMesh.new()
		q_horiz.size = Vector2(total_len, 1.05)
		q_horiz.material = ribbon_mat
		var mh := MeshInstance3D.new()
		mh.mesh = q_horiz
		mh.position = Vector3(total_len * 0.5, 0.0, 0.0)
		mh.rotation_degrees.x = -90.0
		pivot.add_child(mh)

		var q_vert := QuadMesh.new()
		q_vert.size = Vector2(total_len, 0.85)
		q_vert.material = ribbon_mat
		var mv := MeshInstance3D.new()
		mv.mesh = q_vert
		mv.position = Vector3(total_len * 0.5, 0.12, 0.0)
		pivot.add_child(mv)

		arm_pivots.append(pivot)

	var rtw := create_tween()
	rtw.set_parallel(true)
	for piv in arm_pivots:
		rtw.tween_property(piv, "scale", Vector3.ONE, 0.07).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	rtw.tween_method(func(v: float):
		ribbon_mat.set_shader_parameter("dissolve", v)
	, 0.0, 1.0, 0.34).set_delay(0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	rtw.chain().tween_callback(func():
		for piv in arm_pivots:
			if is_instance_valid(piv):
				piv.visible = false
	)

	# 3) Her ateş hücresinde kısa ömürlü alev pufu (0.50 sn, y=0.28..0.46 m; merkez en parlak)
	var puff_mesh := SphereMesh.new()
	puff_mesh.radius = 0.35
	puff_mesh.height = 0.62
	puff_mesh.radial_segments = 8
	puff_mesh.rings = 4

	var arm_puff_mat := StandardMaterial3D.new()
	arm_puff_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	arm_puff_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	arm_puff_mat.albedo_color = Color(1.0, 0.45, 0.08, 0.90)

	var center_puff_mat := StandardMaterial3D.new()
	center_puff_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	center_puff_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	center_puff_mat.albedo_color = Color(1.0, 0.92, 0.58, 0.96)

	var puffs: Array[MeshInstance3D] = []
	for p_var in cells:
		var p: Vector3 = p_var
		var is_center := p.distance_squared_to(center) < 0.04
		var puff := MeshInstance3D.new()
		puff.mesh = puff_mesh
		puff.material_override = center_puff_mat if is_center else arm_puff_mat
		puff.position = p + Vector3(0.0, 0.36 if is_center else 0.30, 0.0)
		puff.scale = Vector3.ONE * 0.25
		add_child(puff)
		puffs.append(puff)

	var ptw := create_tween()
	ptw.set_parallel(true)
	for puff in puffs:
		var is_c := puff.material_override == center_puff_mat
		var peak := Vector3(1.18, 1.05, 1.18) if is_c else Vector3(1.02, 0.82, 1.02)
		ptw.tween_property(puff, "scale", peak, 0.06).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		ptw.tween_property(puff, "position:y", puff.position.y + 0.14, 0.46)
		ptw.tween_property(puff, "scale", Vector3.ONE * 0.04, 0.32).set_delay(0.18).set_trans(Tween.TRANS_QUAD)
	ptw.tween_property(arm_puff_mat, "albedo_color:a", 0.0, 0.28).set_delay(0.22)
	ptw.tween_property(center_puff_mat, "albedo_color:a", 0.0, 0.26).set_delay(0.22)
	ptw.chain().tween_callback(func():
		for puff in puffs:
			if is_instance_valid(puff):
				puff.visible = false
	)

	# 4) Kompakt merkez flaşı (< 0.10 sn) + gölgesiz OmniLight3D (<= 2 eşzamanlı; reduced'da kapalı)
	if not reduced:
		var core_flash := MeshInstance3D.new()
		var iq := QuadMesh.new()
		iq.size = Vector2(0.82, 0.82)
		var imat := StandardMaterial3D.new()
		imat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		imat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		imat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		imat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		imat.albedo_texture = TEX_GLOW
		imat.albedo_color = Color("#FFF7D6")
		iq.material = imat
		core_flash.mesh = iq
		core_flash.position = center + Vector3(0.0, 0.46, 0.0)
		add_child(core_flash)
		var ctw := create_tween()
		ctw.tween_property(core_flash, "scale", Vector3.ONE * 1.05, 0.03)
		ctw.tween_property(imat, "albedo_color:a", 0.0, 0.055)
		ctw.tween_callback(core_flash.queue_free)

		if _active_lights < MAX_ACTIVE_LIGHTS:
			_active_lights += 1
			var flash := OmniLight3D.new()
			flash.position = center + Vector3(0.0, 0.85, 0.0)
			flash.light_color = Color("#FF7A1A")
			flash.light_energy = 2.2
			flash.omni_range = 5.0
			flash.shadow_enabled = false
			add_child(flash)
			var ltw := create_tween()
			ltw.tween_property(flash, "light_energy", 0.0, 0.09)
			ltw.tween_callback(func():
				_active_lights = maxi(0, _active_lights - 1)
				if is_instance_valid(flash):
					flash.queue_free()
			)

	# 5) Turuncu -> kırmızı -> koyu duman bulutu (1.0 sn; <= 44 normal / <= 16 reduced)
	var max_total := 16 if reduced else 44
	var sample_step := maxi(1, int(ceil(float(cells.size()) / 7.0)))
	var smoke_pts: Array[Vector3] = []
	for i in range(0, cells.size(), sample_step):
		smoke_pts.append(cells[i])
	var per_pt := maxi(2, int(max_total / maxi(1, smoke_pts.size())))

	var smoke_mesh := SphereMesh.new()
	smoke_mesh.radius = 0.25
	smoke_mesh.height = 0.50
	smoke_mesh.radial_segments = 8
	smoke_mesh.rings = 4
	var smat := StandardMaterial3D.new()
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.roughness = 0.95
	smat.vertex_color_use_as_albedo = true
	smoke_mesh.material = smat

	var sgrad := Gradient.new()
	sgrad.set_color(0, Color(1.0, 0.48, 0.10, 0.86))
	sgrad.add_point(0.24, Color(0.86, 0.24, 0.12, 0.80))
	sgrad.add_point(0.52, Color(0.30, 0.32, 0.36, 0.70))
	sgrad.set_color(1, Color(0.18, 0.20, 0.24, 0.0))

	var scurve := Curve.new()
	scurve.add_point(Vector2(0.0, 0.42))
	scurve.add_point(Vector2(0.42, 1.15))
	scurve.add_point(Vector2(1.0, 0.38))

	for sp in smoke_pts:
		var smoke := CPUParticles3D.new()
		smoke.position = sp + Vector3(0.0, 0.32, 0.0)
		smoke.one_shot = true
		smoke.explosiveness = 0.82
		smoke.amount = per_pt
		smoke.lifetime = 1.0
		smoke.randomness = 0.25
		smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		smoke.emission_sphere_radius = 0.24
		smoke.direction = Vector3(0.0, 1.0, 0.0)
		smoke.spread = 52.0
		smoke.initial_velocity_min = 0.85
		smoke.initial_velocity_max = 1.9
		smoke.gravity = Vector3(0.0, 0.45, 0.0)
		smoke.damping_min = 1.3
		smoke.damping_max = 1.9
		smoke.mesh = smoke_mesh
		smoke.color_ramp = sgrad
		smoke.scale_amount_curve = scurve
		smoke.emitting = true
		add_child(smoke)

	get_tree().create_timer(1.30).timeout.connect(queue_free)
