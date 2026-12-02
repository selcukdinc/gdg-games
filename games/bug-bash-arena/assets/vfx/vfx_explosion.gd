## Tek seferlik efekt (T-21b revizyonu):
## Merkezden kollara akan/uzayan turuncu->kırmızı alev şeritleri (0.5 sn),
## beyaz-sarı çekirdek, kol uçlarında kıvrılan alev dili ve koyu duman bulutu (1.0 sn).
## ASSET_SPEC §6: play(ctx) -> queue_free(). Performans: efekt başına <= 200 partikül.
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

	# 2) Paylaşımlı alev şeridi shader materyali (turuncu -> kırmızı, u=0 merkez -> u=1 kıvrılan uç)
	var ribbon_mat := ShaderMaterial.new()
	ribbon_mat.shader = SHADER_RIBBON
	ribbon_mat.set_shader_parameter("flame_tex", TEX_STREAK)
	ribbon_mat.set_shader_parameter("flow_speed", 0.0 if reduced else 2.8)
	ribbon_mat.set_shader_parameter("dissolve", 0.0)
	ribbon_mat.set_shader_parameter("intensity", 1.05 if reduced else 1.30)

	var arm_pivots: Array[Node3D] = []
	for i in range(4):
		var dist: float = arm_lens[i]
		if dist <= 0.05:
			continue
		var total_len := dist + 0.62  # kıvrılan alev dili son hücre ucunu sarar
		var dir: Vector3 = arm_dirs[i]
		var pivot := Node3D.new()
		pivot.position = center + Vector3(0.0, 0.36, 0.0)
		pivot.rotation.y = atan2(-dir.z, dir.x)
		pivot.scale = Vector3(0.12, 0.85, 0.85)
		add_child(pivot)

		# Yatay (üstten kamerada geniş görünen) + dikey çapraz şerit
		var q_horiz := QuadMesh.new()
		q_horiz.size = Vector2(total_len, 1.38)
		q_horiz.material = ribbon_mat
		var mh := MeshInstance3D.new()
		mh.mesh = q_horiz
		mh.position = Vector3(total_len * 0.5, 0.0, 0.0)
		mh.rotation_degrees.x = -90.0
		pivot.add_child(mh)

		var q_vert := QuadMesh.new()
		q_vert.size = Vector2(total_len, 1.15)
		q_vert.material = ribbon_mat
		var mv := MeshInstance3D.new()
		mv.mesh = q_vert
		mv.position = Vector3(total_len * 0.5, 0.14, 0.0)
		pivot.add_child(mv)

		arm_pivots.append(pivot)

	# Alev şeritleri merkezden dışa hızla uzar, 0.50 sn içinde eriyerek söner
	var rtw := create_tween()
	rtw.set_parallel(true)
	for piv in arm_pivots:
		rtw.tween_property(piv, "scale", Vector3(1.0, 1.0, 1.0), 0.09).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	rtw.tween_method(func(v: float):
		ribbon_mat.set_shader_parameter("dissolve", v)
	, 0.0, 1.0, 0.36).set_delay(0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	rtw.chain().tween_callback(func():
		for piv in arm_pivots:
			if is_instance_valid(piv):
				piv.visible = false
	)

	# 3) Merkez beyaz-sarı çekirdek + dış turuncu-kırmızı halesi (0.45 sn)
	var core_outer := MeshInstance3D.new()
	var oq := QuadMesh.new()
	oq.size = Vector2(1.85, 1.85)
	var omat := StandardMaterial3D.new()
	omat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	omat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX if reduced else BaseMaterial3D.BLEND_MODE_ADD
	omat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	omat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	omat.albedo_texture = TEX_GLOW
	omat.albedo_color = Color("#FF4D00")
	oq.material = omat
	core_outer.mesh = oq
	core_outer.position = center + Vector3(0.0, 0.45, 0.0)
	add_child(core_outer)

	var core_inner := MeshInstance3D.new()
	var iq := QuadMesh.new()
	iq.size = Vector2(1.15, 1.15)
	var imat := StandardMaterial3D.new()
	imat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	imat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX if reduced else BaseMaterial3D.BLEND_MODE_ADD
	imat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	imat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	imat.albedo_texture = TEX_GLOW
	imat.albedo_color = Color("#FFF7D6")
	iq.material = imat
	core_inner.mesh = iq
	core_inner.position = center + Vector3(0.0, 0.50, 0.0)
	add_child(core_inner)

	var ctw := create_tween()
	ctw.set_parallel(true)
	ctw.tween_property(core_outer, "scale", Vector3.ONE * 1.15, 0.08)
	ctw.tween_property(core_inner, "scale", Vector3.ONE * 1.10, 0.07)
	ctw.tween_property(omat, "albedo_color:a", 0.0, 0.36).set_delay(0.10)
	ctw.tween_property(imat, "albedo_color:a", 0.0, 0.24).set_delay(0.08)
	ctw.chain().tween_callback(func():
		if is_instance_valid(core_outer):
			core_outer.queue_free()
		if is_instance_valid(core_inner):
			core_inner.queue_free()
	)

	# 4) Kısa gölgesiz OmniLight3D flaşı (en fazla 2 eşzamanlı, <= 0.14 sn; reduced'da kapalı)
	if not reduced and _active_lights < MAX_ACTIVE_LIGHTS:
		_active_lights += 1
		var flash := OmniLight3D.new()
		flash.position = center + Vector3(0.0, 0.85, 0.0)
		flash.light_color = Color("#FF7A1A")
		flash.light_energy = 2.4
		flash.omni_range = 5.2
		flash.shadow_enabled = false
		add_child(flash)
		var ltw := create_tween()
		ltw.tween_property(flash, "light_energy", 0.0, 0.14)
		ltw.tween_callback(func():
			_active_lights = maxi(0, _active_lights - 1)
			if is_instance_valid(flash):
				flash.queue_free()
		)

	# 5) Turuncu -> kırmızı -> koyu duman bulutu (ömür 1.0 sn; toplam <= 44 normal / <= 16 reduced)
	var max_total := 16 if reduced else 44
	var sample_step := maxi(1, int(ceil(float(cells.size()) / 7.0)))
	var smoke_pts: Array[Vector3] = []
	for i in range(0, cells.size(), sample_step):
		smoke_pts.append(cells[i])
	var per_pt := maxi(2, int(max_total / maxi(1, smoke_pts.size())))

	var smoke_mesh := SphereMesh.new()
	smoke_mesh.radius = 0.26
	smoke_mesh.height = 0.52
	smoke_mesh.radial_segments = 8
	smoke_mesh.rings = 4
	var smat := StandardMaterial3D.new()
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.roughness = 0.95
	smat.vertex_color_use_as_albedo = true
	smoke_mesh.material = smat

	var sgrad := Gradient.new()
	sgrad.set_color(0, Color(1.0, 0.50, 0.12, 0.88))     # sıcak turuncu taban
	sgrad.add_point(0.22, Color(0.88, 0.26, 0.14, 0.82)) # kırmızı-turuncu geçiş
	sgrad.add_point(0.50, Color(0.32, 0.34, 0.38, 0.72)) # koyu duman
	sgrad.set_color(1, Color(0.18, 0.20, 0.24, 0.0))     # sönen koyu duman

	var scurve := Curve.new()
	scurve.add_point(Vector2(0.0, 0.45))
	scurve.add_point(Vector2(0.40, 1.18))
	scurve.add_point(Vector2(1.0, 0.40))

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
		smoke.initial_velocity_min = 0.9
		smoke.initial_velocity_max = 2.0
		smoke.gravity = Vector3(0.0, 0.45, 0.0)
		smoke.damping_min = 1.3
		smoke.damping_max = 1.9
		smoke.mesh = smoke_mesh
		smoke.color_ramp = sgrad
		smoke.scale_amount_curve = scurve
		smoke.emitting = true
		add_child(smoke)

	get_tree().create_timer(1.30).timeout.connect(queue_free)
